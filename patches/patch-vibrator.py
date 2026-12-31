#!/usr/bin/env python3
import struct

orig = '/mnt/c/oneui-lavender/libvibratorservice.orig.so'
outp = '/mnt/c/oneui-lavender/libvibratorservice.patched.so'
data = bytearray(open(orig, 'rb').read())

e_shoff = struct.unpack_from('<Q', data, 40)[0]
e_shentsize, e_shnum, e_shstrndx = struct.unpack_from('<HHH', data, 58)
def read_sh(i):
    return struct.unpack_from('<IIQQQQIIQQ', data, e_shoff + i*e_shentsize)
shstr_off = read_sh(e_shstrndx)[4]
def get_name(off):
    end = data.index(b'\x00', shstr_off + off)
    return data[shstr_off+off:end].decode()
secs = {get_name(read_sh(i)[0]): (i, read_sh(i)) for i in range(e_shnum)}

rela_i, rela_s = secs['.rela.dyn']
rela_off, rela_sz = rela_s[4], rela_s[5]

def read_sleb(buf, pos):
    res = shift = 0
    while True:
        b = buf[pos]; pos += 1
        res |= (b & 0x7f) << shift; shift += 7
        if (b & 0x80) == 0:
            if shift < 64 and (b & 0x40): res |= -(1 << shift)
            return res, pos

def write_sleb(val):
    out = bytearray()
    while True:
        b = val & 0x7f; val >>= 7
        if (val == 0 and (b & 0x40) == 0) or (val == -1 and (b & 0x40) != 0):
            out.append(b); return out
        out.append(b | 0x80)

RELOC_GROUPED_BY_INFO = 1
RELOC_GROUPED_BY_OFFSET_DELTA = 2
RELOC_GROUPED_ADDEND = 4
RELOC_GROUP_HAS_ADDEND = 8

# Decode preserving original groups
pos = rela_off + 4
num_relocs, pos = read_sleb(data, pos)
offset, pos = read_sleb(data, pos)
base_offset = offset
addend = 0
remaining = num_relocs
relocs = []
while remaining > 0:
    grp_size, pos = read_sleb(data, pos)
    grp_flags, pos = read_sleb(data, pos)
    grp_off_delta = read_sleb(data, pos)[0] if (grp_flags & RELOC_GROUPED_BY_OFFSET_DELTA) else 0
    grp_info = 0
    if grp_flags & RELOC_GROUPED_BY_OFFSET_DELTA:
        pos -= len(write_sleb(grp_off_delta))
        grp_off_delta, pos = read_sleb(data, pos)
    if grp_flags & RELOC_GROUPED_BY_INFO:
        grp_info, pos = read_sleb(data, pos)
    if (grp_flags & RELOC_GROUP_HAS_ADDEND) and (grp_flags & RELOC_GROUPED_ADDEND):
        addend += read_sleb(data, pos)[0]
        # simpler: re-read below
    remaining -= grp_size
    break

# Clean full decode
pos = rela_off + 4
num_relocs, pos = read_sleb(data, pos)
offset, pos = read_sleb(data, pos)
base_offset = offset
addend = 0
rem = num_relocs
orig_groups = []
while rem > 0:
    gs, pos = read_sleb(data, pos)
    gf, pos = read_sleb(data, pos)
    god = 0
    if gf & RELOC_GROUPED_BY_OFFSET_DELTA: god, pos = read_sleb(data, pos)
    gi = 0
    if gf & RELOC_GROUPED_BY_INFO: gi, pos = read_sleb(data, pos)
    if (gf & RELOC_GROUP_HAS_ADDEND) and (gf & RELOC_GROUPED_ADDEND):
        d, pos = read_sleb(data, pos); addend += d
    elif not (gf & RELOC_GROUP_HAS_ADDEND):
        addend = 0
    items = []
    for _ in range(gs):
        if gf & RELOC_GROUPED_BY_OFFSET_DELTA: offset += god
        else:
            d, pos = read_sleb(data, pos); offset += d
        info = gi if (gf & RELOC_GROUPED_BY_INFO) else read_sleb(data, pos)[0]
        if not (gf & RELOC_GROUPED_BY_INFO):
            # redo pos cleanly
            pass
    # stop, use clean loop below
    break

def decode_all(buf, start):
    p = start + 4
    n, p = read_sleb(buf, p)
    off, p = read_sleb(buf, p)
    boff = off
    add = 0
    r = n
    grps = []
    while r > 0:
        gs, p = read_sleb(buf, p)
        gf, p = read_sleb(buf, p)
        god = 0
        if gf & RELOC_GROUPED_BY_OFFSET_DELTA: god, p = read_sleb(buf, p)
        gi = 0
        if gf & RELOC_GROUPED_BY_INFO: gi, p = read_sleb(buf, p)
        if (gf & RELOC_GROUP_HAS_ADDEND) and (gf & RELOC_GROUPED_ADDEND):
            d, p = read_sleb(buf, p); add += d
        elif not (gf & RELOC_GROUP_HAS_ADDEND):
            add = 0
        items = []
        for _ in range(gs):
            if gf & RELOC_GROUPED_BY_OFFSET_DELTA: off += god
            else:
                d, p = read_sleb(buf, p); off += d
            if gf & RELOC_GROUPED_BY_INFO: info = gi
            else: info, p = read_sleb(buf, p)
            if (gf & RELOC_GROUP_HAS_ADDEND) and not (gf & RELOC_GROUPED_ADDEND):
                d, p = read_sleb(buf, p); add += d
            items.append((off, info, add))
        grps.append((gf, items))
        r -= gs
    return n, boff, grps, p - start

num_relocs, boff, orig_groups, consumed = decode_all(data, rela_off)
print(f"Decoded {num_relocs} relocs in {len(orig_groups)} groups, {consumed}/{rela_sz} bytes")

R_AARCH64_RELATIVE = 1027
THUNK_VA = 0x2f700
TARGETS = {0x312f8, 0x314e8}

# Remove targets from original groups (checking exact match), append 1 tiny RELATIVE group
all_items = [it for _, its in orig_groups for it in its]
for off, info, add in all_items:
    if off not in TARGETS and (info >> 32) == 110:
        raise RuntimeError(f"Other ref to sym 110 at {hex(off)}!")
found = [it for it in all_items if it[0] in TARGETS]
assert len(found) == 2, f"Expected 2 targets, found {found}"
for it in found:
    print("  REMOVING:", hex(it[0]), "sym=", it[1]>>32, "type=", it[1]&0xffffffff, "add=", hex(it[2]))

# Optimal encoder: check original group sizes & also test per-group info sorting
def encode_grouped(items, boff=None):
    # Separate by (has_addend, info) when count >= 2, else loose
    groups = []
    by_ih = {}
    for off, info, add in items:
        by_ih.setdefault((add != 0, info), []).append((off, info, add))
    # Groups with same info & addend==0 and count >= 2
    loose_z = []
    loose_nz = []
    for (ha, info), lst in sorted(by_ih.items(), key=lambda kv: (-len(kv[1]), kv[0])):
        lst.sort()
        if not ha and len(lst) >= 2:
            groups.append((RELOC_GROUPED_BY_INFO, lst))
        elif ha and len(lst) >= 2 and len(set(x[2] for x in lst)) == 1:
            groups.append((RELOC_GROUPED_BY_INFO | RELOC_GROUP_HAS_ADDEND | RELOC_GROUPED_ADDEND, lst))
        elif ha and len(lst) >= 2:
            groups.append((RELOC_GROUPED_BY_INFO | RELOC_GROUP_HAS_ADDEND, lst))
        elif not ha:
            loose_z.extend(lst)
        else:
            loose_nz.extend(lst)
    if loose_z:
        loose_z.sort()
        groups.append((0, loose_z))
    if loose_nz:
        loose_nz.sort()
        groups.append((RELOC_GROUP_HAS_ADDEND, loose_nz))
    # Order groups to minimize offset delta jumps (sort by first offset)
    groups.sort(key=lambda g: g[1][0][0])
    # Emit
    if boff is None: boff = groups[0][1][0][0]
    buf = bytearray(b'APS2')
    buf += write_sleb(len(items))
    buf += write_sleb(boff)
    off = boff
    add = 0
    for gf, lst in groups:
        # Check if constant offset delta inside lst
        if len(lst) >= 3:
            ds = [lst[k][0] - (lst[k-1][0] if k > 0 else off) for k in range(len(lst))]
            if len(set(ds)) == 1:
                gf |= RELOC_GROUPED_BY_OFFSET_DELTA
        buf += write_sleb(len(lst))
        buf += write_sleb(gf)
        if gf & RELOC_GROUPED_BY_OFFSET_DELTA:
            buf += write_sleb(lst[0][0] - off)
        if gf & RELOC_GROUPED_BY_INFO:
            buf += write_sleb(lst[0][1])
        if (gf & RELOC_GROUP_HAS_ADDEND) and (gf & RELOC_GROUPED_ADDEND):
            buf += write_sleb(lst[0][2] - add); add = lst[0][2]
        elif not (gf & RELOC_GROUP_HAS_ADDEND):
            add = 0
        for roff, rinfo, radd in lst:
            if not (gf & RELOC_GROUPED_BY_OFFSET_DELTA):
                buf += write_sleb(roff - off)
            off = roff
            if not (gf & RELOC_GROUPED_BY_INFO):
                buf += write_sleb(rinfo)
            if (gf & RELOC_GROUP_HAS_ADDEND) and not (gf & RELOC_GROUPED_ADDEND):
                buf += write_sleb(radd - add); add = radd
    return buf

new_items = [it for it in all_items if it[0] not in TARGETS]
new_items.append((0x312f8, R_AARCH64_RELATIVE, THUNK_VA))
new_items.append((0x314e8, R_AARCH64_RELATIVE, THUNK_VA))

enc = encode_grouped(new_items)
print(f"Re-encoded compact APS2: {len(enc)} bytes (available: {rela_sz} bytes)")
# Sanity round-trip verify!
vn, vboff, vgrps, vcons = decode_all(enc, 0)
assert vn == len(new_items) and vcons == len(enc)
vset = sorted(it for _, its in vgrps for it in its)
assert vset == sorted(new_items), "Round-trip mismatch!"
print("Round-trip APS2 verify: PERFECT!")
assert len(enc) <= rela_sz, f"Too big: {len(enc)} > {rela_sz}"

# Write APS2 + pad + update sh_size + DT_ANDROID_RELASZ
data[rela_off:rela_off+rela_sz] = enc + b'\x00'*(rela_sz - len(enc))
struct.pack_into('<Q', data, e_shoff + rela_i * e_shentsize + 32, len(enc))
dyn_i, dyn_s = secs['.dynamic']
for p in range(dyn_s[4], dyn_s[4] + dyn_s[5], 16):
    tag, val = struct.unpack_from('<qQ', data, p)
    if tag == 0x60000012:
        print(f"DT_ANDROID_RELASZ: {hex(val)} -> {hex(len(enc))}")
        struct.pack_into('<Q', data, p + 8, len(enc))

# Write 20-byte ARM64 thunk at 0x2f700
immlo = (2 & 3) << 29
immhi = ((2 >> 2) & 0x7ffff) << 5
adrp = 0x90000000 | immlo | immhi | 16
ldr = 0xf9400000 | ((0x258 // 8) << 10) | (16 << 5) | 16
thunk = struct.pack('<5I', 0xd503245f, 0xd100a000, adrp, ldr, 0xd61f0200)
assert data[THUNK_VA:THUNK_VA+len(thunk)] == b'\x00'*len(thunk)
data[THUNK_VA:THUNK_VA+len(thunk)] = thunk

# Grow PT_LOAD (PF_R|PF_X) by 0x20
e_phoff = struct.unpack_from('<Q', data, 32)[0]
e_phentsize, e_phnum = struct.unpack_from('<HH', data, 54)
for i in range(e_phnum):
    po = e_phoff + i * e_phentsize
    pt, pf, _, _, _, fsz, msz, _ = struct.unpack_from('<IIQQQQQQ', data, po)
    if pt == 1 and pf == 5:
        print(f"PT_LOAD[{i}] (R E): filesz/memsz {hex(fsz)} -> {hex(fsz + 0x20)}")
        struct.pack_into('<Q', data, po + 32, fsz + 0x20)
        struct.pack_into('<Q', data, po + 40, msz + 0x20)

# Expand .plt section header sh_size by 0x20 so llvm-objdump sees the thunk cleanly
plt_i, plt_s = secs['.plt']
struct.pack_into('<Q', data, e_shoff + plt_i * e_shentsize + 32, plt_s[5] + 0x20)

# Mark .dynsym[110] GLOBAL defined in .plt (16) at THUNK_VA (no reloc references it anymore, no UND left!)
ds_i, ds_s = secs['.dynsym']
so = ds_s[4] + 110 * 24
st_name = struct.unpack_from('<I', data, so)[0]
struct.pack_into('<IBBHQQ', data, so, st_name, 0x12, 0, plt_i, THUNK_VA, 20)

open(outp, 'wb').write(data)
print("WROTE:", outp)
