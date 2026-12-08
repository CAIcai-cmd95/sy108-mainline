@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set PYTHONUTF8=1
setlocal enabledelayedexpansion
title SY108 只写系统（设备已在 Recovery）
cd /d "%~dp0"

echo ==========================================================
echo   设备已停在 Recovery 192.168.9.1，用这个
echo   只写系统镜像，不动 uboot / recovery
echo ==========================================================
echo.

where python >nul 2>&1
if errorlevel 1 ( echo [缺少 Python] 先装 Python 3 & pause & exit /b 1 )
python -c "import paramiko" >nul 2>&1
if errorlevel 1 (
    echo 本机没有 paramiko，自动安装中……
    python -m pip install -i https://mirrors.huaweicloud.com/repository/pypi/simple paramiko
    python -c "import paramiko" >nul 2>&1
    if errorlevel 1 ( echo [缺少 paramiko] 手动执行：python -m pip install paramiko & pause & exit /b 1 )
)
echo paramiko 就绪

set "MISS="
for %%F in (flash_deploy.py misc_ready.bin) do (
    if not exist "%%F" ( echo [缺少] %%F & set "MISS=1" )
)
if not exist "sysupgrade-集成插件.bin" ( echo [缺少] sysupgrade-集成插件.bin & set "MISS=1" )
if defined MISS ( echo 目录不完整 & pause & exit /b 1 )

if exist "check_env.py" python check_env.py --hash-only

echo.
echo 按任意键开始写入……
pause >nul
python flash_deploy.py --image "sysupgrade-集成插件.bin"
echo.
if "%ERRORLEVEL%"=="0" (
    echo 完成：http://192.168.9.1  服务 -^> 短信转发 / DDNSTO 远程访问
) else (
    echo [失败] 返回 %ERRORLEVEL%，看上面日志；设备没在 192.168.9.1 等 30 秒重跑
)
pause
exit /b 0
