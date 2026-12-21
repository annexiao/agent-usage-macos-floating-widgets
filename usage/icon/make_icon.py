# Usage app icon: two white bars as in the widget (used = solid from the left, left over = hollow)
# on an orange-to-pink rounded square. Same grid as the Audio Switcher icon.
# Optional: the build uses the committed Usage.icns. To redraw it (needs Pillow: python3 -m pip install pillow):
# cd usage/icon && python3 make_icon.py && iconutil -c icns Usage.iconset
import os
from PIL import Image, ImageDraw

S = 4096
u = S / 1024
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
x0, y0, x1, y1 = 100*u, 100*u, 924*u, 924*u
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
top, bot = (251, 146, 60), (219, 39, 119)          # orange at top, pink at bottom
for y in range(S):
    t = y / S
    gd.line([(0, y), (S, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)) + (255,))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([x0, y0, x1, y1], radius=185*u, fill=255)
img.paste(grad, (0, 0), mask)

d = ImageDraw.Draw(img)
left, right, h, r, line = 210*u, 814*u, 120*u, 60*u, 22*u
for cy, used in ((395*u, 0.33), (629*u, 0.62)):
    box = [left, cy - h/2, right, cy + h/2]
    d.rounded_rectangle(box, radius=r, outline=(255, 255, 255, 255), width=int(line))
    d.rounded_rectangle([left, cy - h/2, left + (right - left) * used, cy + h/2], radius=r, fill=(255, 255, 255, 255))

img.resize((1024, 1024), Image.LANCZOS).save("icon_1024.png")
os.makedirs("Usage.iconset", exist_ok=True)
base = Image.open("icon_1024.png")
for sz in (16, 32, 128, 256, 512):
    base.resize((sz, sz), Image.LANCZOS).save(f"Usage.iconset/icon_{sz}x{sz}.png")
    base.resize((sz*2, sz*2), Image.LANCZOS).save(f"Usage.iconset/icon_{sz}x{sz}@2x.png")
