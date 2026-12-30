# Safety Architecture & Engineering Guardrails

WinDoctor is designed so that non-technical users can run it safely without an expert sitting next to them. Below are the core safety mechanisms built into the codebase.

## 1. Execution Flow

```mermaid
flowchart LR
    A["Launch WinDoctor.bat"] --> B["Read-Only 8-Dimension Audit"]
    B --> C["Score (0-100) + Baseline + HTML Report"]
    C --> D{"User Explicit Confirmation"}
    D -->|Snapshot & Rollback Script| E["Safe Execution"]
    E --> F["Before vs After Diff [9]"]
    E -.->|Anytime| G["Built-In Rollback Menu [R]"]
```

## 2. Atomic Junction Migration (`src/WinDoctor_Migrate.ps1`)

Blindly moving folders across drives with `Move-Item` or deleting before verifying is a common cause of data loss. WinDoctor uses a 4-stage atomic pipeline:

1. **Hardcoded Blocklist**: Rejects system and MSIX-sensitive paths (`AppData\Roaming`, `Local\Microsoft`, `Local\Packages`, `Local\Google`, `Local\Programs`, `Roaming\Microsoft`) to prevent Windows 11 Photos/Widgets `0x80070057` (`E_INVALIDARG`) Desktop AppX container crashes.
2. **Pre-Flight Space & Lock Test**:
   - Checks that target NTFS volume has at least `SourceSize + 3 GB` free.
   - Performs an instant rename-and-revert (`Rename-Item` -> `.__wd_locktest` -> original) *before* copying any gigabytes. If any running process locks a file inside, the folder is skipped cleanly with zero side effects.
3. **Copy & Byte-Level Verification**: Copies via `robocopy /E /COPY:DAT /XJ`, verifies exit code `< 8`, and confirms destination size is at least `95%` of source size.
4. **Millisecond Swap + Reverse Script**: Atomically swaps the renamed original for `mklink /J`, verifies accessibility, deletes the temporary original, and generates a dedicated `rollback_migrate_<name>.ps1` script that can copy data back to `C:` and remove the junction in one click.

## 3. Native Shell Folder Migration (`[M] -> [a]`)

Instead of using junctions for `Downloads`, `Documents`, `Desktop`, `Pictures`, `Videos`, or `Music`, WinDoctor uses Windows' native `User Shell Folders` registry mechanism and notifies Explorer via `SHChangeNotify`:
- Automatically detects if a folder is currently managed by **OneDrive** and skips it to avoid sync corruption.
- Exports `user_shell_folders_before.reg` and generates per-folder rollback scripts.

## 4. Network Dead-Man Switch (`[5]`)

Modifying NIC advanced properties or DNS can accidentally cut off remote or home networks. Every network action in `src/WinDoctor_Actions.ps1`:
1. Generates `rollback_network_admin.ps1` **before** applying changes.
2. Applies changes and flushes DNS.
3. Polls both the default gateway and external reachability (`223.5.5.5`) for up to **20 seconds**.
4. Automatically invokes `rollback_network_admin.ps1` if connectivity fails to recover.
