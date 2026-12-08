#!/bin/sh
# 把构建树里“真正在用的自编源码”打成一个可对外分发的包。
# 为什么不直接逐文件推：packages/ 里含 png / woff2 / ico 等二进制资源（图片主题 1.2 MB +
# luci-app-udx-home 2.4 MB），GitHub 的文件推送工具只能传文本，逐文件搬会丢保真且远超体积预算。
# 所以：源码打包成 tarball，作为 Release 资产上传。
#
#   sh tools/build/export-sources.sh /opt/owrt out
set -e

TOPDIR="${1:-/opt/owrt}"
OUT="${2:-${TMPDIR:-/tmp}}"
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

PKGS="luci-app-sy108-system luci-app-udx luci-app-udx-home luci-theme-aurora \
luci-theme-mwrt luci-theme-outline mihomo sy108-image sy108-usbhost udx-cellular \
udx-cpnv udx-device udx-pmsys udx-runtime udx-speedtest udx-upgrade udx-usb"

STAGE=$(mktemp -d)
mkdir -p "$STAGE/packages" "$STAGE/files"

for p in $PKGS; do
    if [ -d "$TOPDIR/packages/$p" ]; then
        cp -a "$TOPDIR/packages/$p" "$STAGE/packages/"
    else
        echo "跳过不存在的包：$p" >&2
    fi
done

[ -d "$TOPDIR/package/sy108-usbhost" ] && cp -a "$TOPDIR/package/sy108-usbhost" "$STAGE/package-sy108-usbhost"

# files/ 只带模板，不带任何真实密钥
for f in usr/bin/sms-fwd.sh usr/bin/sms-merge.awk etc/init.d/sms-fwd etc/init.d/ddnsto \
         etc/config/smsfwd etc/config/ddnsto usr/share/ucode/luci/controller/ddnsto.uc \
         usr/share/ucode/luci/template/ddnsto; do
    mkdir -p "$STAGE/files/$(dirname "$f")"
    cp "$TOPDIR/files/$f" "$STAGE/files/$f" 2>/dev/null || echo "缺 $f" >&2
done

# 硬保险：模板里的密钥字段必须为空
sed -i -E "s/(option[[:space:]]+(router_id|token|hook)[[:space:]]+).*/\1\"\"/" \
    "$STAGE/files/etc/config/ddnsto" "$STAGE/files/etc/config/smsfwd" 2>/dev/null || true

tar czf "$OUT/sy108-sources-$(date +%Y%m%d).tar.gz" -C "$STAGE" .
rm -rf "$STAGE"

ls -l "$OUT"/sy108-sources-*.tar.gz
sha256sum "$OUT"/sy108-sources-*.tar.gz
