#Requires -Version 7
# Offline fleet installer: trust is pinned by caller-supplied manifest hash and source SHA.
[CmdletBinding(SupportsShouldProcess)]
param(
 [Parameter(Mandatory)][ValidateSet('Private','Community')][string]$Edition,
 [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{40}$')][string]$ExpectedSourceSHA,
 [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$ExpectedManifestSHA,
 [string]$PackageRoot=$PSScriptRoot,
 [string]$BinDirectory=(Join-Path $HOME '.local/bin'),
 [ValidateSet('User','None')][string]$PathMode='User',
 [string]$InstallRoot,
 [ValidateSet('gk','gkc')][string]$CommandName,
 [switch]$MakeExecutable,
 [ValidateSet('standalone','winget')][string]$InstallationManager='standalone'
)
$ErrorActionPreference='Stop'
if(!$IsWindows -and !$IsLinux){throw 'Unsupported platform. No changes made.'}
$manifestPath=Join-Path $PackageRoot 'pilot-manifest.json'
if((Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash -ine $ExpectedManifestSHA){throw 'Unapproved manifest hash; obtain the approved pilot package.'}
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if($manifest.schemaVersion -ne 1 -or $manifest.sourceCommit -cne $ExpectedSourceSHA){throw 'Unapproved source SHA; no changes made.'}
$release=$manifest.editions.$Edition
if(!$release -or $release.archive -notmatch '^[A-Za-z0-9_.-]+\.zip$'){throw 'Invalid edition archive'}
$archive=Join-Path $PackageRoot $release.archive
if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ine $release.sha256){throw 'Archive hash mismatch; no changes made.'}
$command=if($CommandName){$CommandName}elseif($Edition -eq 'Community'){'gkc'}else{'gk'}
if($Edition -eq 'Private' -and $command -ne 'gk'){throw 'Private edition requires gk'}
if(!$InstallRoot){$InstallRoot=Join-Path $HOME $(if($Edition -eq 'Community'){'.local/share/gk-cli-community/releases'}else{'.local/share/gk-cli/releases'})}
$destination=Join-Path $InstallRoot $ExpectedSourceSHA.Substring(0,12)
$existing=Get-Command $command -ErrorAction SilentlyContinue | Select-Object -First 1
Write-Host "$Edition $($manifest.version); platform $(if($IsWindows){'Windows'}else{'Linux [VERIFY]'}); command $command; existing launcher: $([bool]$existing)"
# Fail before extraction: the Unix launcher step requires explicit execute-bit consent.
if($IsLinux -and !$MakeExecutable -and !$WhatIfPreference){throw 'Pass -MakeExecutable to explicitly authorize the launcher execute bit (INSTALL.ps1 -MakeExecutable); no changes made'}
# Verify every zip member before extraction, including traversal, duplicate and symlink refusal.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::OpenRead($archive)
try{
    $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $base=[IO.Path]::GetFullPath($destination).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
    foreach($entry in $zip.Entries){
        if(!$entry.FullName -or $entry.FullName -match '(^[/\\]|:|[\x00-\x1f]|(^|[/\\])\.\.([/\\]|$))' -or !$names.Add($entry.FullName)){throw 'Unsafe archive path or duplicate entry'}
        $resolved=[IO.Path]::GetFullPath((Join-Path $destination $entry.FullName))
        if(!$resolved.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -or (($entry.ExternalAttributes -shr 16) -band 0xF000) -eq 0xA000){throw 'Archive escapes destination or contains a link'}
    }
}finally{$zip.Dispose()}
if(!$PSCmdlet.ShouldProcess($destination,"install pinned $Edition pilot and back up managed $command launcher")){return}
if(!(Test-Path -LiteralPath $destination)){
    # Parent paths must not redirect writes through junctions/symlinks.
    $cursor=[IO.Path]::GetFullPath($destination)
    while($cursor){if(Test-Path -LiteralPath $cursor){if((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked installation root refused'}};$cursor=Split-Path $cursor -Parent}
    Expand-Archive -LiteralPath $archive -DestinationPath $destination -ErrorAction Stop
}else{
    $zip=[IO.Compression.ZipFile]::OpenRead($archive)
    try{foreach($entry in $zip.Entries){if(!$entry.Name){continue};$p=Join-Path $destination $entry.FullName;if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw 'Existing release is incomplete; choose a fresh installation root'};$stream=$entry.Open();try{$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))}finally{$stream.Dispose()};if((Get-FileHash -LiteralPath $p).Hash -cne $hash){throw 'Existing release differs from the pinned archive; preserve it and choose a fresh root'}}}finally{$zip.Dispose()}
}
. (Join-Path $destination 'modules/installation.ps1')
Assert-GkInstallPath $destination
if((Get-GkEdition $destination) -cne $Edition){throw 'Archive edition does not match manifest'}
$receiptPath=Join-Path $destination 'PILOT-RELEASE.json'
$receipt=[ordered]@{schemaVersion=1;edition=$Edition;sourceCommit=$ExpectedSourceSHA;version=$manifest.version;archiveSHA256=$release.sha256;updatePolicy='explicit-pinned-package'}
if(Test-Path -LiteralPath $receiptPath){$prior=Get-Content -LiteralPath $receiptPath -Raw|ConvertFrom-Json;if($prior.sourceCommit -cne $ExpectedSourceSHA -or $prior.edition -cne $Edition -or $prior.archiveSHA256 -ine $release.sha256){throw 'Installed pilot receipt differs; no launcher changes made'}}
else{$receipt | ConvertTo-Json | Set-Content -LiteralPath $receiptPath -Encoding utf8}
if($IsWindows){& (Join-Path $destination 'install.ps1') -BinDirectory $BinDirectory -CommandName $command -ExpectedVersion $manifest.version -PathMode $PathMode -InstallationManager $InstallationManager}
else{& (Join-Path $destination 'install-unix.ps1') -BinDirectory $BinDirectory -CommandName $command -ExpectedVersion $manifest.version -MakeExecutable:$MakeExecutable}
$savedPath=$env:PATH
try{
    $env:PATH=$BinDirectory+[IO.Path]::PathSeparator+$env:PATH
    $resolved=Get-Command $command -ErrorAction Stop | Select-Object -First 1
    if([IO.Path]::GetFullPath((Split-Path $resolved.Source)) -cne [IO.Path]::GetFullPath($BinDirectory)){throw 'Command resolution shadowed; inspect PATH/aliases. Managed backup retained.'}
    & $resolved.Source version
    if($LASTEXITCODE -ne 0){throw 'Installed command failed; use retained previous release installer to roll back.'}
}finally{$env:PATH=$savedPath}
Write-Host "Installed $Edition pilot. New terminal: $command version. Acceptance: pwsh -NoProfile -File `"$(Join-Path $destination 'tools/pilot-check.ps1')`" -Save"
