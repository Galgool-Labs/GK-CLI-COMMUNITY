# GK-CLI managed launcher v2. Paths are plain UTF-8 JSON data in gk.install.json.
# Supports Windows PowerShell 5.1 and PowerShell 7 without changing execution policy.
$ErrorActionPreference = 'Stop'
function ConvertTo-GkWindowsArgument([string]$Value) {
    $result = [Text.StringBuilder]::new('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') { $slashes++; continue }
        if ($character -eq '"') {
            [void]$result.Append([char]'\', $slashes * 2 + 1)
            [void]$result.Append($character)
        } else {
            [void]$result.Append([char]'\', $slashes)
            [void]$result.Append($character)
        }
        $slashes = 0
    }
    [void]$result.Append([char]'\', $slashes * 2)
    [void]$result.Append('"')
    $result.ToString()
}
try {
    $commandName = [IO.Path]::GetFileNameWithoutExtension($PSCommandPath)
    if ($commandName -notin @('gk','gkc')) { throw 'Invalid launcher name' }
    $configuration = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "$commandName.install.json")) | ConvertFrom-Json
    if ($configuration.owner -notin @('GK-CLI/launcher-v2','GK-CLI-Community/launcher-v2') -or $configuration.schemaVersion -ne 1) { throw 'Invalid installation manifest' }
    $edition = if (Test-Path -LiteralPath (Join-Path $configuration.repository 'COMMUNITY')) { 'Community' } else { 'Private' }
    if ($configuration.edition -and $configuration.edition -cne $edition) { throw 'Source edition changed; reinstall a reviewed snapshot' }
    if ($configuration.commandName -and $configuration.commandName -cne $commandName) { throw 'Launcher ownership mismatch' }
    $runtime = [string]$configuration.runtime
    $entry = Join-Path ([string]$configuration.repository) 'gk.ps1'
    if (-not [IO.Path]::IsPathRooted($runtime) -or -not [IO.Path]::IsPathRooted($entry) -or
        -not [IO.File]::Exists($runtime) -or -not [IO.File]::Exists($entry)) { throw 'Runtime or checkout missing; rerun the installer' }
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $runtime
    $start.UseShellExecute = $false
    $start.EnvironmentVariables['GK_LAUNCHER_NAME'] = $commandName
    $start.EnvironmentVariables['GK_LAUNCHER_EDITION'] = $edition
    $start.WorkingDirectory = (Get-Location).ProviderPath
    $words = @('-NoLogo', '-NoProfile', '-File', $entry) + @($args)
    $start.Arguments = ($words | ForEach-Object { ConvertTo-GkWindowsArgument ([string]$_) }) -join ' '
    $child = [Diagnostics.Process]::Start($start)
    try { $child.WaitForExit(); $code = $child.ExitCode } finally { $child.Dispose() }
    exit $code
} catch { [Console]::Error.WriteLine("gk launcher: $($_.Exception.Message)"); exit 1 }
