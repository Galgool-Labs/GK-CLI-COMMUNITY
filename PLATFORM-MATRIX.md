# Platform support

0.4.0-beta.6 targets Windows and Ubuntu 22.04 x64 as supported beta platforms, subject to exact-candidate CI and package verification. Other Linux distributions and macOS remain [VERIFY]. Fixtures run on a native OS are not clean-machine acceptance.

| Capability | Windows | Ubuntu/Linux |
|---|---|---|
| PowerShell entry point, menu/help, config, JSON | Native tests | Native (Ubuntu 22.04) |
| Managed installer/rollback, Unicode paths | Fixture tested | Native + fixtures: packaged INSTALL.ps1, validated launcher, automatic restore on failure |
| Memory/process diagnostics | Native/fixtures | Native: /proc/meminfo; module inventory needs root and is not read |
| Temp-file inspect/clean | Native/fixtures | N/A (Windows temp roots) |
| Disk diagnostics | Native | Native: root filesystem; other mounts not listed |
| Named/color workspace tabs | Windows Terminal adapter; prior launch, visual [VERIFY] | Grouped workspace N/A |
| Basic terminal open | Existing adapter | GNOME Terminal: native launch verified |
| Terminal owned-fragment backup/restore | Fixtures | N/A |
| Tool catalog versions | File metadata | apt/snap package database; others UNKNOWN |
| npm inventory/selected updates | Fixtures + read-only native inventory | Inventory native; selected npm updates fixture-only |
| System package inventory (apt/dpkg, snap, flatpak) | N/A | Native, read-only; never refreshes, installs or upgrades |
| WinGet selected updates | Planning only; no live upgrades | N/A |
| APT/pip/pipx/uv updates | Deferred | Deferred: inventory only |
| gh inspection | Read-only native check + fixtures | Missing-gh handling native; authenticated use [VERIFY] |
| Codex/Claude numeric usage | Synthetic fixtures | Claude native (read-only); Codex missing-source native |
| Local AI benchmark | Native | Dry run and hardware detection native; full run [VERIFY] (needs an installed model) |
| Other AI usage providers | Unsupported | Unsupported |
| Hebrew menus | All catalog entries translated; visual RTL [VERIFY] | Same; visual RTL [VERIFY] |

PowerShell 7 is the only runtime requirement on both platforms. The only installation adapter is
Windows Terminal/WinGet/user-scope; other platforms offer official instructions. GitHub needs optional
gh/auth/network. Usage needs supported local files, not installed AI binaries. Missing providers remain
UNKNOWN. Native Windows acceptance verified memory/process helpers, independent OS disk totals,
Appx compatibility, process guards and sanitized report files. Baseline and candidate regression
suites passed on the development host. The isolated terminal workspace launch was requested,
but the desktop observation tool did not expose that window; colors and visual RTL remain [VERIFY].
Machine labels are deterministic pseudonyms, not anonymity guarantees. No active installations
or third-party tools were upgraded during acceptance. Final candidate CI results are in the release receipt.
