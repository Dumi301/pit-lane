# Pit Lane app icon: a stopwatch with a checkered face. Drawn at 4x then downscaled.
import sys, math
from PIL import Image, ImageDraw, ImageFilter
S = 4096; k = S / 1024
RED = (232, 41, 33); CARBON = (9, 9, 10); WHITE = (240, 240, 238)
img = Image.new("RGB", (S, S), CARBON)
# soft top-down lift so the tile isn't flat black
lift = Image.new("L", (S, S), 0); ImageDraw.Draw(lift).ellipse([-S*.3, -S*.55, S*1.3, S*.75], fill=70)
img.paste((36, 36, 40), mask=lift.filter(ImageFilter.GaussianBlur(S * .12)))
d = ImageDraw.Draw(img)
cx, cy, R = S/2, S*0.545, 330*k          # dial centre and outer radius
ring = 62*k
# crown + side button
d.rounded_rectangle([cx-58*k, cy-R-118*k, cx+58*k, cy-R-48*k], 18*k, fill=RED)
d.rectangle([cx-26*k, cy-R-60*k, cx+26*k, cy-R+10*k], fill=RED)
a = math.radians(-45); bx, by = cx + (R+30*k)*math.sin(a), cy - (R+30*k)*math.cos(a)
btn = Image.new("L", (S, S), 0); ImageDraw.Draw(btn).rounded_rectangle([bx-34*k, by-42*k, bx+34*k, by+42*k], 14*k, fill=255)
img.paste(RED, mask=btn.rotate(45, center=(bx, by)))
d = ImageDraw.Draw(img)
# checkered face, clipped to the dial
face = Image.new("RGB", (S, S), CARBON); fd = ImageDraw.Draw(face)
n = 5; sq = 2*(R-ring) / n * 1.0001
x0, y0 = cx-(R-ring), cy-(R-ring)
for i in range(n):
    for j in range(n):
        if (i+j) % 2 == 0: fd.rectangle([x0+i*sq, y0+j*sq, x0+(i+1)*sq, y0+(j+1)*sq], fill=WHITE)
m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).ellipse([cx-R+ring, cy-R+ring, cx+R-ring, cy+R-ring], fill=255)
img.paste(face, mask=m)
# red ring, 3/4 lit like the session timer, dark track for the rest
d.ellipse([cx-R, cy-R, cx+R, cy+R], outline=(58, 20, 18), width=int(ring))
d.arc([cx-R, cy-R, cx+R, cy+R], -90, 180, fill=RED, width=int(ring))
for t in (180,):  # round the arc ends
    ex, ey = cx + (R-ring/2)*math.cos(math.radians(t)), cy + (R-ring/2)*math.sin(math.radians(t))
    d.ellipse([ex-ring/2, ey-ring/2, ex+ring/2, ey+ring/2], fill=RED)
img.resize((1024, 1024), Image.LANCZOS).save(sys.argv[1])
