#!/system/bin/sh
set -e
mkdir -p /tmp/s /tmp/v
umount /tmp/s /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/system /tmp/s
mount -o rw /dev/block/mapper/vendor /tmp/v

echo "=== 1. Disable 32-bit android.hardware.media.omx@1.0 ==="
cp /tmp/v/etc/vintf/manifest.xml /tmp/vm.tmp
awk '
  /<hal format="hidl">/ { buf=$0; in_h=1; next }
  in_h {
    buf = buf "\n" $0
    if (/<\/hal>/) {
      if (buf ~ /android\.hardware\.media\.omx/) {
        print "<!-- DISABLED 32-bit media.omx"
        print buf
        print "-->"
      } else {
        print buf
      }
      in_h=0
    }
    next
  }
  { print }
' /tmp/vm.tmp > /tmp/vm.new
cat /tmp/vm.new > /tmp/v/etc/vintf/manifest.xml
chown 0:0 /tmp/v/etc/vintf/manifest.xml
chmod 0644 /tmp/v/etc/vintf/manifest.xml
grep -n -C 2 'media.omx' /tmp/v/etc/vintf/manifest.xml

if [ -f /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc ]; then
  cp /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc /tmp/omx.tmp
  if ! grep -q '^    disabled' /tmp/omx.tmp; then
    sed -i 's|^    class main|    class main\n    disabled|' /tmp/omx.tmp
  fi
  cat /tmp/omx.tmp > /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc
  chown 0:0 /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc
  chmod 0644 /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc
  cat /tmp/v/etc/init/android.hardware.media.omx@1.0-service.rc
fi

echo "=== 2. Also remove 32-bit OMX libs preference in system/build.prop ==="
cp /tmp/s/system/build.prop /tmp/sbp.tmp
grep -vE '^(debug\.stagefright\.ccodec|media\.stagefright\.enable-omx)=' /tmp/sbp.tmp > /tmp/sbp.new
cat <<'EOF' >> /tmp/sbp.new
debug.stagefright.ccodec=4
media.stagefright.enable-omx=0
EOF
cat /tmp/sbp.new > /tmp/s/system/build.prop
chown 0:0 /tmp/s/system/build.prop
chmod 0600 /tmp/s/system/build.prop
chcon u:object_r:system_file:s0 /tmp/s/system/build.prop 2>/dev/null || true

echo "=== 3. Remove telemetry /system/system_ext/app/QCC ==="
if [ -d /tmp/s/system/system_ext/app/QCC ]; then
  rm -rf /tmp/s/system/system_ext/app/QCC
  echo "Removed QCC!"
fi

echo "=== 4. Update zbootlog.rc to set vendor.usb.controller early ==="
cat <<'EOF' > /tmp/v/etc/init/zbootlog.rc
on early-init
    setprop vendor.usb.controller a800000.dwc3
    setprop sys.usb.controller a800000.dwc3

on post-fs
    setprop sys.usb.configfs 1
    setprop vendor.usb.controller a800000.dwc3
    setprop sys.usb.controller a800000.dwc3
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
    setprop vendor.usb.controller a800000.dwc3
    setprop sys.usb.controller a800000.dwc3
    setprop persist.sys.usb.config adb
    setprop sys.usb.config adb
    start adbd

on property:sys.boot_completed=1
    setprop sys.usb.controller a800000.dwc3
    setprop sys.usb.config adb
    write /config/usb_gadget/g1/UDC a800000.dwc3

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

echo "=== 5. Clean old logs & check fs ==="
rm -f /cache/boot_all.txt /data/boot_lc_main.txt /data/log/dumpstate_* /data/log/dump-tmp.* /data/anr/*
sync
umount /tmp/s /tmp/v
e2fsck -fn /dev/block/mapper/system | tail -n 2
e2fsck -fn /dev/block/mapper/vendor | tail -n 2
echo OMX_QCC_OK
