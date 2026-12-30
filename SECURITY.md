# Security Policy

WinDoctor operates on Windows system settings, registry keys, services, and file system junctions. We treat **safety and reversibility** as first-class security requirements.

## Security Guarantees

1. **Zero Network Telemetry & Zero Third-Party Binaries**: WinDoctor is 100% transparent PowerShell source code using only built-in Windows utilities (`robocopy`, `mklink`, `dism`, `powercfg`, `sfc`, `reg`). It never downloads or executes third-party executables.
2. **Read-Only By Default**: Launching `WinDoctor.bat` or `WinDoctor.ps1` performs a strictly read-only audit first. No system state is modified until the user explicitly confirms an action.
3. **Never Disables Security Controls**: WinDoctor never disables Windows Defender, Windows Update, or Windows Firewall. In fact, module `[7a]` actively checks for and remediates unsafe whole-drive Defender exclusions (`C:\`, `D:\`).
4. **Hardcoded System & MSIX Guardrails**: The migration engine refuses to create junctions on `AppData\Roaming`, `AppData\Local\Microsoft`, `AppData\Local\Packages`, `AppData\Local\Google`, or `AppData\Local\Programs` to prevent breaking Windows DPAPI credentials and MSIX/Desktop AppX containers (`0x80070057`).
5. **Reversible by Design**: Every mutation writes pre-change snapshots and a `rollback_*.ps1` script under `WinDoctor_Backups\Session_<timestamp>\`. Network changes include a 20-second connectivity dead-man switch that automatically reverts changes if connectivity is lost.

## Reporting a Vulnerability

If you discover a safety flaw, unintended data-loss edge case, or privilege-escalation risk in WinDoctor:

- Please open a **private Security Advisory** on GitHub (`Security -> Advisories -> Report a vulnerability`), or email `muquew@outlook.com`.
- Include Windows version (`winver`), PowerShell version (`$PSVersionTable.PSVersion`), and exact reproduction steps.
