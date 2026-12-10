"""Synthesizes placeholder SFX for Dead Air as 16-bit mono WAVs."""
import math, struct, wave, random

RATE = 22050

def write(path, samples):
    with wave.open(path, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32000)) for s in samples))

# Phone ring: North American ring tone uses 440 Hz + 480 Hz together.
# Pattern: ring 0.4s, gap 0.2s, ring 0.4s, then 1.6s silence -> loops every 2.6s.
def ring_burst(dur):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1, i / 200, (n - i) / 200)          # 9 ms fade in/out, no clicks
        trill = 0.5 + 0.5 * math.copysign(1, math.sin(2 * math.pi * 20 * t))  # bell clapper at 20 Hz
        s = (math.sin(2 * math.pi * 440 * t) + math.sin(2 * math.pi * 480 * t)) * 0.3
        out.append(s * env * (0.6 + 0.4 * trill))
    return out

silence = lambda d: [0.0] * int(RATE * d)
write("/mnt/user-data/outputs/dead-air/audio/sfx/phone_ring.wav",
      ring_burst(0.4) + silence(0.2) + ring_burst(0.4) + silence(1.6))

# Dialogue blip: 50 ms square-ish tone with fast decay. Pitch is changed per speaker in code.
n = int(RATE * 0.05)
blip = []
for i in range(n):
    t = i / RATE
    s = math.tanh(4 * math.sin(2 * math.pi * 330 * t)) * 0.35   # soft square
    blip.append(s * math.exp(-t * 40))
write("/mnt/user-data/outputs/dead-air/audio/sfx/blip.wav", blip)

# Handset pickup click
n = int(RATE * 0.08)
random.seed(4)
click = [(random.uniform(-1, 1) * 0.6) * math.exp(-i / RATE * 90) for i in range(n)]
write("/mnt/user-data/outputs/dead-air/audio/sfx/handset.wav", click)
print("ok")
