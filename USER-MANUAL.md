# User manual

Use `gk` in an interactive terminal for eight numbered categories. Every action displays its equivalent direct command. There is no AI, browser or server behind navigation. `gk help COMMAND`, `gk examples`, `gk tutorial`, `gk features`, `gk whatsnew` and `gk docs` work offline. COMMANDS.md is generated from the same metadata used by menus and contextual help.

Statuses: OK verified; UPDATE available update; INFO information; WARN attention; FAIL failure; SKIP intentionally not performed; N/A not applicable; UNKNOWN insufficient evidence. Text carries meaning without color. Set NO_COLOR to disable status colors. No arrow-key dependency. Hebrew menus and quickstart are draft translations; commands/flags/JSON stay English. Narrow terminals wrap naturally; RTL rendering depends on the host terminal.

## Configuration and workspaces

Built-in `config/shared.json` is merged with user shared.json, then machine.json. Use `GKC_CONFIG_HOME` to isolate an edition, `GKC_SHARED_CONFIG` for a shared file and `GKC_CLI_CONFIG` for a local file. Do not share machine.json. Shared profiles contain names/colors only; local overrides contain absolute paths. No automatic discovery, upload or synchronization.

Example shared preferences (merge with existing settings):

```json
{"schemaVersion":1,"projects":{"general":{"title":"GENERAL","color":"#0078D4"},"code":{"title":"CODEX","color":"#16A34A"},"assistant":{"title":"CLAUDE","color":"#F97316"}},"workspaces":{"demo":["general","code","assistant"]}}
```

With no local directory override, tabs start in the invoking directory. `gk terminal workspace demo` opens three ordinary shells, despite their labels. Agents launch only through explicit `--codex` or `--claude`. The menu offers working-directory selection. Windows Terminal changes use a GK-owned fragment, preserving existing settings; setup defaults require an explicit dry-run/apply flag. Recovery restores layouts/configuration, not conversations or running AI sessions.

## Updates

`gk update tools` inventories tools. `--scan` explicitly contacts configured package sources. `--scan --apply` allows selecting IDs, previews exact pinned actions and requests one UPDATE confirmation. Same-major npm/WinGet targets only; active processes defer an action. Native/standalone or unproven ownership is reported without migration. PowerShell, Node and npm runtime updates are deferred. Package-manager output can require manual intervention. A completed command is not a verified version change. See UPDATE-POLICY.md.

## GitHub

`gk github repos` paginates repositories visible to authenticated gh. `pr`, `ci`, `audit` accept `--repo OWNER/REPO`; absent that, gh resolves the current checkout. Reports include UTC evidence time and URLs. `--json` is machine-readable. Missing permissions/rate limits/connectivity produce partial UNKNOWN, never a clean bill of health. PR staleness means no update for 30 days. Branch staleness and comprehensive protection/status-check analysis are deferred. Local divergence uses cached upstream and never fetches. Backup integrity is UNKNOWN unless separately verified; GitHub reports do not claim it.

## Usage

Explicit `gk usage sessions --provider codex|claude` reads local provider JSONL and emits only numeric counters, UTC dates, restricted model labels and hashed session IDs. `today`, `week` (rolling 7 UTC days), `month` (current UTC month), `--root`, `--json`, `--csv` are supported. Redirect exports yourself. The parser transiently reads JSON lines that may contain content, but never outputs or retains content. Missing/malformed sources are UNKNOWN. Duplicates use provider session/message IDs; Codex cumulative checkpoints become deltas. Cache and reasoning subset counters must not be added twice. First checkpoints may contain older usage, so daily attribution may be incomplete. Unknown schema resets are not silently accepted. Distinct subagent IDs are counted separately; undocumented provider aggregation may remain ambiguous. No reliable subscription quota, charge, approval count or project attribution is claimed. Cost estimation is deferred rather than using stale rates.

## Backups and other utilities

Backup is explicit and interactive; copy is default. SHA-256 verifies each copied file. Move requires additional source-deletion consent. Network destinations are user supplied and must already be accessible. Backup reports contain file names/paths: do not share them casually. Memory/process diagnostics are Windows-only. Local benchmark uses synthetic prompts against an already installed Ollama model; no model downloads. No automatic elevation or security-policy changes.

See INSTALLATION.md, TROUBLESHOOTING.md, PLATFORM-MATRIX.md and PRIVACY.md before sharing diagnostics.

## 0.4.0-beta.2 — Tool Center and captured reports

Adds 40 evidence-linked optional tools, six toolkits, search, favorites and a command finder. A small fixed launch allowlist and one pinned Windows Terminal installation adapter require explicit action; installation requires a reviewed batch confirmation. Other tools stay discovery-only. Trust metadata includes an advisory blocklist and never certifies malware-free software.

Adds JSON/offline HTML/Markdown snapshots, contextual cached Save Report, history, compatible comparisons and numeric-only manual import. Adds bounded GitHub portfolio/branch inspection with partial-permission coverage. Usage defaults to Codex and Claude, separates normal events from malformed JSON, fixes UTC timestamp conversion, filters dates after cumulative accounting and uses friendly display aliases. Windows Terminal Appx inventory uses the built-in Windows PowerShell compatibility helper.

See [TOOL-CENTER.md](TOOL-CENTER.md) for syntax, privacy, evidence limits and optional dependency behavior. No third-party installation, main merge or publication performed. Native Ubuntu, visual RTL and physical clean-machine acceptance remain VERIFY. License and publisher are owner decisions.
