@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set PYTHONUTF8=1
title SY108 刷机环境自检
cd /d "%~dp0"
python check_env.py
echo.
pause
