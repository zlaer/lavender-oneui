#!/system/bin/sh
set -e
mkdir -p /tmp/v
umount /tmp/v 2>/dev/null || true
mount -o rw /dev/block/mapper/vendor /tmp/v
cp /tmp/v/etc/vintf/manifest.xml /tmp/vm.tmp
awk '
  /<hal format="hidl">/ { buf=$0; in_h=1; next }
  in_h {
    buf = buf "\n" $0
    if (/<\/hal>/) {
      if (buf ~ /android\.hardware\.soundtrigger/) {
        print "<!-- DISABLED soundtrigger (no 32-bit audio.service)"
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
grep -n -C 2 'soundtrigger' /tmp/v/etc/vintf/manifest.xml
rm -f /cache/boot_all.txt /data/boot_lc_main.txt /data/log/dumpstate_* /data/log/dump-tmp.*
sync
umount /tmp/v
e2fsck -fn /dev/block/mapper/vendor | tail -n 2
echo SOUNDTRIGGER_OFF_OK
