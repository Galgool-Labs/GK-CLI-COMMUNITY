# Install Community beta.8

PowerShell 7 must already be installed. Official prerequisite instructions:
https://learn.microsoft.com/powershell/scripting/install/installing-powershell
Linux also requires curl, sha256sum and unzip. Windows and Ubuntu 22.04 are the
verification targets. Run as your normal user; no sudo or administrator shell is needed.

These entry points use the official public beta.8 release archive, pin its SHA-256,
and call its existing verified installer. They install the `gkc` command, preserve
Private `gk`, and leave package-manager ownership rules in force. Open a new terminal
after installing; on Linux add `$HOME/.local/bin` to PATH if needed. Run `gkc version`.

## One command

In PowerShell 7:

```powershell
& ([scriptblock]::Create((irm 'https://raw.githubusercontent.com/Galgool-Labs/GK-CLI-COMMUNITY/82a0461bb1d9acaa566759735db1db491c2c887b/bootstrap.ps1')))
```

Linux:

```sh
curl -fsSL --proto '=https' --proto-redir '=https' https://raw.githubusercontent.com/Galgool-Labs/GK-CLI-COMMUNITY/82a0461bb1d9acaa566759735db1db491c2c887b/bootstrap.sh | sh
```

These commands execute code from the pinned official source revision. Review it first
if you do not already trust that source. The package hash inside the script verifies
the package; it is not independent authentication of the bootstrap.

## Download, inspect, verify, run

Use a fresh working directory. PowerShell 7:

```powershell
$url='https://raw.githubusercontent.com/Galgool-Labs/GK-CLI-COMMUNITY/82a0461bb1d9acaa566759735db1db491c2c887b/bootstrap.ps1'
Invoke-WebRequest $url -OutFile ./bootstrap.ps1
Get-Content ./bootstrap.ps1
if ((Get-FileHash ./bootstrap.ps1 -Algorithm SHA256).Hash -cne '0BAB32ADF514547F2C97CDAEA4CD63A61BCE37C16823F9B902936A68649348B5') { throw 'Bootstrap hash mismatch' }
./bootstrap.ps1 -Preview
./bootstrap.ps1
```

Linux:

```sh
curl -fsSL --proto '=https' --proto-redir '=https' https://raw.githubusercontent.com/Galgool-Labs/GK-CLI-COMMUNITY/82a0461bb1d9acaa566759735db1db491c2c887b/bootstrap.sh -o bootstrap.sh
cat bootstrap.sh
printf '%s  %s\n' ae206ae9878c6edd7d6d780b99c078f42675c4b2023638edf070f201eb9a9e67 bootstrap.sh | sha256sum -c - && sh ./bootstrap.sh -Preview
# After reviewing the preview, verify again and install:
printf '%s  %s\n' ae206ae9878c6edd7d6d780b99c078f42675c4b2023638edf070f201eb9a9e67 bootstrap.sh | sha256sum -c - && sh ./bootstrap.sh
```

Retain the expected bootstrap digests from a trusted copy of these instructions.
If organizational script policy blocks execution, stop and use your approved
installation process. Do not bypass the policy or silently elevate.

Published beta.8 package SHA-256:
`4897B3BF038F420879F4B64059068028FE6A52C1502F50E8022EB8C5CF7DA8B4`.
No beta.8 asset was replaced. WinGet submission is separate and remains pending;
these bootstrap commands do not require WinGet catalog acceptance.
