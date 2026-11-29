#Requires -Version 7
[CmdletBinding()]
param([ValidateSet('Install','Uninstall')][string]$Action,
 [Parameter(Mandatory)][string]$ControllerRoot,[string]$Package,
 [ValidateSet('gk','gkc')][string]$CommandName,
 [ValidateSet('standalone','winget')][string]$Manager,
 [string]$BinDirectory,[ValidateSet('User','None')][string]$PathMode)
$ErrorActionPreference='Stop';$lock=$null
function Assert-Path([string]$Path){
 if(![IO.Path]::IsPathFullyQualified($Path) -or $Path -match '[\x00-\x1f]'){throw 'Use absolute paths without control characters'}
 $p=[IO.Path]::GetFullPath($Path)
 while($p){if((Test-Path -LiteralPath $p) -and (Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked installation paths refused'};$p=Split-Path $p}
}
try{
 Assert-Path $ControllerRoot;Assert-Path $BinDirectory
 [void][IO.Directory]::CreateDirectory($BinDirectory)
 $lockPath=Join-Path $BinDirectory ('.'+$CommandName+'-distribution.lock');Assert-Path $lockPath
 $lock=[IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None')
 $recordPath=Join-Path $ControllerRoot 'controller.json'
 $prior=if(Test-Path -LiteralPath $recordPath){Get-Content -LiteralPath $recordPath -Raw|ConvertFrom-Json}else{$null}
 if($prior -and ($prior.owner -cne 'GK-CLI-Community/NSIS-v1' -or $prior.commandName -cne $CommandName -or $prior.manager -cne $Manager -or $prior.bin -cne $BinDirectory)){throw 'Existing installer controller has different ownership; use its existing installer'}
 if(!$prior -and (Test-Path -LiteralPath $ControllerRoot) -and @(Get-ChildItem -LiteralPath $ControllerRoot -Force).Count){throw 'Destination is not empty and has no owned controller'}
 if($Action -eq 'Uninstall'){
  if(!$prior){throw 'Owned installation receipt missing; nothing removed'}
  $manifest=Get-Content -LiteralPath (Join-Path $prior.bin "$CommandName.install.json") -Raw|ConvertFrom-Json
  if($manifest.edition -cne 'Community' -or $manifest.manager -cne $Manager -or (Split-Path $manifest.repository) -cne (Split-Path $prior.repository)){throw 'Launcher ownership changed; use its current installer.'}
  & (Join-Path $manifest.repository 'uninstall.ps1') -BinDirectory $prior.bin -CommandName $CommandName -InstallationManager $Manager
  exit 0
 }
 if(!(Test-Path -LiteralPath "$Package/INSTALL.ps1")){throw 'Embedded verified package missing'}
 $binManifest=Join-Path $BinDirectory "$CommandName.install.json"
 $before=if(Test-Path -LiteralPath $binManifest){Get-Content -LiteralPath $binManifest -Raw|ConvertFrom-Json}else{$null}
 $releases=if($before){Split-Path $before.repository}else{Join-Path $HOME '.local/share/gk-cli-community/releases'}
 # Custom controller directories also isolate fixtures without changing live settings.
 if(!$before -and $PathMode -eq 'None'){$releases=Join-Path (Split-Path $BinDirectory) 'releases'}
 $oldPath=[Environment]::GetEnvironmentVariable('Path','User')
 try{
  & "$Package/INSTALL.ps1" -CommandName $CommandName -BinDirectory $BinDirectory -InstallRoot $releases -PathMode $PathMode -InstallationManager $Manager
  if(!$?){throw 'Embedded installer failed'}
  $after=Get-Content -LiteralPath $binManifest -Raw|ConvertFrom-Json
  if($after.edition -cne 'Community' -or $after.manager -cne $Manager){throw 'Installed ownership verification failed'}
  [void][IO.Directory]::CreateDirectory($ControllerRoot)
  @{owner='GK-CLI-Community/NSIS-v1';commandName=$CommandName;manager=$Manager;bin=$BinDirectory;repository=$after.repository;version=$after.version}|ConvertTo-Json|Set-Content -LiteralPath $recordPath -Encoding utf8
 }catch{
  if($before){& "$($before.repository)/install.ps1" -BinDirectory $BinDirectory -CommandName $CommandName -PathMode None -InstallationManager $(if($before.manager){$before.manager}else{'standalone'})}
  elseif(Test-Path -LiteralPath $binManifest){
   $failed=Get-Content -LiteralPath $binManifest -Raw|ConvertFrom-Json
   if($failed.edition -cne 'Community' -or $failed.commandName -cne $CommandName -or $failed.manager -cne $Manager -or (Split-Path $failed.repository) -cne $releases){throw 'Failed installation ownership changed; automatic removal refused'}
   & "$($failed.repository)/uninstall.ps1" -BinDirectory $BinDirectory -CommandName $CommandName -InstallationManager $Manager
  }
  [Environment]::SetEnvironmentVariable('Path',$oldPath,'User')
  throw
 }
}catch{Write-Error $_;exit 1}finally{if($lock){$lock.Dispose()}}
