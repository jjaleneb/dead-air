"""Level the Kevin MacLeod (incompetech.com, CC BY 4.0) songs to the crate's loudness.

    python3 tools/prep_incompetech.py <folder with the downloaded mp3s>

Two-pass ffmpeg loudnorm to -16 LUFS / -1.5 dBTP, 128 kbps mp3 in audio/songs/,
as a first pass. Then run tools/level_songs.py, which sets every song to the same
volume as heard through the radio's band filter (see docs/MUSIC.md).
"""
import json, os, subprocess, sys

TRACKS = {   # downloaded file name -> file in audio/songs
    "Slow Burn": "slow_burn", "Whiskey on the Mississippi": "whiskey_on_the_mississippi",
    "Porch Blues": "porch_blues", "Dirt Rhodes": "dirt_rhodes", "OctoBlues": "octoblues",
    "I Feel You": "i_feel_you", "Twisted": "twisted", "Motherlode": "motherlode",
    "Eighties Action": "eighties_action", "MTA": "mta", "Griphop": "griphop",
    "Galactic Rap": "galactic_rap", "Too Cool": "too_cool", "Newer Wave": "newer_wave",
}
F = "loudnorm=I=-16:TP=-1.5:LRA=11"

src = sys.argv[1]
out_dir = os.path.join(os.path.dirname(__file__), "..", "audio", "songs")
for name, stem in TRACKS.items():
    inp = os.path.join(src, name + ".mp3")
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", inp, "-af", F + ":print_format=json", "-f", "null", "-"],
                       capture_output=True, text=True)
    m = json.loads(r.stderr[r.stderr.rindex("{"):r.stderr.rindex("}") + 1])
    af = (f"{F}:measured_I={m['input_i']}:measured_TP={m['input_tp']}:measured_LRA={m['input_lra']}"
          f":measured_thresh={m['input_thresh']}:offset={m['target_offset']}:linear=true")
    out = os.path.join(out_dir, stem + ".mp3")
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", inp, "-af", af,
                    "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "128k", out], check=True)
    d = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", out],
                             capture_output=True, text=True).stdout)
    print(f"{stem}: {round(d)} s (was {m['input_i']} LUFS)")
