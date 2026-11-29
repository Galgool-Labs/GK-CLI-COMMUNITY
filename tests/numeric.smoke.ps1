#Requires -Version 7
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. (Join-Path $root 'gk.ps1')
. (Join-Path $root 'modules/usage.ps1')
$checks=0
function Check($Name,$OK){if(!$OK){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
$large=[long]9007199254740993
Check 'sum above Double precision is exact Int64' ((Get-GkIntegerSum @($large,2L)) -ceq [long]9007199254740995)
$blocked=$false;try{Get-GkIntegerSum @([long]::MaxValue,1L)|Out-Null}catch{$blocked=$true}
Check 'Int64 total overflow refuses instead of wrapping' $blocked
$p=[pscustomobject]@{provider='codex';status='OK';coverage=@{};rows=@([pscustomobject]@{inputTokens=$large;outputTokens=102L;cacheReadTokens=0L;reasoningTokens=0L})}
$r=ConvertTo-GkReportData usage $p AGGREGATE
Check 'usage report preserves exact large counter' ($r.totals.inputTokens -ceq $large -and $r.totals.inputTokens -is [long])
Check 'unknown cache-write remains null' ($null -eq $r.totals.cacheWriteTokens)
$culture=[Globalization.CultureInfo]::CurrentCulture
$state=Get-GkEnvironment 'STATE_HOME';$prefix=if((Get-GkEdition) -eq 'Community'){'GKC_'}else{'GK_'}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-numeric-'+[guid]::NewGuid().ToString('N'))
try{
    [Environment]::SetEnvironmentVariable($prefix+'STATE_HOME',$fixture,'Process')
    foreach($name in @('en-GB','he-IL','de-DE')){
        [Globalization.CultureInfo]::CurrentCulture=$name
        Check "$name integer projection exact" ((Get-GkReportNumber $large) -ceq $large)
        Check "$name decimal projection invariant" ((Get-GkReportNumber ([decimal]1.5)) -ceq [decimal]1.5)
        Check "$name non-numeric values stay unknown" ($null -eq (Get-GkReportNumber 'NaN') -and $null -eq (Get-GkReportNumber $true) -and $null -eq (Get-GkReportNumber -1))
        $snapshot=New-GkSnapshot ([ordered]@{usage=@{status='OK';source='synthetic';coverage='fixture';data=$p}}) AGGREGATE
        $snapshot.capturedAt='2026-11-29T12:34:56.0000000+02:00'
        $saved=Save-GkSnapshot $snapshot
        $before=@(Get-ChildItem (Join-Path $fixture 'reports') -Filter '*.json').Count
        $script:Worst=0;Invoke-GkReports @('import',$saved.json) *> $null
        $latest=Get-ChildItem (Join-Path $fixture 'reports') -Filter '*.json'|Sort-Object LastWriteTimeUtc -Descending|Select-Object -First 1
        $imported=Get-Content $latest.FullName -Raw|ConvertFrom-Json
        Check "$name import preserves timestamp instant" ($script:Worst -eq 0 -and ([datetimeoffset]$imported.capturedAt).UtcDateTime -eq ([datetimeoffset]'2026-11-29T10:34:56Z').UtcDateTime -and @(Get-ChildItem (Join-Path $fixture 'reports') -Filter '*.json').Count -eq $before+1)
        Check "$name imported usage counter remains exact" ($imported.modules.usage.data[0].totals.inputTokens -ceq $large)
    }
}finally{
    [Globalization.CultureInfo]::CurrentCulture=$culture
    [Environment]::SetEnvironmentVariable($prefix+'STATE_HOME',$state,'Process')
    $resolved=[IO.Path]::GetFullPath($fixture)
    if($resolved.StartsWith([IO.Path]::GetTempPath()) -and (Split-Path $resolved -Leaf).StartsWith('gk-numeric-') -and (Test-Path $resolved)){Remove-Item -LiteralPath $resolved -Recurse -Force}
}
Write-Host "$checks integer/culture checks passed"
