#Requires -Version 7
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$root/modules/distribution.ps1"
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-distribution-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Reject($Name,$Action){$blocked=$false;try{& $Action *> $null}catch{$blocked=$true};Check $Name $blocked}
try{
 foreach($member in @('../escape','/absolute','a\b','a:b','a/./b')){
  $archive=Join-Path $fixture ([guid]::NewGuid().ToString('N')+'.zip')
  $zip=[IO.Compression.ZipFile]::Open($archive,'Create');$null=$zip.CreateEntry($member);$zip.Dispose()
  Reject "reject ZIP $member" {Expand-GkDistributionArchive $archive (Join-Path $fixture 'out')}
 }
 $archive=Join-Path $fixture 'duplicate.zip';$zip=[IO.Compression.ZipFile]::Open($archive,'Create');$null=$zip.CreateEntry('file');$null=$zip.CreateEntry('FILE');$zip.Dispose()
 Reject 'reject case-colliding members' {Expand-GkDistributionArchive $archive (Join-Path $fixture 'out')}
 $archive=Join-Path $fixture 'valid.zip';$zip=[IO.Compression.ZipFile]::Open($archive,'Create');$null=$zip.CreateEntry('שלום space/file');$zip.Dispose()
 Expand-GkDistributionArchive $archive (Join-Path $fixture 'valid')
 Check 'Unicode archive extracted' (Test-Path -LiteralPath "$fixture/valid/שלום space/file")
 if($IsWindows){
  $bin=Join-Path $fixture 'bin';Install-GkWindows -Repository $root -BinDirectory $bin -PathMode None -InstallationManager winget
  Reject 'standalone update cannot replace manager' {Install-GkWindows -Repository $root -BinDirectory $bin -PathMode None}
  Reject 'standalone uninstall cannot remove manager' {Uninstall-GkWindows -Repository $root -BinDirectory $bin}
  Uninstall-GkWindows -Repository $root -BinDirectory $bin -InstallationManager winget
  Check 'owning manager can uninstall' (!(Test-Path "$bin/gk.install.json") -and !(Test-Path "$bin/gkc.install.json"))
 }
 Write-Host "PASS distribution checks: $checks"
}finally{if([IO.Path]::GetFullPath($fixture).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))){Remove-Item -LiteralPath $fixture -Recurse -Force}}
