#Requires -Version 7
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { Write-Host 'SKIP Windows installer tests'; exit 0 }
. (Join-Path (Split-Path $PSScriptRoot) 'modules/installation.ps1')
$checks = 0
function Check([string]$Name, [bool]$OK) {
    if (-not $OK) { throw "FAIL $Name" }
    $script:checks++; Write-Host "PASS $Name"
}
function Reject([string]$Name, [scriptblock]$Action) {
    $refused = $false
    try { & $Action | Out-Null } catch { $refused = $true }
    Check $Name $refused
}
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('gk-install-' + [guid]::NewGuid().ToString('N'))
$repoRoot = Split-Path $PSScriptRoot
$userPathBefore = [Environment]::GetEnvironmentVariable('Path', 'User')
$processPathBefore = $env:PATH
try {
    $releaseA = Join-Path $fixture 'גרסה A & (one) %PATH% !bang! ^ $ apostrophe'''
    $releaseB = Join-Path $fixture 'גרסה B space'
    $bin = Join-Path $fixture 'כלים & (bin) %PATH% !bang! ^ $ apostrophe'''
    foreach ($release in @($releaseA, $releaseB)) {
        [void][IO.Directory]::CreateDirectory((Join-Path $release 'launchers'))
        foreach ($name in @('gk.ps1', 'gk.cmd')) {
            Copy-Item -LiteralPath (Join-Path $repoRoot "launchers/$name") -Destination (Join-Path $release "launchers/$name")
        }
        '[Console]::Write((@{args=@($args);cwd=(Get-Location).Path} | ConvertTo-Json -Compress)); exit 23' |
            Set-Content -LiteralPath (Join-Path $release 'gk.ps1')
    }
    'test-A' | Set-Content -LiteralPath (Join-Path $releaseA 'VERSION')
    'test-B' | Set-Content -LiteralPath (Join-Path $releaseB 'VERSION')
    Install-GkWindows $releaseA $bin -PathMode None -WhatIf
    Check 'install dry-run creates nothing' (-not (Test-Path -LiteralPath $bin))
    Reject 'version mismatch fails before mutation' { Install-GkWindows $releaseA $bin -PathMode None -ExpectedVersion 'wrong' }
    Install-GkWindows $releaseA $bin -PathMode None -ExpectedVersion 'test-A'
    $exe = Join-Path $bin 'gk.ps1'
    $state = Get-GkWindowsInstallState $bin
    Check 'Unicode installation owns verified launchers' ($state.Manifest.version -eq 'test-A')
    $hashA = Get-GkInstallHash $exe
    $timestamp = (Get-Item -LiteralPath $exe).LastWriteTimeUtc
    Install-GkWindows $releaseA $bin -PathMode None
    Check 'reinstall idempotent' ((Get-Item -LiteralPath $exe).LastWriteTimeUtc -eq $timestamp)
    $values = @('', 'שלום spaces', 'a"quote', 'ends\', 'backslash\"quote', 'x;exit 99', '$(exit 99)', '& whoami', '%PATH%', '!bang!', '^caret', '--codex')
    $psi = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.WorkingDirectory = $releaseA
    foreach ($value in (@('-NoProfile', '-File', $exe) + $values)) { $psi.ArgumentList.Add($value) }
    $child = [Diagnostics.Process]::Start($psi)
    $output = $child.StandardOutput.ReadToEnd()
    $errorText = $child.StandardError.ReadToEnd()
    $child.WaitForExit()
    Check 'launcher propagates exit status' ($child.ExitCode -eq 23)
    Check 'no launcher stderr' (-not $errorText)
    $child.Dispose()
    $result = $output | ConvertFrom-Json
    Check 'launcher preserves caller directory' ($result.cwd -ceq $releaseA)
    Check 'launcher preserves argv count including empty' ($result.args.Count -eq $values.Count)
    for ($i = 0; $i -lt $values.Count; $i++) { Check "literal argv roundtrip $i" ($result.args[$i] -ceq $values[$i]) }
    $env:PATH = $bin + ';' + $env:PATH
    $found = Get-Command gk
    Check 'universal gk resolves to fixture PowerShell launcher' ($found.Source -ceq $exe)
    $cmd = [Diagnostics.ProcessStartInfo]::new($env:ComSpec)
    $cmd.UseShellExecute = $false; $cmd.RedirectStandardOutput = $true; $cmd.RedirectStandardError = $true
    $cmd.WorkingDirectory = $releaseA
    $cmd.Arguments = '/d /v:off /s /c "gk "שלום & space" --literal"'
    $cmdChild = [Diagnostics.Process]::Start($cmd)
    $cmdResult = $cmdChild.StandardOutput.ReadToEnd()
    $cmdError = $cmdChild.StandardError.ReadToEnd()
    $cmdChild.WaitForExit()
    if ($cmdChild.ExitCode -ne 23 -or $cmdError) { Write-Host "CMD fixture error: $cmdError; output: $cmdResult" }
    Check 'CMD entry resolves Unicode special-character bin path' ($cmdChild.ExitCode -eq 23 -and -not $cmdError)
    $cmdChild.Dispose()
    $cmdData = $cmdResult | ConvertFrom-Json
    Check 'CMD entry preserves quoted arguments' ($cmdData.args[0] -ceq 'שלום & space' -and $cmdData.args[1] -ceq '--literal')
    $env:PATH = $processPathBefore
    Install-GkWindows $releaseB $bin -PathMode None -ExpectedVersion 'test-B'
    Check 'explicit version switch' ((Get-GkWindowsInstallState $bin).Manifest.repository -ceq $releaseB)
    Reject 'old checkout cannot uninstall new version' { Uninstall-GkWindows $releaseA $bin }
    Install-GkWindows $releaseA $bin -PathMode None -ExpectedVersion 'test-A'
    Check 'rollback to retained checkout' ((Get-GkWindowsInstallState $bin).Manifest.version -eq 'test-A')
    $snapshots = @(Get-ChildItem -LiteralPath (Join-Path $bin '.gk-backups') -Directory)
    Check 'version switch retains prior launcher bytes' (@($snapshots | Where-Object { $p = Join-Path $_.FullName 'gk.ps1'; (Test-Path -LiteralPath $p) -and (Get-GkInstallHash $p) -eq $hashA }).Count -ge 1)
    Uninstall-GkWindows $releaseA $bin -WhatIf
    Check 'uninstall preview preserves launcher' (Test-Path -LiteralPath $exe)
    Uninstall-GkWindows $releaseA $bin
    Check 'uninstall removes only active launcher and manifest' (-not (Test-Path -LiteralPath $exe) -and -not (Test-Path -LiteralPath (Join-Path $bin 'gk.install.json')) -and (Test-Path -LiteralPath (Join-Path $bin '.gk-backups')))
    Uninstall-GkWindows $releaseA $bin
    Check 'repeated uninstall succeeds' $true
    foreach ($name in @('gk.exe','gk.cmd','gk.ps1','gk.bat','gk.com')) {
        $path = Join-Path $bin $name
        [IO.File]::WriteAllText($path, 'user-owned')
        Reject "installer preserves user-owned $name" { Install-GkWindows $releaseA $bin -PathMode None }
        Reject "uninstaller preserves user-owned $name" { Uninstall-GkWindows $releaseA $bin }
        Check "user bytes unchanged $name" ([IO.File]::ReadAllText($path) -ceq 'user-owned')
        [IO.File]::Delete($path)
    }
    Install-GkWindows $releaseA $bin -PathMode None
    [IO.File]::AppendAllText($exe, 'tampered')
    Reject 'tampered owned launcher refused' { Uninstall-GkWindows $releaseA $bin }
    Reject 'installer refuses tampered owned launcher' { Install-GkWindows $releaseB $bin -PathMode None }
    $pathFixture = 'C:\First;;%USERPROFILE%\tools;C:\First;'
    Check 'PATH append preserves exact prior entries' ((Get-GkAppendedPath $pathFixture $bin) -ceq ($pathFixture + $bin))
    Check 'PATH append idempotent' ((Get-GkAppendedPath ($pathFixture + $bin) $bin) -ceq ($pathFixture + $bin))
    Check 'PATH comparison expands existing variable without rewriting it' ((Get-GkAppendedPath '%USERPROFILE%\tools' (Join-Path $env:USERPROFILE 'tools')) -ceq '%USERPROFILE%\tools')
    Check 'fixture installation never changes user PATH' ([Environment]::GetEnvironmentVariable('Path','User') -ceq $userPathBefore)
    Check 'fixture installation leaves caller PATH intact' ($env:PATH -ceq $processPathBefore)
    $legacyBin = Join-Path $fixture 'legacy bin'
    [void][IO.Directory]::CreateDirectory($legacyBin)
    $legacyPath = Join-Path $legacyBin 'gk.cmd'
    $legacy = @('@echo off', 'rem GK-CLI managed shim. Re-run install.ps1 after moving this repository.',
        ('"pwsh.exe" -NoProfile -File "' + (Join-Path $releaseA 'gk.ps1') + '" %*'), 'exit /b %ERRORLEVEL%') -join [Environment]::NewLine
    [IO.File]::WriteAllText($legacyPath, $legacy)
    Install-GkWindows $releaseB $legacyBin -PathMode None
    Check 'managed CMD migrated to v2 launchers' ((Test-Path -LiteralPath $legacyPath) -and (Test-Path -LiteralPath (Join-Path $legacyBin 'gk.ps1')))
    $legacyBackups = @(Get-ChildItem -LiteralPath (Join-Path $legacyBin '.gk-backups') -Filter gk.cmd -Recurse -File)
    Check 'legacy migration preserves original bytes' ($legacyBackups.Count -eq 1 -and [IO.File]::ReadAllText($legacyBackups[0].FullName) -ceq $legacy)
    $link = Join-Path $fixture 'linked bin'
    New-Item -ItemType Junction -Path $link -Target $legacyBin | Out-Null
    Reject 'linked install directory refused' { Install-GkWindows $releaseA $link -PathMode None }
    Remove-Item -LiteralPath $link
    Write-Host "$checks installation checks passed"
} finally {
    $env:PATH = $processPathBefore
    $absolute = [IO.Path]::GetFullPath($fixture)
    if ($absolute.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $absolute -Leaf) -match '^gk-install-[a-f0-9]{32}$') { Remove-Item -LiteralPath $absolute -Recurse -Force -ErrorAction SilentlyContinue }
}
exit 0
