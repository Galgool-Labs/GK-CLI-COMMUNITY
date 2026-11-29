#Requires -Version 7
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. (Join-Path $root 'gk.ps1')
. (Join-Path $root 'modules/usage.ps1')
. (Join-Path $root 'modules/updates.ps1')
$script:checks=0
function Check([string]$Name,[bool]$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('gk-product-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory $fixture
try{
    $env:GKC_CONFIG_HOME=Join-Path $fixture 'config'
    $p=Join-Path $fixture 'usage';$null=New-Item -ItemType Directory $p
    $lines=@(
        @{type='session_meta';payload=@{id='synthetic-1'}},
        @{type='turn_context';payload=@{model='gpt-test'}},
        @{type='event_msg';timestamp='2026-01-01T12:00:00Z';payload=@{type='token_count';info=@{total_token_usage=@{input_tokens=100;output_tokens=20;cached_input_tokens=30;reasoning_output_tokens=5}}}},
        @{type='event_msg';timestamp='2026-01-01T12:01:00Z';payload=@{type='token_count';info=@{total_token_usage=@{input_tokens=150;output_tokens=40;cached_input_tokens=40;reasoning_output_tokens=10}}}},
        @{type='event_msg';timestamp='2026-01-01T12:02:00Z';payload=@{type='token_count';info=@{total_token_usage=@{input_tokens=150;output_tokens=40;cached_input_tokens=40;reasoning_output_tokens=10}}}},
        @{type='response_item';payload=@{content='SECRET_SENTINEL_DO_NOT_EXPORT'}}
    ) | ForEach-Object {$_ | ConvertTo-Json -Depth 10 -Compress}
    $lines | Set-Content (Join-Path $p 'one.jsonl')
    Copy-Item (Join-Path $p 'one.jsonl') (Join-Path $p 'duplicate.jsonl')
    $r=Get-GkUsageReport codex $p
    Check 'cumulative and copied logs deduplicated' (($r.rows.inputTokens|Measure-Object -Sum).Sum -eq 150)
    Check 'cache subset not added to input' (($r.rows.cacheReadTokens|Measure-Object -Sum).Sum -eq 40)
    Check 'reasoning subset preserved' (($r.rows.reasoningTokens|Measure-Object -Sum).Sum -eq 10)
    $serialized=$r|ConvertTo-Json -Depth 10
    Check 'no content, raw session identity or paths exported' ($serialized -notmatch 'SECRET_SENTINEL|synthetic-1|one.jsonl')
    Check 'unknown cost and quota' ($null -eq $r.estimatedApiCost -and $null -eq $r.subscriptionQuota)
    Check 'missing source UNKNOWN' ((Get-GkUsageReport claude (Join-Path $fixture 'missing')).status -eq 'UNKNOWN')
    $p2=Join-Path $fixture 'claude';$null=New-Item -ItemType Directory $p2
    $c=@{type='assistant';sessionId='synthetic-2';timestamp='2026-01-01T12:00:00Z';requestId='req-1';message=@{id='msg-1';model='claude-test';content='SECRET_SENTINEL';usage=@{input_tokens=10;output_tokens=5;cache_read_input_tokens=20;cache_creation_input_tokens=30}}}
    @($c,$c) | ForEach-Object {$_|ConvertTo-Json -Depth 10 -Compress} | Set-Content (Join-Path $p2 'claude.jsonl')
    $r=Get-GkUsageReport claude $p2
    Check 'Claude duplicate messages counted once' ($r.rows.Count -eq 1 -and $r.rows[0].inputTokens -eq 10)
    Check 'Claude cache counters retained separately' ($r.rows[0].cacheWriteTokens -eq 30 -and $r.rows[0].cacheReadTokens -eq 20)
    Add-Content (Join-Path $p2 'claude.jsonl') '{broken'
    Check 'malformed input marks partial UNKNOWN' ((Get-GkUsageReport claude $p2).status -eq 'UNKNOWN')
    Check 'WinGet error decoded without invented cause' ((Get-GkWingetError -1978335226) -match 'ShellExecute failed.*UNKNOWN')
    Check 'tools include gh and terminal' (@(Get-GkToolDefinitions).id -contains 'gh' -and @(Get-GkToolDefinitions).id -contains 'terminal')
    $env:GKC_LANGUAGE='he'
    Check 'Hebrew menu present' ((Get-GkText group1) -eq 'גילוי כלי CLI')
    $env:GKC_LANGUAGE='xx'
    Check 'unsupported locale falls back to English' ((Get-GkLanguage) -eq 'en')
    $catalog=Get-GkCatalog
    Check 'ten menu categories' (@($catalog.group | Sort-Object -Unique).Count -eq 10)
    Check 'metadata required fields' (@($catalog | Where-Object {!$_.syntax -or !$_.risk -or !$_.example -or !$_.exit}).Count -eq 0)
    $out=& pwsh -NoProfile -File (Join-Path $root 'gk.ps1') 2>&1 | Out-String
    Check 'redirected bare command never prompts' ($LASTEXITCODE -eq 0 -and $out -match 'Universal Developer Toolbox' -and $out -notmatch 'Choose:')
    $out=& pwsh -NoProfile -File (Join-Path $root 'gk.ps1') github pr --repo 'bad;echo injected' --json | Out-String
    Check 'invalid repo cannot become a shell command' ($out -match 'UNKNOWN')
    # Simulated navigation calls same router, without console or process launch.
    $script:answers=[Collections.Generic.Queue[string]]::new();@('2','2','b','0')|ForEach-Object {$script:answers.Enqueue($_)}
    function Test-GkInteractive {return $true}
    function Read-Host {param($Prompt); return $script:answers.Dequeue()}
    Show-GkMenu
    Check 'menu navigation back and exit completed' ($script:answers.Count -eq 0)
    Write-Host "$script:checks product checks passed (synthetic fixtures; no updates or agents launched)"
}finally{
    Remove-Item Env:GKC_CONFIG_HOME -ErrorAction SilentlyContinue
    Remove-Item Env:GKC_LANGUAGE -ErrorAction SilentlyContinue
    $resolved=[IO.Path]::GetFullPath($fixture)
    if($resolved.StartsWith([IO.Path]::GetTempPath()) -and (Split-Path $resolved -Leaf).StartsWith('gk-product-')){Remove-Item -LiteralPath $resolved -Recurse -Force}
}
exit 0
