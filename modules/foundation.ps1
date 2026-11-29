# Shared preferences contain no machine paths. Local configuration is never synchronized.
$script:GkRoot = Split-Path $PSScriptRoot
. (Join-Path $PSScriptRoot 'edition.ps1')

function Get-GkPlatform {
    if ($IsWindows) { return 'windows' }
    if ($IsLinux) { return 'linux' }
    return 'unsupported'
}

# Local display name on every platform (COMPUTERNAME is Windows-only).
function Get-GkIntegerSum([object[]]$Values) {
    # Measure-Object sums through Double, which silently rounds valid Int64 counters above 2^53.
    [decimal]$total=0
    foreach($value in $Values){
        if($null -eq $value){continue}
        [decimal]$number=$value
        if($number -lt 0 -or $number -ne [decimal]::Truncate($number) -or $number -gt [long]::MaxValue -or $total -gt ([decimal][long]::MaxValue-$number)){throw 'Integer total is invalid or exceeds Int64 range'}
        $total+=$number
    }
    return [long]$total
}
function Get-GkMachineName {
    $name = [Environment]::MachineName
    if (-not $name) { $name = [string]$env:COMPUTERNAME }
    if ($name) { return $name }
    return 'UNKNOWN'
}

# Persisted artifacts carry a stable pseudonym, never the host name, unless a reviewed label is configured.
function Get-GkMachineLabel {
    $label = Get-GkEnvironment 'MACHINE_LABEL'
    if ($label) {
        if ($label -cnotmatch '^[A-Za-z0-9_-]{1,24}$') { throw 'Machine label must be 1-24 letters, digits, _ or -' }
        return $label
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes((Get-GkMachineName).ToLowerInvariant())
    'machine-' + [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).Substring(0, 12).ToLowerInvariant()
}

function Get-GkConfigRoot {
    $override=Get-GkEnvironment 'CONFIG_HOME'
    if ($override) { return $override }
    $name=Get-GkEditionName
    if ((Get-GkPlatform) -eq 'windows') { return (Join-Path $env:LOCALAPPDATA $name) }
    if ($env:XDG_CONFIG_HOME) { return (Join-Path $env:XDG_CONFIG_HOME $name.ToLowerInvariant()) }
    return (Join-Path (Join-Path $HOME '.config') $name.ToLowerInvariant())
}

function Get-GkStateRoot {
    $override=Get-GkEnvironment 'STATE_HOME'
    if ($override) { return $override }
    if ((Get-GkPlatform) -eq 'windows') { return (Join-Path (Get-GkConfigRoot) 'state') }
    $name=(Get-GkEditionName).ToLowerInvariant()
    if ($env:XDG_STATE_HOME) { return (Join-Path $env:XDG_STATE_HOME $name) }
    return (Join-Path (Join-Path $HOME '.local/state') $name)
}

function Read-GkJson([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return @{} }
    $value = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    if ($value -isnot [System.Collections.IDictionary]) { throw "Expected a JSON object: $Path" }
    return $value
}

function Merge-GkConfig($Base, $Override) {
    foreach ($key in $Override.Keys) {
        if ($Base[$key] -is [System.Collections.IDictionary] -and $Override[$key] -is [System.Collections.IDictionary]) {
            Merge-GkConfig $Base[$key] $Override[$key]
        } else { $Base[$key] = $Override[$key] }
    }
}

function Assert-GkKeys($Object, [string[]]$Allowed, [string]$Label) {
    if ($Object -isnot [System.Collections.IDictionary]) { throw "$Label must be an object" }
    foreach ($key in $Object.Keys) {
        if ($key -notin $Allowed) { throw "Unknown $Label key: $key" }
    }
}

function Assert-GkText($Value, [string]$Label) {
    # WT has its own semicolon command grammar, even when ArgumentList is used.
    if ($Value -isnot [string] -or -not $Value.Trim() -or $Value -match '[;"\x00-\x1f]' -or $Value.StartsWith('-')) {
        throw "Invalid $Label (empty, option-like, quote, semicolon or control character)"
    }
}

function Assert-GkConfig($Config, [switch]$Shared) {
    $allowed = @('schemaVersion', 'modules', 'terminal', 'projects', 'workspaces')

    Assert-GkKeys $Config $allowed 'configuration'
    if ($Config.Contains('schemaVersion') -and ($Config.schemaVersion -is [bool] -or $Config.schemaVersion -is [string] -or $Config.schemaVersion -ne 1)) { throw 'Unsupported configuration schemaVersion' }
    if ($Config.Contains('modules')) {
        Assert-GkKeys $Config.modules @('terminal') 'modules'
        if ($Config.modules.Contains('terminal') -and $Config.modules.terminal -isnot [bool]) { throw 'modules.terminal must be boolean' }
    }
    if ($Config.Contains('terminal')) {
        Assert-GkKeys $Config.terminal @('title', 'color') 'terminal'
        if ($Config.terminal.Contains('title')) { Assert-GkText $Config.terminal.title 'title' }
        if ($Config.terminal.Contains('color') -and ($Config.terminal.color -isnot [string] -or $Config.terminal.color -notmatch '^#[0-9a-fA-F]{6}$')) { throw 'color must be #RRGGBB' }
    }
    if ($Config.Contains('projects')) {
        Assert-GkKeys $Config.projects @($Config.projects.Keys) 'projects'
        foreach ($name in $Config.projects.Keys) {
            Assert-GkText $name 'project name'
            $keys = @('title', 'color')
            if (-not $Shared) { $keys += 'directory' }
            $project = $Config.projects[$name]
            Assert-GkKeys $project $keys 'project'
            foreach ($key in @('title', 'directory')) {
                if ($project.Contains($key)) { Assert-GkText $project[$key] $key }
            }
            if ($project.Contains('color') -and ($project.color -isnot [string] -or $project.color -notmatch '^#[0-9a-fA-F]{6}$')) { throw 'project color must be #RRGGBB' }
            if ($project.Contains('directory') -and -not [IO.Path]::IsPathFullyQualified($project.directory)) { throw 'project directory must be absolute' }
        }
    }
    if ($Config.Contains('workspaces')) {
        Assert-GkKeys $Config.workspaces @($Config.workspaces.Keys) 'workspaces'
        foreach ($name in $Config.workspaces.Keys) {
            Assert-GkText $name 'workspace name'
            $entries = $Config.workspaces[$name]
            if ($entries -isnot [array] -or $entries.Count -lt 1 -or $entries.Count -gt 20) { throw 'workspace must contain 1-20 project names' }
            foreach ($entry in $entries) { Assert-GkText $entry 'workspace project' }
        }
    }
}

function Get-GkConfig {
    $config = Read-GkJson (Join-Path $script:GkRoot 'config/shared.json')
    Assert-GkConfig $config -Shared
    $sharedOverride=Get-GkEnvironment 'SHARED_CONFIG'
    $sharedPath = if ($sharedOverride) { $sharedOverride } else { Join-Path (Get-GkConfigRoot) 'shared.json' }
    if ($sharedOverride -and -not (Test-Path -LiteralPath $sharedPath)) { throw 'Shared configuration override does not exist' }
    $shared = Read-GkJson $sharedPath
    Assert-GkConfig $shared -Shared
    Merge-GkConfig $config $shared
    $localOverride=Get-GkEnvironment 'CLI_CONFIG'
    $localPath = if ($localOverride) { $localOverride } else { Join-Path (Get-GkConfigRoot) 'machine.json' }
    if ($localOverride -and -not (Test-Path -LiteralPath $localPath)) { throw 'Local configuration override does not exist' }
    $local = Read-GkJson $localPath
    Assert-GkConfig $local
    Merge-GkConfig $config $local
    return $config
}

function Get-GkCapabilities {
    $platform = Get-GkPlatform
    $names = if ($platform -eq 'windows') { @('wt.exe') } else { @('gnome-terminal', 'konsole', 'xterm', 'kitty') }
    $apps = [ordered]@{}
    foreach ($name in $names) {
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { $apps[$name] = $command.Source }
    }
    $adapter = if ($platform -eq 'windows' -and $apps.Contains('wt.exe')) { 'windows-terminal' }
        elseif ($platform -eq 'linux' -and $apps.Contains('gnome-terminal')) { 'gnome-terminal' } else { 'none' }
    [pscustomobject]@{ Platform = $platform; Machine = [Environment]::MachineName; Apps = $apps; Adapter = $adapter }
}

function Cmd-UniversalDoctor {
    $cap = Get-GkCapabilities
    Say INFO "GK-CLI $((Get-Content (Join-Path $script:GkRoot 'VERSION') -Raw).Trim()) | $($cap.Platform) | $($cap.Machine)"
    Say INFO "root: $script:GkRoot"
    Say INFO "PowerShell: $($PSVersionTable.PSVersion)"
    try { $null = Get-GkConfig; Say OK 'configuration valid' } catch { Say FAIL $_.Exception.Message }
    Say INFO "config: $(Get-GkConfigRoot); state: $(Get-GkStateRoot)"
    Say INFO "terminal adapter: $($cap.Adapter) (optional)"
    $status, $detail = Get-GkShimHealth
    Say $status $detail
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){
        $data=@{platform=$cap.Platform;powerShell=$PSVersionTable.PSVersion.ToString();architecture=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString();driveCount=$null;freeBytes=$null;usedBytes=$null}
        Set-GkContextReport system $data 'INFO' 'Local doctor observations' 'Platform/runtime observed; disk not scanned by this action'
    }
}
