"""Re-save every texture in a .usdz as plain 8-bit RGB or RGBA PNG, in place.

Some source models carry 1-bit, palette, grey+alpha or ICC/gamma-tagged PNGs. SceneKit maps a few of those
to no Metal pixel format and aborts on the first draw (seen with the ZX-6R and Brutale 1000).
Run with system python3 + Pillow after `garage.py ... export`:  python3 art/usdz_clean.py PitLane/Models/zx6r.usdz
"""
import io, struct, sys, zipfile
from PIL import Image


def plain(data):
    im = Image.open(io.BytesIO(data))
    alpha = im.mode in ("RGBA", "LA", "PA") or (im.mode == "P" and "transparency" in im.info)
    im = im.convert("RGBA" if alpha else "RGB")
    out = io.BytesIO()
    im.save(out, "PNG", optimize=True)        # fresh file: no gAMA / iCCP chunks
    return out.getvalue()


def write_usdz(path, files):
    """USDZ = uncompressed zip, every file's data 64-byte aligned (padding in an extra field, like usdzip)."""
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as z:
        for name, data in files:
            zi = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            start = z.fp.tell() + 30 + len(name.encode()) + 4
            pad = -start % 64
            zi.extra = struct.pack("<HH", 0x1986, pad) + b"\0" * pad
            z.writestr(zi, data)


def check(path):
    with zipfile.ZipFile(path) as z:
        for i in z.infolist():
            assert i.compress_type == zipfile.ZIP_STORED, i.filename
            data_at = i.header_offset + 30 + len(i.filename.encode()) + len(i.extra)
            assert data_at % 64 == 0, (i.filename, data_at)
            if i.filename.endswith(".png"):
                assert Image.open(io.BytesIO(z.read(i))).mode in ("RGB", "RGBA"), i.filename


for path in sys.argv[1:]:
    with zipfile.ZipFile(path) as z:
        files = [(i.filename, z.read(i)) for i in z.infolist()]     # keeps the .usdc first, as USDZ requires
    write_usdz(path, [(n, plain(d) if n.lower().endswith(".png") else d) for n, d in files])
    check(path)
    print("clean:", path)
