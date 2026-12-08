#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""SY108 短信转发（v5）：PDU 自解析 + 组级幂等 + 墙钟超时。

用法：
  sms-fwd.py           正常跑一轮
  sms-fwd.py seed      把当前 modem 里的短信全部标记已读（不推送）
  DRYRUN=1 sms-fwd.py  干跑，只打印将推送的分组

要点：
  * 文本由自己解 PDU（UCS2 / GSM7），自己剥 UDH，所以不会把 6 字节 UDH 当字符。
  * DONE 用 发件人|ref|总段 精确匹配，同一组推过就不再推 —— 解决"下午的消息刚才还在推"。
  * SEEN 用 发件人|正文 md5，与时间戳无关，避免时间戳抖动造成重复。
  * 不完整的分组按墙钟时间等（默认 600 秒），超时才带"仅收到 X/Y 段"发一次，之后同样记 DONE。
"""
import hashlib
import json
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sms_pdu import parse  # noqa: E402

SEEN = "/etc/smsfwd.seen"
DONE = "/etc/smsfwd.done"
PEND = "/etc/smsfwd.pend"


def uci(key, default=""):
    try:
        out = subprocess.run(["uci", "-q", "get", key], capture_output=True, text=True).stdout.strip()
        return out or default
    except Exception:
        return default


def log(msg):
    subprocess.run(["logger", "-t", "sms-fwd", msg])


def read_lines(path):
    try:
        with open(path) as f:
            return [l.strip() for l in f if l.strip()]
    except FileNotFoundError:
        return []


def write_lines(path, lines):
    with open(path, "w") as f:
        f.write("\n".join(lines) + ("\n" if lines else ""))


def collect(dev):
    raw = subprocess.run(["/usr/bin/sms-at", dev, "raw", "AT+CMGL=1"],
                         capture_output=True, text=True, timeout=60).stdout
    idx, out = None, []
    for line in raw.replace("\r", "").split("\n"):
        if line.startswith("+CMGL:"):
            idx = line.split(":")[1].split(",")[0].strip()
        elif idx and len(line) >= 30 and all(c in "0123456789abcdefABCDEF" for c in line):
            out.append((idx, line))
            idx = None
    recs = []
    for i, pdu in out:
        try:
            r = parse(i, pdu)
        except Exception:
            continue
        if r:
            recs.append(r)
    return recs


def group(recs):
    gs = {}
    for idx, sender, scts, ref, tot, seq, text in recs:
        try:
            tot_i, seq_i = int(tot), int(seq)
        except ValueError:
            tot_i, seq_i = 1, 1
        key = (sender, ref, tot_i)
        g = gs.setdefault(key, {"scts": scts, "parts": {}, "idxs": [], "tot": tot_i})
        g["parts"].setdefault(seq_i, text)
        g["idxs"].append(idx)
        if scts < g["scts"]:
            g["scts"] = scts
    out = []
    for (sender, ref, tot_i), g in gs.items():
        text = "".join(g["parts"][s] for s in sorted(g["parts"]))
        out.append((f"{sender}|{ref}|{tot_i}", sender, ref, tot_i, len(g["parts"]),
                    g["scts"], ",".join(sorted(g["idxs"], key=lambda x: int(x) if x.isdigit() else 0)), text))
    return out


def push(hook, sender, scts, text):
    body = json.dumps({"msgtype": "text", "text": {
        "content": "【短信】%s\n时间：%s\n内容：%s" % (sender, scts, text)}}, ensure_ascii=False)
    try:
        r = subprocess.run(["/usr/bin/curl", "-s", "--max-time", "12",
                            "-H", "Content-Type: application/json", "-d", body, hook],
                           capture_output=True, text=True, timeout=20)
        return '"errcode":0' in r.stdout, r.stdout[:160]
    except Exception as e:
        return False, str(e)


def prune(dev, recs, keep):
    if len(recs) <= keep:
        return
    over = sorted(recs, key=lambda r: int(r[0]))[:len(recs) - keep]
    for r in over:
        subprocess.run(["/usr/bin/sms-at", dev, "del", r[0]],
                       capture_output=True, timeout=20)


def scts_epoch(scts):
    """'26-12-08 16:39:23' -> epoch 秒"""
    try:
        return time.mktime(time.strptime("20" + scts, "%Y-%m-%d %H:%M:%S"))
    except Exception:
        return 0


def main():
    dev = uci("smsfwd.main.dev", "/dev/wwan0at0")
    hook = uci("smsfwd.main.hook")
    enabled = uci("smsfwd.main.enabled", "1")
    keep = int(uci("smsfwd.main.keep", "20") or 20)
    waitsec = int(uci("smsfwd.main.waitsec", "600") or 600)
    dry = os.environ.get("DRYRUN") == "1"
    seed = len(sys.argv) > 1 and sys.argv[1] == "seed"

    if enabled == "0":
        return

    if not os.path.exists(dev):
        return

    recs = collect(dev)
    if not recs:
        return
    groups = group(recs)
    seen = set(read_lines(SEEN))
    done = set(read_lines(DONE))
    pend = dict(l.split()[:2] for l in read_lines(PEND) if len(l.split()) >= 2)
    now = int(time.time())

    for grp, sender, ref, tot, cnt, scts, idxs, text in groups:
        ckey = hashlib.md5((sender + "\x00" + text).encode()).hexdigest()

        if seed:
            seen.add(ckey)
            done.add(grp)
            continue

        if dry:
            print(f"GROUP {grp} parts={cnt}/{tot} at={scts} done={grp in done} seen={ckey in seen}")
            print("  " + text[:400].replace("\n", " / "))
            continue

        if grp in done:
            continue
        if ckey in seen:
            done.add(grp)
            continue

        # 陈年库存（超过 1 小时）只收尾不推送：以前推过的不重复，残缺的也不再惊动你
        if now - scts_epoch(scts) > 3600:
            log(f"skip stale {grp} parts={cnt}/{tot} at={scts}")
            seen.add(ckey)
            done.add(grp)
            continue

        if cnt < tot:
            first = pend.get(grp)
            if first is None:
                pend[grp] = str(now)
                log(f"long sms waiting {cnt}/{tot} {grp}")
                continue
            if now - int(first) < waitsec:
                log(f"long sms waiting {cnt}/{tot} {grp} ({now - int(first)}s/{waitsec}s)")
                continue
            log(f"long sms timeout {cnt}/{tot} {grp}, forwarding partial")
            ok, resp = push(hook, sender, scts, text + f"（长短信仅收到 {cnt}/{tot} 段）")
            if ok:
                seen.add(ckey)
                done.add(grp)
                pend.pop(grp, None)
            else:
                log(f"push failed {grp} resp={resp}")
            continue

        ok, resp = push(hook, sender, scts, text)
        if ok:
            seen.add(ckey)
            done.add(grp)
            pend.pop(grp, None)
            log(f"forwarded {grp} parts={cnt}/{tot}")
        else:
            log(f"push failed {grp} resp={resp}")

    if not dry:
        write_lines(SEEN, sorted(seen)[-500:])
        write_lines(DONE, sorted(done)[-500:])
        write_lines(PEND, [f"{v} {k}" for k, v in pend.items()])
        prune(dev, recs, keep)


if __name__ == "__main__":
    main()
