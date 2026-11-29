# Read-only GitHub API access through the user's existing gh authentication.
function Invoke-GkGh([string[]]$Arguments) {
    $out=& gh @Arguments 2>$null | Out-String
    if($LASTEXITCODE -ne 0){throw 'GitHub request unavailable (authentication, permission, rate limit or connectivity). Run gh auth status; retry later. No data implies no health claim.'}
    return $out | ConvertFrom-Json
}
function Get-GkGithubReport([string]$Mode,[string]$Repository='',[int]$Limit=20) {
    $now=[datetime]::UtcNow
    $report=[ordered]@{schemaVersion=1;mode=$Mode;observedAt=$now.ToString('o');status='OK';repositories=@();pullRequests=@();checks=@();branches=@();coverage=@{requested=0;completed=0;failed=0;omitted=0};security='UNKNOWN';backup='UNKNOWN';divergence='UNKNOWN';limitations=@()}
    if(!(Get-Command gh -ErrorAction SilentlyContinue)){ $report.status='UNKNOWN';$report.limitations+= 'GitHub CLI missing. Install and authenticate gh separately.';return [pscustomobject]$report }
    try {
        if($Mode -eq 'doctor'){
            $null=Invoke-GkGh @('api','--method','GET','user','--jq','{login: .login}')
            $report.limitations+='Authentication verified; repository-specific permissions may differ.'
        } elseif($Mode -eq 'repos'){
            $report.coverage.requested=1
            $pages=Invoke-GkGh @('api','--method','GET','--paginate','--slurp','user/repos?per_page=100')
            $report.repositories=@(foreach($page in $pages){foreach($r in $page){[pscustomobject]@{name=$r.full_name;url=$r.html_url;private=$r.private;updatedAt=$r.updated_at;archived=$r.archived}}})
            $report.coverage.completed=1
        } elseif($Mode -eq 'portfolio'){
            if($Limit -lt 1 -or $Limit -gt 100){throw 'Portfolio limit must be 1..100'}
            $inventory=Get-GkGithubReport repos
            $report.repositories=$inventory.repositories
            if($inventory.status -ne 'OK'){throw 'Repository inventory incomplete; retry gh authentication/connectivity'}
            $selected=@($inventory.repositories|Where-Object {!$_.archived}|Select-Object -First $Limit)
            $report.coverage.requested=$selected.Count;$report.coverage.omitted=@($inventory.repositories|Where-Object {!$_.archived}).Count-$selected.Count
            foreach($repo in $selected){
                $one=Get-GkGithubReport ci $repo.name
                $report.pullRequests+=@($one.pullRequests);$report.checks+=@($one.checks)
                if($one.status -eq 'OK'){$report.coverage.completed++}else{$report.coverage.failed++;$report.status='UNKNOWN'}
            }
            if($report.coverage.omitted){$report.status='UNKNOWN'}
            $report.limitations+='Portfolio covers accessible repositories only; capped by --limit. Omitted/failed repositories are not assumed healthy.'
        } else {
            if(!$Repository){
                $r=Invoke-GkGh @('repo','view','--json','nameWithOwner');$Repository=$r.nameWithOwner
            }
            if($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'){throw 'Use --repo OWNER/REPO or run inside a mapped Git checkout.'}
            $report.coverage.requested=1
            if($Mode -eq 'branches'){
                $pages=Invoke-GkGh @('api','--method','GET','--paginate','--slurp',"repos/$Repository/branches?per_page=100")
                $all=@(foreach($page in $pages){foreach($branch in $page){$branch}})
                $selected=@($all|Select-Object -First $Limit);$report.coverage.requested=$selected.Count;$report.coverage.omitted=$all.Count-$selected.Count
                foreach($branch in $selected){
                    try{
                        if($branch.commit.sha -notmatch '^[a-fA-F0-9]{40}$'){throw 'Invalid commit reference'}
                        $tip=Invoke-GkGh @('api','--method','GET',"repos/$Repository/commits/$($branch.commit.sha)")
                        $date=[datetime]$tip.commit.committer.date
                        $report.branches+=@{name=$branch.name;tipAt=$date.ToString('o');inactive90Days=($date -lt $now.AddDays(-90));protected=$branch.protected;evidence=$tip.html_url};$report.coverage.completed++
                    }catch{$report.coverage.failed++;$report.status='UNKNOWN'}
                }
                if($report.coverage.omitted){$report.status='UNKNOWN'}
                $report.limitations+='Tip inactivity is not branch creation age or proof that deletion is safe. No branches modified.'
                return [pscustomobject]$report
            }
            $pages=Invoke-GkGh @('api','--method','GET','--paginate','--slurp',"repos/$Repository/pulls?state=open&per_page=100")
            $report.pullRequests=@(foreach($page in $pages){foreach($pr in $page){
                $age=[int]($now-[datetime]$pr.created_at).TotalDays
                [pscustomobject]@{repository=$Repository;number=$pr.number;url=$pr.html_url;ageDays=$age;stale=([datetime]$pr.updated_at -lt $now.AddDays(-30));draft=$pr.draft;merge='UNKNOWN';head=$pr.head.sha;blockers=@();nextAction='Inspect the linked PR; merge requirements may be UNKNOWN'}
            }})
            if($Mode -in @('ci','audit')){
                $checks=@()
                foreach($pr in $report.pullRequests){
                    try{
                        $detail=Invoke-GkGh @('api','--method','GET',"repos/$Repository/pulls/$($pr.number)")
                        $pr.merge=if($detail.mergeable -eq $false){'CONFLICT'}else{[string]$detail.mergeable_state}
                        if($detail.mergeable -eq $false){$pr.blockers+='GitHub mergeable=false: conflicts reported'}
                        if($detail.draft){$pr.blockers+='Draft PR: not ready for normal merge'}
                        if($detail.mergeable_state -eq 'blocked'){$pr.blockers+='GitHub reports blocked; specific branch/ruleset requirement UNKNOWN'}
                        $p=Invoke-GkGh @('api','--method','GET','--paginate','--slurp',"repos/$Repository/commits/$($pr.head)/check-runs?per_page=100")
                        foreach($page in $p){foreach($c in $page.check_runs){$checks += [pscustomobject]@{repository=$Repository;pr=$pr.number;name=$c.name;status=$c.status;conclusion=$c.conclusion;url=$c.html_url};if($c.conclusion -in @('failure','timed_out','cancelled','action_required')){$pr.blockers+='Unsuccessful check observed; requiredness UNKNOWN'}}}
                        $pr.blockers=@($pr.blockers|Select-Object -Unique)
                    }catch{$report.status='UNKNOWN';$report.limitations+='Some PR checks unavailable; results are partial.'}
                }
                $report.checks=$checks
            }
            if($Mode -eq 'audit'){
                try {$p=Invoke-GkGh @('api','--method','GET','--paginate','--slurp',"repos/$Repository/dependabot/alerts?state=open&per_page=100");$count=0;foreach($page in $p){$count+=@($page).Count};$report.security="Dependabot open alerts: $count (other security indicators UNKNOWN)"}catch{$report.limitations+='Security visibility unavailable; absence of access is not absence of alerts.'}
                if(Get-Command git -ErrorAction SilentlyContinue){
                    $local=& git rev-parse --show-toplevel 2>$null
                    if($LASTEXITCODE -eq 0){
                        $mapped=Invoke-GkGh @('repo','view','--json','nameWithOwner')
                        if($mapped.nameWithOwner -eq $Repository){$d=& git rev-list --left-right --count 'HEAD...@{upstream}' 2>$null;if($LASTEXITCODE -eq 0){$report.divergence="Cached upstream only (no fetch): $d"}}
                    }
                }
            }
            $report.limitations+='Branch age, branch protections, legacy commit statuses and verified backup coverage are not inferred. Merge state may be UNKNOWN; check linked PR.'
            if($report.status -eq 'OK'){$report.coverage.completed=1}else{$report.coverage.failed=1}
        }
    } catch {$report.status='UNKNOWN';$report.coverage.failed=[math]::Max(1,$report.coverage.failed);$report.limitations+=$_.Exception.Message}
    [pscustomobject]$report
}
function Invoke-GkGithub([string[]]$Words) {
    $mode=if($Words.Count){$Words[0]}else{'doctor'};$repo='';$json=$false;$limit=20
    for($i=1;$i -lt $Words.Count;$i++){
        if($Words[$i] -eq '--json'){$json=$true}
        elseif($Words[$i] -eq '--repo' -and $i+1 -lt $Words.Count){$repo=$Words[++$i]}
        elseif($Words[$i] -eq '--limit' -and $i+1 -lt $Words.Count){if(![int]::TryParse($Words[++$i],[ref]$limit) -or $limit -lt 1 -or $limit -gt 100){Say FAIL 'Use --limit 1..100';$script:Worst=64;return}}
        else {Say FAIL 'Usage: gk github repos|pr|ci|audit|doctor [--repo OWNER/REPO] [--json]';$script:Worst=64;return}
    }
    if($mode -notin @('repos','pr','ci','audit','doctor','portfolio','branches')){Say FAIL 'Unknown inspection. Run gk help github.';$script:Worst=64;return}
    $r=Get-GkGithubReport $mode $repo $limit
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport github $r $r.status 'GitHub GET via gh' 'Accessible data only; permissions/rate limits/portfolio caps may reduce coverage'}
    if($json){$r | ConvertTo-Json -Depth 10 | ForEach-Object { [Console]::WriteLine($_) }}else{
        Say $r.status "GitHub $mode | $($r.observedAt)"
        $r.repositories | Format-Table name,private,archived,url | Out-String | Write-Host
        $r.pullRequests | Format-Table number,ageDays,stale,merge,url | Out-String | Write-Host
        $r.checks | Format-Table pr,name,conclusion,url | Out-String | Write-Host
        $r.branches | Format-Table name,tipAt,inactive90Days,evidence | Out-String | Write-Host
        foreach($pr in $r.pullRequests){if($pr.blockers.Count){Say WARN "$($pr.url): $($pr.blockers -join '; '). $($pr.nextAction)"}}
        foreach($l in $r.limitations){Say INFO $l}
        if($mode -eq 'audit'){Say INFO "Security: $($r.security); backup: $($r.backup); divergence: $($r.divergence)"}
    }
    if($r.status -ne 'OK'){$script:Worst=2}
}
