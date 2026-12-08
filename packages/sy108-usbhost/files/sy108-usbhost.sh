#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# sy108-usbhost —— UDX710 双控制器 USB 架构的状态与 host 侧网络配置
#
# 架构（实测确认，勿按单口 OTG 思路理解）：
#   29100000.usb  + ssphy@634e0000  → 一直保持 peripheral，跑 NCM（管理口 192.168.9.1）
#   21400000.usb  + ssphy0@634d0000 → 由 DTB 置为 dr_mode="host"，提供 USB 根集线器
#
# 因此本包不做「角色切换」：
#   - host 能力在 DTB 里静态使能，空置时无任何副作用（实测 30 秒抖动增量 = 0）；
#   - dwc3 驱动设了 suppress_bind_attrs，sysfs 里没有 bind/unbind，
#     运行期无法真正下线控制器，要「关闭」只能换成不启用 host 的 boot 镜像；
#   - 3.0 口没有 VBUS 输出（全机只有 3.3V vddusb33，gpio vbus 是输入），
#     外设必须自供电（带电源的 hub），否则插上会拉崩整机。
#
# 用法：
#   sy108-usbhost status   打印 host/device 两侧的完整状态
#   sy108-usbhost apply    按 uci 配置执行（init 启动时调用）：仅在 host 可用且 enabled=1 时
#                          拉起 host 侧网卡接口
#   sy108-usbhost revert   撤销本包对 host 侧网卡做的配置（不影响 NCM）

TAG=sy108-usbhost
HOST_DEV=21400000.usb
GADGET_DEV=29100000.usb

log() { logger -t "$TAG" "$*" 2>/dev/null; echo "$*"; }

getcfg() {
	local v
	v=$(uci -q get "sy108usbhost.main.$1" 2>/dev/null)
	[ -z "$v" ] && v="$2"
	echo "$v"
}

udc_list() { ls /sys/class/udc 2>/dev/null; }

host_bound() {
	[ -e "/sys/bus/platform/devices/$HOST_DEV/driver" ]
}

host_hubs() { ls -d /sys/bus/usb/devices/usb? 2>/dev/null; }

# 只列真正的外设：USB 设备目录下必须有 idVendor
attached_devices() {
	local d n
	for d in /sys/bus/usb/devices/*; do
		n=$(basename "$d")
		case "$n" in usb?|*-0:*) continue ;; esac
		[ -f "$d/idVendor" ] || continue
		echo "  $n  $(cat "$d/idVendor"):$(cat "$d/idProduct")  $(cat "$d/speed" 2>/dev/null)Mbps  $(cat "$d/product" 2>/dev/null)"
	done
}

host_iface_up() {
	local ifc
	ifc=$(getcfg usb_if usb0)
	[ -z "$ifc" ] && return 0
	[ -d "/sys/class/net/$ifc" ] || return 1

	if ifup "$ifc" >/dev/null 2>&1; then
		log "ifup $ifc 成功"
		return 0
	fi
	ip link set "$ifc" up 2>/dev/null
	( sleep 0.2; udhcpc -i "$ifc" -t 5 -T 3 -b >/dev/null 2>&1 & )
	log "已直接拉起 $ifc 并触发 DHCP"
}

apply() {
	local enabled timeout i

	# 无论开关如何，先确认 gadget 侧没被破坏：没有 udc 说明 NCM 链路已断
	if [ -z "$(udc_list)" ]; then
		log "警告：/sys/class/udc 为空，NCM gadget 未就绪（本脚本不负责修复）"
	fi

	enabled=$(getcfg enabled 0)
	if [ "$enabled" != "1" ]; then
		log "enabled=0：host 侧保持不配置（控制器本身由 DTB 使能，空置无副作用）"
		return 0
	fi

	if ! host_bound; then
		log "当前 boot 的 DTB 未启用 $HOST_DEV —— 需刷入 host 版 boot 镜像后才能用"
		return 1
	fi

	log "host 控制器已在位：$(host_hubs | tr '\n' ' ')"

	timeout=$(getcfg timeout 15)
	i=0
	while [ "$i" -lt "$timeout" ]; do
		[ -n "$(attached_devices)" ] && break
		i=$((i + 1))
		sleep 1
	done

	if [ -z "$(attached_devices)" ]; then
		log "host 总线上暂无外设（该口无 VBUS 输出，需自供电 hub）"
	fi

	host_iface_up || log "host 侧网卡未出现（未接 USB 网卡时正常）"
}

revert() {
	local ifc
	ifc=$(getcfg usb_if usb0)
	if [ -n "$ifc" ] && [ -d "/sys/class/net/$ifc" ]; then
		ifdown "$ifc" >/dev/null 2>&1
		ip link set "$ifc" down 2>/dev/null
		log "已下线 $ifc"
	fi
	log "控制器层面无法运行期下线（dwc3 无 bind/unbind 属性），NCM 不受影响"
}

status() {
	echo "== sy108-usbhost 状态 =="
	echo "enabled          : $(getcfg enabled 0)"
	echo "usb_if           : $(getcfg usb_if usb0)"
	echo ""
	echo "-- 设备侧（NCM 管理链路）--"
	echo "udc              : $(udc_list | tr '\n' ' ')"
	echo "gadget 控制器    : $GADGET_DEV driver=$(basename "$(readlink -f "/sys/bus/platform/devices/$GADGET_DEV/driver" 2>/dev/null)" 2>/dev/null)"
	for n in uncm0; do
		[ -e "/sys/class/net/$n" ] || continue
		local sp
		sp=$(cat "/sys/class/net/$n/speed" 2>/dev/null)
		case "$sp" in
			''|*[!0-9]*) sp="n/a" ;;
			*) sp="${sp}Mbps" ;;
		esac
		echo "$n              : carrier=$(cat /sys/class/net/$n/carrier 2>/dev/null) speed=$sp"
	done
	echo ""
	echo "-- Host 侧 --"
	if host_bound; then
		echo "控制器           : $HOST_DEV 已绑定（driver=dwc3）"
		echo "根集线器         : $(host_hubs | tr '\n' ' ')"
		local s
		for h in $(host_hubs); do
			s=$(cat "/sys/bus/usb/devices/$(basename "$h")/speed" 2>/dev/null)
			echo "  $(basename "$h") 就是 $(cat "/sys/bus/usb/devices/$(basename "$h")/busnum" 2>/dev/null) 号总线，speed=${s}Mbps"
		done
		echo "外设             :"
		local devs
		devs=$(attached_devices)
		[ -n "$devs" ] && echo "$devs" || echo "  （无）"
	else
		echo "控制器           : $HOST_DEV 未绑定 —— 当前 boot 不支持 host"
	fi
	echo ""
	echo "-- 供电事实 --"
	if [ -e /sys/kernel/debug/gpio ]; then
		grep -i "vbus" /sys/kernel/debug/gpio 2>/dev/null | sed 's/^/  /'
	fi
	echo "  vddusb33        : $(cat /sys/class/regulator/regulator.*/name 2>/dev/null | grep -c vddusb33) 处注册（3.3V PHY 电，非 VBUS）"
	echo "  结论：3.0 口无 5V 输出能力，外设必须自供电"
	echo ""
	echo "最近日志         :"
	logread 2>/dev/null | grep "$TAG" | tail -5
}

case "$1" in
	apply)  apply ;;
	revert) revert ;;
	status) status ;;
	*)
		echo "用法: $0 {status|apply|revert}"
		exit 1
		;;
esac
