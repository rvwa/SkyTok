# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# SkyTok's regular gifts and the Sky-token coin, drawn flat with soft shading (owner 06.12: «обычные подарки сам делай»).
import math, sys
from PIL import Image, ImageDraw, ImageFilter

OUT = sys.argv[1]
S = 2048          # drawn big, saved at 512

def canvas(): return Image.new("RGBA", (S, S), (0, 0, 0, 0))
def save(img, name): img.resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}.png")

def vgrad(size, top, bottom):
    w, h = size
    g = Image.new("RGBA", size)
    px = g.load()
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(4))
        for x in range(w): px[x, y] = c
    return g

def fill_shape(img, mask, top, bottom):
    g = vgrad(img.size, top, bottom)
    img.paste(g, (0, 0), mask)

def shadow(img, mask, off=(0, 40), blur=60, alpha=90):
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    m = mask.filter(ImageFilter.GaussianBlur(blur))
    m = m.point(lambda v: v * alpha // 255)
    sh.putalpha(m)
    base = Image.new("RGBA", img.size, (0, 0, 0, 0))
    base.paste(sh, off, sh)
    return Image.alpha_composite(base, img)

def heart_mask(cx, cy, r):
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    pts = []
    for i in range(720):
        t = 2 * math.pi * i / 720
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * r / 17, cy + y * r / 17))
    d.polygon(pts, fill=255)
    return m

def gloss(img, box, alpha=70):
    g = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse(box, fill=(255, 255, 255, alpha))
    g = g.filter(ImageFilter.GaussianBlur(30))
    return Image.alpha_composite(img, g)

# 1. heart with a bow
img = canvas()
m = heart_mask(S / 2, S * 0.56, S * 0.40)
fill_shape(img, m, (255, 120, 160, 255), (214, 40, 92, 255))
img = gloss(img, (S * 0.20, S * 0.44, S * 0.36, S * 0.60), 70)
d = ImageDraw.Draw(img)
bow = (255, 232, 120, 255); bow2 = (226, 170, 40, 255)
cx, cy = S * 0.5, S * 0.33
d.polygon([(cx, cy), (cx - S * 0.20, cy - S * 0.12), (cx - S * 0.22, cy + S * 0.10)], fill=bow)
d.polygon([(cx, cy), (cx + S * 0.20, cy - S * 0.12), (cx + S * 0.22, cy + S * 0.10)], fill=bow)
d.polygon([(cx - S * 0.03, cy), (cx - S * 0.12, cy + S * 0.24), (cx - S * 0.05, cy + S * 0.20)], fill=bow2)
d.polygon([(cx + S * 0.03, cy), (cx + S * 0.12, cy + S * 0.24), (cx + S * 0.05, cy + S * 0.20)], fill=bow2)
d.ellipse((cx - S * 0.055, cy - S * 0.055, cx + S * 0.055, cy + S * 0.055), fill=bow2)
img = shadow(img, img.split()[3])
save(img, "heart")

# 2. birthday cake
img = canvas(); d = ImageDraw.Draw(img)
def tier(x0, y0, x1, y1, top, bot, icing):
    m = Image.new("L", (S, S), 0); md = ImageDraw.Draw(m)
    md.rounded_rectangle((x0, y0, x1, y1), radius=int(S * 0.05), fill=255)
    fill_shape(img, m, top, bot)
    dr = ImageDraw.Draw(img)
    w = x1 - x0; n = 6
    for i in range(n):
        ex = x0 + w * (i + 0.5) / n
        dr.ellipse((ex - w / n / 2, y0 - S * 0.02, ex + w / n / 2, y0 + S * 0.09), fill=icing)
    dr.rectangle((x0 + S * 0.01, y0 - S * 0.02, x1 - S * 0.01, y0 + S * 0.04), fill=icing)
tier(S * 0.16, S * 0.58, S * 0.84, S * 0.86, (250, 196, 140, 255), (210, 140, 80, 255), (255, 240, 246, 255))
tier(S * 0.27, S * 0.38, S * 0.73, S * 0.60, (255, 160, 190, 255), (230, 100, 140, 255), (255, 250, 252, 255))
d = ImageDraw.Draw(img)
for i, x in enumerate([0.38, 0.5, 0.62]):
    xx = S * x
    d.rounded_rectangle((xx - S * 0.018, S * 0.24, xx + S * 0.018, S * 0.38), radius=int(S * 0.01), fill=[(120, 190, 255, 255), (255, 210, 90, 255), (140, 220, 150, 255)][i])
    fl = Image.new("RGBA", (S, S), (0, 0, 0, 0)); fd = ImageDraw.Draw(fl)
    fd.ellipse((xx - S * 0.03, S * 0.15, xx + S * 0.03, S * 0.24), fill=(255, 190, 60, 255))
    fd.ellipse((xx - S * 0.015, S * 0.18, xx + S * 0.015, S * 0.235), fill=(255, 245, 190, 255))
    img = Image.alpha_composite(img, fl.filter(ImageFilter.GaussianBlur(3)))
    d = ImageDraw.Draw(img)
for i in range(9):
    x = S * (0.22 + i * 0.07); y = S * (0.74 + (i % 2) * 0.05)
    d.ellipse((x - S * 0.012, y - S * 0.012, x + S * 0.012, y + S * 0.012), fill=[(255, 255, 255, 220), (255, 120, 160, 230), (120, 190, 255, 230)][i % 3])
img = shadow(img, img.split()[3])
save(img, "cake")

# 3. teddy bear
img = canvas()
brown_t, brown_b = (205, 150, 100, 255), (150, 98, 60, 255)
def blob(box):
    m = Image.new("L", (S, S), 0); ImageDraw.Draw(m).ellipse(box, fill=255); return m
for box in [(S * 0.24, S * 0.52, S * 0.76, S * 0.92), (S * 0.14, S * 0.60, S * 0.34, S * 0.80), (S * 0.66, S * 0.60, S * 0.86, S * 0.80),
            (S * 0.26, S * 0.80, S * 0.44, S * 0.95), (S * 0.56, S * 0.80, S * 0.74, S * 0.95),
            (S * 0.20, S * 0.12, S * 0.38, S * 0.30), (S * 0.62, S * 0.12, S * 0.80, S * 0.30), (S * 0.24, S * 0.16, S * 0.76, S * 0.62)]:
    fill_shape(img, blob(box), brown_t, brown_b)
d = ImageDraw.Draw(img)
light = (238, 205, 165, 255)
for box in [(S * 0.25, S * 0.17, S * 0.33, S * 0.25), (S * 0.67, S * 0.17, S * 0.75, S * 0.25), (S * 0.38, S * 0.40, S * 0.62, S * 0.58), (S * 0.36, S * 0.62, S * 0.64, S * 0.86)]:
    d.ellipse(box, fill=light)
d.ellipse((S * 0.36, S * 0.30, S * 0.42, S * 0.37), fill=(40, 28, 22, 255))
d.ellipse((S * 0.58, S * 0.30, S * 0.64, S * 0.37), fill=(40, 28, 22, 255))
d.ellipse((S * 0.455, S * 0.42, S * 0.545, S * 0.49), fill=(60, 38, 28, 255))
d.arc((S * 0.44, S * 0.44, S * 0.56, S * 0.54), 20, 160, fill=(60, 38, 28, 255), width=int(S * 0.012))
d.polygon([(S * 0.5, S * 0.60), (S * 0.40, S * 0.55), (S * 0.40, S * 0.66)], fill=(230, 70, 110, 255))
d.polygon([(S * 0.5, S * 0.60), (S * 0.60, S * 0.55), (S * 0.60, S * 0.66)], fill=(230, 70, 110, 255))
d.ellipse((S * 0.475, S * 0.575, S * 0.525, S * 0.625), fill=(200, 50, 90, 255))
img = shadow(img, img.split()[3])
save(img, "teddy")

# 4. wedding ring
img = canvas()
m = Image.new("L", (S, S), 0); md = ImageDraw.Draw(m)
md.ellipse((S * 0.18, S * 0.36, S * 0.82, S * 0.90), fill=255)
md.ellipse((S * 0.28, S * 0.46, S * 0.72, S * 0.80), fill=0)
fill_shape(img, m, (255, 226, 120, 255), (196, 140, 30, 255))
img = gloss(img, (S * 0.21, S * 0.56, S * 0.29, S * 0.72), 80)
d = ImageDraw.Draw(img)
gem = [(S * 0.5, S * 0.40), (S * 0.36, S * 0.26), (S * 0.42, S * 0.17), (S * 0.58, S * 0.17), (S * 0.64, S * 0.26)]
d.polygon(gem, fill=(170, 230, 255, 255))
d.polygon([(S * 0.5, S * 0.40), (S * 0.42, S * 0.17), (S * 0.5, S * 0.26)], fill=(220, 248, 255, 255))
d.polygon([(S * 0.5, S * 0.40), (S * 0.64, S * 0.26), (S * 0.58, S * 0.17), (S * 0.5, S * 0.26)], fill=(120, 200, 245, 255))
d.line([(S * 0.36, S * 0.26), (S * 0.64, S * 0.26)], fill=(255, 255, 255, 200), width=int(S * 0.008))
d.polygon([(S * 0.44, S * 0.40), (S * 0.56, S * 0.40), (S * 0.53, S * 0.46), (S * 0.47, S * 0.46)], fill=(196, 140, 30, 255))
img = shadow(img, img.split()[3])
save(img, "ring")

# the Sky-token coin
img = canvas()
m = blob((S * 0.08, S * 0.10, S * 0.92, S * 0.94))
fill_shape(img, m, (140, 220, 200, 255), (60, 160, 140, 255))
inner = blob((S * 0.18, S * 0.18, S * 0.82, S * 0.82))
fill_shape(img, inner, (190, 240, 226, 255), (110, 200, 178, 255))
d = ImageDraw.Draw(img)
d.ellipse((S * 0.18, S * 0.18, S * 0.82, S * 0.82), outline=(255, 255, 255, 160), width=int(S * 0.012))
cl = Image.new("L", (S, S), 0); cd = ImageDraw.Draw(cl)
cd.rounded_rectangle((S * 0.30, S * 0.50, S * 0.70, S * 0.62), radius=int(S * 0.06), fill=255)
cd.ellipse((S * 0.32, S * 0.40, S * 0.50, S * 0.58), fill=255)
cd.ellipse((S * 0.42, S * 0.32, S * 0.64, S * 0.56), fill=255)
cloud = Image.new("RGBA", (S, S), (255, 255, 255, 255)); img.paste(cloud, (0, 0), cl)
img = shadow(img, img.split()[3], off=(0, 24), blur=40, alpha=70)
save(img, "token")
print("ok")
