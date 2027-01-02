# Changelog

All notable changes to **WinDoctor** will be documented in this file.  
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/).

## [1.2.1] - 2027-01-02
### Fixed
- **官方驱动中心 `[D]` 彻底过滤 Windows 内置 `2006-06-21` 通用协议驱动与蓝牙配对子服务**：屏蔽 `DriverProviderName = Microsoft` 及 `Bluetooth Device / Object Push / Personal Area Network / Phone Call` 等虚拟子项，只展示真正物理硬件驱动，不再满屏误报“20.5 年较老”红字。
- **优化驱动状态配色与 `[a]` 无更新说明**：老款无线网卡/蓝牙/声卡的官方终版驱动改标温和的 `稳定版 (X年)`（不再标红），仅显卡超过 2 年温和提示 `可查新版`；微软更新无推送时清晰说明老芯片终版与官网追新区别。

## [1.2.0] - 2027-01-02
### Added
- **全新 `[D]` 官方驱动更新、装前备份与助手卸载中心 (`src/WinDoctor_Drivers.ps1`)**：
  - 核心硬件驱动台账一览（显卡 / 无线网卡 / 有线网卡 / 蓝牙 / 声卡当前版本、日期与老化评级）。
  - **`[D] -> [a]` 微软 Windows Update 官方驱动更新**：调用系统原生 `Microsoft.Update.Session` 扫描官方签名驱动，弹窗打勾即可自动下载并安装。
  - **`[D] -> [b]` 芯片原厂官方更新助手直达**：按本机硬件自动匹配——Intel 硬件支持通过系统 `winget` 一键安装官方 `Intel Driver & Support Assistant`（或打开 `intel.cn` 官网），NVIDIA / AMD / 笔记本品牌自动匹配官方驱动页。
  - **`[D] -> [c]` 装前一键备份当前健康驱动 (`Export-WindowsDriver`) + 自动生成还原脚本**，以及装后弹窗打勾清理 `DriverStore` 闲置旧驱动包。
  - **`[D] -> [d]` 驱动更新完成后一键扫描并卸载临时官方更新助手**（如 Intel DSA / Intel CIP 及常见第三方驱动软件），彻底不留常驻后台服务。

## [1.1.1] - 2026-12-30
### Added
- **原生弹窗复选框自选清单 (`Show-CheckPicker`)**：零第三方依赖，所有列表型操作（`[M] -> [a]` 个人库原生搬家、`[M] -> [b]` 大目录软链迁移、`[2]` 精细清理与旧驱动包、`[3]` 自启/任务/UWP/服务、`[6]` 右键菜单扩展）全部升级为**可视化打勾选择窗口**（支持「仅选推荐项 / 全选 / 全不选 / 实时计数」，无桌面环境自动平滑回退终端输入）。工具只给分类建议，最终全由用户打勾决定。
- **HTML 报告与终端新增「参考信息 (`INFO`)」蓝色分级（0 扣分）**：将电池物理老化、多软件并发时的瞬时高内存占用、C 盘健康状态下的日常新缓存与一般性扩展提醒从告警中分离，不再虚警扣分。

### Changed
- **大幅降低误报与过度激进判定**：
  - 系统事件日志聚焦 **近 7 天严重/错误事件 (Level 1-2)**，自动过滤 Intel 无线网卡 `Netwtw*` 6062/5005/7021 等正常提示日志。
  - `[1]` 一键无风险优化不再自动清理 `uv / pnpm / npm / pip` 等开发缓存（移至 `[2]` 弹窗由用户按需勾选），并将有道词典、钉钉、飞书等日常工具从自动「建议停用」调整为「需确认」。
  - 空间搬家中心默认屏蔽 `.gemini / .claude / .paseo / .local / .ssh / .gnupg / .config / .agents* / .cursor` 等活跃开发与 AI 运行目录，扫描阈值调整为 `>= 0.5 GB`，默认全不勾选交由用户自主打勾。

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
