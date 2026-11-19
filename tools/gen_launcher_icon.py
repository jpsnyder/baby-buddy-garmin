#!/usr/bin/env python3
"""Generate the Baby Buddy launcher icon as an RGBA PNG (stdlib only).

Usage: gen_launcher_icon.py [size] [out-path]
Defaults: 61px, resources/drawables/launcher_icon.png

Design: blue outer ring, white inner disc, blue center dot. Geometry scales
with size so the same script produces the per-device launcher sizes
(FR 255: 40, Venu 4 41mm: 54, Venu 4 45mm: 65, generic: 61).
"""
import struct
import sys
import zlib

size = int(sys.argv[1]) if len(sys.argv) > 1 else 61
out = sys.argv[2] if len(sys.argv) > 2 else "resources/drawables/launcher_icon.png"
SIZE = size
C = (SIZE - 1) / 2.0
BLUE = (43, 101, 162, 255)
WHITE = (255, 255, 255, 255)
CLEAR = (0, 0, 0, 0)
S = SIZE / 61.0  # scale factor vs. the original 61px design

def chunk(tag, data):
    payload = tag + data
    return struct.pack(">I", len(data)) + payload + struct.pack(">I", zlib.crc32(payload) & 0xFFFFFFFF)

rows = bytearray()
for y in range(SIZE):
    rows.append(0)  # PNG filter type 0 (None)
    for x in range(SIZE):
        r = ((x - C) ** 2 + (y - C) ** 2) ** 0.5
        if r <= 29.0 * S and 13.0 * S < r <= 28.0 * S:
            rows += bytes(BLUE)          # outer ring
        elif r <= 13.0 * S and r > 2.0 * S:
            rows += bytes(WHITE)         # white inner disc
        elif r <= 2.0 * S:
            rows += bytes(BLUE)          # center dot
        else:
            rows += bytes(CLEAR)         # transparent background

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(bytes(rows), 9))
png += chunk(b"IEND", b"")

with open(out, "wb") as f:
    f.write(png)
print("wrote %s (%d bytes)" % (out, len(png)))
