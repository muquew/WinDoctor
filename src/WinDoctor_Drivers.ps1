<#
.SYNOPSIS
    WinDoctor v1.2.0 - 官方驱动更新、装前备份与更新助手卸载中心
.DESCRIPTION
    严禁从第三方非官方驱动库抓取驱动、严禁静默强制卸载正在使用的核心驱动。
    全流程走微软/芯片原厂官方通道，闭环覆盖：
      [a] 扫描并打勾自动下载安装「微软 Windows Update 官方驱动更新」(COM API, 100% 微软签名)
      [b] 按本机硬件一键安装/打开芯片原厂官方驱动助手 (Intel DSA via winget / NVIDIA / AMD / 笔记本品牌官网)
      [c] 更新前一键全量备份当前健康驱动 (Export-WindowsDriver) & 装后打勾清理旧驱动包 (DriverStore)
      [d] 驱动更新完成后，一键扫描并卸载临时安装的官方更新助手 (Intel DSA / Intel CIP 等，不留后台常驻)
#>

function Get-CoreDriverInventory {
    $list = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $drvs = Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object {
        $_.DeviceClass -in @('DISPLAY','NET','BLUETOOTH','MEDIA') -and $_.DeviceName -and $_.DriverVersion -and
        $_.DriverProviderName -ne 'Microsoft' -and
        $_.DeviceName -notmatch 'WAN Miniport|Microsoft Kernel|Microsoft Streaming|Virtual|Remote|TAP-|ZeroTier|Clash|Mihomo|Sangfor|VNIC|VPN|Nahimic mirroring|GameViewer|ToDesk|Oray|Parsec|Basic Display|^Bluetooth Device|^Bluetooth LE Device|^Phone Call|^Phone Input|Service$|AVRCP|Hands-Free|A2DP|Headset|Object Push|Phonebook|Sim Access|Personal Area Network|RFCOMM|Generic Bluetooth'
    }
    foreach ($d in $drvs) {
        $key = "$($d.DeviceClass)|$($d.DeviceName)"
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        $cat = switch ($d.DeviceClass) {
            'DISPLAY'   { '显卡' }
            'NET'       { if ($d.DeviceName -match 'Wi-Fi|Wireless|AX\d|AC\d|WLAN|802\.11|QCA\d') { '无线网卡' } else { '有线网卡' } }
            'BLUETOOTH' { '蓝牙' }
            'MEDIA'     { '声卡' }
            default     { $d.DeviceClass }
        }
        $dtStr = '未知'; $ageYr = 0.0
        if ($d.DriverDate) {
            try {
                $dt = [datetime]$d.DriverDate
                $dtStr = $dt.ToString('yyyy-MM-dd')
                if ($dtStr -eq '2006-06-21') { continue }
                $ageYr = [math]::Round(((Get-Date) - $dt).TotalDays / 365.0, 1)
            } catch {}
        }
        $stTxt = if ($ageYr -lt 2.0) { "较新 (${ageYr}年)" } elseif ($cat -eq '显卡') { "可查新版 (${ageYr}年)" } else { "稳定版 (${ageYr}年)" }
        $list.Add([PSCustomObject]@{
            Category=$cat; Device=$d.DeviceName.Trim(); Vendor=([string]$d.Manufacturer).Trim();
            Version=$d.DriverVersion; Date=$dtStr; AgeYr=$ageYr; Status=$stTxt
        })
    }
    return ($list.ToArray() | Sort-Object @{E={switch($_.Category){'显卡'{0}'无线网卡'{1}'有线网卡'{2}'蓝牙'{3}default{4}}}}, Device)
}

function Get-InstalledDriverHelpers {
    $found = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($r in $roots) {
        Get-ItemProperty $r -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName } | ForEach-Object {
            $dn = ([string]$_.DisplayName).Trim()
            $tag = $null; $wingetId = ''
            if ($dn -match 'Intel.*Driver.*Support.*Assistant|英特尔.*驱动程序和支持助理') {
                $tag = '官方更新助手(更新完可卸)'; $wingetId = 'Intel.IntelDriverAndSupportAssistant'
            } elseif ($dn -match 'Intel.*Computing Improvement Program|英特尔.*计算改进计划') {
                $tag = '官方遥测插件(建议卸载)'
            } elseif ($dn -match 'Driver Booster|Driver Talent|Driver Easy|DriverPack|驱动精灵|驱动人生|鲁大师') {
                $tag = '第三方驱动软件(建议卸载)'
            }
            if (-not $tag) { return }
            if ($seen.ContainsKey($dn)) { return }
            $seen[$dn] = $true
            $found.Add([PSCustomObject]@{
                Tag=$tag; Name=$dn; Version=([string]$_.DisplayVersion); Publisher=([string]$_.Publisher);
                Uninstall=([string]$_.UninstallString); QuietUninstall=([string]$_.QuietUninstallString);
                WingetId=$wingetId; PsChild=$_.PSChildName
            })
        }
    }
    return $found.ToArray()
}

# --- [D-a] 微软 Windows Update 官方驱动更新（自动扫描 + 打勾自动下载安装） ---
function Exec-WindowsUpdateDrivers([string]$BackupDir) {
    Write-Host "`n--- [a] 正在连接微软 Windows Update 扫描官方认证驱动更新（约 10-30 秒）... ---" -ForegroundColor Cyan
    try {
        $sess = New-Object -ComObject Microsoft.Update.Session
        $searcher = $sess.CreateUpdateSearcher()
        $res = $searcher.Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
    } catch {
        Write-Host "  [无法扫描] Windows Update 服务暂不可用或网络受限：$($_.Exception.Message)" -ForegroundColor Yellow
        Write-Host "  提示：你也可以打开「设置 -> Windows 更新 -> 高级选项 -> 可选更新」手动查看。" -ForegroundColor Gray
        return
    }

    if (-not $res -or $res.Updates.Count -eq 0) {
        Write-Host "  [已是最新] 微软 Windows Update 当前没有待安装的官方驱动更新！" -ForegroundColor Green
        Write-Host "  说明：① 网卡/蓝牙/声卡若是老款芯片，原厂可能已是终版（日常正常使用无需折腾）；" -ForegroundColor Gray
        Write-Host "        ② 显卡若想升级到芯片原厂最新版，请返回按 [b] 打开 Intel / NVIDIA / AMD 官方通道。" -ForegroundColor Gray
        return
    }

    $items = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $res.Updates.Count; $i++) {
        $u = $res.Updates.Item($i)
        $mb = if ($u.MaxDownloadSize -gt 0) { "$([math]::Round($u.MaxDownloadSize / 1MB, 1)) MB" } else { '未知' }
        $drvClass = if ($u.DriverClass) { $u.DriverClass } else { 'Driver' }
        $items.Add([PSCustomObject]@{
            UpdateId=$u.Identity.UpdateID; DriverClass=$drvClass; SizeStr=$mb; Title=$u.Title;
            Model=([string]$u.DriverModel); VerDate=if($u.DriverVerDate){$u.DriverVerDate.ToString('yyyy-MM-dd')}else{''}
        })
    }

    $picked = Show-CheckPicker -Title 'WinDoctor [D-a] 微软 Windows Update 官方驱动更新' `
        -Subtitle '以下驱动均由微软官方签名推送（默认全不勾，请自行打勾要自动下载并安装的驱动；建议先在 [c] 备份当前驱动）：' `
        -Items @($items) `
        -Columns @(
            @{ Header='驱动类别'; Prop='DriverClass'; Width=130 },
            @{ Header='大小';     Prop='SizeStr';     Width=85  },
            @{ Header='日期';     Prop='VerDate';     Width=95  },
            @{ Header='官方更新名称'; Prop='Title';   Width=500 }
        ) `
        -ConfirmText '自动下载并安装'
    if (-not $picked -or $picked.Count -eq 0) { return }

    $idList = ($picked | ForEach-Object { "'$($_.UpdateId)'" }) -join ','
    $wuScript = Join-Path $BackupDir 'run_wu_drivers_admin.ps1'
    @"
`$ErrorActionPreference = 'Stop'
`$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
`$wanted = @($idList)
Write-Host '>>> 正在重新定位勾选的微软官方驱动更新...' -ForegroundColor Cyan
`$sess = New-Object -ComObject Microsoft.Update.Session
`$res = `$sess.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
`$toInstall = New-Object -ComObject Microsoft.Update.UpdateColl
for (`$i = 0; `$i -lt `$res.Updates.Count; `$i++) {
    `$u = `$res.Updates.Item(`$i)
    if (`$wanted -contains `$u.Identity.UpdateID) {
        if (-not `$u.EulaAccepted) { `$u.AcceptEula() }
        `$toInstall.Add(`$u) | Out-Null
        Write-Host "  + 准备下载: `$(`$u.Title)" -ForegroundColor White
    }
}
if (`$toInstall.Count -eq 0) { Write-Host '未匹配到待安装驱动。' -ForegroundColor Yellow; exit 0 }
Write-Host "`n>>> 正在从微软官方服务器下载 `$(`$toInstall.Count) 个驱动..." -ForegroundColor Cyan
`$dl = `$sess.CreateUpdateDownloader(); `$dl.Updates = `$toInstall; `$dlRes = `$dl.Download()
Write-Host "  下载完成 (ResultCode=`$(`$dlRes.ResultCode))，正在安装..." -ForegroundColor Cyan
`$inst = `$sess.CreateUpdateInstaller(); `$inst.Updates = `$toInstall; `$instRes = `$inst.Install()
Write-Host "`n>>> 安装结束 (ResultCode=`$(`$instRes.ResultCode)，2=成功，3=带提示成功)" -ForegroundColor Green
if (`$instRes.RebootRequired) { Write-Host '>>> 系统提示：请重启电脑使新驱动完整生效！' -ForegroundColor Yellow }
Read-Host '按回车键关闭窗口'
"@ | Set-Content -Path $wuScript -Encoding UTF8

    Invoke-Elevated $wuScript | Out-Null
    Log-Op "已执行微软 Windows Update 官方驱动更新 ($($picked.Count) 项)"
}

# --- [D-b] 按本机硬件调用芯片原厂官方更新助手 / 官方下载页 ---
function Exec-OfficialVendorDriverHelper($State, $Inv) {
    $allTxt = (($Inv | ForEach-Object { "$($_.Device) $($_.Vendor)" }) -join ' ') + ' ' + $State.CpuName + ' ' + $State.Model
    $hasIntel  = $allTxt -match 'Intel|英特尔'
    $hasNvidia = $allTxt -match 'NVIDIA|GeForce|RTX|GTX|Quadro'
    $hasAmd    = $allTxt -match 'AMD|Radeon|Ryzen'
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)

    $opts = New-Object System.Collections.Generic.List[object]
    if ($hasIntel) {
        if ($hasWinget) {
            $opts.Add([PSCustomObject]@{ Key='intel_winget'; Label='[推荐] 用系统 winget 一键安装「英特尔® 驱动程序和支持助理 (Intel DSA)」官方版（装完回来按 [d] 卸载！）' })
        }
        $opts.Add([PSCustomObject]@{ Key='intel_web'; Label='打开 Intel 官方驱动自动检测下载页 (intel.cn)' })
    }
    if ($hasNvidia) {
        $opts.Add([PSCustomObject]@{ Key='nvidia_web'; Label='打开 NVIDIA 官方驱动下载页 (nvidia.cn/drivers)' })
        $opts.Add([PSCustomObject]@{ Key='nvidia_app'; Label='打开 NVIDIA App 官方下载页 (nvidia.cn/software/nvidia-app)' })
    }
    if ($hasAmd) {
        $opts.Add([PSCustomObject]@{ Key='amd_web'; Label='打开 AMD 官方驱动与自动检测下载页 (amd.com)' })
    }
    if ($State.Model -match 'HUAWEI|HONOR') { $opts.Add([PSCustomObject]@{ Key='oem'; Url='https://consumer.huawei.com/cn/support/driver-list/'; Label='打开华为官方笔记本驱动下载页' }) }
    elseif ($State.Model -match 'LENOVO')    { $opts.Add([PSCustomObject]@{ Key='oem'; Url='https://newsupport.lenovo.com.cn/'; Label='打开联想官方驱动服务页' }) }
    elseif ($State.Model -match 'DELL')      { $opts.Add([PSCustomObject]@{ Key='oem'; Url='https://www.dell.com/support/home/zh-cn'; Label='打开戴尔官方驱动支持页' }) }
    elseif ($State.Model -match 'ASUS')      { $opts.Add([PSCustomObject]@{ Key='oem'; Url='https://www.asus.com.cn/support/download-center/'; Label='打开华硕官方下载中心' }) }
    elseif ($State.Model -match 'HP|Hewlett'){ $opts.Add([PSCustomObject]@{ Key='oem'; Url='https://support.hp.com/cn-zh/drivers'; Label='打开惠普官方驱动下载页' }) }

    Write-Host "`n--- [b] 已按本机硬件自动匹配原厂官方更新渠道（绝不使用第三方驱动软件） ---" -ForegroundColor Cyan
    for ($i = 0; $i -lt $opts.Count; $i++) {
        Write-Host ("  [{0}] {1}" -f ($i + 1), $opts[$i].Label) -ForegroundColor $(if($i -eq 0){'Green'}else{'White'})
    }
    $sel = Read-Host "请输入编号（0 返回）"
    if ($sel -notmatch '^\d+$' -or [int]$sel -lt 1 -or [int]$sel -gt $opts.Count) { return }
    $pick = $opts[[int]$sel - 1]

    switch ($pick.Key) {
        'intel_winget' {
            Write-Host "`n>>> 正在通过微软官方 winget 安装 Intel Driver & Support Assistant..." -ForegroundColor Cyan
            winget install --id Intel.IntelDriverAndSupportAssistant -e --accept-source-agreements --accept-package-agreements
            if ($LASTEXITCODE -eq 0) {
                Log-Op "已通过 winget 安装官方 Intel Driver & Support Assistant"
                Write-Host "`n>>> 安装成功！请用它在浏览器里一键更新 Intel 核显 / Wi-Fi / 蓝牙驱动并重启。" -ForegroundColor Green
                Write-Host ">>> 提示：全部驱动更新完毕并稳定使用后，回到 WinDoctor [D] -> [d] 即可一键把该助手卸载干净，不留后台！" -ForegroundColor Yellow
            } else {
                Write-Host "  [提示] winget 安装未成功，正在为你直接打开 Intel 官方下载页..." -ForegroundColor Yellow
                Start-Process 'https://www.intel.cn/content/www/cn/zh/support/detect.html'
            }
        }
        'intel_web'  { Start-Process 'https://www.intel.cn/content/www/cn/zh/support/detect.html'; Log-Op "已打开 Intel 官方驱动检测页" }
        'nvidia_web' { Start-Process 'https://www.nvidia.cn/drivers/'; Log-Op "已打开 NVIDIA 官方驱动下载页" }
        'nvidia_app' { Start-Process 'https://www.nvidia.cn/software/nvidia-app/'; Log-Op "已打开 NVIDIA App 官方下载页" }
        'amd_web'    { Start-Process 'https://www.amd.com/zh-cn/support/download/drivers.html'; Log-Op "已打开 AMD 官方驱动下载页" }
        'oem'        { Start-Process $pick.Url; Log-Op "已打开品牌官方驱动页: $($pick.Url)" }
    }
}

# --- [D-c] 装前全量备份当前健康驱动 & 装后打勾清理旧驱动包 ---
function Exec-DriverBackupAndCleanup($State, [string]$BackupDir) {
    Write-Host "`n--- [c] 驱动安全备份与旧包瘦身 ---" -ForegroundColor Cyan
    Write-Host "  [1] 装新驱动前：一键完整备份本机全部第三方正常驱动（Export-WindowsDriver，防装坏无法还原）" -ForegroundColor Green
    Write-Host ("  [2] 装新驱动后：打勾清理 DriverStore 已被新版取代（>60天）的旧驱动包（当前检出 {0} 个）" -f $(if($State.OldDriverPacks){$State.OldDriverPacks.Count}else{0})) -ForegroundColor Yellow
    Write-Host "  [0] 返回"
    $ch = (Read-Host "请选择 (1 / 2 / 0)").Trim()

    if ($ch -eq '1') {
        $drvDst = Join-Path $BackupDir 'DriverBackup'
        $bkScript = Join-Path $BackupDir 'run_export_drivers_admin.ps1'
        $rbScript = Join-Path $BackupDir 'rollback_drivers_admin.ps1'
        @(
            "New-Item -ItemType Directory -Path '$drvDst' -Force | Out-Null",
            "Write-Host '>>> 正在导出本机全部第三方驱动，请稍候约 20-40 秒...' -ForegroundColor Cyan",
            "Export-WindowsDriver -Online -Destination '$drvDst' | Out-Null",
            "Write-Host '>>> 驱动备份完成！保存位置: $drvDst' -ForegroundColor Green"
        ) | Set-Content -Path $bkScript -Encoding UTF8
        @(
            "# WinDoctor 驱动全量还原脚本（需管理员）",
            "Write-Host '>>> 正在从备份还原第三方驱动...' -ForegroundColor Cyan",
            "pnputil /add-driver '$drvDst\*.inf' /subdirs /install",
            "Write-Host '>>> 驱动导入完成，建议重启电脑生效。' -ForegroundColor Green"
        ) | Set-Content -Path $rbScript -Encoding UTF8
        Invoke-Elevated $bkScript | Out-Null
        Log-Op "已完成本机第三方驱动全量备份: $drvDst (回滚脚本已生成，按 R 可还原)"
    } elseif ($ch -eq '2') {
        if (-not $State.OldDriverPacks -or $State.OldDriverPacks.Count -eq 0) {
            Write-Host "  [很干净] 当前没有超过 60 天且已被新版取代的冗余旧驱动包。" -ForegroundColor Green
            return
        }
        $picked = Show-CheckPicker -Title 'WinDoctor [D-c] 清理已被新版取代的旧驱动包 (DriverStore)' `
            -Subtitle '以下旧驱动包均已有更新版本且早于最新版 60 天以上（默认全不勾；刚更新完驱动建议稳用几天确认无异常后再清）：' `
            -Items @($State.OldDriverPacks) `
            -Columns @(
                @{ Header='发布包名'; Prop='Published'; Width=130 },
                @{ Header='原始 INF'; Prop='Original';  Width=220 },
                @{ Header='旧版日期与版本号'; Prop='Version'; Width=360 }
            ) `
            -ConfirmText '安全删除勾选旧包'
        if (-not $picked -or $picked.Count -eq 0) { return }
        $delScript = Join-Path $BackupDir 'run_del_old_drivers_admin.ps1'
        ($picked | ForEach-Object { "pnputil /delete-driver $($_.Published)" }) | Set-Content -Path $delScript -Encoding UTF8
        Invoke-Elevated $delScript | Out-Null
        Log-Op "已安全清理 $($picked.Count) 个闲置旧驱动包 (未使用 /force，当前在用驱动受内核保护)"
    }
}

# --- [D-d] 驱动更新完成后，一键扫描并卸载临时安装的官方更新助手（不留后台！） ---
function Exec-UninstallDriverHelpers([string]$BackupDir) {
    Write-Host "`n--- [d] 正在扫描本机已安装的临时驱动更新助手 / 第三方驱动软件... ---" -ForegroundColor Cyan
    $helpers = @(Get-InstalledDriverHelpers)
    if ($helpers.Count -eq 0) {
        Write-Host "  [很干净] 未检测到 Intel DSA / Intel CIP 或第三方流氓驱动软件残留！" -ForegroundColor Green
        if ((Read-Host "  如需手动卸载其他应用，是否打开 Windows「已安装的应用」设置页？(y/n)") -match '^[yY]') {
            Start-Process 'ms-settings:appsfeatures'
        }
        return
    }

    $picked = Show-CheckPicker -Title 'WinDoctor [D-d] 卸载临时官方驱动助手 / 冗余驱动软件' `
        -Subtitle '驱动更新完成并重启正常后，可打勾卸载以下后台更新助手以释放常驻服务（默认全不勾，调用官方卸载程序执行）：' `
        -Items $helpers `
        -Columns @(
            @{ Header='分类建议'; Prop='Tag';       Width=195 },
            @{ Header='程序名称'; Prop='Name';      Width=300 },
            @{ Header='版本';     Prop='Version';   Width=110 },
            @{ Header='发布商';   Prop='Publisher'; Width=180 }
        ) `
        -ConfirmText '卸载勾选程序'
    if (-not $picked -or $picked.Count -eq 0) { return }

    $admCmds = New-Object System.Collections.Generic.List[string]
    $hasWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
    foreach ($it in $picked) {
        if ($it.WingetId -and $hasWinget) {
            Write-Host "  正在通过 winget 卸载 $($it.Name)..." -ForegroundColor Cyan
            winget uninstall --id $it.WingetId -e --accept-source-agreements
            if ($LASTEXITCODE -eq 0) {
                Log-Op "已卸载驱动更新助手: $($it.Name)"
                continue
            }
        }
        $rawCmd = if ($it.QuietUninstall) { $it.QuietUninstall } else { $it.Uninstall }
        if ($rawCmd -match 'MsiExec\.exe\s+/[IX](\{[0-9A-Fa-f-]+\})') {
            $guid = $matches[1]
            $admCmds.Add("Start-Process msiexec.exe -ArgumentList '/x','$guid','/qb' -Wait")
        } elseif ($rawCmd) {
            $esc = $rawCmd -replace "'", "''"
            $admCmds.Add("Start-Process cmd.exe -ArgumentList '/c','""$esc""' -Wait")
        }
    }
    if ($admCmds.Count -gt 0) {
        $uf = Join-Path $BackupDir 'run_uninstall_helpers_admin.ps1'
        $admCmds | Set-Content -Path $uf -Encoding UTF8
        Invoke-Elevated $uf | Out-Null
        Log-Op "已调用官方卸载程序处理所选驱动助手"
    }
    Write-Host "  >>> 卸载流程完成！建议回到主菜单按 [9] 复检确认相关常驻服务已清除。" -ForegroundColor Green
}

# --- [D] 官方驱动中心统一入口 ---
function Invoke-DriverCenter($State, [string]$BackupDir) {
    while ($true) {
        $inv = @(Get-CoreDriverInventory)
        $helpers = @(Get-InstalledDriverHelpers)
        Write-Host "`n================ [D] 官方驱动更新、备份与更新助手卸载中心 ================" -ForegroundColor Cyan
        Write-Host "  [本机物理核心硬件驱动状态] (已自动过滤 Windows 内置 2006 通用协议驱动)" -ForegroundColor Yellow
        foreach ($d in $inv) {
            $col = if ($d.Category -eq '显卡' -and $d.AgeYr -ge 2.0) { 'Yellow' } else { 'Gray' }
            Write-Host ("    {0,-6} | {1,-14} | {2,-12} | {3} ({4})" -f $d.Category, $d.Status, $d.Date, $d.Device, $d.Version) -ForegroundColor $col
        }
        if ($helpers.Count -gt 0) {
            Write-Host ("`n  [提示] 检测到 {0} 个可卸载的临时驱动助手/驱动软件（如更新已完成，建议按 [d] 卸除不留后台）：" -f $helpers.Count) -ForegroundColor Yellow
            foreach ($h in $helpers) { Write-Host "    - [$($h.Tag)] $($h.Name)" -ForegroundColor Yellow }
        }
        Write-Host "`n  [a] 扫描并安装微软 Windows Update 官方驱动更新（推荐首选，免装助手，弹窗打勾）" -ForegroundColor Green
        Write-Host "  [b] 一键安装/打开芯片原厂官方更新助手（Intel DSA / NVIDIA / AMD / 品牌官网）" -ForegroundColor Cyan
        Write-Host "  [c] 更新前全量备份当前正常驱动（防翻车） / 更新后打勾清理旧驱动包 (DriverStore)" -ForegroundColor White
        Write-Host ("  [d] 更新完后一键卸载临时官方驱动助手（检出 {0} 项，绝不留常驻后台！）" -f $helpers.Count) -ForegroundColor Magenta
        Write-Host "  [0] 返回主菜单"
        Write-Host "===========================================================================" -ForegroundColor Cyan

        $s = (Read-Host "请选择操作 (a / b / c / d / 0)").Trim().ToLower()
        switch ($s) {
            'a' { Exec-WindowsUpdateDrivers -BackupDir $BackupDir }
            'b' { Exec-OfficialVendorDriverHelper -State $State -Inv $inv }
            'c' { Exec-DriverBackupAndCleanup -State $State -BackupDir $BackupDir }
            'd' { Exec-UninstallDriverHelpers -BackupDir $BackupDir }
            '0' { return }
            default { Write-Host "请输入 a、b、c、d 或 0。" -ForegroundColor Yellow }
        }
    }
}
