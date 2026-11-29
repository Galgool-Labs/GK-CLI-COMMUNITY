#Requires -Version 7
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'gk.ps1')
. (Join-Path (Split-Path $PSScriptRoot) 'modules/updates.ps1')
$script:executed=0;$script:version='1.0.0';$script:active=$false
function Get-GkUpdateInventory {param([switch]$Online);[pscustomobject]@{tool='claude';installed='1.0.0';available='1.1.0';method='npm';status='UPDATE';executable='Invoke-FixtureUpdate';arguments=@('safe');processes=@('fixture');note='synthetic'}}
function Get-GkToolVersion {param($Name);$script:version}
function Invoke-FixtureUpdate {param($Arg);if($Arg -ne 'safe'){throw 'wrong argv'};$script:executed++;$script:version='1.1.0';$global:LASTEXITCODE=0}
function Get-Process {param($Name,$ErrorAction);if($script:active){[pscustomobject]@{Id=42}}}
function Get-GkProcessCommNames {}
function Test-GkInteractive {$true}
function Read-Host {param($Prompt);'UPDATE'}
Invoke-GkUpdateCenter @('--scan','--select','claude','--apply')
if($script:executed -ne 1 -or $script:Worst -ne 0){throw 'selected confirmed batch failed'}
Write-Host 'PASS selected batch and before-after verification'
$script:active=$true
Invoke-GkUpdateCenter @('--scan','--select','claude','--apply')
if($script:executed -ne 1){throw 'active process was updated'}
Write-Host 'PASS active process defers updates'
function Test-GkInteractive {$false}
Invoke-GkUpdateCenter @('--scan','--select','claude','--apply')
if($script:executed -ne 1){throw 'noninteractive update occurred'}
Write-Host 'PASS noninteractive updates refuse without blocking'
function Test-GkInteractive {$true}
function Read-Host {param($Prompt);'cancel'}
Invoke-GkUpdateCenter @('--scan','--select','claude','--apply')
if($script:executed -ne 1){throw 'cancelled update occurred'}
Write-Host 'PASS declined confirmation makes no changes'
$script:active=$false
function Read-Host {param($Prompt);'UPDATE'}
function Invoke-FixtureUpdate {param($Arg);$global:LASTEXITCODE=-1978335226}
$script:Worst=0
Invoke-GkUpdateCenter @('--scan','--select','claude','--apply')
if($script:Worst -ne 1){throw 'failed updater claimed success'}
Write-Host 'PASS failure is not reported as version success'
exit 0
