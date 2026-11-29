#Requires -Version 7
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'gk.ps1')
. (Join-Path (Split-Path $PSScriptRoot) 'modules/tools.ps1')
if(!$IsWindows){Write-Host 'SKIP mocked Windows installer';exit 0}
$script:installed=$false;$script:executed=0;$script:prompts=0;$script:spoof=$false;$script:confirmed=$true;$script:active=$false;$script:verified=$true;$script:interactive=$true;$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Get-GkAppxInventory { [pscustomobject]@{status='OK';packages=@([pscustomobject]@{Name='Microsoft.UI.Xaml.2.8';Version='8.2306.22001.0'})} }
function Get-Command {
 param($Name,$CommandType,$ErrorAction)
 if($Name -eq 'winget'){return [pscustomobject]@{Source='Invoke-FixtureInstall'}}
 if($Name -eq 'wt.exe'){return $null}
 Microsoft.PowerShell.Core\Get-Command -Name $Name -ErrorAction SilentlyContinue
}
function Invoke-GkWingetRead {
 param([string[]]$Arguments)
 if($Arguments[0] -eq 'source'){return (@{Name='winget';Arg=$(if($script:spoof){'https://example.invalid'}else{'https://cdn.winget.microsoft.com/cache'});Type='Microsoft.PreIndexed.Package';Identifier='Microsoft.Winget.Source_8wekyb3d8bbwe'}|ConvertTo-Json)}
 '[Microsoft.WindowsTerminal] 1.25.3131.0 Microsoft Corporation MIT msix https://github.com/microsoft/terminal/releases/download/v1.25.3131.0/Microsoft.WindowsTerminal_1.25.3131.0_8wekyb3d8bbwe.msixbundle 86DA5797D0CD1C5FB6F93391517EE13B4FAD546C8AA31C7CD46D26684DD6D72F'
}
function Test-GkInteractive {$script:interactive}
function Read-Host {param($Prompt);$script:prompts++;if($script:confirmed){'INSTALL'}else{'cancel'}}
function Get-Process {param($Name,$ErrorAction);if($script:active){[pscustomobject]@{Id=42}}}
function Get-GkToolVersion {param($Name);if($script:verified){'1.25.3131.0'}else{'UNKNOWN'}}
function Invoke-FixtureInstall {
 if(($args -join ' ') -ne 'install --id Microsoft.WindowsTerminal --exact --source winget --version 1.25.3131.0 --scope user --no-upgrade --skip-dependencies --disable-interactivity'){throw 'Unexpected install argv'}
 $script:executed++;$global:LASTEXITCODE=0
}
$p=Get-GkInstallPlan terminal
Check 'fixed verified package is plannable' ($p.status -eq 'READY' -and $p.publisher -eq 'Microsoft Corporation')
Invoke-GkInstallBatch @('terminal')
Check 'preview never installs or prompts' ($script:executed -eq 0 -and $script:prompts -eq 0)
$script:spoof=$true;$p=Get-GkInstallPlan terminal
Check 'spoofed source fails closed' ($p.status -ne 'READY')
$script:spoof=$false
Check 'discovery-only tool has no executable plan' ((Get-GkInstallPlan git).arguments.Count -eq 0)
$script:interactive=$false;Invoke-GkInstallBatch @('terminal') -Apply
Check 'noninteractive apply never installs' ($script:executed -eq 0 -and $script:prompts -eq 0)
$script:interactive=$true;$script:confirmed=$false;Invoke-GkInstallBatch @('terminal') -Apply
Check 'declined consent does not install' ($script:executed -eq 0)
$script:confirmed=$true;$script:prompts=0;Invoke-GkInstallBatch @('terminal','git','terminal') -Apply
Check 'one consent for deduplicated reviewed batch' ($script:executed -eq 1 -and $script:prompts -eq 1)
Check 'successful command verified against version' ($script:GkLastReport.modules.updates.data[0].status -eq 'OK')
$script:verified=$false;Invoke-GkInstallBatch @('terminal') -Apply
Check 'unverified version cannot claim success' ($script:GkLastReport.modules.updates.data[0].status -eq 'UNKNOWN')
$script:active=$true;Invoke-GkInstallBatch @('terminal') -Apply
Check 'active process deferred without termination' ($script:executed -eq 2)
$refused=$false;try{Invoke-GkInstallBatch @('terminal;echo injected') -Apply}catch{$refused=$true}
Check 'unknown injected selection refused' ($refused -and $script:executed -eq 2)
Write-Host "$checks mocked install checks passed; no third-party installation occurred"
exit 0
