#!/bin/sh
# SY108 (SPRD UDX710) 固件构建脚本：在 WSL1 发行版 sy108build 里跑。
# 前置：/opt/owrt 已经是打好补丁的 OpenWrt 树（见 docs/devicetree.md / usb-host-controller.md）。
#
#   wsl -d sy108build -e bash -lc 'sh /opt/sy108-mainline/tools/build/build-firmware.sh'
set -e

TOPDIR="${TOPDIR:-/opt/owrt}"
REPO="${REPO:-$(cd "$(dirname "$0")/../.." && pwd)}"
JOBS="${JOBS:-4}"

# WSL 里 PATH 若含 Windows 路径（/mnt/c/Users/...），find -execdir 会报错，必须先归一到纯 Linux PATH
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

cd "$TOPDIR"

# 1) 把仓库里的短信转发脚本注入 files/ overlay（幂等）
if [ -x "$REPO/tools/build/apply-sms-overlay.sh" ]; then
    sh "$REPO/tools/build/apply-sms-overlay.sh" "$TOPDIR" "$REPO"
fi

# 2) 目标包必须开在 .config 里
grep -q '^CONFIG_PACKAGE_luci-theme-mwrt=y' .config || echo "警告：luci-theme-mwrt 未选中"
grep -q '^CONFIG_PACKAGE_luci-app-udx-home=y' .config || echo "警告：luci-app-udx-home 未选中"

# 3) 构建
make -j"$JOBS" 2>&1 | tee build-final.log | tail -5

# 4) 产物
OUT="$TOPDIR/bin/targets/sprd/udx710"
ls -l --time-style=+%F' '%H:%M "$OUT"/*.bin "$OUT"/*.squashfs "$OUT"/sha256sums
cat "$OUT/sha256sums"
