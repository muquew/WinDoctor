# Contributing to WinDoctor

欢迎提交 Issue 和 Pull Request！提交代码前请务必遵守以下工程规范与安全底线：

## 绝对安全红线（不可违反）
1. **严禁**添加任何关闭 Windows Defender、Windows Update 或系统防火墙的功能。
2. **严禁**删除用户个人文件、微信/QQ 聊天记录、浏览器 Cookie、密码或登录态。
3. **严禁**将 `AppData\Roaming`、`Local\Microsoft`、`Local\Packages`、`Local\Google`、`Local\Programs` 加入软链迁移白名单（会触发 MSIX/Desktop AppX `0x80070057` 报错）。
4. **任何修改系统状态的新增操作**必须先留存备份快照，并在 `$BackupDir` 下生成对应的 `rollback_*.ps1` 一键回滚脚本；涉及网络设置必须经过 20 秒断网自动回滚校验。

## 编码与兼容性规范
- 目标运行时：**Windows PowerShell 5.1**（系统自带，零外部模块依赖）并兼容 PowerShell 7+。
- 所有含中文的 `.ps1` 文件**必须保存为 UTF-8 with BOM (`EF BB BF`)** 且使用 CRLF 行尾。
- 提交 PR 前请运行本地自动化测试确保全绿：
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Invoke-SmokeTest.ps1
  ```
