#!/bin/sh
# Makes Resources/AppIcon.icns from Resources/AppIcon.png (1024 px): every size macOS wants, each
# PNG compressed as small as it goes without changing a pixel, written into the .icns as it is
# (iconutil would compress them again, worse); 16 and 32 px at 1x are ARGB instead of PNG. build.sh uses the result; run this again after
# changing the icon. Needs Python 3 with Pillow (pip3 install pillow).
set -e
cd "$(dirname "$0")"
python3 - <<'PY'
import io, struct
from PIL import Image
master = Image.open('Resources/AppIcon.png').convert('RGBA')
# icns entry types, by pixel size (an @2x of 128 pt and up that is the 1x of the next, the same
# pixels, is stored once: macOS picks by pixels). 16 and 32 px at 1x are ARGB, as iconutil writes
# them: PNG in their older types, icp4 and icp5, is drawn as colored noise by some macOS decoders.
types = [('ic04', 16), ('ic05', 32), ('ic11', 32), ('ic12', 64), ('ic07', 128), ('ic08', 256),
         ('ic09', 512), ('ic10', 1024)]

def rle(b):
    """icns run-length coding: n < 128 is n + 1 literal bytes, n >= 128 repeats a byte n - 125 times"""
    out, lit, i = bytearray(), bytearray(), 0
    def flush():
        while lit:
            part = lit[:128]
            out.append(len(part) - 1)
            out.extend(part)
            del lit[:128]
    while i < len(b):
        n = 1
        while i + n < len(b) and n < 130 and b[i + n] == b[i]:
            n += 1
        if n >= 3:
            flush()
            out.extend((n + 125, b[i]))
        else:
            lit.extend(b[i:i + n])
        i += n
    flush()
    return bytes(out)

def argb(img):
    r, g, b, a = (c.tobytes() for c in img.split())
    return b'ARGB' + b''.join(rle(c) for c in (a, r, g, b))

def png(img):
    buf = io.BytesIO()
    img.save(buf, 'PNG', optimize=True, compress_level=9)
    return buf.getvalue()

chunks = b''
for kind, px in types:
    img = master.resize((px, px), Image.LANCZOS)
    data = argb(img) if kind in ('ic04', 'ic05') else png(img)
    chunks += kind.encode() + struct.pack('>I', len(data) + 8) + data
open('Resources/AppIcon.icns', 'wb').write(b'icns' + struct.pack('>I', len(chunks) + 8) + chunks)
PY
echo "made Resources/AppIcon.icns ($(du -h Resources/AppIcon.icns | cut -f1))"
