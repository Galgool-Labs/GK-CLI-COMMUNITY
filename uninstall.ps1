#Requires -Version 7
[CmdletBinding(SupportsShouldProcess)]
param([string]$BinDirectory = (Join-Path $HOME '.local/bin'), [string]$CommandName)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
Uninstall-GkWindows -Repository $PSScriptRoot -BinDirectory $BinDirectory -CommandName $CommandName -WhatIf:$WhatIfPreference
