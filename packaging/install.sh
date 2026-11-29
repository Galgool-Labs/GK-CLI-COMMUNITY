#!/bin/sh
set -eu
if ! command -v pwsh >/dev/null 2>&1; then
  printf '%s\n' 'PowerShell 7 is required. Official instructions: https://learn.microsoft.com/powershell/scripting/install/install-ubuntu' >&2
  exit 2
fi
package_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec pwsh -NoProfile -File "$package_dir/INSTALL.ps1" -MakeExecutable "$@"
