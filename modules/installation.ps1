# Installation functions are separately testable; fixture mode never writes user PATH.
. (Join-Path $PSScriptRoot 'edition.ps1')
function Assert-GkInstallPath([string]$Path) {
    if (-not [IO.Path]::IsPathFullyQualified($Path) -or $Path -match '[\x00-\x1f]') { throw 'Installation paths must be absolute and contain no control characters' }
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item = Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked installation path refused: $cursor" }
        }
        $cursor = Split-Path -Parent $cursor
    }
}
function Get-GkInstallHash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash }
function ConvertTo-GkShellArgument([string]$Value) { "'" + $Value.Replace("'", "'" + '"' + "'" + '"' + "'") + "'" }
function New-GkUnixLauncherText([string]$Repository, [string]$Runtime, [string]$CommandName) {
    $edition=Get-GkEdition $Repository
    "#!/bin/sh`n# GK-CLI managed shim`n# Edition: $edition`nexport GK_LAUNCHER_NAME='$CommandName' GK_LAUNCHER_EDITION='$edition'`nexec $(ConvertTo-GkShellArgument $Runtime) -NoLogo -NoProfile -File $(ConvertTo-GkShellArgument (Join-Path $Repository 'gk.ps1')) " + '"$@"' + "`n"
}
function Assert-GkUnixOwnership([string]$Target, [string]$Repository, [string]$CommandName) {
    Assert-GkInstallPath $Target
    $edition=Get-GkEdition $Repository
    $manifestPath="$Target.install.json"
    Assert-GkInstallPath $manifestPath
    if(Test-Path -LiteralPath $manifestPath){
        $m=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        if($m.owner -cne 'GK-CLI/unix-v2' -or $m.edition -cne $edition -or $m.commandName -cne $CommandName -or !(Test-Path -LiteralPath $Target) -or $m.sha256 -cne (Get-GkInstallHash $Target)){throw 'Other-edition, unmanaged or modified Unix launcher preserved'}
        return $m
    }
    if(Test-Path -LiteralPath $Target){throw 'Legacy/unmanaged Unix launcher preserved. Inspect and migrate manually; no ownership assumed.'}
    return $null
}
function Get-GkAppendedPath([AllowNull()][string]$Existing, [string]$Directory) {
    foreach ($part in ($Existing -split ';')) {
        if ($part.Trim().Trim('"').TrimEnd('\', '/') -ieq $Directory.TrimEnd('\', '/')) { return $Existing }
        $comparison = [Environment]::ExpandEnvironmentVariables($part.Trim().Trim('"')).TrimEnd('\', '/')
        if ($comparison -ieq $Directory.TrimEnd('\', '/')) { return $Existing }
    }
    if (-not $Existing) { return $Directory }
    if ($Existing.EndsWith(';')) { return $Existing + $Directory }
    return $Existing + ';' + $Directory
}
function Get-GkWindowsInstallState([string]$BinDirectory, [ValidateSet('gk','gkc')][string]$CommandName='gk', [ValidateSet('Private','Community')][string]$Edition='Private') {
    Assert-GkInstallPath $BinDirectory
    $paths = @{}
    foreach ($name in @('gk.ps1', 'gk.cmd', 'gk.install.json', 'gk.exe', 'gk.bat', 'gk.com')) {
        $paths[$name] = Join-Path $BinDirectory ($CommandName + $name.Substring(2))
        Assert-GkInstallPath $paths[$name]
        if (Test-Path -LiteralPath $paths[$name] -PathType Container) { throw "Launcher path is a directory: $name" }
    }
    foreach ($name in @('gk.exe', 'gk.bat', 'gk.com')) {
        if (Test-Path -LiteralPath $paths[$name]) { throw "User-owned launcher collision: $name" }
    }
    $manifest = $null; $legacy = $null
    if (Test-Path -LiteralPath $paths['gk.install.json']) {
        $manifest = Get-Content -LiteralPath $paths['gk.install.json'] -Raw | ConvertFrom-Json -ErrorAction Stop
        $owner = if ($Edition -eq 'Community') { 'GK-CLI-Community/launcher-v2' } else { 'GK-CLI/launcher-v2' }
        $actualEdition = if ($manifest.edition) { $manifest.edition } elseif (Test-Path -LiteralPath (Join-Path $manifest.repository 'gk.ps1')) { Get-GkEdition $manifest.repository } else { throw 'Cannot verify legacy edition; retain its original checkout before updating.' }
        if ($actualEdition -cne $Edition) { throw 'Another edition owns this launcher; use its independent command name.' }
        if (($manifest.owner -cne $owner -and -not (!$manifest.edition -and $manifest.owner -ceq 'GK-CLI/launcher-v2')) -or $manifest.schemaVersion -ne 1) { throw 'Unrecognized installation manifest' }
        if ($manifest.commandName -and $manifest.commandName -cne $CommandName) { throw 'Launcher name/ownership mismatch' }
        foreach ($name in @('gk.ps1', 'gk.cmd')) {
            if (-not (Test-Path -LiteralPath $paths[$name]) -or $manifest.hashes.$name -cne (Get-GkInstallHash $paths[$name])) { throw 'Launcher ownership or integrity mismatch' }
        }
    } else {
        if (Test-Path -LiteralPath $paths['gk.ps1']) { throw 'User-owned gk.ps1 preserved' }
        if (Test-Path -LiteralPath $paths['gk.cmd']) {
            if ($Edition -ne 'Private' -or $CommandName -ne 'gk') { throw 'Unowned or other-edition launcher preserved' }
            $text = [IO.File]::ReadAllText($paths['gk.cmd'])
            $pattern = '\A@echo off\r?\nrem GK-CLI managed shim\. Re-run install\.ps1 after moving this repository\.\r?\n"[^"\r\n]+" -NoProfile -File "(?<script>[^"\r\n]+\\gk\.ps1)" %\*\r?\nexit /b %ERRORLEVEL%\r?\n?\z'
            if ($text -notmatch $pattern) { throw 'User-owned gk.cmd preserved' }
            $legacy = $Matches.script
        }
    }
    [pscustomobject]@{ Manifest = $manifest; LegacyScript = $legacy; Paths = $paths; CommandName=$CommandName; Edition=$Edition }
}
function Save-GkInstallSnapshot([string]$BinDirectory, $State, [AllowNull()][string]$UserPath) {
    $root = Join-Path $BinDirectory ('.'+$State.CommandName+'-backups'); Assert-GkInstallPath $root
    $snapshot = Join-Path $root ([guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($snapshot)
    foreach ($name in @('gk.ps1', 'gk.cmd', 'gk.install.json')) {
        if (Test-Path -LiteralPath $State.Paths[$name]) { [IO.File]::Copy($State.Paths[$name], (Join-Path $snapshot $name)) }
    }
    if ($null -ne $UserPath) { [IO.File]::WriteAllText((Join-Path $snapshot 'user-path.txt'), $UserPath, [Text.UTF8Encoding]::new($false)) }
    return $snapshot
}
function Restore-GkInstallSnapshot([string]$Snapshot, $State) {
    foreach ($name in @('gk.ps1', 'gk.cmd', 'gk.install.json')) {
        $source = Join-Path $Snapshot $name
        if (Test-Path -LiteralPath $source) { [IO.File]::Copy($source, $State.Paths[$name], $true) }
        elseif ([IO.File]::Exists($State.Paths[$name])) { [IO.File]::Delete($State.Paths[$name]) }
    }
}
function Install-GkWindows {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$BinDirectory,
        [ValidateSet('User','None')][string]$PathMode = 'User', [string]$ExpectedVersion, [string]$CommandName,
        [ValidateSet('standalone','winget')][string]$InstallationManager='standalone')
    if (-not $IsWindows) { throw 'Windows installer unavailable on this platform' }
    Assert-GkInstallPath $Repository
    $Repository = [IO.Path]::GetFullPath($Repository)
    $BinDirectory = [IO.Path]::GetFullPath($BinDirectory)
    $CommandName = Resolve-GkLauncherName $Repository $CommandName
    $edition = Get-GkEdition $Repository
    $state = Get-GkWindowsInstallState $BinDirectory $CommandName $edition
    if ($state.Manifest.manager -and $state.Manifest.manager -ne 'standalone' -and $state.Manifest.manager -cne $InstallationManager) { throw 'Package-manager-owned installation; update with its existing package manager.' }
    if (Test-Path -LiteralPath (Join-Path $Repository 'DISTRIBUTION.json')) { throw 'System-package payload cannot be installed as a standalone launcher.' }
    $scriptPath = Join-Path $Repository 'gk.ps1'
    foreach ($relative in @('gk.ps1','launchers/gk.ps1','launchers/gk.cmd','VERSION')) {
        $path = Join-Path $Repository $relative
        Assert-GkInstallPath $path
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Release file missing: $path" }
    }
    $version = ([IO.File]::ReadAllText((Join-Path $Repository 'VERSION'))).Trim()
    if ($ExpectedVersion -and $version -cne $ExpectedVersion) { throw "Version mismatch: $version (expected $ExpectedVersion)" }
    $runtime = (Get-Process -Id $PID).Path
    $text = [IO.File]::ReadAllText((Join-Path $Repository 'launchers/gk.ps1'))
    $cmdText = [IO.File]::ReadAllText((Join-Path $Repository 'launchers/gk.cmd')).Replace("`r`n", "`n").Replace("`n", "`r`n")
    $cmdText = $cmdText.Replace('%~dp0gk.ps1', "%~dp0$CommandName.ps1")
    $oldPath = $null; $newPath = $null
    if ($PathMode -eq 'User') {
        if ($BinDirectory.Contains(';')) { throw 'Semicolon directory cannot be represented in PATH; use -PathMode None and invoke by path' }
        $oldPath = [Environment]::GetEnvironmentVariable('Path','User')
        $newPath = Get-GkAppendedPath $oldPath $BinDirectory
    }
    $same = $state.Manifest -and $state.Manifest.manager -ceq $InstallationManager -and $state.Manifest.repository -ceq $Repository -and $state.Manifest.runtime -ceq $runtime -and $state.Manifest.version -ceq $version -and
        [IO.File]::ReadAllText($state.Paths['gk.ps1']) -ceq $text -and [IO.File]::ReadAllText($state.Paths['gk.cmd']) -ceq $cmdText
    if ($same -and ($PathMode -eq 'None' -or $oldPath -ceq $newPath)) { Write-Host "GK $version already installed; no changes"; return }
    Write-Host "Install GK $version from $Repository to $BinDirectory (PATH: $PathMode)"
    if (-not $PSCmdlet.ShouldProcess($BinDirectory, 'back up and install GK launchers')) { return }
    [void][IO.Directory]::CreateDirectory($BinDirectory)
    $lockPath = Join-Path $BinDirectory ('.'+$CommandName+'-install.lock'); Assert-GkInstallPath $lockPath
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    $stage = Join-Path $BinDirectory ('.gk-stage-' + [guid]::NewGuid().ToString('N'))
    $snapshot = $null; $mutation = $false
    try {
        $state = Get-GkWindowsInstallState $BinDirectory $CommandName $edition
        if ($state.Manifest.manager -and $state.Manifest.manager -ne 'standalone' -and $state.Manifest.manager -cne $InstallationManager) { throw 'Package-manager ownership changed; operation refused.' }
        [void][IO.Directory]::CreateDirectory($stage)
        [IO.File]::WriteAllText((Join-Path $stage 'gk.ps1'), $text, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $stage 'gk.cmd'), $cmdText, [Text.UTF8Encoding]::new($false))
        $hashes = @{}
        foreach ($name in @('gk.ps1','gk.cmd')) { $hashes[$name] = Get-GkInstallHash (Join-Path $stage $name) }
        $owner = if ($edition -eq 'Community') { 'GK-CLI-Community/launcher-v2' } else { 'GK-CLI/launcher-v2' }
        $manifest = [ordered]@{owner=$owner;schemaVersion=1;edition=$edition;commandName=$CommandName;repository=$Repository;runtime=$runtime;version=$version;hashes=$hashes;manager=$InstallationManager}
        [IO.File]::WriteAllText((Join-Path $stage 'gk.install.json'), ($manifest | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
        $snapshot = Save-GkInstallSnapshot $BinDirectory $state $oldPath
        $mutation = $true
        foreach ($name in @('gk.ps1','gk.cmd','gk.install.json')) { [IO.File]::Move((Join-Path $stage $name), $state.Paths[$name], $true) }
        if ($PathMode -eq 'User' -and $oldPath -cne $newPath) {
            if ([Environment]::GetEnvironmentVariable('Path','User') -cne $oldPath) { throw 'User PATH changed concurrently; retry' }
            [Environment]::SetEnvironmentVariable('Path',$newPath,'User')
        }
        Write-Host "Installed GK $version; backup: $snapshot. Open a new shell for PATH changes."
    } catch {
        if ($mutation) { Restore-GkInstallSnapshot $snapshot $state }
        throw
    } finally {
        try {
            foreach ($name in @('gk.ps1','gk.cmd','gk.install.json')) { [IO.File]::Delete((Join-Path $stage $name)) }
            if ([IO.Directory]::Exists($stage)) { [IO.Directory]::Delete($stage) }
        } finally { $lock.Dispose() }
    }
}
function Uninstall-GkWindows {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$BinDirectory, [string]$CommandName,
        [ValidateSet('standalone','winget')][string]$InstallationManager='standalone')
    if (-not $IsWindows) { throw 'Windows uninstaller unavailable on this platform' }
    $CommandName = Resolve-GkLauncherName $Repository $CommandName
    $edition = Get-GkEdition $Repository
    $state = Get-GkWindowsInstallState $BinDirectory $CommandName $edition
    $scriptPath = Join-Path ([IO.Path]::GetFullPath($Repository)) 'gk.ps1'
    if ($state.Manifest.manager -and $state.Manifest.manager -ne 'standalone' -and $state.Manifest.manager -cne $InstallationManager) { throw 'Use the owning package manager to uninstall this launcher.' }
    if (($state.Manifest -and $state.Manifest.repository -cne [IO.Path]::GetFullPath($Repository)) -or
        ($state.LegacyScript -and $state.LegacyScript -cne $scriptPath)) { throw 'Launcher targets another checkout; use that checkout to uninstall' }
    if (-not $state.Manifest -and -not $state.LegacyScript) { Write-Host 'No managed launcher installed'; return }
    if (-not $PSCmdlet.ShouldProcess($BinDirectory, 'back up and remove matching managed GK launchers')) { return }
    $lockPath = Join-Path $BinDirectory ('.'+$CommandName+'-install.lock'); Assert-GkInstallPath $lockPath
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $latest = Get-GkWindowsInstallState $BinDirectory $CommandName $edition
        if (($latest.Manifest | ConvertTo-Json -Compress) -cne ($state.Manifest | ConvertTo-Json -Compress) -or $latest.LegacyScript -cne $state.LegacyScript) { throw 'Launcher changed concurrently; retry' }
        $snapshot = Save-GkInstallSnapshot $BinDirectory $state $null
        try { foreach ($name in @('gk.ps1','gk.cmd','gk.install.json')) { [IO.File]::Delete($state.Paths[$name]) } }
        catch { Restore-GkInstallSnapshot $snapshot $state; throw }
        Write-Host "Removed matching launchers; backup: $snapshot. PATH, profiles and configuration preserved."
    } finally { $lock.Dispose() }
}
