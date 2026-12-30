# Xiaomi Mi 8 (dipper) fnOS V1.0.0

One-click flash package for **Xiaomi Mi 8 standard edition (codename `dipper`)** running FeiNiu fnOS 1.2.1011 with kernel `7.1.0-rc1-sdm845 #8` (Linux 7.1.13, built 2026-12-21 22:06 CST).

> For **Mi 8 standard edition (dipper) only**. Do not use on Mi 8 Screen Fingerprint Edition, Explorer Edition, or any other model.
> Flashing carries risk. Back up your data first and make sure Bootloader is unlocked and a TWRP Recovery with ADB support is installed.

## Download

Get all files of release **v1.0.0** from [Releases](../../releases):

| Asset | Description |
|---|---|
| `Mi8-fnOS-V1.0.0-flashpkg.zip.001` | Flash package part 1 (1,992,294,400 bytes) |
| `Mi8-fnOS-V1.0.0-flashpkg.zip.002` | Flash package part 2 (1,375,711,640 bytes) |
| `Mi8-fnOS-V1.0.0-kernel-source-7.1.13-8.tar.gz` | Matching kernel source archive (`.config`, `arch/arm64/boot/Image`, build log) |
| `SHA256SUMS.txt` | SHA256 checksums for all assets |

Merge the two parts into a single ZIP:

```bat
copy /b Mi8-fnOS-V1.0.0-flashpkg.zip.001 + Mi8-fnOS-V1.0.0-flashpkg.zip.002 Mi8-fnOS-V1.0.0-flashpkg.zip
```

Linux/macOS:

```bash
cat Mi8-fnOS-V1.0.0-flashpkg.zip.001 Mi8-fnOS-V1.0.0-flashpkg.zip.002 > Mi8-fnOS-V1.0.0-flashpkg.zip
```

Merged ZIP SHA256: `2a4cdd8461c56e72994248465f82c44d56031f33ca5ec677cd34fb8e4f984fce`

Extract the ZIP and run `安装飞牛.bat` (TWRP Recovery + ADB required). See [docs/刷机说明.md](docs/刷机说明.md) (Chinese).

## Key points

- K40-fnOS-style Windows one-click installer: SHA256 verification, single ADB device check, device-side precheck, backup, streaming sparse image restore, boot files update, cleanup.
- **Non-destructive scheme**: does not repartition or erase data volumes. It only replaces `/rootfs/var/lib/fnos/rootfs.img` on `sda21` and updates fnOS boot files on `sda20 (cache)`, keeping existing Ubuntu menu/files. `sda22` (Android userdata) and `sda23` (existing storage pool) are untouched.
- New image is written to `rootfs.img.tmp` and size-verified (25,769,803,776 bytes) before atomically replacing the old image; the old `sda20` boot partition is backed up as a tar.gz before changes.
- Privacy-cleaned generic system image: user data, databases, WiFi profiles, device IDs, SSH host keys, logs and browser caches were removed; fresh IDs/keys are generated on first boot.
- After first boot: reconnect WiFi; default login `admin` / `admin1234567891011` — change it immediately. Existing `sda23` pool data is preserved (may need re-import in Storage settings; do not clear it).

## Docs

- [Flashing guide (Chinese)](docs/刷机说明.md)
- [Privacy cleanup & security notes (Chinese)](docs/隐私清理与安全说明.md)
- [WSL verification log (Chinese)](docs/WSL验证记录.md)
- [V1.0.0 release notes (Chinese)](docs/V1.0.0-RELEASE.md)

## Notice

- Installer flow inspired by [K40-fnOS](https://github.com/qwer1234-1234/K40-fnOS). This is an unofficial community adaptation, not affiliated with Xiaomi or FeiNiu. See [NOTICE.md](NOTICE.md). Use at your own risk.