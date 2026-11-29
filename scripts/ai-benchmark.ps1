#Requires -Version 7
# Local-only Ollama benchmark. No client data, downloads, network listeners, or remote API calls.
$ErrorActionPreference = 'Stop'
$DefaultModel = 'local-model'
$Prompts = @('Reply with the word READY.', 'List three colors.', 'Explain RAM in one sentence.')
$ModelOptions = [ordered]@{
    temperature = 0
    seed = 42
    num_ctx = 2048
    num_predict = 96
}

function Get-GkAiMedian([double[]]$Values) {
    if ($null -eq $Values -or $Values.Count -eq 0) { throw 'median requires at least one value' }
    $sorted = @($Values | Sort-Object)
    $mid = [int][math]::Floor($sorted.Count / 2)
    if ($sorted.Count % 2 -eq 1) { return [double]$sorted[$mid] }
    return ([double]$sorted[$mid - 1] + [double]$sorted[$mid]) / 2
}
function Convert-GkAiObservation($Response, [int]$Iteration) {
    $duration = [double]$Response.eval_duration
    $count = [double]$Response.eval_count
    if ($duration -le 0 -or $count -le 0 -or [double]$Response.total_duration -le 0) {
        throw 'Ollama response missing valid generation timing or token count'
    }
    [pscustomobject]@{
        run = $Iteration
        output_tokens = [int]$count
        input_tokens = [int]$Response.prompt_eval_count
        generation_tps = [math]::Round(($count * 1e9) / $duration, 2)
        total_seconds = [math]::Round(([double]$Response.total_duration / 1e9), 3)
        load_seconds = [math]::Round(([double]$Response.load_duration / 1e9), 3)
        prompt_seconds = [math]::Round(([double]$Response.prompt_eval_duration / 1e9), 3)
        generation_seconds = [math]::Round(($duration / 1e9), 3)
        done_reason = [string]$Response.done_reason
    }
}
function Read-GkAiOptions([string[]]$ArgsToRead) {
    $opts = [ordered]@{ DryRun = $false; Model = $DefaultModel; Runs = 3 }
    for ($i=0; $i -lt $ArgsToRead.Count; $i++) {
        $token = [string]$ArgsToRead[$i]
        switch ($token) {
            '--dry-run' { $opts.DryRun = $true }
            '--model' {
                if ($i + 1 -ge $ArgsToRead.Count) { throw 'missing model after --model' }
                $i++; $opts.Model = [string]$ArgsToRead[$i]
            }
            '--runs' {
                if ($i + 1 -ge $ArgsToRead.Count) { throw 'missing count after --runs' }
                $i++; $parsed = 0
                if (-not [int]::TryParse($ArgsToRead[$i],[ref]$parsed) -or $parsed -lt 1 -or $parsed -gt 5) {
                    throw '--runs must be an integer between 1 and 5'
                }
                $opts.Runs = $parsed
            }
            default { throw "unknown option: $token" }
        }
    }
    if ($opts.Model.Length -gt 200 -or $opts.Model -notmatch '^[a-zA-Z0-9_.:/@-]+$') {
        throw 'model name contains invalid characters or is too long'
    }
    return [pscustomobject]$opts
}
function Invoke-GkAiApi([string]$Method, [string]$Path, $Body = $null) {
    $uri = 'http://127.0.0.1:11434' + $Path
    if ($null -ne $Body) {
        $json = ConvertTo-Json -InputObject $Body -Depth 7 -Compress
        return Invoke-RestMethod -Uri $uri -Method $Method -ContentType 'application/json' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -NoProxy -TimeoutSec 240
    }
    return Invoke-RestMethod -Uri $uri -Method $Method -NoProxy -TimeoutSec 15
}
# Machine metadata uses the privacy-preserving label; the host name is never written to benchmark files.
. (Join-Path (Split-Path $PSScriptRoot) 'modules/foundation.ps1')
function Get-GkAiHardware {
    if ($IsWindows) {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        return [pscustomobject]@{
            machine = Get-GkMachineLabel
            processor = [string]$cpu.Name
            physical_cores = [int]$cpu.NumberOfCores
            logical_processors = [int]$cpu.NumberOfLogicalProcessors
            installed_ram_gib = [math]::Round(([double]$cs.TotalPhysicalMemory / 1GB), 2)
        }
    }
    if (!$IsLinux) { throw 'hardware detection unsupported on this platform' }
    # Kernel-reported values; no root, DMI or GPU queries.
    $model = $null; $cores = [Collections.Generic.HashSet[string]]::new(); $physical = '0'
    foreach ($line in [IO.File]::ReadLines('/proc/cpuinfo')) {
        if (!$model -and $line -match '^model name\s*:\s*(.+)$') { $model = $Matches[1].Trim() }
        elseif ($line -match '^physical id\s*:\s*(\d+)') { $physical = $Matches[1] }
        elseif ($line -match '^core id\s*:\s*(\d+)') { [void]$cores.Add("$physical/$($Matches[1])") }
    }
    $memory = ([IO.File]::ReadLines('/proc/meminfo') | Where-Object { $_ -match '^MemTotal:\s+(\d+) kB$' } | Select-Object -First 1) -replace '\D', ''
    [pscustomobject]@{
        machine = Get-GkMachineLabel
        processor = if ($model) { $model } else { 'UNKNOWN' }
        physical_cores = if ($cores.Count) { $cores.Count } else { $null }
        logical_processors = [Environment]::ProcessorCount
        installed_ram_gib = if ($memory) { [math]::Round(([double]$memory * 1KB / 1GB), 2) } else { $null }
    }
}
function Invoke-GkAiBenchmark([string[]]$CliArgs) {
    try { $opts = Read-GkAiOptions $CliArgs }
    catch {
        Write-Host ('FAIL   ' + $_.Exception.Message)
        Write-Host 'Usage: gk ai benchmark [--dry-run] [--runs 1..5] [--model INSTALLED_MODEL]'
        return 64
    }
    Write-Host 'GK AI BENCHMARK — local Ollama only'
    Write-Host ('Machine: ' + (Get-GkMachineName) + ' (files record ' + (Get-GkMachineLabel) + ')')
    Write-Host ('Model: ' + $opts.Model)
    Write-Host ('Run count: ' + $opts.Runs + ' (plus one unscored warm-up)')
    Write-Host 'Options: temperature=0, seed=42, context=2048, max_output_tokens=96'
    Write-Host 'Uses synthetic Hebrew prompts; no files or client content are read or transmitted.'
    Write-Host 'Only http://127.0.0.1:11434 is contacted. This loads the model and uses CPU/GPU.'
    if ($opts.DryRun) { Write-Host 'DRY RUN: no model was started and no files were written.'; return 0 }

    try {
        $tags = Invoke-GkAiApi 'Get' '/api/tags'
        $matching = @($tags.models | Where-Object { $_.name -eq $opts.Model -or $_.model -eq $opts.Model })
        if ($matching.Count -eq 0) {
            Write-Host ('FAIL   Model is not installed. Install explicitly with: ollama pull ' + $opts.Model)
            return 1
        }
        $hardware = Get-GkAiHardware
        $request = [ordered]@{
            model = $opts.Model
            prompt = $Prompts[0]
            stream = $false
            keep_alive = '5m'
            options = $ModelOptions
        }
        Write-Host 'Warming up model (not counted)...'
        $request.options.num_predict = 16
        $null = Invoke-GkAiApi 'Post' '/api/generate' $request
        $request.options.num_predict = 96
        $observations = @()
        for ($i=1; $i -le $opts.Runs; $i++) {
            $request.prompt = $Prompts[($i-1) % $Prompts.Count]
            $reply = Invoke-GkAiApi 'Post' '/api/generate' $request
            $m = Convert-GkAiObservation $reply $i
            $observations += $m
            Write-Host ('Run {0}/{1}: {2:N2} tok/s, {3:N2}s, {4} tokens' -f $i,$opts.Runs,$m.generation_tps,$m.total_seconds,$m.output_tokens)
        }
        $ps = Invoke-GkAiApi 'Get' '/api/ps'
        $loaded = @($ps.models | Where-Object { $_.name -eq $opts.Model -or $_.model -eq $opts.Model })
        $vram = if ($loaded.Count -gt 0) { [long]$loaded[0].size_vram } else { $null }
        $sum = [pscustomobject]@{
            median_generation_tps = [math]::Round((Get-GkAiMedian ([double[]]@($observations | ForEach-Object { $_.generation_tps }))), 2)
            median_response_seconds = [math]::Round((Get-GkAiMedian ([double[]]@($observations | ForEach-Object { $_.total_seconds }))), 3)
            mean_generation_tps = [math]::Round((($observations | Measure-Object generation_tps -Average).Average),2)
        }
        $report = [ordered]@{
            schema_version = 1
            benchmark = 'GK-AI-LOCAL-V1'
            measured_at_utc = [datetime]::UtcNow.ToString('o')
            hardware = $hardware
            model = $opts.Model
            model_digest = [string]$matching[0].digest
            model_loaded_vram_bytes = $vram
            options = [ordered]@{ temperature=0; seed=42; num_ctx=2048; num_predict=96; warmup_tokens=16 }
            runs = $observations
            summary = $sum
            caveat = 'Generation benchmark only; not an evaluation of model quality or distributed training. VRAM figure is allocation reported by Ollama, not GPU utilization.'
        }
        . (Join-Path (Split-Path $PSScriptRoot) 'modules/edition.ps1')
        $outDir = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA ("$(Get-GkEditionName)/benchmarks") } else { Join-Path (Get-GkStateRoot) 'benchmarks' }
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
        $stamp = [datetime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
        $safeComputer = Get-GkMachineLabel
        $suffix = [guid]::NewGuid().ToString('N').Substring(0,8)
        $basename = $safeComputer + '-' + $stamp + '-' + $suffix
        $jsonFile = Join-Path $outDir ($basename + '.json')
        $csvFile = Join-Path $outDir ($basename + '.csv')
        (ConvertTo-Json -InputObject $report -Depth 9) | Set-Content -LiteralPath $jsonFile -Encoding utf8
        $observations | ForEach-Object {
            [pscustomobject]@{
                machine = $hardware.machine
                benchmark = 'GK-AI-LOCAL-V1'
                model = $opts.Model
                model_digest = $matching[0].digest
                installed_ram_gib = $hardware.installed_ram_gib
                processor = $hardware.processor
                run = $_.run
                output_tokens = $_.output_tokens
                input_tokens = $_.input_tokens
                generation_tps = $_.generation_tps
                total_seconds = $_.total_seconds
                load_seconds = $_.load_seconds
                generation_seconds = $_.generation_seconds
                done_reason = $_.done_reason
            }
        } | Export-Csv -LiteralPath $csvFile -NoTypeInformation -Encoding utf8
        Write-Host ('Median generation: {0:N2} tokens/s' -f $sum.median_generation_tps)
        Write-Host ('Median total: {0:N2}s' -f $sum.median_response_seconds)
        Write-Host ('JSON: ' + $jsonFile)
        Write-Host ('CSV:  ' + $csvFile)
        Write-Host 'The report contains metrics and machine metadata only, not model answers.'
        return 0
    }
    catch {
        Write-Host ('FAIL   Benchmark stopped: ' + $_.Exception.Message)
        return 1
    }
}
# Dot-sourcing is for unit tests and does not contact Ollama.
if ($MyInvocation.InvocationName -eq '.') { return }
$cli = @($args)
if ($cli.Count -gt 0 -and $cli[0] -eq 'run') {
    if ($cli.Count -eq 1) { $cli = @() } else { $cli = @($cli[1..($cli.Count - 1)]) }
}
exit (Invoke-GkAiBenchmark $cli)
