"""Render PNG -> app JPG: lift the blacks to the app's carbon and fade the frame edges into it, so the
picture has no visible border on the page.   python3 art/post.py <in.png> <out.jpg> [width]"""
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

CARBON = (9, 9, 10)                          # Theme.carbon (0.035, 0.035, 0.04) in 8-bit sRGB
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
if len(sys.argv) > 3:
    w = int(sys.argv[3]); im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
bg = Image.new("RGB", im.size, CARBON)
im = ImageChops.lighter(im, bg)              # nothing darker than the page
W, H = im.size; m = round(min(W, H) * 0.07)  # fade band: ~7% of the short side
mask = Image.new("L", im.size, 0)
ImageDraw.Draw(mask).rectangle((m, m, W - m, H - m), fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(m / 2))
Image.composite(im, bg, mask).save(dst, quality=88, optimize=True, progressive=True)
