#Requires -Version 7
# Build-time Git only. Installed product and offline installer never require Git.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
if(!(Test-Path (Join-Path $root 'COMMUNITY'))){throw 'Build only from the clean Community repository, never Private source'}
if(Test-Path -LiteralPath $Destination){throw 'Choose a fresh output directory; release assets are immutable'}
$version=(Get-Content (Join-Path $root 'VERSION') -Raw).Trim()
if($version -notmatch '^\d+\.\d+\.\d+-beta\.\d+$'){throw 'Expected explicit beta version'}
$sha=(& git -C $root rev-parse HEAD | Out-String).Trim()
if($LASTEXITCODE -or $sha -notmatch '^[a-f0-9]{40}$'){throw 'Cannot identify Community source commit'}
if(& git -C $root status --porcelain --untracked-files=normal){throw 'Community source must be clean'}
$output=[IO.Path]::GetFullPath($Destination)
$null=New-Item -ItemType Directory $output
$package=Join-Path $output 'package';$payload=Join-Path $output 'payload'
$null=New-Item -ItemType Directory $package,$payload
$snapshot=Join-Path $output 'source.zip'
& git -C $root -c core.autocrlf=false archive --format=zip "--output=$snapshot" HEAD
if($LASTEXITCODE){throw 'Source archive failed'}
Expand-Archive -LiteralPath $snapshot -DestinationPath $payload
$files=@(Get-ChildItem $payload -Recurse -File -Force)
$sums=[ordered]@{version=$version;files=@()}
foreach($file in $files | Sort-Object FullName){
 $relative=[IO.Path]::GetRelativePath($payload,$file.FullName).Replace('\','/')
 if($relative -match '(^|/)(\.git|\.acceptance)(/|$)' -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected metadata or link'}
 if([IO.File]::ReadAllText($file.FullName) -match '(?i)-----BEGIN (RSA |OPENSSH )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{20}|[A-Z]:\\Users\\[A-Za-z0-9_-]+\\'){throw "Privacy scan failed: $relative"}
 $sums.files+=@{path=$relative;sha256=(Get-FileHash -LiteralPath $file.FullName).Hash}
}
$sums|ConvertTo-Json -Depth 5|Set-Content (Join-Path $payload 'SHA256SUMS.json') -Encoding utf8
& (Join-Path $payload 'tools/verify-artifact.ps1')
$archiveName="GK-CLI-Community-$version.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($payload,(Join-Path $package $archiveName))
$manifest=[ordered]@{schemaVersion=1;version=$version;sourceCommit=$sha;editions=@{Community=@{archive=$archiveName;sha256=(Get-FileHash (Join-Path $package $archiveName)).Hash}}}
$manifestPath=Join-Path $package 'pilot-manifest.json'
$manifest|ConvertTo-Json -Depth 5|Set-Content $manifestPath -Encoding utf8
Copy-Item (Join-Path $root 'tools/install-pilot.ps1') $package
$template=[IO.File]::ReadAllText((Join-Path $root 'INSTALL.ps1.in'))
$template=$template.Replace('@@SOURCE_SHA@@',$sha).Replace('@@MANIFEST_HASH@@',(Get-FileHash $manifestPath).Hash).Replace('@@INSTALLER_HASH@@',(Get-FileHash (Join-Path $package 'install-pilot.ps1')).Hash)
[IO.File]::WriteAllText((Join-Path $package 'INSTALL.ps1'),$template)
Copy-Item (Join-Path $root 'packaging/install.sh') (Join-Path $package 'install.sh')
foreach($doc in @('INSTALLATION.md','RELEASE-NOTES.md','LICENSE')){Copy-Item (Join-Path $root $doc) $package}
$asset=Join-Path $output "GK-CLI-Community-Standalone-$version.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($package,$asset)
"$((Get-FileHash $asset).Hash)  $([IO.Path]::GetFileName($asset))"|Set-Content (Join-Path $output 'SHA256SUMS') -Encoding ascii
Copy-Item (Join-Path $root 'RELEASE-NOTES.md'),(Join-Path $root 'INSTALLATION.md') $output
[ordered]@{version=$version;communitySource=$sha;asset=[IO.Path]::GetFileName($asset);sha256=(Get-FileHash $asset).Hash;payloadFiles=$files.Count;status='PRIVATE_CANDIDATE_APPROVAL_REQUIRED'}|ConvertTo-Json|Set-Content (Join-Path $output 'release-receipt.json')
Write-Host "Prepared $asset. Do not publish before owner license, identity and publication approval."
