# SY108 固件构建（WSL1）

构建在 WSL1 发行版 `sy108build`，树在 `/opt/owrt`。用 WSL1 是为了让 `mke2fs` / `unsquashfs` 这类依赖 `mount` 的步骤在无 systemd 的环境里也能跑通。

## 一、环境前提

```
wsl -d sy108build
cd /opt/owrt
# 关键：PATH 必须是纯 Linux 路径，否则 find -execdir 一旦遇到 /mnt/c/Users/... 就报错
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
```

## 二、必须选中的包

```
CONFIG_PACKAGE_luci-theme-mwrt=y
CONFIG_PACKAGE_luci-app-udx-home=y
CONFIG_PACKAGE_luci-app-udx=y
CONFIG_PACKAGE_udx-speedtest=y      # 可选：数据看板的测速探针
```

注意 `speedtestcpp` / `speedtest-go` / `speedtest-netppf` 在 `aarch64_cortex-a55` 下编译不过，**不要勾**；测速靠自编 `udx-wan-probe`。

## 三、注入自定义 overlay

仓库里的短信转发脚本不进 `packages/`，而是拷进构建树的 `files/`（OpenWrt 的 rootfs overlay）：

```
sh tools/build/apply-sms-overlay.sh /opt/owrt .
```

装完应该是：

```
files/usr/bin/sms-fwd.sh      755   // 长短信合并 + UDH 剥离
files/usr/bin/sms-merge.awk   644
files/etc/init.d/sms-fwd      755
files/etc/config/smsfwd       644   // enabled 0、hook ""，不携带任何个人数据
```

DDNSTO（`ddnstod` 10.3 MB Go 静态二进制 + ucode 控制器/模板）同样走 `files/`，分发时 `router_id` / `token` 留空。

## 四、构建

```
sh tools/build/build-firmware.sh      # 等价于下面两行
cd /opt/owrt && make -j4 2>&1 | tee build-final.log | tail -5
```

耗时：首次全量约 60~70 分钟（`make` 会先跑 `package/cleanup`，随后包全部重编）；只改 `files/` 后仍然会重走一遍包构建，不要指望秒出图。

## 五、产物与校验

```
/opt/owrt/bin/targets/sprd/udx710/
  openwrt-sprd-udx710-sy108-squashfs-sysupgrade.bin   // 刷机用的整镜像
  openwrt-sprd-udx710-sy108-squashfs-rootfs.squashfs  // 只含 rootfs
  openwrt-sprd-udx710-sy108-kernel.bin
  openwrt-sprd-udx710-rootfs.cpio.gz
  openwrt-sprd-udx710-sy108.manifest
  sha256sums
```

校验镜像里到底进没进去：

```
unsquashfs -l  ...-rootfs.squashfs | grep -E 'sms-(fwd|merge)|config/(smsfwd|ddnsto)'
unsquashfs -cat ...-rootfs.squashfs usr/bin/sms-merge.awk | sha256sum   # 应与 files/ 下同一个值
```

## 六、装机

镜像改名为 `sysupgrade-集成插件.bin` 放进刷机包目录，走 `tools/flash/一键刷机.bat`（设备在 Recovery 时用 `只写系统_已在Recovery.bat`）。