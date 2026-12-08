@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set PYTHONUTF8=1
title SY108 修复冷启动（断电重启不再回 Recovery）
cd /d "%~dp0"

echo ==========================================================
echo   能进系统、但断电重启掉回 Recovery 时跑这个
echo   只写 misc(ready) + 启动目标(openwrt)，不动任何分区镜像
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
if not exist "flash_deploy.py" ( echo [缺少] flash_deploy.py & pause & exit /b 1 )
if not exist "misc_ready.bin" ( echo [缺少] misc_ready.bin & pause & exit /b 1 )

echo 需要设备已在系统里、192.168.9.1 能 SSH。
pause >nul
python flash_deploy.py --lock-boot
echo.
echo 之后拔线断电、再上电，应直接进系统。
pause
exit /b 0
