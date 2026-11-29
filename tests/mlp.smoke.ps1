#Requires -Version 7
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. (Join-Path $root 'gk.ps1')
. (Join-Path $root 'modules/tools.ps1')
. (Join-Path $root 'modules/usage.ps1')
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-mlp-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $fixture
$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
$prefix=if((Get-GkEdition) -eq 'Community'){'GKC_'}else{'GK_'}
$previous=@{};foreach($name in @('CONFIG_HOME','STATE_HOME')){$previous[$name]=[Environment]::GetEnvironmentVariable($prefix+$name);[Environment]::SetEnvironmentVariable($prefix+$name,(Join-Path $fixture $name),'Process')}
try{
 $catalog=Get-GkToolCatalog
 Check '40 reviewed catalog entries' ($catalog.tools.Count -eq 40)
 Check 'six curated toolkits' ($catalog.toolkits.Count -eq 6)
 Check 'search finds capabilities' (@(Get-GkToolInventory -Query 'recursive text').id -contains 'ripgrep')
 Check 'known compromise is blocked' ((Get-GkToolTrust trivy 0.69.4).status -eq 'BLOCKED')
 Check 'unknown installed version is not certified safe' ((Get-GkToolTrust trivy).status -eq 'UNKNOWN')
 Check 'Gemini lifecycle caveat retained' (($catalog.tools|Where-Object id -eq gemini).lifecycle -eq 'RESTRICTED_ACCESS')
 Set-GkFavorite ripgrep
 Check 'favorite persisted locally' (@(Get-GkFavorites) -contains 'ripgrep')
 Set-GkFavorite ripgrep -Remove
 Check 'favorite removed independently' (@(Get-GkFavorites).Count -eq 0)
 $bad=Join-Path $fixture 'bad';$null=New-Item -ItemType Directory (Join-Path $bad 'config')
 $catalog.tools[0].execute='Write-Host injected';$catalog|ConvertTo-Json -Depth 10|Set-Content (Join-Path $bad 'config/tools.json')
 $script:GkRoot=$bad;$refused=$false;try{Get-GkToolCatalog}catch{$refused=$true}finally{$script:GkRoot=$root}
 Check 'arbitrary catalog command field rejected' $refused
 $refused=$false;try{Invoke-GkToolLaunch 'git;echo injected'}catch{$refused=$true}
 Check 'launch command injection refused without execution' $refused
 $payload=@{system=@{status='OK';source='<script>bad()</script>';coverage='fixture';data=@{platform='windows';powerShell='7.7.0';architecture='X64';driveCount=1;freeBytes=123;usedBytes=456;credential='SECRET_SENTINEL'}};github=@{status='OK';source='fixture';coverage='fixture';data=@{status='OK';mode='repos';repositories=@(@{name='sensitive/project';archived=$false});pullRequests=@();checks=@()}}}
 $snapshot=New-GkSnapshot $payload
 $serialized=$snapshot|ConvertTo-Json -Depth 20
 Check 'sanitized report drops private identifiers and unknown fields' ($serialized -notmatch 'sensitive/project|SECRET_SENTINEL|"credential"\s*:')
 $a=Save-GkSnapshot $snapshot (Join-Path $fixture 'reports');$b=Save-GkSnapshot $snapshot (Join-Path $fixture 'reports')
 Check 'unique output names and three formats' ($a.id -ne $b.id -and (Test-Path $a.html) -and (Test-Path $a.markdown))
 $html=Get-Content $a.html -Raw
 Check 'HTML has no executable script or remote assets' ($html -notmatch '<script>|<script |<img |<link |src=' -and $html -match '&lt;script&gt;' -and $html -match 'default-src')
 $before=Read-GkSnapshot $a.json;$after=Read-GkSnapshot $b.json
 Check 'same snapshot compares unchanged' (@(Compare-GkSnapshots $before $after|Where-Object changed).Count -eq 0)
 $after.modules.system.data=[ordered]@{usedBytes=456;freeBytes=123;driveCount=1;architecture='X64';powerShell='7.7.0';platform='windows'}
 Check 'object key order does not create false changes' (@(Compare-GkSnapshots $before $after|Where-Object changed).Count -eq 0)
 $import=Join-Path $fixture 'import.json'
 $malicious=@{schemaVersion=1;privacyProfile='PRIVATE';capturedAt='2026-01-01T00:00:00Z';modules=@{system=@{data=@{PersonalClientName=123;freeBytes=42;path='SECRET_SENTINEL'}}}}
 $malicious|ConvertTo-Json -Depth 10|Set-Content $import
 Invoke-GkReports @('import',$import)
 $imported=Get-ChildItem (Join-Path (Get-GkStateRoot) 'reports') -Filter '*.json'|Select-Object -First 1|Get-Content -Raw
 Check 'manual import removes arbitrary keys and text' ($imported -notmatch 'PersonalClientName|SECRET_SENTINEL' -and ($imported|ConvertFrom-Json).modules.system.data.freeBytes -eq 42)
 $after.modules.system.data.freeBytes=999
 Check 'changed measured value detected' (@(Compare-GkSnapshots $before $after|Where-Object changed).Count -eq 1)
 $after.privacyProfile='AGGREGATE';$refused=$false;try{Compare-GkSnapshots $before $after}catch{$refused=$true}
 Check 'incompatible privacy comparison refused' $refused
 $unknown=New-GkSnapshot @{github=@{status='UNKNOWN';source='fixture';coverage='denied';data=@{status='UNKNOWN';repositories=@();pullRequests=@();checks=@()}}}
 Check 'inaccessible repository count is null' ($null -eq $unknown.modules.github.data.repositoryCount)
 $script:GkLastReport=$snapshot
 function Get-GkSystemReport {throw 'Unexpected rescan'}
 $null=Save-GkSnapshot $script:GkLastReport (Join-Path $fixture 'cached')
 Check 'cached save does not rescan' (Test-Path (Join-Path $fixture 'cached'))
 $session=Join-Path $fixture 'sessions';$null=New-Item -ItemType Directory $session
 $lines=@(@{type='session_meta';payload=@{id='synthetic'}},@{type='turn_context';payload=@{model='gpt-test'}})
 1..98|ForEach-Object {$lines+=@{type='response_item';payload=@{content='SECRET_SENTINEL';type='message'}}}
 $lines+=@{type='event_msg';timestamp='2026-01-01T23:59:00Z';payload=@{type='token_count';info=@{total_token_usage=@{input_tokens=100;output_tokens=10;cached_input_tokens=20;reasoning_output_tokens=3}}}}
 $lines+=@{type='event_msg';timestamp='2026-01-02T00:01:00Z';payload=@{type='token_count';info=@{total_token_usage=@{input_tokens=150;output_tokens=30;cached_input_tokens=30;reasoning_output_tokens=4}}}}
 $lines|ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress}|Set-Content (Join-Path $session 'events.jsonl')
 Copy-Item (Join-Path $session 'events.jsonl') (Join-Path $session 'copy.jsonl')
 $r=Get-GkUsageReport codex $session
 Check 'normal non-usage records are not malformed' ($r.coverage.malformedJSON -eq 0 -and $r.coverage.invalidUsage -eq 0 -and $r.coverage.nonUsageEvents -eq 200)
 Check 'cumulative/copy dedup remains accurate' (($r.rows.inputTokens|Measure-Object -Sum).Sum -eq 150 -and $r.coverage.duplicates -eq 2)
 Check 'date attribution uses prior cumulative checkpoint' (($r.rows|Where-Object date -eq '2026-01-02').inputTokens -eq 50)
 Add-Content (Join-Path $session 'events.jsonl') '{malformed'
 $r=Get-GkUsageReport codex $session
 Check 'genuine malformed JSON counted separately' ($r.coverage.malformedJSON -eq 1 -and $r.status -eq 'UNKNOWN')
 Check 'usage projection never contains raw content' (($r|ConvertTo-Json -Depth 10) -notmatch 'SECRET_SENTINEL|synthetic|events.jsonl')
 $out=& pwsh -NoProfile -File (Join-Path $root 'gk.ps1') tools search git --json|Out-String
 Check 'noninteractive tool JSON survives router' (($out|ConvertFrom-Json).Count -gt 0)
 $out=& pwsh -NoProfile -File (Join-Path $root 'gk.ps1') reports capture --modules system|Out-String
 Check 'noninteractive report JSON survives router' (($out|ConvertFrom-Json).schemaVersion -eq 1)
 $null=& pwsh -NoProfile -File (Join-Path $root 'gk.ps1') usage sessions --from
 Check 'missing usage date value rejected' ($LASTEXITCODE -eq 64)
 Write-Host "$checks MLP catalog/report/usage checks passed"
}finally{
 foreach($name in $previous.Keys){[Environment]::SetEnvironmentVariable($prefix+$name,$previous[$name],'Process')}
 $full=[IO.Path]::GetFullPath($fixture);if($full.StartsWith([IO.Path]::GetTempPath()) -and (Split-Path $full -Leaf).StartsWith('gk-mlp-')){Remove-Item -LiteralPath $full -Recurse -Force}
}
exit 0
