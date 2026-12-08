# 2026-12-08 短信转发 v5 修复与固件重打

## 真机上又揪出三个隐蔽问题

v5 上机后做端到端验证（设备给自己发一条新短信），发现三个只有在“真实新消息”下才暴露的缺陷，已一并修掉：

1. **文本模式会挂死**：如果 AT 口被置为 `AT+CMGF=1`，`AT+CMGL` 回 `+CMS ERROR: 302`，`collect()` 拿到空响应——所有短信静默丢失。现在 `collect()` 每次先发 `AT+CMGF=0` 强制 PDU 模式。
2. **新短信在未读态读不到**：modem 里刚到的短信状态是 0（REC UNREAD），旧代码只读 `AT+CMGL=1`（已读），新短信要等别的程序标记已读后才看得见。现在同时读 `AT+CMGL=0` 和 `AT+CMGL=1`。
3. **同发件人的多条普通短信互相覆盖**：单条短信没有 UDH、没有 ref，旧归组键 `(sender, "-", 1)` 会把同一发件人的多条普通短信塞进同一组，`parts.setdefault(1,…)` 只留第一条正文，后面的一律看不见。现在无 ref 的短信按 `发件人|#正文哈希|1` 各自成组。

## 验证结果（设备 SY108-688）

- 20:28:28 一条新入库短信：`forwarded +8613072879561|#ad87e8e8|1 parts=1/1`，日志只有这一条。
- 之后连续多轮（间隔 10s）零重推，`/etc/smsfwd.done` 不再增长。
- 16:39–16:50 的旧库存全部 `done=True` / `skip stale`，不再被回推。

## 固件重打（2026-12-08 20:39）

构建树 `/opt/owrt/files` 已换为 v5（`usr/bin/sms-fwd.py`、`sms_pdu.py`、包装 `sms-fwd.sh`，删除 `sms-merge.awk`），`etc/config/smsfwd` 模板为 `keep 20` / `interval 10` / `waitsec 600`。

| 产物 | 大小 | sha256 |
| --- | --- | --- |
| sysupgrade 整镜像 | 27,187,450 B | `a1538e4db65150b8d7999804cd65396afb6e19b2ce44f32a8c1a38791af24b45` |
| rootfs squashfs | 19,268,286 B | `01894e132614ec927757aa6d663488141df5c4d596b677cef7504261efcfeb72` |
| `sy108-flash-kit-20261208.zip` | 38,650,460 B | `95bb1c288ff2c6c2f711873d30f017a653e50a7c68d24bf22625b44181e2a013` |

`sy108-factory-restore-20261208.zip` 和 `sy108-sources-20261208.tar.gz` 未变动（原厂镜像与源码与短信逻辑无关）。

刷机包里 `一键刷机\sysupgrade-集成插件.bin` 与 `SHA256SUMS.txt` 已同步为新镜像与新哈希。
