# Optional adapters. No settings.json rewriting, output capture, or session collection.
function Get-GkFragmentPath {
    if ((Get-GkPlatform) -ne 'windows' -or -not $env:LOCALAPPDATA) { throw 'Windows Terminal fragment setup unsupported on this platform' }
    Join-Path $env:LOCALAPPDATA ("Microsoft/Windows Terminal/Fragments/$(Get-GkEditionName)/gk.json")
}
function Get-GkTerminalGuid {
    if ((Get-GkEdition) -eq 'Community') { return '{781ee719-128c-41dc-a218-0b1031cc764b}' }
    return '{bd1d67b8-f076-4e10-8b85-51fdf70415a8}'
}
function Get-GkTerminalProfileName {
    if ((Get-GkEdition) -eq 'Community') { return 'GKC Shell' }
    return 'GK Shell'
}

function New-GkFragment($Config) {
    [ordered]@{
        _gkCli = 1
        profiles = @([ordered]@{
            guid = Get-GkTerminalGuid
            name = Get-GkTerminalProfileName
            commandline = 'pwsh.exe -NoLogo -NoProfile'
            tabTitle = $Config.terminal.title
            tabColor = $Config.terminal.color
            suppressApplicationTitle = $true
        })
    } | ConvertTo-Json -Depth 8
}

function Assert-GkFragment([string]$Text) {
    $value = $Text | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    Assert-GkKeys $value @('_gkCli', 'profiles') 'fragment'
    if ($value._gkCli -ne 1 -or $value.profiles.Count -ne 1) { throw 'Not a GK-CLI owned fragment' }
    $profile = $value.profiles[0]
    Assert-GkKeys $profile @('guid', 'name', 'commandline', 'tabTitle', 'tabColor', 'suppressApplicationTitle') 'fragment profile'
    if ($profile.guid -ne (Get-GkTerminalGuid) -or $profile.name -ne (Get-GkTerminalProfileName) -or
        $profile.commandline -cne 'pwsh.exe -NoLogo -NoProfile' -or $profile.suppressApplicationTitle -ne $true) { throw 'Unrecognized GK fragment profile' }
    Assert-GkText $profile.tabTitle 'fragment title'
    if ($profile.tabColor -notmatch '^#[0-9a-fA-F]{6}$') { throw 'Invalid fragment color' }
}

function Assert-GkPlainPath([string]$Path) {
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item = Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked path: $cursor" }
        }
        $cursor = Split-Path -Parent $cursor
    }
}

function Get-GkFragmentBytes([string]$Path) {
    Assert-GkPlainPath $Path
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $bytes = [IO.File]::ReadAllBytes($Path)
    Assert-GkFragment ([Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff))
    return ,$bytes
}

function Get-GkByteHash([byte[]]$Bytes) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($Bytes)).Replace('-', '') }
    finally { $hash.Dispose() }
}

function Save-GkTerminalBackup([string]$Target) {
    $bytes = Get-GkFragmentBytes $Target
    $root = Join-Path (Get-GkStateRoot) 'terminal-backups'
    Assert-GkPlainPath $root
    [void][IO.Directory]::CreateDirectory($root)
    $record = [ordered]@{
        schemaVersion = 1
        exists = ($null -ne $bytes)
        data = if ($null -ne $bytes) { [Convert]::ToBase64String($bytes) } else { '' }
        sha256 = if ($null -ne $bytes) { Get-GkByteHash $bytes } else { '' }
    }
    $path = Join-Path $root ("$([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffff'))-$([guid]::NewGuid().ToString('N')).json")
    [IO.File]::WriteAllText($path, ($record | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
    return $path
}

function Read-GkTerminalBackup([string]$Path) {
    Assert-GkPlainPath $Path
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'Backup not found' }
    $record = Read-GkJson $Path
    Assert-GkKeys $record @('schemaVersion', 'exists', 'data', 'sha256') 'backup'
    if ($record.schemaVersion -ne 1 -or $record.exists -isnot [bool]) { throw 'Invalid backup schema' }
    if (-not $record.exists) {
        if ($record.data -ne '' -or $record.sha256 -ne '') { throw 'Invalid absent-file backup' }
        return $null
    }
    $bytes = [Convert]::FromBase64String($record.data)
    if ((Get-GkByteHash $bytes) -cne $record.sha256) { throw 'Backup checksum mismatch' }
    Assert-GkFragment ([Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xfeff))
    return ,$bytes
}

function Set-GkTerminalFragment([string]$Target, [AllowNull()][byte[]]$Bytes, [switch]$Apply) {
    $current = Get-GkFragmentBytes $Target
    if ($null -ne $Bytes) { Assert-GkFragment ([Text.Encoding]::UTF8.GetString($Bytes)) }
    $same = ($null -eq $current -and $null -eq $Bytes) -or
        ($null -ne $current -and $null -ne $Bytes -and [Convert]::ToBase64String($current) -ceq [Convert]::ToBase64String($Bytes))
    if ($same) { Say OK 'fragment already matches; no changes'; return }
    if (-not $Apply) { Say INFO "dry-run: change owned fragment $Target (backup before apply); user settings.json untouched"; return }
    $parent = Split-Path $Target
    [void][IO.Directory]::CreateDirectory($parent)
    $lockPath = "$Target.lock"
    Assert-GkPlainPath $lockPath
    $lock = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $temporary = "$Target.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $latest = Get-GkFragmentBytes $Target
        if ([Convert]::ToBase64String([byte[]]@($latest)) -cne [Convert]::ToBase64String([byte[]]@($current))) { throw 'Fragment changed concurrently; retry preview' }
        $backup = Save-GkTerminalBackup $Target
        if ($null -eq $Bytes) { [IO.File]::Delete($Target) }
        else {
            [IO.File]::WriteAllBytes($temporary, $Bytes)
            [IO.File]::Move($temporary, $Target, $true)
        }
        Say OK "fragment updated; rollback backup: $backup"
    } finally {
        if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        $lock.Dispose()
        # Keep a stable lock inode; deleting it creates a race between concurrent callers.
    }
}

function New-GkTerminalStartInfo($Capabilities, $Config, [string]$Project = '', [string]$Agent = '', [string]$Window = 'new') {
    if ($Capabilities.Adapter -eq 'none') { throw 'No supported terminal adapter available' }
    if ($Agent -and $Agent -notin @('claude', 'codex')) { throw 'Unknown agent' }
    $title = $Config.terminal.title; $color = $Config.terminal.color; $directory = (Get-Location).Path
    if ($Project) {
        if (-not $Config.projects.Contains($Project)) { throw "Unknown project: $Project" }
        $profile = $Config.projects[$Project]
        $title = if ($profile.title) { $profile.title } else { $Project }
        if ($profile.color) { $color = $profile.color }
        if ($profile.directory) { $directory = $profile.directory }
    }
    foreach ($value in @($title, $directory, $Window)) { Assert-GkText $value 'terminal argument' }
    if ($color -notmatch '^#[0-9a-fA-F]{6}$') { throw 'Invalid tab color' }
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { throw "Working directory missing: $directory" }
    $pwsh = Get-Command pwsh -CommandType Application -ErrorAction Stop | Select-Object -First 1
    Assert-GkText $pwsh.Source 'PowerShell executable path'
    if ($Agent -and -not (Get-Command $Agent -CommandType Application -ErrorAction SilentlyContinue)) { throw "$Agent is not installed" }
    $psi = [Diagnostics.ProcessStartInfo]::new()
    if ($Capabilities.Adapter -eq 'windows-terminal') {
        $psi.FileName = $Capabilities.Apps['wt.exe']; $psi.UseShellExecute = $true
        $arguments = @('-w', $Window, 'new-tab', '--title', $title, '--suppressApplicationTitle', '--tabColor', $color, '-d', $directory)
    } elseif ($Capabilities.Adapter -eq 'gnome-terminal') {
        $psi.FileName = $Capabilities.Apps['gnome-terminal']; $psi.UseShellExecute = $false
        $arguments = @('--title', $title, '--working-directory', $directory, '--')
    } else { throw 'Unsupported terminal adapter' }
    $arguments += @($pwsh.Source, '-NoLogo', '-NoProfile', '-NoExit')
    if ($Agent) { $arguments += @('-Command', $Agent) }
    foreach ($argument in $arguments) { $psi.ArgumentList.Add($argument) }
    $psi.WorkingDirectory = $directory
    return $psi
}

function New-GkWorkspaceStartInfo($Capabilities, $Config, [string]$Name) {
    if (-not $Config.workspaces.Contains($Name)) { throw 'Unknown workspace' }
    if ($Capabilities.Adapter -ne 'windows-terminal') { throw 'Grouped workspaces unsupported by this adapter' }
    $window = 'gk-' + [guid]::NewGuid().ToString('N')
    $plans = @($Config.workspaces[$Name] | ForEach-Object { New-GkTerminalStartInfo $Capabilities $Config $_ '' $window })
    if (-not $plans.Count) { throw 'Workspace must contain at least one project' }
    $combined = $plans[0]
    for ($index = 1; $index -lt $plans.Count; $index++) {
        $combined.ArgumentList.Add(';')
        # Only validated, internally generated separators; omit repeated -w options.
        for ($argument = 2; $argument -lt $plans[$index].ArgumentList.Count; $argument++) {
            $combined.ArgumentList.Add($plans[$index].ArgumentList[$argument])
        }
    }
    return $combined
}

function Cmd-Terminal([string[]]$Words) {
    try {
        $config = Get-GkConfig
        if (-not $config.modules.terminal) { Say WARN 'terminal module disabled'; return }
        $cap = Get-GkCapabilities
        $verb = if ($Words.Count) { $Words[0] } else { 'status' }
        $rest = @($Words | Select-Object -Skip 1)
        if ($cap.Platform -ne 'windows' -and $verb -in @('backup', 'restore')) {
            Say WARN 'Fragment backup/restore unsupported by this platform adapter'
            return
        }
        switch ($verb) {
            'help' {
                if ($rest.Count) { throw [ArgumentException]::new('Usage: gk terminal help') }
                Say INFO 'terminal: status | list | setup --dry-run|--apply | open [PROJECT] [--claude|--codex] | workspace NAME | backup | restore --dry-run|--apply [FILE] | doctor'
            }
            { $_ -in 'status', 'doctor', 'list' } {
                if ($rest.Count) { throw [ArgumentException]::new('Unexpected terminal arguments') }
                Say INFO "platform: $($cap.Platform); adapter: $($cap.Adapter)"
                foreach ($app in $cap.Apps.Keys) { Say INFO "$app : $($cap.Apps[$app])" }
                Say INFO "projects: $($config.projects.Keys -join ', '); workspaces: $($config.workspaces.Keys -join ', ')"
                if ($cap.Adapter -eq 'none') { Say WARN 'No supported terminal installed; other GK commands remain available' }
                if ($verb -eq 'doctor' -and $cap.Platform -eq 'windows') {
                    $target = Get-GkFragmentPath
                    $null = Get-GkFragmentBytes $target
                    Say INFO "owned fragment: $target; present: $(Test-Path -LiteralPath $target)"
                    Say INFO 'User JSONC settings are never parsed or rewritten; layout recipes do not recover AI sessions'
                }
            }
            'setup' {
                if ($rest.Count -ne 1 -or $rest[0] -notin @('--dry-run', '--apply')) { throw [ArgumentException]::new('Usage: gk terminal setup --dry-run|--apply') }
                if ($cap.Adapter -ne 'windows-terminal') { Say WARN 'Fragment setup requires Windows Terminal; unsupported by this adapter'; return }
                $bytes = [Text.UTF8Encoding]::new($false).GetBytes((New-GkFragment $config))
                Set-GkTerminalFragment (Get-GkFragmentPath) $bytes -Apply:($rest[0] -eq '--apply')
            }
            'backup' {
                if ($rest.Count) { throw [ArgumentException]::new('Usage: gk terminal backup') }
                Say OK "backup: $(Save-GkTerminalBackup (Get-GkFragmentPath))"
            }
            'restore' {
                if ($rest.Count -notin 1, 2 -or $rest[0] -notin @('--dry-run', '--apply')) { throw [ArgumentException]::new('Usage: gk terminal restore --dry-run|--apply [BACKUP.json]') }
                $path = if ($rest.Count -eq 2) { $rest[1] } else {
                    $root = Join-Path (Get-GkStateRoot) 'terminal-backups'
                    if (Test-Path -LiteralPath $root) { (Get-ChildItem -LiteralPath $root -Filter '*.json' -File | Sort-Object Name -Descending | Select-Object -First 1).FullName }
                }
                if (-not $path) { throw 'No terminal backup available' }
                $bytes = Read-GkTerminalBackup $path
                Set-GkTerminalFragment (Get-GkFragmentPath) $bytes -Apply:($rest[0] -eq '--apply')
            }
            'open' {
                $project = ''; $agent = ''
                foreach ($word in $rest) {
                    if ($word -in '--claude', '--codex') {
                        if ($agent) { throw [ArgumentException]::new('Specify only one agent flag') }
                        $agent = $word.Substring(2)
                    } elseif ($word.StartsWith('-') -or $project) { throw [ArgumentException]::new('Usage: gk terminal open [PROJECT] [--claude|--codex]') }
                    else { $project = $word }
                }
                if ($IsWindows -and (Test-IsElevated)) { throw 'Open terminals from a non-elevated shell' }
                $psi = New-GkTerminalStartInfo $cap $config $project $agent
                [void][Diagnostics.Process]::Start($psi)
                Say OK 'terminal launch requested (application readiness not confirmed)'
            }
            'workspace' {
                if ($rest.Count -ne 1) { throw [ArgumentException]::new('Usage: gk terminal workspace NAME') }
                if (-not $config.workspaces.Contains($rest[0])) { throw 'Unknown workspace' }
                if ($cap.Adapter -ne 'windows-terminal') { Say WARN 'Grouped workspaces unsupported by this adapter'; return }
                if ($IsWindows -and (Test-IsElevated)) { throw 'Open workspaces from a non-elevated shell' }
                # One launch avoids races between independent requests to create a named window.
                $plan = New-GkWorkspaceStartInfo $cap $config $rest[0]
                [void][Diagnostics.Process]::Start($plan)
                Say OK 'workspace tabs requested; no agents launched; existing sessions were not recovered'
            }
            default { throw [ArgumentException]::new('terminal: status | list | setup --dry-run|--apply | open [PROJECT] [--claude|--codex] | workspace NAME | backup | restore --dry-run|--apply [FILE] | doctor') }
        }
    } catch [ArgumentException] { Say FAIL $_.Exception.Message; $script:Worst = 64 }
    catch { Say FAIL $_.Exception.Message }
}
