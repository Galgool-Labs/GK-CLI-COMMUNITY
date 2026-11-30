# Windows installation and recovery

This beta supports Windows and Ubuntu 22.04 x64 with PowerShell 7. No Git, GitHub CLI/account, WinGet,
NAS, Claude or Codex is required. Nothing is downloaded by the installer.

1. Obtain `GK-CLI-Community-Standalone-0.4.0-beta.8.zip` and the SHA256SUMS value
   through the trusted release channel. Canonical release channel: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases . Assets become downloadable after publication approval. A USB copy works too.
2. Before executing anything, use PowerShell to compute the ZIP hash:
   `Get-FileHash .\GK-CLI-Community-Standalone-0.4.0-beta.8.zip -Algorithm SHA256`.
   Compare all characters with the separately trusted value. A checksum received
   with a malicious package cannot establish publisher authenticity.
3. Right-click ZIP > Extract All. Open PowerShell in the extracted folder.
4. Run `.\INSTALL.ps1`. For side-by-side use run `.\INSTALL.ps1 -CommandName gkc`.
5. Open a new terminal outside the extracted directory. Run `Get-Command gk`,
   `gk version`, `gk doctor`, then `gk`. Substitute `gkc` if selected.

If PowerShell 7 is missing, the script stops with instructions. Obtain Microsoft's
appropriate x64/ARM64 MSI on a connected computer and transfer it before going
offline: https://learn.microsoft.com/powershell/scripting/install/install-powershell-on-windows .
No automatic installation, elevation, execution-policy bypass or security change
is performed. If organizational policy blocks scripts, contact its administrator.

## Safe install and migration

Preview: `.\INSTALL.ps1 -Preview`. Only `gk` or `gkc` may be selected. The script
checks the shared installer hash, pinned manifest/source and payload hash before
extraction. It refuses traversal, linked roots, modified retained source, foreign
or modified launcher ownership. Existing managed launchers receive a backup.

Default binaries: `$HOME/.local/bin`. Default releases:
`$HOME/.local/share/gk-cli-community/releases/<source-prefix>`.
Community configuration/state are separate from a Private edition regardless of
command spelling. No settings are imported from another edition. PATH entries are
preserved. Use `-BinDirectory`/`-InstallRoot` for deliberate custom locations;
`-PathMode None` avoids user PATH changes. The USB can be removed after installation.

## Explicit updates and rollback

Get the next version's ZIP and trusted checksum, then repeat installation with the
same command name. There is no self-upgrade/download. `gk update` explains release
readiness; `gk update tools` concerns external tools, not GK-CLI itself.

Before updating, record your current launcher manifest's `repository` and `version`:

```powershell
Get-Content "$HOME/.local/bin/gk.install.json"
```

The manifest is local configuration; do not post it publicly. For `gkc` use
`gkc.install.json`. After updating, the old source directory remains available.
To roll back, run that retained release's installer, substituting the recorded values:

```powershell
pwsh -NoProfile -File "<previous-release>/install.ps1" -CommandName gk -ExpectedVersion "<previous-version>"
```

Use only an edition-aware Community installer. For an initial installation, undo it
with the installed release's uninstaller (resolve the source from its manifest):

```powershell
$installed = Get-Content "$HOME/.local/bin/gk.install.json" -Raw | ConvertFrom-Json
pwsh -NoProfile -File (Join-Path $installed.repository 'uninstall.ps1') -CommandName gk
```

Use `gkc` consistently if selected. Uninstall preserves user settings, reports and
PATH. Reinstall the verified ZIP to recover. Unknown ownership is a reason to stop,
not to delete an existing launcher. `Get-Command gk -All` helps diagnose shadowing.

Signed MSI/EXE and package-manager registration are deferred, not prerequisites.
No compiler is needed.

## Ubuntu / Linux (beta)

Natively accepted on Ubuntu 22.04 x64 (see PLATFORM-MATRIX.md). Requires PowerShell 7
only; no Git, gh, account, sudo, NAS or AI tool. Nothing is downloaded by the installer.

1. Install PowerShell 7 from Microsoft: the Ubuntu package
   (https://learn.microsoft.com/powershell/scripting/install/install-ubuntu) or, without sudo,
   the `powershell-<version>-linux-x64.tar.gz` asset from https://github.com/PowerShell/PowerShell/releases
   extracted under `~/.local/opt` and linked as `~/.local/bin/pwsh`. Check its SHA-256 against
   that release's `hashes.sha256`.
2. Verify the GK ZIP before extraction: `sha256sum GK-CLI-Community-Standalone-<version>.zip`
   and compare every character with the trusted SHA256SUMS value. Extract with `unzip`.
3. Preview, then install. `-MakeExecutable` is your explicit consent for the launcher execute bit:
   `pwsh -NoProfile -File INSTALL.ps1 -CommandName gkc -MakeExecutable -Preview`, then without `-Preview`.
4. Open a new terminal: `type -a gkc`, `gkc version`, `gkc doctor`, then `gkc`.

Defaults: launcher `~/.local/bin/<name>`, releases `~/.local/share/gk-cli-community/releases/<source-prefix>`,
configuration `~/.config/gk-cli-community`, state and reports `~/.local/state/gk-cli-community`
(`XDG_CONFIG_HOME`/`XDG_STATE_HOME` are honored). Shell profiles and PATH are never edited; if
`~/.local/bin` is not on PATH, add it in your own shell configuration.

An existing `gk` that GK did not install (for example another tool, or a legacy launcher) is never
replaced; the installer stops instead. Use `-CommandName gkc` for side-by-side use.

The installer stages the launcher, runs `version` through it and only then records ownership. If
anything fails, the previous launcher and manifest are restored exactly (or nothing is left on a first
installation) and the error is shown. Every change keeps a copy in `~/.local/bin/.<name>-backups`.

Rollback: record `~/.local/bin/gkc.install.json` (`repository`, `version`) before updating, then run
`pwsh -NoProfile -File "<previous-release>/install-unix.ps1" -CommandName gkc -MakeExecutable -ExpectedVersion "<previous-version>"`.

Uninstall (settings, reports and PATH preserved):
`pwsh -NoProfile -File "$(pwsh -NoProfile -c '(Get-Content ~/.local/bin/gkc.install.json -Raw|ConvertFrom-Json).repository')/uninstall-unix.ps1" -CommandName gkc`.

Windows-only features (Windows Terminal workspaces and fragments, temporary-file cleanup, WinGet
installation, Codex Windows Terminal launch) report N/A on Linux. System packages are inventoried
read-only (`gkc update packages`); GK never installs or upgrades apt, snap or flatpak packages.
