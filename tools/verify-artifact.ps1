#Requires -Version 7
[CmdletBinding()]
param([string]$Root=(Split-Path $PSScriptRoot))
$ErrorActionPreference='Stop'
$manifest=Get-Content (Join-Path $Root 'SHA256SUMS.json') -Raw | ConvertFrom-Json
$base=[IO.Path]::GetFullPath($Root).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
foreach($f in $manifest.files){
    $p=[IO.Path]::GetFullPath((Join-Path $Root $f.path))
    if(!$p.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe checksum path'}
    if((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $f.sha256){throw "Integrity mismatch: $($f.path)"}
}
Write-Host "OK verified $($manifest.files.Count) file hashes. Publisher authenticity must be verified separately."
