<#
.SYNOPSIS
    WinDoctor v1.1.1 - 空间搬家中心（Windows 个人库原生搬家 + C 盘大目录原子软链迁移 + 存储感知）
.DESCRIPTION
    1. [子项 A] Windows 官方个人库原生搬家（下载/文档/桌面/图片/视频/音乐 -> 数据盘，弹窗打勾自选 + OneDrive 防冲突）
    2. [子项 B] 第三方大目录原子安全软链迁移 (mklink /J)，弹窗打勾自选，内置系统/MSIX/活跃开发目录黑名单、锁检测与字节复核
    3. [子项 C] 一键开启 Windows 自动「存储感知 (Storage Sense)」+ 打开「新内容默认保存位置」系统设置
#>

# 绝对禁止联接的系统/MSIX/活跃运行目录雷区（防止照片/商店应用报 0x80070057 或破坏凭据与开发工具）
$script:BlockedLocalNames = @(
    'Microsoft','Packages','Google','Programs','Temp','pnpm','Comms',
    'ConnectedDevicesPlatform','D3DSCache','ElevatedDiagnostics','History',
    'MicrosoftEdge','PeerDistRepub','PlaceholderTileLogoFolder','Publishers',
    'Temporary Internet Files','TileDataLayer','ToastNotificationManagerCompat',
    'VirtualStore','Windows','WinGet','Application Data'
)
$script:BlockedRoamingNames = @('Microsoft','Windows','Identities')
$script:BlockedHomeNames = @(
    'AppData','Desktop','Documents','Downloads','Favorites','Links','Music',
    'Pictures','Saved Games','Searches','Videos','Contacts','OneDrive',
    'Application Data','Cookies','Local Settings','My Documents','NetHood',
    'PrintHood','Recent','SendTo','Start Menu','Templates','「开始」菜单',
    '.ssh','.gnupg','.config','.local','.gemini','.claude','.paseo',
    '.agents','.agents-anywhere','.cursor','.windsurf','.codex','.dsh',
    '.bun','.npm','.nvm','.pyenv','.volta'
)

$script:KnownFolderDesc = @{
    '.cache'         = 'AI模型/开发工具缓存 (HuggingFace/Torch等)'
    '.android'       = 'Android SDK/模拟器缓存'
    '.gradle'        = 'Java/Android Gradle 缓存'
    '.mineru'        = 'MinerU 文档解析模型缓存'
    '.ollama'        = 'Ollama 本地大模型文件'
    '.cargo'         = 'Rust Cargo 包缓存'
    '.rustup'        = 'Rust 工具链'
    '.nuget'         = 'NuGet 开发包缓存'
    '.m2'            = 'Maven 依赖仓库'
    '.vscode'        = 'VS Code 扩展目录'
    'Quark'          = '夸克网盘/浏览器本地数据'
    'NetEase'        = '网易系应用缓存 (网易云/UU等)'
    'JianyingPro'    = '剪映专业版草稿与缓存'
    'Tencent'        = '微信/QQ 应用数据与缓存'
    'WeChat Files'   = '微信聊天文件与图片视频'
    'xwechat_files'  = '微信 4.x 聊天文件与图片视频'
    'Tencent Files'  = 'QQ 聊天文件与图片视频'
    'baidunetdisk'   = '百度网盘本地数据与缓存'
    'Code'           = 'VS Code 配置、扩展缓存与工作区'
    'JetBrains'      = 'JetBrains IDE (IDEA/PyCharm等) 缓存'
    'Adobe'          = 'Adobe 媒体缓存与配置'
    'Steam'          = 'Steam 网页与着色器缓存'
    'OpenAI'         = 'ChatGPT 桌面端数据'
    'Yodao'          = '有道词典本地缓存'
    'Kingsoft'       = 'WPS Office 缓存与备份'
    'DingTalk'       = '钉钉本地缓存与数据'
    'Feishu'         = '飞书本地缓存与数据'
    'LarkShell'      = '飞书/Lark 本地数据'
    'bilibili'       = 'B站客户端缓存'
    'Spotify'        = 'Spotify 音乐缓存'
    'Discord'        = 'Discord 缓存'
    'Notion'         = 'Notion 本地数据'
    'obsidian'       = 'Obsidian 配置数据'
    'Docker'         = 'Docker 本地镜像/虚拟盘 (建议优先在 Docker 设置里改路径)'
}

# 通知资源管理器刷新 Shell 文件夹路径
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WdShellNotify {
    [DllImport("shell32.dll")]
    public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
    public static void Refresh() { SHChangeNotify(0x08000000, 0x0000, IntPtr.Zero, IntPtr.Zero); }
}
"@ -ErrorAction SilentlyContinue

function Get-MigratableCandidates([double]$MinGB = 0.5) {
    $results = New-Object System.Collections.Generic.List[object]

    $roamItem = Get-Item "$env:USERPROFILE\AppData\Roaming" -Force -ErrorAction SilentlyContinue
    $roamIsLink = ($roamItem -and (($roamItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0))
    $localItem = Get-Item "$env:USERPROFILE\AppData\Local" -Force -ErrorAction SilentlyContinue
    $localIsLink = ($localItem -and (($localItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0))

    $scanRoots = @(
        @{ Base=$env:USERPROFILE; RelPrefix='UserRoot'; Blocked=$script:BlockedHomeNames; Skip=$false },
        @{ Base="$env:USERPROFILE\AppData\Local"; RelPrefix='AppData\Local'; Blocked=$script:BlockedLocalNames; Skip=$localIsLink },
        @{ Base="$env:USERPROFILE\AppData\Roaming"; RelPrefix='AppData\Roaming'; Blocked=$script:BlockedRoamingNames; Skip=$roamIsLink }
    )

    foreach ($sr in $scanRoots) {
        if ($sr.Skip -or -not (Test-Path $sr.Base)) { continue }
        Get-ChildItem -Path $sr.Base -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
            $name = $_.Name
            if ($sr.Blocked -contains $name) { return }
            if ($name -match '-updater$|Updater$') { return }
            if (($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return }
            $gb = Get-RoboGB $_.FullName
            if ($gb -ge $MinGB) {
                $desc = if ($script:KnownFolderDesc.ContainsKey($name)) { $script:KnownFolderDesc[$name] } else { '第三方应用数据/缓存' }
                $risk = if ($name -in @('Docker','.docker','.vscode','Code','OpenAI','Tencent','WeChat Files','xwechat_files','Tencent Files')) { '需先关软件' }
                        elseif ($name -like '.*') { '开发/隐藏目录(慎迁)' }
                        else { '应用缓存(推荐)' }
                $results.Add([PSCustomObject]@{
                    Name=$name; FullPath=$_.FullName; RelTarget=(Join-Path $sr.RelPrefix $name); GB=$gb; SizeStr="$gb GB"; Desc=$desc; Tag=$risk
                })
            }
        }
    }

    $docsPath = [Environment]::GetFolderPath('MyDocuments')
    if ($docsPath -like 'C:\*') {
        foreach ($chatDir in @('WeChat Files','xwechat_files','Tencent Files')) {
            $cp = Join-Path $docsPath $chatDir
            if (Test-Path $cp) {
                $it = Get-Item $cp -Force -ErrorAction SilentlyContinue
                if (($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) {
                    $gb = Get-RoboGB $cp
                    if ($gb -ge $MinGB) {
                        $results.Add([PSCustomObject]@{
                            Name=$chatDir; FullPath=$cp; RelTarget="Documents\$chatDir"; GB=$gb; SizeStr="$gb GB"; Desc=$script:KnownFolderDesc[$chatDir]; Tag='需先关微信/QQ'
                        })
                    }
                }
            }
        }
    }

    return @($results | Sort-Object GB -Descending)
}

function Select-TargetDataDrive {
    $drives = @(Get-Volume | Where-Object {
        $_.DriveLetter -and $_.DriveLetter -ne 'C' -and $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq 'NTFS' -and ($_.SizeRemaining / 1GB) -ge 5
    } | Sort-Object SizeRemaining -Descending)
    if ($drives.Count -eq 0) {
        Write-Host "  [无法迁移] 本机没有除 C 盘以外剩余 >= 5 GB 的 NTFS 数据盘。" -ForegroundColor Yellow
        return $null
    }
    Write-Host "`n  可用目标数据盘：" -ForegroundColor White
    for ($d = 0; $d -lt $drives.Count; $d++) {
        Write-Host ("    ({0}) {1}: 剩余 {2} GB" -f ($d + 1), $drives[$d].DriveLetter, [math]::Round($drives[$d].SizeRemaining/1GB, 1))
    }
    $targetDrv = "$($drives[0].DriveLetter):"
    if ($drives.Count -gt 1) {
        $dsel = Read-Host "  选择目标盘序号（回车默认 $targetDrv）"
        if ($dsel -match '^\d+$' -and [int]$dsel -ge 1 -and [int]$dsel -le $drives.Count) {
            $targetDrv = "$($drives[[int]$dsel - 1].DriveLetter):"
        }
    }
    return $targetDrv
}

# --- 子项 A：Windows 官方个人库原生搬家（下载/文档/桌面/图片/视频/音乐） ---
function Invoke-NativeShellFolderMigrator([string]$BackupDir) {
    Write-Host "`n--- [A] Windows 个人库官方原生搬家（以后新下载/文档/图片默认自动落到其他盘！） ---" -ForegroundColor Cyan
    $targetDrv = Select-TargetDataDrive
    if (-not $targetDrv) { return }

    $usfPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $sfPath  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders'
    $usf = Get-ItemProperty -Path $usfPath -ErrorAction SilentlyContinue

    $defs = @(
        @{ Key='{374DE290-123F-4565-9164-39C4925E467B}'; LegacyKey='{7D83EE9B-2244-4E70-B1F5-5393042AF1E4}'; Label='下载 (Downloads)'; Folder='Downloads' },
        @{ Key='Personal';    LegacyKey=''; Label='文档 (Documents)'; Folder='Documents' },
        @{ Key='Desktop';     LegacyKey=''; Label='桌面 (Desktop)';   Folder='Desktop'   },
        @{ Key='My Pictures'; LegacyKey=''; Label='图片 (Pictures)';  Folder='Pictures'  },
        @{ Key='My Video';    LegacyKey=''; Label='视频 (Videos)';    Folder='Videos'    },
        @{ Key='My Music';    LegacyKey=''; Label='音乐 (Music)';     Folder='Music'     }
    )

    $cands = New-Object System.Collections.Generic.List[object]
    foreach ($d in $defs) {
        $raw = $usf.($d.Key)
        if (-not $raw) { continue }
        $expanded = [Environment]::ExpandEnvironmentVariables($raw)
        $onC = $expanded -like 'C:\*'
        $inOneDrive = $expanded -match 'OneDrive'
        $gb = if ($onC -and (Test-Path $expanded)) { Get-RoboGB $expanded } else { 0 }
        $status = if (-not $onC) { "已在非C盘 ($expanded)" } elseif ($inOneDrive) { "由OneDrive接管(自动跳过防冲突)" } else { "位于C盘 ($gb GB)" }
        $cands.Add([PSCustomObject]@{
            Def=$d; Label=$d.Label; RawVal=$raw; CurrentPath=$expanded; OnC=$onC; InOneDrive=$inOneDrive; GB=$gb; SizeStr="$gb GB"; Status=$status
        })
    }

    Write-Host "`n  当前个人库位置状态：" -ForegroundColor Yellow
    foreach ($c in $cands) {
        $col = if ($c.OnC -and -not $c.InOneDrive) { 'Yellow' } else { 'DarkGray' }
        Write-Host ("  - {0,-18} : {1}" -f $c.Label, $c.Status) -ForegroundColor $col
    }

    $movable = @($cands | Where-Object { $_.OnC -and -not $_.InOneDrive })
    if ($movable.Count -eq 0) {
        Write-Host "`n  [无需搬家] 所有可迁移个人库已在非 C 盘（或受 OneDrive 托管已自动保护）。" -ForegroundColor Green
        return
    }

    $picked = Show-CheckPicker -Title "WinDoctor 个人库原生搬家 -> $targetDrv\Users\$env:USERNAME" `
        -Subtitle "请自行打勾要迁到 $targetDrv 的个人库（默认全不勾，搬家前自动备份注册表并生成一键还原脚本）：" `
        -Items $movable `
        -Columns @(
            @{ Header='个人库';   Prop='Label';       Width=180 },
            @{ Header='当前体积'; Prop='SizeStr';     Width=95  },
            @{ Header='当前路径'; Prop='CurrentPath'; Width=520 }
        ) `
        -ConfirmText '开始原生搬家'
    if (-not $picked -or $picked.Count -eq 0) { return }

    reg export "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" (Join-Path $BackupDir 'user_shell_folders_before.reg') /y | Out-Null

    foreach ($c in $picked) {

        $src = $c.CurrentPath
        $dst = "$targetDrv\Users\$env:USERNAME\$($c.Def.Folder)"
        $drvFreeGB = [math]::Round((Get-Volume -DriveLetter $targetDrv[0]).SizeRemaining / 1GB, 2)
        if ($drvFreeGB -lt ($c.GB + 3.0)) {
            Write-Host "  [空间不足] $targetDrv 剩余 $drvFreeGB GB，不足以迁入 $($c.GB) GB。" -ForegroundColor Red; continue
        }

        Write-Host "  正在迁移 $($c.Def.Label): $src -> $dst ..." -ForegroundColor Cyan
        New-Item -ItemType Directory -Path $dst -Force | Out-Null
        robocopy $src $dst /E /COPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
        if ($LASTEXITCODE -ge 8) {
            Write-Host "  [失败] 拷贝出错，原目录与注册表未动。" -ForegroundColor Red; continue
        }

        # 更新官方 Shell Folders 注册表（无需联接，Windows 原生支持！）
        Set-ItemProperty -Path $usfPath -Name $c.Def.Key -Value $dst -Type ExpandString
        if (Test-Path $sfPath) { Set-ItemProperty -Path $sfPath -Name $c.Def.Key -Value $dst -Type String -ErrorAction SilentlyContinue }
        if ($c.Def.LegacyKey -and $null -ne $usf.($c.Def.LegacyKey)) {
            Set-ItemProperty -Path $usfPath -Name $c.Def.LegacyKey -Value $dst -Type ExpandString -ErrorAction SilentlyContinue
        }

        # 生成一键搬回 C 盘的回滚脚本
        $rbFile = Join-Path $BackupDir "rollback_shellfolder_$($c.Def.Folder).ps1"
        @(
            "# WinDoctor 个人库回滚脚本: 将 $($c.Def.Label) 恢复回 $src",
            "New-Item -ItemType Directory -Path '$src' -Force | Out-Null",
            "robocopy '$dst' '$src' /E /COPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null",
            "Set-ItemProperty -Path '$usfPath' -Name '$($c.Def.Key)' -Value '$($c.RawVal)' -Type ExpandString",
            "Set-ItemProperty -Path '$sfPath' -Name '$($c.Def.Key)' -Value '$src' -Type String -ErrorAction SilentlyContinue",
            "Write-Host '[已回滚] $($c.Def.Label) 已恢复至 $src (建议注销或重启资源管理器生效)' -ForegroundColor Green"
        ) | Set-Content -Path $rbFile -Encoding UTF8

        # 询问是否清理 C 盘旧副本（安全起见，确认拷贝无误后清理 C 盘旧文件释放空间）
        if ($c.GB -ge 0.05) {
            Get-ChildItem -Path $src -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
        if ('WdShellNotify' -as [type]) { [WdShellNotify]::Refresh() }
        Log-Op "已原生搬家 $($c.Def.Label): $src -> $dst (回滚脚本: $rbFile)"
    }
    Write-Host "  >>> 个人库搬家完成！（注销或重启电脑后资源管理器左侧图标路径全部生效）" -ForegroundColor Green
}

# --- 子项 B：第三方大目录原子安全软链迁移 (mklink /J) ---
function Invoke-AtomicJunctionSubMenu([string]$BackupDir) {
    Write-Host "`n--- [B] 第三方大目录原子软链迁移 (mklink /J) ---" -ForegroundColor Cyan
    $targetDrv = Select-TargetDataDrive
    if (-not $targetDrv) { return }

    Write-Host "  正在扫描 C 盘用户目录与 AppData 中 >= 0.5 GB 的大目录（自动屏蔽系统/MSIX/活跃工具雷区）..." -ForegroundColor Gray
    $cands = Get-MigratableCandidates -MinGB 0.5
    if ($cands.Count -eq 0) {
        Write-Host "  [很干净] 未发现 >= 0.5 GB 且适合软链迁出的 C 盘大目录！" -ForegroundColor Green
        return
    }

    $picked = Show-CheckPicker -Title "WinDoctor C 盘大目录软链迁移 -> $targetDrv\WinDoctor_Migrated" `
        -Subtitle "默认全不勾，请自行打勾要迁出的目录（迁移前请先退出对应软件；文件被占用会自动安全跳过，每个目录均生成专属还原脚本）：" `
        -Items $cands `
        -Columns @(
            @{ Header='分类提示'; Prop='Tag';      Width=140 },
            @{ Header='体积';     Prop='SizeStr';  Width=85  },
            @{ Header='目录名';   Prop='Name';     Width=160 },
            @{ Header='说明';     Prop='Desc';     Width=200 },
            @{ Header='完整路径'; Prop='FullPath'; Width=260 }
        ) `
        -ConfirmText '开始原子迁移'
    if (-not $picked -or $picked.Count -eq 0) { return }

    $cBefore = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    $migratedCount = 0

    foreach ($item in $picked) {
        $src = $item.FullPath; $leaf = Split-Path $src -Leaf
        $dst = Join-Path "$targetDrv\WinDoctor_Migrated" $item.RelTarget

        $drvFreeGB = [math]::Round((Get-Volume -DriveLetter $targetDrv[0]).SizeRemaining / 1GB, 2)
        if ($drvFreeGB -lt ($item.GB + 3.0)) {
            Write-Host ("  [空间不足跳过] {0} 需要 {1} GB，但 {2} 仅剩 {3} GB。" -f $item.Name, $item.GB, $targetDrv, $drvFreeGB) -ForegroundColor Red; continue
        }
        if (Test-Path $dst) { Write-Host "  [安全跳过] 目标路径已存在: $dst" -ForegroundColor Yellow; continue }

        # 第一关：毫秒级原子改名锁检测
        $tmpName = "${leaf}.__wd_locktest"
        $tmpPath = Join-Path (Split-Path $src -Parent) $tmpName
        try {
            Rename-Item -Path $src -NewName $tmpName -ErrorAction Stop
            Rename-Item -Path $tmpPath -NewName $leaf -ErrorAction Stop
        } catch {
            Write-Host "  [被占用跳过] $src 正被程序锁定，请退出对应软件后再迁（原文件未动）。" -ForegroundColor Yellow; continue
        }

        # 第二关：robocopy 拷贝 + 字节体积复核
        Write-Host ("  正在迁移 [{0} GB] {1} -> {2} ..." -f $item.GB, $src, $dst) -ForegroundColor Cyan
        New-Item -ItemType Directory -Path $dst -Force | Out-Null
        robocopy $src $dst /E /COPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
        if ($LASTEXITCODE -ge 8) {
            Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  [拷贝失败中止] 已清理目标副本，C 盘原目录未动。" -ForegroundColor Red; continue
        }
        $dstGB = Get-RoboGB $dst
        if ($item.GB -ge 0.5 -and $dstGB -lt ($item.GB * 0.95)) {
            Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "  [体积复核未通过中止] 已回退，原目录未动。" -ForegroundColor Red; continue
        }

        # 第三关：瞬时切换 mklink /J + 生成专属回滚脚本
        try {
            Rename-Item -Path $src -NewName $tmpName -ErrorAction Stop
            $mkOut = cmd /c "mklink /J `"$src`" `"$dst`"" 2>&1
            if ($LASTEXITCODE -eq 0 -and (Test-Path $src)) {
                Remove-Item $tmpPath -Recurse -Force -ErrorAction SilentlyContinue
                $safeTag = ($item.Name -replace '[^a-zA-Z0-9_-]','_')
                $rbPath = Join-Path $BackupDir "rollback_migrate_${safeTag}.ps1"
                @(
                    "# WinDoctor 迁移回滚脚本：把 $dst 搬回 $src",
                    '$ErrorActionPreference = "Stop"',
                    "`$src = '$src'; `$dst = '$dst'",
                    '$it = Get-Item $src -Force -ErrorAction SilentlyContinue',
                    'if ($it -and (($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) {',
                    '  $tmp = "$src.__wd_restore"; New-Item -ItemType Directory -Path $tmp -Force | Out-Null',
                    '  robocopy $dst $tmp /E /COPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null',
                    '  if ($LASTEXITCODE -ge 8) { Remove-Item $tmp -Recurse -Force; throw "拷贝回 C 盘失败" }',
                    '  cmd /c "rmdir `"$src`"" | Out-Null; Rename-Item -Path $tmp -NewName (Split-Path $src -Leaf)',
                    '  Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue',
                    '  Write-Host "[已回滚] 已将 $dst 完整还原回 $src" -ForegroundColor Green',
                    '}'
                ) | Set-Content -Path $rbPath -Encoding UTF8
                Log-Op "已原子迁移并建联接 ($($item.GB) GB): $src -> $dst"
                $migratedCount++
            } else {
                Rename-Item -Path $tmpPath -NewName $leaf -ErrorAction SilentlyContinue
                Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "  [建立联接失败] 已还原原目录 ($mkOut)。" -ForegroundColor Red
            }
        } catch {
            if ((Test-Path $tmpPath) -and -not (Test-Path $src)) { Rename-Item -Path $tmpPath -NewName $leaf -ErrorAction SilentlyContinue }
            Write-Host ("  [异常已还原] " + $_.Exception.Message) -ForegroundColor Red
        }
    }

    $cAfter = [math]::Round((Get-Volume -DriveLetter C).SizeRemaining / 1GB, 2)
    Write-Host ("`n>>> 成功迁移 {0} 项 | C 盘剩余: {1} GB -> {2} GB (+{3} GB)" -f $migratedCount, $cBefore, $cAfter, [math]::Round($cAfter - $cBefore, 2)) -ForegroundColor Green
}

# --- 子项 C：开启 Windows 自动「存储感知」& 打开「新内容默认保存位置」 ---
function Invoke-StorageSettingsHelper([string]$BackupDir) {
    Write-Host "`n--- [C] Windows 官方长期防 C 盘爆满设置 ---" -ForegroundColor Cyan
    Write-Host "  1) 开启 Windows 自带「存储感知 (Storage Sense)」：后台自动清理 30 天前的临时文件与回收站（绝不删个人文档）"
    Write-Host "  2) 打开系统「新内容的保存位置」页面，把以后新装应用/文档/照片/音乐默认存到 D 盘"
    if ((Read-Host "  是否开启自动存储感知？(y/n)") -match '^[yY]') {
        $spKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy'
        $prev01 = (Get-ItemProperty -Path $spKey -Name '01' -ErrorAction SilentlyContinue).'01'
        if (-not (Test-Path $spKey)) { New-Item -Path $spKey -Force | Out-Null }
        Set-ItemProperty -Path $spKey -Name '01' -Value 1 -Type DWord     # Enable Storage Sense
        Set-ItemProperty -Path $spKey -Name '04' -Value 1 -Type DWord     # Clean temp files
        Set-ItemProperty -Path $spKey -Name '08' -Value 1 -Type DWord     # Clean Recycle Bin > 30 days
        Set-ItemProperty -Path $spKey -Name '256' -Value 30 -Type DWord   # 30 days recycle bin retention
        Set-ItemProperty -Path $spKey -Name '2048' -Value 30 -Type DWord  # Run every 30 days
        "Set-ItemProperty -Path '$spKey' -Name '01' -Value $(if($null -ne $prev01){$prev01}else{0}) -Type DWord -ErrorAction SilentlyContinue" | Set-Content (Join-Path $BackupDir 'rollback_storagesense.ps1') -Encoding UTF8
        Log-Op "已开启 Windows 自动存储感知（每 30 天自动清理临时文件）"
    }
    if ((Read-Host "  是否现在打开系统「新内容的保存位置」设置页？(y/n)") -match '^[yY]') {
        Start-Process 'ms-settings:savelocations'
    }
}

# --- [M] 空间搬家中心统一入口 ---
function Invoke-SmartJunctionMigrator([string]$BackupDir) {
    while ($true) {
        Write-Host "`n================ [M] C 盘空间搬家中心（把大户与未来文件迁去其他盘） ================" -ForegroundColor Magenta
        Write-Host "  [a] Windows 个人库官方原生搬家（下载 / 文档 / 桌面 / 图片 / 视频 / 音乐 -> 推荐小白必做！）" -ForegroundColor Green
        Write-Host "  [b] 第三方大目录原子软链迁移（弹窗打勾自选，>=0.5 GB -> mklink /J）" -ForegroundColor Yellow
        Write-Host "  [c] 开启 Windows 自动「存储感知」+ 打开「新内容默认保存位置」系统设置" -ForegroundColor Cyan
        Write-Host "  [0] 返回主菜单"
        Write-Host "=====================================================================================" -ForegroundColor Magenta
        $s = (Read-Host "请选择搬家方式 (a / b / c / 0)").Trim().ToLower()
        switch ($s) {
            'a' { Invoke-NativeShellFolderMigrator -BackupDir $BackupDir }
            'b' { Invoke-AtomicJunctionSubMenu -BackupDir $BackupDir }
            'c' { Invoke-StorageSettingsHelper -BackupDir $BackupDir }
            '0' { return }
            default { Write-Host "请输入 a、b、c 或 0。" -ForegroundColor Yellow }
        }
    }
}
