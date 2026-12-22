# English guide — community candidate
Author: Domoniac666. Independent, unofficial project. Not ready for public release.

## Setup and operation
1. Windows 10/11, Windows PowerShell 5.1, Python 3 and the ChatGPT desktop client. Obtain a trusted native codex.exe already authenticated to your own account. npm .cmd wrappers are not supported by this candidate.
2. Extract into a private folder accessible only to your Windows account, e.g. under LocalAppData. Avoid shared or synced folders. Verify SHA256SUMS.txt. Do not disable Windows security protections.
3. Open the ChatGPT windows to monitor. In Windows PowerShell, from the extracted folder, run:
```powershell
.\Start.ps1 -CodexExe 'VERIFIED_PATH\codex.exe' -PythonExe 'VERIFIED_PATH\python.exe'
```
4. One collector and one identity scanner start, then one panel per verified window at startup. Restart the session to discover new windows. Move and lock panels as desired. Press Enter in the console to stop. Check warnings for remaining processes.
5. Uninstall: after all session processes have stopped, delete only the extracted folder. No automatic startup is installed.

## Reading and limitations
Five-hour and weekly quotas come from native Codex client reads, not per-conversation measurements. Polling is every 60 seconds; historical usage every 300 seconds. Quota neutrality is unproven. Titles are read through UI Automation and held in a temporary local cache. Displayed reasoning mode is a candidate, not proof of the remote model. The Codex checkbox is a local reminder, not enforcement. Panel UI is currently French; French/English mode recognition is partial. Native logs and caches may contain private information: never share them. No author-hosted server or added telemetry.

## Release qualification
Test on isolated Windows: startup, two windows, title changes, stale cache, network failure, shutdown, duplicate prevention, native binary compatibility, log and permission review, comparison with official quotas. Do not deliberately change reasoning mode. Verify executable provenance. Repeat security and privacy audit on final ZIP. MIT license approved. No repository or monitoring is active.

## RC2 — security and shutdown
Use trusted local executables and a private, unshared directory. Main caches are removed after confirmed child shutdown. Native logs may remain: never publish them. The collector stops only its direct server process; check for remaining descendants. Panels are staggered on first launch. French UI, bilingual documentation.


## RC3 — security
Use non-elevated Windows PowerShell. Executables require a valid signature; verify publisher and provenance separately. Per-launch native logs are removed on a best-effort basis after the direct server stops; failures or crashes may leave private logs. Never share a used installation folder. RC3 not tested on Windows; RC2 tested elevated only. French UI, bilingual documentation.
