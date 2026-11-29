# Explicit package lifecycle. Never modifies APT/WinGet-owned installations.
. (Join-Path $PSScriptRoot 'installation.ps1')
function Get-GkDistributionContext {
    $repo=$script:GkRoot;$name=Get-GkCommandName
    $systemMarker=Join-Path $repo 'DISTRIBUTION.json'
    if(Test-Path -LiteralPath $systemMarker){
        $marker=Get-Content -LiteralPath $systemMarker -Raw|ConvertFrom-Json
        return @{manager=$marker.manager;edition=(Get-GkEdition $repo);repository=$repo;commandName=$name;manifest=$null}
    }
    $command=Get-Command $name -ErrorAction SilentlyContinue|Select-Object -First 1
    if(!$command -or !$command.Source){throw 'Managed launcher not found. Install a verified package first.'}
    $bin=Split-Path $command.Source;$manifestPath=Join-Path $bin "$name.install.json"
    Assert-GkInstallPath $manifestPath
    if(!(Test-Path -LiteralPath $manifestPath)){throw 'Unmanaged launcher; no update ownership assumed.'}
    $m=Get-Content -LiteralPath $manifestPath -Raw|ConvertFrom-Json
    if($m.repository -cne $repo -or $m.edition -cne (Get-GkEdition $repo) -or $m.commandName -cne $name){throw 'Launcher/source/edition mismatch; update refused.'}
    if($IsWindows){$null=Get-GkWindowsInstallState $bin $name $m.edition}else{$null=Assert-GkUnixOwnership (Join-Path $bin $name) $repo $name}
    @{manager=$(if($m.manager){$m.manager}else{'standalone'});edition=$m.edition;repository=$repo;commandName=$name;bin=$bin;manifest=$m}
}
function Get-GkDistributionHistoryPath {
    $folder=Join-Path (Get-GkStateRoot) 'updates';Assert-GkInstallPath $folder
    Join-Path $folder 'history.jsonl'
}
function Add-GkDistributionHistory($Entry){
    $path=Get-GkDistributionHistoryPath;Assert-GkInstallPath $path
    [void][IO.Directory]::CreateDirectory((Split-Path $path))
    $Entry['timestamp']=[DateTimeOffset]::UtcNow.ToString('o')
    [IO.File]::AppendAllText($path,($Entry|ConvertTo-Json -Depth 6 -Compress)+"`n",[Text.UTF8Encoding]::new($false))
}
function Expand-GkDistributionArchive([string]$Archive,[string]$Destination){
    Assert-GkInstallPath $Destination
    if(Test-Path -LiteralPath $Destination){throw 'Extraction destination must be fresh'}
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    try{
        $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);[long]$size=0
        foreach($entry in $zip.Entries){
            $name=$entry.FullName
            if($name -match '[\\:\x00-\x1f]' -or $name.StartsWith('/') -or $name.Split('/') -contains '..' -or $name.Split('/') -contains '.' -or !$names.Add($name.TrimEnd('/')) -or (($entry.ExternalAttributes -shr 16) -band 0xF000) -eq 0xA000){throw 'Unsafe, duplicate or linked package member'}
            $size+=$entry.Length;if($size -gt 256MB -or $entry.Length -gt 128MB){throw 'Package exceeds supported size limits'}
        }
    }finally{$zip.Dispose()}
    [IO.Compression.ZipFile]::ExtractToDirectory($Archive,$Destination)
}
function Invoke-GkDistributionRuntime([string]$File,[string[]]$Arguments){
    $start=[Diagnostics.ProcessStartInfo]::new([Environment]::ProcessPath)
    foreach($word in @('-NoProfile','-NonInteractive','-File',$File)+$Arguments){$start.ArgumentList.Add($word)}
    $start.UseShellExecute=$false;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
    $process=[Diagnostics.Process]::Start($start)
    try{
        $output=$process.StandardOutput.ReadToEndAsync();$errors=$process.StandardError.ReadToEndAsync()
        if(!$process.WaitForExit(120000)){$process.Kill($true);throw 'Package operation timed out'}
        if($process.ExitCode){throw "Package operation failed (exit $($process.ExitCode)); previous release will be restored."}
    }finally{$process.Dispose()}
}
function Restore-GkDistributionRelease($Context,[string]$Repository,[string]$Version){
    Assert-GkInstallPath $Repository
    if((Get-GkEdition $Repository) -cne $Context.edition -or !(Test-Path -LiteralPath "$Repository/gk.ps1")){throw 'Retained release is missing or belongs to another edition'}
    if([IO.Path]::GetFullPath((Split-Path $Repository)) -cne [IO.Path]::GetFullPath((Split-Path $Context.repository))){throw 'Rollback target is outside the retained release store'}
    $receipt=Get-Content -LiteralPath "$Repository/SHA256SUMS.json" -Raw|ConvertFrom-Json
    if($receipt.version -cne $Version -or !$receipt.files.Count){throw 'Retained release integrity inventory missing'}
    $base=[IO.Path]::GetFullPath($Repository).TrimEnd('/','\')+[IO.Path]::DirectorySeparatorChar
    foreach($file in $receipt.files){
        $path=[IO.Path]::GetFullPath((Join-Path $Repository $file.path));Assert-GkInstallPath $path
        if(!$path.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -or $file.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or (Get-FileHash -LiteralPath $path).Hash -ine $file.sha256){throw 'Retained release integrity failure; rollback refused'}
    }
    $installer=if($IsWindows){'install.ps1'}else{'install-unix.ps1'}
    $args=@('-BinDirectory',$Context.bin,'-CommandName',$Context.commandName,'-ExpectedVersion',$Version)
    if($IsWindows){$args+=@('-PathMode','None')}else{$args+='-MakeExecutable'}
    Invoke-GkDistributionRuntime "$Repository/$installer" $args
}
function Get-GkDistributionReleases {
    $private=(Get-GkEdition) -eq 'Private'
    $file=if($private){'private-distribution.json'}else{'distribution.json'}
    $channel=Get-Content (Join-Path $script:GkRoot "config/$file") -Raw|ConvertFrom-Json
    if($channel.repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'){throw 'Invalid configured release repository'}
    if($private){
        . (Join-Path $PSScriptRoot 'updates.ps1')
        $json=Invoke-GkReadOnlyTool 'gh' @('api',"repos/$($channel.repository)/releases?per_page=30")
        if(!$json){throw 'Private online checks require optional authenticated gh. Offline --package updates remain available.'}
        $releases=@($json|ConvertFrom-Json)
    }else{$releases=@(Invoke-RestMethod "https://api.github.com/repos/$($channel.repository)/releases?per_page=30" -Headers @{'User-Agent'='GK-CLI'} -TimeoutSec 20)}
    @($releases|Where-Object {!$_.draft -and $_.tag_name.StartsWith($channel.tagPrefix)}|ForEach-Object{
        $v=$_.tag_name.Substring($channel.tagPrefix.Length)
        if($v -match '^\d+\.\d+\.\d+(?:-beta\.\d+)?$'){
            [pscustomobject]@{version=$v;tag=$_.tag_name;repository=$channel.repository;edition=(Get-GkEdition);url=$_.html_url;assets=$_.assets;prerelease=$_.prerelease}
        }
    })
}
function Invoke-GkSelfUpdate([string[]]$Words){
    try{
        $verb=if($Words.Count){$Words[0]}else{'check'}
        $options=@{};$apply=$false
        for($i=1;$i -lt $Words.Count;$i++){
            if($Words[$i] -eq '--apply'){$apply=$true;continue}
            if($Words[$i] -notin @('--package','--sha256','--version') -or $i+1 -ge $Words.Count){throw 'Usage: update self check|history|install|rollback [--package ZIP --sha256 HASH | --version VERSION --sha256 HASH] [--apply]'}
            $key=$Words[$i];if($options.ContainsKey($key)){throw 'Duplicate option'};$options[$key]=$Words[++$i]
        }
        if($verb -eq 'history'){
            $path=Get-GkDistributionHistoryPath
            if(Test-Path -LiteralPath $path){Get-Content -LiteralPath $path -Tail 50|ForEach-Object{$_|ConvertFrom-Json}|Select-Object timestamp,operation,fromVersion,toVersion,status|Format-Table|Out-String|Write-Host}else{Say INFO 'No package update history recorded.'}
            return
        }
        $context=Get-GkDistributionContext
        if($context.manager -ne 'standalone'){Say WARN "Owned by $($context.manager). Use that package manager for updates, rollback and uninstall; GK will not replace its files.";return}
        if($verb -eq 'check'){
            $current=(Get-Content "$script:GkRoot/VERSION" -Raw).Trim()
            $beta=$current.Contains('-beta.')
            $available=@(Get-GkDistributionReleases|Where-Object {$_.prerelease -eq $beta}|Sort-Object {[semver]$_.version} -Descending)
            if(!$available.Count){Say UNKNOWN 'No matching release channel returned';return}
            $latest=$available[0];Say INFO "Edition: $($context.edition); installed: $current; available: $($latest.version); source: $($latest.url)"
            Say INFO 'Install is explicit: update self install --version VERSION --sha256 TRUSTED_ZIP_HASH --apply. Offline: --package ZIP instead of --version.';return
        }
        if($verb -notin @('install','rollback')){throw 'Use update self check|install|history|rollback'}
        if($verb -eq 'install' -and (!$options['--sha256'] -or $options['--sha256'] -notmatch '^[A-Fa-f0-9]{64}$' -or ([bool]$options['--package'] -eq [bool]$options['--version']))){throw 'Select exactly one --package or --version and supply the separately trusted ZIP --sha256'}
        if(!$apply){
            if($options['--package'] -and (Get-FileHash -LiteralPath $options['--package']).Hash -ine $options['--sha256']){throw 'Package SHA-256 differs from the trusted value; preview refused'}
            $source=if($options['--package']){[IO.Path]::GetFullPath($options['--package'])}elseif($options['--version']){'edition release channel, version '+$options['--version']}else{'retained verified previous release'}
            Say INFO "PREVIEW $verb; edition=$($context.edition); command=$($context.commandName); source=$source; expectedSHA256=$($options['--sha256']); launcherDirectory=$($context.bin). Retained releases and settings preserved. Add --apply to consent."
            return
        }
        $lockPath=Join-Path $context.bin ('.'+$context.commandName+'-distribution.lock');Assert-GkInstallPath $lockPath
        $lock=[IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None')
        $temp=Join-Path ([IO.Path]::GetTempPath()) ('gk-update-'+[guid]::NewGuid().ToString('N'))
        try{
            $fresh=Get-GkDistributionContext
            if(($fresh.manifest|ConvertTo-Json -Compress) -cne ($context.manifest|ConvertTo-Json -Compress)){throw 'Installation changed concurrently'}
            if($verb -eq 'rollback'){
                $history=Get-GkDistributionHistoryPath
                $entry=@(Get-Content -LiteralPath $history|ForEach-Object{$_|ConvertFrom-Json}|Where-Object {$_.operation -eq 'install' -and $_.status -eq 'OK' -and $_.toRepository -ceq $context.repository})|Select-Object -Last 1
                if(!$entry){throw 'No successful previous release recorded for this installation'}
                Restore-GkDistributionRelease $context $entry.fromRepository $entry.fromVersion
                Add-GkDistributionHistory @{operation='rollback';status='OK';fromVersion=$context.manifest.version;toVersion=$entry.fromVersion}
                Say OK "Restored $($entry.fromVersion)";return
            }
            [void][IO.Directory]::CreateDirectory($temp)
            $archive=$options['--package']
            if(!$archive){
                $release=@(Get-GkDistributionReleases|Where-Object version -ceq $options['--version'])|Select-Object -First 1
                if(!$release){throw 'Selected version unavailable from this edition release source'}
                $assetName="GK-CLI-$($context.edition)-Standalone-$($release.version).zip"
                $asset=@($release.assets|Where-Object name -ceq $assetName)|Select-Object -First 1
                if(!$asset){throw 'Selected release has no standalone package'}
                $archive=Join-Path $temp $assetName
                if($context.edition -eq 'Private'){
                    & gh release download $release.tag -R $release.repository --pattern $assetName --dir $temp
                    if($LASTEXITCODE){throw 'Private package download failed'}
                }else{
                    $expected="https://github.com/$($release.repository)/releases/download/$($release.tag)/$assetName"
                    if($asset.browser_download_url -cne $expected){throw 'Unexpected release asset destination'}
                    Invoke-WebRequest $expected -OutFile $archive -TimeoutSec 60
                }
            }
            if((Get-FileHash -LiteralPath $archive).Hash -ine $options['--sha256']){throw 'Package SHA-256 differs from the trusted value; nothing installed'}
            $package=Join-Path $temp 'package';Expand-GkDistributionArchive $archive $package
            $manifest=Get-Content "$package/pilot-manifest.json" -Raw|ConvertFrom-Json
            if(!$manifest.editions.($context.edition) -or $manifest.schemaVersion -ne 1){throw 'Package edition/schema mismatch'}
            if($manifest.sourceCommit -notmatch '^[a-f0-9]{40}$' -or $manifest.version -notmatch '^\d+\.\d+\.\d+(?:-beta\.\d+)?$'){throw 'Invalid package source/version'}
            if($options['--version'] -and $manifest.version -cne $options['--version']){throw 'Package version mismatch'}
            $entry=@{operation='install';fromVersion=$context.manifest.version;fromRepository=$context.repository;toVersion=$manifest.version;toRepository=(Join-Path (Split-Path $context.repository) $manifest.sourceCommit.Substring(0,12));sha256=$options['--sha256'];edition=$context.edition}
            try{
                $args=@('-CommandName',$context.commandName,'-BinDirectory',$context.bin,'-InstallRoot',(Split-Path $context.repository),'-PathMode','None')
                if($IsLinux){$args+='-MakeExecutable'}
                Invoke-GkDistributionRuntime "$package/INSTALL.ps1" $args
                $entry.status='OK';Add-GkDistributionHistory $entry
                Say OK "Installed $($manifest.version); previous release retained. Open a new terminal."
            }catch{
                $failure=$_
                try{Restore-GkDistributionRelease $context $context.repository $context.manifest.version}
                catch{$entry.status='FAIL_RECOVERY_REQUIRED';Add-GkDistributionHistory $entry;throw 'Installation and automatic recovery failed. Use the retained trusted package to restore the previous version.'}
                $entry.status='FAIL_RESTORED';Add-GkDistributionHistory $entry
                throw $failure
            }
        }finally{
            $lock.Dispose()
            if(Test-Path -LiteralPath $temp){$resolved=[IO.Path]::GetFullPath($temp);if($resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -match '^gk-update-[a-f0-9]{32}$'){Remove-Item -LiteralPath $resolved -Recurse -Force}}
        }
    }catch{Say FAIL $_.Exception.Message;$script:Worst=1}
}
