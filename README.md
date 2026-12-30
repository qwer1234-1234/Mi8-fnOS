# 小米 8 (dipper) 飞牛 fnOS V1.0.0

小米 8 标准版（代号 **dipper**）的飞牛 fnOS 一键刷机包。系统卷基于 fnOS 1.2.1011 完成隐私清理后重新打包，适配内核 `7.1.0-rc1-sdm845 #8`（Linux 7.1.13，2026-12-21 22:06 构建）。

> 仅适用于 **小米 8 标准版 dipper**，不适用于小米 8 屏幕指纹版、透明探索版或其它机型。
> 刷机有风险，请先备份重要数据，并确保已解锁 Bootloader、可进入支持 ADB 的 TWRP Recovery。

## 下载

前往 [Releases](../../releases) 下载 **v1.0.0** 的全部文件：

| 文件 | 说明 |
|------|------|
| `Mi8-fnOS-V1.0.0-flashpkg.zip.001` | 刷机包分卷 1（1,992,294,400 字节） |
| `Mi8-fnOS-V1.0.0-flashpkg.zip.002` | 刷机包分卷 2（1,375,711,640 字节） |
| `Mi8-fnOS-V1.0.0-kernel-source-7.1.13-8.tar.gz` | 与手机运行内核匹配的源码归档（含 `.config` 与 `arch/arm64/boot/Image`） |
| `SHA256SUMS.txt` | 全部下载文件的 SHA256 校验值 |

将两个分卷合并为完整 ZIP：

```bat
copy /b Mi8-fnOS-V1.0.0-flashpkg.zip.001 + Mi8-fnOS-V1.0.0-flashpkg.zip.002 Mi8-fnOS-V1.0.0-flashpkg.zip
```

Linux/macOS：

```bash
cat Mi8-fnOS-V1.0.0-flashpkg.zip.001 Mi8-fnOS-V1.0.0-flashpkg.zip.002 > Mi8-fnOS-V1.0.0-flashpkg.zip
```

合并后的完整 ZIP SHA256：

`2a4cdd8461c56e72994248465f82c44d56031f33ca5ec677cd34fb8e4f984fce`

完整解压后运行 `安装飞牛.bat`，按提示操作（需要 TWRP Recovery + ADB）。详细步骤见 [docs/刷机说明.md](docs/刷机说明.md)。

## 特性

- **参考 K40 fnOS 一键刷机流程**：SHA256 校验 → 单 ADB 设备检查 → 推送设备端工具 → 只读预检（机型/分区/文件系统/空间）→ 二次确认 → 启动分区备份 → 流式 stdin 恢复系统卷 → 安装启动文件 → 清理临时文件。
- **不破坏现有系统（方案 1）**：不重建分区表、不清空任何数据卷；仅替换 `sda21` 上的 `/rootfs/var/lib/fnos/rootfs.img`，以及更新 `sda20(cache)` 上的 fnOS 启动文件并保留原有 Ubuntu 菜单/文件。
  - sda21 上的 Ubuntu 系统与目录保留；
  - sda22（Android userdata）完全不触碰；
  - sda23（约 40G 原存储池分区，RAID1/LVM/ext4）数据完全不触碰。
- **安全写入**：系统卷先写 `rootfs.img.tmp`，严格校验长度为 25,769,803,776 字节后才原子替换旧 `rootfs.img`；中途失败时旧镜像与启动分区均保持不变。
- **启动分区备份**：写入前将整个 `sda20(cache)` vfat 分区备份为 `backup\<时间>\sda20-cache-before.tar.gz`，可回滚。
- **隐私清理后的通用系统卷**：数据库、用户目录、个人 WiFi、设备 ID、SSH 主机密钥、日志、浏览器缓存、个人证书等均已清理；首次启动自动生成本机新标识与密钥。
- **保留适配功能**：小米 8 桌面/锁屏布局、UPS 电池、相册 AI 加速、Hexagon CDSP/Adreno 630 GPU/Venus 编解码等既有适配均保留在系统卷中。

## 首次启动提示

1. 刷机完成后在 TWRP 选择 **Reboot → System**，GRUB 默认进入 fnOS。
2. 首次启动约 1~5 分钟，用于生成设备 ID、SSH 主机密钥、rmtfs 数据与初始化服务。
3. 原 WiFi 配置已清除，需要重新连接 WiFi；访问 `http://<手机IP>:5666` 或 `:5667`。
4. 默认账号：`admin`，默认密码：`admin1234567891011`；**首次登录后请立即修改密码**。
5. 系统卷中的挂载/用户绑定记录已清空，原 `sda23` 存储池数据仍在；如页面未自动识别，请在【存储空间】中尝试导入/挂载已有存储池，**确认前不要清空 sda23**。
6. 如需进入 Ubuntu，在 GRUB 菜单选择原 Ubuntu 条目即可。

## 文档

- [刷机说明](docs/刷机说明.md)
- [隐私清理与安全说明](docs/隐私清理与安全说明.md)
- [WSL 验证记录](docs/WSL验证记录.md)
- [V1.0.0 版本说明](docs/V1.0.0-RELEASE.md)
- [下载与合并说明](docs/V1.0.0-下载与合并说明.txt)

## 仓库目录

```
.
├─ docs/                         使用说明、隐私说明、验证记录、版本说明
├─ flash-package/                刷机脚本与设备端工具（完整 payload 见 Releases 刷机包）
│  ├─ 安装飞牛.bat / 安装飞牛.ps1
│  └─ tools/arm64/               precheck/backup/restore/install 脚本、busybox、sparse writer 及源码
├─ NOTICE.md
├─ README.md
└─ README_EN.md
```

## 内核源码对应关系

- 手机运行内核：`7.1.0-rc1-sdm845 #8 SMP PREEMPT Mon Dec 21 22:06:04 CST 2026`
- 源码归档内 `.config` SHA256：`e42cebff9005b0a9d096b02a431270117b4a6e977d6a40f9872489a96731d69d`（与手机 `/proc/config.gz` 解压一致）
- 源码归档内 `.version`：`8`
- `arch/arm64/boot/Image`：49,318,400 字节，SHA256 `e3eb21c2d7503902c9306124e0e223b711513cdc117ee83137cb74285f7192a2`（与手机 `Image-71` 一致）
- 归档已排除编译中间对象，保留源码、配置、生成的 `Image`、构建日志与 `KERNEL_SOURCE_INFO.txt`。

## 验证

- 系统卷：清理后 `fstrim` + `e2fsck -fn` 通过（`132332/1572864 files, 2388081/6291456 blocks`）。
- `payload/checksums.sha256` 全部 11 项在 WSL 中 `sha256sum -c` 通过。
- 设备端 4 个 shell 脚本通过 `sh -n` 语法检查且为 LF 换行。
- arm64 busybox 与 `mi8-sparse-writer` 为静态可执行文件，经 `qemu-aarch64-static` 实际运行测试通过（含稀疏打洞内容逐字节校验）。
- `安装飞牛.ps1` 通过 Windows PowerShell 5.1 语法解析检查。
- 刷机包 ZIP 通过 Python `zipfile.testzip()` 全条目 CRC 校验，UTF-8 文件名为 `0x800` 编码。
- WSL 验证原始记录见 [docs/WSL验证记录.md](docs/WSL验证记录.md)。

## 参考与声明

- 刷机流程与打包结构参考：红米 K40 fnOS 项目（[K40-fnOS](https://github.com/qwer1234-1234/K40-fnOS)）。
- 本项目为个人适配与打包，与小米、飞牛官方无关；系统卷内各组件版权归各自作者/权利人所有。详见 [NOTICE.md](NOTICE.md)。
- 刷机造成的数据丢失、设备故障等风险由使用者自行承担。请务必备份并确认机型为小米 8 标准版 dipper。