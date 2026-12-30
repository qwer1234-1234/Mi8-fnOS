#!/system/bin/sh
# Mi 8 (dipper) fnOS rootfs image restore (runs in TWRP via adb shell stdin)
# Target: sda21 (PARTNAME=linux, ext4, LABEL=ubuntu) -> /rootfs/var/lib/fnos/rootfs.img
# Does NOT partition or format. Preserves Ubuntu root files; replaces only rootfs.img.
BB=/tmp/mi8-busybox
DEV="$1"
MNT=/mnt/mi8_sda21
TARGET_REL="rootfs/var/lib/fnos/rootfs.img"
EXPECT_BYTES=25769803776
if [ -z "$DEV" ] || [ ! -b "$DEV" ]; then echo "ERR: rootfs block device missing: $DEV"; exit 2; fi
NAME=""
for u in /sys/class/block/$(basename "$DEV")/uevent; do [ -f "$u" ] && NAME=$(grep '^PARTNAME=' "$u" | cut -d= -f2-); done
if [ "$NAME" != "linux" ]; then echo "ERR: target $DEV PARTNAME is '$NAME', expected linux; refusing to write"; exit 3; fi
MAGIC=$($BB dd if="$DEV" bs=1 skip=1080 count=2 2>/dev/null | $BB od -An -tx1 | $BB tr -d ' \n')
if [ "$MAGIC" != "53ef" ]; then echo "ERR: $DEV is not ext4 (magic=$MAGIC); refusing to write"; exit 4; fi
$BB mkdir -p "$MNT"
$BB umount "$MNT" 2>/dev/null || true
if ! $BB mount -t ext4 -o rw "$DEV" "$MNT"; then echo "ERR: cannot mount $DEV as ext4 rw"; exit 5; fi
# Safety: sda21 has Ubuntu root files (e.g. /etc, /rootfs). Never operate on a wrong partition.
if [ ! -d "$MNT/rootfs" ] && [ ! -d "$MNT/etc" ]; then
  echo "ERR: $DEV does not look like the Mi 8 sda21 partition (neither /rootfs nor /etc found)"
  $BB umount "$MNT" 2>/dev/null || true
  exit 6
fi
TARGET="$MNT/$TARGET_REL"
TMP="$MNT/rootfs/var/lib/fnos/rootfs.img.tmp"
$BB mkdir -p "$MNT/rootfs/var/lib/fnos"
FREE_KB=$(df -Pk "$MNT" 2>/dev/null | $BB awk 'NR==2{print $4}')
# keep old rootfs.img untouched until new image is fully written; require at least 12 GiB free (new sparse image ~8.5 GiB)
if [ -n "$FREE_KB" ] && [ "$FREE_KB" -lt 12582912 ]; then
  echo "ERR: not enough free space on $DEV (${FREE_KB} KiB free, need >= 12 GiB)"
  $BB umount "$MNT" 2>/dev/null || true
  exit 7
fi
echo "OLD_IMAGE_BYTES=$([ -f "$TARGET" ] && $BB stat -c %s "$TARGET" || echo 0)"
$BB rm -f "$TARGET.tmp"
echo "STREAMING_IMAGE"
rm -f /tmp/mi8-write.out
$BB gzip -dc - | /tmp/mi8-sparse-writer "$TARGET.tmp" > /tmp/mi8-write.out
RC=$?
sync
echo "WRITER_RC=$RC"
cat /tmp/mi8-write.out 2>/dev/null
NEW_BYTES=$([ -f "$TARGET.tmp" ] && $BB stat -c %s "$TARGET.tmp" || echo 0)
if [ "$RC" -ne 0 ] || [ "$NEW_BYTES" != "$EXPECT_BYTES" ]; then
  echo "ERR: image restore failed (rc=$RC bytes=$NEW_BYTES expected=$EXPECT_BYTES)"
  $BB rm -f "$TARGET.tmp"
  $BB umount "$MNT" 2>/dev/null || true
  exit 8
fi
$BB mv -f "$TARGET.tmp" "$TARGET"
$BB chmod 644 "$TARGET" 2>/dev/null || true
$BB sync
$BB umount "$MNT" 2>/dev/null || true
if $BB mountpoint -q "$MNT" 2>/dev/null; then $BB umount "$MNT" 2>/dev/null || true; fi
echo "ROOTFS_IMAGE_OK bytes=$NEW_BYTES"