"""Synthesizes Dead Air's original 80s-style audio (no samples, no licensed music):
  - audio/music/menu_theme.wav   drum-machine + synth loop for the start screen
  - audio/ads/<id>.wav           old synth jingles, only with --jingles (the game uses real recordings)
  - audio/sfx/vinyl_crackle.wav  loopable record surface noise (played under songs)
  - audio/sfx/record_skip.wav    the needle jumping a groove

Run:  python3 tools/gen_music.py PROJECT_ROOT
Everything here is generated, so it is safe to ship and to put on GitHub.
"""
import sys, os, wave
import numpy as np

ROOT = sys.argv[1] if len(sys.argv) > 1 else "."
SR = 22050
rng = np.random.default_rng(1987)


def write(rel, x):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(x / max(1e-9, np.max(np.abs(x))) * 0.89, -1, 1)
    with wave.open(path, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print("wrote", rel, "%.1fs" % (len(x) / SR))


def t_of(sec):
    return np.arange(int(sec * SR)) / SR


def note(n):          # MIDI note -> Hz
    return 440.0 * 2 ** ((n - 69) / 12)


def adsr(n, a=0.01, d=0.1, s=0.7, r=0.1):
    e = np.ones(n) * s
    A, Dd, Rr = int(a * SR), int(d * SR), int(r * SR)
    A = min(A, n); e[:A] = np.linspace(0, 1, A)
    if A + Dd < n: e[A:A + Dd] = np.linspace(1, s, Dd)
    if Rr < n: e[-Rr:] *= np.linspace(1, 0, Rr)
    return e


def saw(f, n, detune=0.0):
    t = np.arange(n) / SR
    out = 2 * ((t * f) % 1) - 1
    if detune:
        out = 0.5 * out + 0.5 * (2 * ((t * f * (1 + detune)) % 1) - 1)
    return out


def square(f, n, pw=0.5):
    t = np.arange(n) / SR
    return np.where((t * f) % 1 < pw, 1.0, -1.0)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x); acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc; y[i] = acc
    return y


def kick(n):
    t = np.arange(n) / SR
    f = 50 + 110 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)


def snare(n):
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n) * np.exp(-t * 16)
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 25)
    gated = noise * (t < 0.18)          # the gated-reverb 80s snare, roughly
    return 0.6 * gated + 0.4 * tone


def hat(n):
    t = np.arange(n) / SR
    x = rng.uniform(-1, 1, n)
    x = x - lowpass(x, 6000)
    return x * np.exp(-t * 60)


def place(buf, sample, at):
    i = int(at * SR); j = min(len(buf), i + len(sample))
    if i < len(buf):
        buf[i:j] += sample[:j - i]


def drums(bars, bpm, pattern="rock"):
    beat = 60 / bpm; total = bars * 4 * beat
    buf = np.zeros(int(total * SR))
    for b in range(bars * 4):
        tb = b * beat
        if b % 4 in (0, 2) or (pattern == "drive" and b % 2 == 0):
            place(buf, kick(int(0.4 * SR)) * 0.9, tb)
        if b % 4 in (1, 3):
            place(buf, snare(int(0.3 * SR)) * 0.55, tb)
        for e in (0, 0.5):
            place(buf, hat(int(0.06 * SR)) * (0.22 if e else 0.3), tb + e * beat)
    return buf


def chords(prog, bpm, bars_each=1, voice="pad", octave=0):
    beat = 60 / bpm
    seg = bars_each * 4 * beat
    out = []
    for root, quality in prog:
        n = int(seg * SR)
        notes = [root, root + (3 if quality == "m" else 4), root + 7]
        x = np.zeros(n)
        for k in notes:
            f = note(k + 12 * octave)
            if voice == "pad":
                x += saw(f, n, 0.004) * 0.25
            else:
                x += square(f, n, 0.3) * 0.18
        x = lowpass(x, 1800 if voice == "pad" else 2600) * adsr(n, 0.25 if voice == "pad" else 0.01, 0.3, 0.75, 0.25)
        out.append(x)
    return np.concatenate(out)


def bassline(prog, bpm, bars_each=1):
    beat = 60 / bpm; out = []
    for root, _ in prog:
        for k in range(bars_each * 8):        # eighth notes
            n = int(beat / 2 * SR)
            f = note(root - 24 + (12 if k % 4 == 3 else 0))
            out.append(lowpass(saw(f, n), 700) * adsr(n, 0.005, 0.08, 0.6, 0.03) * 0.5)
    return np.concatenate(out)


def melody(notes, bpm, bell=True):
    beat = 60 / bpm; out = []
    for n_, dur in notes:
        n = int(dur * beat * SR)
        if n_ is None:
            out.append(np.zeros(n)); continue
        t = np.arange(n) / SR; f = note(n_)
        if bell:   # quick FM bell, the DX7 sound of every 80s jingle
            x = np.sin(2 * np.pi * f * t + 2.2 * np.exp(-t * 6) * np.sin(2 * np.pi * f * 3.5 * t))
            x *= np.exp(-t * 3.5)
        else:
            x = square(f, n, 0.25) * adsr(n, 0.01, 0.1, 0.5, 0.05)
        out.append(x * 0.35)
    return np.concatenate(out)


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def fade(x, fin=0.02, fout=0.6):
    a, b = int(fin * SR), int(fout * SR)
    x = x.copy(); x[:a] *= np.linspace(0, 1, a); x[-b:] *= np.linspace(1, 0, b)
    return x


# ---------------------------------------------------------------- menu theme
# A minor, slow and lonely: pad + bass + gated snare, loops cleanly every 8 bars.
bpm = 92
prog = [(57, "m"), (53, ""), (48, ""), (55, "")] * 2
menu = mix(chords(prog, bpm) * 0.9, bassline(prog, bpm) * 0.8, drums(8, bpm) * 0.7,
           melody([(76, 2), (74, 1), (72, 1), (69, 4), (None, 4), (72, 2), (71, 1), (67, 1), (69, 4), (None, 4),
                   (76, 2), (77, 1), (76, 1), (72, 4), (None, 4)], bpm) * 0.6)
# Cut to exactly 8 bars and fold anything past that (the melody's trailing rest,
# note releases) back onto the start, so the file loops with no gap. The import
# settings loop it (edit/loop_mode=1), so there's no restart pause either.
loop_n = int(round(8 * 4 * 60 / bpm * SR))
tail = menu[loop_n:]
menu = menu[:loop_n].copy()
menu[:len(tail)] += tail
# Retired: the menu now uses "Berlin Town" by Kjartan Abel (audio/music/menu_theme.ogg).
# write("audio/music/menu_theme.wav", menu)

# ---------------------------------------------------------------- ad jingles
JINGLES = {
    "diner_ad":  (118, [(60, ""), (65, ""), (67, ""), (60, "")], [(72, 1), (76, 1), (79, 2), (77, 1), (76, 1), (74, 2), (72, 4)]),
    "bakery_ad": (104, [(62, ""), (67, ""), (64, "m"), (69, "")], [(74, 1), (78, 1), (81, 2), (79, 1), (78, 1), (76, 2), (74, 4)]),
    "mining_ad": (96, [(55, ""), (52, "m"), (48, ""), (50, "")], [(67, 2), (71, 1), (74, 1), (72, 2), (71, 2), (67, 4), (None, 4)]),
    "fair_ad":   (132, [(65, ""), (70, ""), (72, ""), (65, "")], [(77, 0.5), (81, 0.5), (84, 1), (81, 1), (84, 1), (86, 2), (84, 2), (77, 4)]),
}
# The ads now use real public-domain recordings (see CREDITS.md). The synth jingles
# are only written with --jingles, so a rebuild doesn't overwrite them.
for ad_id, (bpm, prog, mel) in (JINGLES.items() if "--jingles" in sys.argv else []):
    body = mix(chords(prog * 2, bpm, voice="stab", octave=0) * 0.7, bassline(prog * 2, bpm) * 0.8,
               drums(8, bpm, "drive") * 0.7, np.concatenate([melody(mel, bpm), melody(mel, bpm)]))
    # a 2-note "station sting" at the end
    sting = melody([(84, 1), (91, 3)], bpm)
    write(f"audio/ads/{ad_id}.wav", fade(np.concatenate([body, sting]), 0.01, 0.8))

# ---------------------------------------------------------------- vinyl
n = int(10 * SR)
hiss = lowpass(rng.normal(0, 1, n), 4000) * 0.04
rumble = lowpass(rng.normal(0, 1, n), 60) * 0.15
pops = np.zeros(n)
for _ in range(220):
    i = rng.integers(0, n - 200); amp = rng.uniform(0.15, 1.0) ** 3
    pops[i:i + 40] += rng.uniform(-1, 1, 40) * np.exp(-np.arange(40) / 6) * amp
# a soft once-per-revolution tick (33 1/3 rpm = every 1.8 s)
for k in range(int(10 / 1.8) + 1):
    i = int(k * 1.8 * SR)
    if i + 60 < n:
        pops[i:i + 60] += np.sin(np.arange(60) * 0.9) * np.exp(-np.arange(60) / 12) * 0.35
crackle = hiss + rumble + pops
xf_n = int(0.25 * SR)       # crossfade the ends so the loop has no seam
crackle[:xf_n] = crackle[:xf_n] * np.linspace(0, 1, xf_n) + crackle[-xf_n:] * np.linspace(1, 0, xf_n)
crackle = crackle[:-xf_n]
write("audio/sfx/vinyl_crackle.wav", crackle)

n = int(0.16 * SR); t = np.arange(n) / SR
skip = rng.uniform(-1, 1, n) * np.exp(-t * 45) * 0.8 + np.sin(2 * np.pi * 70 * t) * np.exp(-t * 30)
write("audio/sfx/record_skip.wav", skip)
