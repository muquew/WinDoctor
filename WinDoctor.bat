@echo off
chcp 65001 >nul
title WinDoctor - Windows Diagnostic, Safe Optimizer & C: Drive Migrator
echo ====================================================================
echo   WinDoctor - Starting read-only diagnostic (no changes until confirmed)
echo ====================================================================
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0WinDoctor.ps1"
echo.
pause
