# GK-CLI Community · Galgool Labs

**Your Gateway to the CLI Ecosystem.**

Discover useful CLI tools, learn the next command and handle everyday developer tasks from one lightweight terminal menu. Free, local-first, Apache-2.0. No AI is needed for ordinary navigation.

**0.4.0-beta.8 — Windows and Ubuntu 22.04 x64 beta candidate.** Published by Galgool Labs. Publication is subject to final candidate acceptance and owner approval; this candidate does not announce an already published download.

## Download, install, use

Obtain the standalone ZIP and its separately trusted SHA-256 from [Galgool Labs GitHub Releases](https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases). Verify with `Get-FileHash`, extract, then open PowerShell in the extracted folder:

```powershell
.\INSTALL.ps1 -Preview
.\INSTALL.ps1
# Open a new terminal outside the extracted folder:
gk version
gk doctor
gk
```

PowerShell 7 is required. No Git, GitHub account, GitHub CLI, WinGet, NAS or AI agent is required to install or use local features. USB/file transfer works. Already have a Private `gk`? Use `.\INSTALL.ps1 -CommandName gkc`; installers refuse foreign launcher ownership. See [installation, explicit updates and rollback](INSTALLATION.md).

## First five minutes

Run `gk tools search git`, explore `gk tools toolkits`, read `gk help terminal`, then try `gk terminal status`. Save your first report with `gk reports capture --modules system,tools --save`. The command prints local JSON, HTML and Markdown locations. Review privacy before sharing. Use `gk reports history` to find saved snapshots. No automatic upload occurs.

[English quickstart](QUICKSTART.md) · [עברית](QUICKSTART.he.md) · [Manual](USER-MANUAL.md) · [Command reference](COMMANDS.md) · [Examples](EXAMPLES.md)

## Seven pillars

| Pillar | This release |
|---|---|
| DISCOVER | 40-tool catalog, search, favorites and six curated toolkits |
| LEARN | Purpose, official documentation, contextual help and reviewed examples |
| INSTALL | Guarded planning and consent for the single verified Windows Terminal adapter |
| MANAGE | Selected supported tool updates, terminal tabs and workspaces |
| ANALYZE | System diagnostics, bounded GitHub inspection and partial local AI usage |
| REPORT | Saved offline HTML/JSON/Markdown snapshots, history and compatible comparisons |
| TRUST | Evidence-linked source/license metadata and a reviewed advisory blocklist |

Catalog inclusion does not mean direct installation support or security approval. Other tools provide official instructions. All tools remain optional; no third-party binaries are bundled. See [Tool Center scope](TOOL-CENTER.md).

## Ten menu categories

1. Discover CLI Tools — search, favorites and toolkits.
2. System & Diagnostics — memory, disk, processes and environment checks.
3. Updates & Maintenance — inventory, explicit scans and selected supported updates.
4. Terminal & Workspaces — optional Windows Terminal names, colors, tabs and workspaces.
5. Git & GitHub — read-only repository, PR and CI inspection through optional authenticated gh.
6. AI Tools & Usage — optional tools and partial Codex/Claude numeric usage.
7. Reports & Snapshots — capture once, save, inspect history and compare.
8. Backup & Recovery — explicit destination-based copy/move utilities and receipts.
9. Trust & Security — evidence and limitations, never malware certification.
10. Help & Preferences — offline help, language and configuration.

Numbered navigation needs no extra UI framework. Direct commands remain available for automation; redirected calls do not unexpectedly enter a menu.

## Screenshots

Genuine interactive screenshots are pending owner capture. [Launch kit](LAUNCH-KIT.md) includes exact capture/demo steps. No synthetic illustration is presented as observed product output.

## Privacy, security and limits

No mandatory telemetry or automatic uploads. Explicit package-manager actions, GitHub inspection, documentation opening and third-party launches may contact external services; inventory tools may maintain caches. [Privacy/data flows](PRIVACY.md). Reports persist locally until removed; pseudonyms do not guarantee anonymity.

Usage totals are partial observations, not billing, quota or complete provider accounting. GitHub coverage depends on permissions and scan limits. Backup/move and cleanup commands have real side effects: review destinations and confirmations. Windows and Ubuntu 22.04 x64 are beta targets, subject to final candidate verification. Linux package inventory is read-only; Windows-specific features are unavailable. Full Linux AI benchmarking, authenticated GitHub inspection on Linux, other Linux distributions, macOS, visual RTL and fresh clean-Windows acceptance remain VERIFY. ZIPs are unsigned; trusted checksums detect changes but do not independently establish publisher identity. See [platform evidence](PLATFORM-MATRIX.md).

[Troubleshooting](TROUBLESHOOTING.md) · [Platform matrix](PLATFORM-MATRIX.md) · [Security reporting](SECURITY.md) · [Support](SUPPORT.md) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md)

Copyright 2026 Gal Kricheli. Published under the Galgool Labs brand, not a separate incorporated entity. [Apache-2.0](LICENSE), [NOTICE](NOTICE), [third-party notices](THIRD-PARTY-NOTICES.md), [branding](TRADEMARK.md). Contact: krichelilawfirm@gmail.com.

Repository: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY . Website: https://hummusvibes.com (registered; website deployment pending). GitHub Releases is the canonical download channel.
