#Requires -Version 7
# Packaged Linux installation: the built standalone INSTALL.ps1, not a source checkout.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference='Stop'
if(!$IsLinux){Write-Host 'SKIP Linux standalone fixtures';exit 0}
$Package=[IO.Path]::GetFullPath($Package)
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-standalone-linux-'+[guid]::NewGuid().ToString('N')+'-שלום space')
$null=New-Item -ItemType Directory $fixture
$bin=Join-Path $fixture 'כלים bin';$releases=Join-Path $fixture 'releases'
$pathBefore=$env:PATH;$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Install([string[]]$Extra){& "$PSHOME/pwsh" -NoProfile -File "$Package/INSTALL.ps1" -BinDirectory $bin -InstallRoot $releases @Extra *>&1|Out-String}
$saved=@{};foreach($n in @('GKC_CONFIG_HOME','GKC_STATE_HOME','CODEX_HOME','CLAUDE_CONFIG_DIR','GH_CONFIG_DIR','GH_TOKEN','GITHUB_TOKEN','NO_COLOR')){$saved[$n]=[Environment]::GetEnvironmentVariable($n,'Process')}
try{
 # Only the PowerShell runtime is reachable: no Git, gh, AI tools, chmod or coreutils.
 $env:PATH=$PSHOME
 $env:GKC_CONFIG_HOME=Join-Path $fixture 'config';$env:GKC_STATE_HOME=Join-Path $fixture 'state'
 $env:CODEX_HOME=Join-Path $fixture 'no-codex';$env:CLAUDE_CONFIG_DIR=Join-Path $fixture 'no-claude';$env:GH_CONFIG_DIR=Join-Path $fixture 'no-gh'
 $env:GH_TOKEN=$null;$env:GITHUB_TOKEN=$null;$env:NO_COLOR='1'
 foreach($tool in @('git','gh','claude','codex','chmod')){Check "$tool absent from fixture PATH" (!(Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue))}
 $out=Install @()
 Check 'install without execute-bit consent refuses before extraction' ($LASTEXITCODE -eq 1 -and $out -match 'MakeExecutable' -and !(Test-Path $releases) -and !(Test-Path $bin))
 $null=Install @('-MakeExecutable','-Preview')
 Check 'preview has no side effects' (!(Test-Path $releases) -and !(Test-Path $bin))
 $out=Install @('-MakeExecutable')
 Check 'packaged install succeeds with only pwsh on PATH' ($LASTEXITCODE -eq 0)
 $manifest=Get-Content "$bin/gk.install.json" -Raw|ConvertFrom-Json
 $version=$manifest.version;$release=$manifest.repository
 Check 'public default is a managed Community gk' ($manifest.owner -ceq 'GK-CLI/unix-v2' -and $manifest.edition -eq 'Community' -and $manifest.commandName -eq 'gk')
 $hash=(Get-FileHash "$bin/gk").Hash
 $null=Install @('-MakeExecutable')
 Check 'repeat install is idempotent' ((Get-FileHash "$bin/gk").Hash -ceq $hash)
 $env:PATH=$bin+[IO.Path]::PathSeparator+$PSHOME
 Check 'installed command resolves to the managed launcher' ((Get-Command gk -CommandType Application).Source -ceq "$bin/gk")
 Push-Location $fixture
 try{
  foreach($words in @(@('version'),@('help'),@('help','terminal'),@('update'),@('update','tools'),@('memory'),@('processes'))){
   $null=& gk @words *>&1
   Check "direct command: $words" ($LASTEXITCODE -eq 0)
  }
  $out=& gk doctor *>&1|Out-String
  Check 'doctor verifies the packaged launcher' ($out -match 'verified managed launcher')
  $null=& gk terminal status *>&1
  Check 'terminal status without a supported terminal is attention, not failure' ($LASTEXITCODE -in @(0,2))
  $null=& gk github doctor *>&1
  Check 'missing optional gh returns attention' ($LASTEXITCODE -eq 2)
  $null=& gk usage doctor *>&1
  Check 'missing usage sources do not crash' ($LASTEXITCODE -in @(0,2))
 }finally{Pop-Location}
 $env:PATH=$PSHOME
 $null=Install @('-MakeExecutable','-CommandName','gkc')
 Check 'gk and gkc are owned separately' ((Test-Path "$bin/gkc.install.json") -and (Get-FileHash "$bin/gk").Hash -ceq $hash)
 # Previous-version recovery with a synthetic successor; no live installation touched.
 $next=Join-Path $fixture 'next-release';Copy-Item $release $next -Recurse
 '0.4.0-beta.99'|Set-Content "$next/VERSION"
 & "$next/install-unix.ps1" -BinDirectory $bin -CommandName gk -ExpectedVersion 0.4.0-beta.99 -MakeExecutable *>&1|Out-Null
 Check 'independent update leaves gkc on its version' ((Get-Content "$bin/gkc.install.json" -Raw|ConvertFrom-Json).version -eq $version -and (Get-Content "$bin/gk.install.json" -Raw|ConvertFrom-Json).version -eq '0.4.0-beta.99')
 & "$release/install-unix.ps1" -BinDirectory $bin -CommandName gk -ExpectedVersion $version -MakeExecutable *>&1|Out-Null
 Check 'rollback to the retained release restores it' ((Get-Content "$bin/gk.install.json" -Raw|ConvertFrom-Json).version -eq $version -and (& "$bin/gk" version *>&1|Out-String) -match [regex]::Escape($version))
 & "$release/uninstall-unix.ps1" -BinDirectory $bin -CommandName gk *>&1|Out-Null
 Check 'uninstall gk preserves gkc' (!(Test-Path "$bin/gk") -and (Test-Path "$bin/gkc"))
 & "$release/uninstall-unix.ps1" -BinDirectory $bin -CommandName gkc *>&1|Out-Null
 Check 'uninstall gkc removes the owned launcher' (!(Test-Path "$bin/gkc") -and !(Test-Path "$bin/gkc.install.json"))
 # A pre-existing user or legacy gk is never replaced.
 $legacy=Join-Path $fixture 'legacy bin';$null=New-Item -ItemType Directory $legacy
 [IO.File]::WriteAllText("$legacy/gk","#!/bin/sh`necho legacy`n")
 $out=& "$PSHOME/pwsh" -NoProfile -File "$Package/INSTALL.ps1" -BinDirectory $legacy -InstallRoot $releases -MakeExecutable *>&1|Out-String
 Check 'legacy gk is preserved' ($LASTEXITCODE -eq 1 -and [IO.File]::ReadAllText("$legacy/gk") -ceq "#!/bin/sh`necho legacy`n" -and !(Test-Path "$legacy/gk.install.json"))
 $tamper=Join-Path $fixture 'tamper';Copy-Item $Package $tamper -Recurse
 Add-Content "$tamper/install-pilot.ps1" '#tampered'
 $out=& "$PSHOME/pwsh" -NoProfile -File "$tamper/INSTALL.ps1" -Preview *>&1|Out-String
 Check 'tampered bootstrap refused' ($LASTEXITCODE -eq 1 -and $out -match 'integrity failure')
 Write-Host "$checks Linux standalone checks passed. PATH isolation fixture, not clean VM or network-denied acceptance."
}finally{
 $env:PATH=$pathBefore
 foreach($n in $saved.Keys){[Environment]::SetEnvironmentVariable($n,$saved[$n],'Process')}
 $full=[IO.Path]::GetFullPath($fixture)
 if($full.StartsWith([IO.Path]::GetTempPath()) -and (Split-Path $full -Leaf).StartsWith('gk-standalone-linux-')){Remove-Item -LiteralPath $full -Recurse -Force}
}
exit 0
