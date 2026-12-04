import sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 2048  # draw at 2x, downsample to 1024

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))

def diag_gradient(size, stops):
    w, h = size
    img = Image.new("RGB", size)
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = (x / w * 0.55 + (1 - y / h) * 0.45)
            for i in range(len(stops) - 1):
                (t0, c0), (t1, c1) = stops[i], stops[i + 1]
                if t <= t1 or i == len(stops) - 2:
                    u = max(0, min(1, (t - t0) / (t1 - t0)))
                    px[x, y] = lerp(c0, c1, u)
                    break
    return img

def bubble_mask(size, box, radius, tail_side):
    """Rounded-rect bubble with a tail at the bottom corner, as a mask."""
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    x0, y0, x1, y1 = box
    d.rounded_rectangle(box, radius=radius, fill=255)
    if tail_side == "none":
        return m
    # A tail that sweeps out from the bottom corner and curls back, like Messages.
    r = radius
    if tail_side == "left":
        d.polygon([(x0 + r * 0.55, y1 - r * 0.95), (x0 - r * 0.28, y1 + r * 0.02), (x0 + r * 0.05, y1 + r * 0.06), (x0 + r * 1.05, y1 - r * 0.12)], fill=255)
        d.ellipse((x0 - r * 0.42, y1 - r * 0.22, x0 + r * 0.02, y1 + r * 0.10), fill=255)
    else:
        d.polygon([(x1 - r * 0.55, y1 - r * 0.95), (x1 + r * 0.28, y1 + r * 0.02), (x1 - r * 0.05, y1 + r * 0.06), (x1 - r * 1.05, y1 - r * 0.12)], fill=255)
        d.ellipse((x1 - r * 0.02, y1 - r * 0.22, x1 + r * 0.42, y1 + r * 0.10), fill=255)
    return m

def vgrad(size, box, top, bottom):
    img = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    x0, y0, x1, y1 = [int(v) for v in box]
    for y in range(y0 - 200, y1 + 200):
        t = max(0, min(1, (y - y0) / max(1, (y1 - y0))))
        d.line([(x0 - 300, y), (x1 + 300, y)], fill=lerp(top, bottom, t))
    return img

def shadow(base, mask, offset, blur, alpha):
    sh = Image.new("RGBA", base.size, (0, 0, 0, 0))
    a = mask.point(lambda v: int(v * alpha))
    sh.putalpha(a)
    sh = ImageChops.offset(sh, *offset).filter(ImageFilter.GaussianBlur(blur))
    return Image.alpha_composite(base, sh)

def lines(base, box, color, count, widths):
    d = ImageDraw.Draw(base)
    x0, y0, x1, y1 = box
    h = (y1 - y0)
    lh = h * 0.13
    gap = (h - count * lh) / (count + 1)
    for i in range(count):
        y = y0 + gap * (i + 1) + lh * i
        w = (x1 - x0) * widths[i]
        d.rounded_rectangle((x0, y, x0 + w, y + lh), radius=lh / 2, fill=color)

def make(path, mac=False):
    size = (S, S)
    # Background: time runs bottom-left (iPhone OS pinstripe slate) to top-right (today's vivid glass).
    bg = diag_gradient((S // 8, S // 8), [
        (0.0, (74, 90, 116)), (0.3, (104, 96, 176)), (0.62, (196, 58, 182)), (1.0, (255, 128, 88))
    ]).resize(size, Image.BICUBIC).convert("RGBA")
    # Pinstripes that fade out as time moves on.
    stripes = Image.new("RGBA", size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripes)
    for x in range(0, S, 22):
        sd.rectangle((x, 0, x + 9, S), fill=(255, 255, 255, 46))
    fade = Image.new("L", size)
    fd = ImageDraw.Draw(fade)
    for y in range(S):
        for_t = 1 - y / S
    fade = diag_gradient((64, 64), [(0.0, (255, 255, 255)), (0.5, (60, 60, 60)), (0.75, (0, 0, 0)), (1.0, (0, 0, 0))]).convert("L").resize(size, Image.BICUBIC)
    stripes.putalpha(ImageChops.multiply(stripes.getchannel("A"), fade))
    bg = Image.alpha_composite(bg, stripes)

    # 1) iPhone OS era: glossy green SMS bubble, bottom left.
    b1 = (190, 1250, 1150, 1720)
    m1 = bubble_mask(size, b1, 210, "left")
    bg = shadow(bg, m1, (0, 22), 26, 0.45)
    fill = vgrad(size, b1, (196, 244, 128), (78, 182, 40))
    layer = Image.new("RGBA", size, (0, 0, 0, 0)); layer.paste(fill, (0, 0), m1)
    # gloss band on the top half
    gloss_m = bubble_mask(size, (b1[0] + 26, b1[1] + 18, b1[2] - 26, b1[1] + (b1[3] - b1[1]) * 0.52), 180, "none")
    gloss = vgrad(size, b1, (255, 255, 255), (255, 255, 255))
    ga = Image.new("L", size, 0); gd = ImageDraw.Draw(ga)
    for y in range(b1[1], int(b1[1] + (b1[3] - b1[1]) * 0.55)):
        t = (y - b1[1]) / ((b1[3] - b1[1]) * 0.55)
        gd.line([(0, y), (S, y)], fill=int(170 * (1 - t) + 30))
    gloss.putalpha(ImageChops.multiply(ga, gloss_m))
    layer = Image.alpha_composite(layer, gloss)
    edge = Image.new("RGBA", size, (0, 0, 0, 0))
    em = m1.filter(ImageFilter.MaxFilter(9)); edge.paste((44, 110, 20, 255), (0, 0), ImageChops.subtract(em, m1))
    bg = Image.alpha_composite(bg, edge)
    bg = Image.alpha_composite(bg, layer)
    lines(bg, (b1[0] + 150, b1[1] + 40, b1[2] - 150, b1[3] - 40), (30, 80, 14, 150), 2, [0.95, 0.6])

    # 2) iOS 7 era: flat blue bubble, middle right.
    b2 = (720, 760, 1760, 1170)
    m2 = bubble_mask(size, b2, 190, "right")
    bg = shadow(bg, m2, (0, 18), 30, 0.30)
    flat = Image.new("RGBA", size, (30, 140, 247, 255))
    l2 = Image.new("RGBA", size, (0, 0, 0, 0)); l2.paste(flat, (0, 0), m2)
    bg = Image.alpha_composite(bg, l2)
    lines(bg, (b2[0] + 140, b2[1] + 30, b2[2] - 160, b2[3] - 30), (255, 255, 255, 235), 2, [0.9, 0.55])

    # 3) Today: a Liquid Glass bubble, top left — the blurred background shows through.
    b3 = (360, 300, 1420, 690)
    m3 = bubble_mask(size, b3, 195, "left")
    bg = shadow(bg, m3, (0, 20), 34, 0.28)
    blurred = bg.filter(ImageFilter.GaussianBlur(40))
    tint = Image.new("RGBA", size, (255, 255, 255, 120))
    glass = Image.alpha_composite(blurred, tint)
    l3 = Image.new("RGBA", size, (0, 0, 0, 0)); l3.paste(glass, (0, 0), m3)
    # specular rim: bright at top-left, fading down
    rim_outer = m3; rim_inner = m3.filter(ImageFilter.MinFilter(17))
    rim = ImageChops.subtract(rim_outer, rim_inner)
    rg = Image.new("L", size, 0); rd = ImageDraw.Draw(rg)
    for y in range(b3[1] - 40, b3[3] + 80):
        t = (y - b3[1]) / (b3[3] - b3[1])
        rd.line([(0, y), (S, y)], fill=int(max(60, 255 * (1 - t * 0.8))))
    rim_layer = Image.new("RGBA", size, (255, 255, 255, 0)); rim_layer.putalpha(ImageChops.multiply(rim, rg))
    bg = Image.alpha_composite(bg, l3)
    bg = Image.alpha_composite(bg, rim_layer)
    lines(bg, (b3[0] + 150, b3[1] + 34, b3[2] - 150, b3[3] - 34), (255, 255, 255, 240), 2, [0.92, 0.5])

    out = bg.resize((1024, 1024), Image.LANCZOS)
    if mac:
        icon = out.resize((824, 824), Image.LANCZOS)
        mask = Image.new("L", (824, 824), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, 823, 823), radius=185, fill=255)
        canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
        sh = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((100, 112, 924, 936), radius=185, fill=(0, 0, 0, 90))
        canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(14)))
        canvas.paste(icon, (100, 100), mask)
        canvas.save(path)
    else:
        out.convert("RGB").save(path)

make(sys.argv[1])
make(sys.argv[2], mac=True)
