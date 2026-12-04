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

def morph():
    img = background()
    clean = img.copy()
    box = (250, 500, 1800, 1460)
    r = 400
    m = bubble(box, r)
    img = drop_shadow(img, m, 40, 50, 0.55)
    x0, y0, x1, y1 = box
    w = x1 - x0
    slant = 160
    a = x0 + w * 0.36; b = x0 + w * 0.67
    band1 = ImageChops.multiply(m, poly_mask([(0, 0), (a + slant, 0), (a - slant, S), (0, S)]))
    band2 = ImageChops.multiply(m, poly_mask([(a + slant, 0), (b + slant, 0), (b - slant, S), (a - slant, S)]))
    band3 = ImageChops.multiply(m, poly_mask([(b + slant, 0), (S, 0), (S, S), (b - slant, S)]))

    # iPhone OS: glossy green gel.
    img = paste(img, vgrad((186, 246, 120), (60, 170, 36), y0, y1), band1)
    hl = Image.new("L", (S, S), 0)
    ImageDraw.Draw(hl).rounded_rectangle((x0 + 40, y0 + 28, x1 - 40, y0 + (y1 - y0) * 0.5), radius=r - 40, fill=255)
    fade = Image.new("L", (1, S))
    for y in range(S):
        t = (y - y0) / ((y1 - y0) * 0.5)
        fade.putpixel((0, y), int(max(0, min(1, 1 - t)) * 175 + (25 if 0 <= t <= 1 else 0)))
    fade = fade.resize((S, S))
    gl = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    gl.putalpha(ImageChops.multiply(ImageChops.multiply(hl, fade), band1))
    img = Image.alpha_composite(img, gl)

    # iOS 7: flat blue.
    img = paste(img, Image.new("RGBA", (S, S), (30, 140, 247, 255)), band2)

    # iOS 26: Liquid Glass — blurred, brightened backdrop with a specular rim.
    # Glass refracts the bright backdrop (not the bubble's own shadow): shifted, blurred, lifted.
    glass = ImageChops.offset(clean, -60, -40).filter(ImageFilter.GaussianBlur(38))
    glass = ImageEnhance.Color(glass.convert("RGB")).enhance(1.35)
    glass = ImageEnhance.Brightness(glass).enhance(1.3).convert("RGBA")
    glass = Image.alpha_composite(glass, Image.new("RGBA", (S, S), (255, 255, 255, 64)))
    img = paste(img, glass, band3)
    # A soft specular streak across the top of the glass.
    streak = Image.new("L", (S, S), 0)
    ImageDraw.Draw(streak).rounded_rectangle((b, y0 + 60, x1 - 90, y0 + 150), radius=45, fill=110)
    streak = ImageChops.multiply(streak.filter(ImageFilter.GaussianBlur(18)), band3)
    st = Image.new("RGBA", (S, S), (255, 255, 255, 0)); st.putalpha(streak)
    img = Image.alpha_composite(img, st)
    inner = m.filter(ImageFilter.MinFilter(25))
    rim = ImageChops.multiply(ImageChops.subtract(m, inner), band3)
    rimg = Image.new("L", (1, S))
    for y in range(S):
        t = (y - y0) / (y1 - y0)
        rimg.putpixel((0, y), int(255 * max(0.35, 1 - t * 0.75)))
    rl = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    rl.putalpha(ImageChops.multiply(rim, rimg.resize((S, S))))
    img = Image.alpha_composite(img, rl)

    # Seams between eras: a fine light line.
    seam = Image.new("L", (S, S), 0)
    sd = ImageDraw.Draw(seam)
    for x in (a, b):
        sd.line([(x + slant, 0), (x - slant, S)], fill=150, width=6)
    sl = Image.new("RGBA", (S, S), (255, 255, 255, 0))
    sl.putalpha(ImageChops.multiply(seam, m.filter(ImageFilter.MinFilter(9))))
    img = Image.alpha_composite(img, sl)

    # Typing dots, one per era.
    cy = (y0 + y1) / 2
    rad = 92
    xs = [x0 + w * 0.22, x0 + w * 0.515, x0 + w * 0.80]
    img = dot(img, (xs[0], cy), rad, (255, 255, 255, 255), shadow=(6, (20, 90, 10, 200)))
    img = dot(img, (xs[1], cy), rad, (255, 255, 255, 255))
    img = dot(img, (xs[2], cy), rad, (255, 255, 255, 255), shadow=(10, (120, 40, 20, 120)))
    return img

def strata():
    img = background()
    box = (300, 520, 1760, 1440)
    r = 440
    m = bubble(box, r)
    img = drop_shadow(img, m, 40, 50, 0.55)
    x0, y0, x1, y1 = box
    h = y1 - y0
    tilt = 70
    cuts = [y0 + h * f for f in (0.22, 0.42, 0.62, 0.80)]
    def band(top, bottom):
        return ImageChops.multiply(m, poly_mask([(0, top + tilt), (S, top - tilt), (S, bottom - tilt), (0, bottom + tilt)]))
    edges = [-S] + cuts + [S * 2]
    layers = []
    # top to bottom: today → oldest
    glass = img.filter(ImageFilter.GaussianBlur(46))
    glass = Image.alpha_composite(glass, Image.new("RGBA", (S, S), (255, 255, 255, 110)))
    vivid = Image.new("RGBA", (S, S))
    vd = ImageDraw.Draw(vivid)
    for x in range(S):
        vd.line([(x, 0), (x, S)], fill=lerp((255, 64, 129), (255, 160, 60), x / S) + (255,))
    dark = Image.new("RGBA", (S, S), (12, 12, 14, 255))
    flat = Image.new("RGBA", (S, S), (246, 246, 250, 255))
    pin = Image.new("RGBA", (S, S), (150, 164, 184, 255))
    pd = ImageDraw.Draw(pin)
    for x in range(0, S, 24):
        pd.rectangle((x, 0, x + 9, S), fill=(166, 179, 198, 255))
    fills = [glass, vivid, dark, flat, pin]
    for i, f in enumerate(fills):
        img = paste(img, f, band(edges[i], edges[i + 1]))
    rim = ImageChops.subtract(m, m.filter(ImageFilter.MinFilter(17)))
    rl = Image.new("RGBA", (S, S), (255, 255, 255, 0)); rl.putalpha(rim.point(lambda v: int(v * 0.55)))
    img = Image.alpha_composite(img, rl)
    return img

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

which = sys.argv[1:] or ["morph", "strata"]
if "morph" in which: finish(morph(), "morph")
if "strata" in which: finish(strata(), "strata")
