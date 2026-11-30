# Update policy 

0.4.0-beta.8 is a pre-1.0 Windows/Ubuntu beta, not a stability promise. Each published
version must identify immutable source and asset hashes. Changed artifact bytes
require a new prerelease version; never replace an existing published ZIP silently.

Canonical distribution channel: https://github.com/Galgool-Labs/GK-CLI-COMMUNITY/releases . No account is required to download published public assets. The Community update command displays package instructions; it does not check online or download software.
Even after publication, update using the explicit checksum-verified package workflow
in INSTALLATION.md. There is no background checker or self-installing updater.

Keep the previous release directory and its managed launcher backup before replacing
it. User settings survive installation and uninstall. Rollback reuses the previous
Community installer and the same selected command name. Unknown ownership is refused.

External tool inventory invokes installed programs; package managers may maintain
caches/logs or refresh configured sources. Explicit scans can contact registries.
Selected supported same-major npm/WinGet updates require confirmation and version
verification. Active processes, runtime/channel changes and ambiguous ownership defer.
No blanket upgrades, process termination, policy bypass or forced migration.

Best-effort beta support only. Announce removals in a prior supported release where
practical; urgent security fixes may need a shorter migration window. Native Ubuntu
and long-term servicing are not promised for this Windows beta.
