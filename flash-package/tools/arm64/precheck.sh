#!/system/bin/sh
# Mi 8 (dipper) fnOS installer precheck - read only
BB=/tmp/mi8-busybox

partname_of() {
  n=$(basename "$1" 2>/dev/null)
  [ -f "/sys/class/block/$n/uevent" ] && grep '^PARTNAME=' "/sys/class/block/$n/uevent" | cut -d= -f2-
}

find_blocks_by_partname() {
  label="$1"
  for u in /sys/class/block/sd*/uevent; do
    [ -f "$u" ] || continue
    if grep -q "^PARTNAME=$label$" "$u" 2>/dev/null; then
      n=$(basename "$(dirname "$u")")
      for d in /dev/block/$n /dev/$n; do
        [ -b "$d" ] && { echo "$d"; break; }
      done
    fi
  done
}

add_candidate() {
  p="$1"
  [ -n "$p" ] || return 0
  r=$(readlink -f "$p" 2>/dev/null)
  [ -n "$r" ] && p="$r"
  [ -b "$p" ] || return 0
  case " $SEEN " in *" $p "*) return 0;; esac
  SEEN="$SEEN $p"
  echo "$p"
}

magic_hex() {
  $BB dd if="$1" bs=1 skip="$2" count="$3" 2>/dev/null | $BB od -An -tx1 | $BB tr -d ' \n'
}

is_ext4() { [ "$(magic_hex "$1" 1080 2)" = "53ef" ]; }
is_vfat() {
  m1=$(magic_hex "$1" 82 8)
  m2=$(magic_hex "$1" 54 8)
  case "$m1$m2" in *464154*) return 0;; esac
  return 1
}

echo "DEVICE=$(getprop ro.product.device 2>/dev/null)"
echo "DEVICE_VENDOR=$(getprop ro.product.vendor.device 2>/dev/null)"
echo "BUILD_PRODUCT=$(getprop ro.build.product 2>/dev/null)"
echo "MODEL=$(getprop ro.product.model 2>/dev/null)"
echo "BOARD=$(getprop ro.product.board 2>/dev/null)"
DT_MODEL=$(tr -d '\000' < /proc/device-tree/model 2>/dev/null | tr '\n' ' ')
echo "DT_MODEL=$DT_MODEL"
echo "UID=$(id -u 2>/dev/null)"
echo "TMP_FREE_KB=$(df -Pk /tmp 2>/dev/null | awk 'NR==2{print $4}')"
echo "TMP_FS=$(df -PT /tmp 2>/dev/null | awk 'NR==2{print $2}')"

# sda20 / cache = 256MiB vfat boot partition
SEEN=""
BOOTDEV=""
for p in /dev/block/by-name/cache /dev/disk/by-partlabel/cache /dev/block/sda20 /dev/sda20; do
  c=$(add_candidate "$p")
  [ -n "$c" ] && { BOOTDEV="$c"; break; }
done
if [ -z "$BOOTDEV" ]; then
  for c in $(find_blocks_by_partname cache); do BOOTDEV="$c"; break; done
fi

# sda21 / PARTNAME=linux ext4 LABEL=ubuntu (NOT sda23 raid, NOT sda22 userdata, NOT sda20)
SEEN=""
ROOTDEV=""
for p in /dev/block/by-name/linux /dev/disk/by-partlabel/linux /dev/block/sda21 /dev/sda21; do
  c=$(add_candidate "$p")
  [ -n "$c" ] || continue
  if is_ext4 "$c"; then ROOTDEV="$c"; break; fi
done
if [ -z "$ROOTDEV" ]; then
  for c in $(find_blocks_by_partname linux); do
    if is_ext4 "$c"; then ROOTDEV="$c"; break; fi
  done
fi

echo "BOOTDEV=$BOOTDEV"
echo "ROOTDEV=$ROOTDEV"
if [ -n "$BOOTDEV" ]; then
  BN=$(basename "$BOOTDEV")
  echo "BOOT_PARTNAME=$(partname_of "$BOOTDEV")"
  [ -f "/sys/class/block/$BN/size" ] && echo "BOOT_SECTORS=$(cat /sys/class/block/$BN/size)"
  is_vfat "$BOOTDEV" && echo "BOOT_VFAT=1" || echo "BOOT_VFAT=0"
fi
if [ -n "$ROOTDEV" ]; then
  RN=$(basename "$ROOTDEV")
  echo "ROOT_PARTNAME=$(partname_of "$ROOTDEV")"
  [ -f "/sys/class/block/$RN/size" ] && echo "ROOT_SECTORS=$(cat /sys/class/block/$RN/size)"
  is_ext4 "$ROOTDEV" && echo "ROOT_EXT4=1" || echo "ROOT_EXT4=0"
fi
echo "PRECHECK_DONE=1"