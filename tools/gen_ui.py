"""Generates the stylized UI kit for Dead Air: 9-slice panel and button textures,
slider and checkbox pieces, and the short UI sounds.

Look: late-80s broadcast gear seen through a PS3-era menu. Dark smoked-glass
panels with scanlines, amber corner brackets, and a hot red-to-amber highlight
bar that fades out to the right behind the selected item.

    python3 tools/gen_ui.py <project root>
"""
import os, sys, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
UI = os.path.join(ROOT, "art/ui")
SFX = os.path.join(ROOT, "audio/sfx")
os.makedirs(UI, exist_ok=True)
os.makedirs(SFX, exist_ok=True)

AMBER = (255, 176, 92)
HOT = (214, 70, 46)
EMBER = (122, 52, 38)


def save(img, name):
    img.save(os.path.join(UI, name))
    print("wrote", name, img.size)


def rgba(w, h):
    return np.zeros((h, w, 4), np.float32)


def to_img(a):
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def panel(n=96, m=24):
    """Smoked glass: near-black warm fill, scanlines, top sheen, thin ember
    border and bright amber corner brackets."""
    a = rgba(n, n)
    a[..., 0:3] = (16, 11, 10)
    a[..., 3] = 238
    a[::3, :, 0:3] *= 0.72            # scanlines every 3 px (tiles cleanly: 96 / 3)
    sheen = np.clip(1.0 - np.arange(n) / 10.0, 0, 1)[:, None] * 26
    a[:, :, 0:3] += sheen[..., None]
    img = to_img(a)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, n - 1, n - 1], outline=EMBER + (255,), width=1)
    d.line([(1, 1), (n - 2, 1)], fill=(255, 220, 190, 40))
    L, t = 14, 2
    for (x, y, sx, sy) in [(0, 0, 1, 1), (n - 1, 0, -1, 1), (0, n - 1, 1, -1), (n - 1, n - 1, -1, -1)]:
        d.line([(x, y), (x + sx * L, y)], fill=AMBER + (255,), width=t)
        d.line([(x, y), (x, y + sy * L)], fill=AMBER + (255,), width=t)
    save(img, "panel.png")


def glow_bar(w, h, strength, name, accent=True):
    """Horizontal highlight bar: hot red at the left fading to nothing at the
    right, a bright top edge, and an amber accent block on the far left."""
    x = np.linspace(0, 1, w)[None, :]
    fade = np.clip(1.0 - x * 1.05, 0, 1) ** 1.6
    a = rgba(w, h)
    col = np.array(HOT, np.float32) * (1 - x[..., None] * 0.4) + np.array(AMBER, np.float32) * (x[..., None] * 0.4)
    a[..., 0:3] = col
    a[..., 3] = 225 * strength * fade
    yy = np.arange(h)[:, None]
    a[..., 3] *= np.where((yy == 0) | (yy == h - 1), 1.35, 1.0)
    a[0, :, 0:3] = (255, 214, 170)
    a[0, :, 3] = 200 * fade[0] * strength
    a[::3, :, 3] *= 0.82
    if accent:
        a[:, 0:5, 0:3] = AMBER
        a[:, 0:5, 3] = 255
    save(to_img(a), name)


def button_normal(w=256, h=48):
    a = rgba(w, h)
    x = np.linspace(0, 1, w)[None, :]
    a[..., 0:3] = (20, 14, 12)
    a[..., 3] = 120 * np.clip(1.0 - x * 0.9, 0, 1)
    a[-1, :, 0:3] = EMBER
    a[-1, :, 3] = 170 * np.clip(1.0 - x, 0, 1)[0]
    a[:, 0:2, 0:3] = EMBER
    a[:, 0:2, 3] = 200
    save(to_img(a), "btn_normal.png")


def slider():
    w, h = 64, 10
    a = rgba(w, h)
    a[..., 0:3] = (10, 7, 6); a[..., 3] = 230
    img = to_img(a); d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, h - 1], outline=EMBER + (255,))
    save(img, "slider_track.png")
    a = rgba(w, h)
    x = np.linspace(0, 1, w)[None, :]
    a[..., 0:3] = np.array(HOT, np.float32) * (1 - x[..., None]) + np.array(AMBER, np.float32) * x[..., None]
    a[..., 3] = 255
    a[1, :, 0:3] = (255, 220, 180)
    save(to_img(a), "slider_fill.png")
    g = Image.new("RGBA", (12, 22), (0, 0, 0, 0)); d = ImageDraw.Draw(g)
    d.rectangle([1, 1, 10, 20], fill=AMBER + (255,), outline=(60, 24, 16, 255))
    d.line([(3, 3), (8, 3)], fill=(255, 240, 210, 255))
    d.line([(3, 10), (8, 10)], fill=(150, 80, 40, 255))
    d.line([(3, 12), (8, 12)], fill=(150, 80, 40, 255))
    save(g, "slider_grabber.png")
    gh = g.copy(); gh = Image.eval(gh, lambda v: min(255, int(v * 1.12)))
    save(gh, "slider_grabber_hl.png")


def checks(s=22):
    off = Image.new("RGBA", (s, s), (0, 0, 0, 0)); d = ImageDraw.Draw(off)
    d.rectangle([1, 1, s - 2, s - 2], fill=(10, 7, 6, 220), outline=EMBER + (255,), width=2)
    save(off, "check_off.png")
    on = off.copy(); d = ImageDraw.Draw(on)
    d.rectangle([1, 1, s - 2, s - 2], outline=AMBER + (255,), width=2)
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
    gd.rectangle([5, 5, s - 6, s - 6], fill=HOT + (255,))
    glow = glow.filter(ImageFilter.GaussianBlur(1.5))
    on = Image.alpha_composite(on, glow); d = ImageDraw.Draw(on)
    d.rectangle([6, 6, s - 7, s - 7], fill=AMBER + (255,))
    save(on, "check_on.png")
    arrow = Image.new("RGBA", (14, 9), (0, 0, 0, 0)); d = ImageDraw.Draw(arrow)
    d.polygon([(1, 1), (12, 1), (6, 7)], fill=AMBER + (255,))
    save(arrow, "arrow_down.png")


def rule(w=512, h=3):
    """A thin glowing line for under titles: bright on the left, fading out."""
    x = np.linspace(0, 1, w)[None, :]
    a = rgba(w, h)
    a[..., 0:3] = np.array(AMBER, np.float32) * (1 - x[..., None] * 0.5) + np.array(HOT, np.float32) * (x[..., None] * 0.5)
    a[..., 3] = 255 * np.clip(1 - x, 0, 1) ** 1.3
    a[0, :, 3] *= 0.35; a[2, :, 3] *= 0.35
    save(to_img(a), "rule.png")


# ---------- sounds ----------

SR = 44100


def write_wav(name, x):
    x = np.clip(x, -1, 1)
    with wave.open(os.path.join(SFX, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767 * 0.8).astype(np.int16).tobytes())
    print("wrote", name)


def tone(freq, dur, square=0.5, decay=40.0):
    t = np.arange(int(SR * dur)) / SR
    s = np.sin(2 * np.pi * freq * t)
    s = (1 - square) * s + square * np.sign(s) * 0.6
    return s * np.exp(-t * decay)


def soften(x, k=6):
    return np.convolve(x, np.ones(k) / k, mode="same")


def sounds():
    # Not called any more: the UI sounds are now ui_move/select/back/pause.wav from
    # SubspaceAudio's CC0 512 retro pack (see CREDITS.md). Kept for reference.
    # hover: a short dry tick like a console switch
    write_wav("ui_move.wav", soften(tone(1900, 0.045, 0.7, 90.0) * 0.5))
    # select: two quick rising blips
    a = tone(880, 0.06, 0.5, 30.0); b = tone(1320, 0.11, 0.5, 22.0)
    write_wav("ui_select.wav", soften(np.concatenate([a * 0.55, b * 0.6])))
    # back: falling blip
    a = tone(990, 0.05, 0.5, 35.0); b = tone(620, 0.1, 0.5, 25.0)
    write_wav("ui_back.wav", soften(np.concatenate([a * 0.5, b * 0.55])))


panel()
button_normal()
glow_bar(256, 48, 1.0, "btn_hover.png")
glow_bar(256, 48, 1.35, "btn_pressed.png")
slider()
checks()
rule()
# sounds()  # replaced by CC0 recordings


def title_logo(text="DEAD AIR", size=230, spacing=18):
    """The start-screen logo: Anton with an 80s sunset gradient fill (cream to
    amber to hot red), horizontal cut lines through the lower half, a hard dark
    edge and a soft red glow."""
    from PIL import ImageFont
    f = ImageFont.truetype(os.path.join(ROOT, "art/fonts/Anton-Regular.ttf")
                           if os.path.exists(os.path.join(ROOT, "art/fonts/Anton-Regular.ttf"))
                           else "/usr/share/fonts/truetype/google-fonts/ofl/anton/Anton-Regular.ttf", size)
    widths = [f.getbbox(c)[2] - f.getbbox(c)[0] if c != " " else size * 0.28 for c in text]
    pad = 60
    W = int(sum(widths) + spacing * (len(text) - 1) + pad * 2)
    asc, desc = f.getmetrics()
    H = int(asc + desc + pad * 2)
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    x = pad
    for c, w in zip(text, widths):
        if c != " ":
            d.text((x - f.getbbox(c)[0], pad), c, font=f, fill=255)
        x += w + spacing
    m = np.array(mask, np.float32) / 255.0
    ys, xs = np.nonzero(m > 0.5)
    top, bot = ys.min(), ys.max()
    t = np.clip((np.arange(H) - top) / max(1, bot - top), 0, 1)[:, None]
    stops = [(0.0, (250, 238, 214)), (0.45, (246, 196, 120)), (0.56, (238, 150, 78)),
             (0.57, (150, 40, 28)), (0.75, (214, 70, 46)), (1.0, (130, 30, 20))]
    grad = np.zeros((H, 1, 3), np.float32)
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        k = np.clip((t - a) / max(1e-6, b - a), 0, 1)
        sel = (t >= a) & (t <= b)
        grad = np.where(sel[..., None], np.array(ca) * (1 - k[..., None]) + np.array(cb) * k[..., None], grad)
    fill = np.repeat(grad, W, axis=1)
    # cut lines through the lower half, thicker toward the bottom
    cut = np.ones((H, 1), np.float32)
    y0 = top + (bot - top) * 0.6
    yy = np.arange(H)
    for i, yc in enumerate(np.arange(y0, bot, 14)):
        th = 1 + i * 0.9
        cut[(yy >= yc) & (yy < yc + th)] = 0
    letters = m * cut
    edge = np.array(mask.filter(ImageFilter.MaxFilter(7)), np.float32) / 255.0
    glow = np.array(mask.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(22)), np.float32) / 255.0
    out = np.zeros((H, W, 4), np.float32)
    out[..., 0:3] = np.array(HOT, np.float32)
    out[..., 3] = glow * 150
    ea = edge * 255
    out[..., 0:3] = np.where(edge[..., None] > 0.01, (28, 8, 6), out[..., 0:3])
    out[..., 3] = np.maximum(out[..., 3], ea)
    la = letters[..., None]
    out[..., 0:3] = out[..., 0:3] * (1 - la) + fill * la
    # a thin bright highlight along the top of each letter
    hl = np.clip(m - np.roll(m, 3, axis=0), 0, 1)[..., None] * 0.6
    out[..., 0:3] = out[..., 0:3] * (1 - hl) + 255 * hl
    img = to_img(out)
    bbox = img.getbbox()
    save(img.crop(bbox), "title_logo.png")


title_logo()
