"""Sounds for the breaker job: the power dying, the breaker lever, the booth door,
gravel footsteps and the wind outside. All synthesized, so they're free to ship.

    python3 tools/gen_job_sfx.py <project root>
"""
import os, sys, wave
import numpy as np

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
OUT = os.path.join(ROOT, "audio/sfx")
os.makedirs(OUT, exist_ok=True)
SR = 44100
rng = np.random.default_rng(7)


def write(name, x, gain=0.85):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
    print("wrote", name, round(len(x) / SR, 2), "s")


def t(d):
    return np.arange(int(SR * d)) / SR


def lowpass(x, k):
    return np.convolve(x, np.ones(k) / k, mode="same")


def env(n, a=0.002, r=0.1):
    e = np.ones(n); ai = int(a * SR); ri = int(r * SR)
    if ai: e[:ai] = np.linspace(0, 1, ai)
    if ri: e[-ri:] *= np.linspace(1, 0, ri)
    return e


def power_down():
    """Mains hum and fluorescent buzz sliding down in pitch, then a relay clunk."""
    d = 2.2; tt = t(d)
    f = 60 * (1 - 0.75 * (tt / d) ** 1.5)
    ph = 2 * np.pi * np.cumsum(f) / SR
    hum = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sign(np.sin(3 * ph)) * 0.3
    hum *= np.exp(-tt * 1.6)
    buzz = rng.normal(0, 1, len(tt)) * np.exp(-tt * 3) * 0.15
    clunk = np.zeros_like(tt)
    k = t(0.25); c = (np.sin(2 * np.pi * 70 * k) * 0.8 + rng.normal(0, 0.5, len(k)) * np.exp(-k * 40)) * np.exp(-k * 18)
    clunk[:len(k)] += c
    return hum * 0.6 + lowpass(buzz, 4) + clunk


def breaker():
    """Heavy spring-loaded lever: a scrape, then a big metallic chunk with ring."""
    d = 1.0; tt = t(d); x = np.zeros_like(tt)
    s = int(0.12 * SR)
    x[:s] += lowpass(rng.normal(0, 0.25, s), 6) * np.linspace(0.3, 1, s)
    k = t(0.8); hit = rng.normal(0, 1, len(k)) * np.exp(-k * 60)
    ring = sum(np.sin(2 * np.pi * f * k) * a for f, a in ((180, 0.6), (420, 0.35), (1130, 0.2), (2470, 0.1))) * np.exp(-k * 7)
    x[s:s + len(k)] += hit * 0.9 + ring * 0.7
    return x


def door_open():
    """Old hollow door: latch click then a slow hinge creak."""
    d = 1.6; tt = t(d); x = np.zeros_like(tt)
    k = t(0.05); x[:len(k)] += rng.normal(0, 1, len(k)) * np.exp(-k * 120)
    st = int(0.15 * SR); n = len(tt) - st; kk = t(n / SR)
    f = 340 + 120 * np.sin(2 * np.pi * 0.9 * kk) + 60 * np.sin(2 * np.pi * 3.1 * kk)
    ph = 2 * np.pi * np.cumsum(f) / SR
    creak = (np.sign(np.sin(ph)) * 0.4 + np.sin(2 * ph) * 0.3) * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * kk) ** 2)
    creak *= env(n, 0.1, 0.4) * 0.35
    x[st:] += lowpass(creak, 3)
    return x


def door_close():
    d = 0.7; k = t(d)
    thud = (np.sin(2 * np.pi * 85 * k) + rng.normal(0, 0.6, len(k)) * np.exp(-k * 50)) * np.exp(-k * 14)
    click = np.zeros_like(k); c = int(0.09 * SR); cl = t(0.03)
    click[c:c + len(cl)] = rng.normal(0, 0.6, len(cl)) * np.exp(-cl * 200)
    return lowpass(thud, 3) + click


def step(seed):
    r = np.random.default_rng(seed)
    d = 0.32; k = t(d)
    crunch = r.normal(0, 1, len(k))
    grains = (r.random(len(k)) > 0.985) * r.normal(0, 2.5, len(k))
    e = np.exp(-k * 14) * (1 - np.exp(-k * 300))
    return lowpass(crunch * 0.6 + grains, 5) * e


def wind():
    """A 12 s seamless loop of low gusty wind with a far-off whistle."""
    d = 12.0; n = int(SR * d)
    noise = rng.normal(0, 1, n)
    body = lowpass(lowpass(noise, 40), 40)
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * np.arange(n) / n * 3 + 1.3) * np.sin(2 * np.pi * np.arange(n) / n * 2)
    tt = np.arange(n) / SR
    whistle = np.sin(2 * np.pi * (620 + 40 * np.sin(2 * np.pi * tt / d * 4)) * tt) * 0.04 * (gust ** 3)
    x = body * gust + whistle
    fade = int(0.5 * SR)   # crossfade the ends so it loops
    x[:fade] = x[:fade] * np.linspace(0, 1, fade) + x[-fade:] * np.linspace(1, 0, fade)
    return x[:-fade]


def tube_pop():
    """A vacuum tube failing: sharp glass pop, an arc's crackle, a falling whine."""
    d = 1.8; tt = t(d); x = np.zeros_like(tt)
    k = t(0.06); x[:len(k)] += rng.normal(0, 1, len(k)) * np.exp(-k * 90) * 1.2
    n = int(0.5 * SR); kk = t(n / SR)
    x[int(0.02*SR):int(0.02*SR) + n] += (rng.random(n) > 0.97) * rng.normal(0, 1.4, n) * np.exp(-kk * 6)
    f = 1800 * np.exp(-tt * 2.2) + 120
    whine = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 1.4) * 0.25
    return x + whine


def tube_seat():
    """Pushing a big tube into its socket: a scrape, then a firm ceramic click."""
    d = 0.6; tt = t(d); x = np.zeros_like(tt)
    s_ = int(0.18 * SR); x[:s_] += lowpass(rng.normal(0, 0.3, s_), 8) * np.linspace(0.2, 1, s_)
    k = t(0.3); click = (rng.normal(0, 1, len(k)) * np.exp(-k * 150) + np.sin(2 * np.pi * 950 * k) * np.exp(-k * 40) * 0.6)
    x[s_:s_ + len(k)] += click
    return x


def blinds():
    """Venetian blinds tilting: a wand twist, then the slats clattering in a ripple."""
    d = 0.9; tt = t(d); x = np.zeros_like(tt)
    for i in range(26):
        at = int((0.05 + i * 0.012 + rng.uniform(0, 0.006)) * SR)
        k = t(0.05)
        tick = rng.normal(0, 1, len(k)) * np.exp(-k * 160) * rng.uniform(0.25, 0.6)
        tick += np.sin(2 * np.pi * rng.uniform(2400, 3600) * k) * np.exp(-k * 120) * 0.25
        x[at:at + len(k)] += tick[:max(0, len(x) - at)]
    w = int(0.12 * SR); x[:w] += lowpass(rng.normal(0, 0.25, w), 6) * np.linspace(1, 0, w)
    return x


def heartbeat():
    """One heartbeat: a low 'lub' and a softer 'dub', felt more than heard."""
    d = 0.5; tt = t(d); x = np.zeros_like(tt)
    for at, amp, f in ((0.0, 1.0, 52), (0.17, 0.65, 64)):
        k = t(0.16); i = int(at * SR)
        thump = np.sin(2 * np.pi * f * k * (1 - k * 1.5)) * np.exp(-k * 28) * amp
        thump += lowpass(rng.normal(0, 0.15, len(k)), 3) * np.exp(-k * 40) * amp
        x[i:i + len(k)] += thump
    return x


def breath_panic():
    """Shallow, quick breathing through the nose and mouth: 3 s, loops."""
    d = 3.0; tt = t(d); x = np.zeros_like(tt)
    at = 0.0
    while at < d - 0.4:
        for inhale in (True, False):
            n = int(rng.uniform(0.28, 0.4) * SR)
            env = np.sin(np.linspace(0, np.pi, n)) ** (1.4 if inhale else 2.2)
            noise = lowpass(rng.normal(0, 1, n), 10 if inhale else 6) * (0.35 if inhale else 0.28)
            i = int(at * SR); x[i:i + n] += (noise * env)[:max(0, len(x) - i)]
            at += n / SR + rng.uniform(0.02, 0.08)
    return x


write("blinds.wav", blinds(), 0.7)
# heartbeat.wav and breath_panic.wav are real recordings now (BigSoundBank, CC0; see
# CREDITS.md), so they're no longer generated here.
write("tube_pop.wav", tube_pop())
write("tube_seat.wav", tube_seat(), 0.75)
write("power_down.wav", power_down())
write("breaker_lever.wav", breaker())
# The game now uses real CC0 door recordings (tools/prep_bigsoundbank.sh); these synth
# versions are written under other names so a rebuild never overwrites them.
write("synth_door_open.wav", door_open(), 0.7)
write("synth_door_close.wav", door_close(), 0.8)
for i in range(4):
    write("synth_step_gravel_%d.wav" % (i + 1), step(11 + i), 0.55)   # real ones: prep_bigsoundbank.sh
write("wind_loop.wav", wind(), 0.5)
