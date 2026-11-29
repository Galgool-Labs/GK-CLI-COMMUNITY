$ErrorActionPreference='Stop'
try{
 $r=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'controller.json') -Raw -Encoding UTF8|ConvertFrom-Json
 if($r.owner -cne 'GK-CLI-Community/NSIS-v1'){throw 'Installer ownership missing'}
 & (Join-Path $PSScriptRoot 'bootstrap.ps1') -Action Uninstall -ControllerRoot $PSScriptRoot -CommandName $r.commandName -Manager $r.manager -BinDirectory $r.bin -PathMode None
 if(!$?){exit 1}
}catch{Write-Error $_;exit 1}
