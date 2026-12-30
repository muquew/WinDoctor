## 变更说明
- 

## 安全与规范自检清单
- [ ] 未触碰 Windows Defender / Windows Update / 防火墙开关
- [ ] 未删除用户个人文件、聊天记录或浏览器 Cookie/密码
- [ ] 新增修改项均已附带快照备份与 `rollback_*.ps1` 一键回滚脚本
- [ ] 所有 `.ps1` 文件已保存为 UTF-8 with BOM 且通过 `.\tests\Invoke-SmokeTest.ps1`
