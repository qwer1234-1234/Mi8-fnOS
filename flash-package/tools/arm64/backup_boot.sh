#!/system/bin/sh
# Backup entire 256MiB sda20 (cache) vfat boot partition to /tmp/mi8-boot-backup.tar.gz
BB=/tmp/mi8-busybox
DEV="$1"
MNT=/mnt/mi8_boot_bak
if [ -z "$DEV" ] || [ ! -b "$DEV" ]; then echo "ERR: boot device missing: $DEV"; exit 2; fi
NAME=""
for u in /sys/class/block/$(basename "$DEV")/uevent; do [ -f "$u" ] && NAME=$(grep '^PARTNAME=' "$u" | cut -d= -f2-); done
if [ "$NAME" != "cache" ]; then echo "ERR: target $DEV PARTNAME is '$NAME', expected cache; refusing"; exit 3; fi
$BB mkdir -p "$MNT"
$BB umount "$MNT" 2>/dev/null || true
if ! $BB mount -t vfat -o ro "$DEV" "$MNT"; then echo "ERR: cannot mount $DEV as vfat (ro)"; exit 4; fi
rm -f /tmp/mi8-boot-backup.tar.gz
if ! $BB tar -cf - -C "$MNT" . | $BB gzip -c > /tmp/mi8-boot-backup.tar.gz; then
  $BB umount "$MNT" 2>/dev/null || true
  echo "ERR: backup tar failed"
  exit 5
fi
if [ ! -s /tmp/mi8-boot-backup.tar.gz ]; then
  $BB umount "$MNT" 2>/dev/null || true
  echo "ERR: backup archive empty"
  exit 6
fi
$BB sync
$BB umount "$MNT" 2>/dev/null || true
echo "BACKUP_OK bytes=$($BB stat -c %s /tmp/mi8-boot-backup.tar.gz)"