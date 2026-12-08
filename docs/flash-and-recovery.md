# SY108 刷机与恢复（2026-12-08 实操记录）

## 背景硬约束

- 设备 SY108-688（紫光展锐 UDX710），无电池、无 TTL、无 WiFi；管理与数据共一根 USB 线。
- 进 BootROM 只能靠 **U2S 短接**；写入靠 `spd_dump` + `fdl1/fdl2`。
- 刷完后系统只从 `192.168.9.1`（USB NCM 网卡 `br-usb` 桥）可达，SSH `root` / `admin`。
- USB 3.0 口**无 VBUS**，硬件限制；不要指望 3.0 口给外设供电。

## 分区与镜像对应

| 分区 | 内容 | 写入手段 |
| --- | --- | --- |
| `uboot` / `ubootbak` | 自编 U-Boot（USB Host 改造） | `spd_dump w uboot` |
| `recovery` | 精简 recovery（只提供 192.168.9.1 + SSH） | `spd_dump w recovery` |
| `misc` | 启动目标标志（`misc_ready.bin`） | `flash_deploy.py --lock-boot` |
| `ubipac`（原厂全量） | 原厂系统 + 用户数据 + recovery | `spd_dump w ubipac` |
| 系统卷 | `sysupgrade` 镜像（squashfs） | recovery 内 `flash_deploy.py --image` |

## 刷机流程

1. 断电（拔线），短接 U2S 并保持。
2. 数据线插机箱**后置** USB 口；出现进度条立即松短接。
3. 写启动链：

```
spd_dump.exe --wait 600 skip_confirm 1 exec_addr 0x3f28 \
  fdl fdl1 0x28007000 fdl fdl2 0x9efffe00 exec timeout 180000 \
  w recovery recovery.bin w uboot uboot.bin reset
```

必须看到 **2 个进度条**、无 `send_fail`；只出 1 个就别反复重启，直接用「应急_只回滚uboot」。

4. 等设备进 Recovery（`192.168.9.1` 通），写系统：

```
python flash_deploy.py --image "sysupgrade-集成插件.bin"
```

5. 结束自动锁定启动目标为 `openwrt`；断电重上电直接进系统。

## 恢复原厂

```
spd_dump.exe --wait 600 skip_confirm 1 exec_addr 0x3f28 \
  fdl fdl1 0x28007000 fdl fdl2 0x9efffe00 exec timeout 600000 \
  w uboot uboot.bin w ubootbak ubootbak.bin w ubipac ubipac.bin reset
```

`完整8分区恢复.bat` 再加 `splloader` / `sml` / `smlbak` / `trustos` / `trustosbak`；`ubipac.bin` 263 MB，写入耗时远长于刷机，中途断线只能重来。

## 坑位复现记录

- **`spd_dump` 只出 1 个进度条**：U2S 松早了 / 插了前面板 USB / 线材只能供电不通数据。回写 `uboot` 后可重试。
- **能进系统但断电重启回 Recovery**：`misc` 启动目标没锁 → `修复冷启动.bat`（`--lock-boot`）只写 `misc` + 标志，不动分区。
- **刷完进不了系统、`192.168.9.1` 不通**：recovery 本身没写进去，回第 3 步重写启动链。
- **overlay 满**：`/overlay` 46.8 MB，装满后 LuCI 保存配置会失败；装包前先 `df`。
