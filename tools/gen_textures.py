"""Generates the booth's surface textures and wall posters as PNGs.

Run:  python3 gen_textures.py OUT_DIR
Everything is procedural (numpy noise + PIL drawing) so it can be regenerated and
tweaked in code. Colours are base colours (albedo); the warm look comes from the
lights in the game, not from the textures.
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
F_HAND = G + "ofl/comicrelief/ComicRelief-Regular.ttf"
F_HANDB = G + "ofl/comicrelief/ComicRelief-Bold.ttf"
F_SCRIPT = G + "Lora-Italic-Variable.ttf"
rng = np.random.default_rng(7)
random.seed(7)


def font(path, size, weight=None):
    f = ImageFont.truetype(path, size)
    if weight:
        try:
            f.set_variation_by_axes([weight])
        except Exception:
            pass
    return f


def tile_noise(n, cells, octaves=4, seed=0):
    """Seamless value noise in [0,1] (bilinear, wraps at the edges)."""
    r = np.random.default_rng(seed)
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = cells * 2 ** o
        grid = r.random((c, c))
        y = np.linspace(0, c, n, endpoint=False)
        y0 = np.floor(y).astype(int); fy = y - y0
        fy = fy * fy * (3 - 2 * fy)
        a = grid[y0 % c][:, y0 % c]; b = grid[y0 % c][:, (y0 + 1) % c]
        cc = grid[(y0 + 1) % c][:, y0 % c]; d = grid[(y0 + 1) % c][:, (y0 + 1) % c]
        fx = fy[None, :]; fyy = fy[:, None]
        v = (a * (1 - fx) + b * fx) * (1 - fyy) + (cc * (1 - fx) + d * fx) * fyy
        out += v * amp; tot += amp; amp *= 0.5
    return out / tot


def srgb(img):
    return Image.fromarray(np.clip(img * 255, 0, 255).astype(np.uint8))


def normal_from_height(h, strength=4.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    nz = np.ones_like(h)
    l = np.sqrt(gx * gx + gy * gy + nz * nz)
    n = np.stack([-gx / l, gy / l, nz / l], -1)   # OpenGL-style (Godot)
    return srgb(n * 0.5 + 0.5)


def hexc(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


# ---------------------------------------------------------------- surfaces
def wall_planks(n=1024, planks=10):
    """1 m x 1 m of vertical tongue-and-groove walnut planks (10 cm wide)."""
    x = np.linspace(0, planks, n, endpoint=False)
    pid = np.floor(x).astype(int); fx = x - pid
    # wood grain: stretched noise along Y, offset per plank
    grain = np.zeros((n, n))
    for p in range(planks):
        cols = pid == p
        g = tile_noise(n, 3, 5, seed=100 + p)
        streak = tile_noise(n, 2, 3, seed=200 + p)
        gg = np.sin((np.tile(x[None, :], (n, 1)) * 18 + g * 9 + streak * 4) * math.pi) * 0.5 + 0.5
        grain[:, cols] = (0.6 * gg + 0.4 * g)[:, cols]
    base = hexc('3E2A1F'); light = hexc('6A4632'); dark = hexc('24170f')
    tone = np.array([random.uniform(-0.12, 0.12) for _ in range(planks)])[pid][None, :]
    t = np.clip(grain + tone, 0, 1)[..., None]
    col = dark * (1 - t) + light * t
    col = col * 0.55 + base * 0.45
    # V-groove between planks
    groove = np.clip(1 - np.minimum(fx, 1 - fx) / 0.035, 0, 1)[None, :]
    col = col * (1 - groove[..., None] * 0.75)
    # grime gathering low on the wall and in the grooves, slight fade near the top
    yy = np.linspace(0, 1, n)[:, None]
    grime = tile_noise(n, 6, 4, seed=5)
    col = col * (0.88 + 0.12 * grime[..., None])
    rough = 0.62 + 0.15 * (1 - t[..., 0]) + groove * 0.2
    height = 1 - groove ** 0.7 * 0.9 + (grain - 0.5) * 0.04
    return srgb(col), srgb(np.repeat(rough[..., None], 3, -1)), normal_from_height(height, 6.0)


def carpet(n=512):
    h = tile_noise(n, 64, 2, seed=11) * 0.7 + tile_noise(n, 8, 3, seed=12) * 0.3
    speck = (rng.random((n, n)) > 0.985) * 0.25
    base = hexc('3b1f18'); hi = hexc('5e3426')
    t = np.clip(h + speck, 0, 1)[..., None]
    col = base * (1 - t) + hi * t
    wear = tile_noise(n, 2, 2, seed=13)[..., None]
    col = col * (0.85 + 0.25 * wear)
    return srgb(col), normal_from_height(h, 3.0)


def ceiling_tiles(n=512):
    """0.6 m acoustic tiles with pinholes and a metal T-grid."""
    col = np.ones((n, n, 3)) * hexc('c9c1ad')
    h = tile_noise(n, 32, 3, seed=21)
    col *= (0.9 + 0.1 * h[..., None])
    img = srgb(col); d = ImageDraw.Draw(img)
    for _ in range(2600):
        x, y = rng.integers(0, n, 2)
        d.ellipse((x, y, x + 2, y + 2), fill=(120, 112, 98))
    d.rectangle((0, 0, n - 1, 6), fill=(150, 146, 138)); d.rectangle((0, 0, 6, n - 1), fill=(150, 146, 138))
    stain = tile_noise(n, 3, 3, seed=22)
    a = np.array(img).astype(float) / 255
    a *= (1 - np.clip((stain - 0.62) * 2.5, 0, 0.35))[..., None] * np.array([1, 0.97, 0.9])
    hh = np.ones((n, n)); hh[:7, :] = 0.3; hh[:, :7] = 0.3
    return srgb(a), normal_from_height(hh + h * 0.05, 2.0)


# ---------------------------------------------------------------- posters
def paper(w, h, base='E4D7B8', seed=0, stains=True):
    nz = tile_noise(max(w, h), 8, 4, seed=seed)[:h, :w]
    col = hexc(base) * (0.92 + 0.08 * nz[..., None])
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]) / (0.08 * min(w, h))
    col *= (0.82 + 0.18 * np.clip(edge, 0, 1))[..., None] * np.array([1, 0.97, 0.9]) + np.array([0, 0, 0])
    img = srgb(col)
    if stains:
        d = ImageDraw.Draw(img, 'RGBA')
        for _ in range(2):
            cx, cy, r = random.randint(0, w), random.randint(0, h), random.randint(w // 10, w // 5)
            d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(120, 80, 40, 40), width=max(2, w // 120))
    return img


def centered(d, xy, text, f, fill, w=None, anchor="mm", spacing=6):
    d.multiline_text(xy, text, font=f, fill=fill, anchor=anchor, align="center", spacing=spacing)


def banner():
    W, H = 1300, 300
    img = Image.new('RGB', (W, H), tuple((hexc('6e211c') * 255).astype(int)))
    a = np.array(img).astype(float) / 255
    nz = tile_noise(W, 12, 4, seed=31)[:H, :W]
    a *= (0.8 + 0.25 * nz[..., None])
    img = srgb(a); d = ImageDraw.Draw(img)
    cream = (230, 214, 178)
    d.rectangle((14, 14, W - 15, H - 15), outline=cream, width=6)
    centered(d, (W // 2, 112), "KVLT 1340", font(F_SLAB, 150, 800), cream)
    centered(d, (W // 2, 232), "The Voice of the Valley", font(F_SCRIPT, 74), cream)
    return weather(img, 0.25)


def team_photo():
    W, H = 900, 700
    img = Image.new('RGB', (W, H), (16, 11, 8)); d = ImageDraw.Draw(img)
    d.rectangle((50, 50, W - 51, H - 120), fill=(200, 196, 186))
    ph = Image.new('L', (W - 140, H - 230), 120); pd = ImageDraw.Draw(ph)
    pw, phh = ph.size
    for r in range(4):
        y = int(phh * (0.25 + r * 0.19))
        n = 11 - (r == 0)
        for k in range(n):
            x = int(pw * (0.07 + k * 0.86 / (n - 1))) + (10 if r % 2 else 0)
            shade = random.randint(30, 70)
            pd.ellipse((x - 15, y - 34, x + 15, y - 4), fill=shade + 60)     # helmet / face
            pd.rounded_rectangle((x - 26, y - 6, x + 26, y + 70), 12, fill=shade)  # jersey
            pd.text((x, y + 30), str(random.randint(10, 89)), fill=200, anchor="mm", font=font(F_COND, 18))
    pd.rectangle((0, int(phh * 0.82), pw, phh), fill=90)
    ph = ph.filter(ImageFilter.GaussianBlur(1.6))
    nz = (tile_noise(max(pw, phh), 64, 2, seed=33)[:phh, :pw] * 40 - 20).astype(np.int16)
    ph = Image.fromarray(np.clip(np.array(ph).astype(np.int16) + nz, 0, 255).astype(np.uint8))
    img.paste(Image.merge('RGB', (ph, ph, ph.point(lambda v: v * 0.93))), (70, 70))
    centered(d, (W // 2, H - 75), "COLDWATER HIGH  FOOTBALL - '87", font(F_SLAB, 40, 700), (205, 190, 150))
    return weather(img, 0.2)


def note(lines, seed, base='EADFC4', ink=(40, 32, 60), heart=False):
    W, H = 420, 320
    img = paper(W, H, base, seed); d = ImageDraw.Draw(img)
    f = font(F_HAND, 46)
    y = 70
    for ln in lines:
        d.text((40 + random.randint(-6, 6), y), ln, font=f, fill=ink)
        y += 66
    if heart:
        x, yy = W - 40, H - 22
        d.polygon([(x, yy), (x - 22, yy - 22), (x - 12, yy - 34), (x, yy - 24), (x + 12, yy - 34), (x + 22, yy - 22)], fill=(170, 40, 40))
    d.ellipse((W // 2 - 10, 10, W // 2 + 10, 30), fill=(170, 30, 30))   # thumbtack
    return img


def landscape(seed):
    W, H = 600, 700
    img = Image.new('RGB', (W, H), (18, 12, 8)); d = ImageDraw.Draw(img)
    d.rectangle((40, 40, W - 41, H - 41), fill=(214, 204, 180))
    pic = Image.new('RGB', (W - 120, H - 120)); pw, ph = pic.size
    a = np.zeros((ph, pw, 3))
    yy = np.linspace(0, 1, ph)[:, None, None]
    a[:] = hexc('9fb3b8') * (1 - yy) + hexc('d8c9a4') * yy
    r = random.Random(seed)
    for layer, (c, base) in enumerate((('6f7f86', 0.45), ('4d5e56', 0.58), ('35473a', 0.72), ('263427', 0.86))):
        nz = tile_noise(pw, 3 + layer * 2, 4, seed=seed * 10 + layer)[0]
        ridge = (base + (nz - 0.5) * (0.35 - layer * 0.06)) * ph
        mask = np.arange(ph)[:, None] > ridge[None, :]
        a[mask] = hexc(c)
    pic = srgb(a)
    pd = ImageDraw.Draw(pic)
    for _ in range(60):   # pines
        x = r.randint(0, pw); y = int(ph * r.uniform(0.75, 0.98)); s = r.randint(18, 46)
        pd.polygon([(x, y - s * 2), (x - s // 2, y), (x + s // 2, y)], fill=(28, 40, 30))
    pic = pic.filter(ImageFilter.GaussianBlur(1.2))
    img.paste(pic, (60, 60))
    return weather(img, 0.25)


def calendar():
    W, H = 700, 900
    img = paper(W, H, 'EDE4CE', 41); d = ImageDraw.Draw(img)
    centered(d, (W // 2, 90), "OCTOBER", font(F_SLAB, 92, 800), (40, 32, 28))
    centered(d, (W // 2, 180), "1987", font(F_SLAB, 64, 700), (120, 40, 34))
    days = "SMTWTFS"; x0, y0, cw, ch = 50, 260, 86, 100
    for i, c in enumerate(days):
        centered(d, (x0 + cw * i + cw // 2, y0), c, font(F_COND, 34), (60, 50, 44))
    day = 1
    for row in range(5):
        for colm in range(7):
            k = row * 7 + colm
            if k < 4 or day > 31:
                continue
            x, y = x0 + cw * colm, y0 + 30 + ch * row
            d.rectangle((x, y, x + cw, y + ch), outline=(150, 140, 120), width=2)
            d.text((x + 8, y + 6), str(day), font=font(F_COND, 28), fill=(50, 42, 36))
            if day <= 8:   # crossed-off days in pencil
                d.line((x + 10, y + 10, x + cw - 10, y + ch - 10), fill=(90, 90, 96), width=4)
                d.line((x + cw - 10, y + 10, x + 10, y + ch - 10), fill=(90, 90, 96), width=4)
            day += 1
    d.text((x0 + cw * 5 + 6, y0 + 30 + ch * 2 + 40), "fair", font=font(F_HAND, 26), fill=(130, 40, 40))
    return img


def county_fair():
    W, H = 700, 1000
    img = paper(W, H, 'D9C08A', 51); d = ImageDraw.Draw(img)
    red = (150, 42, 32); ink = (45, 34, 28)
    centered(d, (W // 2, 140), "COUNTY", font(F_COND, 150), red)
    centered(d, (W // 2, 300), "FAIR", font(F_COND, 190), ink)
    centered(d, (W // 2, 440), "1987", font(F_SLAB, 90, 800), red)
    cx, cy, r = W // 2 + 90, 690, 150          # Ferris wheel
    d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=ink, width=8)
    d.ellipse((cx - 20, cy - 20, cx + 20, cy + 20), fill=ink)
    for k in range(12):
        a = k * math.pi / 6
        d.line((cx, cy, cx + r * math.cos(a), cy + r * math.sin(a)), fill=ink, width=4)
        d.rectangle((cx + r * math.cos(a) - 14, cy + r * math.sin(a), cx + r * math.cos(a) + 14, cy + r * math.sin(a) + 22), fill=red)
    d.polygon([(cx, cy), (cx - 110, cy + 240), (cx - 90, cy + 240)], fill=ink)
    d.polygon([(cx, cy), (cx + 110, cy + 240), (cx + 90, cy + 240)], fill=ink)
    d.polygon([(110, 900), (190, 770), (270, 900)], fill=ink)   # tent
    centered(d, (W // 2, 950), "AUG 14 - 16", font(F_COND, 64), ink)
    return weather(img, 0.45, tears=True)


def mining_sign():
    W, H = 900, 420
    img = Image.new('RGB', (W, H), (34, 44, 52)); d = ImageDraw.Draw(img)
    cream = (214, 202, 170)
    d.rectangle((16, 16, W - 17, H - 17), outline=cream, width=8)
    centered(d, (W // 2, 120), "COLDWATER", font(F_BLACK, 110), cream)
    centered(d, (W // 2, 230), "MINING CO.", font(F_BLACK, 74), cream)
    # crossed pickaxes
    for s in (-1, 1):
        d.line((W // 2 - 80 * s, 300, W // 2 + 80 * s, 390), fill=cream, width=10)
        d.arc((W // 2 + 40 * s - 60, 270, W // 2 + 40 * s + 60, 340), 200 if s > 0 else 280, 340 if s > 0 else 60, fill=cream, width=10)
    for x in (40, W - 40):
        for y in (40, H - 40):
            d.ellipse((x - 8, y - 8, x + 8, y + 8), fill=(120, 110, 96))
    return weather(img, 0.55, rust=True)


def on_air():
    W, H = 600, 200
    img = Image.new('RGB', (W, H), (60, 8, 6)); d = ImageDraw.Draw(img)
    centered(d, (W // 2, H // 2 + 4), "ON AIR", font(F_COND, 150), (255, 210, 190))
    glow = img.filter(ImageFilter.GaussianBlur(10))
    return Image.blend(img, glow, 0.35)


def weather(img, amount, tears=False, rust=False):
    a = np.array(img).astype(float) / 255
    h, w = a.shape[:2]
    nz = tile_noise(max(w, h), 10, 5, seed=int(amount * 100))[:h, :w]
    fade = np.clip((nz - 0.4) * 2, 0, 1)[..., None] * amount
    a = a * (1 - fade) + np.array([0.78, 0.72, 0.6]) * fade * 0.6 + a * fade * 0.4
    if rust:
        rs = np.clip((tile_noise(max(w, h), 20, 4, seed=77)[:h, :w] - 0.62) * 4, 0, 1)[..., None]
        a = a * (1 - rs) + np.array([0.36, 0.17, 0.08]) * rs
    img = srgb(a)
    if tears:
        d = ImageDraw.Draw(img)
        d.polygon([(w, 0), (w - 90, 0), (w, 70)], fill=(30, 22, 16))
        d.polygon([(0, h), (60, h), (0, h - 50)], fill=(30, 22, 16))
    return img


def save(img, name):
    img.save(os.path.join(OUT, name)); print("wrote", name, img.size)


a, r, n = wall_planks(); save(a, "wall_planks_albedo.png"); save(r, "wall_planks_rough.png"); save(n, "wall_planks_normal.png")
a, n = carpet(); save(a, "carpet_albedo.png"); save(n, "carpet_normal.png")
# The ceiling tiles moved to gen_textures3.py (acoustic drop-ceiling, 4x4 tiles per texture).
save(banner(), "poster_banner.png")
save(team_photo(), "poster_team_photo.png")
save(note(["Thank you for", "keepin' us", "company! -Marge"], 61, heart=True), "poster_note_marge.png")
save(note(["Best station", "in the Valley!"], 62, base='E9E2CE', heart=True), "poster_note_best.png")
save(note(["Thanks", "KVLT!"], 63, base='EFD9C6', ink=(120, 40, 40)), "poster_note_thanks.png")
save(landscape(1), "poster_landscape_1.png")
save(landscape(2), "poster_landscape_2.png")
save(calendar(), "poster_calendar.png")
save(county_fair(), "poster_county_fair.png")
save(mining_sign(), "poster_mining_sign.png")
save(on_air(), "sign_on_air.png")
