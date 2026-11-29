#Requires -Version 7
$root=Split-Path $PSScriptRoot
. (Join-Path $root 'gk.ps1')
if($args.Count -and $args[0] -eq 'tools'){
    . (Join-Path $root 'modules/updates.ps1')
    Invoke-GkUpdateCenter @($args | Select-Object -Skip 1)
    exit $script:Worst
}
Write-Host 'INFO Community packages: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases . Verify SHA-256, extract and run INSTALL.ps1; see INSTALLATION.md. No automatic download or update.'
if($args -contains 'apply'){exit 2}
exit 0