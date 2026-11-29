# Local projection only: no raw records, content, paths or identities leave this parser.
function Get-GkUsageKey([string]$Value) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Value))).Substring(0,16).ToLowerInvariant()
}
function Get-GkCounter($Value) {
    $n=0L
    if($null -eq $Value){return 0L}
    if(![long]::TryParse([string]$Value,[ref]$n) -or $n -lt 0){throw 'Invalid numeric usage counter'}
    return $n
}
function Get-GkUsageReport([string]$Provider,[string]$Root,[string]$Period='sessions') {
    $result=[ordered]@{schemaVersion=1;provider=$Provider;observedAt=[datetime]::UtcNow.ToString('o');status='UNKNOWN';rows=@();notes=@();estimatedApiCost=$null;subscriptionQuota=$null;actualCharges=$null;approvalCount=$null}
    if(!(Test-Path -LiteralPath $Root -PathType Container)){$result.notes+='Usage source missing. No zero-usage claim.';return [pscustomobject]$result}
    $events=@{};$bad=0;$unknown=0
    $coverage=[ordered]@{files=0;unreadableFiles=0;lines=0;nonUsageEvents=0;malformedJSON=0;invalidUsage=0;unavailableUsage=0;duplicates=0;recognizedEvents=0;resets=0}
    foreach($file in Get-ChildItem -LiteralPath $Root -Filter '*.jsonl' -File -Recurse){
        if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
        $coverage.files++
        $session='';$model='UNKNOWN'
        try{
            foreach($line in [IO.File]::ReadLines($file.FullName)){
                $coverage.lines++
                if([string]::IsNullOrWhiteSpace($line)){$coverage.nonUsageEvents++;continue}
                try{$r=$line | ConvertFrom-Json -AsHashtable -ErrorAction Stop}catch{$coverage.malformedJSON++;$bad++;continue}
                if($r -isnot [Collections.IDictionary]){$coverage.nonUsageEvents++;continue}
                try{
                    if($Provider -eq 'codex'){
                        if($r.type -eq 'session_meta'){$session=[string]$r.payload.id;$coverage.nonUsageEvents++;continue}
                        if($r.type -eq 'turn_context'){$model=[string]$r.payload.model;$coverage.nonUsageEvents++;continue}
                        if($r.type -ne 'event_msg' -or $r.payload.type -ne 'token_count'){$coverage.nonUsageEvents++;continue}
                        $u=$r.payload.info.total_token_usage
                        if(!$session -or $u -isnot [Collections.IDictionary] -or !$u.ContainsKey('input_tokens') -or !$u.ContainsKey('output_tokens')){$unknown++;$coverage.unavailableUsage++;continue}
                        # Cumulative values are retained as checkpoints, never summed directly.
                        $key="codex|$session|$($r.timestamp)"
                        $v=@((Get-GkCounter $u.input_tokens),(Get-GkCounter $u.output_tokens),(Get-GkCounter $u.cached_input_tokens),0L,(Get-GkCounter $u.reasoning_output_tokens))
                    }else{
                        if($r.type -ne 'assistant' -or !$r.message.usage){$coverage.nonUsageEvents++;continue}
                        $session=[string]$r.sessionId;$model=[string]$r.message.model;$u=$r.message.usage
                        if(!$session -or !$r.message.id -or $u -isnot [Collections.IDictionary] -or !$u.ContainsKey('input_tokens') -or !$u.ContainsKey('output_tokens')){$unknown++;$coverage.unavailableUsage++;continue}
                        $key="claude|$session|$($r.message.id)"
                        $v=@((Get-GkCounter $u.input_tokens),(Get-GkCounter $u.output_tokens),(Get-GkCounter $u.cache_read_input_tokens),(Get-GkCounter $u.cache_creation_input_tokens),0L)
                    }
                    # ConvertFrom-Json may materialize ISO strings as DateTime. Never
                    # round-trip those through a locale-dependent string (day/month swap).
                    $stamp=if($r.timestamp -is [datetimeoffset]){$r.timestamp.UtcDateTime}elseif($r.timestamp -is [datetime]){$r.timestamp.ToUniversalTime()}else{[datetimeoffset]::Parse([string]$r.timestamp,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeUniversal).UtcDateTime}
                    if($Provider -eq 'codex'){$key="codex|$session|$($stamp.ToString('o'))"}
                    # Strict model label: arbitrary raw text must not become exported content.
                    $safeModel=if($model -match '^(gpt|o[134]|claude|codex)[a-zA-Z0-9._:-]{0,75}$'){$model}else{'UNKNOWN'}
                    if($events.ContainsKey($key)){
                        $coverage.duplicates++
                        for($j=0;$j -lt 5;$j++){$events[$key].values[$j]=[math]::Max($events[$key].values[$j],$v[$j])}
                    }else{$events[$key]=@{session=(Get-GkUsageKey "$Provider|$session");model=$safeModel;time=$stamp;values=$v}}
                    $coverage.recognizedEvents++
                }catch{$bad++;$coverage.invalidUsage++}
            }
        }catch{$bad++;$coverage.unreadableFiles++}
    }
    $rows=@();$prev=@{}
    foreach($e in $events.Values | Sort-Object time){
        $v=@($e.values)
        if($Provider -eq 'codex'){
            if(!$prev.ContainsKey($e.session)){$prev[$e.session]=@(0L,0L,0L,0L,0L)}
            $old=$prev[$e.session]
            if($v[0] -lt $old[0] -or $v[1] -lt $old[1]){$unknown++;$coverage.resets++;continue}
            for($j=0;$j -lt 5;$j++){$v[$j]=[math]::Max(0L,$e.values[$j]-$old[$j])}
            $prev[$e.session]=@($e.values)
        }
        if(($v | Measure-Object -Sum).Sum -eq 0){continue}
        $rows += [pscustomobject]@{session=$e.session;date=$e.time.ToString('yyyy-MM-dd');model=$e.model;inputTokens=$v[0];outputTokens=$v[1];cacheReadTokens=$v[2];cacheWriteTokens=$(if($Provider -eq 'claude'){$v[3]}else{$null});reasoningTokens=$(if($Provider -eq 'codex'){$v[4]}else{$null})}
    }
    $cutoff=switch($Period){'today'{[datetime]::UtcNow.Date};'week'{[datetime]::UtcNow.Date.AddDays(-6)};'month'{[datetime]::new([datetime]::UtcNow.Year,[datetime]::UtcNow.Month,1)};default{[datetime]::MinValue}}
    $result.rows=@($rows | Where-Object {[datetime]$_.date -ge $cutoff})
    $result.coverage=$coverage
    if($events.Count -and !$bad -and !$unknown){$result.status='OK'}
    $result.notes+= "UTC dates. Normal non-usage events: $($coverage.nonUsageEvents); malformed JSON: $($coverage.malformedJSON); invalid usage: $($coverage.invalidUsage); unreadable files: $($coverage.unreadableFiles); unavailable/reset: $unknown. Totals cover observed records only."
    $result.notes+='Codex cache-read is part of input; reasoning is part of output. Claude cache counters are separate. Never add subset counters twice.'
    $result.notes+='First cumulative checkpoint is assigned to its observed date; earlier daily attribution may be incomplete. Copied session/message IDs are deduplicated. Subagents with distinct IDs remain separate.'
    $result.notes+='Project attribution, approval counts, prices, quotas and actual charges UNKNOWN. No pricing download or conversation export.'
    [pscustomobject]$result
}
function Get-GkUsageRoot([string]$Provider){
    if($Provider -eq 'codex'){return Join-Path $(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}) 'sessions'}
    Join-Path $(if($env:CLAUDE_CONFIG_DIR){$env:CLAUDE_CONFIG_DIR}else{Join-Path $HOME '.claude'}) 'projects'
}
function Get-GkAllUsage([string]$Period='sessions'){
    $providers=@(foreach($name in @('codex','claude')){Get-GkUsageReport $name (Get-GkUsageRoot $name) $Period})
    [pscustomobject]@{schemaVersion=1;status=$(if(@($providers|Where-Object status -ne 'OK').Count){'UNKNOWN'}else{'OK'});providers=$providers;coverage='All supported local providers; missing sources remain UNKNOWN. Other providers are discovery-only.'}
}
function Invoke-GkUsage([string[]]$Words){
    $mode=if($Words.Count){$Words[0]}else{'sessions'};$provider='all';$root='';$format='text';$from='';$to=''
    for($i=1;$i -lt $Words.Count;$i++){
        switch($Words[$i]){
            '--provider' {if(++$i -ge $Words.Count){$script:Worst=64;return};$provider=$Words[$i]}
            '--root' {if(++$i -ge $Words.Count){$script:Worst=64;return};$root=$Words[$i]}
            '--json' {$format='json'}
            '--csv' {$format='csv'}
            '--from' {if(++$i -ge $Words.Count){Say FAIL '--from needs YYYY-MM-DD';$script:Worst=64;return};$from=$Words[$i]}
            '--to' {if(++$i -ge $Words.Count){Say FAIL '--to needs YYYY-MM-DD';$script:Worst=64;return};$to=$Words[$i]}
            default {Say FAIL 'Unknown usage option. Run gk help usage.';$script:Worst=64;return}
        }
    }
    if($provider -notin @('all','codex','claude') -or $mode -notin @('sessions','today','week','month','models','doctor')){Say UNKNOWN 'Unsupported usage provider or report. Use all|codex|claude and sessions|today|week|month|models|doctor.';$script:Worst=64;return}
    if($provider -eq 'all' -and $root){Say FAIL '--root requires an explicit --provider codex|claude';$script:Worst=64;return}
    try{foreach($date in @($from,$to)){if($date){$null=[datetime]::ParseExact($date,'yyyy-MM-dd',[Globalization.CultureInfo]::InvariantCulture)}};if($from -and $to -and $from -gt $to){throw 'range'}}catch{Say FAIL 'Use valid --from/--to YYYY-MM-DD with from <= to';$script:Worst=64;return}
    $names=if($provider -eq 'all'){@('codex','claude')}else{@($provider)}
    if($mode -eq 'doctor'){foreach($name in $names){$p=if($root){$root}else{Get-GkUsageRoot $name};Say $(if(Test-Path -LiteralPath $p){'INFO'}else{'UNKNOWN'}) "$name source $(if(Test-Path -LiteralPath $p){'present; content not scanned'}else{'missing'}). Run sessions explicitly to read numeric metadata."};return}
    $reports=@(foreach($name in $names){
        $p=if($root){$root}else{Get-GkUsageRoot $name};$one=Get-GkUsageReport $name $p $mode
        # Compute cumulative deltas before filtering dates, preserving prior checkpoint context.
        $one.rows=@($one.rows|Where-Object {(!$from -or $_.date -ge $from) -and (!$to -or $_.date -le $to)})
        $one
    })
    $r=if($provider -eq 'all'){[pscustomobject]@{schemaVersion=1;status=$(if(@($reports|Where-Object status -ne 'OK').Count){'UNKNOWN'}else{'OK'});providers=$reports}}else{$reports[0]}
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport usage $r $r.status 'Local provider JSONL projection' 'Partial observed numeric usage; no billing/quota inference'}
    switch($format){
        'json' {$r | ConvertTo-Json -Depth 8 | ForEach-Object { [Console]::WriteLine($_) }}
        'csv' {$rows=@(foreach($one in $reports){$one.rows|Select-Object @{n='provider';e={$one.provider}},@{n='status';e={$one.status}},*});$rows|ConvertTo-Csv -NoTypeInformation|ForEach-Object {[Console]::WriteLine($_)};if(!$rows.Count){[Console]::Error.WriteLine('UNKNOWN: no exportable observations')}}
        default {
          foreach($r in $reports){
            Say $r.status "$($r.provider) $mode | $($r.rows.Count) observed usage records | $(@($r.rows.session | Select-Object -Unique).Count) sessions"
            $group=if($mode -eq 'sessions'){'session'}elseif($mode -eq 'models'){'model'}else{'date'}
            $index=0
            $r.rows | Group-Object $group | ForEach-Object {$index++;[pscustomobject]@{group=$(if($group -eq 'session'){"$($r.provider) session $index"}else{$_.Name});input=($_.Group.inputTokens|Measure-Object -Sum).Sum;output=($_.Group.outputTokens|Measure-Object -Sum).Sum;cacheRead=($_.Group.cacheReadTokens|Measure-Object -Sum).Sum;cacheWrite=$(if($r.provider -eq 'claude'){($_.Group.cacheWriteTokens|Measure-Object -Sum).Sum}else{'UNKNOWN'})}} | Format-Table | Out-String | Write-Host
            foreach($n in $r.notes){Say INFO $n}
          }
        }
    }
    if(@($reports|Where-Object status -ne 'OK').Count){$script:Worst=2}
}
