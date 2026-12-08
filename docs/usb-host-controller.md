# UDX710 第二 USB 控制器（Host）启用说明

## DTB 改动（三处，最小集）

| 节点 | 改动 |
|---|---|
| `ssphy0@634d0000` | `status = "disabled"` → `"okay"` |
| `usb3@21400000`（dwc3 wrapper） | `status` → `"okay"` |
| `usb@21400000`（dwc3 child） | `status` → `"okay"`，并加 `dr_mode = "host"` |

`usb3@29100000` / `usb@29100000`（NCM 管理口）**不动**，保持 `dr_mode="peripheral"`。

不需要改内核代码：`pamu3_capable` 只由 `sprd,pamu3-offload` 置位，该属性只存在于 `usb@29100000`，
所以 `21400000` 启用为 host 时不会撞上 `dwc3_core_probe()` 里的 PAMU3 拦截（`-EOPNOTSUPP`）。

## 真机实测

```
xhci-hcd xhci-hcd.10.auto: irq 26, io mem 0x21400000
xhci-hcd.10.auto: Host supports USB 3.0 SuperSpeed
```

- 根总线：`usb1` 480 Mbps、`usb2` 5000 Mbps
- gadget 侧：`/sys/class/udc/29100000.usb` 仍在，NCM 426 Mbps
- 空置稳定性：`uncm0` 抖动 30 秒增量为 0
- 外设验证：经转接板接鼠标可用（数据通路成立）

## 供电结论

整机没有 5 V USB 电源开关：

- 唯一相关 regulator 是 `vddusb33`（3.3 V PHY 电，两颗 PHY 共享，`num_users=2`）；
- `/sys/kernel/debug/gpio` 里只有 `gpio-0 (vbus) in hi`，是**输入**，仅感知 VBUS；
- DTB 里两个控制器都没有 `vbus-supply`，也没有 VBUS enable GPIO。

结果：3.0 口插上任何设备都不枚举，且会让整机掉电重启（外设从硬连的主板 5 V 轨取电）。
**正确用法是接自供电 hub**，VBUS 由 hub 提供，板子只走 D+/D-。

## 已知坑：在 recovery 里 reboot 会永远回到 recovery

`boot_select()` 里：

```c
if(state==UDX_UPGRADE_TRIAL) return mode==2&&stage==0xb65a ? OPENWRT : RECOVERY;
if(state!=UDX_UPGRADE_READY) return RECOVERY;
if(mode==0) return watchdog_pending||(attempt&&stage!=0xbe5a&&stage!=0xb65a) ? RECOVERY : OPENWRT;
```

看门狗复位会留下 "尝试失败" 标记，下一次启动选 recovery；而放在 recovery 里用 `reboot`，
`mode` 不是 2，依旧返回 RECOVERY。**必须彻底断电 10 秒以上再上电**（本机无电池，RTC 标记随之丢失）。

## 构建

```sh
# 1) 生成 host DTB（WSL 内，dtc 反编译原厂 DTB → 改节点 → 重编译）
#    见 scripts/make-dtb-usb2host.sh
# 2) 打包 capsule
python tools/image/capsule.py --image Image --dtb dtb-usb2host.dtb --target openwrt --output boot-usb2host.bin
# 3) 写入 boot 卷
ubiupdatevol /dev/ubi0_8 /tmp/b.bin
```
