"""Synthesized stand-ins for the ambient-event and dial sounds (knock, whispers,
shadow brush, distant phone). The game now uses real CC0 recordings from
BigSoundBank instead (tools/prep_bigsoundbank.sh, see CREDITS.md), so these are
written with a synth_ prefix and only kept as a fallback / for comparison.

    python3 tools/gen_eerie_sfx.py <project root>
"""
import os, sys, wave
import numpy as np

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(ROOT, "audio/sfx")
os.makedirs(OUT, exist_ok=True)
SR = 44100
rng = np.random.default_rng(13)


def write(name, x, gain=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
    print("wrote", name, round(len(x) / SR, 2), "s")


def t(d):
    return np.arange(int(SR * d)) / SR


def onepole_lp(x, fc):
    a = np.exp(-2 * np.pi * fc / SR); y = np.zeros_like(x); s = 0.0
    for i in range(len(x)):
        s = (1 - a) * x[i] + a * s; y[i] = s
    return y


def bandpass(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.clip((f - lo * 0.7) / (lo * 0.3), 0, 1) * np.clip((hi * 1.3 - f) / (hi * 0.3), 0, 1)
    return np.fft.irfft(X * m, len(x))


def formant(x, centres, widths, gains):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.zeros_like(f)
    for c, w, g in zip(centres, widths, gains):
        m += g * np.exp(-((f - c) / w) ** 2)
    return np.fft.irfft(X * m, len(x))


def room(x, delays=(0.023, 0.041, 0.067, 0.089), fb=0.35):
    """A small, dead room: a few early reflections."""
    y = x.copy()
    for k, d in enumerate(delays):
        n = int(d * SR); y[n:] += x[:-n] * fb * (0.8 ** k)
    return y


def knock():
    """Three slow knuckle knocks on a hollow wooden door, then a pause and one more."""
    total = np.zeros(int(SR * 3.4))
    for at, amp in ((0.15, 1.0), (0.52, 0.9), (0.9, 0.95), (2.6, 0.7)):
        k = t(0.35)
        body = (np.sin(2 * np.pi * 118 * k) * 0.9 + np.sin(2 * np.pi * 247 * k) * 0.5 +
                np.sin(2 * np.pi * 410 * k) * 0.25) * np.exp(-k * 26)
        click = rng.normal(0, 1, len(k)) * np.exp(-k * 260) * 0.8
        hit = (body + onepole_lp(click, 2500)) * amp
        n = int(at * SR); total[n:n + len(hit)] += hit
    return room(total, fb=0.25)


def whisper(seconds=6.0, seed=1):
    """Breathy, unvoiced syllables: noise through moving vowel formants with
    syllable-shaped envelopes. Not words, but the ear wants it to be."""
    r = np.random.default_rng(seed)
    n = int(SR * seconds); out = np.zeros(n)
    vowels = [((700, 1220, 2600), (120, 160, 220)), ((390, 2300, 3000), (90, 200, 260)),
              ((300, 870, 2240), (80, 140, 220)), ((520, 1190, 2390), (110, 160, 220)),
              ((640, 1700, 2500), (120, 180, 240))]
    pos = int(0.2 * SR)
    while pos < n - SR // 3:
        dur = r.uniform(0.12, 0.32); m = int(dur * SR)
        noise = r.normal(0, 1, m)
        c, w = vowels[r.integers(len(vowels))]
        syl = formant(noise, c, w, (1.0, 0.7, 0.35))
        sib = bandpass(r.normal(0, 1, m), 4500, 9000) * (0.6 if r.random() < 0.35 else 0.0)
        e = np.sin(np.linspace(0, np.pi, m)) ** 1.5
        s_e = np.exp(-np.linspace(0, 6, m))
        out[pos:pos + m] += syl * e + sib * s_e
        pos += m + int(r.uniform(0.03, 0.12) * SR)
        if r.random() < 0.18:
            pos += int(r.uniform(0.3, 0.7) * SR)   # a breath between phrases
    breath = bandpass(r.normal(0, 1, n), 300, 2000) * 0.05
    fade = np.minimum(1, np.minimum(np.arange(n), n - np.arange(n)) / (0.15 * SR))
    return room((out + breath) * fade, fb=0.2)


def shadow_brush():
    """Something soft dragging along the blinds outside: a slow swish with slat ticks."""
    d = 1.8; tt = t(d)
    sw = bandpass(rng.normal(0, 1, len(tt)), 200, 1800) * np.sin(np.pi * tt / d) ** 2
    ticks = np.zeros_like(tt)
    for k in range(9):
        at = 0.3 + k * 0.13 + rng.uniform(-0.02, 0.02); kk = t(0.04)
        tk = np.sin(2 * np.pi * rng.uniform(1800, 2600) * kk) * np.exp(-kk * 160) * 0.25
        n = int(at * SR); ticks[n:n + len(tk)] += tk
    return sw + ticks


def distant_phone():
    """A phone ringing somewhere else in the building: two rings, muffled through walls."""
    tt = t(6.0); x = np.zeros_like(tt)
    for start in (0.2, 3.2):
        m = (tt >= start) & (tt < start + 2.0)
        ring = np.sin(2 * np.pi * 440 * tt) + np.sin(2 * np.pi * 480 * tt)
        trem = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 20 * tt))
        x[m] += (ring * trem)[m]
    return room(onepole_lp(onepole_lp(x, 900), 900), delays=(0.05, 0.09, 0.14, 0.21), fb=0.5)


def whispered_name():
    """For the dial on night 4: the same short breathy phrase over and over."""
    phrase = whisper(1.4, seed=77)
    gap = np.zeros(int(0.9 * SR))
    return np.concatenate([phrase, gap] * 3)


write("synth_knock.wav", knock(), 0.8)
write("synth_whisper_loop.wav", whisper(7.0, 1), 0.7)
write("synth_whisper_2.wav", whisper(4.0, 5), 0.7)
write("synth_shadow_brush.wav", shadow_brush(), 0.6)
write("synth_phone_distant.wav", distant_phone(), 0.6)
write("synth_whisper_name.wav", whispered_name(), 0.7)
