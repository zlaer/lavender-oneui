#!/system/bin/sh
set -e
mkdir -p /tmp/s /tmp/v
umount /tmp/s /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/system /tmp/s
mount -o rw /dev/block/mapper/vendor /tmp/v
if [ -f /tmp/v/etc/dolby/dax-default.xml ]; then
  mv /tmp/v/etc/dolby/dax-default.xml /tmp/v/etc/dolby/dax-default.xml.disabled
  echo "Renamed vendor dax-default.xml"
fi
cp /tmp/s/system/etc/audio_effects_common.conf /tmp/aec.tmp
awk '
  /^  (dap|dolby|dht|dlb_ht|spatializer|dlb_spatializer) \{/ { skip=1 }
  skip { print "#" $0; if ($0 ~ /^  \}/) skip=0; next }
  { print }
' /tmp/aec.tmp > /tmp/aec.new
cat /tmp/aec.new > /tmp/s/system/etc/audio_effects_common.conf
chown 0:0 /tmp/s/system/etc/audio_effects_common.conf
chmod 0644 /tmp/s/system/etc/audio_effects_common.conf
ls -laZ /tmp/s/system/etc/audio_effects_common.conf
grep -E 'dap|dolby|dht|spatializer' /tmp/s/system/etc/audio_effects_common.conf
rm -f /cache/boot_all.txt /data/boot_lc_main.txt /data/log/dumpstate_* /data/log/dump-tmp.*
sync
umount /tmp/s /tmp/v
e2fsck -fn /dev/block/mapper/system | tail -n 2
e2fsck -fn /dev/block/mapper/vendor | tail -n 2
echo DOLBY_OFF_OK
