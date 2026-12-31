#!/system/bin/sh
set -e
mkdir -p /tmp/v
umount /tmp/s /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/vendor /tmp/v

echo "=== 1. Fix /vendor/etc/audio_effects.xml (stop audioserver crash loop) ==="
if [ ! -f /tmp/v/etc/audio_effects.xml.orig ]; then
  cp /tmp/v/etc/audio_effects.xml /tmp/v/etc/audio_effects.xml.orig
fi
cat <<'EOF' > /tmp/v/etc/audio_effects.xml
<?xml version="1.0" encoding="UTF-8"?>
<audio_effects_conf version="2.0" xmlns="http://schemas.android.com/audio/audio_effects_conf/v2_0">
    <libraries>
        <library name="bundle" path="libbundlewrapper.so"/>
        <library name="reverb" path="libreverbwrapper.so"/>
        <library name="downmix" path="libdownmix.so"/>
        <library name="loudness_enhancer" path="libldnhncr.so"/>
        <library name="dynamics_processing" path="libdynproc.so"/>
        <library name="visualizer" path="libvisualizer.so"/>
    </libraries>
    <effects>
        <effect name="bassboost" library="bundle" uuid="8631f300-72e2-11df-b57e-0002a5d5c51b"/>
        <effect name="virtualizer" library="bundle" uuid="1d4033c0-8557-11df-9f2d-0002a5d5c51b"/>
        <effect name="equalizer" library="bundle" uuid="ce772f20-847d-11df-bb17-0002a5d5c51b"/>
        <effect name="volume" library="bundle" uuid="119341a0-8469-11df-81f9-0002a5d5c51b"/>
        <effect name="reverb_env_aux" library="reverb" uuid="4a387fc0-8ab3-11df-8bad-0002a5d5c51b"/>
        <effect name="reverb_env_ins" library="reverb" uuid="c7a511a0-a3bb-11df-860e-0002a5d5c51b"/>
        <effect name="reverb_pres_aux" library="reverb" uuid="f29a1400-a3bb-11df-8660-0002a5d5c51b"/>
        <effect name="reverb_pres_ins" library="reverb" uuid="172cdf00-a3bc-11df-a72f-0002a5d5c51b"/>
        <effect name="visualizer" library="visualizer" uuid="d069d9e0-8329-11df-9168-0002a5d5c51b"/>
        <effect name="downmix" library="downmix" uuid="93f04452-e4fe-41cc-91f9-e475b6d1d69f"/>
        <effect name="loudness_enhancer" library="loudness_enhancer" uuid="fa415329-2034-4bea-b5dc-5b381c8d1e2c"/>
        <effect name="dynamics_processing" library="dynamics_processing" uuid="e0e6539b-1781-7261-676f-6d7573696340"/>
    </effects>
</audio_effects_conf>
EOF
chown 0:0 /tmp/v/etc/audio_effects.xml
chmod 0644 /tmp/v/etc/audio_effects.xml
chcon u:object_r:vendor_configs_file:s0 /tmp/v/etc/audio_effects.xml 2>/dev/null || true

echo "=== 2. Fix Bluetooth deadlock (remove missing bluetooth_audio AIDL manifest + disable BT audio HAL/offload) ==="
if [ -f /tmp/v/etc/vintf/manifest/bluetooth_audio.xml ]; then
  mv /tmp/v/etc/vintf/manifest/bluetooth_audio.xml /tmp/v/etc/bluetooth_audio.xml.disabled
  echo "Moved bluetooth_audio.xml out of vintf/manifest/"
fi
cp /tmp/v/build.prop /tmp/vp.tmp
grep -vE '^(persist\.bluetooth\.bluetooth_audio_hal\.disabled|ro\.bluetooth\.a2dp_offload\.supported|persist\.bluetooth\.a2dp_offload\.disabled)=' /tmp/vp.tmp > /tmp/vp.new
cat <<'EOF' >> /tmp/vp.new
persist.bluetooth.bluetooth_audio_hal.disabled=true
ro.bluetooth.a2dp_offload.supported=false
persist.bluetooth.a2dp_offload.disabled=true
EOF
cat /tmp/vp.new > /tmp/v/build.prop
chown 0:0 /tmp/v/build.prop
chmod 0600 /tmp/v/build.prop
chcon u:object_r:vendor_file:s0 /tmp/v/build.prop 2>/dev/null || true
grep -E 'bluetooth_audio_hal|a2dp_offload' /tmp/v/build.prop

echo "=== 3. Fix zbootlog.rc (stop breaking USB Gadget HAL configfs=2 and starting adbd before /dev/usb-ffs/adb is mounted!) ==="
cat <<'EOF' > /tmp/v/etc/init/zbootlog.rc
on early-init
    setprop vendor.usb.controller a800000.dwc3
    setprop sys.usb.controller a800000.dwc3

on post-fs-data
    start zbootlog

on boot
    setprop vendor.usb.controller a800000.dwc3
    setprop sys.usb.controller a800000.dwc3
    setprop persist.sys.usb.config adb

on property:sys.boot_completed=1
    setprop persist.sys.usb.config adb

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

echo "=== 4. Clean old crash dumps and logs ==="
rm -f /cache/boot_all.txt /data/tombstones/* /data/anr/*
sync
umount /tmp/v
e2fsck -fn /dev/block/mapper/vendor | tail -n 3
e2fsck -fn /dev/block/mapper/system | tail -n 3
echo LIVE_FIXES_OK
