"""Cuts single footsteps out of a longer walking recording, for walker.gd.

    python3 tools/slice_steps.py <in.wav> <out_prefix> <count> [lowpass_hz] [skip_s]

Finds the loudest step onsets (energy peaks at least 0.35 s apart), cuts each from
just before its onset to 0.32 s after, fades the tail, levels them all the same,
and writes <out_prefix>_1.wav ... (mono, 44.1 kHz, 16-bit). Needs numpy + ffmpeg.
"""
import sys, subprocess, wave
import numpy as np

src, prefix, count = sys.argv[1], sys.argv[2], int(sys.argv[3])
lp = float(sys.argv[4]) if len(sys.argv) > 4 and float(sys.argv[4]) > 0 else 0
skip = float(sys.argv[5]) if len(sys.argv) > 5 else 0.0
SR = 44100
af = f"lowpass=f={lp}" if lp else "anull"
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", src, "-af", af, "-ac", "1", "-ar", str(SR), "-f", "s16le", "-"],
                     capture_output=True, check=True).stdout
x = np.frombuffer(raw, dtype=np.int16).astype(float) / 32768
x = x[int(skip * SR):]
hop = 256
env = np.array([np.sqrt(np.mean(x[i:i + hop] ** 2)) for i in range(0, len(x) - hop, hop)])
# onset strength: rise in energy
rise = np.maximum(np.diff(env, prepend=env[0]), 0)
order = np.argsort(rise)[::-1]
picked = []
for i in order:
    t = i * hop / SR
    if all(abs(t - p) > 0.35 for p in picked) and t > 0.05 and t < len(x) / SR - 0.4:
        picked.append(t)
    if len(picked) >= count * 3:
        break
# prefer the loudest steps, keep them in time order
picked = sorted(sorted(picked, key=lambda t: -env[int(t * SR / hop)])[:count])
for k, t in enumerate(picked):
    a = max(0, int((t - 0.02) * SR)); b = int((t + 0.32) * SR)
    seg = x[a:b].copy()
    n = len(seg); f = int(0.12 * SR)
    seg[-f:] *= np.linspace(1, 0, f) ** 2
    seg[:int(0.005 * SR)] *= np.linspace(0, 1, int(0.005 * SR))
    seg = seg / (np.max(np.abs(seg)) + 1e-9) * 0.7
    with wave.open(f"{prefix}_{k + 1}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((seg * 32767).astype(np.int16).tobytes())
    print("wrote", f"{prefix}_{k + 1}.wav", "from", round(t, 2), "s")
