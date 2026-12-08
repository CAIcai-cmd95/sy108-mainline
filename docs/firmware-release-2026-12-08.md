# 固件发布 2026-12-08

## 本次交付物

| 产物 | 体积 | sha256 |
| --- | --- | --- |
| `sysupgrade-集成插件.bin` | 27,177,210 B | `86e4d65171fb5ee121d91b0158a0365f42f71bf907773dbda205f76cd9dc8b91` |
| rootfs squashfs | 19,266,510 B | `a3348818456fbaeedf1f251645fce2d9ba95c56258d6e351a47f1bf147d89dcc` |
| kernel | 7,905,792 B | `0ac52d48fc0318f5b87004ac7a1bcd71aaea0932d9c9c76da530b3d654749f38` |
| `sy108-flash-kit-20261208.zip` | 36.8 MB | 刷机套件 |
| `sy108-factory-restore-20261208.zip` | 82.0 MB | 原厂全量恢复（含 `ubipac.bin` 251 MB） |

## 镜像里到底改了什么（相对上一版手改 rootfs 的包）

1. **不再是手改 squashfs**，走正常 `make` 构建：kernel / rootfs / sysupgrade 三者同源，`udx-image-check` 能直接过。
2. 短信转发进 `files/` overlay：`sms-fwd.sh`(v4) + `sms-merge.awk` + `init`（seed 只在首次）。长短信按 UDH `050003<ref><tot><seq>` 拼段、剥 6 字节前缀、`/etc/smsfwd.done` 去重、`keep 40` 保留。
3. DDNSTO 进镜像：`ddnstod`(10,291,464 B) + `ddnsto.uc` + `index.ut` + acl，`/etc/config/ddnsto` 为**空模板**。
4. `luci-theme-mwrt` / `luci-app-udx-home` / `luci-app-udx` / `udx-speedtest` 均在包内，避免再出现“cbi.js 挂掉、所有视图只剩外壳”。

验证方式（可复现）：

```
unsquashfs -l  ...-rootfs.squashfs | grep -E 'ddnsto|sms-(fwd|merge)|config/(smsfwd|ddnsto)'
unsquashfs -cat ...-rootfs.squashfs etc/config/ddnsto      # router_id / token 必须为空
unsquashfs -cat ...-rootfs.squashfs usr/bin/sms-merge.awk | sha256sum
```

## 二进制为什么不进 git

仓库的写入口只能提交文本（无 release 创建 / 资产上传能力，本机也没有可用 git 凭据），因此：

- 固件镜像（27 MB）、原厂恢复包（251 MB）、`spd_dump`/`fdl` 工具链、`ddnstod` 二进制 → 走 **Release 资产**。
- 自编源码（`packages/` 里含 png/woff2 等二进制资源）→ 用 `tools/build/export-sources.sh` 打 tarball，同样走 Release。
- 进 git 的是：短信脚本、刷机/恢复脚本、构建与刷机文档、空接口模板。

## 刷完必做

填 `smsfwd.hook`、`ddnsto.token` / `router_id`（见 `docs/plugins-and-userdata-restore.md`），否则两个服务都不会工作。
