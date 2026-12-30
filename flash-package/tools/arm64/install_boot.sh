#!/system/bin/sh
# Install fnOS boot files to sda20 (cache, 256MiB vfat) WITHOUT touching Ubuntu files/menus
BB=/tmp/mi8-busybox
DEV="$1"
SRC=/tmp/mi8-boot
MNT=/mnt/mi8_sda20
if [ -z "$DEV" ] || [ ! -b "$DEV" ]; then echo "ERR: boot device missing: $DEV"; exit 2; fi
NAME=""
for u in /sys/class/block/$(basename "$DEV")/uevent; do [ -f "$u" ] && NAME=$(grep '^PARTNAME=' "$u" | cut -d= -f2-); done
if [ "$NAME" != "cache" ]; then echo "ERR: target $DEV PARTNAME is '$NAME', expected cache; refusing"; exit 3; fi
for f in Image-71 initrd-fnos.gz initrd-fnos-resize.gz dipper-71-cdsp.dtb dipper-71.dtb startup.nsh EFI/BOOT/BOOTAA64.EFI EFI/BOOT/GRUBAA64.EFI; do
  [ -s "$SRC/$f" ] || { echo "ERR: payload boot file missing: $SRC/$f"; exit 4; }
done
$BB mkdir -p "$MNT"
$BB umount "$MNT" 2>/dev/null || true
if ! $BB mount -t vfat -o rw "$DEV" "$MNT"; then echo "ERR: cannot mount $DEV as vfat rw"; exit 5; fi
$BB mkdir -p "$MNT/EFI/BOOT" "$MNT/boot/grub"
for f in Image-71 initrd-fnos.gz initrd-fnos-resize.gz dipper-71-cdsp.dtb dipper-71.dtb config.gz startup.nsh; do
  [ -s "$SRC/$f" ] && $BB cp -f "$SRC/$f" "$MNT/$f" || true
done
$BB cp -f "$SRC/EFI/BOOT/BOOTAA64.EFI" "$MNT/EFI/BOOT/BOOTAA64.EFI"
$BB cp -f "$SRC/EFI/BOOT/GRUBAA64.EFI" "$MNT/EFI/BOOT/GRUBAA64.EFI"
if [ -f "$MNT/boot/grub/grub.cfg" ] && grep -q 'fnOS FeiNiu NAS' "$MNT/boot/grub/grub.cfg"; then
  # Existing Mi 8 dual-boot config: keep Ubuntu entries intact; current layout has fnOS as menuentry 1
  # and default=1 when /fnos-default exists.
  $BB touch "$MNT/fnos-default"
  echo "GRUB_KEEP_EXISTING=1"
else
  $BB cp -f "$SRC/grub.cfg.mi8" "$MNT/boot/grub/grub.cfg"
  $BB rm -f "$MNT/fnos-default"
  echo "GRUB_INSTALLED_DEFAULT=1"
fi
$BB sync
$BB umount "$MNT" 2>/dev/null || true
echo "BOOT_INSTALL_OK"