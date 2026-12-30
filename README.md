<div align="center">

# 🩺 WinDoctor

**Zero-dependency, reversible Windows 10/11 diagnostic, safe optimizer & C: drive migration toolkit.**

面向普通用户与进阶玩家的**全自动、零依赖、全可逆** Windows 体检、性能调优与 C 盘空间搬家工具。  
不需要 AI 辅助、不需要懂硬件术语——双击即用，先纯只读体检，确认后再执行，每一步均可一键还原。

[![Windows CI](https://github.com/muquew/WinDoctor/actions/workflows/ci.yml/badge.svg)](https://github.com/muquew/WinDoctor/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/muquew/WinDoctor?color=3b82f6)](https://github.com/muquew/WinDoctor/releases)
[![PowerShell 5.1+](https://img.shields.io/badge/PowerShell-5.1%20%7C%207+-5391FE?logo=powershell&logoColor=white)](#)
[![Platform](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?logo=windows&logoColor=white)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-10b981.svg)](LICENSE)

[快速开始](#-快速开始) · [核心能力](#-核心能力) · [完整菜单](#-完整菜单速查) · [安全架构](docs/SAFETY.md) · [安全策略](SECURITY.md) · [常见问题](#-常见问题)

</div>

---

## 为什么做 WinDoctor？

网上常见的“一键优化脚本”往往有两个极端：要么把 Windows Defender / Update / 系统服务暴力阉割导致蓝屏或更新炸裂，要么只是把几十个第三方工具塞进启动器让普通用户无从下手。

**WinDoctor 的设计原则很简单：像资深工程师坐在你旁边一样工作。**

```mermaid
flowchart LR
    A["双击 WinDoctor.bat"] --> B["纯只读 8 维度体检"]
    B --> C["0-100 健康评分 + HTML 可视化报告"]
    C --> D{"用户明确确认"}
    D -->|自动备份快照 + 生成回滚脚本| E["执行安全优化 / 原子迁移"]
    E --> F["[9] 生成前后量化对比"]
    E -.->|随时后悔| G["[R] 内置一键回滚还原"]
```

| 特性对比 | 传统“精简优化脚本” | 工具箱启动器（如聚合类工具） | **WinDoctor** |
| :--- | :---: | :---: | :---: |
| 零第三方二进制 / 100% 开源可审计 | 部分 | 否（依赖大量外部 exe） | **是（纯原生 PS 5.1）** |
| 自动识别硬件场景（台式机/笔记本/X3D/高刷屏） | 否 | 需人工逐个打开软件判断 | **是（内置规则引擎）** |
| 严禁关闭 Defender / Update / 防火墙 | 常误关 | 取决于用户操作 | **写死硬红线** |
| C 盘大目录迁移防 MSIX (`0x80070057`) 炸机 | 无 | 需手动配置 | **内置黑名单 + 原子锁校验** |
| 网络改动断网自动回滚 (Dead-Man Switch) | 无 | 无 | **20 秒自动回滚** |
| 一键量化前后对比 + 内置 `[R]` 菜单回滚 | 极少 | 无 | **全覆盖内置** |

---

## 🚀 快速开始

### 方式 1：下载便携包（推荐普通用户）
1. 前往 [**Releases 页面**](https://github.com/muquew/WinDoctor/releases) 下载最新 `WinDoctor-v*-Portable.zip` 并解压（或点击右上角 `Code -> Download ZIP`）。
2. 双击 **`WinDoctor.bat`**，等待 15–20 秒自动完成只读体检。
3. 按 **`H`** 在浏览器查看可视化图形报告，按 **`1`** 执行一键无风险优化，按 **`9`** 看前后对比；C 盘紧张按 **`M`** 进入空间搬家中心，后悔随时按 **`R`** 一键还原。

### 方式 2：命令行仅跑只读体检（适合开发者 / 远程帮朋友排查）
```powershell
git clone https://github.com/muquew/WinDoctor.git
cd WinDoctor
powershell -NoProfile -ExecutionPolicy Bypass -File .\WinDoctor.ps1 -AuditOnly
```
只读模式绝不修改任何系统设置，体检完成后自动在 `WinDoctor_Backups\Session_*\` 下输出 `体检报告_可视化.html` 与 `体检报告.txt`。

---

## ✨ 核心能力

### 1. 8 大维度全自动只读体检 + 可视化报告 (`[H]`)
- **硬件与显示**：区分台式机/笔记本、AMD X3D 调度提醒、**物理高刷屏误跑 60Hz 自动标红**、**内存单/双通道检测**、**CPU 实时温度与 30 天过热降频检测**、电池健康度/循环次数、显卡与网卡驱动老化预警。
- **进程与报告体验 (`[H]`)**：全新 SVG 评分仪表盘 HTML 报告，支持**明暗主题切换 / 一键导出 PDF / 分类筛选 / 浏览器快捷地址一键复制**，并内置 **Top 10 最吃内存进程排行**。
- **存储与事件日志**：SSD SMART 健康、TRIM 状态、近 14 天系统日志排查（WHEA 硬件纠错、显卡 TDR 重置、蓝屏/异常断电、Wi-Fi 重置、USB 异常耗电）。
- **浏览器深度审计**：Edge / Chrome 实时内存拆解（总占用 vs 扩展进程独占）、Service Worker 膨胀与扩展数统计。
- **安全底线检查**：Windows Defender 实时保护、整盘排除项漏洞、`AppData\Roaming` 整目录联接（导致 Win11 照片/小组件报 `0x80070057`）检测。

### 2. C 盘空间搬家中心 (`[M]`)
- **`[a]` Windows 个人库官方原生搬家**：使用微软原生 `User Shell Folders` 机制将 **下载 / 文档 / 桌面 / 图片 / 视频 / 音乐** 迁至 D/E 盘，自动跳过 OneDrive 同步目录防冲突。
- **`[b]` 第三方大目录原子软链迁移 (`mklink /J`)**：自动扫描用户目录、`AppData` 与 C 盘微信/QQ 目录中 `>= 0.3 GB` 的大户，通过 **黑名单屏蔽 → 空间预检 → 原子改名锁检测 → `robocopy` 拷贝 → 字节体积复核 → 瞬时切换** 完整闭环迁出，并为每个目录单独生成搬回 C 盘的回滚脚本。
- **`[c]` Windows 官方长期防满**：一键开启自动「存储感知 (Storage Sense)」+ 快捷打开系统「新内容默认保存位置」。

### 3. 运行时性能、网络与系统暗病修复
- **自启、任务、UWP 与第三方常驻服务 (`[1]` / `[3]`)**：全覆盖注册表 Run、用户/公共启动文件夹 (`.lnk`)、UWP 商店应用自启、遥测计划任务与非微软自启运行服务，智能分三档且全部支持一键回滚；`[2]` 另支持安全清理 `DriverStore` 已被新版取代的旧驱动包与 WPS/剪映/音乐软件纯缓存。
- **输入卡顿与电源调优 (`[4]`)**：外接 USB 键鼠防自动断电卡顿、笔记本防书包发烫（仅改电池待机与禁外设唤醒，不动插电合盖设置）、台式机误锁节能纠偏与关闭休眠、虚拟内存迁离 C 盘。
- **网络全链路优化与 Bufferbloat 实测 (`[5]`)**：有线百兆网线降速预警、Wi-Fi 首选 5GHz、有线网卡关闭 EEE 节能、DNS 延迟对比（带软路由/旁路代理警示）、**4 秒下载测速与满载延迟恶化 (Bufferbloat) 评级**，所有网络修改均受 **20 秒断网自动回滚** 保护。
- **系统暗病修复 (`[7]`)**：Defender 整盘排除漏洞一键清理、Win11 照片/小组件 `0x80070057` 原子拆分修复、`sfc /scannow` 系统完整性校验。

---

## 📋 完整菜单速查

<details>
<summary><b>点击展开全部 12 个交互按键说明</b></summary>

| 按键 | 功能 | 说明 | 管理员弹窗 |
| :---: | :--- | :--- | :---: |
| **`1`** | 一键无风险全能优化 | 小白首选：自动清纯垃圾 + DISM + 停推荐自启/服务 + 键鼠防断电 + 电源加固 | 按需弹出 |
| **`M`** | C 盘空间搬家中心 | `[a]` 官方个人库原生搬家 / `[b]` 第三方大目录原子软链迁移 / `[c]` 开启存储感知 | 否 |
| **`2`** | 精细清理 C 盘 | 单独清理系统/显卡/浏览器/开发缓存，自选是否清空 C 盘回收站与运行 DISM | 按需弹出 |
| **`3`** | 自启、任务与服务自选 | 列出本机全部第三方自启项、遥测任务与常驻服务，自由勾选停用/改手动 | 涉及服务时 |
| **`4`** | 性能、输入与电源调优 | 外接键鼠防断电、笔记本防书包发烫、台式机关闭休眠、虚拟内存迁离 C 盘 | 是 |
| **`5`** | 网络深度优化 | Wi-Fi 首选 5GHz、有线关 EEE、可选 DNS 提速（**20 秒断网自动回滚**） | 是 |
| **`6`** | 右键菜单精简 | 清理第三方冗余右键扩展（保护 Defender，删前导出 3 份 `.reg` 备份） | 是 |
| **`7`** | 系统暗病修复 | `[a]` Defender 整盘排除修复 / `[b]` 照片 `0x80070057` 修复 / `[c]` `sfc /scannow` | 是 |
| **`H`** | 打开可视化 HTML 报告 | 用默认浏览器打开本次 8 维度图形化体检报告 | 否 |
| **`9`** | 复检 & 前后量化对比 | 重新体检并与首次基线并排对比评分、C 盘增幅、冗余项与延迟 | 否 |
| **`R`** | 内置一键回滚还原 | 列表化恢复自启、服务、电源、右键、网络，以及把迁走的目录/个人库搬回 C 盘 | 按需弹出 |
| **`0`** | 退出 | 安全退出，所有备份与报告留存在 `WinDoctor_Backups\` | 否 |

</details>

---

## 🛡️ 绝对安全底线

详见 [安全架构文档 (docs/SAFETY.md)](docs/SAFETY.md) 与 [安全策略 (SECURITY.md)](SECURITY.md)：
- **绝不关闭** Windows Defender、Windows Update、系统防火墙。
- **绝不删除** 桌面、文档、照片、微信/QQ 聊天记录、浏览器密码与 Cookie。
- **绝不联接雷区目录**：硬编码拒绝迁移 `AppData\Roaming`、`Local\Microsoft`、`Local\Packages`、`Local\Google`、`Local\Programs` 等系统与 MSIX 沙箱目录。

---

## ❓ 常见问题

<details>
<summary><b>点击展开常见问题解答 (FAQ)</b></summary>

- **Q：执行期间弹出蓝色 UAC「允许 Windows PowerShell 对设备进行更改」？**  
  正常现象。WinDoctor 默认以普通权限启动保证只读体检绝对安全，只有你确认执行改服务、DISM、网卡或系统修复时才会按需提权。
- **Q：清理浏览器缓存或按 `M` 迁移微信/QQ 时提示 `[跳过]` / `[被占用跳过]`？**  
  表示软件仍在后台托盘运行并锁定了文件。完全退出对应软件后重新执行即可；跳过时原文件分毫未动。
- **Q：家里有软路由 / 科学上网，按 `5` 会弄坏代理吗？**  
  不会。工具默认不修改 DNS；若检测到 DNS 偏慢会明确提醒「路由器跑了旁路代理请选 `n`」。
- **Q：如何参与开发或运行本地测试？**  
  请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，提交 PR 前运行 `.\tests\Invoke-SmokeTest.ps1` 确保 UTF-8 BOM、语法与只读冒烟测试全绿。

</details>

---

## License

Released under the [MIT License](LICENSE).
