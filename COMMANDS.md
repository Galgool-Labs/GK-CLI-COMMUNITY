# Command reference

Generated from config/commands.json by tools/build-docs.ps1. Commands and JSON fields remain English.

Parameters are shown in Syntax; [] means optional, | means alternative. Named profiles and workspace examples require local configuration.

## gk doctor

Check local health

- Syntax: `gk doctor`
- Example: `gk doctor`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk version

Show installed version

- Syntax: `gk version`
- Example: `gk version`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk disk

Check free disk space

- Syntax: `gk disk`
- Example: `gk disk`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk memory

Inspect physical memory

- Syntax: `gk memory [--details]`
- Example: `gk memory`
- Risk: READ
- Side effects: Read-only; Linux reads /proc/meminfo and never reads module inventory (requires root)
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk processes

Show process resource use

- Syntax: `gk processes`
- Example: `gk processes`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk setup machine

Read-only machine preflight

- Syntax: `gk setup machine`
- Example: `gk setup machine`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update

Show release-source readiness

- Syntax: `gk update [check]`
- Example: `gk update`
- Risk: READ
- Side effects: Displays approved package release URL; no network request
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update apply

Explain pinned installation

- Syntax: `gk update apply`
- Example: `gk update apply`
- Risk: READ
- Side effects: Package installation required; returns attention without mutation
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update self

Preview and approve this edition update

- Syntax: `gk update self [check]`
- Example: `gk update self`
- Risk: NETWORK,WRITE
- Side effects: Interactive preview and YES consent; redirected input checks only; official release metadata digest trust
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update self install

Install a verified edition package

- Syntax: `gk update self install --package ZIP --sha256 HASH [--apply]`
- Example: `gk update self install --package PACKAGE.zip --sha256 TRUSTED_SHA256`
- Risk: WRITE
- Side effects: Preview unless --apply; verifies hash and retains previous release; refuses package-manager ownership
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update self history

Show package update history

- Syntax: `gk update self history`
- Example: `gk update self history`
- Risk: READ
- Side effects: Reads edition-local version history
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update self rollback

Restore retained verified release

- Syntax: `gk update self rollback [--apply]`
- Example: `gk update self rollback`
- Risk: WRITE
- Side effects: Preview unless --apply; verifies retained payload
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update tools

Inspect developer tools

- Syntax: `gk update tools [--scan] [--json] [--select ID,ID --apply]`
- Example: `gk update tools`
- Risk: READ,NETWORK,WRITE
- Side effects: Default inventory; --scan contacts package sources; --apply previews selected pinned same-major updates and requires interactive UPDATE confirmation. Active tools deferred.
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update tools --scan --apply

Select and preview tool updates

- Syntax: `gk update tools --scan --apply`
- Example: `gk update tools --scan --apply`
- Risk: NETWORK,WRITE
- Side effects: Interactive selection and one confirmation; nothing automatic
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk update packages

Inspect system packages (apt, snap, flatpak)

- Syntax: `gk update packages [--json]`
- Example: `gk update packages`
- Risk: READ
- Side effects: Reads local apt/dpkg, snap and flatpak state; never refreshes, installs or upgrades
- Compatibility: Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tempfiles

Inspect temporary files

- Syntax: `gk tempfiles [--details]`
- Example: `gk tempfiles`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tempfiles clean

Clean old temporary files

- Syntax: `gk tempfiles clean [--dry-run] [--older-than 7d] [--system]`
- Example: `gk tempfiles clean --dry-run`
- Risk: DESTRUCTIVE
- Side effects: Deletes eligible files only after interactive DELETE confirmation; preview first
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal

Terminal adapter status

- Syntax: `gk terminal [status|list|doctor]`
- Example: `gk terminal`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal open

Open a shell or explicit agent

- Syntax: `gk terminal open [PROJECT] [--codex|--claude]`
- Example: `gk terminal open`
- Risk: WRITE
- Side effects: Opens a new terminal; agents only when explicitly requested; working directory from current directory or local project profile
- Compatibility: Windows; Linux GNOME Terminal
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal workspace

Open a configured workspace

- Syntax: `gk terminal workspace NAME`
- Example: `gk terminal workspace demo`
- Risk: WRITE
- Side effects: New window with named profile tabs; configuration must define NAME
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal open --codex

Explicitly launch Codex in a terminal

- Syntax: `gk terminal open [PROJECT] --codex`
- Example: `gk terminal open --codex`
- Risk: WRITE
- Side effects: Starts an installed AI agent using its existing permissions
- Compatibility: Windows/Linux [VERIFY]
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal open --claude

Explicitly launch Claude in a terminal

- Syntax: `gk terminal open [PROJECT] --claude`
- Example: `gk terminal open --claude`
- Risk: WRITE
- Side effects: Starts an installed AI agent using its existing permissions
- Compatibility: Windows/Linux [VERIFY]
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal list

List configured project profiles

- Syntax: `gk terminal list`
- Example: `gk terminal list`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal setup

Preview or apply owned terminal settings

- Syntax: `gk terminal setup --dry-run|--apply`
- Example: `gk terminal setup --dry-run`
- Risk: WRITE
- Side effects: Preserves unrelated JSONC settings; backs up before apply
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal backup

Back up terminal settings

- Syntax: `gk terminal backup`
- Example: `gk terminal backup`
- Risk: WRITE
- Side effects: Creates a local settings backup, not AI session recovery
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk terminal restore

Preview or restore terminal settings

- Syntax: `gk terminal restore --dry-run|--apply [BACKUP.json]`
- Example: `gk terminal restore --dry-run`
- Risk: WRITE
- Side effects: Preview first; preserves a pre-restore backup
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github repos

Inspect GitHub repos

- Syntax: `gk github repos [--repo OWNER/REPO] [--json]`
- Example: `gk github repos`
- Risk: NETWORK
- Side effects: Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github pr

Inspect GitHub pr

- Syntax: `gk github pr [--repo OWNER/REPO] [--json]`
- Example: `gk github pr`
- Risk: NETWORK
- Side effects: Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github ci

Inspect GitHub ci

- Syntax: `gk github ci [--repo OWNER/REPO] [--json]`
- Example: `gk github ci`
- Risk: NETWORK
- Side effects: Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github audit

Inspect GitHub audit

- Syntax: `gk github audit [--repo OWNER/REPO] [--json]`
- Example: `gk github audit`
- Risk: NETWORK
- Side effects: Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github doctor

Inspect GitHub doctor

- Syntax: `gk github doctor [--repo OWNER/REPO] [--json]`
- Example: `gk github doctor`
- Risk: NETWORK
- Side effects: Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk usage sessions

Read local numeric token usage

- Syntax: `gk usage sessions|today|week|month|models [--provider all|codex|claude] [--root PATH] [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--json|--csv]`
- Example: `gk usage sessions`
- Risk: READ
- Side effects: All supported providers by default; computes deltas before date filtering; numeric projection only; caches sanitized report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk usage doctor

Check usage source availability

- Syntax: `gk usage doctor [--provider all|codex|claude] [--root PATH]`
- Example: `gk usage doctor`
- Risk: READ
- Side effects: Checks presence only; does not read session content
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk ai benchmark

Benchmark local Ollama

- Syntax: `gk ai benchmark [--dry-run] [--runs 1..5] [--model NAME]`
- Example: `gk ai benchmark --dry-run`
- Risk: NETWORK,WRITE
- Side effects: Uses fixed synthetic prompts with local Ollama; writes benchmark report; no model downloads
- Compatibility: Windows/Linux [VERIFY]
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk ollama status

Inspect optional Ollama

- Syntax: `gk ollama status`
- Example: `gk ollama status`
- Risk: READ
- Side effects: Queries local Ollama server
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk codex

Explicitly launch Codex

- Syntax: `gk codex [doctor] [--inherit-env NAME,NAME] [--inherit-prefix PREFIX]`
- Example: `gk codex doctor`
- Risk: WRITE
- Side effects: Explicit agent launch; no permission bypass; forwarded environment may be sensitive
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk backup

Verified backup or transfer

- Syntax: `gk backup [-Source PATH] [-DestinationRoot PATH] [-FolderName NAME] [-Mode Copy|Move] [-DryRun]`
- Example: `gk backup -DryRun`
- Risk: WRITE,DESTRUCTIVE
- Side effects: Interactive SHA-256 copy by default; Move requires separate consent before deleting source files; destination may be network storage
- Compatibility: Windows/Linux [VERIFY]
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk language

Select interface language

- Syntax: `gk language [en|he]`
- Example: `gk language he`
- Risk: WRITE
- Side effects: Writes only local language preference; GK_LANGUAGE overrides it
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk docs

Locate offline manual

- Syntax: `gk docs`
- Example: `gk docs`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk help

Contextual command help

- Syntax: `gk help [COMMAND]`
- Example: `gk help`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk examples

Show command examples

- Syntax: `gk examples`
- Example: `gk examples`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tutorial

First-use walkthrough

- Syntax: `gk tutorial`
- Example: `gk tutorial`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk features

Browse available capabilities

- Syntax: `gk features`
- Example: `gk features`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk whatsnew

Read release changes

- Syntax: `gk whatsnew`
- Example: `gk whatsnew`
- Risk: READ
- Side effects: Read-only; no retained report
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk menu

Numbered interactive navigation

- Syntax: `gk menu`
- Example: `gk menu`
- Risk: READ
- Side effects: Interactive terminal only; redirected calls show help and never wait
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools list

Discover optional CLI tools

- Syntax: `gk tools list [--missing] [--json]`
- Example: `gk tools list`
- Risk: READ
- Side effects: Reads curated metadata and PATH; no executable probing
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools search

Search by tool, capability or goal

- Syntax: `gk tools search QUERY [--json]`
- Example: `gk tools search search`
- Risk: READ
- Side effects: Local search only
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools details

Learn tool purpose, examples and alternatives

- Syntax: `gk tools details ID`
- Example: `gk tools details ripgrep`
- Risk: READ
- Side effects: Local metadata and presence
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools toolkit

Browse a curated toolkit

- Syntax: `gk tools toolkit NAME [--missing]`
- Example: `gk tools toolkit cli-beginner --missing`
- Risk: READ
- Side effects: Local toolkit and presence
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools toolkits

List curated toolkits

- Syntax: `gk tools toolkits`
- Example: `gk tools toolkits`
- Risk: READ
- Side effects: Local metadata
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools favorite

Save a local favorite

- Syntax: `gk tools favorite ID [--remove]`
- Example: `gk tools favorite ripgrep`
- Risk: WRITE
- Side effects: Writes edition-local favorites only
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools favorites

Browse favorites

- Syntax: `gk tools favorites`
- Example: `gk tools favorites`
- Risk: READ
- Side effects: Local preference read
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools find

Find a GK command by purpose

- Syntax: `gk tools find QUERY`
- Example: `gk tools find backup`
- Risk: READ
- Side effects: Searches the shared command registry
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools category

Browse tools by category

- Syntax: `gk tools category CATEGORY [--json]`
- Example: `gk tools category security`
- Risk: READ
- Side effects: Local catalog search
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools docs

Read or open official documentation

- Syntax: `gk tools docs ID [--open]`
- Example: `gk tools docs ripgrep`
- Risk: READ,NETWORK
- Side effects: Prints verified HTTPS URL; browser opens only with --open
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools launch

Launch an allowlisted installed native tool

- Syntax: `gk tools launch ID`
- Example: `gk tools details fzf`
- Risk: WRITE
- Side effects: Fixed adapters only; no arbitrary arguments or credential environment forwarding; tool may read its own configuration
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools doctor

Diagnose tool availability and method

- Syntax: `gk tools doctor ID`
- Example: `gk tools doctor terminal`
- Risk: READ
- Side effects: Explicit probes of known optional tools; no installation
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools install

Preview or explicitly install selected optional tools

- Syntax: `gk tools install --select ID[,ID] | --toolkit NAME [--apply]`
- Example: `gk tools install --select terminal`
- Risk: NETWORK,WRITE
- Side effects: Only reviewed user-scope Windows Terminal MSIX; dependencies must exist; one interactive INSTALL consent; other tools instructions-only
- Compatibility: Windows
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk tools update

Use the existing selected Updates Center

- Syntax: `gk tools update [--scan] [--select ID[,ID] --apply] [--json]`
- Example: `gk tools update`
- Risk: NETWORK,WRITE
- Side effects: Shared update implementation; confirmation and version verification
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk discover

Alias for the Tool Center

- Syntax: `gk discover [list|search|details|category|toolkit] [OPTIONS]`
- Example: `gk discover search git`
- Risk: READ
- Side effects: Same implementation as tools
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk trust

Review source evidence and advisory blocks

- Syntax: `gk trust [ID [--version VERSION]]`
- Example: `gk trust trivy --version 0.69.4`
- Risk: READ
- Side effects: Local metadata; not malware-free certification; no binary execution
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk reports capture

Capture a reusable snapshot

- Syntax: `gk reports capture [--modules system,updates,github,usage,backup,tools] [--privacy PRIVATE|SANITIZED|AGGREGATE] [--repo OWNER/REPO] [--receipt FILE] [--save]`
- Example: `gk reports capture --modules system --save`
- Risk: READ,WRITE,NETWORK
- Side effects: Only requested modules; GitHub uses explicit GET; local usage reads numeric projection; --save writes JSON/HTML/Markdown
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk reports save

Save the last captured menu report without rescanning

- Syntax: `gk reports save`
- Example: `gk reports save`
- Risk: WRITE
- Side effects: Saves cached context from this process; a fresh process must capture first
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk reports history

Browse saved snapshots

- Syntax: `gk reports history`
- Example: `gk reports history`
- Risk: READ
- Side effects: Edition-local history
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk reports compare

Compare compatible saved snapshots

- Syntax: `gk reports compare BEFORE.json AFTER.json`
- Example: `gk reports history`
- Risk: READ
- Side effects: No rescan or network; same schema/modules/privacy required
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk reports import

Import an explicit snapshot file

- Syntax: `gk reports import FILE.json`
- Example: `gk reports history`
- Risk: WRITE
- Side effects: Validates version/size and projects allowlisted fields; no automatic upload
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github portfolio

Read-only GitHub portfolio

- Syntax: `gk github portfolio [--repo OWNER/REPO] [--limit 1..100] [--json]`
- Example: `gk github portfolio --limit 5`
- Risk: NETWORK
- Side effects: Paginated authenticated GET; bounded coverage; no modifications
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

## gk github branches

Read-only GitHub branches

- Syntax: `gk github branches [--repo OWNER/REPO] [--limit 1..100] [--json]`
- Example: `gk github branches --limit 5`
- Risk: NETWORK
- Side effects: Paginated authenticated GET; bounded coverage; no modifications
- Compatibility: Windows/Linux
- Exit codes: 0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)

