<#
.SYNOPSIS
    WinDoctor v1.1.1 - 安全优化与系统修复执行模块
.DESCRIPTION
    包含：C盘与全浏览器/国产应用纯垃圾清理（弹窗打勾自选）、DriverStore 旧驱动安全瘦身（弹窗打勾自选）、
    注册表/启动文件夹/UWP/计划任务/第三方常驻服务统一治理与回滚、
    外接键鼠USB断电与卡顿优化、电源/休眠/虚拟内存优化、右键菜单精简（弹窗打勾自选）、
    网络调优(Wi-Fi 5GHz / 有线EEE / DNS，20秒断网自动回滚) + 4秒下载测速与Bufferbloat实测、
    以及系统暗病修复(Defender整盘排除修复 / Roaming MSIX 0x80070057修复 / SFC校验)。
#>

# --- 1. C 盘纯垃圾、全浏览器/国产软件纯缓存、旧 DriverStore 与 DISM 瘦身 ---
function Exec-CleanTargets($State, [bool]$AutoMode = $false) {
    $cBefore = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    $adminCmds = New-Object System.Collections.Generic.List[string]

    $targets = @()
    if ($AutoMode) {
        # [1] 一键优化绝不擅自清理开发工具包缓存 (uv/pnpm/npm/pip)，只清纯系统/浏览器/软件临时缓存
        $targets = @($State.CleanList | Where-Object { $_.Mode -ne 'DevCache' })
    } else {
        if ($State.CleanList.Count -gt 0) {
            $pickList = @($State.CleanList | ForEach-Object {
                $cat = if ($_.Mode -eq 'DevCache') { '开发缓存(按需)' } elseif ($_.Mode -eq 'BrowserCache') { '浏览器纯缓存(推荐)' } else { '系统/软件纯缓存(推荐)' }
                [PSCustomObject]@{ Raw=$_; Category=$cat; SizeStr="$($_.GB) GB"; Name=$_.Name; Path=$_.Path }
            })
            $picked = Show-CheckPicker -Title 'WinDoctor [2] C 盘缓存与纯垃圾精细清理' `
                -Subtitle '工具已按类型分类（默认勾选系统/浏览器纯缓存，开发缓存默认不勾；绝不动密码、Cookie 与个人文件），你可自由增减勾选：' `
                -Items $pickList `
                -Columns @(
                    @{ Header='分类建议'; Prop='Category'; Width=155 },
                    @{ Header='体积';     Prop='SizeStr';  Width=85  },
                    @{ Header='清理项目'; Prop='Name';     Width=210 },
                    @{ Header='位置';     Prop='Path';     Width=360 }
                ) `
                -PreCheckScript { param($x) $x.Raw.Mode -ne 'DevCache' } `
                -ConfirmText '开始清理勾选项'
            if ($null -eq $picked) { return }
            $targets = @($picked | ForEach-Object { $_.Raw })
        } else {
            Write-Host "  [很干净] 未检测到可清理的 C 盘大体积缓存。" -ForegroundColor Green
        }
    }

    foreach ($cl in $targets) {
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

    # 非自动模式下：DriverStore 已被新版取代的旧驱动包（弹窗打勾自选，默认全不勾）
    if (-not $AutoMode -and $State.OldDriverPacks -and $State.OldDriverPacks.Count -gt 0) {
        if ((Read-Host "检测到 $($State.OldDriverPacks.Count) 个已被新版取代（>60天）的旧驱动包，是否打开清单查看并自选清理？(y/n)") -match '^[yY]') {
            $pickedDrv = Show-CheckPicker -Title 'WinDoctor 旧驱动包清理 (DriverStore 冗余)' `
                -Subtitle '以下旧驱动包均已有更新版本且早于最新版 60 天以上（默认全不勾；刚更新完驱动建议先稳用几天再清）：' `
                -Items @($State.OldDriverPacks) `
                -Columns @(
                    @{ Header='发布包名'; Prop='Published'; Width=130 },
                    @{ Header='原始 INF'; Prop='Original';  Width=220 },
                    @{ Header='旧版日期与版本号'; Prop='Version'; Width=360 }
                ) `
                -ConfirmText '删除勾选旧驱动包'
            if ($pickedDrv -and $pickedDrv.Count -gt 0) {
                foreach ($od in $pickedDrv) { $adminCmds.Add("pnputil /delete-driver $($od.Published) | Out-Null") }
            }
        }
    }

    $doDism = if ($AutoMode) { $true } else { (Read-Host "是否执行官方 DISM 组件清理（安全瘦身 WinSxS，约 1-2 分钟）？(y/n)") -match '^[yY]' }
    if ($doDism) { $adminCmds.Add("dism.exe /Online /Cleanup-Image /StartComponentCleanup") }

    if ($adminCmds.Count -gt 0) {
        $af = Join-Path $BackupDir 'run_clean_admin.ps1'
        $adminCmds | Set-Content $af -Encoding UTF8
        Invoke-Elevated $af | Out-Null
        Log-Op "已完成系统级垃圾、旧驱动包与 DISM 瘦身"
    }
    $cAfter = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    Write-Host ("`n  >>> C 盘剩余空间: {0} GB -> {1} GB (净释放 +{2} GB)" -f $cBefore, $cAfter, [math]::Round($cAfter - $cBefore, 2)) -ForegroundColor Green
}

# --- 2. 注册表自启、启动文件夹快捷方式、UWP自启、计划任务与第三方常驻服务统一治理 ---
function Exec-DisableStartupAndServices($Items) {
    if (-not $Items -or $Items.Count -eq 0) { return }
    reg export "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" (Join-Path $BackupDir 'hkcu_run_before.reg') /y | Out-Null
    $lnkBakDir = Join-Path $BackupDir 'startup_lnk_backup'
    $rbU = New-Object System.Collections.Generic.List[string]; $rbU.Add('# WinDoctor 用户级自启/UWP/任务回滚脚本')
    $rbA = New-Object System.Collections.Generic.List[string]; $rbA.Add('# WinDoctor 系统级自启/服务回滚脚本（需管理员）')
    $admOps = New-Object System.Collections.Generic.List[string]
    $userCnt = 0; $admCnt = 0

    foreach ($it in $Items) {
        $esc = $it.Cmd -replace "'", "''"
        if ($it.Type -eq 'Task') {
            $rbU.Add("Enable-ScheduledTask -TaskPath '$($it.Path)' -TaskName '$($it.Cmd)' -ErrorAction SilentlyContinue | Out-Null")
            Disable-ScheduledTask -TaskPath $it.Path -TaskName $it.Cmd -ErrorAction SilentlyContinue | Out-Null
            Log-Op "已禁用计划任务: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'UWP') {
            $rbU.Add("Set-ItemProperty -Path '$($it.Path)' -Name 'State' -Value 2 -Type DWord -ErrorAction SilentlyContinue")
            Set-ItemProperty -Path $it.Path -Name 'State' -Value 1 -Type DWord -ErrorAction SilentlyContinue
            Log-Op "已停用商店(UWP)自启: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'StartupLnk' -and -not $it.Admin) {
            New-Item -ItemType Directory -Path $lnkBakDir -Force | Out-Null
            $bakFile = Join-Path $lnkBakDir (Split-Path $it.Path -Leaf)
            Copy-Item -Path $it.Path -Destination $bakFile -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $it.Path -Force -ErrorAction SilentlyContinue
            $rbU.Add("if (Test-Path '$bakFile') { Copy-Item '$bakFile' '$($it.Path)' -Force }")
            Log-Op "已备份并移出启动文件夹项: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'StartupLnk' -and $it.Admin) {
            New-Item -ItemType Directory -Path $lnkBakDir -Force | Out-Null
            $bakFile = Join-Path $lnkBakDir (Split-Path $it.Path -Leaf)
            $admOps.Add("Copy-Item -Path '$($it.Path)' -Destination '$bakFile' -Force -ErrorAction SilentlyContinue; Remove-Item -Path '$($it.Path)' -Force -ErrorAction SilentlyContinue")
            $rbA.Add("if (Test-Path '$bakFile') { Copy-Item '$bakFile' '$($it.Path)' -Force }")
            $admCnt++
        } elseif ($it.Type -eq 'RegRun' -and -not $it.Admin) {
            $rbU.Add("Set-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -Value '$esc'")
            Remove-ItemProperty -Path $it.Path -Name $it.Name -ErrorAction SilentlyContinue
            Log-Op "已停用用户自启: $($it.Name)"; $userCnt++
        } elseif ($it.Type -eq 'RegRun' -and $it.Admin) {
            $rbA.Add("Set-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -Value '$esc'")
            $admOps.Add("Remove-ItemProperty -Path '$($it.Path)' -Name '$($it.Name)' -ErrorAction SilentlyContinue")
            $admCnt++
        } elseif ($it.Type -eq 'Service') {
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
        Log-Op "已完成 $admCnt 项系统级自启/公共启动项/第三方服务改手动并停止"
    }
}

# --- 3. 性能、输入卡顿（USB 键鼠断电 + 电源计划 + 休眠 + 虚拟内存） ---
function Exec-PerformanceAndInput($State, [bool]$AutoMode = $false) {
    $admOps = New-Object System.Collections.Generic.List[string]
    $rbA = New-Object System.Collections.Generic.List[string]; $rbA.Add('# WinDoctor 性能/电源/USB回滚脚本（需管理员）')

    if ($State.PowerPlanBad) {
        $oldGuid = $State.ActiveSchemeGuid
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e | Out-Null
        if ($oldGuid) { $rbA.Add("powercfg /setactive $oldGuid") }
        Log-Op "已将异常电源计划恢复为系统推荐的「平衡」模式"
    }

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

    $doUsb = if ($AutoMode) { $true } else { (Read-Host "是否关闭外接 USB 键鼠/Hub 的自动断电省电（防无线键鼠休眠首击卡顿）？(y/n)") -match '^[yY]' }
    if ($doUsb) {
        $admOps.Add(@'
$usbDevs = Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.Enable -eq $true -and $_.InstanceName -match 'USB\\VID_' -and $_.InstanceName -notmatch 'VID_8087&PID_002|VID_0BDA&PID_B00|ROOT_HUB' }
foreach ($d in $usbDevs) { Set-CimInstance -InputObject $d -Property @{ Enable = $false } -ErrorAction SilentlyContinue }
'@)
        $rbA.Add('Get-CimInstance -Namespace root\wmi -ClassName MSPower_DeviceEnable -ErrorAction SilentlyContinue | Where-Object { $_.InstanceName -match "USB\\VID_" } | ForEach-Object { Set-CimInstance -InputObject $_ -Property @{ Enable = $true } -ErrorAction SilentlyContinue }')
    }

    if (-not $State.IsLaptop -and $State.HiberGB -ge 1.0 -and -not $AutoMode) {
        if ((Read-Host "台式机关闭休眠可立刻省出 $($State.HiberGB) GB C 盘空间，是否关闭？(y/n)") -match '^[yY]') {
            $admOps.Add("powercfg /hibernate off")
            $rbA.Add("powercfg /hibernate on")
        }
    }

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

# --- 4. 右键菜单精简（弹窗打勾自选，自动保护 Windows Defender EPP，完整 .reg 备份） ---
function Exec-CleanContextMenu($State) {
    $list = @($State.ContextBloat)
    if (-not $list -or $list.Count -eq 0) { Write-Host "  右键菜单非常干净，无需清理。" -ForegroundColor Green; return }

    $picked = Show-CheckPicker -Title 'WinDoctor [6] 资源管理器右键冗余扩展精简' `
        -Subtitle '默认全不勾，请自行打勾要移除的第三方右键菜单项（已自动保护 Windows Defender，移除前完整导出 3 份 .reg 备份）：' `
        -Items $list `
        -Columns @(
            @{ Header='扩展名称'; Prop='Name';    Width=190 },
            @{ Header='作用范围'; Prop='KeyBase'; Width=270 },
            @{ Header='关联 DLL'; Prop='Dll';     Width=350 }
        ) `
        -ConfirmText '移除勾选扩展'
    if (-not $picked -or $picked.Count -eq 0) { return }

    $ops = New-Object System.Collections.Generic.List[string]
    $ops.Add("reg export 'HKCR\*\shellex\ContextMenuHandlers' '$BackupDir\ctx_star.reg' /y | Out-Null")
    $ops.Add("reg export 'HKCR\Directory\shellex\ContextMenuHandlers' '$BackupDir\ctx_dir.reg' /y | Out-Null")
    $ops.Add("reg export 'HKCR\Directory\Background\shellex\ContextMenuHandlers' '$BackupDir\ctx_bg.reg' /y | Out-Null")
    foreach ($it in $picked) {
        $p = $it.RegPath -replace "'", "''"
        $ops.Add("Remove-Item -LiteralPath '$p' -Recurse -Force -ErrorAction SilentlyContinue")
    }
    @(
        "# WinDoctor 右键菜单回滚脚本",
        "foreach (`$f in @('ctx_star.reg','ctx_dir.reg','ctx_bg.reg')) { `$p = Join-Path '$BackupDir' `$f; if (Test-Path `$p) { reg import `$p | Out-Null } }"
    ) | Set-Content (Join-Path $BackupDir 'rollback_contextmenu_admin.ps1') -Encoding UTF8
    $cf = Join-Path $BackupDir 'run_ctx_admin.ps1'; $ops | Set-Content $cf -Encoding UTF8
    Invoke-Elevated $cf | Out-Null
    Log-Op "已完成右键菜单精简（3 份 .reg 完整备份，按 R 可还原）"
}

# --- 5a. 4 秒下载测速与满载延迟恶化 (Bufferbloat) 实测 ---
function Exec-BufferbloatTest($State) {
    Write-Host "`n--- 4 秒宽带测速与下载满载延迟 (Bufferbloat) 实测（纯内存流，不写盘） ---" -ForegroundColor Cyan
    $gw = if ($State.Gateway) { $State.Gateway } else { '192.168.1.1' }
    Write-Host "  1) 测空载基线延迟..." -ForegroundColor Gray
    $gwIdle = @((Test-Connection $gw -Count 4 -ErrorAction SilentlyContinue).ResponseTime)
    $extIdle = @((Test-Connection 223.5.5.5 -Count 4 -ErrorAction SilentlyContinue).ResponseTime)
    $gwIdleAvg = if ($gwIdle.Count -gt 0) { [math]::Round(($gwIdle | Measure-Object -Average).Average, 1) } else { -1 }
    $extIdleAvg = if ($extIdle.Count -gt 0) { [math]::Round(($extIdle | Measure-Object -Average).Average, 1) } else { -1 }
    Write-Host ("     空载网关 ({0}): 均 {1} ms | 空载外网 (223.5.5.5): 均 {2} ms" -f $gw, $gwIdleAvg, $extIdleAvg)

    $urls = @('https://dldir1v6.qq.com/weixin/Windows/WeChatSetup.exe','https://speed.cloudflare.com/__down?bytes=100000000')
    $chosen = $null
    foreach ($u in $urls) {
        $probe = curl.exe -s -L -r 0-524287 -o NUL --connect-timeout 3 --max-time 5 -w "%{http_code} %{size_download}" $u 2>$null
        $pp = $probe -split '\s+'
        if (($pp[0] -eq '200' -or $pp[0] -eq '206') -and [long]$pp[1] -gt 200000) { $chosen = $u; break }
    }
    if (-not $chosen) { Write-Host "  [提示] 测试源暂不可达，请检查网络连接。" -ForegroundColor Yellow; return }

    Write-Host "  2) 正在进行 4 秒下载测速并同步探测满载延迟..." -ForegroundColor Gray
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'curl.exe'
    $psi.Arguments = "-s -L -o NUL --max-time 4 -w ""%{speed_download} %{size_download}"" `"$chosen`""
    $psi.RedirectStandardOutput = $true; $psi.UseShellExecute = $false
    $proc = [System.Diagnostics.Process]::Start($psi)
    Start-Sleep -Milliseconds 500
    $gwLoad = @(); $extLoad = @()
    for ($i = 0; $i -lt 5; $i++) {
        $a = (Test-Connection $gw -Count 1 -ErrorAction SilentlyContinue).ResponseTime
        $b = (Test-Connection 223.5.5.5 -Count 1 -ErrorAction SilentlyContinue).ResponseTime
        if ($null -ne $a) { $gwLoad += $a }
        if ($null -ne $b) { $extLoad += $b }
        Start-Sleep -Milliseconds 300
    }
    $proc.WaitForExit(6000) | Out-Null
    $sp = ($proc.StandardOutput.ReadToEnd().Trim()) -split '\s+'
    $mbps = if ($sp.Count -ge 1 -and $sp[0] -match '^\d') { [math]::Round(([double]$sp[0] * 8) / 1000000, 1) } else { 0 }
    $mbs  = if ($sp.Count -ge 1 -and $sp[0] -match '^\d') { [math]::Round([double]$sp[0] / 1MB, 1) } else { 0 }
    $extLoadAvg = if ($extLoad.Count -gt 0) { [math]::Round(($extLoad | Measure-Object -Average).Average, 1) } else { -1 }
    $extLoadMax = if ($extLoad.Count -gt 0) { ($extLoad | Measure-Object -Maximum).Maximum } else { -1 }
    $delta = if ($extIdleAvg -ge 0 -and $extLoadAvg -ge 0) { [math]::Round($extLoadAvg - $extIdleAvg, 1) } else { 0 }
    $grade = if ($delta -le 10) { 'A (极佳，几乎无 Bufferbloat)' } elseif ($delta -le 30) { 'B (良好，轻微抖动)' } elseif ($delta -le 80) { 'C (中度延迟恶化，建议路由器开 SQM/QoS)' } else { 'D (严重 Bufferbloat，下载时游戏/会议会明显卡顿)' }

    Write-Host ("`n  >>> 单线程实测速率 : {0} Mbps ({1} MB/s) | 网卡协商: {2}" -f $mbps, $mbs, $State.NetSummary) -ForegroundColor Cyan
    Write-Host ("  >>> 满载外网延迟   : 均 {0} ms / 峰值 {1} ms (较空载恶化 +{2} ms)" -f $extLoadAvg, $extLoadMax, [math]::Max(0,$delta)) -ForegroundColor $(if($delta -le 15){'Green'}elseif($delta -le 50){'Yellow'}else{'Red'})
    Write-Host ("  >>> Bufferbloat 评级: {0}" -f $grade) -ForegroundColor $(if($delta -le 15){'Green'}elseif($delta -le 50){'Yellow'}else{'Red'})
    Log-Op "Bufferbloat 实测: ${mbps} Mbps, 空载 ${extIdleAvg}ms -> 满载 ${extLoadAvg}ms (峰值 ${extLoadMax}ms), 评级 $grade"
}

# --- 5. 全链路网络中心（优化 + 20 秒断网自动回滚 + Bufferbloat 实测） ---
function Exec-NetworkOptimization($State) {
    Write-Host "`n================ [5] 网络深度体检与优化（内置 20 秒断网自动回滚） ================" -ForegroundColor Cyan
    Write-Host "  [a] 网卡与 DNS 安全优化（Wi-Fi 5GHz / 有线关 EEE 节能 / 可选 DNS 提速）"
    Write-Host "  [b] 4 秒宽带测速与下载满载延迟 (Bufferbloat) 实测"
    Write-Host "  [0] 返回"
    $sub = (Read-Host "请选择 (a / b / 0)").Trim().ToLower()
    if ($sub -eq 'b') { Exec-BufferbloatTest $State; return }
    if ($sub -ne 'a') { return }

    $nicName = if ($State.ActiveNicName) { $State.ActiveNicName } else { $State.WlanName }
    if (-not $nicName) { Write-Host "  未检测到活跃物理网卡。" -ForegroundColor Gray; return }
    $gw = if ($State.Gateway) { $State.Gateway } else { '223.5.5.5' }
    $ops = New-Object System.Collections.Generic.List[string]
    $rb = New-Object System.Collections.Generic.List[string]; $rb.Add('# WinDoctor 网络设置回滚脚本（需管理员）')

    if ($State.WlanName) {
        if ((Read-Host "1) 对 Wi-Fi [$($State.WlanName)] 设置首选 5GHz + 漫游降一档防掉 2.4G？(y/n)") -match '^[yY]') {
            $wn = $State.WlanName
            $ops.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamingPreferredBandType' -DisplayValue '3. Prefer 5GHz band' -ErrorAction SilentlyContinue")
            $ops.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamAggressiveness' -DisplayValue '2. Medium-low' -ErrorAction SilentlyContinue")
            $rb.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamingPreferredBandType' -DisplayValue '1. No Preference' -ErrorAction SilentlyContinue")
            $rb.Add("Set-NetAdapterAdvancedProperty -Name '$wn' -RegistryKeyword 'RoamAggressiveness' -DisplayValue '3. Medium' -ErrorAction SilentlyContinue")
        }
    } elseif ($State.EthName) {
        if ((Read-Host "1) 对有线网卡 [$($State.EthName)] 关闭节能以太网 (EEE) 降低延迟抖动？(y/n)") -match '^[yY]') {
            $en = $State.EthName
            $ops.Add("Get-NetAdapterAdvancedProperty -Name '$en' | Where-Object { `$_.DisplayName -match 'Energy|EEE|Green|节能' } | ForEach-Object { Set-NetAdapterAdvancedProperty -Name '$en' -RegistryKeyword `$_.RegistryKeyword -RegistryValue 0 -ErrorAction SilentlyContinue }")
            $rb.Add("Get-NetAdapterAdvancedProperty -Name '$en' | Where-Object { `$_.DisplayName -match 'Energy|EEE|Green|节能' } | ForEach-Object { Set-NetAdapterAdvancedProperty -Name '$en' -RegistryKeyword `$_.RegistryKeyword -RegistryValue 1 -ErrorAction SilentlyContinue }")
        }
    }

    if ($State.DnsSlow) {
        Write-Host ("`n2) 检测到当前 DNS ($($State.CurrentDns)) 平均 $($State.CurrentDnsMs) ms，公共 DNS 仅 $($State.BestPubDnsMs) ms。") -ForegroundColor Yellow
        Write-Host "   ⚠️ 注意：如果你的【路由器】跑了科学上网/旁路代理/公司内网域名，请选 n（不要改本机 DNS）！" -ForegroundColor Red
        if ((Read-Host "   确认没有路由器旁路代理，要将 [$nicName] DNS 改为 223.5.5.5 + 119.29.29.29 吗？(y/n)") -match '^[yY]') {
            $ops.Add("Set-DnsClientServerAddress -InterfaceAlias '$nicName' -ServerAddresses @('223.5.5.5','119.29.29.29')")
            $rb.Add("Set-DnsClientServerAddress -InterfaceAlias '$nicName' -ResetServerAddresses")
        }
    }

    if ($ops.Count -eq 0) { Write-Host "  未选择任何网络改动。" -ForegroundColor Gray; return }
    $rbPath = Join-Path $BackupDir 'rollback_network_admin.ps1'
    $rb | Set-Content $rbPath -Encoding UTF8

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

# --- 6. 系统暗病与安全底线修复 ---
function Exec-SystemRepairMenu($State) {
    Write-Host "`n================ [7] 系统暗病修复与完整性校验 ================" -ForegroundColor Cyan
    Write-Host "  [a] 检查并修复 Windows Defender 整盘排除项漏洞（绝不关闭 Defender）"
    if ($State.RoamingIsWholeLink) {
        Write-Host "  [b] 一键修复「照片/小组件报参数错误 0x80070057」（将整目录 Roaming 联接拆分为子目录联接）" -ForegroundColor Yellow
    }
    Write-Host "  [c] 运行微软官方系统文件完整性修复 (sfc /scannow，约 3 分钟)"
    Write-Host "  [0] 返回"
    $sub = (Read-Host "请选择").Trim().ToLower()
    switch ($sub) {
        'a' {
            $df = Join-Path $BackupDir 'run_fix_defender_admin.ps1'
            @'
$mp = Get-MpPreference -ErrorAction SilentlyContinue
$bad = @($mp.ExclusionPath | Where-Object { $_ -match '^[A-Za-z]:\\?$' })
if ($bad.Count -eq 0) { Write-Host "[安全] 未发现整盘排除漏洞。" -ForegroundColor Green }
else {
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
            if ($LASTEXITCODE -ge 8) { Remove-Item $roamNew -Recurse -Force; Write-Host "  拷贝失败，已安全中止。" -ForegroundColor Red; return }
            Get-ChildItem $target -File -Force | ForEach-Object { Copy-Item $_.FullName (Join-Path $roamNew $_.Name) -Force }
            Get-ChildItem $target -Directory -Force | Where-Object { $_.Name -ine 'Microsoft' } | ForEach-Object {
                cmd /c "mklink /J `"$(Join-Path $roamNew $_.Name)`" `"$($_.FullName)`"" | Out-Null
            }
            cmd /c "rmdir `"$roam`"" | Out-Null
            if (-not (Test-Path $roam)) { Rename-Item -Path $roamNew -NewName 'Roaming'; Log-Op "已成功拆分 AppData\Roaming 联接！" }
            else { Write-Host "  移除旧联接失败，原目录完好未动。" -ForegroundColor Red }
        }
        'c' {
            $sf = Join-Path $BackupDir 'run_sfc_admin.ps1'
            "sfc /scannow; Write-Host '校验结束，按回车关闭...'; Read-Host" | Set-Content $sf -Encoding UTF8
            Invoke-Elevated $sf | Out-Null
            Log-Op "已执行 sfc /scannow 系统文件完整性校验"
        }
    }
}
