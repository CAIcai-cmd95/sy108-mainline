#!/bin/sh
# v5：PDU 自解析 + 组级幂等，实现见同目录 sms-fwd.py
# 安装：cp sms-fwd.sh /usr/bin/sms-fwd.sh; cp sms-fwd.py sms_pdu.py /usr/bin/
exec python3 /usr/bin/sms-fwd.py "$@"
