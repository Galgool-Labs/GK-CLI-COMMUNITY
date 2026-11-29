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
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'DISTRIBUTION.json')) { throw 'System-package payload is owned by its package manager; standalone installation refused.' }
$version = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'VERSION') -Raw).Trim()
if ($ExpectedVersion -and $version -cne $ExpectedVersion) { throw "Version mismatch: $version (expected $ExpectedVersion)" }
. (Join-Path $PSScriptRoot 'modules/installation.ps1')
$CommandName=Resolve-GkLauncherName $PSScriptRoot $CommandName
$target = Join-Path $BinDirectory $CommandName
$previous=Assert-GkUnixOwnership $target $PSScriptRoot $CommandName
# pwsh prepends $PSHOME to PATH, so a name lookup can return several matches; pin the running runtime.
$pwshPath = [Environment]::ProcessPath
if (-not $pwshPath -or -not [IO.Path]::IsPathFullyQualified($pwshPath)) { $pwshPath = (Get-Command pwsh -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source }
$text = New-GkUnixLauncherText $PSScriptRoot $pwshPath $CommandName
$edition = Get-GkEdition $PSScriptRoot
if (Test-Path -LiteralPath $target) {
    $existing = [IO.File]::ReadAllText($target)
    if ($existing -notmatch '(?m)^# GK-CLI managed shim$') { throw 'Refusing to replace an unmanaged launcher' }
    if ($existing -ceq $text -and $previous -and $previous.version -ceq $version -and $previous.repository -ceq $PSScriptRoot) { Write-Host 'Launcher already matches'; return }
}
# Executes the staged launcher exactly as a user would; a launcher that cannot report this version is never kept.
function Test-GkUnixLauncher([string]$Path) {
    $start = [Diagnostics.ProcessStartInfo]::new($Path)
    $start.ArgumentList.Add('version')
    $start.UseShellExecute = $false; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
    $start.WorkingDirectory = [IO.Path]::GetTempPath(); $start.Environment['NO_COLOR'] = '1'
    $process = [Diagnostics.Process]::Start($start)
    try {
        $output = $process.StandardOutput.ReadToEndAsync(); $errors = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(60000)) { $process.Kill($true); throw 'Launcher validation timed out' }
        if ($process.ExitCode -ne 0 -or $output.Result -notmatch "(?m)\b$([regex]::Escape($version))\s*$") {
            throw "Launcher validation failed (exit $($process.ExitCode)): $(($errors.Result + $output.Result).Trim() -replace '\s+', ' ')"
        }
    } finally { $process.Dispose() }
}
if ($PSCmdlet.ShouldProcess($target, 'back up, install and validate GK launcher')) {
    if (-not $MakeExecutable) { throw 'Pass -MakeExecutable to explicitly authorize the launcher execute bit; no changes made' }
    [void][IO.Directory]::CreateDirectory($BinDirectory)
    $lockPath = Join-Path $BinDirectory ('.' + $CommandName + '-install.lock'); Assert-GkInstallPath $lockPath
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    $stage = "$target.stage-$([guid]::NewGuid().ToString('N'))"
    $manifestStage = "$target.install.json.stage-$([guid]::NewGuid().ToString('N'))"
    try {
        # Re-check ownership under the lock; another installer may have changed the launcher meanwhile.
        $current = Assert-GkUnixOwnership $target $PSScriptRoot $CommandName
        if (($current | ConvertTo-Json -Compress) -cne ($previous | ConvertTo-Json -Compress)) { throw 'Launcher changed concurrently; retry' }
        $backup = Join-Path $BinDirectory ('.' + $CommandName + '-backups/' + [guid]::NewGuid().ToString('N'))
        [void][IO.Directory]::CreateDirectory($backup)
        $saved = @{}
        foreach ($p in @($target, "$target.install.json")) {
            $saved[$p] = Test-Path -LiteralPath $p
            if ($saved[$p]) { [IO.File]::Copy($p, (Join-Path $backup (Split-Path $p -Leaf))) }
        }
        try {
            [IO.File]::WriteAllText($stage, $text, [Text.UTF8Encoding]::new($false))
            [IO.File]::SetUnixFileMode($stage, [IO.File]::GetUnixFileMode($stage) -bor [IO.UnixFileMode]::UserExecute)
            [IO.File]::Move($stage, $target, $true)
            Test-GkUnixLauncher $target
            $manifest = [ordered]@{owner='GK-CLI/unix-v2';edition=$edition;commandName=$CommandName;repository=$PSScriptRoot;version=$version;sha256=(Get-GkInstallHash $target)}
            [IO.File]::WriteAllText($manifestStage, ($manifest | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($manifestStage, "$target.install.json", $true)
        } catch {
            # Restore the exact previous managed state; a fresh installation leaves nothing behind.
            foreach ($p in @($target, "$target.install.json")) {
                $old = Join-Path $backup (Split-Path $p -Leaf)
                if ($saved[$p]) { [IO.File]::Copy($old, $p, $true) } elseif ([IO.File]::Exists($p)) { [IO.File]::Delete($p) }
            }
            Write-Host "Installation failed; previous launcher state restored. Backup: $backup"
            throw
        }
        Write-Host "Backup: $backup"
    } finally {
        foreach ($p in @($stage, $manifestStage)) { if ([IO.File]::Exists($p)) { [IO.File]::Delete($p) } }
        $lock.Dispose()
    }
}
Write-Host "GK $version. Add $BinDirectory to PATH in your shell configuration if needed. No profile was modified."
