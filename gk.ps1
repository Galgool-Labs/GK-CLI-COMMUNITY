#Requires -Version 7
# GK-CLI: small local operator toolbox. Usage: gk help
# Exit codes: 0 ok, 1 problem found (FAIL), 2 needs attention (WARN/UNKNOWN), 64 usage error.

$script:Worst = 0
$script:Rank = @{ INFO = 0; OK = 0; UPDATE = 0; SKIP = 0; 'N/A' = 0; WARN = 2; UNKNOWN = 2; FAIL = 1 }
$script:Color = @{ OK = 'Green'; WARN = 'Yellow'; UNKNOWN = 'Yellow'; FAIL = 'Red'; INFO = 'Gray'; UPDATE = 'Cyan'; SKIP = 'DarkGray'; 'N/A' = 'DarkGray' }

# Single output point: every command reports through Say, so a --json mode can hook in here later.
function Say([string]$Status, [string]$Text) {
    $r = $script:Rank[$Status]
    if ($r -eq 1 -or ($r -eq 2 -and $script:Worst -eq 0)) { $script:Worst = $r }
    if ($env:NO_COLOR -or [Console]::IsOutputRedirected) { Write-Host ('{0,-8}' -f $Status) -NoNewline } else { Write-Host ('{0,-8}' -f $Status) -ForegroundColor $script:Color[$Status] -NoNewline }
    Write-Host " $Text"
}

function Get-Drives {
    # Single-letter drives of at least 1 GB (skips the Temp PSDrive and empty card-reader slots).
    Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name -ne 'Temp' -and ($_.Name.Length -eq 1 -or -not $IsWindows) -and ($_.Used + $_.Free) -ge 1GB }
}

function Say-Drive($d) {
    $total = $d.Used + $d.Free
    $pct = [math]::Round(100 * $d.Free / $total)
    $st = if ($pct -lt 5) { 'FAIL' } elseif ($pct -lt 15 -or $d.Free -lt 20GB) { 'WARN' } else { 'OK' }
    $net = if ($d.DisplayRoot) { "  ($($d.DisplayRoot))" } else { '' }
    Say $st ('{0}: {1,6:N0} GB free of {2:N0} GB ({3}%){4}' -f $d.Name, ($d.Free / 1GB), ($total / 1GB), $pct, $net)
}

function Cmd-Disk { Get-Drives | ForEach-Object { Say-Drive $_ } }

# Executable name only. On Linux .NET may report the full command line, which can carry arguments or secrets.
function Get-GkProcessName($Process) {
    if ($IsLinux) {
        try { $comm = [IO.File]::ReadAllText("/proc/$($Process.Id)/comm").Trim(); if ($comm) { return $comm } } catch {}
        return [IO.Path]::GetFileName(([string]$Process.ProcessName -split ' ')[0])
    }
    return $Process.ProcessName
}

function Cmd-Processes {
    $ps = Get-Process | Where-Object WorkingSet64
    $os = Get-GkOsMemory
    $used = ($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB
    Say INFO ('RAM in use: {0:N1} of {1:N1} GB' -f $used, ($os.TotalVisibleMemorySize / 1MB))
    Write-Host "`nTop 10 by memory"
    $ps | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 Id, @{ n = 'ProcessName'; e = { Get-GkProcessName $_ } },
        @{ n = 'MemMB'; e = { [int]($_.WorkingSet64 / 1MB) } } | Format-Table -AutoSize | Out-String | Write-Host
    Write-Host 'Top 10 by CPU time (cumulative)'
    $ps | Sort-Object CPU -Descending | Select-Object -First 10 Id, @{ n = 'ProcessName'; e = { Get-GkProcessName $_ } },
        @{ n = 'CPUsec'; e = { [int]$_.CPU } } | Format-Table -AutoSize | Out-String | Write-Host
}

# Physical memory counters in KiB, shaped like Win32_OperatingSystem on every platform.
function Get-GkOsMemory {
    if ($IsWindows) { return Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop }
    if (-not $IsLinux) { throw 'physical memory counters unsupported on this platform' }
    $values = @{}
    foreach ($line in [IO.File]::ReadLines('/proc/meminfo')) {
        if ($line -match '^(MemTotal|MemAvailable|SwapTotal|SwapFree):\s+(\d+) kB$') { $values[$Matches[1]] = [double]$Matches[2] }
    }
    if (-not $values.ContainsKey('MemTotal') -or -not $values.ContainsKey('MemAvailable')) { throw '/proc/meminfo lacks MemTotal/MemAvailable' }
    [pscustomobject]@{ TotalVisibleMemorySize = $values.MemTotal; FreePhysicalMemory = $values.MemAvailable; SwapTotal = $values.SwapTotal; SwapFree = $values.SwapFree }
}

function Get-GkMemoryStats {
    param(
        [Parameter(Mandatory)] $OperatingSystem,
        [double]$InstalledBytes = 0
    )
    # Win32_OperatingSystem memory counters are in KiB; DIMM capacities are bytes.
    $usable = [double]$OperatingSystem.TotalVisibleMemorySize * 1KB
    $available = [double]$OperatingSystem.FreePhysicalMemory * 1KB
    if ($usable -le 0 -or $available -lt 0 -or $available -gt $usable -or $InstalledBytes -lt 0) {
        throw 'invalid physical memory counters reported by the operating system'
    }
    $used = $usable - $available
    [pscustomobject]@{
        InstalledBytes = if ($InstalledBytes -gt 0) { $InstalledBytes } else { $null }
        UsableBytes = $usable
        UsedBytes = $used
        AvailableBytes = $available
        UsedPercent = [math]::Round(100 * $used / $usable, 1)
    }
}

function Cmd-Memory([switch]$Details) {
    Write-Host 'GK MEMORY (read-only)'
    Say INFO "machine: $(Get-GkMachineName)"

    try { $os = Get-GkOsMemory }
    catch {
        Say FAIL "physical memory counters unavailable: $($_.Exception.Message)"
        return
    }

    $modules = @()
    # Linux DIMM inventory (SMBIOS) needs root via dmidecode; GK never elevates, so it is not read.
    if ($IsWindows) {
        try { $modules = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction Stop) }
        catch { Say WARN 'DIMM inventory unavailable; installed capacity cannot be verified' }
    }

    $installedBytes = [double]0
    foreach ($m in $modules) { $installedBytes += [double]$m.Capacity }
    try { $mStats = Get-GkMemoryStats -OperatingSystem $os -InstalledBytes $installedBytes }
    catch { Say FAIL $_.Exception.Message; return }

    if ($null -ne $mStats.InstalledBytes) {
        Say INFO ('RAM installed : {0:N2} GiB ({1} module(s))' -f ($mStats.InstalledBytes / 1GB), $modules.Count)
    }
    elseif ($IsWindows) {
        Say WARN 'RAM installed : unknown (DIMM capacity not available)'
    }
    else { Say INFO 'RAM installed : not read (module inventory requires root; GK never elevates)' }
    Say INFO ('{0}: {1:N2} GiB' -f $(if ($IsWindows) { 'Windows usable' } else { 'Kernel usable ' }), ($mStats.UsableBytes / 1GB))
    Say INFO ('RAM in use   : {0:N2} GiB' -f ($mStats.UsedBytes / 1GB))
    Say INFO ('RAM available: {0:N2} GiB' -f ($mStats.AvailableBytes / 1GB))
    $severity = if ($mStats.AvailableBytes / $mStats.UsableBytes -lt 0.10) { 'WARN' } else { 'OK' }
    Say $severity ('RAM usage    : {0:N1}% (available includes reclaimable {1} memory)' -f $mStats.UsedPercent, $(if ($IsWindows) { 'standby' } else { 'cache' }))
    if (-not $IsWindows -and $os.SwapTotal) { Say INFO ('Swap in use  : {0:N2} of {1:N2} GiB' -f (($os.SwapTotal - $os.SwapFree) * 1KB / 1GB), ($os.SwapTotal * 1KB / 1GB)) }

    if (-not $Details) { return }
    Write-Host ''
    Write-Host 'Installed memory modules (reported by BIOS/SMBIOS)'
    if (-not $IsWindows) { Say INFO 'Module inventory not read on this platform without root' }
    elseif ($modules.Count -eq 0) { Say WARN 'No module inventory available' }
    foreach ($m in $modules) {
        $slot = if ($m.DeviceLocator) { $m.DeviceLocator } else { '(unknown slot)' }
        $speed = if ($m.ConfiguredClockSpeed) { $m.ConfiguredClockSpeed } else { $m.Speed }
        $speedText = if ($speed) { "$speed MHz" } else { 'speed unknown' }
        Say INFO ('{0}: {1:N2} GiB, {2}, {3}' -f $slot, ([double]$m.Capacity / 1GB), $speedText, $m.PartNumber)
    }
    if ($IsWindows) { try {
        $arrays = @(Get-CimInstance -ClassName Win32_PhysicalMemoryArray -ErrorAction Stop)
        $slots = [int]0
        foreach ($a in $arrays) { if ($a.MemoryDevices -gt 0) { $slots += [int]$a.MemoryDevices } }
        if ($slots -gt 0) { Say INFO "memory slots reported by BIOS: $slots (verify with hardware documentation)" }
    }
    catch { Say INFO 'memory slot count unavailable' } }

    Write-Host ''
    Write-Host 'Top 5 processes by working set (shared pages may overlap; not additive)'
    try {
        Get-Process -ErrorAction Stop |
            Where-Object { $_.WorkingSet64 -gt 0 } |
            Sort-Object WorkingSet64 -Descending |
            Select-Object -First 5 Id, @{ n = 'ProcessName'; e = { Get-GkProcessName $_ } }, @{ n = 'WorkingSetMiB'; e = { [math]::Round($_.WorkingSet64 / 1MB) } } |
            Format-Table -AutoSize | Out-String | Write-Host
    }
    catch { Say WARN 'process memory details unavailable' }
}

# Force-stop every process with this exact name; report found/killed/survivors.






function Get-GkMachineConfigPath {
    $override=Get-GkEnvironment 'CLI_CONFIG'
    if ($override) { return $override }
    return (Join-Path (Get-GkConfigRoot) 'machine.json')
}

function Get-GkMachineConfig {
    $path = Get-GkMachineConfigPath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json }
    catch {
        Say WARN "machine config unreadable: $path ($($_.Exception.Message))"
        return $null
    }
}

function Get-GkSetting([string]$Name, [string]$EnvName, [string]$LegacyDefault) {
    $envValue = [Environment]::GetEnvironmentVariable($EnvName)
    if ($envValue) { return $envValue }
    $cfg = Get-GkMachineConfig
    if ($cfg -and $cfg.PSObject.Properties.Name -contains $Name -and $cfg.$Name) { return [string]$cfg.$Name }
    return $LegacyDefault
}




function Cmd-OllamaStatus {
    if (-not (Get-Command ollama -ErrorAction SilentlyContinue)) { Say FAIL 'ollama not found on PATH'; return }
    Say INFO (ollama --version 2>&1 | Select-Object -Last 1)
    $list = ollama list 2>&1
    if ($LASTEXITCODE -ne 0) { Say FAIL "ollama server not responding: $list"; return }
    Say OK 'ollama server responding'
    Write-Host "`nInstalled models"; $list | Write-Host
    Write-Host "`nLoaded now"; ollama ps 2>&1 | Write-Host
}



# Backup evidence: newest run under the NAS backup root. Integrity is NOT verified here, so this never says OK.




function Get-GkCommit {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return 'unknown (git not found)' }
    $out = git -C $PSScriptRoot --no-optional-locks rev-parse --short HEAD 2>&1
    if ($LASTEXITCODE -eq 0) { return [string]$out }
    return "unknown ($out)"
}

function Get-GkBranch {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { return 'unknown (git not found)' }
    $out = git -C $PSScriptRoot --no-optional-locks branch --show-current 2>&1
    if ($LASTEXITCODE -eq 0 -and $out) { return [string]$out }
    return 'unknown'
}

function Get-ToolVersionLine([string]$Name, [string[]]$VersionArgs) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if (-not $cmd) { return @('FAIL', "$Name not found on PATH") }
    try {
        $ver = (& $cmd.Source @VersionArgs 2>&1 | Select-Object -First 1)
        if ($LASTEXITCODE -eq 0 -or $null -ne $ver) { return @('OK', "${Name}: $($cmd.Source) ($ver)") }
        return @('WARN', "${Name}: $($cmd.Source) (version unavailable)")
    }
    catch { return @('WARN', "${Name}: $($cmd.Source) (version check failed: $($_.Exception.Message))") }
}

function Say-Tool([string]$Name, [string[]]$VersionArgs) {
    $status, $text = Get-ToolVersionLine $Name $VersionArgs
    Say $status $text
}

function Get-GkShimHealth {
    $commandName=Get-GkCommandName
    $cmd = Get-Command $commandName -ErrorAction SilentlyContinue
    $installer = if ($IsWindows) { 'install.ps1' } else { 'install-unix.ps1' }
    if (-not $cmd) { return @('FAIL', "$commandName command not found on PATH; rerun $installer and open a new terminal") }
    $source = $cmd.Source
    $detail = "$commandName command: $source"
    if ($source -and (Test-Path -LiteralPath (Join-Path (Split-Path $source) "$commandName.install.json"))) {
        try {
            . (Join-Path $PSScriptRoot 'modules/installation.ps1')
            # Unix launchers carry a GK-CLI/unix-v2 manifest; the Windows state check expects .ps1/.cmd hashes.
            $manifest = if ($IsWindows) { (Get-GkWindowsInstallState (Split-Path $source) $commandName (Get-GkEdition)).Manifest }
                else { Assert-GkUnixOwnership $source $PSScriptRoot $commandName }
            if ($manifest -and $manifest.repository -ceq $PSScriptRoot) {
                return @('OK', "$detail (verified managed launcher for this repository)")
            }
            return @('WARN', "$detail (targets a different checkout)")
        } catch { return @('WARN', "$detail (ownership/integrity check failed)") }
    }
    if ($source -and (Test-Path -LiteralPath $source)) {
        try {
            $txt = Get-Content -LiteralPath $source -Raw -ErrorAction Stop
            if ($txt -match [regex]::Escape($PSScriptRoot)) { return @('OK', "$detail (points to this repository)") }
            if ($txt -match 'GK-CLI managed shim') { return @('WARN', "$detail (managed shim, but may point to a different clone; rerun install.ps1)") }
        }
        catch { return @('WARN', "$detail (could not inspect shim: $($_.Exception.Message))") }
    }
    return @('WARN', "$detail (could not confirm it points to this repository)")
}



function Format-Bytes([long]$Bytes) {
    $units = 'B', 'KB', 'MB', 'GB', 'TB'
    $val = [double]$Bytes; $i = 0
    while ($val -ge 1024 -and $i -lt $units.Count - 1) { $val /= 1024; $i++ }
    if ($i -eq 0) { '{0:N0} {1}' -f $val, $units[$i] } else { '{0:N1} {1}' -f $val, $units[$i] }
}

function Format-Age([TimeSpan]$Age) {
    if ($Age.TotalDays -ge 1) { '{0}d' -f [int]$Age.TotalDays } else { '{0}h' -f [int][math]::Max(0, $Age.TotalHours) }
}

function Parse-Age([string]$Text) {
    if ($Text -match '^(\d+)h$') { return [TimeSpan]::FromHours([double]$Matches[1]) }
    if ($Text -match '^(\d+)d$') { return [TimeSpan]::FromDays([double]$Matches[1]) }
    throw "invalid age '$Text' (expected e.g. 24h, 72h, 7d)"
}

# Defense in depth: refuse to operate on a root that isn't clearly a Temp directory,
# even if $env:TEMP is ever misconfigured to point somewhere unexpected.
function Test-SafeTempRoot([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($full.Length -le 3) { return $false }
    if ($full -notmatch '(?i)\\temp(\\|$)') { return $false }
    return $true
}

# Keeps only the top $Max items by $KeySelector (descending), without retaining the full set.
function Add-BoundedTop {
    param(
        [System.Collections.Generic.List[object]]$List,
        $Item,
        [int]$Max,
        [scriptblock]$KeySelector
    )
    $List.Add($Item)
    if ($List.Count -gt $Max) {
        $sorted = $List | Sort-Object -Property @{ Expression = $KeySelector } -Descending | Select-Object -First $Max
        $List.Clear()
        foreach ($s in $sorted) { $List.Add($s) }
    }
}

# Single bounded traversal: aggregates counts/sizes/age buckets and bounded top-N lists.
# Never deletes. Never follows reparse points (symlinks/junctions/mount points).
function Get-TempStats {
    param([string]$Root, [int]$TopN = 8)
    $rootDi = [IO.DirectoryInfo]::new($Root)
    if (-not $rootDi.Exists) { return $null }
    $rootFull = $rootDi.FullName.TrimEnd('\')
    $now = Get-Date
    $totalFiles = 0; $totalDirs = 0; $totalSize = [long]0
    $a24f = 0; $a24s = [long]0; $a72f = 0; $a72s = [long]0; $a7f = 0; $a7s = [long]0
    $skipped = 0; $reparse = 0
    $dirAgg = @{}
    $largest = [System.Collections.Generic.List[object]]::new()
    $oldest = [System.Collections.Generic.List[object]]::new()
    $stack = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    $stack.Push($rootDi)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        $entries = $null
        try { $entries = $dir.EnumerateFileSystemInfos() } catch { $skipped++; continue }
        foreach ($e in $entries) {
            $isReparse = ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0
            if ($e -is [System.IO.DirectoryInfo]) {
                if ($isReparse) { $reparse++; continue }
                $totalDirs++
                $stack.Push($e)
                continue
            }
            if ($isReparse) { $reparse++; continue }
            try { $len = $e.Length; $lw = $e.LastWriteTime } catch { $skipped++; continue }
            $totalFiles++
            $totalSize += $len
            $age = $now - $lw
            if ($age.TotalHours -ge 24) { $a24f++; $a24s += $len }
            if ($age.TotalHours -ge 72) { $a72f++; $a72s += $len }
            if ($age.TotalDays -ge 7) { $a7f++; $a7s += $len }
            $rel = $e.FullName.Substring($rootFull.Length).TrimStart('\')
            $top = ($rel -split '\\')[0]
            if (-not $dirAgg.ContainsKey($top)) { $dirAgg[$top] = @{ Files = 0; Size = [long]0; Oldest = $lw } }
            $dirAgg[$top].Files++
            $dirAgg[$top].Size += $len
            if ($lw -lt $dirAgg[$top].Oldest) { $dirAgg[$top].Oldest = $lw }
            Add-BoundedTop $largest ([pscustomobject]@{ FullName = $e.FullName; Length = $len }) $TopN { $_.Length }
            # Oldest-first: sort descending on negative ticks == ascending on actual write time.
            Add-BoundedTop $oldest ([pscustomobject]@{ FullName = $e.FullName; LastWriteTime = $lw }) $TopN { - $_.LastWriteTime.Ticks }
        }
    }
    $topDirs = $dirAgg.GetEnumerator() | Sort-Object { $_.Value.Size } -Descending | Select-Object -First $TopN |
        ForEach-Object { [pscustomobject]@{ Name = $_.Key; Files = $_.Value.Files; Size = $_.Value.Size; Oldest = ($now - $_.Value.Oldest) } }
    [pscustomobject]@{
        TotalFiles = $totalFiles; TotalDirs = $totalDirs; TotalSize = $totalSize
        Age24Files = $a24f; Age24Size = $a24s; Age72Files = $a72f; Age72Size = $a72s; Age7dFiles = $a7f; Age7dSize = $a7s
        SkippedInaccessible = $skipped; ReparseSkipped = $reparse
        TopDirs = @($topDirs); LargestFiles = $largest; OldestFiles = $oldest
    }
}

function Cmd-TempFilesInspect([string[]]$Rest) {
    $details = $false
    foreach ($a in $Rest) {
        switch ($a.ToLower()) {
            '--details' { $details = $true }
            default { Say FAIL "gk tempfiles: unknown option '$a'"; return }
        }
    }
    Write-Host 'GK TEMP FILES'
    $roots = @(
        @{ Name = 'USER TEMP'; Path = $env:TEMP }
        @{ Name = 'WINDOWS TEMP'; Path = 'C:\Windows\Temp' }
    )
    $reclaimable72 = [long]0
    foreach ($r in $roots) {
        Write-Host ''
        Write-Host $r.Name
        if (-not (Test-Path -LiteralPath $r.Path)) { Say WARN "$($r.Path): not found"; continue }
        $stats = Get-TempStats -Root $r.Path
        if (-not $stats) { Say WARN "$($r.Path): unreadable"; continue }
        Say INFO ('Path        : {0}' -f $r.Path)
        Say INFO ('Files       : {0:N0}' -f $stats.TotalFiles)
        Say INFO ('Dirs        : {0:N0}' -f $stats.TotalDirs)
        Say INFO ('Size        : {0}' -f (Format-Bytes $stats.TotalSize))
        Say INFO ('Older 24h   : {0:N0} files / {1}' -f $stats.Age24Files, (Format-Bytes $stats.Age24Size))
        Say INFO ('Older 72h   : {0:N0} files / {1}' -f $stats.Age72Files, (Format-Bytes $stats.Age72Size))
        Say INFO ('Older 7d    : {0:N0} files / {1}' -f $stats.Age7dFiles, (Format-Bytes $stats.Age7dSize))
        if ($stats.SkippedInaccessible -gt 0) { Say WARN ('Skipped (inaccessible): {0:N0}' -f $stats.SkippedInaccessible) }
        if ($stats.ReparseSkipped -gt 0) { Say INFO ('Reparse points skipped: {0:N0}' -f $stats.ReparseSkipped) }
        $reclaimable72 += $stats.Age72Size
        if ($details -and $stats.TopDirs.Count -gt 0) {
            Write-Host ''
            Write-Host ('{0,-30} {1,10} {2,10}  {3}' -f 'Folder', 'Files', 'Size', 'Oldest')
            Write-Host ('-' * 66)
            foreach ($d in $stats.TopDirs) {
                Write-Host ('{0,-30} {1,10:N0} {2,10}  {3}' -f $d.Name, $d.Files, (Format-Bytes $d.Size), (Format-Age $d.Oldest))
            }
            if ($stats.LargestFiles.Count -gt 0) {
                Write-Host ''; Write-Host 'Largest files'
                foreach ($f in $stats.LargestFiles) { Write-Host ('  {0,10}  {1}' -f (Format-Bytes $f.Length), $f.FullName) }
            }
            if ($stats.OldestFiles.Count -gt 0) {
                Write-Host ''; Write-Host 'Oldest significant files'
                foreach ($f in $stats.OldestFiles) { Write-Host ('  {0,6}  {1}' -f (Format-Age ((Get-Date) - $f.LastWriteTime)), $f.FullName) }
            }
        }
    }
    Write-Host ''
    Write-Host ("Potentially reclaimable (>72h): {0}" -f (Format-Bytes $reclaimable72))
    Write-Host ''
    Write-Host 'No files were deleted.'
    Write-Host 'Run:'
    Write-Host '  gk tempfiles clean --dry-run'
    Write-Host 'to evaluate safe cleanup candidates.'
}

function Parse-CleanFlags([string[]]$Rest) {
    $f = [pscustomobject]@{ DryRun = $false; System = $false; OlderThan = $null }
    for ($i = 0; $i -lt $Rest.Count; $i++) {
        switch ($Rest[$i].ToLower()) {
            '--dry-run' { $f.DryRun = $true }
            '--system' { $f.System = $true }
            '--older-than' {
                $i++
                if ($i -ge $Rest.Count) { throw 'gk tempfiles clean: --older-than requires a value (e.g. 72h, 7d)' }
                $f.OlderThan = $Rest[$i]
            }
            default { throw "gk tempfiles clean: unknown option '$($Rest[$i])'" }
        }
    }
    $f
}

# Single-pass, gate-by-gate cleanup of one approved root. Never recurses outside $Root,
# never follows reparse points, never forces deletion past a normal Remove-Item failure.
function Invoke-TempCleanRoot {
    param([string]$Root, [TimeSpan]$Threshold, [switch]$DryRun)
    $now = Get-Date
    $rootDi = [IO.DirectoryInfo]::new($Root)
    $rootFull = $rootDi.FullName.TrimEnd('\')
    $deleted = 0; $recovered = [long]0
    $locked = 0; $recent = 0; $denied = 0; $reparse = 0; $other = 0
    $dirsSeen = [System.Collections.Generic.List[string]]::new()
    $stack = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
    $stack.Push($rootDi)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        $dirsSeen.Add($dir.FullName)
        $entries = $null
        try { $entries = $dir.EnumerateFileSystemInfos() } catch { $denied++; continue }
        foreach ($e in $entries) {
            $isReparse = ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0
            if ($e -is [System.IO.DirectoryInfo]) {
                if ($isReparse) { $reparse++; continue }
                $stack.Push($e)
                continue
            }
            if ($isReparse) { $reparse++; continue }
            # Gate 2: containment - must remain under the approved root.
            if (-not ($e.FullName.Equals($rootFull, [StringComparison]::OrdinalIgnoreCase) -or
                    $e.FullName.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase))) {
                $other++; continue
            }
            # Gate 1: age.
            $capturedLen = $null; $capturedWrite = $null
            try { $capturedLen = $e.Length; $capturedWrite = $e.LastWriteTimeUtc } catch { $denied++; continue }
            $age = $now.ToUniversalTime() - $capturedWrite
            if ($age -lt $Threshold) { $recent++; continue }
            # Gate 4: non-destructive exclusive-open probe; handle released immediately.
            $fh = $null
            try {
                $fh = [IO.File]::Open($e.FullName, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            }
            catch [System.UnauthorizedAccessException] { $denied++; continue }
            catch { $locked++; continue }
            finally { if ($fh) { $fh.Close() } }
            if ($DryRun) { $deleted++; $recovered += $capturedLen; continue }
            # Gate 5: re-check metadata immediately before deleting (race-condition guard).
            try {
                $fresh = [IO.FileInfo]::new($e.FullName)
                if (-not $fresh.Exists -or $fresh.LastWriteTimeUtc -ne $capturedWrite -or $fresh.Length -ne $capturedLen) {
                    $other++; continue
                }
            }
            catch { $other++; continue }
            # Gate 6: normal deletion only - no -Force (which can override read-only/hidden
            # attributes and mask an uncertain state). A file that resists plain deletion
            # is treated the same as any other unsafe candidate: skipped, not overridden.
            try {
                Remove-Item -LiteralPath $e.FullName -ErrorAction Stop
                $deleted++; $recovered += $capturedLen
            }
            catch { $other++ }
        }
    }
    if (-not $DryRun) {
        # Remove now-empty directories, deepest first. Never the root; never non-empty.
        $dirsSeen | Sort-Object Length -Descending | ForEach-Object {
            if ($_ -eq $rootFull) { return }
            try {
                $di = [IO.DirectoryInfo]::new($_)
                if (-not $di.Exists) { return }
                if (($di.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return }
                $hasAny = $di.EnumerateFileSystemInfos() | Select-Object -First 1
                if (-not $hasAny) { Remove-Item -LiteralPath $_ -ErrorAction Stop }
            }
            catch { }
        }
    }
    [pscustomobject]@{
        Deleted = $deleted; RecoveredBytes = $recovered
        Locked = $locked; TooRecent = $recent; AccessDenied = $denied; Reparse = $reparse; Other = $other
    }
}

$script:MinCleanAge = [TimeSpan]::FromHours(24)
$script:DefaultCleanAge = [TimeSpan]::FromHours(72)

function Cmd-TempFilesClean([string[]]$Rest) {
    try { $flags = Parse-CleanFlags $Rest } catch { Say FAIL $_.Exception.Message; return }
    $thresholdLabel = '72h'
    $threshold = $script:DefaultCleanAge
    if ($flags.OlderThan) {
        try { $threshold = Parse-Age $flags.OlderThan } catch { Say FAIL $_.Exception.Message; return }
        if ($threshold -lt $script:MinCleanAge) {
            Say FAIL "gk tempfiles clean: --older-than $($flags.OlderThan) is below the minimum allowed 24h; refusing"
            return
        }
        $thresholdLabel = $flags.OlderThan
    }
    $roots = @(@{ Name = 'USER TEMP'; Path = $env:TEMP })
    if ($flags.System) { $roots += @{ Name = 'WINDOWS TEMP'; Path = 'C:\Windows\Temp' } }

    Write-Host ('GK TEMP CLEANUP{0}' -f $(if ($flags.DryRun) { ' (DRY RUN)' } else { '' }))
    $totalDeleted = 0; $totalRecovered = [long]0
    $sumLocked = 0; $sumRecent = 0; $sumDenied = 0; $sumReparse = 0; $sumOther = 0
    foreach ($r in $roots) {
        if (-not (Test-Path -LiteralPath $r.Path)) { Say WARN "$($r.Path): not found"; continue }
        if (-not (Test-SafeTempRoot $r.Path)) { Say FAIL "$($r.Path): refusing - does not look like a safe temp root"; continue }
        $result = Invoke-TempCleanRoot -Root $r.Path -Threshold $threshold -DryRun:$flags.DryRun
        $totalDeleted += $result.Deleted
        $totalRecovered += $result.RecoveredBytes
        $sumLocked += $result.Locked
        $sumRecent += $result.TooRecent
        $sumDenied += $result.AccessDenied
        $sumReparse += $result.Reparse
        $sumOther += $result.Other
        if ($r.Name -eq 'WINDOWS TEMP' -and $result.AccessDenied -gt 0) { Say WARN 'SYSTEM TEMP: PARTIAL / ACCESS DENIED' }
    }
    Write-Host ''
    Write-Host ('Threshold       : >{0}' -f $thresholdLabel)
    if ($flags.DryRun) {
        Write-Host ('Would delete    : {0:N0} files / {1}' -f $totalDeleted, (Format-Bytes $totalRecovered))
    }
    else {
        Write-Host ('Deleted         : {0:N0} files' -f $totalDeleted)
        Write-Host ('Recovered       : {0}' -f (Format-Bytes $totalRecovered))
    }
    Write-Host ''
    Write-Host 'SKIPPED'
    Write-Host ('Possibly active : {0:N0}' -f $sumLocked)
    Write-Host ('Too recent      : {0:N0}' -f $sumRecent)
    Write-Host ('Access denied   : {0:N0}' -f $sumDenied)
    Write-Host ('Reparse points  : {0:N0}' -f $sumReparse)
    Write-Host ('Other           : {0:N0}' -f $sumOther)
    Write-Host ''
    Write-Host 'No processes were stopped.'
    Write-Host 'No permissions were changed.'
    if ($sumDenied -gt 0) { Say WARN "$sumDenied item(s) access denied" }
}

function Get-RestAfter([string[]]$Arr, [int]$Skip) {
    if ($Arr.Count -le $Skip) { @() } else { $Arr[$Skip..($Arr.Count - 1)] }
}

function Cmd-TempFilesDispatch([string[]]$Rest) {
    if ($Rest.Count -gt 0 -and $Rest[0].ToLower() -eq 'clean') {
        Cmd-TempFilesClean (Get-RestAfter $Rest 1)
    }
    else {
        Cmd-TempFilesInspect $Rest
    }
}

# --- gk codex / gk codex doctor -------------------------------------------------------

function Test-IsElevated {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($id)
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-CodexHome {
    if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
}

function Get-WtCommand { Get-Command wt.exe -ErrorAction SilentlyContinue }
function Get-CodexCommand { Get-Command codex -ErrorAction SilentlyContinue }
function Get-PwshCommand {
    $processPath = [Environment]::ProcessPath
    if ($processPath -and (Split-Path -Leaf $processPath) -ieq 'pwsh.exe' -and (Test-Path -LiteralPath $processPath)) {
        return [pscustomobject]@{ Source = $processPath }
    }
    $pshomePwsh = Join-Path $PSHOME 'pwsh.exe'
    if (Test-Path -LiteralPath $pshomePwsh) { return [pscustomobject]@{ Source = $pshomePwsh } }
    Get-Command pwsh -ErrorAction SilentlyContinue
}

# Pure decision function so the refusal logic is testable without real elevation,
# real wt.exe/codex/pwsh presence, or launching anything.
function Get-CodexLaunchBlocker {
    param([bool]$Elevated, $WtCommand, $CodexCommand, $PwshCommand)
    if ($Elevated) {
        return 'gk codex: refusing to launch from an elevated (Administrator) shell - open a normal, non-elevated terminal and run "gk codex" there'
    }
    if (-not $WtCommand) { return 'gk codex: Windows Terminal (wt.exe) not found on PATH' }
    if (-not $CodexCommand) { return 'gk codex: codex CLI not found on PATH' }
    if (-not $PwshCommand) { return 'gk codex: PowerShell 7 (pwsh) not found on PATH - required to host codex inside Windows Terminal' }
    return $null
}

# Builds (but does not start) the process launch description: Windows Terminal opens at
# $Cwd and hosts a pwsh tab that itself types `codex`, exactly as a person would
# interactively. This deliberately does NOT try to directly exec the resolved codex
# command path - on this machine `codex` resolves to codex.ps1, an ExternalScript, which
# cannot be launched directly by CreateProcess (that was the prior bug: "the system
# cannot find the file specified"). Letting the child pwsh perform its own PATH/command
# resolution for the literal word "codex" matches what already works interactively, and
# keeps resolution fully dynamic - no codex path is ever hard-coded here.
# Every token is a distinct ProcessStartInfo.ArgumentList entry (never a concatenated
# string), so spaces/Unicode in $Cwd or $PwshPath need no manual quoting.

# Only names are accepted on the command line; values stay in process memory.
function Get-CodexSessionEnv([string[]]$Rest) {
    $selected = @{}
    for ($i = 0; $i -lt $Rest.Count; $i += 2) {
        $option = $Rest[$i]
        if ($option -notin '--inherit-env', '--inherit-prefix') { throw 'gk codex: unknown option (see gk help)' }
        if ($i + 1 -ge $Rest.Count) { throw "gk codex: $option requires variable names or a prefix" }
        foreach ($name in ($Rest[$i + 1] -split ',')) {
            if ($name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw 'gk codex: invalid environment variable name or prefix' }
            $names = @($name)
            if ($option -eq '--inherit-prefix') {
                $names = @([Environment]::GetEnvironmentVariables('Process').Keys | Where-Object { $_.StartsWith($name, [StringComparison]::OrdinalIgnoreCase) })
                if (-not $names.Count) { throw "gk codex: no session variables match prefix $name" }
            }
            foreach ($key in $names) {
                if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw 'gk codex: matched environment variable has an unsupported name' }
                # Reserved until authenticated SI transport is verified without secret argv.
                # Refuse before reading values or forwarding them to model-invoked tools.
                if ($key -imatch '^GK_SI_') { throw 'gk codex: SI telemetry is blocked pending verified secure transport' }
                $value = [Environment]::GetEnvironmentVariable($key, 'Process')
                if ($null -eq $value) { throw "gk codex: requested session variable $key is missing" }
                $selected[$key] = $value
            }
        }
    }
    return $selected
}

function New-CodexEnvPipe([string]$Name) {
    [IO.Pipes.NamedPipeServerStream]::new($Name, [IO.Pipes.PipeDirection]::InOut, 1,
        [IO.Pipes.PipeTransmissionMode]::Byte,
        ([IO.Pipes.PipeOptions]::Asynchronous -bor [IO.Pipes.PipeOptions]::CurrentUserOnly))
}

function Send-CodexSessionEnv($Pipe, [hashtable]$Values, [int]$TimeoutMs = 30000) {
    $writer = $null; $reader = $null
    try {
        if (-not $Pipe.WaitForConnectionAsync().Wait($TimeoutMs)) { throw 'handoff timeout' }
        $writer = [IO.StreamWriter]::new($Pipe, [Text.UTF8Encoding]::new($false), 4096, $true)
        $writer.AutoFlush = $true
        $reader = [IO.StreamReader]::new($Pipe, [Text.Encoding]::UTF8, $false, 4096, $true)
        # Serialize values through .NET, avoiding PowerShell cmdlet parameter/pipeline logging.
        $json = [Text.Json.JsonSerializer]::Serialize($Values, [hashtable], [Text.Json.JsonSerializerOptions]::new())
        if (-not $writer.WriteLineAsync($json).Wait($TimeoutMs)) { throw 'handoff timeout' }
        $ack = $reader.ReadLineAsync()
        if (-not $ack.Wait($TimeoutMs) -or $ack.Result -ne 'IMPORTED') { throw 'handoff failed' }
    }
    finally {
        if ($reader) { $reader.Dispose() }
        if ($writer) { $writer.Dispose() }
        $Pipe.Dispose()
    }
}

# This generated command contains only a random pipe name, never names/values from the caller.
function Get-CodexEnvBootstrap([string]$PipeName) {
    if ($PipeName -notmatch '^gk-codex-[a-f0-9]{32}$') { throw 'invalid handoff pipe name' }
    $template = @'
$pipe = [IO.Pipes.NamedPipeClientStream]::new('.', '__PIPE__', [IO.Pipes.PipeDirection]::InOut, [IO.Pipes.PipeOptions]::Asynchronous)
$reader = $null; $writer = $null; $ready = $false
try {
    $pipe.Connect(30000)
    $reader = [IO.StreamReader]::new($pipe, [Text.Encoding]::UTF8, $false, 4096, $true)
    $writer = [IO.StreamWriter]::new($pipe, [Text.UTF8Encoding]::new($false), 4096, $true)
    $writer.AutoFlush = $true
    $read = $reader.ReadLineAsync()
    if (-not $read.Wait(30000) -or $null -eq $read.Result) { throw 'handoff failed' }
    $values = [Text.Json.JsonSerializer]::Deserialize($read.Result, [Collections.Generic.Dictionary[string,string]], [Text.Json.JsonSerializerOptions]::new())
    foreach ($name in $values.Keys) {
        if ($name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$' -or $values[$name] -isnot [string]) { throw 'invalid handoff' }
        if ($name -imatch '^GK_SI_') { throw 'SI telemetry transport not qualified' }
    }
    foreach ($name in $values.Keys) { [Environment]::SetEnvironmentVariable($name, $values[$name], 'Process') }
    # Task commands get a core Windows environment plus exactly the requested names.
    # Only names enter CLI config overrides, never values; no config file is written.
    $allowed = @('PATH','SYSTEMROOT','WINDIR','TEMP','TMP','USERPROFILE','HOME','HOMEDRIVE','HOMEPATH','COMSPEC','PATHEXT','LOCALAPPDATA','APPDATA','PROGRAMFILES','PROGRAMFILES(X86)','PROGRAMDATA','PSModulePath') + @($values.Keys)
    $policy = 'shell_environment_policy={inherit="all",ignore_default_excludes=true,exclude=[],set={},include_only=' + (ConvertTo-Json -InputObject @($allowed) -Compress) + '}'
    $values.Clear(); $values = $null; $read = $null
    $writer.WriteLine('IMPORTED')
    $ready = $true
}
catch { [Console]::Error.WriteLine('gk codex: session environment import failed; Codex was not started') }
finally {
    if ($reader) { $reader.Dispose() }
    if ($writer) { $writer.Dispose() }
    $pipe.Dispose()
}
if ($ready) {
    codex -c $policy
}
'@
    return $template.Replace('__PIPE__', $PipeName)
}

function New-CodexLaunchStartInfo([string]$WtPath, [string]$Cwd, [string]$PwshPath, [string]$PipeName) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $WtPath
    $psi.ArgumentList.Add('-d')
    $psi.ArgumentList.Add($Cwd)
    $psi.ArgumentList.Add($PwshPath)
    $psi.ArgumentList.Add('-NoExit')
    if ($PipeName) {
        $psi.ArgumentList.Add('-EncodedCommand')
        $psi.ArgumentList.Add([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes((Get-CodexEnvBootstrap $PipeName))))
    }
    else {
        $psi.ArgumentList.Add('-Command')
        $psi.ArgumentList.Add('codex')
    }
    $psi.UseShellExecute = $true
    $psi
}

function Cmd-Codex([hashtable]$SessionEnv = @{}) {
    if (-not $IsWindows) { Say FAIL 'gk codex: Windows only'; return }
    $wt = Get-WtCommand
    $codex = Get-CodexCommand
    $pwshCmd = Get-PwshCommand
    $blocker = Get-CodexLaunchBlocker -Elevated (Test-IsElevated) -WtCommand $wt -CodexCommand $codex -PwshCommand $pwshCmd
    if ($blocker) { Say FAIL $blocker; return }
    $cwd = (Get-Location).Path
    $pipe = $null; $pipeName = $null
    try {
        if ($SessionEnv.Count) {
            $pipeName = "gk-codex-$([guid]::NewGuid().ToString('N'))"
            $pipe = New-CodexEnvPipe $pipeName
        }
        $psi = New-CodexLaunchStartInfo -WtPath $wt.Source -Cwd $cwd -PwshPath $pwshCmd.Source -PipeName $pipeName
        [void][System.Diagnostics.Process]::Start($psi)
        if ($pipe) { Send-CodexSessionEnv $pipe $SessionEnv }
    }
    catch {
        if ($SessionEnv.Count) { Say FAIL 'gk codex: Windows Terminal launch or session environment handoff failed' }
        else { Say FAIL "gk codex: failed to launch Windows Terminal: $($_.Exception.Message)" }
        return
    }
    finally {
        if ($pipe) { $pipe.Dispose() }
        $SessionEnv.Clear()
    }
    Say OK "launched Windows Terminal (pwsh) targeting '$cwd'; Codex is starting inside it (not independently confirmed from here)"
}

function Cmd-CodexDoctor {
    Write-Host 'GK CODEX DOCTOR (read-only)'
    Write-Host ''

    Say INFO "machine: $(Get-GkMachineName)"
    Say INFO "GK-CLI root: $PSScriptRoot"
    Say INFO "GK-CLI branch/commit: $(Get-GkBranch) / $(Get-GkCommit)"
    Say INFO "cwd: $((Get-Location).Path)"
    Say-Tool 'pwsh' @('--version')
    Say-Tool 'git' @('--version')

    $codex = Get-CodexCommand
    if ($codex) {
        $ver = $null
        try { $ver = ((& codex --version) 2>&1 | Select-Object -First 1) } catch { $ver = "version check failed: $($_.Exception.Message)" }
        Say OK "codex CLI: $($codex.Source)"
        Say INFO "codex version: $ver"
    }
    else {
        Say FAIL 'codex CLI not found on PATH'
    }

    $wt = Get-WtCommand
    if ($wt) { Say OK "Windows Terminal: $($wt.Source)" } else { Say FAIL 'Windows Terminal (wt.exe) not found on PATH' }

    $shimStatus, $shimText = Get-GkShimHealth
    Say $shimStatus $shimText

    if ($env:WT_SESSION) { Say INFO "current terminal: Windows Terminal (WT_SESSION=$env:WT_SESSION)" }
    else { Say INFO 'current terminal: WT_SESSION not set (likely ConsoleHost or another host; not reliably detectable beyond this)' }

    Say INFO ('elevation     : {0}' -f $(if (Test-IsElevated) { 'elevated (Administrator)' } else { 'non-elevated' }))

    $pwshCmd = Get-PwshCommand
    $blocker = Get-CodexLaunchBlocker -Elevated (Test-IsElevated) -WtCommand $wt -CodexCommand $codex -PwshCommand $pwshCmd
    if ($blocker) { Say WARN "launch check: $blocker" }
    else { Say OK 'launch check: gk codex can start Windows Terminal with pwsh from this shell' }

    $codexHome = Get-CodexHome
    $homeSource = if ($env:CODEX_HOME) { 'CODEX_HOME env var' } else { 'default (~/.codex)' }
    if (Test-Path -LiteralPath $codexHome) { Say OK "CODEX_HOME: $codexHome ($homeSource)" }
    else { Say WARN "CODEX_HOME: $codexHome ($homeSource) - not found" }

    $sandbox = Join-Path $codexHome '.sandbox'
    if (Test-Path -LiteralPath $sandbox) { Say OK "sandbox directory present: $sandbox" }
    else { Say WARN "sandbox directory not found: $sandbox" }

    $sandboxBin = Join-Path $codexHome '.sandbox-bin'
    if (Test-Path -LiteralPath $sandboxBin) {
        $helpers = @(Get-ChildItem -LiteralPath $sandboxBin -Filter '*.exe' -ErrorAction SilentlyContinue)
        Say OK ("sandbox-bin present: $sandboxBin ({0} helper executable(s))" -f $helpers.Count)
    }
    else { Say WARN "sandbox-bin not found: $sandboxBin" }

    $cwd = (Get-Location).Path
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) {
        Say WARN 'git: not available; skipping cwd work-tree checks'
        return
    }

    $g = @('-C', $cwd, '--no-optional-locks')
    $isRepoOut = git @g rev-parse --is-inside-work-tree 2>&1
    $isRepoCode = $LASTEXITCODE
    if ($isRepoOut -match '(?i)dubious ownership|safe\.directory') {
        Say WARN "git ownership warning detected: $isRepoOut"
    }
    if ($isRepoCode -eq 0 -and $isRepoOut -match 'true') {
        Say OK 'git: cwd is inside a work tree'
        $branch = git @g branch --show-current 2>&1
        Say INFO "git branch: $branch"
        $statusOut = @(git @g status --porcelain 2>&1)
        if ($LASTEXITCODE -eq 0) { Say INFO "git working tree: $($statusOut.Count) changed file(s)" }
    }
    elseif ($isRepoOut -notmatch '(?i)dubious ownership|safe\.directory') {
        Say INFO 'git: cwd is not inside a readable git work tree'
    }
}

function Cmd-CodexDispatch([string[]]$Rest) {
    if ($Rest.Count -eq 0) { Cmd-Codex; return }
    if ($Rest[0].ToLower() -eq 'doctor') {
        if ($Rest.Count -gt 1) { Say FAIL "gk codex doctor: unexpected argument '$($Rest[1])'"; return }
        Cmd-CodexDoctor
        return
    }
    try { $selected = Get-CodexSessionEnv $Rest }
    catch { Say FAIL $_.Exception.Message; return }
    Cmd-Codex -SessionEnv $selected
}

. (Join-Path $PSScriptRoot 'modules/foundation.ps1')
. (Join-Path $PSScriptRoot 'modules/product.ps1')
. (Join-Path $PSScriptRoot 'modules/reports.ps1')

$script:Commands = [ordered]@{
    'update'           = @{ Run = { Cmd-UpdateDispatch @() }; Desc = 'check GK-CLI and tool versions; safe optional updates' }

    'help'             = @{ Run = { Cmd-Help };            Desc = 'show this list' }
    'doctor'           = @{ Run = { Cmd-UniversalDoctor }; Desc = 'portable read-only health summary' }
    'version'          = @{ Run = { Say INFO ((Get-Content (Join-Path $PSScriptRoot 'VERSION') -Raw).Trim()) }; Desc = 'installed version (offline)' }
    'terminal'         = @{ Run = { Cmd-Terminal @() }; Desc = 'optional terminal adapters; gk terminal help for usage' }
    'disk'             = @{ Run = { Cmd-Disk };            Desc = 'drive free space, low space flagged' }
    'memory'           = @{ Run = { Cmd-Memory };          Desc = 'installed, used and available physical RAM' }
    'memory --details' = @{ Run = { Cmd-Memory -Details }; Desc = 'RAM modules, slots and top memory processes' }
    'ai benchmark'     = @{ Run = { Cmd-AiDispatch @('benchmark') }; Desc = 'benchmark local Ollama model using fixed synthetic prompts' }
    'processes'        = @{ Run = { Cmd-Processes };       Desc = 'top processes by memory and CPU' }
    'ollama status'    = @{ Run = { Cmd-OllamaStatus };    Desc = 'Ollama server and model status' }
    'backup'           = @{ Run = { Cmd-Help }; Desc = 'interactive verified file backup/transfer (gk backup -DryRun)' }
    'tempfiles'        = @{ Run = { Cmd-TempFilesInspect @() }; Desc = 'inspect temp files and reclaimable space (see: gk help)' }
    'codex'            = @{ Run = { Cmd-CodexDispatch @() }; Desc = 'launch Codex in a new Windows Terminal window (see: gk help)' }
    'setup machine'    = @{ Run = { Cmd-UniversalDoctor }; Desc = 'machine diagnostics/bootstrap preflight' }
}

function Cmd-AiDispatch([string[]]$Rest) {
    if ($null -eq $Rest -or $Rest.Count -eq 0 -or $Rest[0] -ne 'benchmark') {
        Say FAIL 'Usage: gk ai benchmark [--dry-run] [--runs 1..5] [--model INSTALLED_MODEL]'
        $script:Worst = 64
        return
    }
    $runner = Join-Path $PSScriptRoot 'scripts\ai-benchmark.ps1'
    if (-not (Test-Path -LiteralPath $runner)) { Say FAIL 'GK AI benchmark script missing'; return }
    # Keep a one-item option list as an array: conditional expressions unroll it to a scalar string.
    $remaining = @()
    if ($Rest.Count -gt 1) { $remaining = @($Rest[1..($Rest.Count - 1)]) }
    & $runner 'run' @remaining
    $code = $LASTEXITCODE
    if ($code -notin @(0,1,2,64)) { Say FAIL "GK AI benchmark returned unexpected exit code: $code"; return }
    if ($code -eq 64) { $script:Worst = 64 }
    elseif ($code -eq 1) { $script:Worst = 1 }
    elseif ($code -eq 2 -and $script:Worst -eq 0) { $script:Worst = 2 }
}

function Cmd-UpdateDispatch([string[]]$Rest) {
    if ($Rest.Count -and $Rest[0] -eq 'self') { . (Join-Path $PSScriptRoot 'modules/distribution.ps1'); Invoke-GkSelfUpdate @(Get-RestAfter $Rest 1); return }
    if ($Rest.Count -and $Rest[0] -eq 'tools') { . (Join-Path $PSScriptRoot 'modules/updates.ps1'); Invoke-GkUpdateCenter @(Get-RestAfter $Rest 1); return }
    if ($Rest.Count -and $Rest[0] -eq 'packages') { . (Join-Path $PSScriptRoot 'modules/updates.ps1'); Invoke-GkPackageInventory @(Get-RestAfter $Rest 1); return }
    $updater = Join-Path $PSScriptRoot 'scripts\update.ps1'
    if (-not (Test-Path -LiteralPath $updater)) { Say FAIL 'GK updater script missing'; return }
    # PowerShell can pass a null/empty positional value when a subcommand has
    # no remainder. Always dispatch the documented default explicitly.
    if ($null -eq $Rest -or $Rest.Count -eq 0 -or
        ($Rest.Count -eq 1 -and [string]::IsNullOrWhiteSpace($Rest[0]))) {
        & $updater 'check'
    }
    else {
        & $updater @Rest
    }
    $exitCode = $LASTEXITCODE
    if ($exitCode -notin @(0,1,2,64)) { Say FAIL "GK updater returned unexpected exit code: $exitCode"; return }
    if ($exitCode -eq 1) { $script:Worst = 1 }
    elseif ($exitCode -eq 2 -and $script:Worst -eq 0) { $script:Worst = 2 }
    elseif ($exitCode -eq 64) { $script:Worst = 64 }
}



function Cmd-Help { Show-GkHelp }
function Invoke-Gk([string[]]$Words) {
    $script:Worst = 0
    if ($Words.Count -ge 2 -and $Words[0] -eq 'tempfiles' -and $Words[1] -eq 'clean' -and $Words -notcontains '--dry-run') {
        if (!(Test-GkInteractive)) { Say WARN 'Deletion requires interactive confirmation. Use --dry-run for automation.'; return 2 }
        if ((Read-Host 'This deletes eligible temporary files. Type DELETE to confirm') -cne 'DELETE') { Say SKIP 'Cancelled'; return 0 }
    }
    if (!$Words.Count) { if(Test-GkInteractive){Show-GkMenu}else{Show-GkHelp}; return $script:Worst }
    if ($Words[0] -in @('menu','help','features','examples','tutorial','whatsnew','docs','language','github','usage','discover','tools','trust','reports')) { Invoke-GkProduct $Words; return $script:Worst }
    if ($Words.Count -gt 0 -and $Words[0] -eq 'terminal') {
        $module = Join-Path $PSScriptRoot 'modules/terminal.ps1'
        if (-not (Test-Path -LiteralPath $module)) { Say WARN 'terminal module not installed'; return $script:Worst }
        . $module
        Cmd-Terminal (Get-RestAfter $Words 1)
        return $script:Worst
    }
    if (-not $IsWindows -and $Words.Count -gt 0 -and
        ($Words[0] -in @('tempfiles', 'codex'))) {
        $reason = switch ($Words[0]) {
            'tempfiles' { 'inspects and cleans Windows %TEMP% and C:\Windows\Temp; Linux temporary storage is managed by systemd-tmpfiles' }
            'codex' { 'launches Codex in Windows Terminal; on Linux use: terminal open --codex' }
            default { 'controls a Windows desktop component' }
        }
        Say 'N/A' "$($Words[0]): unsupported on $(Get-GkPlatform) ($reason). No changes made."
        # Not performed is still attention for scripts, as before.
        if ($script:Worst -eq 0) { $script:Worst = 2 }
        return $script:Worst
    }
    if ($Words.Count -gt 0 -and $Words[0].ToLower() -eq 'tempfiles') {
        Cmd-TempFilesDispatch (Get-RestAfter $Words 1)
        return $script:Worst
    }
    if ($Words.Count -gt 0 -and $Words[0].ToLower() -eq 'ai') {
        Cmd-AiDispatch (Get-RestAfter $Words 1)
        return $script:Worst
    }
    if ($Words.Count -gt 0 -and $Words[0].ToLower() -eq 'update') {
        Cmd-UpdateDispatch (Get-RestAfter $Words 1)
        return $script:Worst
    }
    if ($Words.Count -gt 0 -and $Words[0].ToLower() -eq 'codex') {
        Cmd-CodexDispatch (Get-RestAfter $Words 1)
        return $script:Worst
    }
    if ($Words.Count -gt 0 -and $Words[0].ToLowerInvariant() -eq 'backup' -and
        -not ($Words.Count -eq 2 -and $Words[1].ToLowerInvariant() -eq 'status')) {
        $runner = Join-Path $PSScriptRoot 'scripts\backup-transfer.ps1'
        if (!(Test-Path -LiteralPath $runner -PathType Leaf)) {
            Say FAIL 'GK backup-transfer script is missing'
            return 1
        }
        $rest = @(Get-RestAfter $Words 1)
        $opts = @{}
        for ($i = 0; $i -lt $rest.Count; $i++) {
            $name = [string]$rest[$i]
            if ($name -ieq '-DryRun') { $opts.DryRun = $true; continue }
            $param = switch ($name.ToLowerInvariant()) {
                '-source' { 'Source' }
                '-destinationroot' { 'DestinationRoot' }
                '-foldername' { 'FolderName' }
                '-mode' { 'Mode' }
                default { $null }
            }
            if (!$param -or $i + 1 -ge $rest.Count) {
                Say FAIL 'Usage: gk backup [-Source PATH] [-DestinationRoot PATH] [-FolderName NAME] [-Mode Copy|Move] [-DryRun]'
                return 64
            }
            $i++
            $opts[$param] = [string]$rest[$i]
        }
        if (!(Test-GkInteractive) -and (!$opts.DryRun -or !$opts.Source -or !$opts.DestinationRoot -or !$opts.FolderName)) {
            Say WARN 'Backup requires interactive confirmation. For automation use all paths with -DryRun; no files changed.'
            return 2
        }
        & $runner @opts
        return [int]$LASTEXITCODE
    }
    $key = ($Words -join ' ').Trim().ToLower()
    if (-not $key) { $key = 'help' }
    if (-not $script:Commands.Contains($key)) {
        [Console]::Error.WriteLine("gk: unknown command '$key'"); Cmd-Help; return 64
    }
    & $script:Commands[$key].Run
    return $script:Worst
}

# Dot-sourcing (used by tests) loads the functions without running anything.
if ($MyInvocation.InvocationName -ne '.') { exit (Invoke-Gk $args) }
