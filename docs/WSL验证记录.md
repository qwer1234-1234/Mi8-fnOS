# WSL 验证记录

验证环境：WSL2 发行版 `Mi8Verify`（Ubuntu base 22.04/24.04 用户态，已安装 e2fsprogs、qemu-user-static、Python3、gcc-aarch64-linux-gnu 等）。
验证时间：2026-12-30（UTC）
完整输出日志：`wsl_verify_output.txt`、`kernel_tar_verify.txt`、`zip_verify.txt`

## 1. fnOS 系统卷镜像（清理后）

- 源镜像是 WSL 内 `/root/mi8root/rootfs.img`：表观大小 24GiB（25,769,803,776 字节），清理 + fstrim 后实际占用约 8.5GiB。
- 清理前后多次检查：
  - `e2fsck -fn /root/mi8root/rootfs.img` 通过：
    `fnos_root: 132332/1572864 files (0.2% non-contiguous), 2388081/6291456 blocks`
  - 未发现文件系统错误（无 orphan inode、无位图差异）。
- 压缩包校验：
  - 对 Windows 复制后的 `pkg-src/payload/fnos-rootfs.img.gz` 执行 `gzip -t`：`GZIP_IMG_OK`（完整解压 CRC 校验通过）。
  - SHA256：`b17374b86f35c68d179ca7132789f6586f0d309717822892d5b63f4396f6a28d`，与 WSL 生成的 `/root/mi8-fnos-rootfs-clean.img.gz` 一致。
  - 文件大小：3,340,313,407 字节。
- 清理后的目录归档 `mi8-fnos-rootfs-clean.tar.gz`：
  - 大小：3,190,529,795 字节
  - SHA256：`fff5ea76ba813f241e6e4aa63669f2d8b42c46ff99d8ae1b2cb8c810ab8631a5`
  - `gzip -t`：`GZIP_CLEAN_TAR_OK`

## 2. payload 校验清单

在 WSL 中对 `payload/checksums.sha256` 执行 `sha256sum -c`，11 个文件全部 `OK`：

```
fnos-rootfs.img.gz: OK
grub.cfg.mi8: OK
boot/Image-71: OK
boot/initrd-fnos.gz: OK
boot/initrd-fnos-resize.gz: OK
boot/dipper-71-cdsp.dtb: OK
boot/dipper-71.dtb: OK
boot/config.gz: OK
boot/startup.nsh: OK
boot/EFI/BOOT/BOOTAA64.EFI: OK
boot/EFI/BOOT/GRUBAA64.EFI: OK
```

## 3. 启动文件与手机提取原件逐字节对比

对 9 个从手机 sda20 只读提取的启动文件执行 `cmp`，全部 `BOOT_MATCH`：
`Image-71`、`initrd-fnos.gz`、`initrd-fnos-resize.gz`、`dipper-71-cdsp.dtb`、`dipper-71.dtb`、`config.gz`、`startup.nsh`、`EFI/BOOT/BOOTAA64.EFI`、`EFI/BOOT/GRUBAA64.EFI`。

## 4. 设备端脚本语法与换行符

使用 WSL 的 `sh -n` 检查 4 个脚本，全部通过；并确认全部为 Unix LF 换行（无 CRLF）：

- `precheck.sh`：`SH_SYNTAX_OK` / `LF_OK`
- `backup_boot.sh`：`SH_SYNTAX_OK` / `LF_OK`
- `restore_rootfs.sh`：`SH_SYNTAX_OK` / `LF_OK`
- `install_boot.sh`：`SH_SYNTAX_OK` / `LF_OK`

## 5. Android arm64 静态二进制验证（QEMU）

- `file` 确认 `busybox` 与 `mi8-sparse-writer` 均为 `ELF 64-bit LSB executable, ARM aarch64, statically linked`。
- 通过 `qemu-aarch64-static` 运行 `busybox --list`：返回码 0，272 个 applet；脚本用到的 `sh mount umount gzip tar dd chmod chown sync mkdir rm cat grep sed cp mv df ls stat od awk find touch tr` 全部存在；`blkid` 不存在（符合脚本设计：脚本改用分区文件系统魔数判断）。
- 通过 `qemu-aarch64-static` 运行 `mi8-sparse-writer` 功能测试：
  - 输入/期望 28,672 字节（含 3 个全零 4K 块与 2 个数据块）
  - 输出 `WRITE_OK bytes=28672`，返回码 0
  - 输出文件大小 28,672 字节，实际分配块 `blocks=16`（512B 单位，即约 8KB，全零块成功打洞为稀疏空洞）
  - 内容逐字节对比 `SPARSE_CONTENT_MATCH`

## 6. Windows 安装脚本验证

- `安装飞牛.ps1` 使用 Windows PowerShell 5.1 解析器检查：`PS51_SYNTAX_OK`；UTF-8 BOM 存在，中文字符串解码 `CHINESE_DECODE_OK`。
- 使用 Windows PowerShell 的 `Get-FileHash` 按 `payload/checksums.sha256` 重新逐项计算，11 项全部 `OK`（`CHECKSUM_ALL_OK=True`）。

## 7. 刷机包 ZIP 验证

- ZIP 为 UTF-8 文件名编码（所有 33 个条目 `flag_bits=0x800`，本地文件头与中央目录文件名逐字节一致，中文路径可正确显示）。
- Python `zipfile.ZipFile.testzip()` 检查全部 33 个条目 CRC/解压内容：`PY_ZIP_TEST_BAD=None`（无错误）。
- 单独抽取 `restore_rootfs.sh` 与源文件逐字节比对一致（`RESTORE_EXTRACT_MATCH True`）。
- `unzip -t` 全部条目数据 `OK`、无 CRC 错误（Info-ZIP 对 UTF-8 本地文件名的提示不影响内容与 Windows 资源管理器解压）。

## 8. 内核源码归档验证

`mi8-fnos-kernel-source-7.1.13-8.tar.gz`：

- `gzip -t`：`KERNEL_TAR_GZIP_OK`
- 归档内关键路径存在：`linux-7.1.13/.config`、`linux-7.1.13/.version`、`linux-7.1.13/arch/arm64/boot/Image`、`linux-7.1.13/arch/arm64/kernel/vmlinux.lds.S`、`build-trimacl.log`、`KERNEL_SOURCE_INFO.txt`
- 已排除的编译中间产物确认不存在于归档根路径：`linux-7.1.13/vmlinux*`、`linux-7.1.13/.tmp_*`、`linux-7.1.13/arch/arm64/boot/Image.cmd`
- 从归档中抽取验证：
  - `.config` SHA256 = `e42cebff9005b0a9d096b02a431270117b4a6e977d6a40f9872489a96731d69d`（与手机 `/proc/config.gz` 解压值一致）
  - `arch/arm64/boot/Image` SHA256 = `e3eb21c2d7503902c9306124e0e223b711513cdc117ee83137cb74285f7192a2`（与手机 sda20 的 `Image-71` 及 payload 内 `Image-71` 完全一致）
  - `.version` = `8`