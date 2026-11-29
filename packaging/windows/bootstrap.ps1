# Windows PowerShell 5.1 controller for the user-level NSIS wrapper.
[CmdletBinding()]
param([ValidateSet('Install','Uninstall')][string]$Action='Install',
 [Parameter(Mandatory)][string]$ControllerRoot,[string]$Package,
 [ValidateSet('gk','gkc')][string]$CommandName='gkc',
 [ValidateSet('standalone','winget')][string]$Manager='standalone',
 [string]$BinDirectory=(Join-Path $HOME '.local/bin'),
 [ValidateSet('User','None')][string]$PathMode='User')
$ErrorActionPreference='Stop'
try{
 $runtime=Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1
 if(!$runtime){throw 'PowerShell 7 is required. Install the official Microsoft PowerShell MSI first: https://learn.microsoft.com/powershell/scripting/install/install-powershell-on-windows . No dependencies were installed.'}
 $major=& $runtime.Source -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.Major'
 if($LASTEXITCODE -or "$major" -notmatch '^\d+$' -or [int]$major -lt 7){throw 'PowerShell 7 or later is required'}
 # The PS7 worker uses ArgumentList, literal paths and the shared transactional installer.
 $worker=@('-NoProfile','-NonInteractive','-File',(Join-Path $PSScriptRoot 'controller.ps1'),'-Action',$Action,'-ControllerRoot',$ControllerRoot,'-CommandName',$CommandName,'-Manager',$Manager,'-BinDirectory',$BinDirectory,'-PathMode',$PathMode)
 # Windows PowerShell drops empty native arguments: omit the unused package on uninstall.
 if($Package){$worker+=@('-Package',$Package)}
 & $runtime.Source @worker
 if($LASTEXITCODE){exit $LASTEXITCODE}
}catch{Write-Error $_;exit 1}
