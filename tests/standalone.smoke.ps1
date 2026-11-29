#Requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
if(!$IsWindows){Write-Host 'SKIP Windows standalone fixtures';exit 0}
$Package=[IO.Path]::GetFullPath($Package)
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-standalone-'+[guid]::NewGuid().ToString('N')+'-שלום space')
$null=New-Item -ItemType Directory $fixture
$bin=Join-Path $fixture 'bin';$releases=Join-Path $fixture 'releases'
$pathBefore=$env:PATH;$userPath=[Environment]::GetEnvironmentVariable('PATH','User');$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
$saved=@{};foreach($n in @('GKC_CONFIG_HOME','GKC_STATE_HOME','CODEX_HOME','CLAUDE_CONFIG_DIR','GH_CONFIG_DIR','GH_TOKEN','GITHUB_TOKEN')){$saved[$n]=[Environment]::GetEnvironmentVariable($n,'Process')}
try{
 $env:PATH=$PSHOME
 $env:GKC_CONFIG_HOME=Join-Path $fixture 'config';$env:GKC_STATE_HOME=Join-Path $fixture 'state'
 $env:CODEX_HOME=Join-Path $fixture 'no-codex';$env:CLAUDE_CONFIG_DIR=Join-Path $fixture 'no-claude';$env:GH_CONFIG_DIR=Join-Path $fixture 'no-gh'
 $env:GH_TOKEN=$null;$env:GITHUB_TOKEN=$null
 foreach($tool in @('git','gh','winget','claude','codex')){Check "$tool absent from fixture PATH" (!(Get-Command $tool -ErrorAction SilentlyContinue))}
 $options=@{BinDirectory=$bin;InstallRoot=$releases;PathMode='None'}
 & "$Package/INSTALL.ps1" @options -Preview
 Check 'preview has no launcher side effect' (!(Test-Path $bin))
 & "$Package/INSTALL.ps1" @options
 $env:PATH=$bin+[IO.Path]::PathSeparator+$PSHOME
 $manifest=Get-Content "$bin/gk.install.json" -Raw|ConvertFrom-Json
 $version=$manifest.version;$release=$manifest.repository
 Check 'public default is Community gk' ($manifest.edition -eq 'Community' -and $manifest.commandName -eq 'gk')
 $hash=(Get-FileHash "$bin/gk.install.json").Hash
 & "$Package/INSTALL.ps1" @options
 Check 'repeat install is idempotent' ((Get-FileHash "$bin/gk.install.json").Hash -ceq $hash)
 Push-Location $fixture
 try{
  foreach($words in @(@('version'),@('help'),@('help','terminal'),@('doctor'),@('terminal','status'),@('update'),@('update','tools'))){
   & gk @words
   $expected=if(($words -join ' ') -eq 'terminal status'){2}else{0}
   Check "direct command: $words" ($LASTEXITCODE -eq $expected)
  }
  & gk github doctor
  Check 'missing optional gh returns attention' ($LASTEXITCODE -eq 2)
  & gk usage doctor
  Check 'missing usage sources do not crash' ($LASTEXITCODE -in @(0,2))
 }finally{Pop-Location}
 & "$Package/INSTALL.ps1" @options -CommandName gkc
 Check 'both public aliases are owned separately' ((Test-Path "$bin/gkc.install.json") -and (Get-FileHash "$bin/gk.install.json").Hash -ceq $hash)
 # Genuine previous-version recovery with synthetic fixtures, no live installation touched.
 $next=Join-Path $fixture 'next-release';Copy-Item $release $next -Recurse
 '0.4.0-beta.2'|Set-Content "$next/VERSION"
 & "$next/install.ps1" -BinDirectory $bin -PathMode None -CommandName gk -ExpectedVersion 0.4.0-beta.2
 Check 'independent update leaves gkc on prior version' ((Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).version -eq $version)
 & "$release/install.ps1" -BinDirectory $bin -PathMode None -CommandName gk -ExpectedVersion $version
 Check 'rollback restores previous version' ((Get-Content "$bin/gk.install.json" -Raw|ConvertFrom-Json).version -eq $version)
 & "$release/uninstall.ps1" -BinDirectory $bin -CommandName gk
 Check 'uninstall gk preserves gkc' (!(Test-Path "$bin/gk.ps1") -and (Test-Path "$bin/gkc.ps1"))
 & "$release/uninstall.ps1" -BinDirectory $bin -CommandName gkc
 Check 'uninstall gkc removes owned launcher' (!(Test-Path "$bin/gkc.ps1"))
 Check 'user PATH unchanged by fixtures' ([Environment]::GetEnvironmentVariable('PATH','User') -ceq $userPath)
 # Missing prerequisite in native Windows PowerShell 5.1.
 $env:PATH=''
 $output=& "$env:SystemRoot/System32/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -File "$Package/INSTALL.ps1" -Preview 2>&1|Out-String
 Check 'missing PowerShell7 fails with official guidance' ($LASTEXITCODE -eq 1 -and $output -match 'PowerShell 7 is required')
 $env:PATH=$PSHOME
 $tamper=Join-Path $fixture 'tamper';Copy-Item $Package $tamper -Recurse
 Add-Content "$tamper/install-pilot.ps1" '#tampered'
 $output=& "$PSHOME/pwsh.exe" -NoProfile -File "$tamper/INSTALL.ps1" -Preview 2>&1|Out-String
 Check 'tampered bootstrap refused' ($LASTEXITCODE -eq 1 -and $output -match 'integrity failure')
 Write-Host "$checks standalone checks passed. Native Windows PATH isolation, not clean VM or network-denied acceptance."
}finally{
 $env:PATH=$pathBefore
 foreach($n in $saved.Keys){[Environment]::SetEnvironmentVariable($n,$saved[$n],'Process')}
 $full=[IO.Path]::GetFullPath($fixture)
 if($full.StartsWith([IO.Path]::GetTempPath()) -and (Split-Path $full -Leaf).StartsWith('gk-standalone-')){Remove-Item -LiteralPath $full -Recurse -Force}
}
exit 0
