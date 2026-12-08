# 短信转发 v5：为什么改、改了什么

v4（`sms-fwd.sh` + `sms-merge.awk`）在真机上暴露出三个问题，都是同一个根源：**文本来自 `smsgw` 的解码，脚本只能事后修补**。

| 现象 | 根因 |
| --- | --- |
| 正文开头有 `Ԁ̢Ȃ` 这类字符 | 6 字节 UDH 被 `smsgw` 当 3 个 UCS2 字符写进正文；旧脚本靠匹配 `\324\200` 事后切，DCS 不是 UCS2 时切不准 |
| 收到半截，或带“仅收到 X/Y 段” | 分段陆续入 modem，`AT+CMGL` 瞬时只返回部分段；旧逻辑用“轮数”计超时，每次读到完整又会把计数清零，于是永等或推半截 |
| 下午的短信刚才又推一遍 | `DONE` 检查写成 `grep -F "^$grp$"`，`-F` 把 `^`/`$` 当字面，永远不命中；`SEEN` 的 key 又含时间戳，时间戳一抖动就当新短信 |

## v5 做法

1. **自己解 PDU**（`sms_pdu.py`）：按 TP-DCS 走 UCS2 或 GSM7，自己剥 UDH，截掉 GSM7 尾部填充。不再依赖 `smsgw` 的文本。
2. **组级幂等**（`sms-fwd.py`）：`DONE` 存 `发件人|ref|总段`，精确匹配（Python set），推过就永不再推；`SEEN` 存 `发件人|正文` 的 md5，与时间无关。
3. **墙钟超时**：不完整的分组把“首次见到时间”写进 `/etc/smsfwd.pend`，超过 `waitsec`（默认 600 秒）才带“仅收到 X/Y 段”发一次，发育完同样记 `DONE`。
4. **陈年库存不惊动**：`SCTS` 早于 1 小时的组直接标记 `DONE`，不再推送 —— 刷机后第一次跑不会把 modem 里的老短信全推一遍。
5. **JSON 转义交给 `json.dumps`**：正文里的引号、换行、反斜杠不会再破坏 webhook 请求体。

## 配置项变化

```
option waitpolls 30   # v4：轮数，已弃用
option waitsec   600  # v5：秒，缺段等多久
option keep      20   # modem 里保留多少条（SM 存储只有 50 格）
```

## 验证

```sh
DRYRUN=1 /usr/bin/sms-fwd.sh          # 每个组装一行，看 parts=x/y、done=True/False
logread | grep sms-fwd | tail -20      # forwarded / skip stale / push failed
```

真机验证（2026-12-08）：19 条库存、5 个分组，7/7 与 4/4 均一次拼齐；连续三轮跑零重复推送；3/4 残段按 `skip stale` 收尾，没有多发。
