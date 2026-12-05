"""Draws the Text Wrapped icon: a Liquid Glass message bubble holding a rewind clock.

Usage: python3 scripts/make_icon.py  (writes icon.png for iOS and mac-*.png for macOS; copy them into
App/Assets.xcassets/AppIcon.appiconset/)
"""
import sys, math
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageEnhance

S = 2048

def lerp(a, b, t): return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))

def bez(p0, p1, p2, p3, n=40):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1-t)**3*p0[0] + 3*(1-t)**2*t*p1[0] + 3*(1-t)*t**2*p2[0] + t**3*p3[0]
        y = (1-t)**3*p0[1] + 3*(1-t)**2*t*p1[1] + 3*(1-t)*t**2*p2[1] + t**3*p3[1]
        pts.append((x, y))
    return pts

def bubble(box, r):
    """iMessage-style bubble: rounded body with a curled tail at bottom-left."""
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    x0, y0, x1, y1 = box
    d.rounded_rectangle(box, radius=r, fill=255)
    tail = [(x0 + r * 0.25, y1 - r * 0.95)]
    tail += bez((x0 + r * 0.25, y1 - r * 0.95), (x0 + r * 0.15, y1 - r * 0.35), (x0 - r * 0.05, y1 - r * 0.02), (x0 - r * 0.32, y1 + r * 0.06))
    tail += bez((x0 - r * 0.32, y1 + r * 0.06), (x0 + r * 0.05, y1 + r * 0.14), (x0 + r * 0.42, y1 + r * 0.06), (x0 + r * 0.72, y1 - r * 0.12))
    tail += [(x0 + r * 1.2, y1 - r * 0.2), (x0 + r * 1.2, y1 - r * 0.95)]
    d.polygon(tail, fill=255)
    return m

def vgrad(top, bottom, y0, y1):
    col = Image.new("RGB", (1, S))
    for y in range(S):
        t = max(0, min(1, (y - y0) / max(1, y1 - y0)))
        col.putpixel((0, y), lerp(top, bottom, t))
    return col.resize((S, S)).convert("RGBA")

def radial(center, radius, color, alpha):
    g = Image.new("L", (S, S), 0)
    ImageDraw.Draw(g).ellipse((center[0]-radius, center[1]-radius, center[0]+radius, center[1]+radius), fill=alpha)
    g = g.filter(ImageFilter.GaussianBlur(radius * 0.45))
    layer = Image.new("RGBA", (S, S), color + (0,))
    layer.putalpha(g)
    return layer

def poly_mask(pts):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return m

def drop_shadow(img, mask, dy, blur, alpha):
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sh.putalpha(mask.point(lambda v: int(v * alpha)))
    sh = ImageChops.offset(sh, 0, dy).filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(img, sh)

def paste(img, layer, mask):
    l = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    l.paste(layer, (0, 0), mask)
    return Image.alpha_composite(img, l)

def dot(img, c, rad, fill, shadow=None):
    if shadow:
        sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(sh).ellipse((c[0]-rad, c[1]-rad+shadow[0], c[0]+rad, c[1]+rad+shadow[0]), fill=shadow[1])
        img = Image.alpha_composite(img, sh.filter(ImageFilter.GaussianBlur(6)))
    l = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(l).ellipse((c[0]-rad, c[1]-rad, c[0]+rad, c[1]+rad), fill=fill)
    return Image.alpha_composite(img, l)

def background():
    bg = vgrad((20, 14, 52), (58, 22, 104), 0, S)
    bg = Image.alpha_composite(bg, radial((1500, 700), 700, (255, 70, 150), 210))
    bg = Image.alpha_composite(bg, radial((1650, 1050), 560, (255, 140, 60), 230))
    bg = Image.alpha_composite(bg, radial((1500, 950), 300, (255, 220, 120), 140))
    bg = Image.alpha_composite(bg, radial((420, 1500), 620, (70, 140, 255), 120))
    return bg

def finish(img, name):
    out = img.resize((1024, 1024), Image.LANCZOS)
    out.convert("RGB").save(f"{name}.png")
    icon = out.resize((824, 824), Image.LANCZOS)
    mask = Image.new("L", (824, 824), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, 823, 823), radius=185, fill=255)
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    sh = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((100, 112, 924, 936), radius=185, fill=(0, 0, 0, 90))
    canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(14)))
    canvas.paste(icon, (100, 100), mask)
    canvas.save(f"{name}-mac.png")


def diag(c0, c1):
    small = Image.new("RGB", (64, 64))
    for y in range(64):
        for x in range(64):
            small.putpixel((x, y), lerp(c0, c1, (x + y) / 126))
    return small.resize((S, S), Image.BICUBIC).convert("RGBA")

def rewind_glyph(col, cx=1035, cy=1000, R=320, w=118):
    """A counterclockwise 'history' arrow around clock hands."""
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(g)
    d.arc((cx - R, cy - R, cx + R, cy + R), start=-200, end=112, fill=col, width=w)
    a = math.radians(-200)
    ex, ey = cx + R * math.cos(a) + w * 0.05, cy + R * math.sin(a)
    d.polygon([(ex - 130, ey - 12), (ex + 130, ey - 12), (ex - 5, ey + 150)], fill=col)
    d.rounded_rectangle((cx - 30, cy - 195, cx + 30, cy + 15), radius=30, fill=col)
    d.line([(cx, cy), (cx + 125, cy + 105)], fill=col, width=60)
    d.ellipse((cx + 95, cy + 75, cx + 155, cy + 135), fill=col)
    d.ellipse((cx - 44, cy - 44, cx + 44, cy + 44), fill=col)
    return g

def make(glyph_color, glyph_shadow):
    img = diag((255, 120, 70), (230, 40, 140))
    img = Image.alpha_composite(img, radial((500, 1500), 700, (90, 70, 255), 220))
    img = Image.alpha_composite(img, radial((1500, 500), 600, (255, 210, 90), 200))
    clean = img.copy()
    box = (330, 470, 1720, 1520); r = 500
    m = bubble(box, r)
    img = drop_shadow(img, m, 40, 60, 0.30)
    g = ImageChops.offset(clean, -90, -70).filter(ImageFilter.GaussianBlur(50))
    g = ImageEnhance.Brightness(ImageEnhance.Color(g.convert("RGB")).enhance(1.3)).enhance(1.12).convert("RGBA")
    g = Image.alpha_composite(g, Image.new("RGBA", (S, S), (255, 255, 255, 64)))
    img = paste(img, g, m)
    rim = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(27)))
    rg = Image.new("L", (1, S))
    for y in range(S): rg.putpixel((0, y), int(255 * max(0.3, 1 - (y - box[1]) / (box[3] - box[1]) * 0.8)))
    rl = Image.new("RGBA", (S, S), (255, 255, 255, 0)); rl.putalpha(ImageChops.multiply(rim, rg.resize((S, S))))
    img = Image.alpha_composite(img, rl)
    streak = Image.new("L", (S, S), 0)
    ImageDraw.Draw(streak).rounded_rectangle((560, 560, 1500, 650), radius=45, fill=110)
    st = Image.new("RGBA", (S, S), (255, 255, 255, 0)); st.putalpha(ImageChops.multiply(streak.filter(ImageFilter.GaussianBlur(20)), m))
    img = Image.alpha_composite(img, st)
    glyph = rewind_glyph(glyph_color)
    if glyph_shadow:
        sh = Image.new("RGBA", (S, S), glyph_shadow[:3] + (0,))
        sh.putalpha(glyph.getchannel("A").point(lambda v: int(v * glyph_shadow[3] / 255)))
        img = Image.alpha_composite(img, ImageChops.offset(sh, 0, 16).filter(ImageFilter.GaussianBlur(18)))
    return Image.alpha_composite(img, glyph)

if __name__ == "__main__":
    # Writes icon.png (iOS) and icon-mac.png (macOS) into the current folder.
    finish(make((255, 255, 255, 255), (150, 30, 90, 150)), "icon")
    # macOS needs the classic icon sizes (a single 1024 entry is ignored when building the Mac app).
    mac = Image.open("icon-mac.png").convert("RGBA")
    for pt in [16, 32, 128, 256, 512]:
        for scale in [1, 2]:
            mac.resize((pt * scale, pt * scale), Image.LANCZOS).save(f"mac-{pt}@{scale}x.png")
