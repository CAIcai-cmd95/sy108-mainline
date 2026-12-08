# 短信转发（sms-fwd）部署说明

三个文件对应设备上的路径：

| 仓库文件 | 设备路径 | 权限 |
|---|---|---|
| `sms-fwd.sh` | `/usr/bin/sms-fwd.sh` | 755 |
| `sms-merge.awk` | `/usr/bin/sms-merge.awk` | 644 |
| `sms-fwd.init` | `/etc/init.d/sms-fwd` | 755 |

依赖：`/usr/bin/sms-at`（flock 串行化）、`/usr/bin/smsgw`（AT 收发）、`/usr/bin/curl`。

## 配置（uci `smsfwd`）

```
uci set smsfwd.main.enabled=1
uci set smsfwd.main.dev=/dev/wwan0at0
uci set smsfwd.main.hook=<机器人 webhook>
 uci set smsfwd.main.keep=40
u ci set smsfwd.main.interval=10
uci set smsfwd.main.waitpolls=30
uci commit smsfwd
```

`hook` 与任何密钥都不入仓库，只在设备 `uci` 里。

## 安装/更新

```sh
cp -f sms-fwd.sh /usr/bin/sms-fwd.sh && chmod 755 /usr/bin/sms-fwd.sh
cp -f sms-merge.awk /usr/bin/sms-merge.awk && chmod 644 /usr/bin/sms-merge.awk
cp -f sms-fwd.init /etc/init.d/sms-fwd && chmod 755 /etc/init.d/sms-fwd
/etc/init.d/sms-fwd restart
```

## 自检

```sh
DRYRUN=1 sh /usr/bin/sms-fwd.sh          # 只打印分组，不推送不删除
logread | grep sms-fwd | tail -20
/usr/bin/sms-at /dev/wwan0at0 list       # 看 modem 库存（keep 条以内都留着）
```

正常输出形如：`GROUP ref=XX from=<sender> at=<ts> parts=7/7 idx=2,3,4,5,6,7,8, done=1`。
