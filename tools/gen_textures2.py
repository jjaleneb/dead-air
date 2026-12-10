"""Signs, notices and grime decals for the transmitter room, the lot and the town.

Run:  python3 gen_textures2.py OUT_DIR
Everything is drawn in code (PIL + numpy) so it can be tweaked and regenerated.
Decals are RGBA: the alpha is the stain's shape.
"""
import sys, os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "textures"
os.makedirs(OUT, exist_ok=True)
G = "/usr/share/fonts/truetype/google-fonts/"
F_SLAB = G + "ofl/bitter/Bitter[wght].ttf"
F_COND = G + "ofl/anton/Anton-Regular.ttf"
F_BLACK = G + "ofl/archivoblack/ArchivoBlack-Regular.ttf"
F_TYPE = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"
F_SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
rng = np.random.default_rng(11)
random.seed(11)


def font(p, s):
    return ImageFont.truetype(p, s)


def noise(w, h, cells, octaves=4, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w)); amp = 1.0; tot = 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        g = r.random((c + 1, c + 1))
        ys = np.linspace(0, c, h, endpoint=False); xs = np.linspace(0, c, w, endpoint=False)
        y0 = ys.astype(int); x0 = xs.astype(int); fy = ys - y0; fx = xs - x0
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; cc = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        v = (a * (1 - fx) + b * fx) * (1 - fy[:, None]) + (cc * (1 - fx) + d * fx) * fy[:, None]
        out += v * amp; tot += amp; amp *= 0.5
    return out / tot


def age(img, amount=0.22, seed=1, yellow=0.12):
    """Sun fade, dirt and foxing on a printed sign."""
    a = np.asarray(img.convert("RGB")).astype(float) / 255
    h, w = a.shape[:2]
    n = noise(w, h, 6, seed=seed)
    dirt = 1 - amount * np.clip((n - 0.45) * 2.5, 0, 1)
    a = a * dirt[..., None]
    a = a * (1 - yellow) + yellow * np.array([0.78, 0.68, 0.45]) * a.mean(axis=2, keepdims=True) * 1.4
    edge = np.minimum.reduce([np.arange(w)[None, :].repeat(h, 0), np.arange(w)[::-1][None, :].repeat(h, 0),
                              np.arange(h)[:, None].repeat(w, 1), np.arange(h)[::-1][:, None].repeat(w, 1)])
    a *= (0.75 + 0.25 * np.clip(edge / (0.06 * min(w, h)), 0, 1))[..., None]
    return Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))


def save(img, name):
    img.save(os.path.join(OUT, name)); print("wrote", name, img.size)


# ---------- transmitter room ----------

def sign_hv():
    W, H = 600, 420
    im = Image.new("RGB", (W, H), (226, 178, 22)); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 120], fill=(20, 18, 16))
    d.text((W / 2, 62), "DANGER", font=font(F_BLACK, 86), fill=(226, 178, 22), anchor="mm")
    d.rectangle([14, 134, W - 14, H - 14], outline=(20, 18, 16), width=6)
    d.text((W / 2, 222), "HIGH VOLTAGE", font=font(F_COND, 70), fill=(20, 18, 16), anchor="mm")
    d.text((W / 2, 330), "KEEP OUT  -  AUTHORIZED\nPERSONNEL ONLY", font=font(F_SANS, 30), fill=(20, 18, 16),
           anchor="mm", align="center")
    # lightning bolt
    for x0 in (44, W - 84):   # small bolts in the corners, clear of the words
        d.polygon([(x0 + 18, 150), (x0 + 40, 150), (x0 + 28, 186), (x0 + 44, 186), (x0 + 12, 250), (x0 + 22, 200), (x0 + 6, 200)],
                  fill=(20, 18, 16))
    save(age(im, 0.28, 3), "sign_hv.png")


def sign_fcc():
    W, H = 520, 680
    im = Image.new("RGB", (W, H), (236, 228, 205)); d = ImageDraw.Draw(im)
    d.rectangle([18, 18, W - 18, H - 18], outline=(90, 70, 40), width=4)
    d.rectangle([30, 30, W - 30, H - 30], outline=(90, 70, 40), width=1)
    d.text((W / 2, 80), "UNITED STATES OF AMERICA", font=font(F_SANS, 24), fill=(40, 30, 20), anchor="mm")
    d.text((W / 2, 122), "FEDERAL COMMUNICATIONS COMMISSION", font=font(F_SANS, 19), fill=(40, 30, 20), anchor="mm")
    d.text((W / 2, 190), "RADIO STATION LICENSE", font=font(F_COND, 44), fill=(30, 22, 15), anchor="mm")
    lines = ["Call sign:  KVLT", "Frequency:  1340 kHz", "Power:  1 kW  day / 250 W night",
             "Location:  Mill Road, Coldwater", "Licensee:  Valley Bcstg. Co.", "", "Expires:  October 1, 1971"]
    for i, t in enumerate(lines):
        d.text((70, 260 + i * 42), t, font=font(F_TYPE, 22), fill=(35, 28, 22))
    d.ellipse([W - 160, H - 150, W - 60, H - 50], outline=(150, 30, 25), width=5)
    d.text((W - 110, H - 100), "SEAL", font=font(F_SLAB, 22), fill=(150, 30, 25), anchor="mm")
    save(age(im, 0.22, 5, 0.2), "sign_fcc.png")


def cal_1971():
    W, H = 480, 680
    im = Image.new("RGB", (W, H), (232, 226, 210)); d = ImageDraw.Draw(im)
    # picture: the tower at dusk, in flat print colours
    for y in range(300):
        t = y / 300
        d.line([(0, y), (W, y)], fill=(int(60 + 150 * t), int(70 + 90 * t), int(120 + 40 * t)))
    d.polygon([(0, 300), (0, 240), (120, 200), (260, 236), (380, 190), (W, 220), (W, 300)], fill=(40, 52, 40))
    d.line([(240, 60), (210, 300)], fill=(30, 24, 22), width=4); d.line([(240, 60), (270, 300)], fill=(30, 24, 22), width=4)
    for k in range(9):
        y = 90 + k * 24
        x1 = 240 - (y - 60) * 30 / 240; x2 = 240 + (y - 60) * 30 / 240
        d.line([(x1, y), (x2, y + 24)], fill=(30, 24, 22), width=2); d.line([(x2, y), (x1, y + 24)], fill=(30, 24, 22), width=2)
    d.ellipse([233, 52, 247, 66], fill=(220, 40, 30))
    d.text((W / 2, 335), "OCTOBER  1971", font=font(F_COND, 46), fill=(40, 30, 25), anchor="mm")
    d.text((W / 2, 372), "Coldwater Mining Co.  -  Safety First", font=font(F_SLAB, 17), fill=(90, 60, 40), anchor="mm")
    days = "S M T W T F S".split()
    for i, t in enumerate(days):
        d.text((50 + i * 62, 410), t, font=font(F_SANS, 20), fill=(60, 40, 30), anchor="mm")
    n = 1
    for row in range(5):
        for col in range(7):
            idx = row * 7 + col
            if idx < 5 or n > 31:
                continue
            x = 50 + col * 62; y = 450 + row * 46
            d.text((x, y), str(n), font=font(F_SANS, 22), fill=(50, 40, 32), anchor="mm")
            if n >= 1 and n <= 13:   # someone crossed off the days, then stopped
                d.line([(x - 18, y - 14), (x + 18, y + 14)], fill=(150, 30, 25), width=3)
            if n == 14:
                d.ellipse([x - 22, y - 18, x + 22, y + 18], outline=(150, 30, 25), width=3)
            n += 1
    save(age(im, 0.22, 7, 0.18), "cal_1971.png")


def sign_auth():
    W, H = 600, 240
    im = Image.new("RGB", (W, H), (232, 228, 218)); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, W, 76], fill=(170, 30, 24))
    d.text((W / 2, 40), "NOTICE", font=font(F_BLACK, 52), fill=(240, 236, 228), anchor="mm")
    d.text((W / 2, 158), "TRANSMITTER ROOM\nLOG ALL READINGS EVERY 3 HOURS", font=font(F_SANS, 27), fill=(30, 24, 20),
           anchor="mm", align="center")
    save(age(im, 0.25, 9), "sign_auth.png")


# ---------- decals ----------

def decal(name, w, h, kind, seed):
    n = noise(w, h, 5, 5, seed)
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w / 2, h / 2
    if kind == "water":      # a ceiling leak: a brown ring tide-mark with drips
        r = np.hypot((xx - cx) / (w * 0.42), (yy - cy * 0.7) / (h * 0.32))
        shape = np.clip(1.2 - r - (n - 0.5) * 0.8, 0, 1)
        ring = np.exp(-((r + (n - 0.5) * 0.4 - 0.85) ** 2) / 0.006)
        drips = np.zeros_like(n)
        for k in range(4):
            x0 = int(rng.uniform(0.25, 0.75) * w); L = rng.uniform(0.3, 0.8) * h
            m = (np.abs(xx - x0 - (yy * 0.01)) < rng.uniform(1, 2.5)) & (yy > cy * 0.7) & (yy < cy * 0.7 + L)
            drips = np.maximum(drips, m * (1 - (yy - cy * 0.7) / L))
        a = np.clip(shape * 0.35 + ring * 0.6 + drips * 0.5, 0, 0.85)
        col = (70, 48, 22)
    elif kind == "oil":      # an oil stain on the floor
        r = np.hypot((xx - cx) / (w * 0.4), (yy - cy) / (h * 0.36))
        a = np.clip((1 - r) * 1.6 + (n - 0.5) * 1.2, 0, 1) * 0.8
        a += np.clip((1 - r * 0.6) - 0.6, 0, 1) * 0.3
        a = np.clip(a, 0, 0.9)
        col = (12, 10, 8)
    else:                    # rust streak running down from a fixing
        top = h * 0.08
        spread = np.abs(xx - cx) / (w * 0.08 + (yy - top).clip(0) * 0.12)
        a = np.clip(1 - spread - (n - 0.5) * 0.9, 0, 1) * np.clip(1 - (yy - top) / (h * 0.9), 0, 1) * (yy > top)
        a = np.clip(a * 1.1, 0, 0.85)
        col = (110, 52, 20)
    rgb = np.zeros((h, w, 3)); rgb[:] = col
    rgb *= (0.8 + 0.4 * n)[..., None]
    img = np.dstack([np.clip(rgb, 0, 255), np.clip(a * 255, 0, 255)]).astype(np.uint8)
    im = Image.fromarray(img, "RGBA").filter(ImageFilter.GaussianBlur(1.2))
    save(im, name)


sign_hv(); sign_fcc(); cal_1971(); sign_auth()
decal("decal_water.png", 512, 512, "water", 21)
decal("decal_oil.png", 512, 512, "oil", 22)
decal("decal_rust.png", 256, 512, "rust", 23)
