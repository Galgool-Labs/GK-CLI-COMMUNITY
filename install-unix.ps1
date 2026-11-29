#Requires -Version 7
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$BinDirectory = (Join-Path $HOME '.local/bin'),
    [string]$ExpectedVersion,
    [switch]$MakeExecutable,
    [string]$CommandName
)
$ErrorActionPreference = 'Stop'
if (-not $IsLinux) { throw 'This installer targets Linux; use install.ps1 on Windows' }
$version = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'VERSION') -Raw).Trim()
if ($ExpectedVersion -and $version -cne $ExpectedVersion) { throw "Version mismatch: $version (expected $ExpectedVersion)" }
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
$CommandName=Resolve-GkLauncherName $PSScriptRoot $CommandName
$target = Join-Path $BinDirectory $CommandName
$previous=Assert-GkUnixOwnership $target $PSScriptRoot $CommandName
$pwshPath = (Get-Command pwsh -CommandType Application -ErrorAction Stop).Source
function Quote-Sh([string]$Value) { "'" + $Value.Replace("'", "'" + '"' + "'" + '"' + "'") + "'" }
$text = New-GkUnixLauncherText $PSScriptRoot $pwshPath $CommandName
if (Test-Path -LiteralPath $target) {
    $existing = [IO.File]::ReadAllText($target)
    if ($existing -notmatch '(?m)^# GK-CLI managed shim$') { throw 'Refusing to replace an unmanaged launcher' }
    if ($existing -ceq $text) { Write-Host 'Launcher already matches'; return }
}
if ($PSCmdlet.ShouldProcess($target, 'back up and install GK launcher')) {
    if (-not $MakeExecutable) { throw 'Pass -MakeExecutable to explicitly authorize the launcher execute bit; no changes made' }
    [void][IO.Directory]::CreateDirectory($BinDirectory)
    $backup=Join-Path $BinDirectory ('.'+$CommandName+'-backups/'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($backup)
    foreach($p in @($target,"$target.install.json")){if(Test-Path -LiteralPath $p){Copy-Item -LiteralPath $p -Destination (Join-Path $backup (Split-Path $p -Leaf))}}
    try {
        [IO.File]::WriteAllText($target, $text, [Text.UTF8Encoding]::new($false))
        & chmod u+x -- $target
        if ($LASTEXITCODE -ne 0) { throw 'Execute-bit assignment failed' }
        @{owner='GK-CLI/unix-v2';edition=(Get-GkEdition $PSScriptRoot);commandName=$CommandName;repository=$PSScriptRoot;version=$version;sha256=(Get-GkInstallHash $target)} | ConvertTo-Json | Set-Content -LiteralPath "$target.install.json" -Encoding utf8
    } catch {
        foreach($p in @($target,"$target.install.json")){$old=Join-Path $backup (Split-Path $p -Leaf);if(Test-Path -LiteralPath $old){Copy-Item -LiteralPath $old -Destination $p -Force}elseif(Test-Path -LiteralPath $p){[IO.File]::Delete($p)}}
        throw
    }
    Write-Host "Backup: $backup"
}
Write-Host "GK $version. Add $BinDirectory to PATH in your shell configuration if needed. No profile was modified."
