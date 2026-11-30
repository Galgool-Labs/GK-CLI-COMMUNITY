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
 # Actual GitHub releases JSON shape and Invoke-RestMethod non-enumerated emission.
 # Mock transport, not Get-GkDistributionReleases: beta.7 failed at this boundary.
 & {
  $script:GkRoot=$root
  function Get-GkEdition {'Community'}
  function Invoke-RestMethod {Write-Output -NoEnumerate $script:apiResponse}
  $script:apiResponse=ConvertFrom-Json '[{"tag_name":"v0.4.0-beta.9","draft":false,"prerelease":true,"html_url":"https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/tag/v0.4.0-beta.9","assets":[]},{"tag_name":"v0.4.0-beta.7","draft":false,"prerelease":true,"html_url":"https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/tag/v0.4.0-beta.7","assets":[]}]' -NoEnumerate
  $found=@(Get-GkDistributionReleases)
  Check 'HTTP array yields both published releases' ($found.Count -eq 2 -and $found[0].version -ceq '0.4.0-beta.9')
  $script:apiResponse=@($script:apiResponse[0]);Check 'HTTP singleton array yields one release' (@(Get-GkDistributionReleases).Count -eq 1)
  $script:apiResponse[0].draft=$true;Check 'HTTP draft excluded' (@(Get-GkDistributionReleases).Count -eq 0)
  $script:apiResponse=@();Check 'HTTP empty array handled' (@(Get-GkDistributionReleases).Count -eq 0)
 }
 Assert-GkUpdateVersion '0.4.0-beta.6' '0.4.0-beta.7'
 Check 'same channel upgrade allowed' $true
 Reject 'downgrade blocked' {Assert-GkUpdateVersion '0.4.0-beta.7' '0.4.0-beta.6'}
 Reject 'channel switch blocked' {Assert-GkUpdateVersion '0.4.0-beta.7' '0.4.0'}
 Reject 'invalid version blocked' {Assert-GkUpdateVersion '0.4.0-beta.7' 'bad'}
 $ctx=@{edition='Community'}
 $asset=[pscustomobject]@{name='GK-CLI-Community-Standalone-0.4.0-beta.9.zip';digest=('sha256:'+('a'*64));browser_download_url='https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/download/v0.4.0-beta.9/GK-CLI-Community-Standalone-0.4.0-beta.9.zip'}
 $release=[pscustomobject]@{edition='Community';version='0.4.0-beta.9';prerelease=$true;repository='Galgool-Labs/GK-CLI-COMMUNITY';tag='v0.4.0-beta.9';assets=@($asset)}
 $plan=Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)
 Check 'metadata pins version and digest' ($plan.version -ceq '0.4.0-beta.9' -and $plan.sha256 -ceq ('a'*64))
 Check 'no downgrade offered' ($null -eq (Get-GkUpdatePlan $ctx '0.4.0-beta.10' @($release)))
 $release.edition='Private';Check 'other edition excluded' ($null -eq (Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)));$release.edition='Community'
 $asset.digest=$null;Reject 'missing digest blocked' {Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)}
 $asset.digest='sha256:bad';Reject 'malformed digest blocked' {Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)};$asset.digest='sha256:'+('a'*64)
 $release.assets=@($asset,$asset);Reject 'duplicate package blocked' {Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)};$release.assets=@($asset)
 $asset.browser_download_url='https://example.invalid/package.zip';Reject 'foreign asset URL blocked' {Get-GkUpdatePlan $ctx '0.4.0-beta.7' @($release)}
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
 # UI boundary fixtures: no network, downloads or installation permitted.
 $script:GkRoot=$root;$script:Worst=0;$script:prompts=0;$script:queries=0
 function Say($Status,$Message){}
 function Get-GkDistributionContext { @{manager=$script:testManager;edition='Community';commandName='gkc';bin=$fixture} }
 function Get-GkDistributionReleases {$script:queries++;return @($release)}
 function Test-GkInteractive {return $script:interactive}
 function Read-Host {$script:prompts++;return 'NO'}
 function Invoke-WebRequest {throw 'Unexpected download during preview/cancel'}
 $script:testManager='standalone';$script:interactive=$false
 Invoke-GkSelfUpdate @()
 Check 'redirected bare invocation never prompts' ($script:prompts -eq 0 -and $script:queries -eq 1 -and $script:Worst -eq 0)
 $script:interactive=$true;$asset.browser_download_url='https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/download/v0.4.0-beta.9/GK-CLI-Community-Standalone-0.4.0-beta.9.zip'
 Invoke-GkSelfUpdate @()
 Check 'cancellation needs one consent and no mutation' ($script:prompts -eq 1 -and $script:Worst -eq 0 -and !(Test-Path (Join-Path $fixture '.gkc-distribution.lock')))
 $script:testManager='apt';$priorQueries=$script:queries
 Invoke-GkSelfUpdate @()
 Check 'manager ownership stops before metadata or consent' ($script:queries -eq $priorQueries -and $script:prompts -eq 1)
 Write-Host "PASS distribution checks: $checks"
}finally{if([IO.Path]::GetFullPath($fixture).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))){Remove-Item -LiteralPath $fixture -Recurse -Force}}
