# Changelog

All notable changes to **WinDoctor** will be documented in this file.  
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-12-30
### Added
- **全新升级可视化 HTML 报告 (`[H]`)**：SVG 环形健康评分仪表盘、一键明暗主题切换、顶栏锚点导航、一键导出 PDF (`@media print`)、自启/服务分类筛选器、以及浏览器快捷键一键复制按钮。
- **更深入的硬件与负载体检**：新增**内存单/双通道与频率检测**、**CPU 实时温度与近 30 天固件降频检测**、**笔记本电池健康度与循环次数**、以及 **Top 10 高内存 & 累计 CPU 进程排行榜**。
- **网络满载延迟实测 (`[5] -> [b]`)**：新增 4 秒国内 CDN 宽带测速 + 下载期间 Bufferbloat 延迟恶化实测与 A/B/C/D 自动评级。
- **无死角自启与深度清理**：自启扫描补齐 **用户/公共启动文件夹 (`.lnk`)** 与 **UWP 商店应用自启**（均支持一键回滚）；清理列表新增 WPS / 剪映 / 网易云 / QQ 音乐纯缓存，以及 **`[2]` 可选清理 `DriverStore` 已被新版取代的旧显卡/无线/蓝牙驱动包**。

## [1.0.0] - 2026-12-30
### Added
- **8-Dimension Read-Only Diagnostic Engine (`WinDoctor.ps1`)**:
  - Hardware & display detection: Desktop/Laptop, AMD X3D power plan check, physical high-refresh monitor running at 60Hz alert (with virtual display filtering), GPU/Wi-Fi driver age warnings.
  - Storage & 14-day System Event Log scan: SSD health, TRIM, WHEA, GPU TDR, BugCheck/Kernel-Power, Wi-Fi LSO resets, USB idle drain.
  - Network audit: Wired 100Mbps cable/port bottleneck detection, Wi-Fi band/rate check, DNS latency comparison with proxy/router safety warning.
  - Browser audit: Edge & Chrome process memory breakdown (total vs extensions), Service Worker bloat, and extension count.
  - 0–100 Health Score, single-file dark-mode visual HTML report (`[H]`), and session-level Before vs After diff (`[9]`).
- **C: Drive Migration Center (`src/WinDoctor_Migrate.ps1`, `[M]`)**:
  - `[a]` Native Windows User Shell Folder migration (`Downloads`, `Documents`, `Desktop`, `Pictures`, `Videos`, `Music`) with OneDrive sync guard and per-folder rollback scripts.
  - `[b]` Atomic Junction (`mklink /J`) migrator for `>= 0.3 GB` user/AppData/WeChat/QQ directories with hardcoded MSIX (`0x80070057`) blocklist, pre-flight atomic lock test, byte verification, and per-folder reverse rollback scripts.
  - `[c]` One-click Windows Storage Sense enablement & Default Save Locations shortcut.
- **Safe Optimization & System Repair (`src/WinDoctor_Actions.ps1`)**:
  - C: drive & multi-browser pure cache cleanup (preserving passwords/Cookies), dev caches, and DISM component cleanup.
  - Dynamic 3-tier classification (`建议停用` / `需确认` / `保留`) for startup items, telemetry tasks, and third-party auto-start services.
  - Input & power optimizations: external USB HID power-off disable, laptop backpack-heat prevention, desktop hibernation disable, pagefile migration, and context menu cleanup.
  - Network optimizations (`[5]`) with a 20-second connectivity dead-man switch auto-rollback.
  - System repair (`[7]`): Defender whole-drive exclusion remediation, Win11 `AppData\Roaming` MSIX `0x80070057` atomic split fix, and `sfc /scannow`.
  - Built-in `[R]` interactive rollback menu.
- **Open-Source Engineering & CI**:
  - `WinDoctor.bat` launcher, `tests/Invoke-SmokeTest.ps1`, GitHub Actions CI (`ci.yml`) & automated portable ZIP release (`release.yml`), `SECURITY.md`, `docs/SAFETY.md`, `CONTRIBUTING.md`, Issue/PR templates, `.gitattributes` (CRLF enforcement), and MIT `LICENSE`.
