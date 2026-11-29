# Beta.7 distribution candidate

PowerShell 7 remains a separate prerequisite. No installer downloads it, elevates,
changes execution policy or installs optional CLI tools. Packages are unsigned.
Use the official Microsoft installation instructions linked by each entry point.

## Standalone Windows and Ubuntu

Verify the ZIP SHA-256 against the separately approved release checksum, extract
into a new directory, then run `pwsh -NoProfile -File ./INSTALL.ps1` on Windows.
Use `-CommandName gkc` beside Private `gk`. On Ubuntu run `sh ./install.sh`;
open a new shell with `$HOME/.local/bin` on PATH. No Git/account is required.

The user-level Windows EXE defaults to `gkc`, avoiding Private `gk`. Double-click
it after checking its hash. Silent installation: `Setup.exe /S`. Optional
`/CommandName=gk` selects an unowned public alias. `/D=ABSOLUTE_PATH` must be last.
It retains previous releases and settings. Uninstall through its owned
`Uninstall.exe`; retained releases and user settings are deliberately preserved.

## Explicit self-update

Run `gkc update self` (or Private `gk update self`) in a terminal. It selects
the newest same-edition, same-channel release from the official configured GitHub
repository, pins its version and SHA-256 asset digest, previews the exact URL and
asks for `YES` before downloading. No version, ZIP or checksum lookup is needed.
Redirected/non-interactive calls check only. A missing metadata digest fails closed;
manual checksum mode remains available below. Downgrades and channel switches are
refused; rollback is a separate explicit action. The downloaded package and installed
edition/version/source are validated before success is recorded.

Trust rests on the official GitHub release channel and HTTPS. Its metadata digest
is not independent cryptographic publisher authentication. Release queries inspect
the latest 30 releases. No credentials are embedded; Private downloads use existing
authenticated `gh`. Do not change packaged distribution configuration to an untrusted
repository.

`gkc update self check` checks the matching edition/channel without installing.
Private online checks need optional authenticated `gh`; offline packages do not.

```text
gkc update self install --package PACKAGE.zip --sha256 TRUSTED_SHA256
gkc update self install --package PACKAGE.zip --sha256 TRUSTED_SHA256 --apply
gkc update self history
gkc update self rollback --apply
```

The first command previews; the second explicitly installs. Use `gk` for Private.
Manual checksums must come from a source you explicitly trust.
Rollback verifies retained payload files. Do not delete retained releases until
the replacement is accepted. Package-manager-owned installations refuse these
mutations: use their manager. Do not mix standalone and package-manager updates.

## DEB and WinGet candidates

The DEB owns `/usr/share/gk-cli-community` and `/usr/bin/gkc`; it does not own
Private `gk` or user settings. PowerShell must already be installed from Microsoft.
An administrator can review `dpkg-deb --info PACKAGE.deb`, then explicitly run
`sudo apt install ./PACKAGE.deb`. Uninstall: `sudo apt remove gk-cli-community`.
Rollback: explicitly install the retained older DEB with APT's downgrade consent.
No automatic repository/key configuration or PPA upload is performed.

Generated WinGet manifests target the Community EXE and mark ownership `winget`.
Validate using `winget validate --manifest DIRECTORY`. Submission requires owner
approval and publicly available immutable assets. Validation is not acceptance.
The PowerShell package dependency is declared; WinGet may offer prerequisite
installation only during an owner-selected package-manager operation.

## Build and submission preparation

Build the clean Community standalone ZIP with `tools/build-community-release.ps1`.
Then run `python tools/build-packages.py --package BUILD/package --payload
BUILD/payload --output NEW_OUTPUT --nsis makensis --source-package` on the reviewed
Linux builder. NSIS and dpkg-dev are build-only prerequisites; never bundled.
The source package is unsigned. Launchpad requires an owner-approved account/PPA,
signing key and source upload. Confirm PowerShell availability for target users.
No signing key is accessed by these scripts. External submissions and release
publication are separate approval gates.

Native tests, isolated fixtures and unperformed clean-machine acceptance are
reported separately in the release evidence. Other distributions/macOS remain
unverified. No package-repository acceptance or signing is claimed.
