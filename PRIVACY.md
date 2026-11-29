# Privacy

Local features require no account and implement no telemetry. No automatic upload, sync or update exists. Navigation/help never contact AI services.

| Data flow | Destination / retention |
|---|---|
| Configuration, language | Local user config; retained until user removes it |
| Diagnostics | Console only; may display machine paths/process names; user controls redirection |
| Usage | Explicitly reads local JSONL into transient memory; exports numeric counts, dates, restricted model labels and pseudonymous session hashes only; no raw lines/content retained |
| GitHub inspection | Existing gh authentication; GET requests to GitHub; repository metadata appears locally; gh may maintain its own configuration/cache |
| Tool inventory/scan | Invokes installed executables/package managers; managers may refresh configured sources and write caches/logs even during inventory. --scan explicitly requests available versions from npm/WinGet sources |
| Updates | Explicit confirmed batch; selected manager downloads software from its configured source |
| Backup | User-selected source/destination; paths and hashes in local destination receipt; remote destination only if user selects it |
| Terminal settings | GK-owned fragment and pre-change local backups; never conversation contents |
| AI launch / benchmark | Explicit third-party agent launch or local Ollama synthetic benchmark; those programs' independent behavior is outside GK's privacy guarantee |

Do not share reports without checking private repository names, paths and installed software. Session hashes are pseudonyms, not guaranteed anonymization. Numeric exports can still reveal activity patterns. Exporting/sharing them is optional. No cross-machine usage aggregation is implemented.

Benchmark files use a deterministic truncated SHA-256 machine-name pseudonym by default, or an explicitly configured local label. This is not a random anonymous identifier: known hostnames can be guessed and repeated labels correlated. Local diagnostic console output may still display the actual machine name. Review benchmark files before sharing.

Raw session JSON is read transiently only because provider usage is embedded in it; it is not collected into a separate store. Malformed/unsupported usage produces UNKNOWN. Default local source retention remains controlled by the provider and user. Delete optional exports/backups yourself according to your own retention policy.

Publisher: Gal Kricheli, using the Galgool Labs publishing brand. Privacy contact: krichelilawfirm@gmail.com. Voluntary support emails and issue submissions are processed to respond and maintain the project by the selected email/GitHub service; minimize identifying data. There is no automatic upload of local reports. No compliance certification is claimed. Contact the publisher about deletion of voluntary submissions; third-party retention and legal obligations may apply. Any future telemetry requires separate transparent opt-in review.

Beta 2: catalog detection reads PATH/file-version metadata; explicit doctor can run existing version probes. Installation preview queries the configured official WinGet source and exact package metadata. Confirmed installation contacts Microsoft/GitHub package sources. No installation runs automatically. Explicit docs --open opens an upstream page in the default browser. Fixed launches remove inherited credential environment variables, but are not sandboxed and may read their own configuration.

Snapshots persist only when Save is requested, in edition-isolated state/reports. HTML uses escaped text, no scripts or remote resources. SANITIZED pseudonyms and numeric activity can still be identifying. PRIVATE may retain repository names. Manual aggregate import uses an explicit numeric-key allowlist. Retention is user-controlled; no automatic uploads. Usage reads local JSONL to project counters in memory; it does not copy or export prompts/responses. Explicit GitHub portfolio inspection makes bounded authenticated GET requests and records coverage limits. Third-party tools have independent privacy practices.
