#Requires -Version 7
# Default: prepare/preview only. -Launch is reserved for explicit owner approval.
[CmdletBinding()]
param(
    [switch]$Launch,
    [string]$FixtureRoot = (Join-Path (Split-Path $PSScriptRoot) '.acceptance/loop02')
)
$ErrorActionPreference = 'Stop'
$repository = Split-Path $PSScriptRoot
. (Join-Path $repository 'gk.ps1')
. (Join-Path $repository 'modules/terminal.ps1')
Assert-GkPlainPath $FixtureRoot
$marker = Join-Path $FixtureRoot 'GK-DEMO-OWNED'
if (Test-Path -LiteralPath $FixtureRoot) {
    if (-not (Test-Path -LiteralPath $marker) -or [IO.File]::ReadAllText($marker) -cne 'GK-CLI demo v1') {
        throw 'Existing unowned demonstration directory; choose a new fixture root'
    }
} else {
    [void][IO.Directory]::CreateDirectory($FixtureRoot)
    [IO.File]::WriteAllText($marker, 'GK-CLI demo v1')
}
$shared = @{
    schemaVersion = 1; modules = @{ terminal = $true }
    projects = [ordered]@{
        GENERAL = @{ title = 'GENERAL'; color = '#0078D4' }
        CODEX = @{ title = 'CODEX'; color = '#16A34A' }
        CLAUDE = @{ title = 'CLAUDE'; color = '#F97316' }
    }
    workspaces = @{ 'owner-demo' = @('GENERAL', 'CODEX', 'CLAUDE') }
}
$local = @{ schemaVersion = 1; projects = @{} }
foreach ($name in $shared.projects.Keys) {
    $directory = Join-Path $FixtureRoot ("עבודה " + $name)
    Assert-GkPlainPath $directory
    [void][IO.Directory]::CreateDirectory($directory)
    $local.projects[$name] = @{ directory = $directory }
}
foreach ($item in @(@{Name='shared.json';Value=$shared}, @{Name='machine.json';Value=$local})) {
    $path = Join-Path $FixtureRoot $item.Name
    Assert-GkPlainPath $path
    [IO.File]::WriteAllText($path, ($item.Value | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
}
$saved = @{}
foreach ($name in @('GKC_CONFIG_HOME', 'GKC_STATE_HOME', 'GKC_SHARED_CONFIG', 'GKC_CLI_CONFIG')) {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name)
}
try {
    $env:GKC_CONFIG_HOME = $FixtureRoot; $env:GKC_STATE_HOME = Join-Path $FixtureRoot 'state'
    $env:GKC_SHARED_CONFIG = $null; $env:GKC_CLI_CONFIG = $null
    $config = Get-GkConfig
    $cap = Get-GkCapabilities
    if ($cap.Adapter -ne 'windows-terminal') { throw 'Windows Terminal required for this demonstration' }
    $plan = New-GkWorkspaceStartInfo $cap $config 'owner-demo'
    [pscustomobject]@{
        executable = $plan.FileName
        arguments = @($plan.ArgumentList)
        configRoot = $FixtureRoot
        launchesAgents = $false
        mutatesTerminalSettings = $false
    } | ConvertTo-Json -Depth 5 | Write-Output
    if ($Launch) {
        if (Test-IsElevated) { throw 'Run the approved demonstration from a non-elevated shell' }
        [void][Diagnostics.Process]::Start($plan)
        Write-Host 'Requested one new window with three ordinary shells; leave it open for owner inspection.'
    } else { Write-Host 'PREVIEW ONLY: no GUI launched. -Launch requires explicit owner approval.' }
} finally {
    foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
}
