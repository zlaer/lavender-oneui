#!/system/bin/sh
set -e
mkdir -p /tmp/s /tmp/v
umount /tmp/s /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/system /tmp/s
mount -o rw /dev/block/mapper/vendor /tmp/v

echo "=== 1. Check mystic.rc for hwui/vulkan overrides ==="
grep -iE 'hwui|vulkan|skia|renderengine|sdhms' /tmp/s/system/etc/init/mystic.rc 2>/dev/null || true

echo "=== 2. Force HWUI OpenGL ES (skiagl) in system/build.prop ==="
cp /tmp/s/system/build.prop /tmp/sbp.tmp
grep -vE '^(debug\.hwui\.renderer|ro\.hwui\.use_vulkan|ro\.hwui\.disable_vulkan|debug\.renderengine\.backend|ro\.config\.knox|persist\.sys\.usb\.config)=' /tmp/sbp.tmp > /tmp/sbp.new
cat <<'EOF' >> /tmp/sbp.new
debug.hwui.renderer=skiagl
ro.hwui.use_vulkan=false
ro.hwui.disable_vulkan=true
debug.renderengine.backend=skiaglthreaded
persist.sys.usb.config=adb
ro.config.knox=false
EOF
cat /tmp/sbp.new > /tmp/s/system/build.prop
chown 0:0 /tmp/s/system/build.prop
chmod 0600 /tmp/s/system/build.prop
chcon u:object_r:system_file:s0 /tmp/s/system/build.prop 2>/dev/null || true
tail -n 8 /tmp/s/system/build.prop

echo "=== 3. Also set debug.hwui.renderer=skiagl in vendor/build.prop ==="
cp /tmp/v/build.prop /tmp/vbp.tmp
if ! grep -q '^debug\.hwui\.renderer=' /tmp/vbp.tmp; then
  printf '\ndebug.hwui.renderer=skiagl\ndebug.renderengine.backend=skiaglthreaded\nro.hwui.disable_vulkan=true\n' >> /tmp/vbp.tmp
  cat /tmp/vbp.tmp > /tmp/v/build.prop
  chown 0:0 /tmp/v/build.prop
  chmod 0600 /tmp/v/build.prop
  chcon u:object_r:vendor_file:s0 /tmp/v/build.prop 2>/dev/null || true
fi

echo "=== 4. Remove crashing SamsungDeviceHealthManagerService (sdhms) ==="
if [ -d /tmp/s/system/priv-app/SamsungDeviceHealthManagerService ]; then
  rm -rf /tmp/s/system/priv-app/SamsungDeviceHealthManagerService
  echo "Removed SamsungDeviceHealthManagerService!"
fi

echo "=== 5. Check vendor/etc/init/zbootlog.rc and add UDC bind ==="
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

echo "=== 6. Clean old logs & check fs ==="
rm -f /cache/boot_all.txt /data/boot_lc_main.txt /data/log/dumpstate_* /data/log/dump-tmp.* /data/tombstones/tombstone_*
sync
umount /tmp/s /tmp/v
e2fsck -fn /dev/block/mapper/system | tail -n 2
e2fsck -fn /dev/block/mapper/vendor | tail -n 2
echo POLISH_OK
