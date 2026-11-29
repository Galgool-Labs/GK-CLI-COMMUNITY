# Tool Center and snapshots — beta 2

All tools are optional. The 40-entry catalog records upstream evidence and review dates, not a security certification. Repository availability does not guarantee ongoing maintenance. Use direct commands below or the ten numbered menu groups. Type `/` to search, `f` for favorites and use contextual Save Report after a report-producing action. Menus and commands share implementations.

```powershell
gk tools search "git"
gk tools category ai
gk tools toolkits
gk tools toolkit cli-beginner
gk tools details terminal
gk tools doctor terminal
gk tools install --select terminal
gk tools install --select terminal --apply
gk tools update --select gh
gk trust terminal
gk reports capture --modules system,updates,tools --save
gk reports history
gk reports compare BEFORE.json AFTER.json
gk usage sessions --provider all --from 2026-01-01 --to 2026-01-31 --json
gk github portfolio --limit 20 --json
gk github branches --repo OWNER/REPO --limit 20 --json
```

Replace `gk` with `gkc` for a side-by-side Community installation. Run `gk help tools` and `gk help reports` for the command reference. JSON is available for tool inventory, usage, GitHub and snapshot capture. No interactive menu is entered when input/output is redirected.

## Installation scope

Only Microsoft Windows Terminal 1.25.3131.0 has a reviewed installation plan in this beta. All other catalog entries provide official instructions. Planning verifies the official WinGet source, exact package identity, Microsoft publisher, MIT license, version, MSIX URL and SHA-256. Windows build 19041 or newer and an already installed Microsoft.UI.Xaml.2.8 prerequisite are required. Existing installations are not migrated. Plans fail closed when evidence is unavailable or changes.

`--apply` previews the selected batch, requires an interactive `INSTALL` confirmation, rechecks every plan, defers active Terminal processes, and verifies the resulting version. There is no elevation, policy bypass, forced installation, blanket upgrade or dependency download. Package-manager agreements are not silently accepted. Failure can require following official instructions. Installation tests use mocks; no third-party installation was performed during development.

Updates reuse the selected-update engine and its separate confirmation. Local inventory does not claim an online available-version scan. Tools launch is limited to installed fzf, Lazygit, Yazi and help-only ripgrep/fd/bat. No arbitrary catalog command or arguments are executed. Launches remove inherited credential variables but tools can access their own local configuration; this is not a sandbox.

## Reports and privacy

Capture produces versioned JSON. `--save` renders the same capture as JSON, escaped self-contained HTML and Markdown in the edition's state/reports directory. Save Report in the menu uses the current in-memory capture without rescanning. A separate process cannot recover an unsaved previous capture. History lists saved snapshots; compare requires matching schema, module set and privacy profile. Files have unique names and remain until manually removed. Export means manually copying selected report files; nothing is uploaded.

PRIVATE may contain repository names. SANITIZED uses repository pseudonyms; pseudonyms and numeric activity are not guaranteed anonymous. AGGREGATE omits session/repository detail. Paths, credentials and raw conversation records are excluded by field projection. Manual `reports import FILE.json` accepts only whitelisted numeric aggregate fields; imported claims remain UNKNOWN. Review files before sharing. HTML has no scripts or remote assets.

Available modules: system, updates (local inventory), tools, GitHub (explicit authenticated GET requests), usage (local numeric projection) and backup (an explicitly supplied receipt, not fresh verification). Missing data is null/UNKNOWN. Before/after selected-update observations are available through contextual Save Report. Snapshot comparisons are observations, not causal analysis.

## Honest coverage

Usage defaults to both Codex and Claude. Normal non-usage events are skipped separately from malformed JSON. Cumulative counters are differenced before UTC date filtering; copied session/message events are deduplicated. First checkpoints and resets can leave incomplete attribution. Codex cache/reasoning counters are subsets, not extra tokens. Display aliases such as `codex session 1` are local to that report. Project attribution, custom persistent aliases, prices, actual charges and subscription quotas remain UNKNOWN/deferred. Other providers and ccusage are discovery-only; no remote package is executed.

GitHub portfolio reports are capped and disclose omitted/failed repositories. Branch inactivity means tip inactivity, not branch age or safe deletion. Conflict/draft/check observations do not prove every branch protection requirement. Security access and backup evidence remain UNKNOWN when unavailable.

Gemini's current upstream access restrictions are described in its catalog entry. Trivy CLI 0.69.4 is blocked using its official advisory; this does not imply other versions are certified safe. Optional fzf/Gum enhancements are catalog-only; numbered navigation needs neither.

Windows is the exercised platform. Native Ubuntu, visual RTL, clean physical machines and additional language quickstarts remain VERIFY/deferred. No new dependencies are bundled.
