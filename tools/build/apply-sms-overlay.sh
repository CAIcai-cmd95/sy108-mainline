#!/bin/sh
# 把 tools/sms 下的短信转发脚本装进 OpenWrt 构建树的 files/ 自定义 overlay，
# 这样 make 出来的固件自带修复后的 sms-fwd（长短信合并 + 去乱码）。
#
# 用法：在构建树根目录执行
#   sh <repo>/tools/build/apply-sms-overlay.sh /opt/owrt <repo>
set -e

TOPDIR="${1:-/opt/owrt}"
REPO="${2:-$(cd "$(dirname "$0")/../.." && pwd)}"

SRC="$REPO/tools/sms"
DST="$TOPDIR/files"

[ -f "$SRC/sms-fwd.sh" ] || { echo "缺少 $SRC/sms-fwd.sh"; exit 1; }
[ -f "$SRC/sms-merge.awk" ] || { echo "缺少 $SRC/sms-merge.awk"; exit 1; }
[ -f "$SRC/sms-fwd.init" ] || { echo "缺少 $SRC/sms-fwd.init"; exit 1; }

mkdir -p "$DST/usr/bin" "$DST/etc/init.d" "$DST/etc/config"

cp -f "$SRC/sms-fwd.sh"    "$DST/usr/bin/sms-fwd.sh"
cp -f "$SRC/sms-merge.awk" "$DST/usr/bin/sms-merge.awk"
cp -f "$SRC/sms-fwd.init"  "$DST/etc/init.d/sms-fwd"
chmod 755 "$DST/usr/bin/sms-fwd.sh" "$DST/etc/init.d/sms-fwd"
chmod 644 "$DST/usr/bin/sms-merge.awk"

# 默认关闭并留空 hook：固件里不带任何个人 webhook / token
if [ ! -f "$DST/etc/config/smsfwd" ]; then
    cat > "$DST/etc/config/smsfwd" <<'EOF'
config main
	option enabled 0
	option dev /dev/wwan0at0
	option hook ""
	option keep 40
	option interval 10
	option waitpolls 30
EOF
fi

echo "已装入 $DST："
find "$DST" -type f \\( -name 'sms-fwd*' -o -name 'sms-merge.awk' -o -name 'smsfwd' \\) | sed 's/^/  /'
