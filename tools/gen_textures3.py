"""Third batch of generated textures: the Coldwater Ramblers poster, the acoustic
drop-ceiling tiles, the framed record sleeves on the booth walls, and the brick
station's exterior signage.

Run:  python3 tools/gen_textures3.py art/textures
Needs numpy + PIL. Fonts come from art/fonts first, then common system folders,
so it runs on a Mac or Linux without the google-fonts tree gen_textures.py uses.
"""
import sys, os, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "art/textures"
os.makedirs(OUT, exist_ok=True)
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT_FONTS = os.path.join(HERE, "..", "art", "fonts")
SEARCH = [PROJECT_FONTS, "/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/truetype/google-fonts",
          "/usr/share/fonts/truetype/crosextra", "/Library/Fonts", "/System/Library/Fonts/Supplemental"]


def find_font(*names):
    for n in names:
        for d in SEARCH:
            p = os.path.join(d, n)
            if os.path.exists(p):
                return p
    raise SystemExit("no font found among %s" % (names,))


F_COND = find_font("Anton-Regular.ttf")
F_SLAB = find_font("DejaVuSerifCondensed-Bold.ttf", "Caladea-Bold.ttf", "Georgia Bold.ttf")
F_SERIF = find_font("DejaVuSerif.ttf", "Caladea-Regular.ttf", "Georgia.ttf")
F_SCRIPT = find_font("Lora-Italic-Variable.ttf", "DejaVuSerif-Italic.ttf", "Georgia Italic.ttf")
F_SANS = find_font("FiraSans-SemiBold.ttf", "DejaVuSans-Bold.ttf")
F_HAND = find_font("ReenieBeanie.ttf")


def font(path, size):
    return ImageFont.truetype(path, size)


def noise(w, h, cells, octaves=4, seed=0):
    """Smooth value noise in [0,1] (bilinear, tiles at the edges)."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w)); amp = 1.0; tot = 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        g = r.random((c + 1, c + 1)); g[-1, :] = g[0, :]; g[:, -1] = g[:, 0]
        ys = np.linspace(0, c, h, endpoint=False); xs = np.linspace(0, c, w, endpoint=False)
        y0 = ys.astype(int); x0 = xs.astype(int)
        fy = ys - y0; fx = xs - x0
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; cc = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        v = (a * (1 - fx) + b * fx) * (1 - fy[:, None]) + (cc * (1 - fx) + d * fx) * fy[:, None]
        out += v * amp; tot += amp; amp *= 0.5
    return out / tot


def to_img(a):
    return Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))


def hexc(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def rgb(h):
    return tuple(int(v * 255) for v in hexc(h))


def normal_from_height(h, strength=4.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h); l = np.sqrt(gx * gx + gy * gy + nz * nz)
    return to_img(np.stack([-gx / l, gy / l, nz / l], -1) * 0.5 + 0.5)


def paper(w, h, base, seed):
    nz = noise(w, h, 8, 4, seed)
    a = hexc(base) * (0.92 + 0.08 * nz[..., None])
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / (0.08 * min(w, h))
    a *= (0.82 + 0.18 * np.clip(edge, 0, 1))[..., None] * np.array([1, 0.97, 0.9])
    return to_img(a)


def age(img, amount, seed, yellow=0.12, tears=False):
    a = np.array(img.convert('RGB')).astype(float) / 255
    h, w = a.shape[:2]
    nz = noise(w, h, 10, 5, seed)
    fade = np.clip((nz - 0.4) * 2, 0, 1)[..., None] * amount
    a = a * (1 - fade) + np.array([0.78, 0.72, 0.6]) * fade * 0.6 + a * fade * 0.4
    a = a * (1 - yellow) + a * np.array([1.0, 0.93, 0.75]) * yellow
    img = to_img(a)
    d = ImageDraw.Draw(img, 'RGBA')
    rr = random.Random(seed)
    for _ in range(2):   # a mug ring or two
        cx, cy, r = rr.randint(0, w), rr.randint(0, h), rr.randint(w // 12, w // 6)
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(110, 75, 40, 38), width=max(2, w // 140))
    if tears:
        d.polygon([(w, 0), (w - w // 8, 0), (w, h // 14)], fill=(30, 22, 16, 255))
        d.polygon([(0, h), (w // 12, h), (0, h - h // 20)], fill=(30, 22, 16, 255))
    return img


def ctext(d, xy, text, f, fill, spacing=6):
    d.multiline_text(xy, text, font=f, fill=fill, anchor="mm", align="center", spacing=spacing)


def save(img, name):
    img.save(os.path.join(OUT, name)); print("wrote", name, img.size)


# ------------------------------------------------------------ the Ramblers poster
def figure(d, x, base_y, s, kind, ink):
    """A silhouetted string-band player, about 300*s px tall, standing at (x, base_y)."""
    def E(cx, cy, rx, ry): d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=ink)
    head_y = base_y - 300 * s
    E(x, head_y, 20 * s, 24 * s)                                    # head
    d.polygon([(x - 34 * s, head_y - 14 * s), (x + 34 * s, head_y - 14 * s),
               (x + 22 * s, head_y - 30 * s), (x - 22 * s, head_y - 30 * s)], fill=ink)  # hat brim/crown
    d.rectangle((x - 46 * s, head_y - 16 * s, x + 46 * s, head_y - 10 * s), fill=ink)
    d.polygon([(x - 34 * s, head_y + 26 * s), (x + 34 * s, head_y + 26 * s),
               (x + 40 * s, base_y - 140 * s), (x - 40 * s, base_y - 140 * s)], fill=ink)  # torso
    d.polygon([(x - 36 * s, base_y - 145 * s), (x - 4 * s, base_y - 145 * s), (x - 12 * s, base_y), (x - 34 * s, base_y)], fill=ink)
    d.polygon([(x + 4 * s, base_y - 145 * s), (x + 36 * s, base_y - 145 * s), (x + 34 * s, base_y), (x + 12 * s, base_y)], fill=ink)
    d.rectangle((x - 40 * s, base_y - 6 * s, x - 6 * s, base_y + 4 * s), fill=ink)   # boots
    d.rectangle((x + 6 * s, base_y - 6 * s, x + 44 * s, base_y + 4 * s), fill=ink)
    if kind == "fiddle":     # fiddle under the chin, bow out to the side
        d.polygon([(x - 10 * s, head_y + 40 * s), (x + 70 * s, head_y + 20 * s), (x + 76 * s, head_y + 34 * s), (x - 4 * s, head_y + 56 * s)], fill=ink)
        E(x + 30 * s, head_y + 40 * s, 26 * s, 16 * s)
        d.line((x + 110 * s, head_y - 30 * s, x - 20 * s, head_y + 110 * s), fill=ink, width=max(2, int(4 * s)))
        d.line((x + 30 * s, head_y + 60 * s, x + 80 * s, head_y + 95 * s), fill=ink, width=int(16 * s))   # bowing arm
    elif kind == "guitar":   # guitar across the body, neck up and left
        E(x + 8 * s, base_y - 150 * s, 46 * s, 40 * s); E(x - 8 * s, base_y - 195 * s, 36 * s, 30 * s)
        d.line((x - 20 * s, base_y - 200 * s, x - 120 * s, base_y - 290 * s), fill=ink, width=int(14 * s))
        d.rectangle((x - 132 * s, base_y - 306 * s, x - 112 * s, base_y - 282 * s), fill=ink)
    elif kind == "banjo":    # round pot, long neck
        E(x + 10 * s, base_y - 170 * s, 44 * s, 44 * s)
        d.line((x, base_y - 180 * s, x + 130 * s, base_y - 300 * s), fill=ink, width=int(12 * s))
    elif kind == "bass":     # upright bass taller than the player, beside him
        bx = x + 70 * s
        E(bx, base_y - 70 * s, 52 * s, 66 * s); E(bx, base_y - 160 * s, 42 * s, 48 * s)
        d.line((bx, base_y - 190 * s, bx - 6 * s, base_y - 370 * s), fill=ink, width=int(14 * s))
        E(bx - 6 * s, base_y - 378 * s, 10 * s, 16 * s)
        d.line((bx, base_y, bx, base_y + 10 * s), fill=ink, width=int(6 * s))
        d.line((x + 30 * s, base_y - 200 * s, bx - 20 * s, base_y - 230 * s), fill=ink, width=int(16 * s))  # arm on the neck


def ramblers():
    W, H = 900, 1200
    img = paper(W, H, 'E7D4A6', 81)
    a = np.array(img).astype(float) / 255
    # Dusk sky in the top two thirds: deep blue fading to warm amber at the horizon.
    yy = np.linspace(0, 1, H)[:, None, None]
    sky = hexc('1d2a4a') * (1 - yy / 0.72) + hexc('d78a3c') * (yy / 0.72)
    mask = (np.arange(H) < int(H * 0.72))[:, None, None] * np.ones((1, W, 1))
    inset = np.zeros((H, W, 1)); inset[40:int(H * 0.72), 40:W - 40] = 1
    a = a * (1 - inset * 0.9) + sky * inset * 0.9
    img = to_img(a); d = ImageDraw.Draw(img, 'RGBA')
    horizon = int(H * 0.72)
    ink = (30, 22, 24)
    # Fair lights: a Ferris wheel of bulbs and strings of lights swagged across.
    cx, cy, r = 640, horizon - 250, 210
    glow = Image.new('RGBA', (W, H), (0, 0, 0, 0)); g = ImageDraw.Draw(glow)
    for k in range(24):
        ang = k * math.pi / 12
        d.line((cx, cy, cx + r * math.cos(ang), cy + r * math.sin(ang)), fill=(40, 30, 40, 160), width=3)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(40, 30, 40, 200), width=6)
    for k in range(36):
        ang = k * math.pi / 18
        bx, by = cx + r * math.cos(ang), cy + r * math.sin(ang)
        col = (255, 214, 120) if k % 3 else (255, 120, 80)
        g.ellipse((bx - 16, by - 16, bx + 16, by + 16), fill=col + (90,))
        d.ellipse((bx - 6, by - 6, bx + 6, by + 6), fill=col + (255,))
    d.polygon([(cx, cy), (cx - 120, horizon), (cx - 100, horizon)], fill=(40, 30, 40, 230))
    d.polygon([(cx, cy), (cx + 120, horizon), (cx + 100, horizon)], fill=(40, 30, 40, 230))
    for row, (y0, sag) in enumerate(((150, 70), (230, 90))):
        pts = [(40 + i * (W - 80) / 20, y0 + sag * math.sin(math.pi * (i % 10) / 10)) for i in range(21)]
        d.line(pts, fill=(30, 25, 30, 200), width=2)
        for i, (px, py) in enumerate(pts[1:-1]):
            col = [(255, 90, 70), (255, 210, 110), (120, 200, 255), (130, 230, 120)][(i + row) % 4]
            g.ellipse((px - 14, py - 6, px + 14, py + 22), fill=col + (80,))
            d.ellipse((px - 5, py + 2, px + 5, py + 14), fill=col + (255,))
    # a striped tent at the left on the horizon
    d.polygon([(70, horizon), (190, horizon - 150), (310, horizon)], fill=(150, 40, 34, 255))
    for k in range(5):
        d.polygon([(70 + k * 48, horizon), (190, horizon - 150), (94 + k * 48, horizon)], fill=(230, 205, 160, 255))
    glow = glow.filter(ImageFilter.GaussianBlur(9))
    img = Image.alpha_composite(img.convert('RGBA'), glow).convert('RGB'); d = ImageDraw.Draw(img)
    # The stage: a plank edge, and the band in silhouette against the lights.
    d.rectangle((40, horizon - 8, W - 40, horizon + 14), fill=ink)
    for kind, x, s in (("fiddle", 210, 1.05), ("guitar", 400, 1.0), ("banjo", 560, 0.98), ("bass", 700, 1.04)):
        figure(d, x, horizon - 8, s, kind, ink)
    # Lettering on the paper below.
    red = (150, 40, 30)
    ctext(d, (W // 2, horizon + 78), "THE COLDWATER", font(F_COND, 82), ink)
    ctext(d, (W // 2, horizon + 178), "RAMBLERS", font(F_COND, 132), red)
    ctext(d, (W // 2, horizon + 262), "Live at the County Fair", font(F_SCRIPT, 54), ink)
    ctext(d, (W // 2, horizon + 316), "SATURDAY NIGHT  ·  GRANDSTAND  ·  8 PM", font(F_SANS, 26), ink)
    d.rectangle((40, 40, W - 41, H - 41), outline=ink, width=5)
    return age(img, 0.32, 82, tears=True)


# ------------------------------------------------------------ acoustic ceiling tiles
def ceiling(n=2048, tiles=4):
    """4 x 4 tiles of 2 ft (0.6 m) mineral-fibre tile in a white T-bar grid, one
    texture per 2.4 m so the water stains don't repeat on every tile."""
    rng = np.random.default_rng(5)
    t = n // tiles
    base = hexc('d6d0c0')
    h = noise(n, n, 64, 3, 41)
    a = np.ones((n, n, 3)) * base * (0.94 + 0.06 * h[..., None])
    # Fine fissured speckle: lots of tiny dark pits plus short worm-like fissures.
    height = np.ones((n, n)) * 0.6 + 0.04 * h
    pits = rng.random((n, n)) > 0.93
    a[pits] *= 0.78; height[pits] -= 0.12
    img = to_img(a); d = ImageDraw.Draw(img)
    hd = Image.fromarray((height * 255).astype(np.uint8)); hdd = ImageDraw.Draw(hd)
    for _ in range(9000):
        x, y = rng.integers(0, n, 2); L = rng.integers(3, 9); ang = rng.random() * math.pi
        x2, y2 = x + L * math.cos(ang), y + L * math.sin(ang)
        d.line((x, y, x2, y2), fill=(150, 144, 130), width=1)
        hdd.line((x, y, x2, y2), fill=100, width=1)
    a = np.array(img).astype(float) / 255
    height = np.array(hd).astype(float) / 255
    # Each tile a touch different in tone (installed over years from different boxes).
    for i in range(tiles):
        for j in range(tiles):
            a[i * t:(i + 1) * t, j * t:(j + 1) * t] *= 0.97 + 0.05 * rng.random()
    # Bevelled tile edges, then the painted steel T-grid between tiles.
    yy, xx = np.mgrid[0:n, 0:n]
    lx = xx % t; ly = yy % t
    edge = np.minimum.reduce([lx, ly, t - 1 - lx, t - 1 - ly]).astype(float)
    bevel = np.clip(edge / 14.0, 0, 1)
    height = height * (0.4 + 0.6 * bevel)
    a *= (0.8 + 0.2 * bevel)[..., None]
    grid = edge < 7
    a[grid] = hexc('e6e3dc') * 0.95
    height[grid] = 0.95
    groove = (edge >= 7) & (edge < 9)
    a[groove] *= 0.55; height[groove] = 0.2
    # A few subtle water stains: tan rings with a darker tide line, on 3 tiles only.
    for (ti, tj, rr, sd) in ((1, 2, 0.34, 1), (3, 0, 0.22, 2), (2, 3, 0.18, 3)):
        cx, cy = (tj + 0.5 + 0.15 * (sd - 2)) * t, (ti + 0.45) * t
        r = rr * t
        wob = noise(n, n, 6, 3, 60 + sd)
        dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / r + (wob - 0.5) * 0.6
        inside = np.clip(1.0 - dist, 0, 1)
        ring = np.exp(-((dist - 1.0) ** 2) / 0.01)
        tint = np.array([0.93, 0.85, 0.68])
        k = (inside * 0.3)[..., None]
        a = a * (1 - k) + a * tint * k
        kr = (ring * 0.2)[..., None]
        a = a * (1 - kr) + a * np.array([0.72, 0.6, 0.42]) * kr
    return to_img(a), normal_from_height(height, 3.0)


# ------------------------------------------------------------ record sleeves
SLEEVES = [
    # file, title, artist, label, palette (bg, ink, accent), motif
    ("sleeve_wailana", "Wailana Waltz", "Louise & Ferera", "Hawaiian Guitars", ('1f4d5c', 'f1e3c2', 'e0a24a'), "moon_palms"),
    ("sleeve_kilima", "Kilima Waltz", "Kaili & Lua", "Steel Guitar Duet", ('6d2b3d', 'f2dfc0', 'e9b45a'), "waves"),
    ("sleeve_sallie", "Sallie Johnson", "Eck Robertson", "Old Time Fiddle", ('d9c49a', '2c2117', 'a3362a'), "fiddle"),
    ("sleeve_kawaihau", "Kawaihau Waltz", "Louise & Ferera", "Hawaiian Guitars", ('2f5a3a', 'f0e2c4', 'f0c060'), "hibiscus"),
    ("sleeve_buffalo", "The Buffalo Rag", "Vess L. Ossman", "Banjo Solo", ('e3b44b', '2a1c12', '9b2b22'), "banjo"),
    ("sleeve_moe_uhane", "Moe Uhane Waltz", "Louise & Ferera", "Hawaiian Guitars", ('20304f', 'efe0c0', 'c98bb9'), "moon_palms2"),
    ("sleeve_missouri", "Missouri Waltz", "Victor Military Band", "Band Record", ('8a2a24', 'f1e1c0', '1f3352'), "drum"),
]


def sleeve(spec, seed):
    name, title, artist, label, (bg, inkh, acch), motif = spec
    W = H = 768
    img = paper(W, H, bg, seed); d = ImageDraw.Draw(img, 'RGBA')
    ink, acc = rgb(inkh), rgb(acch)
    d.rectangle((26, 26, W - 27, H - 27), outline=ink, width=6)
    d.rectangle((40, 40, W - 41, H - 41), outline=ink + (140,), width=2)
    cx, cy = W // 2, 330
    if motif in ("moon_palms", "moon_palms2"):
        mr = 120 if motif == "moon_palms" else 95
        d.ellipse((cx - mr + 60, cy - mr - 60, cx + mr + 60, cy + mr - 60), fill=acc)
        for k in range(5):
            d.line((80, 470 + k * 16, W - 80, 470 + k * 16), fill=ink + (90 + k * 30,), width=3)
        for px, lean in ((200, -1), (560, 1)):
            pts = [(px + lean * (i ** 1.4) * 2.2, 470 - i * 14) for i in range(18)]
            d.line(pts, fill=ink, width=14)
            tx, ty = pts[-1]
            for k in range(7):
                ang = math.pi * (0.9 + k * 0.2) + lean * 0.2
                d.line([(tx, ty)] + [(tx + math.cos(ang) * j * 18, ty + math.sin(ang) * j * 18 + (j * j) * 1.6) for j in range(1, 7)],
                       fill=ink, width=9)
    elif motif == "waves":
        for k in range(6):
            pts = [(x, cy + 40 + k * 26 + 14 * math.sin(x / 40 + k)) for x in range(70, W - 70, 6)]
            d.line(pts, fill=(acc if k % 2 else ink) + (255,), width=6)
        d.ellipse((cx - 70, cy - 170, cx + 70, cy - 30), outline=acc, width=8)
        for k in range(12):
            ang = k * math.pi / 6
            d.line((cx + math.cos(ang) * 90, cy - 100 + math.sin(ang) * 90, cx + math.cos(ang) * 120,
                    cy - 100 + math.sin(ang) * 120), fill=acc, width=6)
    elif motif == "fiddle":
        # a big fiddle and bow, crossed
        d.ellipse((cx - 95, cy - 20, cx + 95, cy + 170), fill=ink)
        d.ellipse((cx - 75, cy - 150, cx + 75, cy + 20), fill=ink)
        d.rectangle((cx - 50, cy - 40, cx + 50, cy + 10), fill=rgb(bg))
        d.ellipse((cx - 50, cy - 70, cx - 10, cy + 40), fill=ink); d.ellipse((cx + 10, cy - 70, cx + 50, cy + 40), fill=ink)
        d.rectangle((cx - 12, cy - 300, cx + 12, cy - 140), fill=ink)
        d.ellipse((cx - 22, cy - 330, cx + 22, cy - 290), fill=ink)
        for k in (-1, 1):
            d.arc((cx + k * 30 - 14, cy + 10, cx + k * 30 + 14, cy + 90), 90 if k > 0 else 270, 270 if k > 0 else 90, fill=acc, width=5)
        d.line((cx - 230, cy + 150, cx + 220, cy - 210), fill=acc, width=8)
    elif motif == "hibiscus":
        for k in range(5):
            ang = k * 2 * math.pi / 5 - math.pi / 2
            px, py = cx + math.cos(ang) * 90, cy + math.sin(ang) * 90
            d.ellipse((px - 85, py - 85, px + 85, py + 85), fill=acc + (230,))
        d.ellipse((cx - 30, cy - 30, cx + 30, cy + 30), fill=ink)
        d.line((cx, cy, cx + 80, cy - 140), fill=ink, width=8)
        for k in range(5):
            d.ellipse((cx + 70 + k * 3, cy - 150 - k * 8, cx + 86 + k * 3, cy - 134 - k * 8), fill=ink)
    elif motif == "banjo":
        d.ellipse((cx - 150, cy - 40, cx + 150, cy + 260 - 40), outline=ink, width=18)
        d.ellipse((cx - 128, cy - 18, cx + 128, cy + 238 - 40), fill=(245, 235, 210))
        for k in range(24):
            ang = k * math.pi / 12
            d.ellipse((cx + math.cos(ang) * 150 - 7, cy + 90 + math.sin(ang) * 150 - 7,
                       cx + math.cos(ang) * 150 + 7, cy + 90 + math.sin(ang) * 150 + 7), fill=acc)
        d.rectangle((cx - 16, cy - 300, cx + 16, cy - 40), fill=ink)
        d.polygon([(cx - 30, cy - 300), (cx + 30, cy - 300), (cx + 22, cy - 350), (cx - 22, cy - 350)], fill=ink)
        for k in range(5):
            d.line((cx - 6 + k * 3, cy - 300, cx - 30 + k * 15, cy + 140), fill=(80, 70, 60), width=2)
    elif motif == "drum":
        d.ellipse((cx - 170, cy - 140, cx + 170, cy - 40), fill=acc)
        d.rectangle((cx - 170, cy - 90, cx + 170, cy + 110), fill=acc)
        d.ellipse((cx - 170, cy + 60, cx + 170, cy + 160), fill=acc)
        d.ellipse((cx - 160, cy - 134, cx + 160, cy - 46), fill=(235, 225, 200))
        for k in range(9):
            x0 = cx - 170 + k * 42.5
            d.line((x0, cy - 80, x0 + 42, cy + 120), fill=ink, width=5)
            d.line((x0 + 42, cy - 80, x0, cy + 120), fill=ink, width=5)
        for s_ in (-1, 1):
            d.line((cx + s_ * 40, cy - 100, cx + s_ * 210, cy - 260), fill=ink, width=12)
            d.ellipse((cx + s_ * 210 - 16, cy - 276, cx + s_ * 210 + 16, cy - 244), fill=ink)
    # Lettering.
    ctext(d, (cx, 590), title.upper(), font(F_COND, 74 if len(title) < 15 else 62), ink)
    ctext(d, (cx, 655), artist, font(F_SCRIPT, 40), ink)
    ctext(d, (cx, 705), label.upper() + "   ·   78 R.P.M.", font(F_SANS, 22), ink + (200,))
    # Ring wear where the record has pressed through the card for decades.
    d.ellipse((cx - 300, H // 2 - 300, cx + 300, H // 2 + 300), outline=(0, 0, 0, 34), width=10)
    return age(img, 0.3, seed, yellow=0.16)


# ------------------------------------------------------------ station exterior
def station_letters():
    """KVLT 1340 lettering for the front entrance canopy (cream on transparent)."""
    W, H = 1600, 320
    img = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    ctext(d, (W // 2, 120), "KVLT  1340", font(F_COND, 210), (226, 214, 186, 255))
    ctext(d, (W // 2, 270), "THE VOICE OF THE VALLEY", font(F_SANS, 54), (226, 214, 186, 255))
    return img


def office_window(seed, lit=False):
    """A dark upstairs office window: grimy glass, half-drawn blind, a hint of a desk."""
    W, H = 256, 384
    rng = random.Random(seed)
    a = np.ones((H, W, 3)) * hexc('0b0d12')
    nz = noise(W, H, 6, 4, seed)
    a *= (0.7 + 0.6 * nz[..., None])
    img = to_img(a); d = ImageDraw.Draw(img, 'RGBA')
    blind = rng.randint(60, 220)
    for y in range(0, blind, 9):
        d.rectangle((0, y, W, y + 6), fill=(46, 44, 40, 255))
    if rng.random() < 0.6:
        d.rectangle((40, H - 120, 200, H - 100), fill=(16, 16, 18, 255))       # desk edge
        d.rectangle((150, H - 170, 190, H - 120), fill=(20, 20, 22, 255))      # monitor/lamp shape
    if rng.random() < 0.3:   # one broken pane
        d.polygon([(rng.randint(0, W), 0), (W, rng.randint(0, H // 2)), (W, 0)], fill=(4, 4, 6, 255))
    grime = noise(W, H, 3, 3, seed + 9)
    a = np.array(img).astype(float) / 255
    a = a * 0.85 + 0.15 * np.clip(grime, 0, 1)[..., None] * np.array([0.22, 0.2, 0.17])
    return to_img(a)


def garage_door():
    W, H = 1024, 768
    a = np.ones((H, W, 3)) * hexc('6f7266')
    nz = noise(W, H, 10, 5, 91)
    a *= (0.8 + 0.3 * nz[..., None])
    img = to_img(a); d = ImageDraw.Draw(img, 'RGBA')
    for k in range(1, 4):            # four sectional panels
        y = k * H // 4
        d.rectangle((0, y - 5, W, y + 5), fill=(30, 32, 30, 255))
    for k in range(4):
        for j in range(4):
            x0 = 40 + j * 245; y0 = k * H // 4 + 26
            d.rectangle((x0, y0, x0 + 200, y0 + H // 4 - 52), outline=(50, 52, 48, 255), width=6)
    for j in range(4):                # a row of small windows in the second panel, painted over
        x0 = 70 + j * 245; y0 = H // 4 + 50
        d.rectangle((x0, y0, x0 + 140, y0 + 70), fill=(22, 24, 26, 255))
    rust = np.clip((noise(W, H, 16, 4, 92) - 0.6) * 3, 0, 1)
    a = np.array(img).astype(float) / 255
    a = a * (1 - rust[..., None] * 0.7) + np.array([0.33, 0.16, 0.07]) * rust[..., None] * 0.7
    yy = np.linspace(0, 1, H)[:, None, None]
    a *= 0.75 + 0.25 * (1 - yy)       # dirt kicked up along the bottom
    img = to_img(a); d = ImageDraw.Draw(img)
    ctext(d, (W // 2, H // 8 + 4), "NO PARKING  ·  STATION VEHICLES", font(F_SANS, 38), (200, 190, 160))
    return img


def van_livery():
    """Side lettering for the station van, on transparent: the van's paint and red
    stripe are modelled, this only adds the KVLT 1340 'Mobile Unit' sign-writing."""
    W, H = 1024, 512
    img = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    ctext(d, (W // 2 - 60, 200), "KVLT 1340", font(F_COND, 190), rgb('2a201a') + (255,))
    ctext(d, (W // 2 + 230, 330), "MOBILE UNIT", font(F_SANS, 44), rgb('7e2419') + (255,))
    ctext(d, (W // 2, 420), "THE VOICE OF THE VALLEY", font(F_SANS, 30), rgb('2a201a') + (255,))
    # chip the paint a little so it isn't too clean
    a = np.array(img).astype(float)
    holes = noise(W, H, 40, 3, 97) > 0.68
    a[..., 3][holes] *= 0.15
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


# ------------------------------------------------------------ the man in the lot
def _man(d, cx, s, canvas_h, hands_up=False, reach=False):
    """A tall, thin man in a long overcoat and a narrow-brimmed hat, drawn at s px
    per cm with his feet at the bottom of the canvas."""
    K = (0, 0, 0, 255)
    H = 188 * s
    top = canvas_h - H - 6
    head_y = top + 16 * s                          # top of the skull
    d.ellipse((cx - 8.5 * s, head_y, cx + 8.5 * s, head_y + 23 * s), fill=K)
    d.polygon([(cx - 15 * s, head_y + 5 * s), (cx + 15 * s, head_y + 5 * s), (cx + 9 * s, head_y + 2 * s),
               (cx + 8 * s, head_y - 7 * s), (cx - 8 * s, head_y - 7 * s), (cx - 9 * s, head_y + 2 * s)], fill=K)
    neck = head_y + 22 * s
    d.rectangle((cx - 4.5 * s, neck - 2 * s, cx + 4.5 * s, neck + 6 * s), fill=K)
    sh = neck + 5 * s
    d.polygon([(cx - 21 * s, sh + 7 * s), (cx - 14 * s, sh), (cx + 14 * s, sh), (cx + 21 * s, sh + 7 * s),
               (cx + 23 * s, top + 140 * s), (cx - 23 * s, top + 140 * s)], fill=K)          # overcoat
    d.polygon([(cx - 11 * s, top + 138 * s), (cx - 3 * s, top + 138 * s), (cx - 4 * s, top + H), (cx - 10 * s, top + H)], fill=K)
    d.polygon([(cx + 3 * s, top + 138 * s), (cx + 11 * s, top + 138 * s), (cx + 10 * s, top + H), (cx + 4 * s, top + H)], fill=K)
    d.rectangle((cx - 13 * s, top + H - 3.5 * s, cx - 3 * s, top + H), fill=K)
    d.rectangle((cx + 3 * s, top + H - 3.5 * s, cx + 14 * s, top + H), fill=K)
    if hands_up:   # one hand pressed flat on the glass beside his face, the other hanging
        d.polygon([(cx + 19 * s, sh + 6 * s), (cx + 24 * s, sh + 9 * s), (cx + 25 * s, top + 112 * s),
                   (cx + 19 * s, top + 112 * s)], fill=K)
        for sd in (-1,):
            ex, ey = cx + sd * 27 * s, sh + 30 * s          # elbow
            hx, hy = cx + sd * 21 * s, head_y + 12 * s      # palm
            d.line((cx + sd * 18 * s, sh + 4 * s, ex, ey), fill=K, width=int(9 * s))
            d.line((ex, ey, hx, hy + 8 * s), fill=K, width=int(7 * s))
            d.ellipse((hx - 5.5 * s, hy - 4 * s, hx + 5.5 * s, hy + 8 * s), fill=K)
            for f in range(4):
                fx = hx - 5 * s + f * 3.2 * s
                d.rounded_rectangle((fx, hy - 13 * s + abs(f - 1.5) * 1.6 * s, fx + 2.2 * s, hy), radius=s, fill=K)
            tx0, tx1 = sorted((hx - sd * 9.5 * s, hx - sd * 4.5 * s))   # thumb, toward the head
            d.rounded_rectangle((tx0, hy - 1 * s, tx1, hy + 3 * s), radius=s, fill=K)
    else:
        for sd in (-1, 1):   # arms hanging close to the coat
            if reach and sd < 0:
                continue
            d.polygon([(cx + sd * 19 * s, sh + 6 * s), (cx + sd * 24 * s, sh + 9 * s), (cx + sd * 25 * s, top + 112 * s),
                       (cx + sd * 19 * s, top + 112 * s)], fill=K)
    if reach:      # one long hand curled round the edge of the window frame
        d.line((cx - 18 * s, sh + 6 * s, cx - 34 * s, sh + 18 * s), fill=K, width=int(8 * s))
        d.line((cx - 34 * s, sh + 18 * s, cx - 46 * s, sh + 2 * s), fill=K, width=int(6.5 * s))
        for f in range(4):
            fy = sh - 6 * s + f * 3.4 * s
            d.rounded_rectangle((cx - 60 * s, fy, cx - 44 * s, fy + 2.4 * s), radius=1.2 * s, fill=K)


def man_figure(kind):
    W, H = 420 * 2, 780 * 2
    img = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(img)
    s = 7.8
    if kind == "peek":
        _man(d, W // 2 + 90, s, H, reach=True)
        img = img.rotate(9, resample=Image.BICUBIC, center=(W // 2 + 90, H - 20))   # leaning in toward the glass
    elif kind == "hands":
        _man(d, W // 2, s, H, hands_up=True)
    return img.resize((W // 2, H // 2), Image.LANCZOS)


def decal_dust(n=1024):
    """Grey-brown dust and grime for projecting down onto the desk; alpha = how thick."""
    nz = noise(n, n, 6, 5, 501) * 0.6 + noise(n, n, 40, 2, 502) * 0.4
    a = np.clip((nz - 0.38) * 1.8, 0, 1)
    speck = (np.random.default_rng(503).random((n, n)) > 0.985) * 0.6
    a = np.clip(a * 0.75 + speck, 0, 1)
    rgbv = np.ones((n, n, 3)) * np.array([0.42, 0.38, 0.32])
    rgbv *= (0.8 + 0.3 * noise(n, n, 12, 3, 504))[..., None]
    out = np.concatenate([rgbv, a[..., None]], -1)
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), 'RGBA')


def brick(n=1024):
    """Running-bond red brick with recessed mortar: 6 bricks x 16 courses per 1.2 m tile."""
    rng = np.random.default_rng(611)
    courses, per = 16, 6
    ch = n // courses; bw = n // per
    a = np.zeros((n, n, 3)); h = np.zeros((n, n))
    mortar = hexc('8d8478')
    nz = noise(n, n, 48, 3, 612)
    big = noise(n, n, 4, 3, 613)
    yy, xx = np.mgrid[0:n, 0:n]
    row = yy // ch
    off = (row % 2) * (bw // 2)
    col_i = ((xx + off) // bw) % per
    lx = (xx + off) % bw; ly = yy % ch
    mw = max(3, n // 160)
    is_m = (lx < mw) | (ly < mw)
    tones = rng.random((courses, per + 1))
    base_a, base_b = hexc('7a2e1f'), hexc('a24a32')
    tone = tones[row, col_i][..., None]
    bc = base_a * (1 - tone) + base_b * tone
    dark = (rng.random((courses, per + 1)) > 0.85)[row, col_i][..., None]
    bc = bc * (1 - 0.3 * dark)
    a = bc * (0.82 + 0.25 * nz[..., None]) * (0.9 + 0.15 * big[..., None])
    a[is_m] = mortar * (0.85 + 0.2 * nz[is_m][..., None])
    edge = np.minimum.reduce([lx - mw, ly - mw, bw - 1 - lx, ch - 1 - ly]).astype(float)
    h = np.where(is_m, 0.2, 0.75 + 0.1 * np.clip(edge / 4.0, 0, 1) + 0.08 * nz)
    # soot and efflorescence streaks
    streak = np.clip((noise(n, n, 3, 4, 614) - 0.55) * 2.5, 0, 1)[..., None]
    a = a * (1 - 0.35 * streak)
    return to_img(a), normal_from_height(h, 5.0)


if __name__ == "__main__":
    random.seed(3)
    save(ramblers(), "poster_ramblers.png")
    a, n = ceiling(); save(a, "ceiling_albedo.png"); save(n, "ceiling_normal.png")
    for i, spec in enumerate(SLEEVES):
        save(sleeve(spec, 200 + i), spec[0] + ".png")
    save(station_letters(), "station_letters.png")
    for i in range(4):
        save(office_window(300 + i), "office_window_%d.png" % i)
    save(garage_door(), "garage_door.png")
    save(van_livery(), "van_livery.png")
    save(man_figure("peek"), "figure_peek.png")
    save(man_figure("hands"), "figure_hands.png")
    save(decal_dust(), "decal_dust.png")
    a, n = brick(); save(a, "brick_albedo.png"); save(n, "brick_normal.png")
