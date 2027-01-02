<#
.SYNOPSIS
    WinDoctor 自动化质量检验脚本（本地 & GitHub Actions CI 共用）
.DESCRIPTION
    1. 校验全部 .ps1 文件是否为 UTF-8 with BOM（防止中文 Windows PowerShell 5.1 解析乱码/报错）
    2. 使用 PSParser 校验全部 .ps1 脚本 0 语法错误
    3. 以纯只读模式 (-AuditOnly) 实跑 WinDoctor.ps1，校验退出码为 0 且成功生成 HTML 报告与 baseline.json
    4. 自动清理测试生成的临时 WinDoctor_Backups 目录
#>
$ErrorActionPreference = 'Stop'
$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$RepoRoot = Split-Path -Parent $PSScriptRoot
$PsFiles = @(
    (Join-Path $RepoRoot 'WinDoctor.ps1'),
    (Join-Path $RepoRoot 'src\WinDoctor_Actions.ps1'),
    (Join-Path $RepoRoot 'src\WinDoctor_Migrate.ps1'),
    (Join-Path $RepoRoot 'src\WinDoctor_Drivers.ps1')
)

Write-Host "=== [1/3] UTF-8 BOM & PowerShell 5.1 语法检验 ===" -ForegroundColor Cyan
foreach ($f in $PsFiles) {
    if (-not (Test-Path $f)) { throw "Missing required file: $f" }
    $bytes = [System.IO.File]::ReadAllBytes($f)
    if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
        throw "UTF-8 BOM missing in $f (required for Windows PowerShell 5.1)"
    }
    $text = [System.IO.File]::ReadAllText($f, [System.Text.UTF8Encoding]::new($true))
    $errs = $null
    [System.Management.Automation.PSParser]::Tokenize($text, [ref]$errs) | Out-Null
    if ($errs.Count -gt 0) {
        $errs | ForEach-Object { Write-Error "Syntax error in $f line $($_.Token.StartLine): $($_.Message)" }
        throw "Syntax errors found in $f"
    }
    Write-Host ("  [PASS] {0} (UTF-8 BOM OK, 0 syntax errors)" -f (Split-Path $f -Leaf)) -ForegroundColor Green
}

Write-Host "`n=== [2/3] -Version & 只读体检冒烟测试 (-AuditOnly) ===" -ForegroundColor Cyan
$main = Join-Path $RepoRoot 'WinDoctor.ps1'
$ver = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $main -Version) -join ''
if ($ver -notmatch '^WinDoctor v\d+\.\d+\.\d+$') { throw "Unexpected -Version output: '$ver'" }
Write-Host "  [PASS] -Version => $ver" -ForegroundColor Green
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $main -AuditOnly
if ($LASTEXITCODE -ne 0) { throw "WinDoctor.ps1 -AuditOnly exited with code $LASTEXITCODE" }

Write-Host "`n=== [3/3] 报告产物核验与临时目录清理 ===" -ForegroundColor Cyan
$bakRoot = Join-Path $RepoRoot 'WinDoctor_Backups'
$html = Get-ChildItem $bakRoot -Recurse -Filter '*.html' -ErrorAction SilentlyContinue | Select-Object -First 1
$base = Get-ChildItem $bakRoot -Recurse -Filter 'baseline.json' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $html -or $html.Length -lt 1000) { throw "HTML report was not generated properly." }
if (-not $base) { throw "baseline.json was not generated." }
Write-Host ("  [PASS] HTML report generated ({0} KB) & baseline.json OK" -f [math]::Round($html.Length/1KB, 1)) -ForegroundColor Green

Remove-Item $bakRoot -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`nALL SMOKE TESTS PASSED!" -ForegroundColor Green
