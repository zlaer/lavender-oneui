#!/system/bin/sh
set -eu
ACTION="${1:-prep}"

map_lp() {
  LP_NAME="$1"
  DM_NAME="$2"
  SYS_DEV=$(readlink -f /dev/block/by-name/system)
  VND_DEV=$(readlink -f /dev/block/by-name/vendor)
  dmctl delete "$DM_NAME" 2>/dev/null || true
  ARGS=$(lpdump /dev/block/by-name/system | awk -v name="$LP_NAME" -v sys="$SYS_DEV" -v vnd="$VND_DEV" '
    $0 == "  Name: " name { in_p=1; next }
    /^  Name: / { in_p=0; next }
    in_p && /Extents:/ { in_ext=1; next }
    in_p && in_ext && /linear/ {
      cnt=$3-$1+1;
      dev=($5=="system" ? sys : vnd);
      printf "linear %s %s %s %s ", $1, cnt, dev, $6;
    }
    in_p && in_ext && /^---/ { in_ext=0 }
  ')
  if [ -z "$ARGS" ]; then
    echo "ERROR: no extents found for $LP_NAME"
    exit 1
  fi
  echo "Mapping $DM_NAME -> $ARGS"
  dmctl create "$DM_NAME" $ARGS
}

if [ "$ACTION" = "prep" ]; then
  echo "=== 0. Unmount and free dynamic partitions ==="
  umount /tmp/v /vendor /system /system_root /product /system_ext /odm /tmp/syschk 2>/dev/null || true
  dmctl delete oneui_vnd 2>/dev/null || true
  dmctl delete oneui_sys 2>/dev/null || true
  lptools unmap product 2>/dev/null || true
  lptools remove product 2>/dev/null || true
  lptools unmap system_ext 2>/dev/null || true
  lptools remove system_ext 2>/dev/null || true
  lptools unmap vendor 2>/dev/null || true
  lptools unmap system 2>/dev/null || true

  echo "=== 1. Grow vendor to 734003200 bytes (700 MiB) ==="
  lptools resize vendor 734003200 2>&1
  map_lp vendor oneui_vnd
  echo -n "oneui_vnd bytes: "; blockdev --getsize64 /dev/block/mapper/oneui_vnd
  e2fsck -fy /dev/block/mapper/oneui_vnd || true
  resize2fs /dev/block/mapper/oneui_vnd 2>&1
  e2fsck -fp /dev/block/mapper/oneui_vnd || true

  mkdir -p /tmp/v
  mount -o rw /dev/block/mapper/oneui_vnd /tmp/v
  echo "=== vendor space after resize ==="
  df -h /tmp/v
  df -hi /tmp/v

  echo "=== 2. Restore & patch /vendor/build.prop (ro.zygote=zygote64) ==="
  if [ ! -f /tmp/vp.orig ] || [ "$(wc -c < /tmp/vp.orig)" -lt 1000 ]; then
    echo "ERROR: /tmp/vp.orig missing or too small!"
    exit 1
  fi
  cp /tmp/vp.orig /tmp/vp.new
  sed -i 's/^ro\.zygote=.*/ro.zygote=zygote64/' /tmp/vp.new
  cat /tmp/vp.new > /tmp/v/build.prop
  chown 0:0 /tmp/v/build.prop
  chmod 0600 /tmp/v/build.prop
  chcon u:object_r:vendor_file:s0 /tmp/v/build.prop 2>/dev/null || true
  grep '^ro\.zygote=' /tmp/v/build.prop
  ls -laZ /tmp/v/build.prop

  echo "=== 3. Patch VINTF version 9.0 -> 8.0 ==="
  COUNT=0
  for f in /tmp/v/etc/vintf/manifest.xml /tmp/v/etc/vintf/compatibility_matrix.xml /tmp/v/etc/vintf/manifest/*.xml; do
    [ -f "$f" ] || continue
    if grep -q 'version="9.0"' "$f"; then
      cp "$f" /tmp/vintf.tmp
      sed -i 's/version="9.0"/version="8.0"/g' /tmp/vintf.tmp
      cat /tmp/vintf.tmp > "$f"
      chown 0:0 "$f"; chmod 0644 "$f"
      chcon u:object_r:vendor_configs_file:s0 "$f" 2>/dev/null || true
      COUNT=$((COUNT + 1))
    fi
  done
  rm -f /tmp/vintf.tmp
  echo "Patched VINTF XMLs: $COUNT"
  REMAIN=$(grep -l 'version="9.0"' /tmp/v/etc/vintf/manifest.xml /tmp/v/etc/vintf/compatibility_matrix.xml /tmp/v/etc/vintf/manifest/*.xml 2>/dev/null | wc -l || true)
  echo "Remaining version=9.0 XMLs: $REMAIN"

  echo "=== 4. Patch wait_for_prop vendor.sys.listeners.registered ==="
  for rc in /tmp/v/etc/init/hw/init.target.rc /tmp/v/etc/init/hw/init.device.rc; do
    if [ -f "$rc" ] && grep -q 'wait_for_prop vendor.sys.listeners.registered' "$rc"; then
      cp "$rc" /tmp/rc.orig
      sed -i 's|wait_for_prop vendor.sys.listeners.registered true|#wait_for_prop vendor.sys.listeners.registered true|g' /tmp/rc.orig
      cat /tmp/rc.orig > "$rc"
      chown 0:0 "$rc"; chmod 0644 "$rc"
      chcon u:object_r:vendor_configs_file:s0 "$rc" 2>/dev/null || true
      echo "PATCHED: $rc"
    fi
  done
  rm -f /tmp/rc.orig

  echo "=== 5. Add zbootlog.rc ==="
  cat <<'EOF' > /tmp/v/etc/init/zbootlog.rc
on post-fs
    setprop sys.usb.configfs 1
    setprop persist.sys.usb.config adb
    setprop sys.usb.config adb
    start adbd
    start zbootlog

on post-fs-data
    setprop sys.usb.configfs 1
    setprop persist.sys.usb.config adb
    setprop sys.usb.config adb
    start adbd

on boot
    setprop sys.usb.configfs 1
    setprop persist.sys.usb.config adb
    start adbd

service zbootlog /system/bin/logcat -b all -f /cache/boot_all.txt
    class core
    user root
    group root system log
    disabled
    oneshot
EOF
  chown 0:0 /tmp/v/etc/init/zbootlog.rc
  chmod 0644 /tmp/v/etc/init/zbootlog.rc
  chcon u:object_r:vendor_configs_file:s0 /tmp/v/etc/init/zbootlog.rc 2>/dev/null || true

  echo "=== 6. Patch boot.img ramdisk fstab.qcom + /vendor/etc/fstab.qcom ==="
  rm -rf /tmp/bwork
  mkdir -p /tmp/bwork
  cd /tmp/bwork
  dd if=/dev/block/by-name/boot of=boot.img bs=1M 2>/dev/null
  /sbin/magiskboot unpack boot.img 2>&1
  /sbin/magiskboot unpack -h boot.img 2>&1
  /sbin/magiskboot cpio ramdisk.cpio "extract system/etc/fstab.qcom fstab_orig.qcom" 2>&1
  cp fstab_orig.qcom fstab_new.qcom
  sed -i \
    -e 's|^system_ext[[:space:]]|#system_ext |g' \
    -e 's|^product[[:space:]]|#product |g' \
    -e 's|,avb=vbmeta||g' \
    -e 's|,avb||g' \
    -e 's|,inlinecrypt||g' \
    -e 's|,fileencryption=[^,[:space:]]*||g' \
    -e 's|,metadata_encryption=[^,[:space:]]*||g' \
    -e 's|,keydirectory=[^,[:space:]]*||g' \
    -e 's|,fsverity||g' \
    -e 's|,checkpoint=fs||g' \
    fstab_new.qcom
  cat fstab_new.qcom > /tmp/v/etc/fstab.qcom
  chown 0:0 /tmp/v/etc/fstab.qcom
  chmod 0644 /tmp/v/etc/fstab.qcom
  chcon u:object_r:vendor_configs_file:s0 /tmp/v/etc/fstab.qcom 2>/dev/null || true
  sync
  umount /tmp/v
  e2fsck -fn /dev/block/mapper/oneui_vnd
  dmctl delete oneui_vnd 2>/dev/null || true

  /sbin/magiskboot cpio ramdisk.cpio "add 0644 system/etc/fstab.qcom fstab_new.qcom"
  if ! grep -q 'ignore_loglevel' header; then
    sed -i 's|^cmdline=\(.*\)|cmdline=\1 ignore_loglevel loglevel=7|' header
  fi
  grep '^cmdline=' header
  /sbin/magiskboot repack boot.img boot-a15-patched.img
  dd if=boot-a15-patched.img of=/dev/block/by-name/boot bs=1M
  sync

  echo "=== 7. Resize system to 3825205248 ==="
  lptools resize system 3825205248 2>&1
  map_lp system oneui_sys
  echo -n "oneui_sys bytes: "; blockdev --getsize64 /dev/block/mapper/oneui_sys

  echo "=== 8. Format userdata temporarily ==="
  umount /data 2>/dev/null || true
  make_f2fs -f -g android /dev/block/by-name/userdata >/dev/null
  mkdir -p /data
  mount -t f2fs /dev/block/by-name/userdata /data
  echo "A15_PREP_OK"

elif [ "$ACTION" = "flash" ]; then
  if [ ! -e /dev/block/mapper/oneui_sys ]; then
    map_lp system oneui_sys
  fi
  dd if=/data/system-qssi-clean.img of=/dev/block/mapper/oneui_sys bs=4M
  sync
  e2fsck -fn /dev/block/mapper/oneui_sys
  mkdir -p /tmp/syschk
  umount /tmp/syschk 2>/dev/null || true
  mount -o ro /dev/block/mapper/oneui_sys /tmp/syschk
  grep -E 'ro\.build\.version\.(release|sdk|oneui|sep)|ro\.zygote|ro\.sf\.init\.lcd_density|persist\.sys\.usb' /tmp/syschk/system/build.prop /tmp/syschk/system/product/etc/build.prop
  grep 'disabled' /tmp/syschk/system/etc/init/fabric_crypto.rc
  umount /tmp/syschk
  dmctl delete oneui_sys 2>/dev/null || true
  rm -f /data/system-qssi-clean.img
  sync
  umount /data 2>/dev/null || true
  make_f2fs -f -g android /dev/block/by-name/userdata >/dev/null 2>&1 || echo "DATA_UMOUNT_BUSY"
  umount /cache 2>/dev/null || true
  mke2fs -t ext4 -F -L cache /dev/block/by-name/cache >/dev/null 2>&1 || true
  umount /metadata 2>/dev/null || true
  mke2fs -t ext4 -F -L metadata -O metadata_csum /dev/block/by-name/logdump >/dev/null 2>&1 || true
  echo "A15_READY_FOR_BOOT"
fi
