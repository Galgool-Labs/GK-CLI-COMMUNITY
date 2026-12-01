# Public Community bootstrap. Run in PowerShell 7; no elevation or policy changes.
[CmdletBinding()]
param(
 [string]$BinDirectory=(Join-Path $HOME '.local/bin'),
 [string]$InstallRoot=(Join-Path $HOME '.local/share/gk-cli-community/releases'),
 [ValidateSet('User','None')][string]$PathMode='User',
 [switch]$Preview
)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -lt 7){throw 'PowerShell 7 is required. Install it using https://learn.microsoft.com/powershell/scripting/install/installing-powershell and reopen your terminal.'}
if(!$IsWindows -and !$IsLinux){throw 'This bootstrap supports Windows and Linux only.'}
$version='0.4.0-beta.8'
$digest='4897B3BF038F420879F4B64059068028FE6A52C1502F50E8022EB8C5CF7DA8B4'
$asset="GK-CLI-Community-Standalone-$version.zip"
$url="https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/download/v$version/$asset"
$stage=Join-Path ([IO.Path]::GetTempPath()) ('gkc-bootstrap-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($stage)
try{
 Write-Host "Community $version | standalone | command gkc"
 Write-Host "Source: $url"
 Write-Host "SHA256: $digest"
 Write-Host "Releases: $InstallRoot | Launchers: $BinDirectory"
 $archive=Join-Path $stage $asset
 Invoke-WebRequest -Uri $url -OutFile $archive
 if((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -cne $digest){throw 'Release archive integrity failure; nothing installed.'}
 $package=Join-Path $stage 'package'
 Expand-Archive -LiteralPath $archive -DestinationPath $package
 # The pinned archive entry point verifies its installer, source and manifest hashes.
 $options=@{CommandName='gkc';BinDirectory=$BinDirectory;InstallRoot=$InstallRoot;PathMode=$PathMode;Preview=$Preview;InstallationManager='standalone'}
 if($IsLinux){$options.MakeExecutable=$true}
 & (Join-Path $package 'INSTALL.ps1') @options
 if(!$?){throw 'Installation failed; inspect preceding diagnostics.'}
 if(!$Preview){Write-Host 'Installed. Open a new terminal, or add your launcher directory to PATH, then run: gkc version'}
}finally{
 # Only the GUID directory created by this invocation is removed.
 if([IO.Path]::GetFullPath($stage).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase)){
  Remove-Item -LiteralPath $stage -Recurse -Force
 }
}
