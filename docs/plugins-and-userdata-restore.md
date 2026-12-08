# 插件与用户数据恢复（不携带密钥的做法）

场景：刷完机后，把自编插件、DDNSTO、短信转发恢复成可用状态，但**仓库/发布物里不能出现用户的 webhook、token、router_id、手机号**。

## 一、插件（跟随固件）

| 组件 | 位置 | 备注 |
| --- | --- | --- |
| `luci-theme-mwrt` | 目标包 | 主题必须装齐，否则 `cbi.js` 挂掉、所有视图只剩外壳 |
| `luci-app-udx-home` / `luci-app-udx` | 目标包 | 数据看板 / 短信页 |
| `luci-app-sy108-system` | 目标包 | 系统页 |
| `udx-cellular` / `udx-device` / `udx-pmsys` / `udx-runtime` / `udx-usb` / `udx-cpnv` / `udx-upgrade` | 目标包 | 业务后端 |
| `udx-speedtest` | 目标包（可选） | `udx-wan-probe` |
| `sy108-usbhost` | `package/sy108-usbhost` | USB Host 改造相关内核/脚本 |
| `mihomo` | 目标包 | 代理内核 |
| `ddnstod` + ucode 控制器/模板 | `files/` overlay | Go 静态二进制 10.3 MB，不进 git |
| `sms-fwd.sh` / `sms-merge.awk` / init | `files/` overlay（`tools/sms`） | 见 `docs/sms-forwarding-long-message.md` |

## 二、用户数据（现场恢复，不入库）

1. 把备份里的 `overlay.tar.gz` 解到设备 `/`：

```
cd / && tar xzf /tmp/overlay.tar.gz && chmod 755 /usr/bin/*.sh /usr/sbin/ddnstod
/etc/init.d/rpcd restart
```

2. 关键点：设备原有 `/etc/config/{ddnsto,smsfwd}` 可能是**空配置**，真正的值在备份里。解包即完成“恢复数据”。动之前先备份空配置：

```
cp /etc/config/ddnsto /etc/config/ddnsto.bak-empty
cp /etc/config/smsfwd /etc/config/smsfwd.bak-empty
```

3. 验证：

```
netstat -an | grep 18333        # ddnstod 本地 API
logread | grep -i ddnsto | tail
ubus call service list | grep -E 'ddnsto|sms-fwd'
DRYRUN=1 sh /usr/bin/sms-fwd.sh  # 短信干跑：不真发，只打印命中
```

DDNSTO 正常时能看到到 `125.39.21.43:4445` 的 ESTABLISHED，日志有 `registered tunnel=kooldns.cn:4445`；备用 `tunnel.tocmcc.cn` 经常 DNS 失败，不影响主链路。

## 三、红线

- 发布物/仓库里的 `files/etc/config/{ddnsto,smsfwd}` 必须是空模板：`enabled 0`、`hook ""`、`router_id ""`、`token ""`。
- 脚本一律从 `uci` 读参数，不内置任何号码或 URL。
- 文档只写占位符（`<sender>` / `<ts>`），不写真实号码。
