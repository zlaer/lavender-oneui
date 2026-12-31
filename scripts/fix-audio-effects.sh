#!/system/bin/sh
set -e
mkdir -p /tmp/v
umount /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/vendor /tmp/v
echo "=== matching lines before ==="
grep -niE 'spatial|dap' /tmp/v/etc/audio_effects.xml || true
cp /tmp/v/etc/audio_effects.xml /tmp/vae.tmp
sed -i \
  -e 's|\(<library name="spatializer"[^/]*/>\)|<!-- \1 -->|g' \
  -e 's|\(<effect name="spatializer"[^/]*/>\)|<!-- \1 -->|g' \
  -e 's|\(<library name="dap"[^/]*/>\)|<!-- \1 -->|g' \
  -e 's|\(<library name="gamedap"[^/]*/>\)|<!-- \1 -->|g' \
  -e 's|\(<effect name="dap"[^/]*/>\)|<!-- \1 -->|g' \
  -e 's|\(<effect name="gamedap"[^/]*/>\)|<!-- \1 -->|g' \
  /tmp/vae.tmp
cat /tmp/vae.tmp > /tmp/v/etc/audio_effects.xml
chown 0:0 /tmp/v/etc/audio_effects.xml
chmod 0644 /tmp/v/etc/audio_effects.xml
echo "=== matching lines after ==="
grep -niE 'spatial|dap' /tmp/v/etc/audio_effects.xml || true
rm -f /cache/boot_all.txt /data/boot_lc_main.txt /data/log/dumpstate_* /data/log/dump-tmp.* /data/tombstones/tombstone_*
sync
umount /tmp/v
e2fsck -fn /dev/block/mapper/vendor | tail -n 2
echo AUDIO_EFFECTS_FIXED
