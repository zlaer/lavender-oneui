#!/usr/bin/env python3
import struct

src = '/mnt/c/oneui-lavender/libwifi-hal.orig.so'
dst = '/mnt/c/oneui-lavender/libwifi-hal.patched.so'
d = bytearray(open(src, 'rb').read())

# Verify ELF PT_LOAD vaddr->offset for 0x54740..0x57428
e_phoff = struct.unpack_from('<Q', d, 32)[0]
e_phentsize, e_phnum = struct.unpack_from('<HH', d, 54)
def v2f(va):
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from('<IIQQQQQQ', d, off)
        if p_type == 1 and p_vaddr <= va < p_vaddr + p_filesz:
            return p_offset + (va - p_vaddr)
    raise ValueError(f'va {hex(va)} not mapped')

def patch(va, orig_hex, new_words):
    fo = v2f(va)
    orig = bytes.fromhex(orig_hex)
    assert bytes(d[fo:fo+len(orig)]) == orig, f'mismatch at {hex(va)} (fo={hex(fo)}): got {d[fo:fo+len(orig)].hex()}'
    raw = b''.join(struct.pack('<I', w) for w in new_words)
    d[fo:fo+len(raw)] = raw
    print(f'Patched {hex(va)} (fo={hex(fo)}): {len(raw)} bytes OK')

# 1. wifi_get_packet_filter_capabilities -> *ver=0, *max_len=0, return 0 (APF disabled)
patch(0x54740, 'ff8301d1', [
    0xb4000041,  # cbz x1, +8
    0xb900003f,  # str wzr, [x1]
    0xb4000042,  # cbz x2, +8
    0xb900005f,  # str wzr, [x2]
    0x2a1f03e0,  # mov w0, wzr
    0xd65f03c0,  # ret
])

# 2. wifi_read_packet_filter -> return -3 (WIFI_ERROR_NOT_SUPPORTED) immediately (no 10.24s timeout!)
patch(0x54b60, 'ff4302d1', [
    0x12800040,  # mov w0, #-3
    0xd65f03c0,  # ret
])

# 3. wifi_enable_packet_filter -> return 0 (no-op)
patch(0x57420, 'ffc301d1', [
    0x2a1f03e0,  # mov w0, wzr
    0xd65f03c0,  # ret
])

open(dst, 'wb').write(d)
print('Wrote', dst, len(d), 'bytes')
