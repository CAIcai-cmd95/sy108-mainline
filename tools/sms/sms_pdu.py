#!/usr/bin/python3
# -*- coding: utf-8 -*-
# SY108 短信 PDU 解析：stdin 每行 "<idx> <PDU_HEX>"，stdout 每行
#   idx \t 发件人 \t 时间(YY-MM-DD HH:MM:SS) \t ref \t 总段 \t 段号 \t 正文
# 直接解 TP-DCS(UCS2 / GSM7)，自己剥 UDH，所以不会出现"6 字节 UDH 被当字符"的乱码。
import sys

GSM7 = (
    "@\u00a3$\u00a5\u00e8\u00e9\u00f9\u00c7\n\u00d8\u00f8\r\u00c5\u0394_\u03a6\u0393\u039b\u03a9\u03a0\u03a8\u03a3\u0398\u039e"   # 0x00-0x17
    "   "                                                                                                        # 0x18-0x1A 未分配
    "\x1b\u00c6\u00e6\u00df\u00c9"                                                                               # 0x1B ESC, 0x1C-0x1F
    " !\"#\u00a4%&'()*+,-./0123456789:;<=>?\u00a1"                                                               # 0x20-0x40
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ\u00c4\u00d6\u00d1\u00dc\u00a7"                                                   # 0x41-0x5F
    "\u00bfabcdefghijklmnopqrstuvwxyz\u00e4\u00f6\u00f1\u00fc\u00e0"                                             # 0x60-0x7F
)
GSM7_EXT = {
    0x0A: "\f", 0x14: "^", 0x28: "{", 0x29: "}", 0x2F: "\\",
    0x3C: "[", 0x3D: "~", 0x3E: "]", 0x40: "|", 0x65: "\u20ac",
}


def decode_gsm7(data: bytes, bit_offset: int = 0) -> str:
    # GSM 7bit 打包是"最低位在前"，先按 LSB 顺序铺成比特串再切 7 位
    bits = "".join("1" if (b >> k) & 1 else "0" for b in data for k in range(8))
    out, i, n = [], 0, max(0, (len(bits) - bit_offset) // 7)
    esc = False
    while i < n:
        chunk = bits[bit_offset + i * 7: bit_offset + (i + 1) * 7]
        v = sum((1 << k) for k, c in enumerate(chunk) if c == "1")
        i += 1
        if esc:
            out.append(GSM7_EXT.get(v, GSM7[v] if v < len(GSM7) else ""))
            esc = False
        elif v == 0x1B:
            esc = True
        else:
            out.append(GSM7[v] if v < len(GSM7) else "")
    return "".join(out)


def decode_addr(addr_len: int, toa: int, digits: bytes) -> str:
    if (toa & 0x70) == 0x50:  # alphanumeric（7bit 打包）
        return decode_gsm7(digits).rstrip("\x00 ")
    s = ""
    for x in digits:
        s += "%X%X" % (x & 0x0F, (x >> 4) & 0x0F)
    s = s[:addr_len].rstrip("F")
    if (toa & 0x70) == 0x10:
        s = "+" + s
    return s


def decode_scts(b: bytes) -> str:
    def pairs(x):
        return "%X%X" % (x & 0x0F, (x >> 4) & 0x0F)
    yy, mo, dd, hh, mi, ss = (pairs(b[0]), pairs(b[1]), pairs(b[2]),
                             pairs(b[3]), pairs(b[4]), pairs(b[5]))
    return f"{yy}-{mo}-{dd} {hh}:{mi}:{ss}"


def parse(idx: str, hexstr: str):
    b = bytes.fromhex(hexstr)
    p = b[0] + 1                      # 跳过 SMSC
    first = b[p]
    mti = first & 0x03
    if mti != 0:                      # 只处理 SMS-DELIVER（收到的）
        return None
    p += 1
    addr_len = b[p]; p += 1
    toa = b[p]
    nb = (addr_len + 1) // 2
    sender = decode_addr(addr_len, toa, b[p + 1:p + 1 + nb])
    p += 1 + nb
    pid = b[p]; p += 1
    dcs = b[p]; p += 1
    scts = decode_scts(b[p:p + 7]); p += 7
    udl = b[p]; p += 1
    ud = b[p:p + udl]

    ref, tot, seq = "-", "1", "1"
    body = ud
    if first & 0x40 and ud:           # UDHI：解析 UDH
        udhl = ud[0]
        ies = ud[1:1 + udhl]
        i = 0
        while i + 1 < len(ies):
            iei, iel = ies[i], ies[i + 1]
            val = ies[i + 2:i + 2 + iel]
            if iei == 0x00 and iel == 3:
                ref, tot, seq = val[0], val[1], val[2]
            elif iei == 0x08 and iel == 4:
                ref, tot, seq = int.from_bytes(val[0:2], "big"), val[2], val[3]
            i += 2 + iel
        body = ud[1 + udhl:]

    if dcs & 0x0C == 0x08:            # UCS2
        try:
            text = body.decode("utf-16-be", "replace")
        except Exception:
            text = ""
        text = text.replace("\x00", "")
    else:                             # GSM 7bit（有 UDH 时按 6 字节对齐）
        if first & 0x40:
            off = (1 + ud[0]) * 8
            text = decode_gsm7(body, off)
        else:
            text = decode_gsm7(body, 0)

    text = text.replace("\r\n", "\n").replace("\r", "\n")
    if not (dcs & 0x0C == 0x08):
        # GSM7 尾部填充（0x00 回显成 @、0x0D 回显成 Δ）一律裁掉
        text = text.rstrip("\x00@\u0394\n ")
    text = text.strip("\n")
    return idx, sender, scts, ("%02X" % ref if isinstance(ref, int) else ref), str(tot), str(seq), text


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        idx, pdu = parts[0], parts[1]
        try:
            r = parse(idx, pdu)
        except Exception:
            continue
        if r:
            print("\t".join(r))


if __name__ == "__main__":
    main()
