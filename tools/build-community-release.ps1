#Requires -Version 7
# Build-time Git only. Installed product and offline installer never require Git.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Destination,
 [ValidateSet('Community','Private')][string]$Edition='Community')
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
if((Test-Path (Join-Path $root 'COMMUNITY')) -ne ($Edition -eq 'Community')){throw 'Edition/source mismatch; Private packaging must be explicitly selected from canonical source'}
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
$allow=@()
if($Edition -eq 'Private'){
 $allow=@(& git -C $root ls-files|Where-Object {$_ -match '^(modules|scripts|config|launchers|tools)/' -or $_ -match '^[^/]+\.md$' -or $_ -in @('gk','gk.ps1','VERSION','NOTICE','LICENSE','install.ps1','uninstall.ps1','install-unix.ps1','uninstall-unix.ps1')})
}
& git -C $root -c core.autocrlf=false archive --format=zip "--output=$snapshot" HEAD -- @allow
if($LASTEXITCODE){throw 'Source archive failed'}
Expand-Archive -LiteralPath $snapshot -DestinationPath $payload
$files=@(Get-ChildItem $payload -Recurse -File -Force)
$sums=[ordered]@{version=$version;files=@()}
foreach($file in $files | Sort-Object FullName){
 $relative=[IO.Path]::GetRelativePath($payload,$file.FullName).Replace('\','/')
 if($relative -match '(^|/)(\.git|\.acceptance)(/|$)' -or $file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected metadata or link'}
 if($Edition -eq 'Community' -and [IO.File]::ReadAllText($file.FullName) -match '(?i)-----BEGIN (RSA |OPENSSH )?PRIVATE KEY-----|ghp_[A-Za-z0-9]{20}|[A-Z]:\\Users\\[A-Za-z0-9_-]+\\'){throw "Privacy scan failed: $relative"}
 $sums.files+=@{path=$relative;sha256=(Get-FileHash -LiteralPath $file.FullName).Hash}
}
$sums|ConvertTo-Json -Depth 5|Set-Content (Join-Path $payload 'SHA256SUMS.json') -Encoding utf8
& (Join-Path $payload 'tools/verify-artifact.ps1')
$archiveName="GK-CLI-$Edition-$version.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($payload,(Join-Path $package $archiveName))
$manifest=[ordered]@{schemaVersion=1;version=$version;sourceCommit=$sha;editions=@{$Edition=@{archive=$archiveName;sha256=(Get-FileHash (Join-Path $package $archiveName)).Hash}}}
$manifestPath=Join-Path $package 'pilot-manifest.json'
$manifest|ConvertTo-Json -Depth 5|Set-Content $manifestPath -Encoding utf8
Copy-Item (Join-Path $root 'tools/install-pilot.ps1') $package
$templatePath=if($Edition -eq 'Community'){'INSTALL.ps1.in'}else{'community-assets/public/INSTALL.ps1.in'}
$template=[IO.File]::ReadAllText((Join-Path $root $templatePath))
if($Edition -eq 'Private'){$template=$template.Replace("[ValidateSet('gk','gkc')]","[ValidateSet('gk')]").Replace('.local/share/gk-cli-community/releases','.local/share/gk-cli/releases').Replace("Edition='Community'","Edition='Private'")}
$template=$template.Replace('@@SOURCE_SHA@@',$sha).Replace('@@MANIFEST_HASH@@',(Get-FileHash $manifestPath).Hash).Replace('@@INSTALLER_HASH@@',(Get-FileHash (Join-Path $package 'install-pilot.ps1')).Hash)
[IO.File]::WriteAllText((Join-Path $package 'INSTALL.ps1'),$template)
Copy-Item (Join-Path $root 'packaging/install.sh') (Join-Path $package 'install.sh')
foreach($doc in @('INSTALLATION.md','LICENSE')){Copy-Item (Join-Path $root $doc) $package}
if($Edition -eq 'Community'){Copy-Item (Join-Path $root 'RELEASE-NOTES.md') $package}
else{"INTERNAL PRIVATE EDITION $version. Never publish this package or its source snapshot to Community. Settings and previous releases retained. See DISTRIBUTION.md for explicit package update and rollback."|Set-Content (Join-Path $package 'RELEASE-NOTES.md')}
$asset=Join-Path $output "GK-CLI-$Edition-Standalone-$version.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($package,$asset)
"$((Get-FileHash $asset).Hash)  $([IO.Path]::GetFileName($asset))"|Set-Content (Join-Path $output 'SHA256SUMS') -Encoding ascii
Copy-Item (Join-Path $package 'RELEASE-NOTES.md'),(Join-Path $package 'INSTALLATION.md') $output
[ordered]@{version=$version;edition=$Edition;sourceCommit=$sha;asset=[IO.Path]::GetFileName($asset);sha256=(Get-FileHash $asset).Hash;payloadFiles=$files.Count;status='CANDIDATE_APPROVAL_REQUIRED'}|ConvertTo-Json|Set-Content (Join-Path $output 'release-receipt.json')
Write-Host "Prepared $asset. Do not publish before owner license, identity and publication approval."
