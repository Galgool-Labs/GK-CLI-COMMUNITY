#Requires -Version 7
# GK-CLI: interactive file/folder backup. Copy is the default.
# No mirroring. No deletion of unrelated destination files.
# MOVE deletes source FILES only after full SHA-256 verification and separate consent.
[CmdletBinding()]
param(
    [string]$Source = '',
    [string]$DestinationRoot = '',
    [string]$FolderName = '',
    [ValidateSet('Copy','Move')][string]$Mode = 'Copy',
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'

function Say([string]$s, [string]$color = 'Gray') { Write-Host $s -ForegroundColor $color }
function Ask([string]$label, [string]$default = '') {
    do {
        $hint = if ($default) { " [$default]" } else { '' }
        $v = (Read-Host "$label$hint").Trim().Trim('"').Trim("'")
        if (!$v) { $v = $default }
        if (!$v) { Say 'Value required; Ctrl+C cancels.' 'Yellow' }
    } until ($v)
    return $v
}
function Pick([string]$title, [string[]]$options) {
    Say $title 'Cyan'
    foreach ($o in $options) { Say "  $o" }
    do { $v = (Read-Host 'Choose').Trim() } until ($v -in @($options | ForEach-Object { ($_ -split '\s',2)[0] }))
    return $v
}
function Full([string]$p) {
    $v = [IO.Path]::GetFullPath($p)
    if ($v -ieq [IO.Path]::GetPathRoot($v)) { return $v }
    return $v.TrimEnd('\','/')
}
function Nested([string]$a, [string]$b) {
    $a = $a.TrimEnd('\','/'); $b = $b.TrimEnd('\','/')
    return $a.Equals($b,[StringComparison]::OrdinalIgnoreCase) -or
        $a.StartsWith($b + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)
}
function NoLink([IO.FileSystemInfo]$x) {
    if (($x.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Links/junctions are not supported: $($x.FullName)"
    }
}
function Hash([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256 -ErrorAction Stop).Hash }
function CopyChecked([string]$src, [string]$dst, [bool]$overwrite) {
    $parent = Split-Path -Parent $dst
    if (!(Test-Path -LiteralPath $parent -PathType Container)) {
        [void](New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop)
    }
    $stage = Join-Path $parent ('.gk-stage-' + [guid]::NewGuid().ToString('N'))
    $original = $null
    $hash = Hash $src
    try {
        [IO.File]::Copy($src,$stage,$false)
        if ((Hash $stage) -ne $hash -or (Hash $src) -ne $hash) {
            throw "The source changed or the staged copy differs: $src"
        }
        if (Test-Path -LiteralPath $dst) {
            if (!$overwrite) { throw "File appeared at destination; refusing overwrite: $dst" }
            if (!(Test-Path -LiteralPath $dst -PathType Leaf)) { throw "Destination is not a file: $dst" }
            NoLink (Get-Item -LiteralPath $dst -Force)
            $original = Join-Path $parent ('.gk-previous-' + [guid]::NewGuid().ToString('N'))
            [IO.File]::Move($dst,$original)
        }
        try {
            [IO.File]::Move($stage,$dst)
            if ((Hash $dst) -ne $hash) { throw "Final destination hash failed: $dst" }
        } catch {
            if ($original -and (Test-Path -LiteralPath $original -PathType Leaf)) {
                if (Test-Path -LiteralPath $dst -PathType Leaf) { Remove-Item -LiteralPath $dst -Force }
                [IO.File]::Move($original,$dst)
                $original = $null
            }
            throw
        }
        if ($original) { Remove-Item -LiteralPath $original -Force -ErrorAction Stop }
        return $hash
    } finally {
        if (Test-Path -LiteralPath $stage -PathType Leaf) {
            Remove-Item -LiteralPath $stage -Force -ErrorAction SilentlyContinue
        }
        # If a rollback failed, leave .gk-previous-* in place for manual recovery.
    }
}

try {
    Say 'GK-CLI BACKUP / TRANSFER (SHA-256)' 'Cyan'
    Say 'COPY is the safe default; no source files are deleted.' 'Gray'
    if (!$PSBoundParameters.ContainsKey('Mode') -and !$DryRun) {
        $v = Pick 'Operation:' @('1 COPY (recommended)', '2 MOVE (delete only after verification)', '0 Cancel')
        if ($v -eq '0') { exit 130 }
        if ($v -eq '2') { $Mode = 'Move' }
    }
    if (!$Source) { $Source = Ask 'Source file or folder' }
    if (!(Test-Path -LiteralPath $Source)) { throw "Source does not exist: $Source" }
    $item = Get-Item -LiteralPath $Source -Force
    NoLink $item
    $from = Full $item.FullName
    if (!$DestinationRoot) { $DestinationRoot = Ask 'Destination root' }
    $root = Full $DestinationRoot
    $volume = [IO.Path]::GetPathRoot($root)
    if (!$volume -or !(Test-Path -LiteralPath $volume -PathType Container)) {
        throw "Destination drive/share unavailable: $volume"
    }
    if (Test-Path -LiteralPath $root -PathType Leaf) { throw "Destination root is a file: $root" }
    if (!(Test-Path -LiteralPath $root -PathType Container)) {
        $v = Pick "Create missing destination root $root ?" @('1 Yes', '0 Cancel')
        if ($v -eq '0') { exit 130 }
        if (!$DryRun) { [void](New-Item -ItemType Directory -Path $root -Force) }
    }
    if (!$FolderName) {
        $FolderName = Ask 'Destination folder name' ($item.Name + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    }
    $policy = 'New'
    while ($true) {
        if (!$FolderName -or $FolderName -in @('.','..') -or
            $FolderName.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
            $FolderName.Contains('\') -or $FolderName.Contains('/') -or
            $FolderName.EndsWith('.') -or $FolderName.EndsWith(' ')) {
            Say 'Folder name must be one valid directory name.' 'Yellow'
            $FolderName = Ask 'Different folder name'
            continue
        }
        $to = Full (Join-Path $root $FolderName)
        if ((Nested $to $from) -or (Nested $from $to)) {
            throw 'Source and destination overlap; stopped to prevent self-copy or data loss.'
        }
        if (!(Test-Path -LiteralPath $to)) { break }
        if (!(Test-Path -LiteralPath $to -PathType Container)) {
            Say 'A file exists at the destination folder path.' 'Yellow'
            $FolderName = Ask 'Different folder name'
            continue
        }
        NoLink (Get-Item -LiteralPath $to -Force)
        $answer = Pick "Destination folder already exists: $to" @(
            '1 Use it, SKIP different existing files',
            '2 Use it, OVERWRITE different existing files',
            '3 Pick a different folder name',
            '0 Cancel'
        )
        if ($answer -eq '0') { exit 130 }
        if ($answer -eq '3') { $FolderName = Ask 'Different folder name'; continue }
        if ($answer -eq '1') { $policy = 'Skip'; break }
        if ($answer -eq '2') {
            if ((Read-Host 'Type OVERWRITE to authorize replacing conflicting files') -cne 'OVERWRITE') {
                Say 'Overwrite was not approved.' 'Yellow'
                continue
            }
            $policy = 'Overwrite'; break
        }
    }
    if ($Mode -eq 'Move' -and !$DryRun) {
        if ((Read-Host 'MOVE can delete source files after verification. Type MOVE to allow this mode') -cne 'MOVE') {
            $Mode = 'Copy'; Say 'Using COPY instead.' 'Yellow'
        }
    }

    # Inventory before writing anything. Reject reparse points (including nested links).
    $files = [Collections.Generic.List[object]]::new()
    $dirs = [Collections.Generic.List[string]]::new()
    if ($item -is [IO.FileInfo]) {
        $files.Add([pscustomobject]@{Path=$from;Relative=$item.Name;Bytes=[long]$item.Length})
    } else {
        $baseDir = $from.TrimEnd('\','/')
        foreach ($child in (Get-ChildItem -LiteralPath $from -Recurse -Force -ErrorAction Stop)) {
            NoLink $child
            $rel = $child.FullName.Substring($baseDir.Length).TrimStart('\','/')
            if ($child -is [IO.DirectoryInfo]) { $dirs.Add($rel) }
            else { $files.Add([pscustomobject]@{Path=$child.FullName;Relative=$rel;Bytes=[long]$child.Length}) }
        }
    }
    [long]$bytes = 0
    foreach ($f in $files) { $bytes += $f.Bytes }
    $conflicts = @($files | Where-Object { Test-Path -LiteralPath (Join-Path $to $_.Relative) })
    Say "Source: $from"
    Say "Destination: $to"
    Say "Mode: $Mode | files: $($files.Count) | bytes: $bytes | existing paths: $($conflicts.Count) | policy: $policy" 'Cyan'
    if ($DryRun) { Say 'DRY RUN: nothing created, replaced or deleted.' 'Green'; exit 0 }
    if ((Pick 'Start verified transfer?' @('1 Yes','0 Cancel')) -eq '0') { exit 130 }

    if (!(Test-Path -LiteralPath $to)) { [void](New-Item -ItemType Directory -Path $to -Force) }
    if ($policy -eq 'New' -and $conflicts.Count) { throw 'Unexpected files at new destination; no overwrite permitted.' }
    foreach ($dir in $dirs) {
        $folder = Join-Path $to $dir
        if (Test-Path -LiteralPath $folder -PathType Leaf) { throw "File blocks directory: $folder" }
        if (!(Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }
    }
    $results = [Collections.Generic.List[object]]::new()
    $verified = [Collections.Generic.List[object]]::new()
    $errors = 0; $skipped = 0; $copied = 0; $replaced = 0; $identical = 0
    foreach ($f in $files) {
        $dest = Join-Path $to $f.Relative
        $status = 'Failed'; $hash = $null
        try {
            if (Test-Path -LiteralPath $dest) {
                if (!(Test-Path -LiteralPath $dest -PathType Leaf)) { throw "Folder blocks file: $dest" }
                NoLink (Get-Item -LiteralPath $dest -Force)
                $hash = Hash $f.Path
                if ((Hash $dest) -eq $hash) {
                    $status = 'IdenticalVerified'; $identical++
                } elseif ($policy -eq 'Skip') {
                    $status = 'SkippedDifferent'; $skipped++; $hash = $null
                } elseif ($policy -eq 'Overwrite') {
                    $hash = CopyChecked $f.Path $dest $true
                    $status = 'ReplacedVerified'; $replaced++
                } else { throw 'Destination file appeared unexpectedly; not overwriting.' }
            } else {
                $hash = CopyChecked $f.Path $dest $false
                $status = 'CopiedVerified'; $copied++
            }
            if ($hash) { $verified.Add([pscustomobject]@{Source=$f.Path;Destination=$dest;Hash=$hash}) }
        } catch {
            $errors++
            Say "FAILED: $($f.Relative): $($_.Exception.Message)" 'Red'
        }
        $results.Add([pscustomobject]@{Relative=$f.Relative;Bytes=$f.Bytes;Status=$status;Sha256=$hash})
        if ($results.Count % 25 -eq 0) { Say "Progress: $($results.Count)/$($files.Count)" }
    }
    $complete = $errors -eq 0 -and $skipped -eq 0
    $deleted = 0
    if ($Mode -eq 'Move' -and $complete) {
        Say 'All files verified. Source deletion is optional; no directories will be deleted.' 'Yellow'
        if ((Read-Host 'Type DELETE-SOURCE to delete the verified source files') -ceq 'DELETE-SOURCE') {
            # Verify every file again BEFORE deleting any.
            foreach ($v in $verified) {
                if (!(Test-Path -LiteralPath $v.Source -PathType Leaf) -or
                    !(Test-Path -LiteralPath $v.Destination -PathType Leaf) -or
                    (Hash $v.Source) -ne $v.Hash -or (Hash $v.Destination) -ne $v.Hash) {
                    throw 'File changed since verification. No source files deleted.'
                }
            }
            foreach ($v in $verified) {
                Remove-Item -LiteralPath $v.Source -Force -ErrorAction Stop
                $deleted++
            }
        }
    }
    $record = [ordered]@{
        Tool='GK-CLI verified backup/transfer';CreatedAt=(Get-Date).ToString('o')
        Source=$from;Destination=$to;Mode=$Mode;Policy=$policy
        AllVerified=$complete;Files=$files.Count;Copied=$copied
        Replaced=$replaced;Identical=$identical;SkippedDifferent=$skipped
        Failed=$errors;SourceFilesDeleted=$deleted;Entries=@($results)
    }
    $reportFile = Join-Path $to ('_GK-transfer-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '.json')
    [IO.File]::WriteAllText($reportFile,($record | ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
    Say "Report: $reportFile"
    Say "Copied $copied | replaced $replaced | identical $identical | skipped $skipped | failed $errors | deleted from source $deleted"
    if ($complete) { Say 'VERIFIED: Every source file was matched in destination by SHA-256.' 'Green'; exit 0 }
    Say 'PARTIAL: some files were not verified. No automatic cleanup.' 'Yellow'
    exit 2
} catch {
    Say ("FAILED: " + $_.Exception.Message) 'Red'
    exit 1
}
