# 短信转发：长短信被拆段 + 正文怪字符

## 症状

1. 一条多段长短信被推成多条，且顺序/内容错乱。
2. 每条正文开头固定出现 `Ԁ̢Ȃ` 一类乱码。
3. 个别时候收到“仅收到 X/Y 段”的半截推送。

## 根因

**乱码**：固件原脚本走 `AT+CMGL` 文本模式，而 `smsgw` 没有跳过 UDH。长短信 PDU 里的 6 字节 UDH（`05 00 03 <ref> <tot> <seq>`）被 modem 解成 3 个 UCS2 字符塞进正文最前面，首字符固定 U+0500，所以每段都带同样的怪前缀。

**拆段**：原脚本一行一条直接推，没有按 UDH 归组拼接。

**半截重复**：`udx-cellulard` 也在轮询同一个 AT 口，两边抢读时 `AT+CMGL` 会瞬时只返回部分段；脚本若按“读到什么推什么”就会先推一段。

**首开机误吞**：init 的 `start_service` 每次启动都无条件 `seed`，把停机期间收到的短信全部标成已读，之后永不推送。

## 修复

- `sms-merge.awk`：先 `AT+CMGL=4` 取 PDU，扫 UDH 的 `050003`、按 `发件人|ref` 归组、按 seq 顺序拼接，输出“已收/总段数”。正文前 6 字节按 `\324\200`（U+0500 的 UTF-8 编码）判定后剥离，乱码消失。
- `sms-fwd.sh`：只推“段齐”的组；未齐时按 `waitpolls`（默认 30 轮 ≈5 分钟）等待，超时才发“仅收到 X/Y 段”，不发无标记的半截。
- 去重：`/etc/smsfwd.seen` 存正文 md5；`/etc/smsfwd.done` 存 `发件人|ref|总段数`，完整推过的组即使后续只读到残段也不再发。
- 保留：推过的短信不再立刻从 modem 删除，只保留最近 `keep`（默认 40）条，删除按序号降序，LuCI 短信页仍可查看。
- init：`seed` 改为只在 `seen` 不存在时执行一次。

## 验证（真机）

多段长短信实测：

```
DRYRUN: GROUP ref=02 from=<sender> at=<ts> parts=7/7 idx=2,3,4,5,6,7,8
        正文从首句到末句连贯，无 `\324\200` 前缀
logread: sms-fwd: forwarded from=<sender> at=<ts> parts=7/7
         sms-fwd: forwarded ... parts=4/4        # 每条只推一次
```

企业微信返回 `{"errcode":0,"errmsg":"ok"}`。

## 已知边界（非本修复范围）

- 设备**主动发**短信会报 `+CMS ERROR: 313`：默认把 MO 短信写 SIM 存储，这张卡写不进去。把存储切到模块（`AT+CPMS="ME"`）后同一内容可发出（`+CMGS: 1 / OK`）。LuCI 的 `udx.cellular sms_send` 目前仍走 SIM 存储，页面发送大概率同样报 313，未改。
- 真缺段（发送侧丢段）无法补，只能按 `waitpolls` 超时后带“仅收到 X/Y 段”发出。
- `Celld` 与 cellulard 共用 AT 口，瞬时残段仍会出现，靠 `done` 标记兜住，不产生重复推送。
