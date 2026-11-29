#Requires -Version 7
param([switch]$Community)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
$catalog=@()
function Add([string]$Command,[int]$Group,[string]$Purpose,[string]$Syntax,[string]$Risk='READ',[string]$Platform='Windows/Linux',[string]$Effects='Read-only; no retained report',[string]$Example='', [string]$Menu='', [string]$He=''){
    if(!$Example){$Example=$Command};if(!$Syntax){$Syntax=$Command}
    $script:catalog += [ordered]@{command=$Command;group=$Group;purpose=$Purpose;he=$He;syntax=$Syntax;risk=$Risk;platform=$Platform;effects=$Effects;example=$Example;menu=$(if($Menu){@($Menu.Split(' '))}else{@()});exit='0 success; 1 failure; 2 attention/unknown; 64 usage (legacy tools may vary)'}
}
Add 'doctor' 1 'Check local health' 'doctor' -Menu 'doctor' -He 'בדיקת תקינות מקומית'
Add 'version' 1 'Show installed version' 'version' -Menu 'version' -He 'גרסה מותקנת'
Add 'disk' 1 'Check free disk space' 'disk' -Menu 'disk' -He 'שטח פנוי בדיסק'
Add 'memory' 1 'Inspect physical memory' 'memory [--details]' -Platform 'Windows/Linux' -Effects 'Read-only; Linux reads /proc/meminfo and never reads module inventory (requires root)' -Menu 'memory' -He 'זיכרון המחשב'
Add 'processes' 1 'Show process resource use' 'processes' -Platform 'Windows/Linux' -Menu 'processes' -He 'תהליכים ומשאבים'
Add 'setup machine' 1 'Read-only machine preflight' 'setup machine'
Add 'update' 2 'Check repository release state' 'update [check]' NETWORK Windows 'Contacts configured Git origin; no installation' -Menu 'update' -He 'בדיקת גרסת התוכנה'
Add 'update apply' 2 'Update clean internal main' 'update apply' 'NETWORK,WRITE' Windows 'Explicit fast-forward only; release candidates use pinned reinstall'
Add 'update self' 2 'Preview and approve this edition update' 'update self [check]' 'NETWORK,WRITE' 'Windows/Linux' 'Interactive preview and YES consent; redirected input checks only; official release metadata digest trust' -Menu 'update self' -He 'בדיקת עדכוני מהדורה'
Add 'update self install' 2 'Install a verified edition package' 'update self install --package ZIP --sha256 HASH [--apply]' WRITE 'Windows/Linux' 'Preview unless --apply; verifies hash and retains previous release; refuses package-manager ownership' 'update self install --package PACKAGE.zip --sha256 TRUSTED_SHA256' -He 'התקנת חבילת מהדורה מאומתת'
Add 'update self history' 2 'Show package update history' 'update self history' READ 'Windows/Linux' 'Reads edition-local version history' -Menu 'update self history' -He 'היסטוריית עדכונים'
Add 'update self rollback' 2 'Restore retained verified release' 'update self rollback [--apply]' WRITE 'Windows/Linux' 'Preview unless --apply; verifies retained payload' 'update self rollback' -He 'שחזור גרסה קודמת'
Add 'update tools' 2 'Inspect developer tools' 'update tools [--scan] [--json] [--select ID,ID --apply]' 'READ,NETWORK,WRITE' 'Windows/Linux' 'Default inventory; --scan contacts package sources; --apply previews selected pinned same-major updates and requires interactive UPDATE confirmation. Active tools deferred.' -Menu 'update tools' -He 'כלי פיתוח ועדכונים'
Add 'update tools --scan --apply' 2 'Select and preview tool updates' 'update tools --scan --apply' 'NETWORK,WRITE' 'Windows/Linux' 'Interactive selection and one confirmation; nothing automatic' -Menu 'update tools --scan --apply' -He 'בחירת עדכוני כלים'
Add 'update packages' 2 'Inspect system packages (apt, snap, flatpak)' 'update packages [--json]' READ Linux 'Reads local apt/dpkg, snap and flatpak state; never refreshes, installs or upgrades' -Menu 'update packages' -He 'מלאי חבילות מערכת (apt, snap, flatpak)'
Add 'tempfiles' 2 'Inspect temporary files' 'tempfiles [--details]' READ Windows -Menu 'tempfiles' -He 'בדיקת קבצים זמניים'
Add 'tempfiles clean' 2 'Clean old temporary files' 'tempfiles clean [--dry-run] [--older-than 7d] [--system]' DESTRUCTIVE Windows 'Deletes eligible files only when explicitly requested; preview first' 'tempfiles clean --dry-run'
Add 'terminal' 3 'Terminal adapter status' 'terminal [status|list|doctor]' READ 'Windows/Linux' -Menu 'terminal status' -He 'מצב המסוף'
Add 'terminal open' 3 'Open a shell or explicit agent' 'terminal open [PROJECT] [--codex|--claude]' WRITE 'Windows; Linux GNOME Terminal' 'Opens a new terminal; agents only when explicitly requested; working directory from current directory or local project profile' -Menu 'terminal open' -He 'פתיחת מעטפת חדשה'
Add 'terminal workspace' 3 'Open a configured workspace' 'terminal workspace NAME' WRITE 'Windows' 'New window with named profile tabs; configuration must define NAME' 'terminal workspace demo' 'terminal workspace'
Add 'terminal open --codex' 3 'Explicitly launch Codex in a terminal' 'terminal open [PROJECT] --codex' WRITE 'Windows/Linux [VERIFY]' 'Starts an installed AI agent using its existing permissions' -Menu 'terminal open --codex'
Add 'terminal open --claude' 3 'Explicitly launch Claude in a terminal' 'terminal open [PROJECT] --claude' WRITE 'Windows/Linux [VERIFY]' 'Starts an installed AI agent using its existing permissions' -Menu 'terminal open --claude'
Add 'terminal list' 3 'List configured project profiles' 'terminal list' -Menu 'terminal list' -He 'רשימת פרופילים'
Add 'terminal setup' 3 'Preview or apply owned terminal settings' 'terminal setup --dry-run|--apply' WRITE Windows 'Preserves unrelated JSONC settings; backs up before apply' 'terminal setup --dry-run' 'terminal setup --dry-run' 'תצוגה מקדימה להגדרות מסוף'
Add 'terminal backup' 6 'Back up terminal settings' 'terminal backup' WRITE Windows 'Creates a local settings backup, not AI session recovery' -Menu 'terminal backup' -He 'גיבוי הגדרות מסוף'
Add 'terminal restore' 6 'Preview or restore terminal settings' 'terminal restore --dry-run|--apply [BACKUP.json]' WRITE Windows 'Preview first; preserves a pre-restore backup' 'terminal restore --dry-run' 'terminal restore --dry-run' 'תצוגה מקדימה לשחזור'
foreach($mode in @('repos','pr','ci','audit','doctor')){Add "github $mode" 4 "Inspect GitHub $mode" "github $mode [--repo OWNER/REPO] [--json]" NETWORK 'Windows/Linux' 'Read-only authenticated GitHub requests; reports may include private repository metadata; no retained report' "github $mode" "github $mode"}
Add 'usage sessions' 5 'Read local numeric token usage' 'usage sessions|today|week|month|models [--provider codex|claude] [--root PATH] [--json|--csv]' READ 'Windows/Linux' 'Reads local JSONL, projects numeric counters in memory; no raw log or content export; redirect JSON/CSV explicitly to retain' -Menu 'usage sessions' -He 'שימוש בטוקנים לפי נתונים מקומיים'
Add 'usage doctor' 5 'Check usage source availability' 'usage doctor [--provider codex|claude] [--root PATH]' READ 'Windows/Linux' 'Checks presence only; does not read session content' -Menu 'usage doctor' -He 'בדיקת מקור נתוני שימוש'
Add 'ai benchmark' 5 'Benchmark local Ollama' 'ai benchmark [--dry-run] [--runs 1..5] [--model NAME]' 'NETWORK,WRITE' 'Windows/Linux [VERIFY]' 'Uses fixed synthetic prompts with local Ollama; writes benchmark report; no model downloads' 'ai benchmark --dry-run' 'ai benchmark --dry-run' 'תכנון בדיקת ביצועי AI מקומית'
Add 'ollama status' 5 'Inspect optional Ollama' 'ollama status' READ 'Windows/Linux' 'Queries local Ollama server'
Add 'codex' 5 'Explicitly launch Codex' 'codex [doctor] [--inherit-env NAME,NAME] [--inherit-prefix PREFIX]' WRITE Windows 'Explicit agent launch; no permission bypass; forwarded environment may be sensitive' 'codex doctor'
Add 'backup' 6 'Verified backup or transfer' 'backup [-Source PATH] [-DestinationRoot PATH] [-FolderName NAME] [-Mode Copy|Move] [-DryRun]' 'WRITE,DESTRUCTIVE' 'Windows/Linux [VERIFY]' 'Interactive SHA-256 copy by default; Move requires separate consent before deleting source files; destination may be network storage' 'backup -DryRun' 'backup' 'גיבוי עם בדיקת תקינות'
Add 'language' 7 'Select interface language' 'language [en|he]' WRITE 'Windows/Linux' 'Writes only local language preference; GK_LANGUAGE overrides it' 'language he' 'language' 'בחירת שפה'
Add 'docs' 8 'Locate offline manual' 'docs' -Menu 'docs' -He 'מדריך מקומי'
Add 'help' 8 'Contextual command help' 'help [COMMAND]' -Menu 'help' -He 'עזרה'
Add 'examples' 8 'Show command examples' 'examples' -Menu 'examples' -He 'דוגמאות'
Add 'tutorial' 8 'First-use walkthrough' 'tutorial' -Menu 'tutorial' -He 'הדרכה למתחילים'
Add 'features' 8 'Browse available capabilities' 'features'
Add 'whatsnew' 8 'Read release changes' 'whatsnew' -Menu 'whatsnew' -He 'מה חדש'
Add 'menu' 8 'Numbered interactive navigation' 'menu' READ 'Windows/Linux' 'Interactive terminal only; redirected calls show help and never wait'
# Preserve command implementations; reorganize only their menu groups.
$groups=@{1=2;2=3;3=4;4=5;5=6;6=8;7=10;8=10}
foreach($entry in $catalog){$entry.group=$groups[[int]$entry.group]}
Add 'tools list' 1 'Discover optional CLI tools' 'tools list [--missing] [--json]' READ 'Windows/Linux' 'Reads curated metadata and PATH; no executable probing' -Menu 'tools list'
Add 'tools search' 1 'Search by tool, capability or goal' 'tools search QUERY [--json]' READ 'Windows/Linux' 'Local search only' 'tools search search' 'tools search'
Add 'tools details' 1 'Learn tool purpose, examples and alternatives' 'tools details ID' READ 'Windows/Linux' 'Local metadata and presence' 'tools details ripgrep' 'tools details'
Add 'tools toolkit' 1 'Browse a curated toolkit' 'tools toolkit NAME [--missing]' READ 'Windows/Linux' 'Local toolkit and presence' 'tools toolkit cli-beginner --missing' 'tools toolkit'
Add 'tools toolkits' 1 'List curated toolkits' 'tools toolkits' READ 'Windows/Linux' 'Local metadata' -Menu 'tools toolkits'
Add 'tools favorite' 1 'Save a local favorite' 'tools favorite ID [--remove]' WRITE 'Windows/Linux' 'Writes edition-local favorites only' 'tools favorite ripgrep'
Add 'tools favorites' 1 'Browse favorites' 'tools favorites' READ 'Windows/Linux' 'Local preference read' -Menu 'tools favorites'
Add 'tools find' 1 'Find a GK command by purpose' 'tools find QUERY' READ 'Windows/Linux' 'Searches the shared command registry' 'tools find backup'
Add 'tools category' 1 'Browse tools by category' 'tools category CATEGORY [--json]' READ 'Windows/Linux' 'Local catalog search' 'tools category security'
Add 'tools docs' 1 'Read or open official documentation' 'tools docs ID [--open]' 'READ,NETWORK' 'Windows/Linux' 'Prints verified HTTPS URL; browser opens only with --open' 'tools docs ripgrep'
Add 'tools launch' 1 'Launch an allowlisted installed native tool' 'tools launch ID' WRITE 'Windows/Linux' 'Fixed adapters only; no arbitrary arguments or credential environment forwarding; tool may read its own configuration' 'tools details fzf'
Add 'tools doctor' 3 'Diagnose tool availability and method' 'tools doctor ID' READ 'Windows/Linux' 'Explicit probes of known optional tools; no installation' 'tools doctor terminal' 'tools doctor'
Add 'tools install' 3 'Preview or explicitly install selected optional tools' 'tools install --select ID[,ID] | --toolkit NAME [--apply]' 'NETWORK,WRITE' Windows 'Only reviewed user-scope Windows Terminal MSIX; dependencies must exist; one interactive INSTALL consent; other tools instructions-only' 'tools install --select terminal' 'tools install'
Add 'tools update' 3 'Use the existing selected Updates Center' 'tools update [--scan] [--select ID[,ID] --apply] [--json]' 'NETWORK,WRITE' 'Windows/Linux' 'Shared update implementation; confirmation and version verification' 'tools update' 'tools update'
Add 'discover' 1 'Alias for the Tool Center' 'discover [list|search|details|category|toolkit] [OPTIONS]' READ 'Windows/Linux' 'Same implementation as tools' 'discover search git'
Add 'trust' 9 'Review source evidence and advisory blocks' 'trust [ID [--version VERSION]]' READ 'Windows/Linux' 'Local metadata; not malware-free certification; no binary execution' 'trust trivy --version 0.69.4' 'trust'
Add 'reports capture' 7 'Capture a reusable snapshot' 'reports capture [--modules system,updates,github,usage,backup,tools] [--privacy PRIVATE|SANITIZED|AGGREGATE] [--repo OWNER/REPO] [--receipt FILE] [--save]' 'READ,WRITE,NETWORK' 'Windows/Linux' 'Only requested modules; GitHub uses explicit GET; local usage reads numeric projection; --save writes JSON/HTML/Markdown' 'reports capture --modules system --save' 'reports capture'
Add 'reports save' 7 'Save the last captured menu report without rescanning' 'reports save' WRITE 'Windows/Linux' 'Saves cached context from this process; a fresh process must capture first' -Menu 'reports save'
Add 'reports history' 7 'Browse saved snapshots' 'reports history' READ 'Windows/Linux' 'Edition-local history' -Menu 'reports history'
Add 'reports compare' 7 'Compare compatible saved snapshots' 'reports compare BEFORE.json AFTER.json' READ 'Windows/Linux' 'No rescan or network; same schema/modules/privacy required' 'reports history'
Add 'reports import' 7 'Import an explicit snapshot file' 'reports import FILE.json' WRITE 'Windows/Linux' 'Validates version/size and projects allowlisted fields; no automatic upload' 'reports history'
foreach($mode in @('portfolio','branches')){Add "github $mode" 5 "Read-only GitHub $mode" "github $mode [--repo OWNER/REPO] [--limit 1..100] [--json]" NETWORK 'Windows/Linux' 'Paginated authenticated GET; bounded coverage; no modifications' "github $mode --limit 5" "github $mode"}
# Hebrew labels for every entry; a missing translation fails the build instead of falling back silently.
$he=[ordered]@{
 'setup machine'='בדיקה מקדימה של המחשב (קריאה בלבד)';'update apply'='עדכון הענף הראשי הפנימי';'tempfiles clean'='ניקוי קבצים זמניים ישנים'
 'terminal workspace'='פתיחת סביבת עבודה מוגדרת';'terminal open --codex'='הפעלת Codex במסוף (מפורשת)';'terminal open --claude'='הפעלת Claude במסוף (מפורשת)'
 'github repos'='סקירת מאגרי GitHub';'github pr'='סקירת בקשות משיכה ב-GitHub';'github ci'='סקירת בדיקות CI ב-GitHub';'github audit'='ביקורת מאגר GitHub';'github doctor'='בדיקת חיבור GitHub'
 'github portfolio'='סקירת תיק GitHub (קריאה בלבד)';'github branches'='סקירת ענפים ב-GitHub (קריאה בלבד)'
 'ollama status'='מצב Ollama (אופציונלי)';'codex'='הפעלת Codex (מפורשת)';'features'='עיון ביכולות הזמינות';'menu'='תפריט אינטראקטיבי ממוספר'
 'tools list'='גילוי כלי CLI אופציונליים';'tools search'='חיפוש לפי כלי, יכולת או מטרה';'tools details'='ייעוד הכלי, דוגמאות וחלופות'
 'tools toolkit'='עיון בערכת כלים מומלצת';'tools toolkits'='רשימת ערכות כלים מומלצות';'tools favorite'='שמירת כלי מועדף מקומית';'tools favorites'='עיון במועדפים'
 'tools find'='איתור פקודת GK לפי מטרה';'tools category'='עיון בכלים לפי קטגוריה';'tools docs'='קריאת התיעוד הרשמי';'tools launch'='הפעלת כלי מותקן מרשימה מאושרת'
 'tools doctor'='אבחון זמינות כלי ושיטת ההתקנה';'tools install'='תצוגה מקדימה או התקנה מפורשת של כלים נבחרים';'tools update'='מרכז העדכונים לכלים נבחרים';'discover'='כינוי למרכז הכלים'
 'trust'='סקירת מקורות ואזהרות אבטחה';'reports capture'='צילום תמונת מצב לשימוש חוזר';'reports save'='שמירת הדוח האחרון ללא סריקה מחדש'
 'reports history'='עיון בתמונות מצב שמורות';'reports compare'='השוואת תמונות מצב תואמות';'reports import'='ייבוא קובץ תמונת מצב מפורש'
}
foreach($entry in $catalog){if(!$entry.he -and $he.Contains($entry.command)){$entry.he=$he[$entry.command]}}
$untranslated=@($catalog|Where-Object {!$_.he}|ForEach-Object command)
if($untranslated.Count){throw "Missing Hebrew labels: $($untranslated -join ', ')"}
foreach($entry in $catalog){if($entry.command -eq 'usage sessions'){$entry.syntax='usage sessions|today|week|month|models [--provider all|codex|claude] [--root PATH] [--from YYYY-MM-DD] [--to YYYY-MM-DD] [--json|--csv]';$entry.effects='All supported providers by default; computes deltas before date filtering; numeric projection only; caches sanitized report'};if($entry.command -eq 'usage doctor'){$entry.syntax='usage doctor [--provider all|codex|claude] [--root PATH]'}}
if($Community -or (Test-Path (Join-Path $root 'COMMUNITY'))){
    foreach($c in $catalog){
        if($c.command -eq 'update'){$c.purpose='Show release-source readiness';$c.he='מקור הגרסאות המאושר';$c.effects='Displays approved package release URL; no network request';$c.risk='READ';$c.platform='Windows/Linux'}
        if($c.command -eq 'update apply'){$c.purpose='Explain pinned installation';$c.he='הסבר התקנה מגרסה מוצמדת';$c.effects='Package installation required; returns attention without mutation';$c.risk='READ';$c.platform='Windows/Linux'}
        if($c.command -eq 'tempfiles clean'){$c.effects='Deletes eligible files only after interactive DELETE confirmation; preview first'}
    }
}
$catalog | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $root 'config/commands.json') -Encoding utf8
$lines=@('# Command reference','','Generated from config/commands.json by tools/build-docs.ps1. Commands and JSON fields remain English.','', 'Parameters are shown in Syntax; [] means optional, | means alternative. Named profiles and workspace examples require local configuration.','')
foreach($c in $catalog){$lines+=@("## gk $($c.command)",'',$c.purpose,'',"- Syntax: ``gk $($c.syntax)``","- Example: ``gk $($c.example)``","- Risk: $($c.risk)","- Side effects: $($c.effects)","- Compatibility: $($c.platform)","- Exit codes: $($c.exit)",'')}
$lines | Set-Content (Join-Path $root 'COMMANDS.md') -Encoding utf8
@('# Examples','','Examples are generated from the command registry. Read risk and side effects in COMMANDS.md before mutation commands.','') + @($catalog | ForEach-Object {'- `gk '+$_.example+'`'}) | Set-Content (Join-Path $root 'EXAMPLES.md') -Encoding utf8
