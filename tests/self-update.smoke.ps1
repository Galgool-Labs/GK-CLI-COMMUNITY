#Requires -Version 7
# Real package engine with explicitly synthetic source identities; never publish fixtures.
param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
$Package=[IO.Path]::GetFullPath($Package)
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-lifecycle-'+[guid]::NewGuid().ToString('N')+' שלום')
[void][IO.Directory]::CreateDirectory($fixture)
$bin=Join-Path $fixture 'bin';$store=Join-Path $fixture 'releases'
$pathBefore=$env:PATH;$stateBefore=$env:GKC_STATE_HOME;$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Invoke-Local([string[]]$Words){
 $launcher=Join-Path $bin $(if($IsWindows){'gkc.ps1'}else{'gkc'})
 & $launcher @Words
}
function New-FixturePackage([string]$Id,[switch]$Fail){
 $dir=Join-Path $fixture $Id;Copy-Item -LiteralPath $Package -Destination $dir -Recurse
 $mPath=Join-Path $dir 'pilot-manifest.json';$oldHash=(Get-FileHash $mPath).Hash
 $m=Get-Content $mPath -Raw|ConvertFrom-Json;$oldSha=$m.sourceCommit;$m.sourceCommit=$Id*40
 $m|ConvertTo-Json -Depth 6|Set-Content $mPath -Encoding utf8
 $entry=Join-Path $dir 'INSTALL.ps1';$text=[IO.File]::ReadAllText($entry).Replace($oldSha,$m.sourceCommit).Replace($oldHash,(Get-FileHash $mPath).Hash)
 if($Fail){$text+="`nexit 1`n"}
 [IO.File]::WriteAllText($entry,$text)
 $zip=Join-Path $fixture "$Id.zip";[IO.Compression.ZipFile]::CreateFromDirectory($dir,$zip);return $zip
}
try{
 $env:GKC_STATE_HOME=Join-Path $fixture 'state'
 & "$Package/INSTALL.ps1" -CommandName gkc -BinDirectory $bin -InstallRoot $store -PathMode None -MakeExecutable
 $before=Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json
 $env:PATH=$bin+[IO.Path]::PathSeparator+$PSHOME+[IO.Path]::PathSeparator+$pathBefore
 $next=New-FixturePackage a;$hash=(Get-FileHash $next).Hash
 Invoke-Local @('update','self','install','--package',$next,'--sha256',('0'*64),'--apply')
 Check 'bad digest preserves current release' ($LASTEXITCODE -eq 1 -and (Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).repository -ceq $before.repository)
 Invoke-Local @('update','self','install','--package',$next,'--sha256',$hash)
 Check 'verified preview preserves current release' ((Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).repository -ceq $before.repository)
 $lock=[IO.File]::Open((Join-Path $bin '.gkc-distribution.lock'),'OpenOrCreate','ReadWrite','None')
 try{Invoke-Local @('update','self','install','--package',$next,'--sha256',$hash,'--apply');Check 'concurrent update refused' ($LASTEXITCODE -eq 1)}finally{$lock.Dispose()}
 Invoke-Local @('update','self','install','--package',$next,'--sha256',$hash,'--apply')
 Check 'offline update switches retained source' ($LASTEXITCODE -eq 0 -and (Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).repository -cne $before.repository)
 Invoke-Local @('update','self','rollback','--apply')
 Check 'rollback restores previous source' ($LASTEXITCODE -eq 0 -and (Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).repository -ceq $before.repository)
 $bad=New-FixturePackage b -Fail
 Invoke-Local @('update','self','install','--package',$bad,'--sha256',(Get-FileHash $bad).Hash,'--apply')
 Check 'post-install failure restores previous source' ($LASTEXITCODE -eq 1 -and (Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).repository -ceq $before.repository)
 $history=Get-Content "$env:GKC_STATE_HOME/updates/history.jsonl"|ForEach-Object{$_|ConvertFrom-Json}
 Check 'history records verified success and restored failure' (@($history|Where-Object status -eq 'OK').Count -ge 2 -and @($history|Where-Object status -eq 'FAIL_RESTORED').Count -eq 1)
 if($IsWindows){
  $worker=Join-Path (Split-Path $PSScriptRoot) 'packaging/windows/controller.ps1'
  $freshBin=Join-Path $fixture 'fresh-bin';$controller=Join-Path $fixture 'fresh-controller'
  & ([Environment]::ProcessPath) -NoProfile -File $worker -Action Install -ControllerRoot $controller -Package (Join-Path $fixture 'b') -CommandName gkc -Manager standalone -BinDirectory $freshBin -PathMode None
  Check 'fresh wrapper failure removes its new launcher' ($LASTEXITCODE -ne 0 -and !(Test-Path "$freshBin/gkc.install.json"))
 }
 Write-Host "PASS self-update package checks: $checks"
}finally{
 $env:PATH=$pathBefore;$env:GKC_STATE_HOME=$stateBefore
 if([IO.Path]::GetFullPath($fixture).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))){Remove-Item -LiteralPath $fixture -Recurse -Force}
}
exit 0
