<div align="center">

# 🩺 WinDoctor

**Zero-dependency, reversible Windows 10/11 diagnostic, safe optimizer & C: drive migration toolkit.**

面向普通用户与进阶玩家的**全自动、零依赖、全可逆** Windows 体检、性能调优与 C 盘空间搬家工具。  
不需要 AI 辅助、不需要懂硬件术语——双击即用，先纯只读体检并生成离线可视化报告，确认后再执行，每一步均可一键还原。

[![Windows CI](https://github.com/muquew/WinDoctor/actions/workflows/ci.yml/badge.svg)](https://github.com/muquew/WinDoctor/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/muquew/WinDoctor?color=3b82f6)](https://github.com/muquew/WinDoctor/releases)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%20%7C%207+-5391FE?logo=powershell&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-10b981.svg)](LICENSE)

[快速开始](#-快速开始) · [报告预览](#-可视化体检报告预览) · [核心能力](#-核心能力) · [完整菜单](#-完整菜单速查) · [安全架构](docs/SAFETY.md) · [安全策略](SECURITY.md) · [常见问题](#-常见问题)

</div>

---

## 🖼️ 可视化体检报告预览

运行后自动生成单文件离线交互式 HTML 报告（菜单按 **`H`** 直接在浏览器打开），支持**一键切换明暗主题、导出 PDF、按建议级别筛选自启/服务、浏览器整理地址一键复制**，并可并排展示「优化前 vs 优化后」量化对比：

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/report-preview-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/assets/report-preview-light.png">
    <img alt="WinDoctor v1.1.0 可视化健康体检报告预览" src="docs/assets/report-preview-light.png" width="92%">
  </picture>
</p>

<details>
<summary>点击查看浅色 / 深色双主题对比</summary>
<br>
<p align="center">
  <img alt="浅色主题预览" src="docs/assets/report-preview-light.png" width="48%">
  &nbsp;
  <img alt="深色主题预览" src="docs/assets/report-preview-dark.png" width="48%">
</p>
</details>

---

## 为什么做 WinDoctor？

网上常见的“一键优化工具”往往有两个极端：要么把 Windows Defender / Update / 系统服务暴力阉割导致蓝屏或更新报错，要么只是把几十个第三方小工具塞进启动器，普通用户根本不知道该点哪个。

**WinDoctor 的设计原则很简单：像资深工程师坐在你旁边一样工作。**

```mermaid
flowchart LR
    A["双击 WinDoctor.bat"] --> B["纯只读 8 维度体检"]
    B --> C["0-100 健康评分 + 离线 HTML 报告"]
    C --> D{"用户明确确认"}
    D -->|先备份快照 + 生成回滚脚本| E["执行安全优化 / 原子迁移"]
    E --> F["[9] 生成前后量化对比"]
    E -.->|随时后悔| G["[R] 内置一键回滚还原"]
```

| 特性对比 | 传统“精简优化脚本” | 工具箱启动器（聚合类工具） | **WinDoctor** |
| :--- | :---: | :---: | :---: |
| 零第三方二进制 / 100% 开源可审计 | 部分 | 否（打包大量闭源 exe） | **是（纯原生 PS 5.1）** |
| 自动识别硬件场景（台式机/笔记本/X3D/高刷/内存通道） | 否 | 需人工逐个软件查看 | **是（内置规则引擎）** |
| 严禁关闭 Defender / Update / 防火墙 | 常误关 | 取决于用户操作 | **写死硬红线** |
| C 盘大目录迁移防 MSIX (`0x80070057`) 炸机 | 无 | 需手动配置 | **黑名单 + 原子锁校验** |
| 网络改动断网自动回滚 (Dead-Man Switch) | 无 | 无 | **20 秒自动回滚** |
| 单文件交互 HTML 报告 + 前后对比 + 内置 `[R]` 回滚 | 极少 | 无 | **全覆盖内置** |

---

## 🚀 快速开始

### 方式 1：下载便携包（推荐普通用户，30 秒上手）
1. 前往 [**Releases 页面**](https://github.com/muquew/WinDoctor/releases) 下载最新 `WinDoctor-v*-Portable.zip` 并完整解压到任意文件夹。
2. 双击 **`WinDoctor.bat`**，等待 15–25 秒完成纯只读体检（此时不修改任何文件或设置）。
3. 推荐操作顺序：
   - 按 **`H`** —— 在浏览器打开交互式 HTML 体检报告，看清问题在哪。
   - 按 **`1`** —— 一键执行无风险全能优化（清纯垃圾 + 停推荐自启/服务 + 键鼠防断电 + 电源加固）。
   - 按 **`M`** —— 如 C 盘紧张，进入空间搬家中心把个人库或大目录无损迁到 D/E 盘。
   - 按 **`9`** —— 复检并生成「优化前 vs 优化后」量化对比。
   - 任何时候后悔，按 **`R`** 选择对应记录一键还原。

### 方式 2：命令行仅跑只读体检（适合开发者 / 远程帮朋友排查）
```powershell
git clone https://github.com/muquew/WinDoctor.git
cd WinDoctor
powershell -NoProfile -ExecutionPolicy Bypass -File .\WinDoctor.ps1 -AuditOnly
```
只读模式绝不改动系统，完成后直接在 `WinDoctor_Backups\Session_*\` 下生成 `体检报告_可视化.html` 与 `体检报告.txt`，可直接发回查看。

---

## ✨ 核心能力

### 1. 8 大维度全自动只读体检 + 离线交互式 HTML 报告 (`[H]`)
- **硬件、散热与电池**：自动区分台式机/笔记本、AMD X3D 调度提醒、**物理高刷屏误跑 60Hz 标红**（自动过滤远程桌面虚拟屏）、**内存单/双通道与频率拓扑**、**CPU 实时温度与近 30 天固件降频检测**、笔记本电池物理健康度与循环次数、显卡/无线驱动老化预警。
- **Top 10 进程与交互报告**：统计当前 **最吃内存 Top 10 进程及累计 CPU 耗时**；HTML 报告内置明暗切换、导出 PDF、吸顶导航、自启/服务分类筛选与快捷地址复制。
- **存储与 7 天错误日志**：SSD SMART 健康、TRIM 状态、虚拟内存占用、以及近 7 天严重/错误系统日志 (Level 1-2：WHEA 硬件纠错、显卡 TDR 重置、蓝屏/异常断电、磁盘报错，自动过滤无线网卡正常提示噪音)。
- **浏览器深度审计**：拆解 Edge / Chrome 总内存 vs 扩展进程独占内存、Service Worker 膨胀体积与已装扩展数。
- **安全底线检查**：核查 Windows Defender 实时保护、整盘排除漏洞，以及 `AppData\Roaming` 整目录跨盘联接（导致 Win11 照片/小组件报 `0x80070057`）。

### 2. C 盘空间搬家中心 (`[M]`)
- **`[a]` Windows 个人库官方原生搬家**：**弹窗打勾自选**将 **下载 / 文档 / 桌面 / 图片 / 视频 / 音乐** 通过微软原生 `User Shell Folders` 迁至 D/E 盘，默认全不勾，自动跳过 OneDrive 托管目录防云盘冲突。
- **`[b]` 第三方大目录原子软链迁移 (`mklink /J`)**：扫描 `>= 0.5 GB` 的大目录并**弹窗打勾自选**（默认全不勾），自动屏蔽系统、MSIX 与活跃开发/AI 隐藏目录，走 **黑名单屏蔽 → 空间预检 → 原子改名锁探测 → `robocopy` 拷贝 → 95% 字节校验 → 瞬时切换** 完整闭环，并为每个目录单独生成搬回 C 盘的还原脚本。
- **`[c]` Windows 官方长期防满**：一键开启自动「存储感知 (Storage Sense)」并快捷打开系统「新内容默认保存位置」。

### 3. 全范围清理、性能调优、网络实测与暗病修复
- **C 盘与驱动深度清理 (`[1]` / `[2]`)**：清理系统/用户临时文件、显卡着色器、Edge/Chrome/Firefox/Brave 纯缓存（不动密码与 Cookie）、**WPS / 剪映 / 网易云 / QQ 音乐纯缓存**、Python/Node/NuGet 开发缓存与 DISM 瘦身；`[2]` 另支持按需清理 **`DriverStore` 中已被新版取代且超过 60 天的旧驱动包**。
- **无死角自启与常驻服务管控 (`[1]` / `[3]`)**：覆盖 **注册表 Run、用户/公共启动文件夹 (`.lnk`)、UWP 商店应用自启、遥测计划任务与第三方自启服务**，自动分为「建议停用 / 需确认 / 保留」三档且全部支持一键还原。
- **输入防卡顿与电源调优 (`[4]`)**：外接 USB 键鼠防自动断电、笔记本防书包发烫（仅加固电池待机与禁外设唤醒，不动插电合盖设置）、台式机误锁节能纠偏与关闭休眠、虚拟内存迁离 C 盘。
- **网络优化与 Bufferbloat 实测 (`[5]`)**：
  - **`[a]` 网卡与 DNS 深度优化**：有线百兆网线/端口瓶颈预警、Wi-Fi 首选 5GHz、有线关 EEE 节能、可选 DNS 提速（带软路由/旁路代理警示），全程受 **20 秒断网自动回滚** 保护。
  - **`[b]` 4 秒下载测速与 Bufferbloat 实测**：调用系统内置 `curl.exe` 纯内存不落盘测速，对比空闲与满载 Ping 延迟并输出 A / B / C / D 缓冲膨胀评级。
- **官方驱动更新、装前备份与助手卸载中心 (`[D]`)**：全流程只走官方通道（绝不连第三方驱动库），支持 **`[a]` 扫描并打勾自动下载安装微软 Windows Update 官方驱动**、**`[b]` 按本机硬件一键安装/打开芯片原厂官方更新助手（Intel DSA via `winget` / NVIDIA / AMD / 笔记本官网）**、**`[c]` 装前一键全量备份当前正常驱动 (`Export-WindowsDriver`) & 装后打勾清理旧驱动包**，以及 **`[d]` 更新完成后一键检测并卸载临时装的官方更新助手（Intel DSA / Intel CIP 等），不留常驻后台**。
- **系统暗病修复 (`[7]`)**：Defender 整盘排除项一键修复、Win11 照片/小组件 `0x80070057` 原子拆分修复、`sfc /scannow` 系统文件校验。

---

## 📋 完整菜单速查

<details open>
<summary><b>全部 13 个交互按键说明</b></summary>

| 按键 | 功能 | 说明 | 管理员弹窗 |
| :---: | :--- | :--- | :---: |
| **`1`** | 一键无风险全能优化 | 小白首选：清纯垃圾 + DISM + 停推荐自启/任务/UWP/服务 + 键鼠防断电 + 电源加固 | 按需弹出 |
| **`M`** | C 盘空间搬家中心 | `[a]` 官方个人库原生搬家（**弹窗打勾**） / `[b]` 第三方大目录原子软链迁移（**弹窗打勾**） / `[c]` 开启存储感知 | 否 |
| **`D`** | 官方驱动中心 | `[a]` 微软驱动自动下载安装（**弹窗打勾**） / `[b]` Intel·NVIDIA·AMD 原厂助手 / `[c]` 装前全量备份与清旧包 / `[d]` **装完一键卸助手** | 按需弹出 |
| **`2`** | 精细清理 C 盘 | **弹窗打勾自选**：系统/显卡/国产软件/浏览器纯缓存、开发缓存（默认不勾）、旧驱动包 (`DriverStore`)、回收站与 DISM | 按需弹出 |
| **`3`** | 自启、任务、UWP 与服务自选 | **弹窗打勾自选**：列出全部注册表 Run、启动文件夹 `.lnk`、UWP、计划任务与第三方常驻服务，提供分类建议自由增减勾选 | 涉及服务时 |
| **`4`** | 性能、输入与电源调优 | 外接键鼠防断电、笔记本防书包发烫、台式机关闭休眠、虚拟内存迁离 C 盘 | 是 |
| **`5`** | 网络优化与测速 | `[a]` Wi-Fi 5GHz / 有线关 EEE / DNS 提速（**20 秒断网自动回滚**）；`[b]` **4 秒下载与 Bufferbloat 实测** | `[a]` 需要 |
| **`6`** | 右键菜单精简 | **弹窗打勾自选**移除第三方冗余右键扩展（保护 Defender，删前导出 3 份 `.reg` 备份） | 是 |
| **`7`** | 系统暗病修复 | `[a]` Defender 整盘排除修复 / `[b]` 照片 `0x80070057` 修复 / `[c]` `sfc /scannow` | 是 |
| **`H`** | 打开可视化 HTML 报告 | 用默认浏览器打开单文件离线交互报告（支持明暗切换、导出 PDF、分类筛选） | 否 |
| **`9`** | 复检 & 前后量化对比 | 重新体检并与首次基线并排对比评分、C 盘增幅、冗余项与延迟变化 | 否 |
| **`R`** | 内置一键回滚还原 | 列表化恢复自启、`.lnk`、UWP、服务、电源、右键、网络，以及将迁走目录/个人库搬回 C 盘 | 按需弹出 |
| **`0`** | 退出 | 安全退出，全部备份与报告保留在 `WinDoctor_Backups\` | 否 |

</details>

---

## 📂 备份与产出目录结构

每次运行都会在工具同目录下创建独立时间戳会话文件夹，绝不覆盖历史记录：

```text
WinDoctor_Backups/
└── Session_20261230_163000/
    ├── 体检报告_可视化.html         # 离线交互式图形报告（支持导出 PDF）
    ├── 体检报告.txt                 # 纯文本诊断摘要
    ├── baseline.json               # 首次体检基线（供 [9] 前后对比）
    ├── startup_lnk_backup/         # 已停用启动文件夹快捷方式原件备份
    ├── rollback_startup.ps1        # 自启 / 任务 / UWP / .lnk 回滚脚本
    ├── rollback_services_admin.ps1 # 第三方服务启动类型回滚脚本
    ├── rollback_network_admin.ps1  # 网卡高级属性与 DNS 回滚脚本
    └── rollback_migrate_*.ps1      # 已迁移大目录/个人库搬回 C 盘脚本
```

---

## 🛡️ 绝对安全底线

完整工程护栏说明见 [**安全架构文档 (docs/SAFETY.md)**](docs/SAFETY.md) 与 [**安全策略 (SECURITY.md)**](SECURITY.md)：
- **绝不关闭** Windows Defender、Windows Update、系统防火墙。
- **绝不删除** 桌面、文档、照片、微信/QQ 聊天记录、浏览器密码与 Cookie。
- **绝不联接雷区目录**：硬编码拒绝迁移 `AppData\Roaming`、`Local\Microsoft`、`Local\Packages`、`Local\Google`、`Local\Programs` 等系统与 MSIX 沙箱目录。
- **绝不盲删驱动**：旧驱动包清理仅在 `[2]` 手动确认触发，且必须满足「同 INF 存在更新版 + 旧包早于最新版 60 天 + 不使用 `/force`」。

---

## ❓ 常见问题

<details>
<summary><b>点击展开常见问题解答 (FAQ)</b></summary>

- **Q：执行期间弹出蓝色 UAC「允许 Windows PowerShell 对设备进行更改」？**  
  正常现象。WinDoctor 默认以普通权限启动确保只读体检绝对安全，只有在你确认修改服务、DISM、网卡驱动或系统修复时才会按需提权。
- **Q：清理缓存或按 `M` 迁移微信/QQ 时提示 `[跳过]` / `[被占用跳过]`？**  
  表示软件仍在后台托盘运行并锁定了文件。彻底退出该软件后重跑即可；跳过时原文件分毫未动。
- **Q：家里有软路由 / 旁路代理，按 `5` 会弄坏上网规则吗？**  
  不会。工具默认不修改 DNS；只有检出 DNS 偏慢时才会提示，且明确提醒「路由器跑了旁路代理请选 `n`」。所有网卡/DNS 修改均受 20 秒断网自动回滚保护。
- **Q：菜单 `[2]` 清理旧驱动包会导致黑屏或断网吗？**  
  不会。脚本只筛选同一驱动 INF 中**已有更新版本且旧包超过 60 天**的历史副本，且不加 `/force` 参数，当前设备正在使用的驱动会被 Windows 内核自动保护拒绝删除。
- **Q：如何参与开发或运行本地测试？**  
  请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，提交 PR 前运行 `.\tests\Invoke-SmokeTest.ps1` 确保 UTF-8 BOM、语法与只读冒烟测试全部通过。

</details>

---

## License

Released under the [MIT License](LICENSE).
