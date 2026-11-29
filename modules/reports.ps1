# One capture, multiple offline renderers. No renderer executes captured content.
function Get-GkReportKey([string]$Text){[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).Substring(0,12).ToLowerInvariant()}
function Get-GkReportNumber($Value){
    if($null -eq $Value -or $Value -is [bool]){return $null}
    [decimal]$n=0
    $text=[Convert]::ToString($Value,[Globalization.CultureInfo]::InvariantCulture)
    if(![decimal]::TryParse($text,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$n) -or $n -lt 0){return $null}
    if($n -eq [decimal]::Truncate($n) -and $n -le [long]::MaxValue){return [long]$n}
    return $n
}
function ConvertTo-GkReportData([string]$Module,$Data,[string]$Privacy='SANITIZED'){
    switch($Module){
        'system' {return [ordered]@{platform=$Data.platform;powerShell=$Data.powerShell;architecture=$Data.architecture;driveCount=$Data.driveCount;freeBytes=$Data.freeBytes;usedBytes=$Data.usedBytes}}
        'updates' {return @($Data | Select-Object tool,installed,available,method,status,before,after,result)}
        'tools' {return @($Data | Select-Object id,category,installed,version,method,status,trust,integration)}
        'github' {
            $repos=@($Data.repositories);$prs=@($Data.pullRequests);$checks=@($Data.checks)
            $r=[ordered]@{status=$Data.status;repositoryCount=$(if($Data.status -eq 'OK' -and $Data.mode -in @('repos','portfolio')){$repos.Count}else{$null});observedRepositories=$repos.Count;observedOpenPRs=$prs.Count;observedChecks=$checks.Count;observedBranches=@($Data.branches|Where-Object {$null -ne $_}).Count;coverage=$Data.coverage}
            if($Privacy -ne 'AGGREGATE'){
                $r.repositories=@(foreach($x in $repos){@{repository=$(if($Privacy -eq 'PRIVATE'){$x.name}else{'repo-'+(Get-GkReportKey $x.name)});archived=$x.archived}})
                $r.pullRequests=@(foreach($x in $prs){@{repository=$(if($Privacy -eq 'PRIVATE'){$x.repository}else{'repo-'+(Get-GkReportKey ([string]$x.repository))});number=$x.number;ageDays=$x.ageDays;stale=$x.stale;merge=$x.merge}})
                $r.checks=@(foreach($x in $checks){@{pr=$x.pr;status=$x.status;conclusion=$x.conclusion}})
            };return $r
        }
        'usage' {
            $providers=if($Data.providers){@($Data.providers)}else{@($Data)}
            return @(foreach($p in $providers){
                $rows=@($p.rows);$totals=@{}
                foreach($field in @('inputTokens','outputTokens','cacheReadTokens','cacheWriteTokens','reasoningTokens')){
                    $values=@($rows | Where-Object {$null -ne $_.$field} | ForEach-Object {$_.$field})
                    $totals[$field]=if($values.Count){Get-GkIntegerSum $values}else{$null}
                }
                $r=[ordered]@{provider=$p.provider;status=$p.status;coverage=$p.coverage;observedRecords=$rows.Count;totals=$totals;actualCharges=$null;quota=$null}
                if($Privacy -ne 'AGGREGATE'){$r.rows=@(foreach($x in $rows){@{session=$x.session;date=$x.date;model=$x.model;inputTokens=$x.inputTokens;outputTokens=$x.outputTokens;cacheReadTokens=$x.cacheReadTokens;cacheWriteTokens=$x.cacheWriteTokens;reasoningTokens=$x.reasoningTokens}})}
                $r
            })
        }
        'backup' {return [ordered]@{receiptAvailable=$Data.receiptAvailable;files=$Data.files;copied=$Data.copied;failed=$Data.failed;receiptClaimsVerified=$Data.receiptClaimsVerified;independentVerification='UNKNOWN'}}
        default {throw 'Unsupported snapshot module'}
    }
}
function New-GkSnapshot([Collections.IDictionary]$Modules,[ValidateSet('PRIVATE','SANITIZED','AGGREGATE')][string]$Privacy='SANITIZED'){
    $items=[ordered]@{}
    foreach($name in $Modules.Keys){
        $entry=$Modules[$name]
        $items[$name]=[ordered]@{status=$entry.status;source=$entry.source;coverage=$entry.coverage;data=(ConvertTo-GkReportData $name $entry.data $Privacy)}
    }
    [pscustomobject][ordered]@{schemaVersion=1;capturedAt=[datetimeoffset]::Now.ToString('o');timezone=[TimeZoneInfo]::Local.Id;productVersion=(Get-Content (Join-Path $script:GkRoot 'VERSION') -Raw).Trim();edition=(Get-GkEdition);privacyProfile=$Privacy;modules=$items;limitations=@('Observed data only; inaccessible data is UNKNOWN, never a zero-health claim.','No prompts, raw session lines, credentials, local paths or automatic uploads.','SANITIZED pseudonyms are not guaranteed anonymous. PRIVATE can include repository names.','Backup receipts are recorded claims, not fresh verification of destination files.')}
}
function Set-GkContextReport([string]$Module,$Data,[string]$Status='OK',[string]$Source='local',[string]$Coverage='observed'){
    # Cache projected values only. Raw records or executable update arguments are never retained.
    $script:GkLastReport=New-GkSnapshot ([ordered]@{$Module=@{status=$Status;source=$Source;coverage=$Coverage;data=$Data}})
}
function Get-GkSystemReport {
    # The built-in Temp: drive aliases an existing volume; counting it would double free/used bytes.
    $drives=@(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | Where-Object {$null -ne $_.Free -and $_.Name -ne 'Temp'})
    [pscustomobject]@{platform=(Get-GkPlatform);powerShell=$PSVersionTable.PSVersion.ToString();architecture=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString();driveCount=$(if($drives.Count){$drives.Count}else{$null});freeBytes=$(if($drives.Count){Get-GkIntegerSum $drives.Free}else{$null});usedBytes=$(if($drives.Count){Get-GkIntegerSum $drives.Used}else{$null})}
}
function Get-GkSnapshot([string[]]$Names=@('system'),[string]$Privacy='SANITIZED',[string]$Repository='',[string]$Receipt=''){
    $modules=[ordered]@{}
    foreach($name in $Names | Select-Object -Unique){
        if($name -notin @('system','updates','github','usage','backup','tools')){throw 'Unknown module. Use system,updates,github,usage,backup,tools.'}
        $entry=@{status='OK';source='local';coverage='observed';data=$null}
        try{switch($name){
            'system' {$entry.data=Get-GkSystemReport}
            'updates' {. (Join-Path $PSScriptRoot 'updates.ps1');$entry.data=@(Get-GkUpdateInventory);$entry.coverage='Local inventory; no available-version scan'}
            'tools' {. (Join-Path $PSScriptRoot 'tools.ps1');$entry.data=@(Get-GkToolInventory);$entry.coverage='PATH presence; versions unknown unless safely available'}
            'github' {. (Join-Path $PSScriptRoot 'github.ps1');$entry.data=Get-GkGithubReport $(if($Repository){'audit'}else{'repos'}) $Repository;$entry.status=$entry.data.status;$entry.source='GitHub GET via gh';$entry.coverage='Permissions and API coverage may be partial'}
            'usage' {. (Join-Path $PSScriptRoot 'usage.ps1');$entry.data=Get-GkAllUsage;$entry.status=$entry.data.status;$entry.coverage='Supported local Codex/Claude schemas only'}
            'backup' {
                $entry.status='UNKNOWN';$entry.data=@{receiptAvailable=$false;files=$null;copied=$null;failed=$null;receiptClaimsVerified=$null}
                if($Receipt){
                    if((Get-Item -LiteralPath $Receipt).Length -gt 5MB){throw 'Receipt too large'}
                    $r=Get-Content -LiteralPath $Receipt -Raw|ConvertFrom-Json
                    if($r.Tool -ne 'GK-CLI verified backup/transfer'){throw 'Unsupported backup receipt'}
                    $entry.data=@{receiptAvailable=$true;files=$r.Files;copied=$r.Copied;failed=$r.Failed;receiptClaimsVerified=$r.AllVerified};$entry.coverage='Receipt only; destination not rescanned'
                }
            }
        }}catch{$entry.status='UNKNOWN';$entry.coverage='Unavailable; run the module doctor for local details';$entry.data=$null}
        $modules[$name]=$entry
    }
    $snapshot=New-GkSnapshot $modules $Privacy;$script:GkLastReport=$snapshot;return $snapshot
}
function Save-GkSnapshot($Snapshot,[string]$Directory=''){
    if(!$Snapshot -or $Snapshot.schemaVersion -ne 1){throw 'No compatible captured report. Run reports capture or a report-producing command first.'}
    if(!$Directory){$Directory=Join-Path (Get-GkStateRoot) 'reports'}
    . (Join-Path $PSScriptRoot 'installation.ps1');Assert-GkInstallPath ([IO.Path]::GetFullPath($Directory))
    $null=New-Item -ItemType Directory -Path $Directory -Force
    $stem='snapshot-'+[datetime]::UtcNow.ToString('yyyyMMddTHHmmssfff')+'-'+[guid]::NewGuid().ToString('N')
    $json=$Snapshot|ConvertTo-Json -Depth 20
    $encoded=[Net.WebUtility]::HtmlEncode($json)
    $html='<!doctype html><html lang="en"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''"><title>GK snapshot</title><style>body{font:16px system-ui;max-width:1000px;margin:2em auto;padding:1em}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#eee;padding:1em}</style><h1>GK snapshot</h1><p>Offline, read-only evidence. UNKNOWN means insufficient coverage.</p><pre>'+$encoded+'</pre></html>'
    $md="# GK snapshot`n`nOffline captured evidence; no rescan. UNKNOWN is not zero.`n`n"+ (($json -split "`n"|ForEach-Object {'    '+$_}) -join "`n")
    foreach($format in @('json','html','md')){$text=switch($format){'json'{$json};'html'{$html};'md'{$md}};[IO.File]::WriteAllText((Join-Path $Directory "$stem.$format"),$text,[Text.UTF8Encoding]::new($false))}
    [pscustomobject]@{id=$stem;json=(Join-Path $Directory "$stem.json");html=(Join-Path $Directory "$stem.html");markdown=(Join-Path $Directory "$stem.md")}
}
function Read-GkSnapshot([string]$Path){
    if((Get-Item -LiteralPath $Path).Length -gt 5MB){throw 'Snapshot exceeds 5 MB limit'}
    $r=Get-Content -LiteralPath $Path -Raw|ConvertFrom-Json -AsHashtable -Depth 24
    if($r.schemaVersion -ne 1 -or $r.privacyProfile -notin @('PRIVATE','SANITIZED','AGGREGATE') -or $r.modules -isnot [Collections.IDictionary]){throw 'Incompatible snapshot schema/profile'}
    if($r.modules.Count -gt 6){throw 'Unexpected module count'}
    foreach($name in $r.modules.Keys){if($name -notin @('system','updates','github','usage','backup','tools')){throw 'Unsupported snapshot module'}}
    return $r
}
function ConvertTo-GkCanonicalReport($Value){
    if($Value -is [Collections.IDictionary]){$r=[ordered]@{};foreach($key in @($Value.Keys|Sort-Object)){$r[$key]=ConvertTo-GkCanonicalReport $Value[$key]};return $r}
    if($Value -is [pscustomobject]){return ConvertTo-GkCanonicalReport ($Value|ConvertTo-Json -Depth 24|ConvertFrom-Json -AsHashtable)}
    if($Value -is [array]){return ,@($Value|ForEach-Object {ConvertTo-GkCanonicalReport $_})}
    return $Value
}
function Compare-GkSnapshots($Before,$After){
    if($Before.schemaVersion -ne $After.schemaVersion -or $Before.privacyProfile -ne $After.privacyProfile){throw 'Compare snapshots with matching schema and privacy profile'}
    $a=@($Before.modules.Keys|Sort-Object);$b=@($After.modules.Keys|Sort-Object)
    if(($a -join ',') -cne ($b -join ',')){throw 'Compare snapshots with matching modules'}
    foreach($name in $a){
        $old=$Before.modules[$name];$new=$After.modules[$name]
        [pscustomobject]@{module=$name;beforeStatus=$old.status;afterStatus=$new.status;changed=((ConvertTo-GkCanonicalReport $old.data|ConvertTo-Json -Depth 20 -Compress) -cne (ConvertTo-GkCanonicalReport $new.data|ConvertTo-Json -Depth 20 -Compress));before=$old.data;after=$new.data}
    }
}
function Invoke-GkReports([string[]]$Words){
    try{
        $verb=if($Words.Count){$Words[0]}else{'history'}
        switch($verb){
            'capture' {
                $names=@('system');$privacy='SANITIZED';$repo='';$receipt='';$save=$false
                for($i=1;$i -lt $Words.Count;$i++){switch($Words[$i]){
                    '--modules' {$names=$Words[++$i].Split(',')};'--privacy' {$privacy=$Words[++$i]};'--repo' {$repo=$Words[++$i]};'--receipt' {$receipt=$Words[++$i]};'--save' {$save=$true};default{throw 'Unknown report option'}
                }}
                if($privacy -notin @('PRIVATE','SANITIZED','AGGREGATE')){throw 'Use PRIVATE, SANITIZED or AGGREGATE'}
                $r=Get-GkSnapshot $names $privacy $repo $receipt
                if($save){Save-GkSnapshot $r | Format-List|Out-String|Write-Host}else{$r|ConvertTo-Json -Depth 20|ForEach-Object { [Console]::WriteLine($_) }}
            }
            'save' {Save-GkSnapshot $script:GkLastReport | Format-List|Out-String|Write-Host}
            'history' {Get-ChildItem (Join-Path (Get-GkStateRoot) 'reports') -Filter 'snapshot-*.json' -ErrorAction SilentlyContinue|Select-Object Name,LastWriteTime,Length|Format-Table|Out-String|Write-Host}
            'compare' {if($Words.Count -ne 3){throw 'Usage: reports compare BEFORE.json AFTER.json'};Compare-GkSnapshots (Read-GkSnapshot $Words[1]) (Read-GkSnapshot $Words[2])|ConvertTo-Json -Depth 20|ForEach-Object { [Console]::WriteLine($_) }}
            'import' {
                if($Words.Count -ne 2){throw 'Usage: reports import FILE.json'}
                $r=Read-GkSnapshot $Words[1]
                # Manual cross-machine import is deliberately aggregate-only. Import numeric
                # fields through a recursive numeric projection; no supplied text/identities.
                function Convert-GkImportedNumbers($Value){
                    if($Value -is [Collections.IDictionary]){$out=[ordered]@{};foreach($key in $Value.Keys){if($key -cin @('driveCount','freeBytes','usedBytes','repositoryCount','observedRepositories','observedOpenPRs','observedChecks','observedRecords','coverage','totals','inputTokens','outputTokens','cacheReadTokens','cacheWriteTokens','reasoningTokens','requested','completed','failed','omitted','files','copied','lines','unreadableFiles','nonUsageEvents','malformedJSON','invalidUsage','unavailableUsage','duplicates','recognizedEvents','resets')){$out[$key]=Convert-GkImportedNumbers $Value[$key]}};return $out}
                    if($Value -is [array]){return ,@($Value|ForEach-Object {Convert-GkImportedNumbers $_})}
                    Get-GkReportNumber $Value
                }
                # ConvertFrom-Json may yield DateTime; never re-parse it through the current culture (day/month swap).
                $modules=[ordered]@{};foreach($name in $r.modules.Keys){$modules[$name]=@{status='UNKNOWN';source='manual numeric import';coverage='Imported claims; not independently verified';data=(Convert-GkImportedNumbers $r.modules[$name].data)}}
                $safe=[pscustomobject]@{schemaVersion=1;capturedAt=$(if($r.capturedAt -is [datetimeoffset]){$r.capturedAt}elseif($r.capturedAt -is [datetime]){[datetimeoffset]$r.capturedAt}else{[datetimeoffset]::Parse([string]$r.capturedAt,[Globalization.CultureInfo]::InvariantCulture)}).ToString('o');timezone='UNKNOWN';productVersion='UNKNOWN';edition=(Get-GkEdition);privacyProfile='AGGREGATE';modules=$modules;limitations=@('Imported numeric evidence only. Text/identifiers removed. Values not independently verified.')}
                Save-GkSnapshot $safe | Format-List|Out-String|Write-Host
            }
            default {throw 'Use reports capture|save|history|compare|import. Export by manually copying saved files.'}
        }
    }catch{Say FAIL $_.Exception.Message;$script:Worst=1}
}
