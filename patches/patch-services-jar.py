#!/usr/bin/env python3
import zipfile, struct, hashlib, zlib

orig_jar = '/mnt/c/oneui-lavender/services.orig.jar'
out_jar = '/mnt/c/oneui-lavender/services.patched.jar'

def uleb(buf, p):
    res = sh = 0
    while True:
        b = buf[p]; p += 1
        res |= (b & 0x7f) << sh
        if not (b & 0x80): return res, p
        sh += 7

def patch_dex(d):
    d = bytearray(d)
    # 1. HealthRegCallbackAidl.onRegistration: skip registerCallback/update when ISehHealth (v6) is null
    coff = 0x810958
    pos = coff + 16 + 0x1e * 2
    before = bytes(d[pos:pos+4])
    print("onRegistration +01e before:", before.hex())
    assert before == bytes.fromhex('39000300'), f"Unexpected bytes: {before.hex()}"
    d[pos+1] = 0x06
    print("onRegistration +01e after :", bytes(d[pos:pos+4]).hex())

    # 2. BatteryService.onStart: fetch real HealthInfo + initialize SehHealthInfo & mLastSehHealthInfo
    #    (eliminates 60s ISehHealth callback deadlock AND all HealthInfo/SehHealthInfo NPEs!)
    bcoff = 0x251cf8
    bpos = bcoff + 16 + 0x24 * 2
    bbefore = bytes(d[bpos:bpos+4])
    print("BatteryService.onStart +024 before:", bbefore.hex())
    assert bbefore == bytes.fromhex('39054000'), f"Unexpected BatteryService bytes: {bbefore.hex()}"
    stub = bytes.fromhex(
        '54a5f925' +      # 0x24: iget-object v5, v10, BatteryService.mHealthServiceWrapper
        '6e1067c90500' +  # 0x26: invoke-virtual {v5}, HealthServiceWrapper.getHealthInfo()
        '0c05' +          # 0x29: move-result-object v5
        '39050b00' +      # 0x2a: if-nez v5, +0x35
        '22052e05' +      # 0x2c: new-instance v5, android.hardware.health.HealthInfo
        '701090160500' +  # 0x2e: invoke-direct {v5}, HealthInfo.<init>()
        '13063200' +      # 0x31: const/16 v6, 50
        '5956ef03' +      # 0x33: iput v6, v5, HealthInfo.batteryLevel
        '5ba5f825' +      # 0x35: iput-object v5, v10, BatteryService.mHealthInfo
        '2206a635' +      # 0x37: new-instance v6, vendor.samsung.hardware.health.SehHealthInfo
        '701001fe0600' +  # 0x39: invoke-direct {v6}, SehHealthInfo.<init>()
        '5b6572a9' +      # 0x3c: iput-object v5, v6, SehHealthInfo.aospHealthInfo
        '5ba64e26' +      # 0x3e: iput-object v6, v10, BatteryService.mSehHealthInfo
        '5ba61c26' +      # 0x40: iput-object v6, v10, BatteryService.mLastSehHealthInfo
        '2822'            # 0x42: goto +0x64 (monitor-exit v0)
    )
    assert len(stub) == (0x43 - 0x24) * 2
    d[bpos:bpos+len(stub)] = stub
    print("BatteryService.onStart +024..+043 patched with real HealthInfo + SehHealthInfo!")

    # 3. SystemServer.startOtherServices: skip KnoxGuard (waits forever for ISehKg/default)
    #    +106f: 3903 2200 (if-nez v3, +1091 [StartConnectivityService]) -> 2822 0000 (goto +1091; nop)
    kpos = 0x2ac00e - 4
    kbefore = bytes(d[kpos:kpos+4])
    print("StartKnoxGuard +106f before:", kbefore.hex())
    assert kbefore == bytes.fromhex('39032200'), f"Unexpected StartKnoxGuard bytes: {kbefore.hex()}"
    d[kpos:kpos+4] = bytes.fromhex('28220000')
    print("StartKnoxGuard +106f after :", bytes(d[kpos:kpos+4]).hex())

    # 4. GnssLocationProviderSec.<init>: nop registerReceiver for removed sdhms protected broadcast (ISSUE_TRACKER_ONOFF)
    gpos = 0x8c4b04
    gbefore = bytes(d[gpos:gpos+6])
    print("GnssLocationProviderSec +01b2 before:", gbefore.hex())
    assert gbefore == bytes.fromhex('6e303b0acb0a'), f"Unexpected GNSS bytes: {gbefore.hex()}"
    d[gpos:gpos+6] = b'\x00' * 6
    print("GnssLocationProviderSec +01b2 after :", bytes(d[gpos:gpos+6]).hex())

    # Check sehWriteEnableToParam (+000..+016) to make sure it already null-checks mLastSehService
    scoff = 0x811294
    print("sehWriteEnableToParam +000..+01c:", bytes(d[scoff+16:scoff+16+0x1c*2]).hex())

    # Recompute DEX SHA-1 (offset 12..32 over d[32:]) and Adler32 (offset 8..12 over d[12:])
    sha1 = hashlib.sha1(d[32:]).digest()
    d[12:32] = sha1
    adler = zlib.adler32(d[12:]) & 0xffffffff
    struct.pack_into('<I', d, 8, adler)
    print(f"New DEX Adler32: {hex(adler)}  SHA-1: {sha1.hex()}")
    return bytes(d)

# Write 4-byte aligned ZIP preserving compression type and metadata
def write_aligned_zip(src_path, dst_path, replacements):
    with zipfile.ZipFile(src_path, 'r') as zin, open(dst_path, 'wb') as out:
        central = []
        for info in zin.infolist():
            raw = replacements.get(info.filename, zin.read(info.filename))
            ctype = info.compress_type
            if ctype == zipfile.ZIP_DEFLATED:
                comp = zlib.compressobj(level=6, wbits=-zlib.MAX_WBITS)
                data = comp.compress(raw) + comp.flush()
            else:
                data = raw
            crc = zlib.crc32(raw) & 0xffffffff
            fn_bytes = info.filename.encode('utf-8')
            local_off = out.tell()
            # 4-byte align uncompressed file data (required for .dex mmap on Android!)
            extra = b''
            if ctype == zipfile.ZIP_STORED:
                data_start = local_off + 30 + len(fn_bytes)
                pad = (4 - (data_start % 4)) % 4
                if pad:
                    extra = b'\x00' * pad
            lh = struct.pack('<IHHHHHIIIHH',
                0x04034b50, info.extract_version, info.flag_bits & ~0x08,
                ctype, info.date_time[3]<<11 | info.date_time[4]<<5 | info.date_time[5]//2,
                (info.date_time[0]-1980)<<9 | info.date_time[1]<<5 | info.date_time[2],
                crc, len(data), len(raw), len(fn_bytes), len(extra))
            out.write(lh + fn_bytes + extra + data)
            if ctype == zipfile.ZIP_STORED:
                assert (out.tell() - len(data)) % 4 == 0, f"Misaligned {info.filename}!"
            central.append((info, fn_bytes, crc, len(data), len(raw), ctype, local_off))
        cd_off = out.tell()
        for info, fn_bytes, crc, csz, usz, ctype, local_off in central:
            ch = struct.pack('<IHHHHHHIIIHHHHHII',
                0x02014b50, info.create_version, info.extract_version, info.flag_bits & ~0x08,
                ctype, info.date_time[3]<<11 | info.date_time[4]<<5 | info.date_time[5]//2,
                (info.date_time[0]-1980)<<9 | info.date_time[1]<<5 | info.date_time[2],
                crc, csz, usz, len(fn_bytes), 0, 0, 0,
                info.internal_attr, info.external_attr, local_off)
            out.write(ch + fn_bytes)
        cd_sz = out.tell() - cd_off
        eocd = struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, len(central), len(central), cd_sz, cd_off, 0)
        out.write(eocd)

with zipfile.ZipFile(orig_jar, 'r') as zf:
    new_dex = patch_dex(zf.read('classes.dex'))

write_aligned_zip(orig_jar, out_jar, {'classes.dex': new_dex})

# Verify written zip & alignment
with zipfile.ZipFile(out_jar, 'r') as zf:
    bad = zf.testzip()
    assert bad is None, f"ZIP test failed on {bad}"
    print(f"ZIP verify OK! entries={len(zf.infolist())}")
    d2 = zf.read('classes.dex')
    assert d2[0x810958+16+0x1e*2+1] == 0x06
    assert hashlib.sha1(d2[32:]).digest() == d2[12:32]
    assert (zlib.adler32(d2[12:]) & 0xffffffff) == struct.unpack_from('<I', d2, 8)[0]
    print("DEX patch + SHA-1 + Adler32 verify: PERFECT!")
