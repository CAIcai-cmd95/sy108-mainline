# LuCI 视图页只剩外壳：String.prototype.format 缺失

## 现象

- 「数据看板」（`admin/udx/overview`）以及首页等**视图型**页面：侧栏、标题、卡片边框都正常，但内容区只有标签没有值，或者整块空白。
- 浏览器控制台（或设备侧探针）报：

```
Uncaught TypeError: "%s/%s.js%s".format is not a function
  at ClassConstructor.require (luci-static/resources/luci.js:161)
  at .../cgi-bin/luci/admin/udx/overview:65
```

- 同时 `ubus call udx.cellular status` 等后端数据完全正常，页面 HTML、主题 CSS、view JS 全是 200。

## 根因

`luci.js` 的 `require()` 用 `'%s/%s.js%s'.format(...)` 拼类文件 URL，而 `String.prototype.format`
由 `cbi.js`（`/www/luci-static/resources/cbi.js`，`String.prototype.format=function()`）提供。

如果这次 `cbi.js` 没能执行（典型情况：设备重启/断网期间脚本下载被中断，浏览器缓存里留下**截断副本**，
表现为整段脚本解析失败），`String.prototype.format` 就不存在；随后 `luci.js` 初始化第一个
`require('ui')` 就抛 `TypeError`，视图内容整体不渲染——但页面外壳是服务端渲染的，所以看起来
「主题起了、内容没起来」。

这不是数据问题、不是 ACL 问题，也不是主题资源缺失问题。

## 证据（设备侧探针，写 `/tmp/luci-page-dbg.log`）

探针挂在主题 header 上，捕获 `window.onerror` / `unhandledrejection` 并回报页面 4 秒后的 DOM 统计：

```
{"t":"err","m":"Uncaught TypeError: \"%s/%s.js%s\".format is not a function","s":".../luci.js:161:18"}
{"t":"load","p":"/cgi-bin/luci/admin/udx/overview","kv":0,"vals":0}
```

强刷（Ctrl+F5）之后同一条链路：

```
{"t":"fmt","had":"function","now":"function"}
{"t":"load","p":"/cgi-bin/luci/admin/udx/overview","kv":30,"filled":10,
 "view":"信号强度 一般 运营商 中国联通 网络模式 5G NR SIM SIM1 · 已就绪 卡状态 已就绪 APN pslck IMEI 865902060085710 IMSI 4600182010…"}
```

即：数据链路自始至终是通的，缺的只是浏览器侧那个原型方法。

## 处理

1. **现场**：`Ctrl+F5` 强制刷新（或清掉 `192.168.9.1` 的站点缓存），必要时退出重新登录。
2. **代码兜底**：在 mwrt 主题 `header.ut` 的 `</head>` 前插入幂等 polyfill，见
   `tools/patch-mwrt-format-fallback.sh`。它排在 `cbi.js` 之后、`luci.js` 之前执行，
   即使 `cbi.js` 这次没跑起来，`luci.js` 的 `require()` 也不会再崩。

   落点：
   - 设备 overlay：`/usr/share/ucode/luci/template/themes/mwrt/header.ut`
   - 构建树：`/opt/owrt/packages/luci-theme-mwrt/root/usr/share/ucode/luci/template/themes/mwrt/header.ut`

## 备注

- polyfill 只覆盖 `%s/%d/%i/%f/%x/%%`，即 `luci.js` 与 `cbi` 实际用到的几种格式符。
- mwrt 主题本体不在本仓库（由工厂 rootfs 提取后装回），这里只跟踪补丁脚本与结论，
  换 rootfs 或重刷后重新执行一次脚本即可。
- 同一根因会影响所有视图型页面：首页、数据看板、网络面板、代理、短信、硬件。
