#Requires -Version 7
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'gk.ps1')
. (Join-Path (Split-Path $PSScriptRoot) 'modules/terminal.ps1')
$checks = 0
function Check([string]$Name, [bool]$OK) { if (-not $OK) { throw "FAIL $Name" }; $script:checks++; Write-Host "PASS $Name" }
$config = Read-GkJson (Join-Path (Split-Path $PSScriptRoot) 'config/shared.json')
$config.projects = @{
    GENERAL = @{title='GENERAL';color='#0078D4';directory=$PSScriptRoot}
    CODEX = @{title='CODEX';color='#16A34A';directory=(Split-Path $PSScriptRoot)}
    CLAUDE = @{title='CLAUDE';color='#F97316';directory=$PSScriptRoot}
}
$config.workspaces = @{ demo = @('GENERAL','CODEX','CLAUDE') }
$cap = [pscustomobject]@{ Adapter='windows-terminal'; Apps=@{'wt.exe'='fake-wt.exe'} }
$plan = New-GkWorkspaceStartInfo $cap $config 'demo'
$arguments = @($plan.ArgumentList)
Check 'single window identifier' (@($arguments | Where-Object { $_ -eq '-w' }).Count -eq 1)
Check 'unique named window cannot target current/last' ($arguments[1] -match '^gk-[0-9a-f]{32}$')
Check 'three new-tab commands' (@($arguments | Where-Object { $_ -eq 'new-tab' }).Count -eq 3)
Check 'two internally generated command separators' (@($arguments | Where-Object { $_ -eq ';' }).Count -eq 2)
Check 'no implicit agent command' (-not ($arguments -contains '-Command'))
Check 'three profile-free shells' (@($arguments | Where-Object { $_ -eq '-NoProfile' }).Count -eq 3)
foreach ($name in @('GENERAL','CODEX','CLAUDE')) {
    Check "$name tab title" ($arguments -contains $name)
    Check "$name tab color" ($arguments -contains $config.projects[$name].color)
    Check "$name working directory" ($arguments -contains $config.projects[$name].directory)
}
Check 'new invocation uses fresh window' ((New-GkWorkspaceStartInfo $cap $config 'demo').ArgumentList[1] -ne $arguments[1])
$config.projects.CLAUDE.directory = Join-Path $PSScriptRoot 'missing-directory'
$rejected = $false
try { $null = New-GkWorkspaceStartInfo $cap $config 'demo' } catch { $rejected = $true }
Check 'invalid last tab fails whole plan before launch' $rejected
$rejected = $false
try { $null = New-GkWorkspaceStartInfo ([pscustomobject]@{Adapter='gnome-terminal'}) $config 'demo' } catch { $rejected = $true }
Check 'unsupported grouped adapter refused' $rejected
Write-Host "$checks workspace checks passed; no processes launched"
exit 0
