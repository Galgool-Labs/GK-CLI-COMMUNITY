#Requires -Version 7
param([Parameter(Mandatory)][string]$Installer)
$ErrorActionPreference='Stop'
if(!$IsWindows){throw 'Native Windows package acceptance required'}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-exe-'+[guid]::NewGuid().ToString('N')+' שלום space')
[void][IO.Directory]::CreateDirectory($fixture)
$bin=Join-Path $fixture 'bin';$controller=Join-Path $fixture 'controller'
$checks=0;$oldPath=[Environment]::GetEnvironmentVariable('Path','User')
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Run($File,$Arguments,[string]$ChildPath){
 $s=[Diagnostics.ProcessStartInfo]::new($File);$s.UseShellExecute=$false
 foreach($a in $Arguments){if($a.Contains('"')){throw 'Invalid Windows path'}}
 # NSIS documents /D and _? as unquoted trailing parameters, including spaces.
 $s.Arguments=(@($Arguments|Select-Object -SkipLast 1|ForEach-Object{
  if($_ -match '^([^=]+=)(.*\s.*)$'){$Matches[1]+'"'+$Matches[2]+'"'}else{$_}
 }) -join ' ')+' '+$Arguments[-1]
 if($ChildPath){$s.Environment['PATH']=$ChildPath}
 $p=[Diagnostics.Process]::Start($s)
 if(!$p.WaitForExit(120000)){$p.Kill($true);throw 'Installer timed out'}
 $code=$p.ExitCode;$p.Dispose();return $code
}
try{
 $missing=Join-Path $fixture 'missing-runtime'
 Check 'EXE detects missing prerequisite' ((Run $Installer @('/S','/PathMode=None',"/BinDirectory=$bin","/D=$missing") "$env:SystemRoot/System32") -ne 0)
 Check 'missing prerequisite makes no installation' (!(Test-Path $missing) -and !(Test-Path "$bin/gkc.install.json"))
 $args7=@('/S','/CommandName=gkc','/PathMode=None',"/BinDirectory=$bin","/D=$controller")
 Check 'actual EXE silent install' ((Run $Installer $args7) -eq 0)
 $m=Get-Content -LiteralPath "$bin/gkc.install.json" -Raw|ConvertFrom-Json
 Check 'Community ownership' ($m.edition -eq 'Community' -and $m.manager -eq 'standalone')
 & "$bin/gkc.ps1" version
 Check 'native installed version command' ($LASTEXITCODE -eq 0)
 Check 'idempotent actual EXE' ((Run $Installer $args7) -eq 0)
 Check 'user PATH preserved by fixture' ([Environment]::GetEnvironmentVariable('Path','User') -ceq $oldPath)
 # NSIS copies the uninstaller then exits its parent; _?= runs in-place for deterministic fixture waits.
 Check 'actual EXE uninstall' ((Run "$controller/Uninstall.exe" @('/S',"_?=$controller")) -eq 0)
 Check 'owned launcher removed' (!(Test-Path "$bin/gkc.install.json"))
 Check 'release retained for rollback' (Test-Path -LiteralPath $m.repository)
 $managed=Join-Path $fixture 'managed'
 Check 'EXE package-manager installation' ((Run $Installer @('/S','/ManagedBy=winget','/CommandName=gkc','/PathMode=None',"/BinDirectory=$bin","/D=$managed")) -eq 0)
 $m=Get-Content -LiteralPath "$bin/gkc.install.json" -Raw|ConvertFrom-Json
 Check 'WinGet owner recorded' ($m.manager -eq 'winget')
 $refused=$false;try{& "$($m.repository)/uninstall.ps1" -BinDirectory $bin -CommandName gkc}catch{$refused=$true}
 Check 'standalone uninstall preserves manager' ($refused -and (Test-Path "$bin/gkc.install.json"))
 Check 'manager EXE uninstall' ((Run "$managed/Uninstall.exe" @('/S',"_?=$managed")) -eq 0)
 Write-Host "PASS NSIS package checks: $checks"
}finally{
 if([IO.Path]::GetFullPath($fixture).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()))){Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue}
}
