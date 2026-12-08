@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONIOENCODING=utf-8
set PYTHONUTF8=1
setlocal enabledelayedexpansion
title SY108 一键刷机（uboot + recovery + 集成插件系统）
cd /d "%~dp0"

echo ==========================================================
echo   SY108 一键刷机
echo   1) 写启动链：recovery + uboot
echo   2) 进 Recovery 写系统镜像（已集成 短信转发 + DDNSTO）
echo   3) 锁定冷启动目标，断电重启直接进系统
echo ==========================================================
echo.

echo [1/5] 检查 Python 与 paramiko
echo ----------------------------------------------------------
where python >nul 2>&1
if errorlevel 1 (
    echo   [缺少 Python] 先装 Python 3，安装时勾选 Add python.exe to PATH
    echo   下载：https://www.python.org/downloads/
    pause & exit /b 1
)
for /f "delims=" %%V in ('python -c "import sys;print(sys.version.split()[0])"') do set "PYV=%%V"
echo   python 版本：!PYV!
python -c "import paramiko" >nul 2>&1
if errorlevel 1 (
    echo   本机没有 paramiko，自动安装中（10~30 秒）……
    python -m pip install -i https://mirrors.huaweicloud.com/repository/pypi/simple paramiko
    python -c "import paramiko" >nul 2>&1
    if errorlevel 1 (
        echo   [缺少 paramiko] 自动装失败，手动执行：python -m pip install paramiko
        pause & exit /b 1
    )
)
echo   paramiko 就绪
echo.

echo [2/5] 检查文件与哈希
echo ----------------------------------------------------------
set "MISS="
for %%F in (spd_dump.exe Channel9.dll fdl1 fdl2 custom_exec_no_verify_3f28.bin uboot.bin recovery.bin) do (
    if not exist "%%F" ( echo   [缺少] %%F & set "MISS=1" )
)
for %%F in (flash_deploy.py misc_ready.bin) do (
    if not exist "%%F" ( echo   [缺少] %%F & set "MISS=1" )
)
if not exist "sysupgrade-集成插件.bin" ( echo   [缺少] sysupgrade-集成插件.bin & set "MISS=1" )
if defined MISS (
    echo.
    echo   目录不完整，从完整包补齐后再跑。
    pause & exit /b 1
)
if exist "check_env.py" (
    python check_env.py --hash-only
) else (
    echo   启动链 7 个 + 部署 2 个 + 系统镜像，齐了（哈希未校验）
)
echo.

echo [3/5] 物理动作，顺序错了 BootROM 不认
echo ----------------------------------------------------------
echo   1) 拔数据线，设备彻底断电
echo   2) 短接 U2S 触点并保持
echo   3) 数据线插机箱【后置】USB 口，别用前面板/扩展坞
echo   4) 出现进度条立刻松开短接，之后不要再碰
echo.
echo 已断电、已短接：按任意键开始写启动链……
pause >nul

echo.
echo [4/5] 写启动链：recovery + uboot
echo ----------------------------------------------------------
spd_dump.exe --wait 600 skip_confirm 1 exec_addr 0x3f28 fdl fdl1 0x28007000 fdl fdl2 0x9efffe00 exec timeout 180000 w recovery recovery.bin w uboot uboot.bin reset
if errorlevel 1 (
    echo.
    echo   [警告] spd_dump 返回非 0。要 2 个进度条、无 send_fail。
    echo   只出 1 个进度条就别反复重启：用「一键恢复原厂」回写 uboot。
    echo   这里继续试连 Recovery，连不上就停在第 5 步。
)
echo.

echo [5/5] 写系统镜像（设备此时应在 Recovery 192.168.9.1）
echo ----------------------------------------------------------
python flash_deploy.py --image "sysupgrade-集成插件.bin"
set "RC=%ERRORLEVEL%"
echo.
if "!RC!"=="0" (
    echo ==========================================================
    echo   全部完成。浏览器 http://192.168.9.1
    echo   菜单：服务 -^> 短信转发 / DDNSTO 远程访问
    echo   断电重上电应直接进系统，启动目标已锁 openwrt
    echo ==========================================================
) else (
    echo [失败] 部署段返回 !RC!，看上面日志定位。
    echo   常见：设备还没到 192.168.9.1。等 30 秒后单独重跑：
    echo        python flash_deploy.py --image "sysupgrade-集成插件.bin"
    echo   若报镜像尺寸/哈希不符：确认镜像没被换过，别用 --skip-hash 硬刷。
)
echo.
pause
exit /b 0
