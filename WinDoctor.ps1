<#
.SYNOPSIS
    WinDoctor v1.0.0 - 自适应 Windows 10/11 智能体检、安全性能优化与 C 盘空间搬家工具
.DESCRIPTION
    零依赖、全可逆、无需 AI 辅助，独立适配任意台式机/笔记本/游戏/办公/开发电脑：
    [8 大完整诊断维度]
      1. 硬件/显示/电源：台式机/笔记本/AMD X3D、内存与压缩、显卡驱动年龄、物理高刷屏误跑 60Hz、电源计划纠偏、电池与防书包发烫
      2. 存储与系统日志：SSD SMART、TRIM、近 14 天蓝屏/显卡 TDR/WHEA/Wi-Fi LSO/USB 耗电/磁盘报错
      3. 网络全链路体检：有线百兆降速检测、Wi-Fi 频段与驱动年龄、DNS 响应对比(防误伤代理)、网关/外网延迟
      4. 浏览器深度体检：Edge/Chrome 内存分项(总占用/扩展)、Service Worker 膨胀、已装扩展数与纯缓存
      5. 输入与卡顿源：音频/叠加层钩子冲突(Nahimic/Overwolf 等)、外接键鼠 USB 断电、右键冗余扩展
      6. 自启/任务/第三方服务：动态扫描全部第三方开机项与常驻服务，智能分【建议停用 / 需确认 / 保留】三档
      7. C 盘容量与空间搬家：纯垃圾汇总 + 空间搬家中心 (Windows 个人库原生搬家 / 原子 mklink /J / 存储感知)
      8. 安全底线与系统暗病：Defender 实时保护/整盘排除漏洞、Roaming 整目录联接 (0x80070057)、SFC 完整性修复
    [量化对比 & 全可逆]
      首次体检自动留底基线，优化后按 [9] 生成「优化前 vs 优化后」数值对比 + 可视化 HTML 报告；按 [R] 内置一键还原。
#>
param(
    [switch]$AuditOnly,
    [switch]$Version
)

$script:AppVersion = '1.0.0'
if ($Version) {
    Write-Output "WinDoctor v$($script:AppVersion)"
    exit 0
}

$ErrorActionPreference = 'SilentlyContinue'
$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ScriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$Stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$BackupRoot = Join-Path $ScriptRoot 'WinDoctor_Backups'
$BackupDir = Join-Path $BackupRoot "Session_$Stamp"
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
$ReportTxt = Join-Path $BackupDir '体检报告.txt'
$ReportHtml = Join-Path $BackupDir '体检报告_可视化.html'
$LogFile = Join-Path $BackupDir '操作记录_Changelog.txt'
$BaselineFile = Join-Path $BackupDir 'baseline.json'

$script:IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$script:ReportLines = New-Object System.Collections.Generic.List[string]
$script:FirstBaseline = $null

function Add-Line([string]$Text, [string]$Color = 'Gray') {
    $script:ReportLines.Add($Text)
    if ($Color -ne 'None') { Write-Host $Text -ForegroundColor $Color }
}

function Log-Op([string]$Msg) {
    $line = "[$(Get-Date -Format 'HH:mm:ss')] $Msg"
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    Write-Host "  $line" -ForegroundColor Cyan
}

function Get-RoboGB([string]$Path) {
    if (-not (Test-Path $Path)) { return 0 }
    $it = Get-Item $Path -Force -ErrorAction SilentlyContinue
    if ($it -and (($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) { return -1 }
    $out = robocopy $Path "NUL" /L /S /XJ /BYTES /NP /NFL /NDL /NJH /R:0 /W:0 2>$null
    $line = $out | Where-Object { $_ -match '^\s*(Bytes|字节)\s*:' } | Select-Object -First 1
    if ($line -match ':\s*(\d+)') { return [math]::Round([double]$matches[1] / 1GB, 2) }
    return 0
}

function Get-BestDataDrive {
    $vols = Get-Volume | Where-Object {
        $_.DriveLetter -and $_.DriveLetter -ne 'C' -and $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq 'NTFS' -and ($_.SizeRemaining / 1GB) -ge 15
    } | Sort-Object SizeRemaining -Descending
    if ($vols) { return "$($vols[0].DriveLetter):" }
    return $null
}

function Invoke-Elevated([string]$ScriptPath) {
    Write-Host "  -> 需要管理员权限，请在系统弹窗中点击 [是]..." -ForegroundColor Yellow
    try {
        $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$ScriptPath`""
        return $p.ExitCode
    } catch {
        Write-Host "  [已取消] 未授予管理员权限。" -ForegroundColor Yellow
        return -1
    }
}

# 加载模块（src\ 迁移中心 + 执行引擎）
foreach ($mod in @('src\WinDoctor_Migrate.ps1','src\WinDoctor_Actions.ps1')) {
    $mp = Join-Path $ScriptRoot $mod
    if (Test-Path $mp) { . $mp }
}

# 物理显示器刷新率检测
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class WdDisplay4 {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
        public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation;
        public int dmDisplayFixedOutput; public short dmColor; public short dmDuplex; public short dmYResolution;
        public short dmTTOption; public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight;
        public int dmDisplayFlags; public int dmDisplayFrequency;
    }
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
    public static List<string> Check() {
        var res = new List<string>();
        var d = new DISPLAY_DEVICE(); d.cb = Marshal.SizeOf(d);
        for (uint id = 0; EnumDisplayDevices(null, id, ref d, 0); id++) {
            if ((d.StateFlags & 1) != 0) {
                var cur = new DEVMODE(); cur.dmSize = (short)Marshal.SizeOf(cur);
                EnumDisplaySettings(d.DeviceName, -1, ref cur);
                int maxCur = cur.dmDisplayFrequency;
                var m = new DEVMODE(); m.dmSize = (short)Marshal.SizeOf(m);
                for (int i = 0; EnumDisplaySettings(d.DeviceName, i, ref m); i++) {
                    if (m.dmPelsWidth == cur.dmPelsWidth && m.dmPelsHeight == cur.dmPelsHeight && m.dmDisplayFrequency > maxCur)
                        maxCur = m.dmDisplayFrequency;
                }
                res.Add(string.Format("{0}|{1}|{2}x{3}|{4}|{5}", d.DeviceName, d.DeviceString, cur.dmPelsWidth, cur.dmPelsHeight, cur.dmDisplayFrequency, maxCur));
            }
            d.cb = Marshal.SizeOf(d);
        }
        return res;
    }
}
"@ -ErrorAction SilentlyContinue

function Classify-StartupItem([string]$Name, [string]$Cmd) {
    $text = "$Name $Cmd"
    if ($text -match 'SecurityHealth|Windows Defender|RtkAud|Realtek|Waves|Dolby|SynTP|ELAN|ETDCtrl|igfx|nvbackend|Radeon|AMD|Everything|Input|IME|ctfmon|Huawei\\PCManager|Lenovo|Dell|HP\\|Asus') { return '保留' }
    if ($text -match 'Quark|BaiduYun|BaiduNetdisk|YunDetect|MicrosoftEdgeAutoLaunch|Thunder|Xunlei|iQIYI|QQLive|TencentVideo|Youku|Bilibili|CloudMusic|QQMusic|Kugou|Kuwo|WPS|Kingsoft|AdobeGC|AdobeAAM|CCXProcess|Creative Cloud|OneDrive|Teams|PowerAutomate|Spotify|EpicGames|Battle\.net|WeGame|Origin|EA Desktop|Uplay|GOG|Sogou.*Update|2345|360|Ludashi|YoudaoDict|DingTalk|Feishu|Lark|Aliyun|Pinduoduo|Taobao|Weibo|Sunlogin|ToDesk|AnyDesk') { return '建议停用' }
    return '需确认'
}

function Classify-ServiceItem([string]$Name, [string]$Display, [string]$Path) {
    $text = "$Name $Display $Path"
    # 绝不误伤的核心安全、声卡、显卡、虚拟化、主流代理/办公、厂商关键热键服务
    if ($text -match 'Defender|Security|Realtek|Intel|NVIDIA|AMD|ClickToRun|Everything|WSL|WinFsp|Clash|Mihomo|v2ray|PCManager|MateBookService|HwPCCore|Lenovo|Dell|HP|Synaptics') { return '保留' }
    # 明确常见可改手动的第三方常驻（音频注入、推广更新、独立应用市场、未用远控、老旧遥测）
    if ($text -match 'Nahimic|SonicStudio|AppGalleryService|ToDesk_Service|Sunlogin|Oray|Deskflow|AdobeARMservice|AdobeUpdateService|AGSService|gupdate|edgeupdate|BraveUpdate|WPSCloudSvr|Kingsoft|QiyiService|Thunder|Xunlei|Baidu|Quark|DSAService|DSAUpdateService|IntelTelemetry|IntelCollector|ArmouryCrate.*LiveUpdate|Razer.*Update|LGHUB.*Updater') { return '建议停用' }
    return '需确认'
}

function Esc-Html([string]$s) {
    if (-not $s) { return '' }
    return $s.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;')
}

# ==============================================================================
# 可视化 HTML 报告（含前后对比面板 + 8大维度完整看板）
# ==============================================================================
function Export-VisualHtmlReport($St, $Base) {
    $scoreColor = if ($St.Score -ge 85) { '#10b981' } elseif ($St.Score -ge 65) { '#f59e0b' } else { '#ef4444' }
    $scoreLabel = if ($St.Score -ge 85) { '状态良好' } elseif ($St.Score -ge 65) { '建议优化' } else { '急需优化' }

    $diffHtml = ''
    if ($Base) {
        $cDiff = [math]::Round($St.CFreeGB - $Base.CFreeGB, 2)
        $sDiff = $St.Score - $Base.Score
        $diffHtml = @"
<h2>优化前后量化对比（本次会话）</h2>
<div class="panel"><table>
  <tr><th>指标</th><th>优化前</th><th>当前最新</th><th>变化</th></tr>
  <tr><td>综合健康评分</td><td>$($Base.Score) 分</td><td><b>$($St.Score) 分</b></td><td style="color:#34d399;font-weight:700">$(if($sDiff -ge 0){"+$sDiff"}else{"$sDiff"}) 分</td></tr>
  <tr><td>C 盘剩余空间</td><td>$($Base.CFreeGB) GB</td><td><b>$($St.CFreeGB) GB</b></td><td style="color:#34d399;font-weight:700">$(if($cDiff -ge 0){"+$cDiff"}else{"$cDiff"}) GB</td></tr>
  <tr><td>建议停用自启/服务</td><td>$($Base.DisableCount) 项</td><td><b>$($St.DisableCount) 项</b></td><td>$(if($St.DisableCount -lt $Base.DisableCount){"减少 $($Base.DisableCount - $St.DisableCount) 项"}else{"持平"})</td></tr>
  <tr><td>内存占用率</td><td>$($Base.RamPct)%</td><td><b>$($St.RamPct)%</b></td><td>$([math]::Round($St.RamPct - $Base.RamPct, 1))%</td></tr>
  <tr><td>网关延迟</td><td>$($Base.GwPingMs) ms</td><td><b>$($St.GwPingMs) ms</b></td><td>—</td></tr>
</table></div>
"@
    }

    $findingHtml = if ($St.Findings.Count -eq 0) { '<div class="card ok">✅ 全部 8 大维度体检过关，没有明显隐患！</div>' } else {
        ($St.Findings | ForEach-Object {
            $cls = if ($_.Level -eq 'RED') { 'bad' } else { 'warn' }
            $ico = if ($_.Level -eq 'RED') { '🔴' } else { '🟡' }
            "<div class='card $cls'>$ico $(Esc-Html $_.Msg)</div>"
        }) -join "`n"
    }

    $volHtml = ($St.Volumes | ForEach-Object {
        $usedPct = [math]::Round(100 - $_.FreePct, 1)
        $barCol = if ($_.Letter -eq 'C' -and $_.FreePct -lt 15) { '#ef4444' } elseif ($_.Letter -eq 'C' -and $_.FreePct -lt 25) { '#f59e0b' } else { '#3b82f6' }
        "<div class='bar-row'><div class='bar-lbl'><b>$($_.Letter): 盘</b> — 剩余 $($_.FreeGB) GB / $($_.TotalGB) GB ($($_.FreePct)% 可用)</div><div class='bar-bg'><div class='bar-fill' style='width:${usedPct}%;background:$barCol'></div></div></div>"
    }) -join "`n"

    $cleanRows = if ($St.CleanList.Count -gt 0) { ($St.CleanList | ForEach-Object { "<tr><td>$(Esc-Html $_.Name)</td><td class='num'>$($_.GB) GB</td><td><span class='badge ok'>安全可清</span></td></tr>" }) -join "`n" } else { '<tr><td colspan="3">C 盘垃圾极少</td></tr>' }
    $migRows = if ($St.MigCandidates.Count -gt 0) { ($St.MigCandidates | Select-Object -First 12 | ForEach-Object { "<tr><td><b>$(Esc-Html $_.Name)</b><br><small>$(Esc-Html $_.FullPath)</small></td><td>$(Esc-Html $_.Desc)</td><td class='num'>$($_.GB) GB</td><td><span class='badge warn'>$(Esc-Html $_.Tag)</span></td></tr>" }) -join "`n" } else { '<tr><td colspan="4">未检出 >=0.3 GB 可迁大目录</td></tr>' }
    $startRows = if ($St.AllControlItems.Count -gt 0) { ($St.AllControlItems | Sort-Object @{E={if($_.Category -eq '建议停用'){0}elseif($_.Category -eq '需确认'){1}else{2}}} | Select-Object -First 30 | ForEach-Object { $b = if($_.Category -eq '建议停用'){'bad'}elseif($_.Category -eq '保留'){'ok'}else{'warn'}; "<tr><td>$(Esc-Html $_.Name)</td><td>$($_.Type)</td><td><span class='badge $b'>$($_.Category)</span></td></tr>" }) -join "`n" } else { '<tr><td colspan="3">无第三方常驻项</td></tr>' }
    $errRows = if ($St.SysErrors.Count -gt 0) { ($St.SysErrors | ForEach-Object { "<tr><td>$(Esc-Html $_.Provider)</td><td>ID $($_.Id)</td><td class='num'>$($_.Count) 次</td><td>$($_.Latest)</td></tr>" }) -join "`n" } else { '<tr><td colspan="4">近 14 天无硬件/显卡/驱动/蓝屏关键报错 ✅</td></tr>' }
    $browserRows = if ($St.BrowserAudit.Count -gt 0) { ($St.BrowserAudit | ForEach-Object { "<tr><td>$($_.Name)</td><td>$($_.Procs) 进程 / 总 $($_.TotalMB) MB（扩展 $($_.ExtMB) MB）</td><td>缓存 $($_.CacheMB) MB / SW $($_.SwMB) MB</td><td>$($_.ExtCount) 个扩展</td></tr>" }) -join "`n" } else { '<tr><td colspan="4">未检测到 Edge/Chrome</td></tr>' }

    $html = @"
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="UTF-8"><title>WinDoctor v$($script:AppVersion) 全维度体检报告 - $env:COMPUTERNAME</title>
<style>
  body { font-family: "Microsoft YaHei", "Segoe UI", sans-serif; background: #0f172a; color: #e2e8f0; margin: 0; padding: 24px; line-height: 1.6; }
  .wrap { max-width: 980px; margin: 0 auto; }
  .hero { display: flex; justify-content: space-between; align-items: center; background: #1e293b; border-radius: 16px; padding: 24px 28px; margin-bottom: 20px; border: 1px solid #334155; }
  .score { font-size: 54px; font-weight: 800; color: $scoreColor; line-height: 1; }
  .score-sub { font-size: 14px; color: $scoreColor; font-weight: 600; margin-top: 6px; text-align: center; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px; margin-bottom: 20px; }
  .kpi { background: #1e293b; border: 1px solid #334155; border-radius: 12px; padding: 14px 16px; }
  .kpi .k { font-size: 12px; color: #94a3b8; } .kpi .v { font-size: 17px; font-weight: 700; margin-top: 4px; color: #f8fafc; }
  h2 { font-size: 16px; color: #38bdf8; margin: 22px 0 10px; border-left: 4px solid #38bdf8; padding-left: 10px; }
  .card { padding: 11px 15px; border-radius: 10px; margin-bottom: 8px; font-size: 14px; }
  .card.bad { background: rgba(239,68,68,.15); border: 1px solid rgba(239,68,68,.4); }
  .card.warn { background: rgba(245,158,11,.14); border: 1px solid rgba(245,158,11,.38); }
  .card.ok { background: rgba(16,185,129,.14); border: 1px solid rgba(16,185,129,.38); }
  .panel { background: #1e293b; border: 1px solid #334155; border-radius: 12px; padding: 15px; margin-bottom: 14px; }
  .bar-row { margin-bottom: 10px; } .bar-lbl { font-size: 13px; margin-bottom: 4px; }
  .bar-bg { height: 10px; background: #0f172a; border-radius: 99px; overflow: hidden; } .bar-fill { height: 100%; border-radius: 99px; }
  table { width: 100%; border-collapse: collapse; font-size: 13px; }
  th, td { text-align: left; padding: 8px 10px; border-bottom: 1px solid #334155; }
  th { color: #94a3b8; font-weight: 600; } td.num { text-align: right; font-variant-numeric: tabular-nums; font-weight: 600; }
  small { color: #94a3b8; font-size: 11px; }
  .badge { display: inline-block; padding: 2px 8px; border-radius: 99px; font-size: 11px; font-weight: 600; }
  .badge.ok { background: rgba(16,185,129,.2); color: #34d399; } .badge.warn { background: rgba(245,158,11,.2); color: #fbbf24; } .badge.bad { background: rgba(239,68,68,.2); color: #f87171; }
  .foot { text-align: center; color: #64748b; font-size: 12px; margin-top: 24px; }
</style></head><body><div class="wrap">
  <div class="hero">
    <div>
      <div style="font-size:22px;font-weight:800;">WinDoctor v$($script:AppVersion) 全维度电脑体检报告</div>
      <div style="color:#94a3b8;font-size:13px;margin-top:4px;">设备: $(Esc-Html $St.Model) ($(if($St.IsLaptop){'笔记本'}else{'台式机'})) ｜ 时间: $(Get-Date -Format 'yyyy-MM-dd HH:mm')</div>
      <div style="color:#94a3b8;font-size:13px;">CPU: $(Esc-Html $St.CpuName) ｜ 内存: $($St.TotalRamGB) GB ｜ 网络: $(Esc-Html $St.NetSummary)</div>
    </div>
    <div><div class="score">$($St.Score)</div><div class="score-sub">$scoreLabel</div></div>
  </div>
  <div class="grid">
    <div class="kpi"><div class="k">C 盘剩余空间</div><div class="v">$($St.CFreeGB) GB ($($St.CFreePct)%)</div></div>
    <div class="kpi"><div class="k">一键可清纯垃圾</div><div class="v">约 $($St.TotalSafeCleanGB) GB</div></div>
    <div class="kpi"><div class="k">可软链迁出大目录</div><div class="v">约 $($St.TotalMigGB) GB</div></div>
    <div class="kpi"><div class="k">建议停用自启/服务</div><div class="v">$($St.DisableCount) 项</div></div>
  </div>
  $diffHtml
  <h2>自动诊断结论（按优先级排序）</h2>$findingHtml
  <h2>磁盘分区空间</h2><div class="panel">$volHtml</div>
  <h2>浏览器深度体检（Edge / Chrome）</h2><div class="panel"><table><tr><th>浏览器</th><th>实时内存</th><th>磁盘膨胀</th><th>扩展数</th></tr>$browserRows</table></div>
  <h2>近 14 天硬件 / 驱动 / 蓝屏关键报错</h2><div class="panel"><table><tr><th>来源</th><th>事件 ID</th><th style="text-align:right">次数</th><th>最新时间</th></tr>$errRows</table></div>
  <h2>C 盘可直接清理纯垃圾</h2><div class="panel"><table><tr><th>项目</th><th style="text-align:right">体积</th><th>安全性</th></tr>$cleanRows</table></div>
  <h2>C 盘可安全软链迁出大目录（菜单按 [M]）</h2><div class="panel"><table><tr><th>目录与路径</th><th>说明</th><th style="text-align:right">体积</th><th>提示</th></tr>$migRows</table></div>
  <h2>开机自启、计划任务与第三方常驻服务分级（菜单按 [3]）</h2><div class="panel"><table><tr><th>名称</th><th>类型</th><th>建议</th></tr>$startRows</table></div>
  <div class="foot">WinDoctor v$($script:AppVersion) 全只读体检报告 ｜ 回到窗口按 [1] 一键安全优化，按 [M] 进入空间搬家中心，按 [9] 生成前后对比，按 [R] 随时一键还原。</div>
</div></body></html>
"@
    $html | Set-Content -Path $ReportHtml -Encoding UTF8
}

# ==============================================================================
# 第一阶段：8 大维度全自动只读体检引擎
# ==============================================================================
function Run-FullDiagnosis {
    $script:ReportLines.Clear()
    $st = [ordered]@{}
    $findings = New-Object System.Collections.Generic.List[object]
    $score = 100

    Write-Host "`n正在进行 8 大维度全自动只读体检，请稍候约 15-25 秒（不修改任何文件）..." -ForegroundColor Cyan

    # --- 维度 1：硬件、显示器高刷、电源计划、笔记本电池 ---
    $os = Get-CimInstance Win32_OperatingSystem
    $cs = Get-CimInstance Win32_ComputerSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $bat = Get-CimInstance Win32_Battery | Select-Object -First 1
    $isLaptop = ($cs.PCSystemType -eq 2) -or ($null -ne $bat)
    $isX3D = $cpu.Name -match 'X3D'
    $totRam = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
    $usedRam = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB, 1)
    $ramPct = [math]::Round(($usedRam / $totRam) * 100, 1)
    $mc = Get-Process -Name 'Memory Compression' -ErrorAction SilentlyContinue
    $mcMB = if ($mc) { [math]::Round($mc.WorkingSet64 / 1MB, 0) } else { 0 }

    $st.IsLaptop = $isLaptop; $st.IsX3D = $isX3D; $st.TotalRamGB = $totRam; $st.RamPct = $ramPct
    $st.Model = "$($cs.Manufacturer) $($cs.Model)".Trim(); $st.CpuName = $cpu.Name.Trim()
    $st.DataDrive = Get-BestDataDrive

    $schemeStr = (powercfg /getactivescheme 2>$null) -join ''
    $activeGuid = if ($schemeStr -match '([0-9a-fA-F-]{36})') { $matches[1] } else { '' }
    $st.ActiveSchemeGuid = $activeGuid
    $isPowerSaver = ($activeGuid -eq 'a1841308-3541-4fab-bc81-f71556f20b4a')
    $st.PowerPlanBad = ($isPowerSaver -and -not $isLaptop) -or ($isX3D -and $activeGuid -ne '381b4222-f694-41f0-9685-ff5bb260df2e')
    if ($isPowerSaver -and -not $isLaptop) {
        $score -= 10
        $findings.Add([PSCustomObject]@{ Level='RED'; Msg="台式机当前误设为「节能」电源计划，会严重压低 CPU 睿频导致卡顿！菜单 [1] 或 [4] 可一键恢复平衡模式。" })
    } elseif ($isX3D -and $activeGuid -ne '381b4222-f694-41f0-9685-ff5bb260df2e') {
        $score -= 6
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="检测到 AMD X3D 处理器但电源计划非「平衡」，建议切回「平衡」并安装最新 AMD 芯片组驱动。" })
    }

    if ($ramPct -ge 85 -or $mcMB -ge 1500) {
        $score -= 8
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="内存负载偏高 ($ramPct%，内存压缩 ${mcMB} MB)，建议精简开机自启与浏览器扩展。" })
    }

    # 显卡驱动年龄 & 物理高刷屏
    Get-CimInstance Win32_VideoController | ForEach-Object {
        $age = if ($_.DriverDate) { [math]::Round(((Get-Date) - $_.DriverDate).TotalDays / 365.0, 1) } else { 0 }
        $isRealGpu = $_.Name -notmatch 'Virtual|Basic|Remote|Parsec|ToDesk|GameViewer|Oray|DisplayLink'
        if ($isRealGpu -and $age -ge 2.0) {
            $score -= 8
            $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="显卡「$($_.Name)」驱动已 ${age} 年未更新 ($($_.DriverDate.ToString('yyyy-MM')))，建议前往官网更新。" })
        }
    }
    if ('WdDisplay4' -as [type]) {
        foreach ($row in [WdDisplay4]::Check()) {
            $p = $row -split '\|'
            if ($p.Count -ge 5) {
                $curHz = [int]$p[3]; $maxHz = [int]$p[4]
                if (($p[1] -notmatch 'Virtual|GameViewer|ToDesk|Parsec|Oray|Remote') -and ($maxHz -ge $curHz + 20)) {
                    $score -= 10
                    $findings.Add([PSCustomObject]@{ Level='RED'; Msg="物理显示器支持 ${maxHz}Hz 高刷，但当前误开在 ${curHz}Hz！请到「设置 -> 系统 -> 显示 -> 高级显示」调回 ${maxHz}Hz。" })
                }
            }
        }
    }

    # --- 维度 2：磁盘、SMART、虚拟内存与近 14 天系统事件日志 ---
    $vols = @()
    Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' } | Sort-Object DriveLetter | ForEach-Object {
        $fg = [math]::Round($_.SizeRemaining/1GB, 2); $tg = [math]::Round($_.Size/1GB, 1)
        $pct = if ($_.Size -gt 0) { [math]::Round(($_.SizeRemaining/$_.Size)*100, 1) } else { 0 }
        $vols += [PSCustomObject]@{ Letter=$_.DriveLetter; FreeGB=$fg; TotalGB=$tg; FreePct=$pct }
    }
    $st.Volumes = $vols
    $cV = $vols | Where-Object { $_.Letter -eq 'C' } | Select-Object -First 1
    $st.CFreeGB = $cV.FreeGB; $st.CFreePct = $cV.FreePct
    if ($cV.FreePct -lt 10) { $score -= 22 } elseif ($cV.FreePct -lt 18) { $score -= 12 }

    Get-PhysicalDisk | ForEach-Object {
        if ($_.HealthStatus -ne 'Healthy') {
            $score -= 25
            $findings.Add([PSCustomObject]@{ Level='RED'; Msg="硬盘「$($_.FriendlyName)」健康状态异常 ($($_.HealthStatus))，请立刻备份重要数据！" })
        }
    }
    $pfUse = Get-CimInstance Win32_PageFileUsage | Select-Object -First 1
    $st.PageFileOnC = ($pfUse -and $pfUse.Name -like 'C:\*')
    $st.PageFileGB = if ($pfUse) { [math]::Round($pfUse.AllocatedBaseSize / 1024, 1) } else { 0 }
    if ($st.PageFileOnC -and $cV.FreePct -lt 20 -and $st.DataDrive) {
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="虚拟内存 (C:\pagefile.sys) 占用 $($st.PageFileGB) GB C 盘空间，可在菜单 [4] 迁至 $($st.DataDrive)。" })
    }

    # 近 14 天硬件/显卡/蓝屏/Wi-Fi/USB 关键报错（修复干净的 try/catch 循环）
    $since14 = (Get-Date).AddDays(-14)
    $sysErrors = New-Object System.Collections.Generic.List[object]
    foreach ($ep in @('WHEA-Logger','Display','nvlddmkm','amdkmdag','dxgkrnl','Microsoft-Windows-Kernel-Power','BugCheck','disk','stornvme','Netwtw10','Netwtw12','Netwtw14','Microsoft-Windows-USB-USBHUB3')) {
        $evs = $null
        try { $evs = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName=$ep; StartTime=$since14; Level=1,2,3} -MaxEvents 50 -ErrorAction Stop } catch { $evs = $null }
        if ($evs) {
            $evs | Group-Object Id | ForEach-Object {
                $sysErrors.Add([PSCustomObject]@{ Provider=$ep; Id=$_.Name; Count=$_.Count; Latest=$_.Group[0].TimeCreated.ToString('MM-dd HH:mm') })
            }
        }
    }
    $st.SysErrors = $sysErrors
    if (($sysErrors | Where-Object { $_.Provider -match 'WHEA|BugCheck|disk|stornvme' }).Count -gt 0) {
        $score -= 12
        $findings.Add([PSCustomObject]@{ Level='RED'; Msg="近 14 天系统日志出现硬件/蓝屏/磁盘异常报错（详见 HTML 报告），建议排查硬件稳定性或更新驱动。" })
    }
    if (($sysErrors | Where-Object { $_.Provider -match 'nvlddmkm|amdkmdag|Display' }).Count -gt 0) {
        $score -= 8
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="近 14 天出现显卡驱动重置 (TDR) 报错，建议更新或重装最新显卡驱动。" })
    }

    # --- 维度 3：网络全链路体检（百兆降速 / Wi-Fi / DNS 测速 / 可选 Bufferbloat） ---
    $wlanNic = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and -not $_.Virtual -and ($_.InterfaceDescription -match 'Wi-Fi|Wireless|802\.11' -or $_.Name -eq 'WLAN') } | Select-Object -First 1
    $ethNic = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and -not $_.Virtual -and $_.InterfaceDescription -notmatch 'Wi-Fi|Wireless|802\.11|Bluetooth|Virtual|Hyper-V|WSL|ZeroTier|Tailscale|Sangfor|TAP|TUN' } | Select-Object -First 1
    $st.WlanName = if ($wlanNic) { $wlanNic.Name } else { $null }
    $st.EthName = if ($ethNic) { $ethNic.Name } else { $null }
    $activeNic = if ($ethNic) { $ethNic } else { $wlanNic }
    $st.ActiveNicName = if ($activeNic) { $activeNic.Name } else { $null }
    $st.NetSummary = if ($activeNic) { "$($activeNic.Name) ($($activeNic.LinkSpeed))" } else { '未连接' }

    if ($ethNic -and $ethNic.LinkSpeed -match '^100 Mbps|^10 Mbps') {
        $score -= 10
        $findings.Add([PSCustomObject]@{ Level='RED'; Msg="有线网口当前仅协商在 $($ethNic.LinkSpeed)！极可能是老旧百兆网线/接触不良或路由器百兆口限制，更换超五类/六类网线即可跑满千兆。" })
    }
    if ($wlanNic) {
        $wAge = if ($wlanNic.DriverDate) { [math]::Round(((Get-Date) - [datetime]$wlanNic.DriverDate).TotalDays / 365.0, 1) } else { 0 }
        if ($wAge -ge 2.0) { $score -= 6; $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="Wi-Fi 驱动已 ${wAge} 年未更新，若偶尔断流/丢包建议升级官方无线驱动。" }) }
        $wInfo = netsh wlan show interfaces 2>$null
        $band = (($wInfo | Select-String 'Band|波段') -replace '.*:\s*','').Trim()
        if ($band -match '2\.4') {
            $score -= 5
            $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="Wi-Fi 当前连在较慢的 2.4GHz 频段，可在菜单 [5] 设置首选 5GHz（带 20 秒断网自动回滚）。" })
        }
    }
    $gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop
    $st.Gateway = $gw
    $gwPing = if ($gw) { [math]::Round(((Test-Connection $gw -Count 3 -ErrorAction SilentlyContinue).ResponseTime | Measure-Object -Average).Average, 1) } else { -1 }
    $extPing = [math]::Round(((Test-Connection 223.5.5.5 -Count 3 -ErrorAction SilentlyContinue).ResponseTime | Measure-Object -Average).Average, 1)
    $st.GwPingMs = $gwPing; $st.ExtPingMs = $extPing

    # DNS 测速对比（本机默认 DNS vs 223.5.5.5）
    $curDns = if ($activeNic) { (Get-DnsClientServerAddress -InterfaceAlias $activeNic.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Select-Object -First 1 } else { $null }
    $st.CurrentDns = $curDns; $st.DnsSlow = $false
    if ($curDns) {
        $sw1 = [Diagnostics.Stopwatch]::StartNew(); Resolve-DnsName 'www.taobao.com' -Server $curDns -Type A -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue | Out-Null; $sw1.Stop()
        $sw2 = [Diagnostics.Stopwatch]::StartNew(); Resolve-DnsName 'www.taobao.com' -Server '223.5.5.5' -Type A -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue | Out-Null; $sw2.Stop()
        $st.CurrentDnsMs = $sw1.ElapsedMilliseconds; $st.BestPubDnsMs = $sw2.ElapsedMilliseconds
        if ($sw1.ElapsedMilliseconds -ge 60 -and $sw2.ElapsedMilliseconds -lt 25) {
            $st.DnsSlow = $true
            $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="当前 DNS ($curDns) 响应偏慢 ($($sw1.ElapsedMilliseconds) ms vs 公共 DNS $($sw2.ElapsedMilliseconds) ms)。若无路由器旁路代理，可在菜单 [5] 一键提速。" })
        }
    }

    # --- 维度 4：浏览器深度体检（内存拆解 + Service Worker + 扩展数） ---
    $browserAudit = New-Object System.Collections.Generic.List[object]
    foreach ($b in @(
        @{ Name='Edge';   Proc='msedge'; Root="$env:LOCALAPPDATA\Microsoft\Edge\User Data" },
        @{ Name='Chrome'; Proc='chrome'; Root="$env:LOCALAPPDATA\Google\Chrome\User Data" }
    )) {
        if (-not (Test-Path $b.Root)) { continue }
        $bps = Get-CimInstance Win32_Process -Filter "Name='$($b.Proc).exe'" -ErrorAction SilentlyContinue
        $totMB = if ($bps) { [math]::Round(($bps | Measure-Object WorkingSetSize -Sum).Sum / 1MB, 0) } else { 0 }
        $extMB = if ($bps) { [math]::Round((($bps | Where-Object { $_.CommandLine -match '--extension-process' } | Measure-Object WorkingSetSize -Sum).Sum) / 1MB, 0) } else { 0 }
        $def = Join-Path $b.Root 'Default'
        $cMB = [math]::Round(((Get-RoboGB (Join-Path $def 'Cache')) + (Get-RoboGB (Join-Path $def 'Code Cache')) + (Get-RoboGB (Join-Path $def 'GPUCache'))) * 1024, 0)
        $swMB = [math]::Round((Get-RoboGB (Join-Path $def 'Service Worker')) * 1024, 0)
        $extCnt = if (Test-Path (Join-Path $def 'Extensions')) { (Get-ChildItem (Join-Path $def 'Extensions') -Directory -ErrorAction SilentlyContinue).Count } else { 0 }
        $browserAudit.Add([PSCustomObject]@{ Name=$b.Name; Procs=($bps | Measure-Object).Count; TotalMB=$totMB; ExtMB=$extMB; CacheMB=$cMB; SwMB=$swMB; ExtCount=$extCnt })
        if ($extMB -ge 400 -or $extCnt -ge 15) {
            $score -= 4
            $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="$($b.Name) 装了 $extCnt 个扩展（实时占 ${extMB} MB 内存）且 Service Worker 占 ${swMB} MB，建议打开 $($b.Proc)://extensions 精简。" })
        }
    }
    $st.BrowserAudit = $browserAudit

    # --- 维度 5 & 6：开机自启、计划任务、第三方常驻服务、卡顿钩子与右键菜单 ---
    $allCtrl = New-Object System.Collections.Generic.List[object]
    foreach ($loc in @(
        @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Hive='HKCU'; Sub='Run'; Admin=$false },
        @{ Path='HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'; Hive='HKLM'; Sub='Run'; Admin=$true },
        @{ Path='HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Hive='HKLM'; Sub='Run32'; Admin=$true }
    )) {
        $props = Get-ItemProperty -Path $loc.Path -ErrorAction SilentlyContinue
        if (-not $props) { continue }
        $props.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS(Path|ParentPath|ChildName|Drive|Provider)$' } | ForEach-Object {
            $apVal = (Get-ItemProperty "$($loc.Hive):\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\$($loc.Sub)" -Name $_.Name -ErrorAction SilentlyContinue).($_.Name)
            if ($apVal -and $apVal[0] -ne 2 -and $apVal[0] -ne 6) { return }
            $allCtrl.Add([PSCustomObject]@{ Type='RegRun'; Category=(Classify-StartupItem $_.Name ([string]$_.Value)); Name=$_.Name; Cmd=[string]$_.Value; Path=$loc.Path; Admin=$loc.Admin })
        }
    }
    $taskRegex = '^(QuarkUpdaterTask.*|PlatformExperiencesHelper_.*|RunPlatformExperienceHelper_.*|OneDrive (Startup|Standalone Update|Reporting) Task-.*|WPS.*Update.*|Sogou.*|Baidu.*Update.*|Adobe.*Updater.*)$'
    Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' -and $_.TaskName -match $taskRegex } | ForEach-Object {
        $allCtrl.Add([PSCustomObject]@{ Type='Task'; Category='建议停用'; Name="$($_.TaskPath)$($_.TaskName)"; Cmd=$_.TaskName; Path=$_.TaskPath; Admin=$false })
    }
    # 动态扫描非微软第三方自动启动运行服务（核心升级！）
    Get-CimInstance Win32_Service | Where-Object {
        $_.State -eq 'Running' -and $_.StartMode -eq 'Auto' -and $_.PathName -notmatch 'C:\\Windows\\system32\\svchost\.exe|C:\\Windows\\System32\\|C:\\Windows\\servicing|Windows Defender'
    } | ForEach-Object {
        $cat = Classify-ServiceItem $_.Name $_.DisplayName $_.PathName
        if ($cat -ne '保留') {
            $allCtrl.Add([PSCustomObject]@{ Type='Service'; Category=$cat; Name=$_.Name; Cmd=$_.DisplayName; Path=$_.PathName; Admin=$true })
        }
    }
    $st.AllControlItems = $allCtrl
    $st.DisableCount = (@($allCtrl | Where-Object { $_.Category -eq '建议停用' })).Count
    if ($st.DisableCount -gt 0) {
        $score -= [math]::Min(14, $st.DisableCount * 3)
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="检出 $($st.DisableCount) 项常见拖慢性能的自启/计划任务/第三方常驻服务，可在菜单 [1] 或 [3] 一键停用/改手动。" })
    }

    # 卡顿叠加层/音频钩子检测
    $hookProcs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match 'Nahimic|SonicStudio|Overwolf|360tray|360Safe|ComputerZ|Ludashi' } | Select-Object -ExpandProperty ProcessName -Unique)
    if ($hookProcs.Count -gt 0) {
        $score -= 5
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="检测到常见高冲突音频/叠加层常驻进程 ($($hookProcs -join ', '))，容易引起游戏或桌面微卡顿。" })
    }

    # 右键菜单扩展
    $ctxBloat = New-Object System.Collections.Generic.List[object]
    foreach ($ck in @('Registry::HKEY_CLASSES_ROOT\*\shellex\ContextMenuHandlers','Registry::HKEY_CLASSES_ROOT\Directory\shellex\ContextMenuHandlers','Registry::HKEY_CLASSES_ROOT\Directory\Background\shellex\ContextMenuHandlers')) {
        Get-ChildItem -LiteralPath $ck -ErrorAction SilentlyContinue | ForEach-Object {
            $n = $_.PSChildName.Trim()
            if ($n -eq 'EPP' -or $n -match '^\{') { return }
            $clsid = (Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue).'(default)'
            $dll = if ($clsid -match '^\{') { (Get-ItemProperty -LiteralPath "Registry::HKEY_CLASSES_ROOT\CLSID\$clsid\InprocServer32" -ErrorAction SilentlyContinue).'(default)' } else { '' }
            if ($dll -and $dll -notmatch 'C:\\Windows\\system32\\|C:\\Windows\\SysWOW64\\|%SystemRoot%|shell32\.dll|Windows Defender') {
                $ctxBloat.Add([PSCustomObject]@{ RegPath=$_.PSPath; KeyBase=($ck -replace 'Registry::HKEY_CLASSES_ROOT\\','HKCR\'); Name=$_.PSChildName; Dll=$dll })
            }
        }
    }
    $st.ContextBloat = $ctxBloat

    # --- 维度 7：C 盘纯垃圾 + 大目录迁移扫描 + 休眠/笔记本防发烫 ---
    $cleanList = New-Object System.Collections.Generic.List[object]
    foreach ($sc in @(
        @{ Id='UserTemp';   Name='用户临时文件 (Temp)';               Path=$env:TEMP;                                          Admin=$false; Mode='CleanDir' },
        @{ Id='WinTemp';    Name='系统临时文件 (Windows\Temp)';       Path='C:\Windows\Temp';                                  Admin=$true;  Mode='CleanDir' },
        @{ Id='CrashDumps'; Name='应用崩溃日志 (CrashDumps)';         Path="$env:LOCALAPPDATA\CrashDumps";                     Admin=$false; Mode='CleanDir' },
        @{ Id='D3DCache';   Name='DirectX 着色器缓存 (D3DSCache)';    Path="$env:LOCALAPPDATA\D3DSCache";                      Admin=$false; Mode='CleanDir' },
        @{ Id='NVCache';    Name='NVIDIA 解压残留 (C:\NVIDIA)';       Path='C:\NVIDIA';                                        Admin=$true;  Mode='RemoveDir' },
        @{ Id='AMDCache';   Name='AMD 解压残留 (C:\AMD)';             Path='C:\AMD';                                           Admin=$true;  Mode='RemoveDir' },
        @{ Id='WinUpd';     Name='Windows 更新下载缓存';              Path='C:\Windows\SoftwareDistribution\Download';         Admin=$true;  Mode='CleanDir' },
        @{ Id='DelivOpt';   Name='Windows 传递优化缓存';              Path='C:\Windows\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache'; Admin=$true; Mode='CleanDir' },
        @{ Id='WinRE';      Name='系统升级残留 (C:\$WinREAgent)';     Path='C:\$WinREAgent';                                   Admin=$true;  Mode='RemoveDir' }
    )) {
        $gb = Get-RoboGB $sc.Path
        if ($gb -ge 0.05) { $cleanList.Add([PSCustomObject]@{ Id=$sc.Id; Name=$sc.Name; Path=$sc.Path; GB=$gb; Admin=$sc.Admin; Mode=$sc.Mode }) }
    }
    foreach ($bs in @(
        @{ Name='Edge 浏览器纯缓存';   Proc='msedge';    Root="$env:LOCALAPPDATA\Microsoft\Edge\User Data" },
        @{ Name='Chrome 浏览器纯缓存'; Proc='chrome';    Root="$env:LOCALAPPDATA\Google\Chrome\User Data" },
        @{ Name='Brave 浏览器纯缓存';  Proc='brave';     Root="$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data" },
        @{ Name='360 浏览器纯缓存';    Proc='360se';     Root="$env:APPDATA\360se6\User Data" },
        @{ Name='360 极速浏览器缓存';  Proc='360chrome'; Root="$env:LOCALAPPDATA\360Chrome\Chrome\User Data" }
    )) {
        if (-not (Test-Path $bs.Root)) { continue }
        $profs = Get-ChildItem $bs.Root -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' }
        $bSum = 0.0; $bPaths = @()
        foreach ($pf in $profs) { foreach ($sub in @('Cache','Code Cache','GPUCache')) { $cp = Join-Path $pf.FullName $sub; if (Test-Path $cp) { $g = Get-RoboGB $cp; if ($g -gt 0) { $bSum += $g; $bPaths += $cp } } } }
        $bSum = [math]::Round($bSum, 2)
        if ($bSum -ge 0.1) { $cleanList.Add([PSCustomObject]@{ Id="Browser_$($bs.Proc)"; Name=$bs.Name; Path=($bPaths -join '|'); GB=$bSum; Admin=$false; Mode='BrowserCache'; Proc=$bs.Proc }) }
    }
    foreach ($ds in @(
        @{ Id='Dev_uv';    Name='Python uv 缓存';   Path="$env:LOCALAPPDATA\uv\cache";         Tool='uv' },
        @{ Id='Dev_npm';   Name='Node npm 缓存';    Path="$env:LOCALAPPDATA\npm-cache";        Tool='npm' },
        @{ Id='Dev_pip';   Name='Python pip 缓存';  Path="$env:LOCALAPPDATA\pip\Cache";        Tool='pip' },
        @{ Id='Dev_pnpm';  Name='pnpm store';       Path="$env:LOCALAPPDATA\pnpm\store";       Tool='pnpm' },
        @{ Id='Dev_yarn';  Name='Yarn 缓存';        Path="$env:LOCALAPPDATA\Yarn\Cache";       Tool='yarn' },
        @{ Id='Dev_nuget'; Name='NuGet 包缓存';     Path="$env:USERPROFILE\.nuget\packages";   Tool='nuget' }
    )) {
        $gb = Get-RoboGB $ds.Path
        if ($gb -ge 0.1) { $cleanList.Add([PSCustomObject]@{ Id=$ds.Id; Name=$ds.Name; Path=$ds.Path; GB=$gb; Admin=$false; Mode='DevCache'; Tool=$ds.Tool }) }
    }
    $st.CleanList = $cleanList; $st.CRecycleGB = Get-RoboGB 'C:\$Recycle.Bin'
    $st.TotalSafeCleanGB = [math]::Round(($cleanList | Measure-Object GB -Sum).Sum, 2)
    $migCands = if (Get-Command Get-MigratableCandidates -ErrorAction SilentlyContinue) { Get-MigratableCandidates -MinGB 0.3 } else { @() }
    $st.MigCandidates = $migCands; $st.TotalMigGB = [math]::Round(($migCands | Measure-Object GB -Sum).Sum, 2)

    if ($cV.FreePct -lt 15 -or $st.TotalSafeCleanGB -ge 3.0) {
        $findings.Add([PSCustomObject]@{ Level=$(if($cV.FreePct -lt 15){'RED'}else{'YELLOW'}); Msg="C 盘剩余 $($cV.FreeGB) GB ($($cV.FreePct)%)：按 [1] 可清 $($st.TotalSafeCleanGB) GB 纯垃圾，按 [M] 可将 $($st.TotalMigGB) GB 大目录无损软链迁出！" })
    }

    $hibFile = Get-Item 'C:\hiberfil.sys' -Force -ErrorAction SilentlyContinue
    $st.HiberGB = if ($hibFile) { [math]::Round($hibFile.Length / 1GB, 2) } else { 0 }
    if (-not $isLaptop -and $st.HiberGB -ge 2.0) {
        $score -= 5
        $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="台式机休眠文件 C:\hiberfil.sys 白占 $($st.HiberGB) GB，可在菜单 [4] 安全关闭。" })
    }
    if ($isLaptop) {
        $slpQ = (powercfg /q SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 29f6c1db-86da-48c5-9fdb-f2b67b1f44da 2>$null | Select-String '直流|DC') -join ''
        $hibQ = (powercfg /q SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 9d7815a6-7ee4-497e-8888-515a05f02364 2>$null | Select-String '直流|DC') -join ''
        $dcSleep = if ($slpQ -match '0x([0-9a-fA-F]+)') { [Convert]::ToInt32($matches[1], 16) } else { -1 }
        $dcHib = if ($hibQ -match '0x([0-9a-fA-F]+)') { [Convert]::ToInt32($matches[1], 16) } else { -1 }
        $wakeArmed = @(powercfg /devicequery wake_armed 2>$null | Where-Object { $_ -and $_.Trim() -ne '' -and $_ -notmatch '^NONE$|^无$' })
        $st.DcSleepSec = $dcSleep; $st.DcHibSec = $dcHib; $st.WakeArmed = $wakeArmed
        $st.BackpackRisk = ($dcSleep -eq 0) -or ($dcHib -gt 3600) -or ($wakeArmed.Count -gt 0)
        if ($st.BackpackRisk) {
            $score -= 8
            $findings.Add([PSCustomObject]@{ Level='YELLOW'; Msg="笔记本存在「放书包发烫」风险（电池睡眠设永不或外设可唤醒），按 [1] 或 [4] 一键加固。" })
        }
    }

    # --- 维度 8：安全底线、Defender、Roaming 联接坑 ---
    $roamIt = Get-Item "$env:USERPROFILE\AppData\Roaming" -Force -ErrorAction SilentlyContinue
    $st.RoamingIsWholeLink = ($roamIt -and (($roamIt.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0))
    if ($st.RoamingIsWholeLink) {
        $score -= 10
        $findings.Add([PSCustomObject]@{ Level='RED'; Msg="AppData\Roaming 整个目录被跨盘联接，会导致 Win11「照片」报「参数错误 (0x80070057)」，可在菜单 [7] 一键拆分修复！" })
    }
    $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if ($mp -and -not $mp.RealTimeProtectionEnabled) {
        $score -= 15
        $findings.Add([PSCustomObject]@{ Level='RED'; Msg="Windows Defender 实时保护未开启（如无其他杀毒请务必开启）。" })
    }

    $st.Score = [math]::Max(10, $score)
    $st.Findings = $findings

    # 首次体检留存基线用于优化后前后对比
    if (-not $script:FirstBaseline) {
        $script:FirstBaseline = [PSCustomObject]@{
            Score=$st.Score; CFreeGB=$st.CFreeGB; DisableCount=$st.DisableCount; RamPct=$st.RamPct; GwPingMs=$st.GwPingMs
        }
        $script:FirstBaseline | ConvertTo-Json | Set-Content -Path $BaselineFile -Encoding UTF8
        $baseToShow = $null
    } else {
        $baseToShow = $script:FirstBaseline
    }

    # 控制台清晰输出 + 生成可视化 HTML
    $sCol = if ($st.Score -ge 85) { 'Green' } elseif ($st.Score -ge 65) { 'Yellow' } else { 'Red' }
    Add-Line "============================================================================" Cyan
    Add-Line ("  WinDoctor v{0} 体检完成 | 综合评分: {1} / 100 | {2}" -f $script:AppVersion, $st.Score, $st.Model) $sCol
    Add-Line "============================================================================" Cyan
    Add-Line ("  C 盘剩余: {0} GB ({1}%) | 内存: {2}% | 网络: {3} (网关 {4}ms / 外网 {5}ms)" -f $st.CFreeGB, $st.CFreePct, $st.RamPct, $st.NetSummary, $st.GwPingMs, $st.ExtPingMs) White
    Add-Line ("  一键可清纯垃圾: {0} GB | 可软链迁出大目录: {1} GB ({2} 项) | 建议停用自启/服务: {3} 项" -f $st.TotalSafeCleanGB, $st.TotalMigGB, $st.MigCandidates.Count, $st.DisableCount) Cyan

    if ($baseToShow) {
        Write-Host ("`n  [前后对比] 评分: {0} -> {1} | C 盘: {2} GB -> {3} GB ({4} GB) | 冗余项: {5} -> {6}" -f $baseToShow.Score, $st.Score, $baseToShow.CFreeGB, $st.CFreeGB, $(if($st.CFreeGB -ge $baseToShow.CFreeGB){"+$([math]::Round($st.CFreeGB-$baseToShow.CFreeGB,2))"}else{"$([math]::Round($st.CFreeGB-$baseToShow.CFreeGB,2))"}), $baseToShow.DisableCount, $st.DisableCount) -ForegroundColor Green
    }

    Add-Line "`n  [核心诊断结论]" Yellow
    if ($findings.Count -eq 0) { Add-Line "    ✅ 全部 8 大维度体检过关，这台电脑非常健康！" Green }
    else {
        $i = 1
        foreach ($f in $findings) {
            Add-Line ("    {0}. [{1}] {2}" -f $i, $(if($f.Level -eq 'RED'){'严重'}else{'建议'}), $f.Msg) $(if($f.Level -eq 'RED'){'Red'}else{'Yellow'})
            $i++
        }
    }

    $script:ReportLines | Set-Content -Path $ReportTxt -Encoding UTF8
    Export-VisualHtmlReport $st $baseToShow
    Write-Host "`n>>> 可视化图形报告已保存: $ReportHtml (菜单按 [H] 用浏览器打开)" -ForegroundColor Green
    return $st
}

function Exec-RollbackMenu {
    Write-Host "`n=== [R] 内置一键回滚还原（支持还原自启、服务、电源/USB、虚拟内存、右键、网络及所有迁移目录） ===" -ForegroundColor Cyan
    $allRbs = @()
    Get-ChildItem $BackupRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 10 | ForEach-Object {
        $sn = $_.Name
        Get-ChildItem $_.FullName -Filter 'rollback_*.ps1' -File -ErrorAction SilentlyContinue | ForEach-Object {
            $allRbs += [PSCustomObject]@{ Session=$sn; Name=$_.Name; Full=$_.FullName; Admin=($_.Name -match '_admin\.ps1$') }
        }
    }
    if ($allRbs.Count -eq 0) { Write-Host "  暂无可回滚记录。" -ForegroundColor Gray; return }
    for ($i = 0; $i -lt $allRbs.Count; $i++) {
        Write-Host ("  [{0}] {1} \ {2} {3}" -f ($i + 1), $allRbs[$i].Session, $allRbs[$i].Name, $(if($allRbs[$i].Admin){'(需管理员)'}else{''})) Yellow
    }
    $sel = Read-Host "输入要回滚的编号（0 返回）"
    if ($sel -match '^\d+$' -and [int]$sel -ge 1 -and [int]$sel -le $allRbs.Count) {
        $t = $allRbs[[int]$sel - 1]
        if ($t.Admin) { Invoke-Elevated $t.Full | Out-Null } else { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $t.Full }
        Write-Host "  >>> 回滚完成！" -ForegroundColor Green
    }
}

# ==============================================================================
# 主交互入口（自适应看菜下碟菜单）
# ==============================================================================
$state = Run-FullDiagnosis

if ($AuditOnly) {
    Write-Host "`n[AuditOnly 只读模式完成]" -ForegroundColor Green
    exit 0
}

while ($true) {
    Write-Host "`n====================== WinDoctor v$($script:AppVersion) 智能菜单 ======================" -ForegroundColor Cyan
    Write-Host ("  [1] 一键无风险全能优化（清 {0} GB 垃圾 + 停 {1} 项冗余自启/服务 + 键鼠防断电{2}）" -f $state.TotalSafeCleanGB, $state.DisableCount, $(if($state.IsLaptop -and $state.BackpackRisk){' + 防书包发烫'}else{''})) -ForegroundColor Green
    if ($state.DataDrive) {
        Write-Host ("  [M] C 盘空间搬家中心（个人库原生搬家 / {0}项大目录软链共{1}GB / 存储感知）" -f $state.MigCandidates.Count, $state.TotalMigGB) -ForegroundColor Magenta
    } else {
        Write-Host "  [M] Windows 存储感知与保存位置设置" -ForegroundColor Magenta
    }
    Write-Host "  [2] 精细清理 C 盘垃圾 / 全浏览器纯缓存 / 回收站 / DISM 瘦身"
    Write-Host ("  [3] 自启、计划任务与第三方常驻服务自由勾选（共 {0} 项，建议停用 {1} 项）" -f $state.AllControlItems.Count, $state.DisableCount)
    Write-Host ("  [4] 性能、输入防卡顿与电源调优（外接键鼠USB防断电 / {0}{1}）" -f $(if($state.IsLaptop){'防书包发烫'}else{"台式机休眠($($state.HiberGB)GB)"}), $(if($state.PageFileOnC -and $state.DataDrive){" / 迁虚拟内存至 $($state.DataDrive)"}else{''}))
    Write-Host "  [5] 网络深度优化（Wi-Fi 5GHz / 有线关EEE / 可选DNS提速，全带20秒断网自动回滚）"
    if ($state.ContextBloat.Count -gt 0) {
        Write-Host ("  [6] 精简资源管理器右键冗余菜单（检出 {0} 项第三方扩展）" -f $state.ContextBloat.Count)
    }
    Write-Host "  [7] 系统暗病修复（Defender 整盘排除核查 / 照片参数错误修复 / SFC 系统修复）"
    Write-Host "  [H] 在浏览器打开可视化 HTML 体检报告"
    Write-Host "  [9] 复检并生成「优化前 vs 优化后」量化对比报告"
    Write-Host "  [R] 内置一键回滚还原（含已迁移目录一键搬回 C 盘）"
    Write-Host "  [0] 退出"
    Write-Host "=====================================================================" -ForegroundColor Cyan

    $ch = (Read-Host "请输入编号").Trim().ToUpper()
    switch ($ch) {
        '1' {
            if ((Read-Host "确认执行一键无风险全能优化（绝不动个人文件、密码与 Defender）？(y/n)") -match '^[yY]') {
                Exec-CleanTargets $state $true
                Exec-DisableStartupAndServices @($state.AllControlItems | Where-Object { $_.Category -eq '建议停用' })
                Exec-PerformanceAndInput $state $true
                Write-Host "`n>>> 一键全能优化完成！建议立刻按 [9] 生成前后对比报告（或按 [M] 迁移 C 盘大文件夹）。" -ForegroundColor Green
            }
        }
        'M' { Invoke-SmartJunctionMigrator -BackupDir $BackupDir }
        '2' { Exec-CleanTargets $state $false }
        '3' {
            $all = $state.AllControlItems
            for ($i = 0; $i -lt $all.Count; $i++) {
                $col = if ($all[$i].Category -eq '建议停用') { 'Yellow' } elseif ($all[$i].Category -eq '保留') { 'DarkGray' } else { 'White' }
                Write-Host ("  [{0,2}] [{1}] ({2}) {3}" -f ($i + 1), $all[$i].Category, $all[$i].Type, $all[$i].Name) -ForegroundColor $col
            }
            $s = Read-Host "输入编号（空格分隔，输入 rec 一键停用全部[建议停用]，0 返回）"
            if ($s -ieq 'rec') { Exec-DisableStartupAndServices @($all | Where-Object { $_.Category -eq '建议停用' }) }
            elseif ($s -ne '0' -and -not [string]::IsNullOrWhiteSpace($s)) {
                $picks = $s -split '[\s,]+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { $ix=[int]$_; if($ix -ge 1 -and $ix -le $all.Count){ $all[$ix-1] } }
                Exec-DisableStartupAndServices $picks
            }
        }
        '4' { Exec-PerformanceAndInput $state $false }
        '5' { Exec-NetworkOptimization $state }
        '6' { Exec-CleanContextMenu $state }
        '7' { Exec-SystemRepairMenu $state }
        'H' { Start-Process $ReportHtml }
        '9' { $state = Run-FullDiagnosis }
        'R' { Exec-RollbackMenu }
        '0' { Write-Host "已完成！全部备份与回滚脚本位于: $BackupRoot" -ForegroundColor Green; break }
        default { Write-Host "无效输入。" -ForegroundColor Yellow }
    }
    if ($ch -eq '0') { break }
}
