# 0.4.0-beta.8 — candidate, not published

Distribution-only changes: reusable packaging, explicit standalone update/rollback, package-manager ownership guards, optional Windows EXE and Debian packaging. PowerShell 7 remains separate. No third-party tool installation, security-policy bypass or telemetry. See [DISTRIBUTION.md](DISTRIBUTION.md). Package/CI evidence is recorded separately; no clean-machine or PPA/WinGet acceptance claim.

Interactive update self now selects a same-edition/channel release, previews its pinned GitHub asset digest and requires YES before installation. Manual checksums, retained rollback and package-manager ownership remain supported. GitHub metadata is not independent publisher authentication.

Hotfix: normalize the actual GitHub HTTP array response before release filtering. Real online discovery and beta.7 migration are release gates. Published beta.7 bytes remain unchanged.
