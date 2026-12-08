#!/bin/bash
# 给 mwrt 主题的 header.ut 补一段 String.prototype.format 兜底。
#
# 背景见 docs/luci-views-blank-and-format-fallback.md：
# cbi.js 若未执行（例如浏览器缓存了被截断的副本），luci.js 的 require() 会抛
#   TypeError: "%s/%s.js%s".format is not a function
# 于是所有「视图型」页面只剩外壳。
#
# 用法：
#   bash tools/patch-mwrt-format-fallback.sh                       # 默认改构建树里的主题
#   bash tools/patch-mwrt-format-fallback.sh /path/to/header.ut    # 改指定文件（设备 overlay 也行）
# 幂等：已经打过补丁的文件会直接跳过。
set -e

DEFAULT=/opt/owrt/packages/luci-theme-mwrt/root/usr/share/ucode/luci/template/themes/mwrt/header.ut
TARGET=${1:-$DEFAULT}

if [ ! -f "$TARGET" ]; then
  echo "找不到 header.ut: $TARGET" >&2
  exit 1
fi

python3 - "$TARGET" <<'PY'
import sys

h = sys.argv[1]
src = open(h, encoding="utf8").read()

marker = "String.format fallback"
if marker in src:
    print("already patched: %s" % h)
    sys.exit(0)

poly = """
<script>/* String.format fallback：cbi.js 若未载入（缓存截断等），luci.js 的 require() 会因缺少
   String.prototype.format 抛 TypeError，所有视图页只剩外壳。幂等兜底。 */
if (typeof String.prototype.format !== 'function') {
  String.prototype.format = function() {
    var args = arguments, i = 0;
    return this.replace(/%%|%([sdifuxcb])/g, function(m, t) {
      if (m === '%%') return '%';
      var v = args[i++];
      if (t === 'd' || t === 'i') return String(Math.floor(+v || 0));
      if (t === 'f') return String(+v || 0);
      if (t === 'x') return (Math.floor(+v || 0)).toString(16);
      return String(v == null ? '' : v);
    });
  };
}
</script>
"""

if "</head>" in src:
    src = src.replace("</head>", poly + "</head>", 1)
else:
    src += poly

open(h, "w", encoding="utf8").write(src)
print("patched: %s" % h)
PY

grep -c "String.format fallback" "$TARGET"
