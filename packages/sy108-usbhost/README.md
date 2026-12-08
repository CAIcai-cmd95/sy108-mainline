# SY108 USB Host（`sy108-usbhost`）

UDX710 有两套**互相独立**的 USB 控制器，本包管理第二套（host）的状态与外设。

| 控制器 | PHY | 角色 | 用途 |
|---|---|---|---|
| `usb3@29100000` / `usb@29100000` | `ssphy@634e0000` | peripheral（固定） | `udx-usb` 的 CDC-NCM 管理口 `uncm0` |
| `usb3@21400000` / `usb@21400000` | `ssphy0@634d0000` | host（DTB 使能） | 板上 3.0 口，根总线 480 / 5000 Mbps |

host 与 NCM **可以共存**：空置时 30 秒内 `br-usb: port 1(uncm0) entered disabled` 增量为 0。

## 硬件限制（真机验证）

1. **3.0 口无 VBUS 输出**。全机只有 3.3 V 的 `vddusb33`；`gpio-0 "vbus"` 是输入脚；DTB 里没有 `vbus-supply`。
   直接插外设会把整机拉崩重启（正反插都一样）——必须接**自供电的 USB hub**。
2. **控制器无法运行期下线**。dwc3 驱动设了 `suppress_bind_attrs = true`，sysfs 里没有 `bind`/`unbind`。
   要彻底关闭 host，只能刷不启用 `21400000` 的 boot 镜像。

## 组件

- `/etc/config/sy108usbhost`：`enabled`（默认 0）、`usb_if`（默认 `usb0`）、`timeout`、`prefer_usb`。
- `/etc/init.d/sy108usbhost`：`START=95`，非 procd，启动时调 `apply`。
- `/usr/sbin/sy108-usbhost`：`status` / `apply` / `revert`。
- LuCI：`系统 → USB Host`，只读展示状态 + 拉起 host 网卡。

## 用法

```sh
sy108-usbhost status      # 控制器、根总线、外设 VID:PID/速率、VBUS 事实
sy108-usbhost apply       # 仅在 host 控制器已绑定且 enabled=1 时拉起 usb_if
sy108-usbhost revert      # 下线 usb_if，不触碰 NCM
```

## 依赖的 DTB 改动

`ssphy0@634d0000`、`usb3@21400000`、`usb@21400000` 置 `okay`，`usb@21400000` 加 `dr_mode = "host"`；
`29100000` 那一路保持 `peripheral` 不动。详见仓库 `docs/usb-host-controller.md`。
