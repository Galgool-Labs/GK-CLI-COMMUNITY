#Requires -Version 7
# Native Linux installer and portability regressions. Fixture-only: never touches the user's bin, PATH or profile.
$ErrorActionPreference = 'Stop'
if (-not $IsLinux) { Write-Host 'SKIP Linux installer tests'; exit 0 }
$repoRoot = Split-Path $PSScriptRoot
. (Join-Path $repoRoot 'modules/installation.ps1')
$checks = 0
$edition = Get-GkEdition $repoRoot
$cmd = if ($edition -eq 'Community') { 'gkc' } else { 'gk' }
$prefix = if ($edition -eq 'Community') { 'GKC_' } else { 'GK_' }
function Check([string]$Name, [bool]$OK) {
    if (-not $OK) { throw "FAIL $Name" }
    $script:checks++; Write-Host "PASS $Name"
}
function Reject([string]$Name, [scriptblock]$Action) {
    $refused = $false
    try { & $Action *>&1 | Out-Null } catch { $refused = $true }
    Check $Name $refused
}
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('gk-linux-' + [guid]::NewGuid().ToString('N'))
$pathBefore = $env:PATH
try {
    # Shell-hostile and Unicode characters exercise launcher quoting.
    $releaseA = Join-Path $fixture 'גרסה A $(x) `y` apostrophe'''
    $releaseB = Join-Path $fixture 'גרסה B space'
    $bin = Join-Path $fixture 'כלים bin'
    $files = Get-ChildItem -LiteralPath $repoRoot -Recurse -File -Force | Where-Object { $_.FullName -notmatch '[/\\]\.git([/\\]|$)' }
    $releaseC = Join-Path $fixture 'גרסה C corrupted'
    foreach ($release in @($releaseA, $releaseB, $releaseC)) {
        foreach ($file in $files) {
            $target = Join-Path $release ([IO.Path]::GetRelativePath($repoRoot, $file.FullName))
            [void][IO.Directory]::CreateDirectory((Split-Path $target))
            Copy-Item -LiteralPath $file.FullName -Destination $target
        }
    }
    'test-A' | Set-Content -LiteralPath (Join-Path $releaseA 'VERSION')
    'test-B' | Set-Content -LiteralPath (Join-Path $releaseB 'VERSION')
    'test-C' | Set-Content -LiteralPath (Join-Path $releaseC 'VERSION')
    # A damaged release: the installer itself is intact, but the entry point cannot run.
    'exit 3' | Set-Content -LiteralPath (Join-Path $releaseC 'gk.ps1')
    $installC = Join-Path $releaseC 'install-unix.ps1'
    $installA = Join-Path $releaseA 'install-unix.ps1'; $installB = Join-Path $releaseB 'install-unix.ps1'
    $launcher = Join-Path $bin $cmd; $manifestPath = "$launcher.install.json"

    Reject 'install without execute-bit consent refuses' { & $installA -BinDirectory $bin -CommandName $cmd }
    Check 'refused install leaves no launcher' (-not (Test-Path -LiteralPath $launcher))
    & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable -WhatIf *>&1 | Out-Null
    Check 'install dry-run creates no launcher' (-not (Test-Path -LiteralPath $launcher))
    Reject 'version mismatch fails before mutation' { & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable -ExpectedVersion wrong }

    Reject 'damaged release fails validation on a fresh install' { & $installC -BinDirectory $bin -CommandName $cmd -MakeExecutable }
    Check 'failed fresh install leaves no launcher, manifest or stage file' (-not (Test-Path -LiteralPath $launcher) -and -not (Test-Path -LiteralPath $manifestPath) -and -not @(Get-ChildItem -LiteralPath $bin -Filter "$cmd.*stage*" -Force).Count)
    & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable -ExpectedVersion test-A *>&1 | Out-Null
    $text = [IO.File]::ReadAllText($launcher)
    $exec = @($text -split "`n" | Where-Object { $_.StartsWith('exec ') })
    Check 'launcher pins exactly the running runtime' ($exec.Count -eq 1 -and $exec[0].StartsWith('exec ' + (ConvertTo-GkShellArgument ([Environment]::ProcessPath)) + ' -NoLogo'))
    Check 'launcher is user-executable' (([IO.File]::GetUnixFileMode($launcher) -band [IO.UnixFileMode]::UserExecute) -ne 0)
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    Check 'manifest records owner, edition, version and hash' ($manifest.owner -ceq 'GK-CLI/unix-v2' -and $manifest.edition -ceq $edition -and $manifest.version -ceq 'test-A' -and $manifest.sha256 -ceq (Get-GkInstallHash $launcher))

    $env:PATH = $bin + [IO.Path]::PathSeparator + $pathBefore
    $out = (& $launcher version 2>&1 | Out-String)
    Check 'installed launcher runs through quoted Unicode paths' ($LASTEXITCODE -eq 0 -and $out -match 'test-A')
    $out = (& $launcher doctor 2>&1 | Out-String)
    Check 'doctor verifies the managed Unix launcher' ($out -match 'verified managed launcher for this repository')

    $hash = Get-GkInstallHash $launcher
    & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable *>&1 | Out-Null
    Check 'repeat install is idempotent' ((Get-GkInstallHash $launcher) -ceq $hash)

    $beforeLauncher = [IO.File]::ReadAllBytes($launcher); $beforeManifest = [IO.File]::ReadAllBytes($manifestPath)
    Reject 'damaged release fails validation over a working install' { & $installC -BinDirectory $bin -CommandName $cmd -MakeExecutable }
    Check 'failed upgrade restores the exact previous launcher and manifest' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($launcher)) -ceq [Convert]::ToBase64String($beforeLauncher) -and [Convert]::ToBase64String([IO.File]::ReadAllBytes($manifestPath)) -ceq [Convert]::ToBase64String($beforeManifest))
    Check 'restored launcher still runs the previous release' ((& $launcher version 2>&1 | Out-String) -match 'test-A')
    Check 'no stage files remain after failure' (-not @(Get-ChildItem -LiteralPath $bin -Filter "$cmd.*stage*" -Force).Count)
    # A predictable staging name may belong to another program; never overwrite or delete it.
    $foreignStage = "$launcher.install.json.stage"
    [IO.File]::WriteAllText($foreignStage, 'user-owned staging file')
    Reject 'failed validation preserves unrelated staging file' { & $installC -BinDirectory $bin -CommandName $cmd -MakeExecutable }
    Check 'unrelated staging bytes preserved' ([IO.File]::ReadAllText($foreignStage) -ceq 'user-owned staging file')
    $lockPath = Join-Path $bin ('.' + $cmd + '-install.lock')
    $heldLock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        Reject 'concurrent installation refuses held lock' { & $installB -BinDirectory $bin -CommandName $cmd -MakeExecutable }
        Check 'lock refusal preserves previous launcher' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($launcher)) -ceq [Convert]::ToBase64String($beforeLauncher))
    } finally { $heldLock.Dispose() }
    'test-A2' | Set-Content -LiteralPath (Join-Path $releaseA 'VERSION')
    & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable *>&1 | Out-Null
    Check 'in-place release update refreshes a stale manifest' ((Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json).version -ceq 'test-A2')
    Check 'successful update preserves unrelated staging file' ([IO.File]::ReadAllText($foreignStage) -ceq 'user-owned staging file')
    'test-A' | Set-Content -LiteralPath (Join-Path $releaseA 'VERSION')
    $noChmod = Join-Path $fixture 'no-chmod bin'; [void][IO.Directory]::CreateDirectory($noChmod)
    $savedPath = $env:PATH
    try {
        $env:PATH = $noChmod
        & $installB -BinDirectory $bin -CommandName $cmd -MakeExecutable -ExpectedVersion test-B *>&1 | Out-Null
    } finally { $env:PATH = $savedPath }
    Check 'upgrade works without chmod or other tools on PATH' ((& $launcher version 2>&1 | Out-String) -match 'test-B')
    Reject 'uninstall from a non-owning checkout refuses' { & (Join-Path $releaseA 'uninstall-unix.ps1') -BinDirectory $bin -CommandName $cmd }
    & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable -ExpectedVersion test-A *>&1 | Out-Null
    Check 'rollback to retained release restores it' ((& $launcher version 2>&1 | Out-String) -match 'test-A')
    Check 'each install retained a backup' (@(Get-ChildItem -LiteralPath (Join-Path $bin ".$cmd-backups") -Directory).Count -ge 3)

    $original = [IO.File]::ReadAllBytes($launcher)
    [IO.File]::AppendAllText($launcher, "echo tampered`n")
    Reject 'modified launcher is not replaced' { & $installA -BinDirectory $bin -CommandName $cmd -MakeExecutable }
    Reject 'modified launcher is not uninstalled' { & (Join-Path $releaseA 'uninstall-unix.ps1') -BinDirectory $bin -CommandName $cmd }
    Check 'refusals preserved the modified file' ([IO.File]::ReadAllText($launcher).EndsWith("echo tampered`n"))
    [IO.File]::WriteAllBytes($launcher, $original)

    $foreignBin = Join-Path $fixture 'foreign bin'; [void][IO.Directory]::CreateDirectory($foreignBin)
    $foreign = Join-Path $foreignBin 'gk'; [IO.File]::WriteAllText($foreign, "#!/bin/sh`necho user tool`n")
    Reject 'unmanaged same-name command is preserved' { & $installA -BinDirectory $foreignBin -CommandName gk -MakeExecutable }
    Check 'unmanaged command content unchanged' ([IO.File]::ReadAllText($foreign) -ceq "#!/bin/sh`necho user tool`n")

    & (Join-Path $releaseA 'uninstall-unix.ps1') -BinDirectory $bin -CommandName $cmd *>&1 | Out-Null
    Check 'uninstall removes launcher and manifest' (-not (Test-Path -LiteralPath $launcher) -and -not (Test-Path -LiteralPath $manifestPath))
    Check 'uninstall retained a recovery copy' (@(Get-ChildItem -LiteralPath (Join-Path $bin ".$cmd-backups") -Recurse -File -Filter $cmd).Count -ge 1)

    # Portability regressions in the shared core.
    . (Join-Path $repoRoot 'gk.ps1')
    Check 'disk listing excludes the Temp alias drive' (-not @(Get-Drives | Where-Object Name -eq 'Temp').Count)
    [Environment]::SetEnvironmentVariable($prefix + 'STATE_HOME', (Join-Path $fixture 'מצב state'))
    Check 'system report excludes the Temp alias drive' ((Get-GkSystemReport).driveCount -eq @(Get-PSDrive -PSProvider FileSystem | Where-Object { $null -ne $_.Free -and $_.Name -ne 'Temp' }).Count)
    $saved = Save-GkSnapshot (Get-GkSnapshot @('system') 'SANITIZED')
    $culture = [Globalization.CultureInfo]::CurrentCulture
    try {
        [Globalization.CultureInfo]::CurrentCulture = 'he-IL'
        $null = Invoke-Gk @('reports', 'import', $saved.json) *>&1
        Check 'snapshot import is culture-independent (he-IL)' ($script:Worst -eq 0 -and @(Get-ChildItem -LiteralPath (Split-Path $saved.json) -Filter '*.json').Count -eq 2)
    } finally { [Globalization.CultureInfo]::CurrentCulture = $culture }
} finally {
    $env:PATH = $pathBefore
    [Environment]::SetEnvironmentVariable($prefix + 'STATE_HOME', $null)
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
Write-Host "$checks Linux installer/portability checks passed (fixture only)"
