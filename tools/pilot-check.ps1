#Requires -Version 7
[CmdletBinding()]
param([ValidatePattern('^[A-Za-z0-9_-]{1,24}$')][string]$Label='unspecified', [switch]$Save, [switch]$SkipTools)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. (Join-Path $root 'gk.ps1')
. (Join-Path $root 'modules/terminal.ps1')
. (Join-Path $root 'modules/installation.ps1')
. (Join-Path $root 'modules/updates.ps1')
$edition=Get-GkEdition;$command=Get-GkCommandName;$version=(Get-Content (Join-Path $root 'VERSION') -Raw).Trim()
$checks=[ordered]@{}
$found=Get-Command $command -ErrorAction SilentlyContinue | Select-Object -First 1
$checks.launcher='UNKNOWN';$installedVersion=$null
if($found){
    try{
        if($IsWindows){$state=Get-GkWindowsInstallState (Split-Path $found.Source) $command $edition;$m=$state.Manifest}
        elseif($IsLinux){$m=Assert-GkUnixOwnership $found.Source $root $command}
        else{$m=$null}
        $installedVersion=$m.version
        if($m -and $m.repository -ceq $root -and $m.version -ceq $version){$checks.launcher='OK'}else{$checks.launcher='WARN'}
    }catch{$checks.launcher='FAIL'}
}
$checks.configuration='OK'
try{$null=Get-GkConfig}catch{$checks.configuration='FAIL'}
$otherPrefix=if($edition -eq 'Private'){'GKC_'}else{'GK_'}
$otherName=if($edition -eq 'Private'){'GK-CLI-Community'}else{'GK-CLI'}
$peer=[Environment]::GetEnvironmentVariable($otherPrefix+'CONFIG_HOME','Process')
if(!$peer){$base=if($IsWindows){$env:LOCALAPPDATA}elseif($env:XDG_CONFIG_HOME){$env:XDG_CONFIG_HOME}else{Join-Path $HOME '.config'};$peer=Join-Path $base $(if($IsWindows){$otherName}else{$otherName.ToLowerInvariant()})}
$a=[IO.Path]::GetFullPath((Get-GkConfigRoot)).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$b=[IO.Path]::GetFullPath($peer).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$checks.configIsolation=if($a.StartsWith($b,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a,[StringComparison]::OrdinalIgnoreCase)){'FAIL'}else{'OK'}
$peerState=[Environment]::GetEnvironmentVariable($otherPrefix+'STATE_HOME','Process')
if(!$peerState){$peerState=if($IsWindows){Join-Path $peer 'state'}else{$base=if($env:XDG_STATE_HOME){$env:XDG_STATE_HOME}else{Join-Path $HOME '.local/state'};Join-Path $base $otherName.ToLowerInvariant()}}
$a=[IO.Path]::GetFullPath((Get-GkStateRoot)).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$b=[IO.Path]::GetFullPath($peerState).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$checks.stateIsolation=if($a.StartsWith($b,[StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a,[StringComparison]::OrdinalIgnoreCase)){'FAIL'}else{'OK'}
$cap=Get-GkCapabilities
$checks.terminal=if($cap.Adapter -eq 'none'){'N/A'}else{'INFO'}
$checks.github=if((Get-Command gh -ErrorAction SilentlyContinue) -and (Test-Path (Join-Path $root 'modules/github.ps1'))){'AVAILABLE_AUTH_UNVERIFIED'}else{'N/A'}
$usage=[ordered]@{}
foreach($provider in @('codex','claude')){
    $base=if($provider -eq 'codex'){if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}}else{if($env:CLAUDE_CONFIG_DIR){$env:CLAUDE_CONFIG_DIR}else{Join-Path $HOME '.claude'}}
    $dir=Join-Path $base $(if($provider -eq 'codex'){'sessions'}else{'projects'})
    $usage[$provider]=if(Test-Path -LiteralPath $dir -PathType Container){'SOURCE_PRESENT_NOT_READ'}else{'UNKNOWN'}
}
$tools=@();$checks.toolInventory=if($SkipTools){'SKIP'}else{'INFO'}
if(!$SkipTools){try{$tools=@(Get-GkUpdateInventory | Select-Object tool,installed,method,status)}catch{$checks.toolInventory='UNKNOWN'}}
$reportRoot=Join-Path (Get-GkStateRoot) 'pilot-reports'
$checks.reportStorage=if(Test-Path -LiteralPath $reportRoot){'PRESENT_NOT_WRITE_TESTED'}else{'NOT_CREATED'}
$report=[ordered]@{schemaVersion=1;observedAt=[datetime]::UtcNow.ToString('o');machineLabel=$Label;edition=$edition;command=$command;version=$version;installedVersion=$installedVersion;platform=(Get-GkPlatform);powerShell=$PSVersionTable.PSVersion.ToString();checks=$checks;terminalAdapter=$cap.Adapter;tools=$tools;usageSources=$usage;limitations=@('No raw logs, usernames, hostnames, paths, repository names or credentials included.','No GitHub authentication/API check, usage parsing, GUI launch or software update performed.','Linux native acceptance VERIFY. Report write occurs only with -Save.')}
$json=$report | ConvertTo-Json -Depth 8
if($Save){
    if($checks.configIsolation -eq 'FAIL' -or $checks.stateIsolation -eq 'FAIL'){throw 'Edition roots overlap; report saving refused. Correct edition-specific overrides.'}
    Assert-GkInstallPath $reportRoot
    [void][IO.Directory]::CreateDirectory($reportRoot)
    $file=Join-Path $reportRoot ('pilot-'+[datetime]::UtcNow.ToString('yyyyMMddTHHmmss')+'-'+[guid]::NewGuid().ToString('N')+'.json')
    [IO.File]::WriteAllText($file,$json,[Text.UTF8Encoding]::new($false))
    [Console]::Error.WriteLine("Saved sanitized report in $edition state/pilot-reports/$([IO.Path]::GetFileName($file))")
}
[Console]::WriteLine($json)
if(@($checks.Values | Where-Object {$_ -eq 'FAIL'}).Count){exit 1}
if($checks.launcher -ne 'OK'){exit 2}
exit 0
