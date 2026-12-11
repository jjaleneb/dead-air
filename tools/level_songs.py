"""Make every record in the crate play at the same volume *on the radio*.

    python3 tools/level_songs.py

The Music bus band-limits everything to 110 Hz - 5.2 kHz (the AM sound), so a song
can measure the same as the others on its own and still sound quieter in the game
when a lot of its energy is bass (the rock and rap tracks especially). This measures
each song's loudness through that same band (EBU R128 integrated) and sets it to
TARGET, with a limiter keeping peaks under -1.5 dBTP. It always starts from the
untouched original (in _captures/, gitignored) when there is one, so running it again
never stacks re-encodes.
"""
import json, os, re, subprocess

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TARGET = -16.6                 # LUFS through the AM band: where the old 78s already sit
BAND = "highpass=f=110,lowpass=f=5200"
ORIG_DIRS = [os.path.join(ROOT, "_captures", "orig_songs"), os.path.join(ROOT, "_captures", "incompetech")]


def band_lufs(path, pre=""):
    af = (pre + "," if pre else "") + BAND + ",ebur128"
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", af, "-f", "null", "-"],
                       capture_output=True, text=True)
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", r.stderr)[-1])


def source_for(song, path):
    stem = os.path.splitext(os.path.basename(path))[0]
    for d in ORIG_DIRS:
        for name in (stem + ".mp3", song.get("title", "") + ".mp3"):
            p = os.path.join(d, name)
            if os.path.exists(p):
                return p
    return path


songs = json.load(open(os.path.join(ROOT, "data", "songs.json")))
for song in songs:
    res = song.get("file", "")
    if not res.startswith("res://") or not res.endswith(".mp3"):
        continue
    out = os.path.join(ROOT, res[len("res://"):])
    src = source_for(song, out)
    gain = 0.0
    for _ in range(3):   # the limiter can shave a little off: re-measure and nudge
        now = band_lufs(src, f"volume={gain:.2f}dB,alimiter=limit=0.84:level=false")
        if abs(now - TARGET) < 0.25:
            break
        gain += TARGET - now
    tmp = out + ".tmp.mp3"
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", src,
                    "-af", f"volume={gain:.2f}dB,alimiter=limit=0.84:level=false",
                    "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "128k", tmp], check=True)
    os.replace(tmp, out)
    print(f"{os.path.basename(out):34s} {gain:+5.1f} dB -> {band_lufs(out):.1f} LUFS on the radio")
