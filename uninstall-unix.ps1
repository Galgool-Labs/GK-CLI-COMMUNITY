#Requires -Version 7
[CmdletBinding(SupportsShouldProcess)]
param([string]$BinDirectory = (Join-Path $HOME '.local/bin'), [string]$CommandName)
$ErrorActionPreference = 'Stop'
if (-not $IsLinux) { throw 'This uninstaller targets Linux; use uninstall.ps1 on Windows' }
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
$CommandName=Resolve-GkLauncherName $PSScriptRoot $CommandName
$target = Join-Path $BinDirectory $CommandName
$manifest=Assert-GkUnixOwnership $target $PSScriptRoot $CommandName
if($manifest -and $manifest.repository -cne $PSScriptRoot){throw 'Use the owning checkout to uninstall'}
if (-not (Test-Path -LiteralPath $target)) { Write-Host 'No launcher installed'; return }
function Quote-Sh([string]$Value) { "'" + $Value.Replace("'", "'" + '"' + "'" + '"' + "'") + "'" }
$scriptPath = Quote-Sh (Join-Path $PSScriptRoot 'gk.ps1')
$text = [IO.File]::ReadAllText($target)
# Accept the generated wrapper only, pointing to this exact checkout.
$pattern = '\A#!/bin/sh\n# GK-CLI managed shim\n# Edition: (Private|Community)\nexport GK_LAUNCHER_NAME=''gkc?'' GK_LAUNCHER_EDITION=''\1''\nexec [^\r\n]+ -NoLogo -NoProfile -File ' + [regex]::Escape($scriptPath) + ' "\$@"\n\z'
if ($text -cnotmatch $pattern) { throw 'User-owned or other-checkout launcher preserved' }
if ($PSCmdlet.ShouldProcess($target, 'back up and remove matching GK launcher')) {
    $backup=Join-Path $BinDirectory ('.'+$CommandName+'-backups/'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($backup)
    [IO.File]::Copy($target, (Join-Path $backup $CommandName))
    [IO.File]::Copy("$target.install.json", (Join-Path $backup "$CommandName.install.json"))
    [IO.File]::Delete($target)
    [IO.File]::Delete("$target.install.json")
}
Write-Host 'PATH, profiles and configuration preserved.'
