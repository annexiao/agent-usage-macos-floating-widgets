# Audio switcher app icon: white headphones + a two-way arrow badge ("switch where sound goes").
# Drawn at 4x and downsampled for clean edges. Optional: the build uses the committed Audio.icns.
# To redraw it (needs Pillow: python3 -m pip install pillow):
# cd audio-switcher/icon && python3 make_icon.py && iconutil -c icns Audio.iconset
from PIL import Image, ImageDraw
S = 4096                      # supersampled canvas (final 1024)
u = S / 1024                  # 1 unit = 1px of the final 1024 icon
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

# macOS icon grid: 824px rounded square centered in 1024, corner radius ~185
x0, y0, x1, y1 = 100*u, 100*u, 924*u, 924*u
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
top, bot = (99, 102, 241), (79, 70, 229)       # indigo, light at top
for y in range(S):
    t = y / S
    gd.line([(0, y), (S, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)) + (255,))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([x0, y0, x1, y1], radius=185*u, fill=255)
img.paste(grad, (0, 0), mask)

d = ImageDraw.Draw(img)
W = (255, 255, 255, 255)
# headband: thick arc
cx, cy, r, w = 512*u, 540*u, 250*u, 62*u
d.arc([cx-r, cy-r, cx+r, cy+r], start=180, end=360, fill=W, width=int(w))
# arc ends extend down to the cups
d.rectangle([cx-r, cy, cx-r+w, cy+70*u], fill=W)
d.rectangle([cx+r-w, cy, cx+r, cy+70*u], fill=W)
# ear cups
cw, ch = 120*u, 210*u
d.rounded_rectangle([cx-r-30*u, cy+20*u, cx-r-30*u+cw, cy+20*u+ch], radius=50*u, fill=W)
d.rounded_rectangle([cx+r+30*u-cw, cy+20*u, cx+r+30*u, cy+20*u+ch], radius=50*u, fill=W)

# switch badge: amber circle with two opposite arrows, bottom-right
bx, by, br = 720*u, 735*u, 135*u
d.ellipse([bx-br-14*u, by-br-14*u, bx+br+14*u, by+br+14*u], fill=(79, 70, 229, 255))   # ring cut-out
d.ellipse([bx-br, by-br, bx+br, by+br], fill=(251, 191, 36, 255))
A = (55, 48, 163, 255)
lw, hl = 22*u, 46*u
# upper arrow pointing right
d.line([(bx-70*u, by-34*u), (bx+60*u, by-34*u)], fill=A, width=int(lw))
d.polygon([(bx+80*u, by-34*u), (bx+80*u-hl, by-34*u-hl*0.8), (bx+80*u-hl, by-34*u+hl*0.8)], fill=A)
# lower arrow pointing left
d.line([(bx-60*u, by+34*u), (bx+70*u, by+34*u)], fill=A, width=int(lw))
d.polygon([(bx-80*u, by+34*u), (bx-80*u+hl, by+34*u-hl*0.8), (bx-80*u+hl, by+34*u+hl*0.8)], fill=A)

img.resize((1024, 1024), Image.LANCZOS).save("icon_1024.png")

# .iconset for iconutil
import os
os.makedirs("Audio.iconset", exist_ok=True)
base = Image.open("icon_1024.png")
for sz in (16, 32, 128, 256, 512):
    base.resize((sz, sz), Image.LANCZOS).save(f"Audio.iconset/icon_{sz}x{sz}.png")
    base.resize((sz*2, sz*2), Image.LANCZOS).save(f"Audio.iconset/icon_{sz}x{sz}@2x.png")

# contact sheet: real sizes on light and dark grounds
sheet = Image.new("RGBA", (900, 420), (0, 0, 0, 0))
for row, bg in enumerate([(246, 244, 240, 255), (30, 30, 32, 255)]):
    ImageDraw.Draw(sheet).rectangle([0, row*210, 900, row*210+210], fill=bg)
    x = 20
    for sz in (180, 128, 64, 32, 16):
        sheet.alpha_composite(base.resize((sz, sz), Image.LANCZOS), (x, row*210 + (210-sz)//2))
        x += sz + 40
sheet.save("contact_sheet.png")
print("ok")
