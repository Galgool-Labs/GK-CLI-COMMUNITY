# Troubleshooting

- `gk` missing: open a new terminal; inspect `Get-Command gk -All` and installer output. Do not overwrite an unknown launcher.
- Installer refuses ownership/integrity: preserve the existing file; inspect its owner and restore the matching managed backup. Do not bypass validation.
- WinGet 0x8A150006 / -1978335226: ShellExecute failed. Underlying installer cause is UNKNOWN; inspect WinGet logs and vendor guidance. No policy bypass or automatic elevation.
- Update command succeeds without version change: UNKNOWN, not OK. Rescan in a fresh shell; verify executable resolution.
- gh UNKNOWN: run `gh auth status` yourself; check repository permission, API rate limit and connectivity. Never paste tokens into bug reports.
- Usage UNKNOWN: source absent, unsupported schema, malformed line or reset. Check provider/source version; do not upload raw logs. Use a synthetic numeric reproduction.
- Terminal unavailable: `gk terminal doctor`; install/configure terminal software separately. Linux grouped layouts are not implemented.
- Hebrew order looks wrong: host RTL support varies; use `gk language en` as fallback. No invisible direction controls are injected into commands.
- Bare `gk` prints help: stdin/output is redirected or host is non-interactive; this intentionally avoids blocking automation.
