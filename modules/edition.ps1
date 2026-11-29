# Identity comes from the reviewed source snapshot, not a user preference.
function Get-GkEdition([string]$Repository = (Split-Path $PSScriptRoot)) {
    if (Test-Path -LiteralPath (Join-Path $Repository 'COMMUNITY') -PathType Leaf) { return 'Community' }
    return 'Private'
}
function Get-GkEditionName([string]$Repository = (Split-Path $PSScriptRoot)) {
    if ((Get-GkEdition $Repository) -eq 'Community') { return 'GK-CLI-Community' }
    return 'GK-CLI'
}
function Get-GkEnvironment([string]$Name) {
    $prefix = if ((Get-GkEdition) -eq 'Community') { 'GKC_' } else { 'GK_' }
    [Environment]::GetEnvironmentVariable($prefix + $Name, 'Process')
}
function Resolve-GkLauncherName([string]$Repository, [string]$CommandName) {
    $edition = Get-GkEdition $Repository
    if (!$CommandName) { $CommandName = if ($edition -eq 'Community') { 'gkc' } else { 'gk' } }
    if ($CommandName -notin @('gk','gkc') -or ($edition -eq 'Private' -and $CommandName -ne 'gk')) { throw 'Private uses gk; Community uses gkc (or explicit standalone gk).' }
    return $CommandName
}
function Get-GkCommandName {
    if ($env:GK_LAUNCHER_EDITION -eq (Get-GkEdition) -and $env:GK_LAUNCHER_NAME -in @('gk','gkc')) { return $env:GK_LAUNCHER_NAME }
    Resolve-GkLauncherName (Split-Path $PSScriptRoot) ''
}
