# SY108 一键刷机 / 一键恢复（已验证）

本目录是**脚本部分**，可直接从仓库取用。二进制依赖（`spd_dump.exe`、`Channel9.dll`、`fdl1`、`fdl2`、`custom_exec_no_verify_3f28.bin`、`uboot.bin`、`recovery.bin`、`misc_ready.bin`，以及恢复包里的 `ubipac.bin` 263 MB）体积过大，不进 git，随发布包 / Release 资产分发，哈希见包内 `SHA256SUMS.txt`。

## 刷机（全新或救砖）

1. 目录内备齐：`spd_dump.exe`、`Channel9.dll`、`fdl1`、`fdl2`、`custom_exec_no_verify_3f28.bin`、`uboot.bin`、`recovery.bin`、`misc_ready.bin`、`flash_deploy.py`、`check_env.py`、`sysupgrade-集成插件.bin`。
2. 双击 `检查环境.bat`：校验 Python / paramiko / 文件 / 哈希。
3. 双击 `一键刷机.bat`，按提示做物理动作：**拔线彻底断电 → 短接 U2S 并保持 → 数据线插机箱后置 USB → 出现进度条立即松短接**。
4. 脚本先 `spd_dump` 写 `recovery` + `uboot`（要出现 **2 个**进度条、无 `send_fail`），再从 `192.168.9.1`：22 走 SSH 写系统镜像。
5. 结束应自动锁定启动目标 `openwrt`，断电重上电直接进系统；浏览器 `http://192.168.9.1`（`root` / `admin`）。

## 只写系统（已在 Recovery）

`只写系统_已在Recovery.bat`：不动 `uboot` / `recovery`，只写 `sysupgrade-集成插件.bin`。

## 冷启动掉回 Recovery

`修复冷启动.bat` → `flash_deploy.py --lock-boot`，只写 `misc(ready)` + 启动目标。

## 恢复原厂

`一键恢复原厂\` 目录（GBK 编码的 `.bat`，Windows 下双击即可）：

- `一键恢复原厂.bat`：写 `uboot` + `ubootbak` + `ubipac`（原厂系统/用户数据/recovery 全量 263 MB）。
- `完整8分区恢复.bat`：额外写 `splloader` / `sml` / `smlbak` / `trustos` / `trustosbak`。
- `应急_只回滚uboot.bat`：刷机只出 1 个进度条时的应急回滚。
- `校验文件哈希.bat`：只校验不写盘。

恢复流程同样是 U2S 短接进 BootROM，`spd_dump --wait 600 ... timeout 600000`，耗时比刷机长。

## 边界

- USB 3.0 口无 VBUS，是硬件限制，不要指望外设从 3.0 口取电。
- 设备无 TTL、无电池，频繁断电对 eMMC 不友好，别反复试刷。
- 镜像/哈希不匹配时不要加 `--skip-hash` 硬刷。
