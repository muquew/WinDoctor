# Security Policy

WinDoctor operates on Windows system settings, registry keys, services, and file system junctions. We treat **safety, transparency, and reversibility** as first-class security requirements.

## Security Guarantees

1. **Zero Telemetry & Zero Unofficial Binaries**: WinDoctor is 100% transparent PowerShell source code using only built-in Windows utilities (`robocopy`, `mklink`, `dism`, `powercfg`, `sfc`, `reg`, `pnputil`, `Export-WindowsDriver`, `Microsoft.Update.Session`, and on-demand `curl.exe` / `winget`). It sends zero telemetry and never pulls from unofficial third-party driver mirrors.
   - *Note on `curl.exe`*: Only invoked when the user explicitly selects `[5] -> [b]` (4-second Bufferbloat speed test), streaming directly to `NUL` with zero disk writes.
   - *Note on `winget` / official driver helpers*: Only invoked when the user explicitly chooses to install/uninstall an official chip vendor helper (e.g., `Intel.IntelDriverAndSupportAssistant`) inside `[D]`.
2. **Read-Only By Default**: Launching `WinDoctor.bat` or `WinDoctor.ps1` performs a strictly read-only audit first. No system state is modified until the user explicitly confirms an action.
3. **Never Disables Security Controls**: WinDoctor never disables Windows Defender, Windows Update, or Windows Firewall. Module `[7] -> [a]` actively checks for and remediates unsafe whole-drive Defender exclusions (`C:\`, `D:\`).
4. **Hardcoded System & MSIX Guardrails**: The migration engine refuses to create junctions on `AppData\Roaming`, `AppData\Local\Microsoft`, `AppData\Local\Packages`, `AppData\Local\Google`, or `AppData\Local\Programs` to prevent breaking Windows DPAPI credentials and MSIX/Desktop AppX containers (`0x80070057`).
5. **Conservative DriverStore Guardrails**: Optional old driver cleanup (`[2]` only, never run in `[1]`) strictly targets superseded packages with the same Original INF that are >60 days older than the newest installed package, and invokes `pnputil /delete-driver` without `/force`.
6. **Reversible by Design**: Every mutation writes pre-change snapshots (registry exports, `.lnk` backups, original service/UWP states) and a `rollback_*.ps1` script under `WinDoctor_Backups\Session_<timestamp>\`. Network changes include a 20-second connectivity dead-man switch that automatically reverts changes if connectivity is lost.

## Reporting a Vulnerability

If you discover a safety flaw, unintended data-loss edge case, or privilege-escalation risk in WinDoctor:

- Please open a **private Security Advisory** on GitHub (`Security -> Advisories -> Report a vulnerability`), or email `muquew@outlook.com`.
- Include Windows version (`winver`), PowerShell version (`$PSVersionTable.PSVersion`), and exact reproduction steps.
