#!/usr/bin/env python3
# Builds a switchroot initramfs with text boot output: replaces bin/ply-image in the cpio (newc) archive with the ply-image-text script.
# The archive is edited as a stream, without unpacking (keeps /dev nodes, owners and permissions). The u-boot wrapper (legacy uImage)
# is recalculated. Usage: python3 -I make-text-initramfs.py <initramfs from bootstack> <ply-image-text> <output>
import gzip, struct, sys, time, zlib

src, script_path, out = sys.argv[1:4]
raw = open(src, "rb").read()
hdr = raw[:64]
magic, _hcrc, _t, size, load, ep, _dcrc, os_, arch, typ, comp = struct.unpack(">IIIIIIIBBBB", hdr[:32])
name = hdr[32:64]
assert magic == 0x27051956 and comp == 1, "expected a gzip uImage"
cpio = gzip.decompress(raw[64:64 + size])
script = open(script_path, "rb").read()

def pad4(n):
    return (4 - n % 4) % 4

outbuf, pos, replaced = bytearray(), 0, False
while True:
    h = cpio[pos:pos + 110]
    assert h[:6] in (b"070701", b"070702"), "not a newc cpio at offset %d" % pos
    f = [int(h[6 + 8 * i:14 + 8 * i], 16) for i in range(13)]
    namesize, filesize = f[11], f[6]
    nstart = pos + 110
    fname = cpio[nstart:nstart + namesize - 1]
    dstart = nstart + namesize + pad4(110 + namesize)
    data = cpio[dstart:dstart + filesize]
    nxt = dstart + filesize + pad4(filesize)
    if fname in (b"bin/ply-image", b"./bin/ply-image"):
        data = script
        f[6] = len(data)
        f[1] = 0o100755          # regular file rwxr-xr-x
        replaced = True
    hh = h[:6] + b"".join(b"%08X" % v for v in f)
    outbuf += hh + cpio[nstart:nstart + namesize] + b"\0" * pad4(110 + namesize) + data + b"\0" * pad4(len(data))
    pos = nxt
    if fname == b"TRAILER!!!":
        break
outbuf += b"\0" * pad4(len(outbuf))
assert replaced, "bin/ply-image not found"

payload = gzip.compress(bytes(outbuf), compresslevel=9, mtime=0)
dcrc = zlib.crc32(payload) & 0xffffffff
h0 = struct.pack(">IIIIIIIBBBB", magic, 0, int(time.time()), len(payload), load, ep, dcrc, os_, arch, typ, comp) + name
hcrc = zlib.crc32(h0) & 0xffffffff
h1 = struct.pack(">IIIIIIIBBBB", magic, hcrc, int(time.time()), len(payload), load, ep, dcrc, os_, arch, typ, comp) + name
open(out, "wb").write(h1 + payload)
print("ok: %s (%d bytes), ply-image replaced" % (out, len(h1) + len(payload)))
