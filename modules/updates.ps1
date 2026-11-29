# Explicit selected-batch updates. Never migrates installers or elevates.
function Get-GkAppxInventory {
    if(!$IsWindows){return [pscustomobject]@{status='N/A';packages=@()}}
    # Appx is not reliably Core-compatible. Query the fixed built-in Windows PS5 host,
    # without importing compatibility modules, policies, credentials or user profiles.
    $runtime=Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
    if(!(Test-Path -LiteralPath $runtime)){return [pscustomobject]@{status='UNKNOWN';packages=@()}}
    $code='$ErrorActionPreference="Stop"; @(Get-AppxPackage -Name Microsoft.WindowsTerminal; Get-AppxPackage -Name Microsoft.UI.Xaml.2.8) | Select-Object Name,Version,Architecture,Publisher,PackageFamilyName | ConvertTo-Json -Compress'
    try{
        $psi=[Diagnostics.ProcessStartInfo]::new($runtime);$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true;$psi.RedirectStandardOutput=$true;$psi.RedirectStandardError=$true
        foreach($a in @('-NoProfile','-NonInteractive','-EncodedCommand',[Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code)))){$psi.ArgumentList.Add($a)}
        $p=[Diagnostics.Process]::Start($psi);$out=$p.StandardOutput.ReadToEndAsync();$err=$p.StandardError.ReadToEndAsync()
        if(!$p.WaitForExit(15000)){return [pscustomobject]@{status='UNKNOWN';packages=@()}}
        if($p.ExitCode){return [pscustomobject]@{status='UNKNOWN';packages=@()}}
        $items=if($out.Result.Trim()){@($out.Result|ConvertFrom-Json)}else{@()}
        return [pscustomobject]@{status='OK';packages=$items}
    }catch{return [pscustomobject]@{status='UNKNOWN';packages=@()}}
}
function Get-GkToolDefinitions {
    @(
        @{id='claude';command='claude';package='@anthropic-ai/claude-code';winget='Anthropic.ClaudeCode';process=@('claude','node')},
        @{id='codex';command='codex';package='@openai/codex';winget='';process=@('codex','node')},
        @{id='git';command='git';package='';winget='Git.Git';process=@('git')},
        @{id='gh';command='gh';package='';winget='GitHub.cli';process=@('gh')},
        @{id='terminal';command='wt.exe';package='';winget='Microsoft.WindowsTerminal';process=@('WindowsTerminal')},
        @{id='pwsh';command='pwsh';package='';winget='Microsoft.PowerShell';process=@('pwsh')},
        @{id='node';command='node';package='';winget='';process=@('node')},
        @{id='npm';command='npm';package='';winget='';process=@('node')},
        @{id='ollama';command='ollama';package='';winget='Ollama.Ollama';process=@('ollama')}
    )
}
function Get-GkToolVersion([string]$Name){
    if($Name -eq 'pwsh'){return $PSVersionTable.PSVersion.ToString()}
    if($Name -eq 'wt.exe'){
        $apps=Get-GkAppxInventory
        $p=$apps.packages|Where-Object Name -eq 'Microsoft.WindowsTerminal'|Select-Object -First 1
        if($p){return [string]$p.Version}
        if($apps.status -eq 'OK' -and !(Get-Command wt.exe -ErrorAction SilentlyContinue)){return 'N/A'}
        return 'UNKNOWN'
    }
    $c=Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if(!$c){return 'N/A'}
    try{$s=(& $c.Source --version 2>$null | Select-Object -First 1 | Out-String).Trim();if($LASTEXITCODE -eq 0 -and $s -match '(\d+\.\d+\.\d+(?:[.\w-]*))'){return $Matches[1]}}catch{}
    'UNKNOWN'
}
function Get-GkUpdateInventory([switch]$Online){
    $npm=Get-Command $(if($IsWindows){'npm.cmd'}else{'npm'}) -ErrorAction SilentlyContinue
    $packages=@{}
    if($npm){try{$p=(& $npm.Source list --global --depth=0 --json 2>$null | Out-String)|ConvertFrom-Json -AsHashtable;if($p.dependencies){$packages=$p.dependencies}}catch{}}
    $upgradeTable=''
    if($Online -and $IsWindows -and (Get-Command winget -ErrorAction SilentlyContinue)){
        $upgradeTable=(& winget upgrade --source winget --disable-interactivity 2>$null | Out-String)
        if($LASTEXITCODE -ne 0){$upgradeTable=''}
    }
    foreach($d in Get-GkToolDefinitions){
        $v=Get-GkToolVersion $d.command;$method='UNKNOWN';$available='UNKNOWN';$status=if($v -eq 'N/A'){'N/A'}else{'INFO'};$action=@();$exe='';$note='No verified updater; use the original installer.'
        if($v -ne 'N/A' -and $d.package -and $packages.ContainsKey($d.package)){
            # Global package inventory alone is insufficient: resolved command must be in npm's global prefix.
            $prefix=(& $npm.Source prefix --global 2>$null | Out-String).Trim()
            $resolved=(Get-Command $d.command -ErrorAction SilentlyContinue | Select-Object -First 1).Source
            $managed=$prefix -and $resolved -and ([IO.Path]::GetFullPath($resolved)).StartsWith(([IO.Path]::GetFullPath($prefix)).TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)
            if($managed){
                $method='npm';$exe=$npm.Source;$note='Pinned same-major update only; no installer migration.'
                if($Online){try{$available=(& $npm.Source view $d.package version --fetch-retries=0 --fetch-timeout=10000 2>$null | Out-String).Trim();if($LASTEXITCODE -ne 0 -or $available -notmatch '^\d+\.\d+\.\d+$'){$available='UNKNOWN'}}catch{$available='UNKNOWN'}}
                if($available -ne 'UNKNOWN' -and $v -match '^\d+\.\d+\.\d+$' -and [version]$available -gt [version]$v){
                    if(($available -split '\.')[0] -eq ($v -split '\.')[0]){$action=@('install','--global',"$($d.package)@$available");$status='UPDATE'}else{$status='WARN';$note='Major version differs; review manually. No automatic channel change.'}
                }
            }
        }elseif($Online -and $v -ne 'N/A' -and $IsWindows -and $d.winget -and (Get-Command winget -ErrorAction SilentlyContinue)){
            $out=(& winget list --id $d.winget --exact --source winget --disable-interactivity 2>$null | Out-String)
            if($LASTEXITCODE -eq 0 -and $out -match [regex]::Escape($d.winget)){
                $method='winget';$note='Installed package verified; available version requires explicit scan.'
                $pattern='(?m)[ \t]'+[regex]::Escape($d.winget)+'[ \t]+(\S+)[ \t]+(\d+\.\d+\.\d+[\w.-]*)(?:[ \t]+winget)?[ \t]*\r?$'
                if($Online -and $upgradeTable -match $pattern){
                    $available=$Matches[2]
                    if(($available -split '\.')[0] -eq ($v -split '\.')[0]){
                        $exe=(Get-Command winget).Source;$action=@('upgrade','--id',$d.winget,'--exact','--source','winget','--version',$available,'--disable-interactivity');$status='UPDATE';$note='Exact installed package and same-major target; package installer may still require manual action.'
                    }else{$status='WARN';$note='Major version differs; review manually.'}
                }elseif($Online){$note='No parseable offered update in this scan; available version UNKNOWN (not proof of latest).'}
            }
        }
        if($d.id -eq 'codex' -and $method -eq 'UNKNOWN' -and $v -ne 'N/A'){$method='standalone/unknown';$note='Standalone or other installation detected. Update via its original verified release source; no npm migration.'}
        if($d.id -eq 'terminal' -and !$Online -and $v -notin @('N/A','UNKNOWN')){$method='msix';$note='Current-user MSIX detected. Store/WinGet origin UNKNOWN until an explicit scan.'}
        if(!$Online -and $method -eq 'UNKNOWN' -and $v -ne 'N/A'){$note='Local version observed; package ownership/available update UNKNOWN. Use --scan for an explicit source query.'}
        if($d.id -in @('node','npm','pwsh')){$action=@();$note='Runtime update deferred: preserve major version/channel and active sessions.'}
        $active=@(Get-Process -Name $d.process -ErrorAction SilentlyContinue).Count -gt 0
        if($active -and $action.Count){$status='SKIP';$note='Active process detected. Close it yourself, then rescan.';$action=@()}
        [pscustomobject]@{tool=$d.id;installed=$v;available=$available;method=$method;status=$status;executable=$exe;arguments=$action;processes=$d.process;note=$note}
    }
}
function Get-GkWingetError([int]$Code){
    $hex='0x'+([BitConverter]::ToUInt32([BitConverter]::GetBytes($Code),0)).ToString('X8')
    switch($hex){
        '0x00000000' {'Command completed; verify version separately.'}
        '0x8A150006' {'0x8A150006: Running ShellExecute failed. Inspect WinGet installer logs; cause UNKNOWN. Retry manually after resolving the installer issue; do not elevate or bypass policy automatically.'}
        '0x8A15002B' {'0x8A15002B: No applicable update.'}
        default {"$hex : Update failed or unavailable. Inspect package-manager diagnostics; do not infer the cause."}
    }
}
function Invoke-GkUpdateCenter([string[]]$Words){
    $online=$Words -contains '--scan';$apply=$Words -contains '--apply';$json=$Words -contains '--json';$selection=''
    for($i=0;$i -lt $Words.Count;$i++){
        if($Words[$i] -eq '--select' -and $i+1 -lt $Words.Count){$selection=$Words[++$i]}
        elseif($Words[$i] -notin @('--scan','--apply','--json')){Say FAIL 'Usage: gk update tools [--scan] [--json] [--select claude,codex --apply]';$script:Worst=64;return}
    }
    $inventory=@(Get-GkUpdateInventory -Online:$online)
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport updates $inventory 'INFO' $(if($online){'Explicit package-source scan'}else{'Local inventory'}) 'Available versions are UNKNOWN until a successful explicit scan'}
    if($json -and !$apply){$inventory | Select-Object tool,installed,available,method,status,note | ConvertTo-Json -Depth 5 | ForEach-Object { [Console]::WriteLine($_) };return}
    $inventory | Format-Table tool,installed,available,method,status -AutoSize | Out-String | Write-Host
    foreach($r in $inventory){Say INFO "$($r.tool): $($r.note)"}
    if(!$apply){return}
    if(!(Test-GkInteractive)){Say WARN 'Updates require an interactive preview and confirmation. Run gk update tools --scan --apply in a terminal.';return}
    if(!$selection){$selection=Read-Host 'Select tool IDs separated by commas (blank cancels)'}
    if(!$selection){Say SKIP 'Cancelled';return}
    $ids=@($selection.Split(',') | ForEach-Object {$_.Trim()} | Select-Object -Unique)
    if(@($ids | Where-Object {$_ -notin $inventory.tool}).Count){Say FAIL 'Unknown tool selection; nothing changed.';return}
    $selected=@($inventory | Where-Object {$_.tool -in $ids})
    foreach($r in $selected){if(!$r.arguments.Count){Say SKIP "$($r.tool): no safe executable plan. Rescan with --scan; otherwise follow the original installer."}else{Write-Host "$($r.executable) $($r.arguments -join ' ')"}}
    $selected=@($selected | Where-Object {$_.arguments.Count})
    if(!$selected.Count){return}
    if((Read-Host 'Selected updates change installed software and contact package sources. Type UPDATE to confirm this batch') -cne 'UPDATE'){Say SKIP 'Cancelled';return}
    $results=@()
    foreach($r in $selected){
        if(@(Get-Process -Name $r.processes -ErrorAction SilentlyContinue).Count){Say SKIP "$($r.tool): active process; deferred.";continue}
        $d=Get-GkToolDefinitions | Where-Object id -eq $r.tool
        $before=Get-GkToolVersion $d.command
        $a=$r.arguments;& $r.executable @a
        $code=$LASTEXITCODE;$after=Get-GkToolVersion $d.command
        $results+=[pscustomobject]@{tool=$r.tool;before=$before;after=$after;available=$r.available;method=$r.method;status=$(if($code){'FAIL'}elseif($after -eq $r.available -and $after -ne $before){'OK'}else{'UNKNOWN'});result=$code}
        if($code -ne 0){Say FAIL "$($r.tool): update command failed ($code). $(Get-GkWingetError $code)"}
        elseif($after -eq $r.available -and $after -ne $before){Say OK "$($r.tool): verified $before -> $after"}
        else {Say UNKNOWN "$($r.tool): command completed; version change not verified ($before -> $after). Rescan in a fresh terminal."}
    }
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport updates $results 'INFO' 'Explicit selected updates' 'Before/after observed versions; no extra inventory rescan'}
}
