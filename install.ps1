#Requires -Version 7
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$BinDirectory = (Join-Path $HOME '.local/bin'),
    [ValidateSet('User', 'None')][string]$PathMode = 'User',
    [string]$ExpectedVersion,
    [string]$CommandName,
    [ValidateSet('standalone','winget')][string]$InstallationManager='standalone'
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
Install-GkWindows -Repository $PSScriptRoot -BinDirectory $BinDirectory -PathMode $PathMode -ExpectedVersion $ExpectedVersion -CommandName $CommandName -InstallationManager $InstallationManager -WhatIf:$WhatIfPreference
