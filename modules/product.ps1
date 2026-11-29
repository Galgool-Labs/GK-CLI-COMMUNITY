# Product UI and documentation share config/commands.json. No network during navigation.
function Test-GkInteractive {
    return [Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected
}
function Get-GkLanguage {
    $language=Get-GkEnvironment 'LANGUAGE'
    if ($language -in @('en','he')) { return $language }
    $p = Join-Path (Get-GkConfigRoot) 'language.txt'
    if (Test-Path -LiteralPath $p) { $v=(Get-Content -LiteralPath $p -Raw).Trim(); if($v -in @('en','he')){return $v} }
    return 'en'
}
function Get-GkCatalog {
    @(Get-Content (Join-Path $script:GkRoot 'config/commands.json') -Raw | ConvertFrom-Json)
    $private=Join-Path $script:GkRoot 'config/private-commands.json'
    if(Test-Path -LiteralPath $private){@(Get-Content $private -Raw | ConvertFrom-Json)}
}
function Get-GkText([string]$Key) {
    $lang=Get-GkLanguage
    $map=Get-Content (Join-Path $script:GkRoot "config/i18n/$lang.json") -Raw | ConvertFrom-Json -AsHashtable
    if($map.ContainsKey($Key)){return ($map[$Key] -replace '(?<![\w-])gk(?![\w-])',(Get-GkCommandName))}
    return $Key
}
function Show-GkHelp([string]$Topic='') {
    Write-Host 'GK-CLI — Universal Developer Toolbox'
    $entries=@(Get-GkCatalog | Where-Object { !$Topic -or $_.command -eq $Topic -or $_.command.StartsWith($Topic+' ') })
    if(!$entries.Count){ Say WARN 'No matching help. Run gk help.'; return }
    foreach($e in $entries){
        Write-Host ("  {0} {1} — {2}" -f (Get-GkCommandName),$e.command,$e.purpose)
        if($Topic){ Write-Host "    Syntax: $(Get-GkCommandName) $($e.syntax)`n    Example: $(Get-GkCommandName) $($e.example)`n    Risk: $($e.risk) | $($e.platform) | $($e.effects)`n    Exit: $($e.exit)" }
    }
    Write-Host 'OK UPDATE INFO WARN FAIL SKIP N/A UNKNOWN | gk help COMMAND for details'
}
function Show-GkMenu {
    if(!(Test-GkInteractive)){Show-GkHelp; return}
    while($true){
        Write-Host "`nGK-CLI — Universal Developer Toolbox"
        for($i=1;$i -le 10;$i++){Write-Host "$i. $(Get-GkText "group$i")"}
        Write-Host "0. $(Get-GkText 'exit')"
        Write-Host '/. Search | f. Favorites | s. Save last captured report'
        do {$choice=Read-Host (Get-GkText 'choose')}while($null -ne $choice -and [string]::IsNullOrWhiteSpace($choice))
        if($null -eq $choice -or $choice -in @('0','q','exit')){return}
        if($choice -eq '/'){$query=Read-Host 'Find a tool or goal';if($query){$null=Invoke-Gk @('tools','search',$query)};continue}
        if($choice -eq 'f'){$null=Invoke-Gk @('tools','favorites');continue}
        if($choice -eq 's'){$null=Invoke-Gk @('reports','save');continue}
        if($choice -notmatch '^(10|[1-9])$'){continue}
        while($true){
            $entries=@(Get-GkCatalog | Where-Object { $_.group -eq [int]$choice -and $_.menu })
            Write-Host "`n$(Get-GkText "group$choice")"
            for($i=0;$i -lt $entries.Count;$i++){
                $e=$entries[$i]; $label=if((Get-GkLanguage) -eq 'he' -and $e.he){$e.he}else{$e.purpose}
                $unavailable=if(($e.platform -eq 'Windows' -and !$IsWindows) -or ($e.platform -eq 'Linux' -and !$IsLinux)){' [N/A]'}else{''}
                Write-Host "$($i+1). $label$unavailable"
            }
            Write-Host "b. $(Get-GkText 'back') | 0. $(Get-GkText 'exit') | ?. $(Get-GkText 'help') | s. Save Report"
            do {$pick=Read-Host (Get-GkText 'choose')}while($null -ne $pick -and [string]::IsNullOrWhiteSpace($pick))
            if($null -eq $pick -or $pick -eq '0'){return}
            if($pick -eq 'b'){break}
            if($pick -eq '?'){Write-Host (Get-GkText 'hint');continue}
            if($pick -eq 's'){$null=Invoke-Gk @('reports','save');continue}
            $n=0
            if(![int]::TryParse($pick,[ref]$n) -or $n -lt 1 -or $n -gt $entries.Count){continue}
            $e=$entries[$n-1]
            Write-Host "$(Get-GkCommandName) $($e.menu -join ' ')"
            if($e.platform -eq 'Windows' -and !$IsWindows){Say 'N/A' 'Requires Windows. Choose another operation.';continue}
            if($e.platform -eq 'Linux' -and !$IsLinux){Say 'N/A' 'Requires Linux. Choose another operation.';continue}
            if($e.command -in @('tools search','tools details','tools toolkit','tools doctor','tools install')){
                $value=Read-Host $(if($e.command -eq 'tools search'){'Tool name, capability or goal'}elseif($e.command -eq 'tools toolkit'){'Toolkit ID (tools toolkits lists names)'}elseif($e.command -eq 'tools install'){'Tool IDs, comma-separated; a verified plan will be shown'}else{'Tool ID'})
                if($value){
                    $parts=@($e.command -split ' ')
                    if($e.command -eq 'tools install'){$parts+=@('--select',$value,'--apply')}else{$parts+=,$value}
                    $null=Invoke-Gk $parts
                }
            }elseif($e.command -eq 'terminal workspace'){
                $names=@((Get-GkConfig).workspaces.Keys)
                if(!$names.Count){Say INFO 'No workspaces configured. See USER-MANUAL.md for shared names and local paths.';continue}
                Write-Host ($names -join ', ');$name=Read-Host 'Workspace name (blank cancels)'
                if($name -in $names){$null=Invoke-Gk @('terminal','workspace',$name)}
            }elseif($e.command -like 'terminal open*'){
                $dir=Read-Host 'Working directory (blank = current)'
                if($dir -and !(Test-Path -LiteralPath $dir -PathType Container)){Say WARN 'Directory not found. Choose an existing directory.';continue}
                try{if($dir){Push-Location -LiteralPath $dir};$null=Invoke-Gk @($e.menu)}finally{if($dir){Pop-Location}}
            }else{$null=Invoke-Gk @($e.menu)}
        }
    }
}
function Invoke-GkProduct([string[]]$Words) {
    $rest=@($Words | Select-Object -Skip 1)
    switch($Words[0]){
        'menu' {Show-GkMenu}
        'help' {Show-GkHelp ($rest -join ' ')}
        'features' {Show-GkHelp}
        'examples' {Get-GkCatalog | ForEach-Object {Write-Host "$(Get-GkCommandName) $($_.example)"}}
        'tutorial' {Write-Host (Get-GkText 'tutorial')}
        'whatsnew' {Get-Content (Join-Path $script:GkRoot 'CHANGELOG.md') | Write-Host}
        'docs' {Write-Host (Join-Path $script:GkRoot 'USER-MANUAL.md')}
        'language' {
            if(!$rest.Count){Say INFO "Language: $(Get-GkLanguage). gk language en|he";return}
            if($rest.Count -ne 1 -or $rest[0] -notin @('en','he')){Say FAIL 'Unsupported language. Use en or he; English is the fallback.';$script:Worst=64;return}
            $p=Join-Path (Get-GkConfigRoot) 'language.txt'
            $null=New-Item -ItemType Directory -Path (Split-Path $p) -Force
            [IO.File]::WriteAllText($p,$rest[0]); Say OK 'Language preference saved locally.'
        }
        'github' {. (Join-Path $script:GkRoot 'modules/github.ps1'); Invoke-GkGithub $rest}
        'usage' {. (Join-Path $script:GkRoot 'modules/usage.ps1'); Invoke-GkUsage $rest}
        'discover' {. (Join-Path $script:GkRoot 'modules/tools.ps1'); Invoke-GkTools $rest}
        'tools' {. (Join-Path $script:GkRoot 'modules/tools.ps1'); Invoke-GkTools $rest}
        'reports' {Invoke-GkReports $rest}
        'trust' {
            . (Join-Path $script:GkRoot 'modules/tools.ps1')
            try{
                if(!$rest.Count){(Get-GkToolCatalog).tools | ForEach-Object {Get-GkToolTrust $_.id}|Select-Object id,listed,status,sourceChecked,integrationTested|Format-Table|Out-String|Write-Host}
                elseif($rest.Count -eq 1){Get-GkToolTrust $rest[0]|ConvertTo-Json -Depth 6|ForEach-Object { [Console]::WriteLine($_) }}
                elseif($rest.Count -eq 3 -and $rest[1] -eq '--version'){Get-GkToolTrust $rest[0] $rest[2]|ConvertTo-Json -Depth 6|ForEach-Object { [Console]::WriteLine($_) }}
                else{throw 'Use trust [ID [--version VERSION]]'}
            }catch{Say FAIL $_.Exception.Message;$script:Worst=64}
        }
    }
}
