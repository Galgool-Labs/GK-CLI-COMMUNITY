#Requires -Version 7
[CmdletBinding(SupportsShouldProcess)]
param([string]$BinDirectory = (Join-Path $HOME '.local/bin'), [string]$CommandName,
 [ValidateSet('standalone','winget')][string]$InstallationManager='standalone')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
Uninstall-GkWindows -Repository $PSScriptRoot -BinDirectory $BinDirectory -CommandName $CommandName -InstallationManager $InstallationManager -WhatIf:$WhatIfPreference
