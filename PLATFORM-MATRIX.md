# Platform support

| Capability | Windows | Ubuntu/Linux |
|---|---|---|
| PowerShell entry point, menu/help, config, JSON | Native tests | Logic tested; native [VERIFY] |
| Managed installer/rollback, Unicode paths | Fixture tested | Installer exists; native [VERIFY] |
| Memory/process/temp diagnostics | Native/fixtures | N/A |
| Disk diagnostics | Native | [VERIFY] |
| Named/color workspace tabs | Windows Terminal adapter; prior launch, visual [VERIFY] | Grouped workspace N/A |
| Basic terminal open | Existing adapter | GNOME interface; native [VERIFY] |
| Terminal owned-fragment backup/restore | Fixtures | N/A |
| npm inventory/selected updates | Fixtures + read-only native inventory | Interface exists; native [VERIFY] |
| WinGet selected updates | Planning only; no live upgrades | N/A |
| APT/pip/pipx/uv updates | Deferred | Deferred: ownership/channel policy needs native evidence |
| gh inspection | Read-only native check + fixtures | gh interface; native [VERIFY] |
| Codex/Claude numeric usage | Synthetic fixtures | Same parser; native [VERIFY] |
| Other AI usage providers | Unsupported | Unsupported |
| Full Hebrew/RTL docs | Menus/quickstart draft; visual [VERIFY] | [VERIFY] |

Beta 2 catalog/search/reports use PowerShell 7. Windows fixtures and read-only Terminal detection are exercised; native Linux remains VERIFY. The only installation adapter is Windows Terminal/WinGet/user-scope; other platforms offer official instructions. GitHub needs optional gh/auth/network. Usage needs supported local files, not installed AI binaries. Missing providers remain UNKNOWN.
