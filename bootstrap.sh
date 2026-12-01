#!/bin/sh
set -eu
if ! command -v pwsh >/dev/null 2>&1; then
  printf '%s\n' 'PowerShell 7 is required: https://learn.microsoft.com/powershell/scripting/install/install-ubuntu' >&2
  exit 2
fi
if ! command -v curl >/dev/null 2>&1 || ! command -v sha256sum >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
  printf '%s\n' 'curl, sha256sum and unzip are required; no dependencies were installed.' >&2
  exit 2
fi
version='0.4.0-beta.8'
expected='4897b3bf038f420879f4b64059068028fe6a52c1502f50e8022eb8c5cf7da8b4'
url="https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases/download/v$version/GK-CLI-Community-Standalone-$version.zip"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT HUP INT TERM
printf '%s\n' "Community $version | standalone | command gkc" "Source: $url" "SHA256: $expected"
curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
  "$url" -o "$stage/package.zip"
printf '%s  %s\n' "$expected" "$stage/package.zip" | sha256sum --check --status
unzip -q "$stage/package.zip" -d "$stage/package"
pwsh -NoProfile -File "$stage/package/INSTALL.ps1" -CommandName gkc -MakeExecutable "$@"
