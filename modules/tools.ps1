# Declarative catalog values are never executable commands. Launch/install policy lives in code.
. (Join-Path $PSScriptRoot 'updates.ps1')
function Get-GkToolCatalog {
    $c=Get-Content (Join-Path $script:GkRoot 'config/tools.json') -Raw|ConvertFrom-Json -AsHashtable
    if($c.schemaVersion -ne 1 -or $c.tools.Count -gt 100){throw 'Unsupported tool catalog'}
    $ids=@{}
    foreach($t in $c.tools){
        $allowed=@('id','name','category','purpose','officialSource','documentation','platforms','platformCoverage','license','detectCommand','examples','integration','reviewedAt','evidence','lifecycle','limitations')
        if(@($t.Keys|Where-Object {$_ -notin $allowed}).Count){throw 'Unexpected executable/unknown catalog fields'}
        if($t.id -notmatch '^[a-z][a-z0-9-]{0,39}$' -or $ids.ContainsKey($t.id)){throw 'Invalid or duplicate tool ID'};$ids[$t.id]=$true
        if($t.integration -notin @('DISCOVERY','MANAGEMENT','LAUNCH','STRUCTURED ADAPTER')){throw 'Invalid integration level'}
        if($t.detectCommand -and $t.detectCommand -notmatch '^[a-zA-Z0-9._-]+$'){throw 'Detection must be a bare command name'}
        foreach($url in @($t.officialSource,$t.documentation)+@($t.evidence)){
            $u=[uri]$url;if(!$u.IsAbsoluteUri -or $u.Scheme -ne 'https' -or $u.UserInfo -or $u.Host -notin @('github.com','learn.microsoft.com','docs.astral.sh','aider.chat','goose-lang.org','block.github.io','wezterm.org','geminicli.com','ccusage.com')){throw 'Unapproved catalog evidence/documentation URL'}
        }
        if(!$t.purpose -or !$t.license -or !$t.reviewedAt -or !$t.platforms.Count){throw 'Incomplete tool metadata'}
    }
    foreach($name in $c.toolkits.Keys){foreach($id in $c.toolkits[$name]){if(!$ids.ContainsKey($id)){throw 'Unknown toolkit member'}}}
    return $c
}
function Get-GkToolTrust([string]$Id,[string]$Version='UNKNOWN'){
    $t=(Get-GkToolCatalog).tools|Where-Object id -eq $Id
    if(!$t){throw 'Unknown tool ID'}
    $policy=Get-Content (Join-Path $script:GkRoot 'config/trust.json') -Raw|ConvertFrom-Json -AsHashtable
    if($policy.schemaVersion -ne 1 -or @($policy.Keys|Where-Object {$_ -notin @('schemaVersion','reviewedAt','limitations','blocked')}).Count){throw 'Unsupported trust policy'}
    $status=if($t.lifecycle -eq 'ARCHIVED' -or $t.license -eq 'UNKNOWN'){'UNKNOWN'}else{'SOURCE_CHECKED'}
    $notes=@($t.limitations);$advisories=@()
    foreach($b in $policy.blocked){
        if(@($b.Keys|Where-Object {$_ -notin @('id','versions','reason','evidence','reviewedAt')}).Count -or $b.evidence -notmatch '^https://github\.com/[^/]+/[^/]+/security/advisories/GHSA-'){throw 'Invalid reviewed blocklist entry'}
        if($b.id -notin (Get-GkToolCatalog).tools.id -or !$b.versions.Count -or @($b.versions|Where-Object {$_ -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?$'}).Count){throw 'Invalid blocklist tool/version'}
        if($b.id -eq $Id){$advisories+=$b.evidence;if($Version -in $b.versions){$status='BLOCKED';$notes+=$b.reason}elseif($Version -eq 'UNKNOWN'){$status='UNKNOWN';$notes+='Known version-specific advisory exists; installed version not verified. Do not infer safety.'}}
    }
    [pscustomobject]@{id=$Id;listed=$true;status=$status;sourceChecked=$true;integrationTested=($Id -in @('terminal','gh','codex','claude'));testScope='GK synthetic adapter fixtures only; not third-party security certification';version=$Version;publisherSource=$t.officialSource;license=$t.license;reviewedAt=$t.reviewedAt;advisories=$advisories;limitations=$notes}
}
function Get-GkToolInventory([string]$Query='',[string]$Category='',[string]$Toolkit='',[switch]$Probe){
    $catalog=Get-GkToolCatalog
    $observed=if($Probe){@(Get-GkUpdateInventory)}else{@()}
    if($Toolkit -and !$catalog.toolkits.ContainsKey($Toolkit)){throw 'Unknown toolkit. Run tools toolkits.'}
    foreach($t in $catalog.tools){
        if($Query -and ($t.id+' '+$t.name+' '+$t.purpose+' '+$t.category) -notlike ('*'+[WildcardPattern]::Escape($Query)+'*')){continue}
        if($Category -and $t.category -ne $Category){continue}
        if($Toolkit -and $t.id -notin $catalog.toolkits[$Toolkit]){continue}
        $found=if($t.detectCommand){Get-Command $t.detectCommand -CommandType Application -ErrorAction SilentlyContinue|Select-Object -First 1}else{$null}
        $version='UNKNOWN';$method='UNKNOWN';$installed=if($found){'PRESENT'}elseif(!$t.detectCommand){'UNKNOWN'}else{'MISSING'}
        # File metadata is read without launching the detected program.
        if($found -and $IsWindows){try{$v=[Diagnostics.FileVersionInfo]::GetVersionInfo($found.Source).ProductVersion;if($v -match '^(\d+\.\d+\.\d+(?:\.\d+)?)'){$version=$Matches[1]}}catch{}}
        # Linux: version from the owning apt/snap package database, still without launching the program.
        if($found -and $IsLinux){$owner=Get-GkLinuxPackageOwner $found.Source;if($owner -and $owner.version -ne 'UNKNOWN'){$version=$owner.version;$method=$owner.manager}}
        if($Probe -and $t.id -in @('git','gh','codex','claude','terminal','ollama')){
            $r=$observed | Where-Object tool -eq $t.id | Select-Object -First 1
            if($r){$version=$r.installed;$method=$r.method;if($version -notin @('N/A','UNKNOWN')){$installed='PRESENT'}}
        }
        $trust=Get-GkToolTrust $t.id $version
        $platform=Get-GkPlatform
        $status=if($trust.status -eq 'BLOCKED'){'FAIL'}elseif($platform -notin $t.platforms){'N/A'}elseif($installed -eq 'MISSING'){'INFO'}else{'INFO'}
        $alternatives=@($catalog.tools|Where-Object {$_.category -eq $t.category -and $_.id -ne $t.id}|Select-Object -First 3 -ExpandProperty id)
        [pscustomobject]@{id=$t.id;category=$t.category;purpose=$t.purpose;installed=$installed;version=$version;method=$method;status=$status;trust=$trust.status;integration=$t.integration;documentation=$t.documentation;alternatives=$alternatives;nextAction=$(if($installed -eq 'MISSING'){"Read purpose/docs; tools install --select $($t.id) previews eligibility. Discovery-only tools provide official instructions."}else{"tools details $($t.id); tools doctor $($t.id)"})}
    }
}
function Get-GkFavorites {
    $path=Join-Path (Get-GkConfigRoot) 'favorites.json'
    if(Test-Path -LiteralPath $path){@(Get-Content -LiteralPath $path -Raw|ConvertFrom-Json)}else{@()}
}
function Set-GkFavorite([string]$Id,[switch]$Remove){
    if($Id -notin (Get-GkToolCatalog).tools.id){throw 'Unknown favorite tool'}
    $items=@(Get-GkFavorites|Where-Object {$_ -ne $Id});if(!$Remove){$items+=,$Id}
    $path=Join-Path (Get-GkConfigRoot) 'favorites.json';. (Join-Path $PSScriptRoot 'installation.ps1');Assert-GkInstallPath ([IO.Path]::GetFullPath($path))
    $null=New-Item -ItemType Directory (Split-Path $path) -Force
    ConvertTo-Json -InputObject @($items)|Set-Content -LiteralPath $path -Encoding utf8
}
function Invoke-GkWingetRead([string[]]$Arguments){
    $exe=Get-Command winget -CommandType Application -ErrorAction Stop|Select-Object -First 1
    $out=& $exe.Source @Arguments 2>$null|Out-String
    if($LASTEXITCODE){throw "WinGet verification failed. $(Get-GkWingetError $LASTEXITCODE)"};return $out
}
function Get-GkInstallPlan([string]$Id){
    $t=(Get-GkToolCatalog).tools|Where-Object id -eq $Id;if(!$t){throw 'Unknown tool selection'}
    $p=[ordered]@{id=$Id;status='SKIP';reason='No reviewed installation adapter. Follow official documentation.';documentation=$t.documentation;version=$null;package=$null;publisher=$null;license=$t.license;source=$null;arguments=@();executable=$null}
    if($Id -ne 'terminal'){return [pscustomobject]$p}
    try{
        if(!$IsWindows -or [Environment]::OSVersion.Version -lt [version]'10.0.19041'){throw 'Requires Windows 10 build 19041 or later'}
        if($t.license -cne 'MIT' -or $t.officialSource -cne 'https://github.com/microsoft/terminal'){throw 'Catalog identity differs from the reviewed adapter'}
        $apps=Get-GkAppxInventory
        if($apps.status -ne 'OK'){throw 'MSIX installation state unavailable; inspect Windows Appx diagnostics first'}
        if(@($apps.packages|Where-Object Name -eq 'Microsoft.WindowsTerminal').Count -or (Get-Command wt.exe -ErrorAction SilentlyContinue)){throw 'Terminal already present; use Updates Center. Installation method/channel will not be migrated'}
        if(!@($apps.packages|Where-Object {$_.Name -eq 'Microsoft.UI.Xaml.2.8' -and [version]$_.Version -ge [version]'8.2306.22001.0'}).Count){throw 'Required Microsoft.UI.Xaml.2.8 is not verified installed. Follow official instructions; dependencies are not installed automatically'}
        $source=Invoke-GkWingetRead @('source','export','winget')|ConvertFrom-Json
        if($source.Name -cne 'winget' -or $source.Arg -cne 'https://cdn.winget.microsoft.com/cache' -or $source.Type -cne 'Microsoft.PreIndexed.Package' -or $source.Identifier -cne 'Microsoft.Winget.Source_8wekyb3d8bbwe'){throw 'WinGet source identity differs from the reviewed Microsoft source'}
        $version='1.25.3131.0';$identity='Microsoft.WindowsTerminal'
        if((Get-GkToolTrust terminal $version).status -in @('BLOCKED','UNKNOWN')){throw 'Trust policy does not permit installation'}
        $info=Invoke-GkWingetRead @('show','--id',$identity,'--exact','--version',$version,'--source','winget','--disable-interactivity')
        foreach($expected in @('[Microsoft.WindowsTerminal]',$version,'Microsoft Corporation','MIT','msix','https://github.com/microsoft/terminal/releases/download/v1.25.3131.0/Microsoft.WindowsTerminal_1.25.3131.0_8wekyb3d8bbwe.msixbundle','86DA5797D0CD1C5FB6F93391517EE13B4FAD546C8AA31C7CD46D26684DD6D72F')){
            if($info.IndexOf($expected,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw 'Package identity/publisher/license/installer hash cannot be verified. Follow official instructions; no installation attempted'}
        }
        $p.status='READY';$p.reason='Reviewed MSIX user-scope package; existing dependencies only. No malware-free claim.';$p.version=$version;$p.package=$identity;$p.publisher='Microsoft Corporation';$p.source=$source.Arg
        $p.executable=(Get-Command winget -CommandType Application -ErrorAction Stop|Select-Object -First 1).Source
        $p.arguments=@('install','--id',$identity,'--exact','--source','winget','--version',$version,'--scope','user','--no-upgrade','--skip-dependencies','--disable-interactivity')
    }catch{$p.reason=$_.Exception.Message}
    [pscustomobject]$p
}
function Invoke-GkInstallBatch([string[]]$Ids,[switch]$Apply){
    if(!$Ids.Count -or @($Ids|Where-Object {$_ -notin (Get-GkToolCatalog).tools.id}).Count){throw 'Select known tool IDs; no changes made'}
    $plans=@($Ids|Select-Object -Unique|ForEach-Object {Get-GkInstallPlan $_})
    foreach($p in $plans){Say INFO "$($p.id): $($p.status) - $($p.reason)";Write-Host "Official instructions: $($p.documentation)";if($p.status -eq 'READY'){Write-Host "Publisher: $($p.publisher); license: $($p.license); source: $($p.source)`n$($p.executable) $($p.arguments -join ' ')"}}
    $ready=@($plans|Where-Object status -eq 'READY')
    if(!$Apply -or !$ready.Count){return}
    if(!(Test-GkInteractive)){Say WARN 'Installation requires an interactive reviewed plan and explicit INSTALL confirmation. Nothing changed.';return}
    if((Read-Host 'Install only the READY tools above, contacting their sources? Review their licenses. Type INSTALL to consent to this batch') -cne 'INSTALL'){Say SKIP 'Cancelled';return}
    # Revalidate all plans before executing any; no persisted or caller-supplied executable plans.
    foreach($p in $ready){$fresh=Get-GkInstallPlan $p.id;if(($fresh|ConvertTo-Json -Depth 6 -Compress) -cne ($p|ConvertTo-Json -Depth 6 -Compress)){Say WARN 'Installation plan changed. Nothing installed; preview again.';return}}
    $results=@()
    foreach($p in $ready){
        if(Get-Process -Name WindowsTerminal -ErrorAction SilentlyContinue){Say SKIP 'Active terminal process; close it yourself before installation.';continue}
        $a=$p.arguments;& $p.executable @a;$code=$LASTEXITCODE;$after=Get-GkToolVersion 'wt.exe'
        $result=if($code -ne 0){'FAIL'}elseif($after -eq $p.version){'OK'}else{'UNKNOWN'}
        $results+=[pscustomobject]@{tool=$p.id;before='MISSING';after=$after;result=$result;method='winget';status=$result}
        Say $result "$($p.id): exit $code; verified version $after. $(if($code){Get-GkWingetError $code})"
    }
    if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport updates $results 'INFO' 'Explicit confirmed installation' 'Before/after observed; no background rescanning'}
}
function Invoke-GkToolLaunch([string]$Id){
    # Fixed launch set; no arbitrary arguments, shell scripts, catalog commands or credential forwarding.
    $launch=@{fzf='fzf';lazygit='lazygit';yazi='yazi';ripgrep='rg';fd='fd';bat='bat'}
    if(!$launch.ContainsKey($Id)){throw 'No reviewed launch adapter. Use tools details ID for official instructions.'}
    $item=Get-GkToolInventory|Where-Object id -eq $Id
    if($item.installed -ne 'PRESENT' -or $item.status -eq 'N/A' -or $item.trust -in @('BLOCKED','UNKNOWN')){throw 'Tool missing, unsupported or not eligible for launch. Run tools doctor ID.'}
    $exe=Get-Command $launch[$Id] -CommandType Application -ErrorAction Stop|Select-Object -First 1
    if($IsWindows -and [IO.Path]::GetExtension($exe.Source) -ine '.exe'){throw 'Only native executables are supported by this launch adapter'}
    $psi=[Diagnostics.ProcessStartInfo]::new($exe.Source);$psi.UseShellExecute=$false
    if($Id -in @('ripgrep','fd','bat')){$psi.ArgumentList.Add('--help')}
    $psi.Environment.Clear()
    foreach($name in @('PATH','SystemRoot','WINDIR','TEMP','TMP','HOME','USERPROFILE','APPDATA','LOCALAPPDATA','TERM','COLORTERM','LANG','NO_COLOR')){if(Test-Path "Env:$name"){$psi.Environment[$name]=[Environment]::GetEnvironmentVariable($name)}}
    $p=[Diagnostics.Process]::Start($psi);$p.WaitForExit();if($p.ExitCode){Say WARN "Tool exited $($p.ExitCode); inspect its own documentation."}
}
function Invoke-GkTools([string[]]$Words){
    try{
        $verb=if($Words.Count){$Words[0]}else{'list'};$rest=@($Words|Select-Object -Skip 1)
        if($verb -eq 'update'){Invoke-GkUpdateCenter $rest;return}
        if($verb -eq 'toolkits'){(Get-GkToolCatalog).toolkits|ConvertTo-Json|ForEach-Object { [Console]::WriteLine($_) };return}
        if($verb -eq 'install'){
            $ids=@();$apply=$false
            for($i=0;$i -lt $rest.Count;$i++){switch($rest[$i]){'--select' {$ids=$rest[++$i].Split(',')};'--toolkit' {$name=$rest[++$i];$ids=@(Get-GkToolInventory -Toolkit $name|Where-Object installed -eq 'MISSING'|Select-Object -ExpandProperty id)};'--apply' {$apply=$true};default{throw 'Use tools install --select ID[,ID] | --toolkit NAME [--apply]'}}}
            Invoke-GkInstallBatch $ids -Apply:$apply;return
        }
        if($verb -eq 'launch'){if($rest.Count -ne 1){throw 'Use tools launch ID'};Invoke-GkToolLaunch $rest[0];return}
        if($verb -eq 'favorite'){if($rest.Count -notin @(1,2) -or ($rest.Count -eq 2 -and $rest[1] -ne '--remove')){throw 'Use tools favorite ID [--remove]'};Set-GkFavorite $rest[0] -Remove:($rest -contains '--remove');Say OK 'Local favorite saved';return}
        if($verb -in @('details','doctor','docs')){
            $id=$rest[0];$t=(Get-GkToolCatalog).tools|Where-Object id -eq $id;if(!$t){throw 'Unknown tool ID'}
            if($verb -eq 'docs'){
                Write-Host $t.documentation
                if($rest.Count -eq 2 -and $rest[1] -eq '--open'){$psi=[Diagnostics.ProcessStartInfo]::new($t.documentation);$psi.UseShellExecute=$true;$null=[Diagnostics.Process]::Start($psi)}
                elseif($rest.Count -gt 1){throw 'Use tools docs ID [--open]'};return
            }
            $r=Get-GkToolInventory -Probe:($verb -eq 'doctor')|Where-Object id -eq $id
            $t|ConvertTo-Json -Depth 6|ForEach-Object { [Console]::WriteLine($_) };$r|Format-List|Out-String|Write-Host;Get-GkToolTrust $id $r.version|ConvertTo-Json -Depth 5|ForEach-Object { [Console]::WriteLine($_) };return
        }
        $query='';$category='';$toolkit='';$json=$false;$missing=$false
        if($verb -eq 'search'){$query=($rest|Where-Object {$_ -ne '--json'}) -join ' '}
        elseif($verb -eq 'category'){$category=$rest[0]}
        elseif($verb -eq 'toolkit'){$toolkit=$rest[0]}
        elseif($verb -eq 'find'){
            $q=$rest -join ' ';Get-GkCatalog|Where-Object {($_.command+' '+$_.purpose) -like ('*'+[WildcardPattern]::Escape($q)+'*')}|Select-Object command,purpose,syntax|Format-Table -Wrap|Out-String|Write-Host;return
        }elseif($verb -notin @('list','favorites')){throw 'Use tools list|search|category|details|doctor|docs|favorite|favorites|toolkits|toolkit|find|install|update|launch'}
        $json=$rest -contains '--json';$missing=$rest -contains '--missing'
        $rows=@(Get-GkToolInventory $query $category $toolkit)
        if($verb -eq 'favorites'){$favorites=@(Get-GkFavorites);$rows=@($rows|Where-Object id -in $favorites)}
        if($missing){$rows=@($rows|Where-Object installed -eq 'MISSING')}
        if(Get-Command Set-GkContextReport -ErrorAction SilentlyContinue){Set-GkContextReport tools $rows 'INFO' 'Reviewed catalog and local PATH' 'Presence only; no hidden binary execution'}
        if($json){ConvertTo-Json -InputObject $rows -Depth 6|ForEach-Object { [Console]::WriteLine($_) }}else{$rows|Format-Table id,installed,version,trust,purpose -Wrap|Out-String|Write-Host;Say INFO 'Next: tools details ID, tools docs ID, tools install --select ID (preview), or tools update. All tools optional.'}
    }catch{Say FAIL $_.Exception.Message;$script:Worst=1}
}
