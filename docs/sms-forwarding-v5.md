# 短信转发 v5：为什么改、改了什么

v4（`sms-fwd.sh` + `sms-merge.awk`）在真机上暴露出三个问题，都是同一个根源：**文本来自 `smsgw` 的解码，脚本只能事后修补**。

| 现象 | 根因 |
| --- | --- |
| 正文开头有 `Ԁ̢Ȃ` 这类字符 | 6 字节 UDH 被 `smsgw` 当 3 个 UCS2 字符写进正文；旧脚本靠匹配 `\324\200` 事后切，DCS 不是 UCS2 时切不准 |
| 收到半截 | 分段陆续入 modem，`AT+CMGL` 瞬时只返回部分段；旧逻辑用“轮数”计超时，每次读到完整又会把计数清零，于是永等或推半截 |
| 下午的短信刚才又推一遍 | `DONE` 检查写成 `grep -F "^$grp$"`，`-F` 把 `^`/`$` 当字面，永远不命中；`SEEN` 的 key 又含时间戳，时间戳一抖动就当新短信 |

## v5 做法

1. **自己解 PDU**（`sms_pdu.py`）：先发 `AT+CMGF=0` 强制 PDU 模式，再读 `AT+CMGL=0`（未读）与 `AT+CMGL=1`（已读）—— 只读已读会漏掉刚进来的短信；文本模式不强制则直接 `+CMS ERROR: 302` 一条也读不到。按 TP-DCS 走 UCS2 或 GSM7、自己剥 UDH、裁掉 GSM7 尾部填充。
2. **组级幂等**（`sms-fwd.py`）：`DONE` 存 `发件人|ref|总段`，精确匹配（Python set），推过就永不再推；无 ref 的单条短信按 `发件人|#正文哈希|1` 各自成组，避免同一发件人的多条普通短信互相覆盖。`SEEN` 存 `发件人|正文` 的 md5，与时间无关。
3. **缺段策略 = 静默丢弃**：不完整的分组把“首次见到时间”写进 `/etc/smsfwd.pend`，等满 `waitsec`（默认 600 秒）仍不齐，只记一条 `long sms dropped <grp> parts=x/y` 日志并标记 `DONE`，**不推残段**。
4. **陈年库存不惊动**：`SCTS` 早于 1 小时的组直接标记 `DONE`，刷机后第一次跑不会把 modem 里的老短信全推一遍。
5. **JSON 转义交给 `json.dumps`**：正文里的引号、换行、反斜杠不会再破坏 webhook 请求体。

## 配置

```
option waitsec 600   # 缺段等多久（秒），超时静默丢弃
option keep     20   # modem 里保留多少条（SM 存储只有 50 格）
option interval 10   # 轮询间隔（秒）
```

## 验证

```sh
DRYRUN=1 python3 /usr/bin/sms-fwd.py   # 每个组装一行：parts=x/y、done=True/False
logread | grep sms-fwd | tail -20       # forwarded / skip stale / long sms dropped
```

真机验证（2026-12-08）：19 条库存 5 组一次拼齐（7/7、4/4、4/4）；连续多轮零重复推送；真缺段的 3/4 按策略收尾；新到的 4 段长短信 13 秒内拼成 4/4 只推一次，正文完整、无乱码。
