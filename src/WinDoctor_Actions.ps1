<#
.SYNOPSIS
    WinDoctor v1.0.0 - 安全优化与系统修复执行模块
.DESCRIPTION
    包含：C盘与全浏览器纯垃圾清理、自启/计划任务/第三方常驻服务分级优化、
    外接键鼠USB断电与卡顿优化、电源/休眠/虚拟内存优化、右键菜单精简、
    网络(Wi-Fi 5GHz / 有线EEE / 可选DNS提速，全带20秒断网自动回滚)、
    以及安全底线与系统修复(Defender整盘排除修复 / Roaming MSIX参数错误修复 / SFC校验)。
#>

# --- 1. C 盘纯垃圾、全浏览器纯缓存、开发缓存与 DISM 瘦身 ---
function Exec-CleanTargets($State, [bool]$AutoMode = $false) {
    $cBefore = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    $adminCmds = New-Object System.Collections.Generic.List[string]

    foreach ($cl in $State.CleanList) {
        if ($cl.Mode -eq 'CleanDir' -and -not $cl.Admin) {
            Get-ChildItem $cl.Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            Log-Op "已清理: $($cl.Name) ($($cl.GB) GB)"
        } elseif ($cl.Mode -eq 'CleanDir' -and $cl.Admin) {
            $adminCmds.Add("Get-ChildItem '$($cl.Path)' -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue")
        } elseif ($cl.Mode -eq 'RemoveDir' -and $cl.Admin) {
            $adminCmds.Add("if (Test-Path '$($cl.Path)') { takeown /f '$($cl.Path)' /r /d y 2>&1 | Out-Null; icacls '$($cl.Path)' /grant Administrators:F /t /q 2>&1 | Out-Null; Remove-Item '$($cl.Path)' -Recurse -Force -ErrorAction SilentlyContinue }")
        } elseif ($cl.Mode -eq 'BrowserCache') {
            if (Get-Process -Name $cl.Proc -ErrorAction SilentlyContinue) {
                Write-Host "  [跳过] $($cl.Name) ($($cl.GB) GB) — 检测到浏览器正在运行，关闭后再清更彻底。" -ForegroundColor Yellow
            } else {
                foreach ($bp in ($cl.Path -split '\|')) {
                    if ($bp -and (Test-Path $bp)) { Get-ChildItem $bp -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
                }
                Log-Op "已清理浏览器纯缓存 (不动Cookie/密码): $($cl.Name)"
            }
        } elseif ($cl.Mode -eq 'DevCache') {
            switch ($cl.Tool) {
                'uv'   { if (Get-Command uv -ErrorAction SilentlyContinue)   { uv cache clean 2>&1 | Out-Null } }
                'npm'  { if (Get-Command npm -ErrorAction SilentlyContinue)  { npm cache clean --force 2>&1 | Out-Null; Get-ChildItem $cl.Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue } }
                'pip'  { if (Get-Command pip -ErrorAction SilentlyContinue)  { pip cache purge 2>&1 | Out-Null; Get-ChildItem $cl.Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue } }
                'pnpm' { if (Get-Command pnpm -ErrorAction SilentlyContinue) { pnpm store prune 2>&1 | Out-Null } }
                default { Get-ChildItem $cl.Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
            }
            Log-Op "已清理开发包缓存: $($cl.Name)"
        }
    }

    if (-not $AutoMode -and $State.CRecycleGB -ge 0.1) {
        if ((Read-Host "是否同时清空 C 盘回收站 ($($State.CRecycleGB) GB)？确认无需恢复再选 y (y/n)") -match '^[yY]') {
            Clear-RecycleBin -DriveLetter C -Force -ErrorAction SilentlyContinue
            Log-Op "已清空 C 盘回收站 ($($State.CRecycleGB) GB)"
        }
    }

    $doDism = if ($AutoMode) { $true } else { (Read-Host "是否执行官方 DISM 组件清理（安全瘦身 WinSxS，约 1-2 分钟）？(y/n)") -match '^[yY]' }
    if ($doDism) { $adminCmds.Add("dism.exe /Online /Cleanup-Image /StartComponentCleanup") }

    if ($adminCmds.Count -gt 0) {
        $af = Join-Path $BackupDir 'run_clean_admin.ps1'
        $adminCmds | Set-Content $af -Encoding UTF8
        Invoke-Elevated $af | Out-Null
        Log-Op "已完成系统级垃圾与 DISM 瘦身"
    }
    $cAfter = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    Write-Host ("`n  >>> C 盘剩余空间: {0} GB -> {1} GB (净释放 +{2} GB)" -f $cBefore, $cAfter, [math]::Round($cAfter - $cBefore, 2)) -ForegroundColor Green
}

# --- 2. 自启项、计划任务与第三方常驻服务统一治理（全可逆回滚） ---
function Exec-DisableStartupAndServices($Items) {
    if (-not $Items -or $Items.Count -eq 0) { return }
    reg export "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" (Join-Path $BackupDir 'hkcu_run_before.reg') /y | Out-Null
    $rbU = New-Object System.Collections.Generic.List[string]; $rbU.Add('# WinDoctor 用户级自启/任务回滚脚本')
    $rbA = New-Object System.Collections.Generic.List[string]; $rbA.Add('# WinDoctor 系统级自启/服务回滚脚本（需管理员）')
    $admOps = New-Object System.Collections.Generic.List[string]
    $userCnt = 0; $admCnt = 0

    foreach ($it in $Items) {
        $esc = $it.Cmd -replace "'", "''"
        if ($it.Type -eq 'Task') {
            $rbU.Add("Enable-ScheduledTask -TaskPath '$($it.Path)' -TaskName '$($it.Cmd)' -ErrorAction SilentlyContinue | Out-Null")
            Disable-ScheduledTask -TaskPath $it.Path -TaskName $it.Cmd -ErrorAction SilentlyContinue | Out-Null
            Log-Op "已禁用计划任务: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'RegRun' -and -not $it.Admin) {
            $rbU.Add("Set-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -Value '$esc'")
            Remove-ItemProperty -Path $it.Path -Name $it.Name -ErrorAction SilentlyContinue
            Log-Op "已停用用户自启: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'RegRun' -and $it.Admin) {
            $rbA.Add("Set-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -Value '$esc'")
            $admOps.Add("Remove-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -ErrorAction SilentlyContinue")
            $admCnt++
        } elseif ($it.Type -eq 'Service') {
            # 服务只改为 Manual(手动) 并停止，绝不删除或禁用关键系统服务
            $rbA.Add("Set-Service -Name '$($it.Name)' -StartupType Automatic -ErrorAction SilentlyContinue; Start-Service -Name '$($it.Name)' -ErrorAction SilentlyContinue")
            $admOps.Add("Set-Service -Name '$($it.Name)' -StartupType Manual -ErrorAction SilentlyContinue; Stop-Service -Name '$($it.Name)' -Force -ErrorAction SilentlyContinue")
            $admCnt++
        }
    }
    if ($userCnt -gt 0) { $rbU | Set-Content (Join-Path $BackupDir 'rollback_startup_user.ps1') -Encoding UTF8 }
    if ($admCnt -gt 0) {
        $rbA | Set-Content (Join-Path $BackupDir 'rollback_services_admin.ps1') -Encoding UTF8
        $af = Join-Path $BackupDir 'run_services_admin.ps1'; $admOps | Set-Content $af -Encoding UTF8
        Invoke-Elevated $af | Out-Null
        Log-Op "已完成 $admCnt 项系统级自启/第三方常驻服务改手动并停止"
    }
}

# --- 3. 性能、输入卡顿（USB 键鼠断电 + 电源计划 + 休眠 + 虚拟内存 + 右键菜单） ---
function Exec-PerformanceAndInput($State, [bool]$AutoMode = $false) {
    $admOps = New-Object System.Collections.Generic.List[string]
    $rbA = New-Object System.Collections.Generic.List[string]; $rbA.Add('# WinDoctor 性能/电源/USB回滚脚本（需管理员）')

    # 3a. 纠偏电源计划（台式机非X3D误锁节能 -> 切回平衡；X3D非平衡 -> 切回平衡）
    if ($State.PowerPlanBad) {
        $oldGuid = $State.ActiveSchemeGuid
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e | Out-Null
        if ($oldGuid) { $rbA.Add("powercfg /setactive $oldGuid") }
        Log-Op "已将异常电源计划恢复为系统推荐的「平衡」模式"
    }

    # 3b. 笔记本防书包发烫（仅电池 15分睡眠/30分休眠 + 禁 HID 外设唤醒）
    if ($State.IsLaptop -and $State.BackpackRisk) {
        $oldS = if ($State.DcSleepSec -ge 0) { $State.DcSleepSec } else { 0 }
        $oldH = if ($State.DcHibSec -ge 0) { $State.DcHibSec } else { 10800 }
        $rbA.Add("powercfg /setdcvalueindex SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 29f6c1db-86da-48c5-9fdb-f2b67b1f44da $oldS")
        $rbA.Add("powercfg /setdcvalueindex SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 9d7815a6-7ee4-497e-8888-515a05f02364 $oldH")
        $rbA.Add("powercfg /setactive SCHEME_CURRENT")
        powercfg /setdcvalueindex SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 29f6c1db-86da-48c5-9fdb-f2b67b1f44da 900
        powercfg /setdcvalueindex SCHEME_CURRENT 238c9fa8-0aad-41ed-83f4-97be242c8f20 9d7815a6-7ee4-497e-8888-515a05f02364 1800
        powercfg /setactive SCHEME_CURRENT
        Log-Op "已设笔记本电池空闲 15 分钟睡眠 / 30 分钟休眠（插电设置不动）"
        $hidWake = @($State.WakeArmed | Where-Object { $_ -match 'HID|Mouse|Keyboard|鼠标|键盘' })
        foreach ($w in $hidWake) {
            $admOps.Add("powercfg /devicedisablewake `"$w`"")
            $rbA.Add("powercfg /deviceenablewake `"$w`" 2>`$null")
        }
    }

    # 3c. 关闭外接 USB/HID 键鼠“允许计算机关闭此设备以节约电源”（解决无线键鼠唤醒首击卡顿，保留蓝牙/主板省电）
    $doUsb = if ($AutoMode) { $true } else { (Read-Host "是否关闭外接 USB 键鼠/Hub 的自动断电省电（防无线键鼠休眠首击卡顿）？(y/n)") -match '^[yY]' }
    if ($doUsb) {
        $admOps.Add(@'
$usbDevs = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.Enable -eq $true -and $_.InstanceName -match 'USB\\VID_' -and $_.InstanceName -notmatch 'VID_8087&PID_002|VID_0BDA&PID_B00|ROOT_HUB' }
foreach ($d in $usbDevs) { Set-CimInstance -InputObject $d -Property @{ Enable = $false } -ErrorAction SilentlyContinue }
'@)
        $rbA.Add('Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.InstanceName -match "USB\\VID_" } | ForEach-Object { Set-CimInstance -InputObject $_ -Property @{ Enable = $true } -ErrorAction SilentlyContinue }')
    }

    # 3d. 台式机关闭休眠（仅非 AutoMode 询问，可立刻省 6-16 GB）
    if (-not $State.IsLaptop -and $State.HiberGB -ge 1.0 -and -not $AutoMode) {
        if ((Read-Host "台式机关闭休眠可立刻省出 $($State.HiberGB) GB C 盘空间，是否关闭？(y/n)") -match '^[yY]') {
            $admOps.Add("powercfg /hibernate off")
            $rbA.Add("powercfg /hibernate on")
        }
    }

    # 3e. 虚拟内存迁离 C 盘（仅非 AutoMode 询问）
    if (-not $AutoMode -and $State.PageFileOnC -and $State.DataDrive) {
        $d = $State.DataDrive
        if ((Read-Host "检测到虚拟内存位于 C 盘 ($($State.PageFileGB) GB)，是否迁到 $d\pagefile.sys (4-12 GB，重启生效)？(y/n)") -match '^[yY]') {
            $origPf = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name PagingFiles).PagingFiles
            $admOps.Add("Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name PagingFiles -Value @('$d\pagefile.sys 4096 12288') -Type MultiString")
            $rbA.Add("Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name PagingFiles -Value @('$($origPf -join "','")') -Type MultiString")
        }
    }

    if ($admOps.Count -gt 0) {
        $rbA | Set-Content (Join-Path $BackupDir 'rollback_perf_usb_admin.ps1') -Encoding UTF8
        $af = Join-Path $BackupDir 'run_perf_usb_admin.ps1'; $admOps | Set-Content $af -Encoding UTF8
        Invoke-Elevated $af | Out-Null
        Log-Op "已完成底层电源/外接键鼠USB防断电/虚拟内存优化（按 R 可一键还原）"
    }
}

# --- 4. 右键菜单精简（自动排除 Defender EPP，完整 .reg 备份） ---
function Exec-CleanContextMenu($State) {
    $list = $State.ContextBloat
    if (-not $list -or $list.Count -eq 0) { Write-Host "  右键菜单非常干净，无需清理。" -ForegroundColor Green; return }
    Write-Host "`n检测到以下第三方右键扩展（已自动保护 Windows Defender）：" -ForegroundColor Yellow
    for ($i = 0; $i -lt $list.Count; $i++) {
        Write-Host ("  [{0}] {1}\{2}" -f ($i + 1), $list[$i].KeyBase, $list[$i].Name.Trim())
    }
    $sel = Read-Host "输入要移除的编号（空格分隔，all 全选，0 返回）"
    if ($sel -eq '0' -or [string]::IsNullOrWhiteSpace($sel)) { return }
    $indices = if ($sel.Trim() -ieq 'all') { 1..$list.Count } else { $sel -split '[\s,]+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ } }

    $ops = New-Object System.Collections.Generic.List[string]
    $ops.Add("reg export 'HKCR\*\shellex\ContextMenuHandlers' '$BackupDir\ctx_star.reg' /y | Out-Null")
    $ops.Add("reg export 'HKCR\Directory\shellex\ContextMenuHandlers' '$BackupDir\ctx_dir.reg' /y | Out-Null")
    $ops.Add("reg export 'HKCR\Directory\Background\shellex\ContextMenuHandlers' '$BackupDir\ctx_bg.reg' /y | Out-Null")
    foreach ($idx in $indices) {
        if ($idx -ge 1 -and $idx -le $list.Count) {
            $p = $list[$idx - 1].RegPath -replace "'", "''"
            $ops.Add("Remove-Item -LiteralPath '$p' -Recurse -Force -ErrorAction SilentlyContinue")
        }
    }
    @(
        "# WinDoctor 右键菜单回滚脚本",
        "foreach (`$f in @('ctx_star.reg','ctx_dir.reg','ctx_bg.reg')) { `$p = Join-Path '$BackupDir' `$f; if (Test-Path `$p) { reg import `$p | Out-Null } }"
    ) | Set-Content (Join-Path $BackupDir 'rollback_contextmenu_admin.ps1') -Encoding UTF8
    $cf = Join-Path $BackupDir 'run_ctx_admin.ps1'; $ops | Set-Content $cf -Encoding UTF8
    Invoke-Elevated $cf | Out-Null
    Log-Op "已完成右键菜单精简（3 份 .reg 完整备份，按 R 可还原）"
}

# --- 5. 全链路网络优化（Wi-Fi 5GHz / 有线网卡关 EEE 节能 / 可选 DNS 提速，全带 20 秒断网自动回滚） ---
function Exec-NetworkOptimization($State) {
    Write-Host "`n================ [5] 网络深度优化（内置 20 秒断网自动回滚保护） ================" -ForegroundColor Cyan
    $nicName = if ($State.ActiveNicName) { $State.ActiveNicName } else { $State.WlanName }
    if (-not $nicName) { Write-Host "  未检测到活跃物理网卡。" -ForegroundColor Gray; return }
    $gw = if ($State.Gateway) { $State.Gateway } else { '223.5.5.5' }
    $ops = New-Object System.Collections.Generic.List[string]
    $rb = New-Object System.Collections.Generic.List[string]; $rb.Add('# WinDoctor 网络设置回滚脚本（需管理员）')

    # 5a. Wi-Fi 首选 5GHz + 漫游降一档
    if ($State.WlanName) {
        if ((Read-Host "1) 对 Wi-Fi [$($State.WlanName)] 设置首选 5GHz + 漫游降一档防掉 2.4G？(y/n)") -match '^[yY]') {
            $wn = $State.WlanName
            $ops.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamingPreferredBandType' -DisplayValue '3. Prefer 5GHz band' -ErrorAction SilentlyContinue")
            $ops.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamAggressiveness' -DisplayValue '2. Medium-low' -ErrorAction SilentlyContinue")
            $rb.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamingPreferredBandType' -DisplayValue '1. No Preference' -ErrorAction SilentlyContinue")
            $rb.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamAggressiveness' -DisplayValue '3. Medium' -ErrorAction SilentlyContinue")
        }
    } elseif ($State.EthName) {
        # 5b. 有线网卡关闭节能以太网 (EEE / Green Ethernet)，降低游戏与大流量微延迟
        if ((Read-Host "1) 对有线网卡 [$($State.EthName)] 关闭节能以太网 (EEE) 降低延迟抖动？(y/n)") -match '^[yY]') {
            $en = $State.EthName
            $ops.Add("Get-NetAdapterAdvancedProperty -Name '$en' | Where-Object { `$_.DisplayName -match 'Energy|EEE|Green|节能' } | ForEach-Object { Set-NetAdapterAdvancedProperty -Name '$en' -RegistryKeyword `$_.RegistryKeyword -RegistryValue 0 -ErrorAction SilentlyContinue }")
            $rb.Add("Get-NetAdapterAdvancedProperty -Name '$en' | Where-Object { `$_.DisplayName -match 'Energy|EEE|Green|节能' } | ForEach-Object { Set-NetAdapterAdvancedProperty -Name '$en' -RegistryKeyword `$_.RegistryKeyword -RegistryValue 1 -ErrorAction SilentlyContinue }")
        }
    }

    # 5c. 可选 DNS 提速（仅当本机默认 DNS 明显慢于 223.5.5.5，且明确提示代理/旁路风险！）
    if ($State.DnsSlow) {
        Write-Host ("`n2) 检测到当前 DNS ($($State.CurrentDns)) 平均 $($State.CurrentDnsMs) ms，直连公共 DNS 仅 $($State.BestPubDnsMs) ms。" ) -ForegroundColor Yellow
        Write-Host "   ⚠️ 注意：如果你的【路由器】跑了科学上网/旁路代理/公司内网域名，请选 n（不要改本机 DNS）！" -ForegroundColor Red
        if ((Read-Host "   确认没有路由器旁路代理，要将 [$nicName] DNS 改为 223.5.5.5 + 119.29.29.29 吗？(y/n)") -match '^[yY]') {
            $ops.Add("Set-DnsClientServerAddress -InterfaceAlias '$nicName' -ServerAddresses @('223.5.5.5','119.29.29.29')")
            $rb.Add("Set-DnsClientServerAddress -InterfaceAlias '$nicName' -ResetServerAddresses")
        }
    }

    if ($ops.Count -eq 0) { Write-Host "  未选择任何网络改动。" -ForegroundColor Gray; return }

    $rbPath = Join-Path $BackupDir 'rollback_network_admin.ps1'
    $rb | Set-Content $rbPath -Encoding UTF8

    # 包装 20 秒断网自动回滚保护 (Dead-Man Switch)
    $netScript = Join-Path $BackupDir 'run_network_admin.ps1'
    $scriptLines = New-Object System.Collections.Generic.List[string]
    $scriptLines.Add('$ErrorActionPreference = "Continue"')
    foreach ($o in $ops) { $scriptLines.Add($o) }
    $scriptLines.Add('ipconfig /flushdns | Out-Null')
    $scriptLines.Add('$ok = $false; for ($i=1; $i -le 10; $i++) { Start-Sleep 2; if ((Test-Connection "' + $gw + '" -Count 1 -Quiet) -and (Test-Connection "223.5.5.5" -Count 1 -Quiet)) { $ok = $true; break } }')
    $scriptLines.Add('if (-not $ok) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $rbPath + '"; exit 2 }')
    $scriptLines | Set-Content $netScript -Encoding UTF8

    if ((Invoke-Elevated $netScript) -eq 2) {
        Write-Host "  [断网自动回滚已触发] 已在 20 秒内自动恢复原网络设置！" -ForegroundColor Red
        Log-Op "网络调优触发 20 秒断网保护并已自动回滚"
    } else {
        Log-Op "网络优化完成并通过内外网连通性验证（回滚脚本: $rbPath）"
    }
}

# --- 6. 系统暗病与安全底线修复（Defender 整盘排除修复 + Roaming MSIX 0x80070057 修复 + SFC 校验） ---
function Exec-SystemRepairMenu($State) {
    Write-Host "`n================ [7] 系统暗病修复与完整性校验 ================" -ForegroundColor Cyan
    Write-Host "  [a] 检查并修复 Windows Defender 整盘排除项漏洞（绝不关闭 Defender）"
    if ($State.RoamingIsWholeLink) {
        Write-Host "  [b] 一键修复「照片/小组件报参数错误 0x80070057」（将整目录 Roaming 联接拆分为子目录联接）" -ForegroundColor Yellow
    }
    Write-Host "  [c] 运行微软官方系统文件完整性修复 (sfc /scannow，修复系统莫名卡顿/闪退，约 3 分钟)"
    Write-Host "  [0] 返回"
    $sub = (Read-Host "请选择").Trim().ToLower()
    switch ($sub) {
        'a' {
            $df = Join-Path $BackupDir 'run_fix_defender_admin.ps1'
            @'
$mp = Get-MpPreference -ErrorAction SilentlyContinue
$bad = @($mp.ExclusionPath | Where-Object { $_ -match '^[A-Za-z]:\\?$' })
if ($bad.Count -eq 0) {
    Write-Host "[安全] 未发现整盘排除漏洞。" -ForegroundColor Green
} else {
    Write-Host ("[警告] 发现高危整盘排除项: " + ($bad -join ', ')) -ForegroundColor Red
    foreach ($b in $bad) { Remove-MpPreference -ExclusionPath $b -ErrorAction SilentlyContinue }
    Write-Host "[已修复] 已移除整盘排除项，Defender 实时防护恢复真正有效！" -ForegroundColor Green
}
Start-Sleep -Seconds 3
'@ | Set-Content $df -Encoding UTF8
            Invoke-Elevated $df | Out-Null
            Log-Op "已执行 Defender 整盘排除项安全核查与修复"
        }
        'b' {
            if (-not $State.RoamingIsWholeLink) { return }
            $roam = "$env:USERPROFILE\AppData\Roaming"
            $target = (Get-Item $roam -Force).Target | Select-Object -First 1
            if (-not $target -or -not (Test-Path $target)) { Write-Host "  无法解析 Roaming 目标路径。" -ForegroundColor Red; return }
            Write-Host "  将执行预置毫秒级原子切换：把 $roam 恢复为实体目录，Microsoft 留在 C 盘，其余子目录全建独立联接指向 $target。" -ForegroundColor Yellow
            if ((Read-Host "  确认执行？(y/n)") -notmatch '^[yY]') { return }
            $roamNew = "$env:USERPROFILE\AppData\Roaming.__wd_new"
            New-Item -ItemType Directory -Path $roamNew -Force | Out-Null
            robocopy "$target\Microsoft" "$roamNew\Microsoft" /E /COPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
            if ($LASTEXITCODE -ge 8) { Remove-Item $roamNew -Recurse -Force; Write-Host "  拷贝 Microsoft 失败，已安全中止。" -ForegroundColor Red; return }
            Get-ChildItem $target -File -Force | ForEach-Object { Copy-Item $_.FullName (Join-Path $roamNew $_.Name) -Force }
            Get-ChildItem $target -Directory -Force | Where-Object { $_.Name -ine 'Microsoft' } | ForEach-Object {
                cmd /c "mklink /J `"$(Join-Path $roamNew $_.Name)`" `"$($_.FullName)`"" | Out-Null
            }
            cmd /c "rmdir `"$roam`"" | Out-Null
            if (-not (Test-Path $roam)) {
                Rename-Item -Path $roamNew -NewName 'Roaming'
                Log-Op "已成功拆分 AppData\Roaming 联接，MSIX 照片/小组件参数错误已修复！"
            } else {
                Write-Host "  移除旧联接失败，原目录完好未动。" -ForegroundColor Red
            }
        }
        'c' {
            $sf = Join-Path $BackupDir 'run_sfc_admin.ps1'
            "sfc /scannow; Write-Host '校验结束，按任意键关闭...'; Read-Host" | Set-Content $sf -Encoding UTF8
            Invoke-Elevated $sf | Out-Null
            Log-Op "已执行 sfc /scannow 系统文件完整性校验"
        }
    }
}
