# Crash Compass 2.1 — Windows x64

Extract the complete ZIP, then double-click **Install Crash Compass.cmd**. The installer includes Python and creates desktop and Start menu shortcuts. Windows Event Log and PowerShell are already part of Windows. Optional WinDbg is needed to analyze dump contents; the installer links Microsoft's instructions.

All ten presets now display collected crash errors and evidence. The hero banner separates the three summary cards from the crash data. Live computer monitoring has been removed.

| Preset | Crash evidence shown |
|---|---|
| Case overview | Failure episodes and stop-code counts |
| Timeline studio | Chronological episodes and failures by day |
| Graphics investigation | Graphics diagnostic reports and capture dates |
| Storage investigation | Filesystem warnings and storage/paging evidence |
| Hardware signals | WHEA records and supporting event providers |
| Crash comparison | Signature comparison and occurrence distribution |
| Error desk | Windows errors, warnings and severity counts |
| Dump evidence | Accessible metadata and report references |
| Recovery desk | Source-linked priorities and agent assessments |
| Compact caseboard | Episodes, stop codes, warnings and error levels |

Choose **Configure** to arrange one, two or four crash-evidence panels. Search by code, provider or message; filter to the latest 7 or 30 days ending at the newest collected crash/supporting timestamp. Summary cards and evidence conclusions always refer to the entire collection. Chart bars and record actions open actual source messages. **Export errors** downloads the filtered records. No sample data or inferred sensor values are used.

App files: %LOCALAPPDATA%\CrashCompass. Evidence, notes and settings: %LOCALAPPDATA%\CrashCompassData. Updates and uninstall preserve the separate data folder. The desktop shortcut opens the dashboard in your default browser; its server listens only on this PC's loopback address. Protected dumps may require administrator access. No repairs or driver changes run automatically.

Recovery checkboxes record work completed manually. Agent exchange exports an evidence packet and imports a structured assessment with valid source citations. No model service is connected and no cloud call runs automatically. Memory-dump contents have not been analyzed by the app.

This is an unsigned script installer, not a signed EXE/MSI. Installer payload hashes are provided in SHA256.json; private collected logs, journals, agent assessments and dumps are excluded. The official CPython 3.13.12 embedded runtime license is included in payload/runtime/LICENSE.txt.
