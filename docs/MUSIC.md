# Music and ads: what's in the game and how to add real songs

Everything below is original (generated in code), public domain or CC BY (credited), so
the repository is safe to make public:

| File | What it is | Made by |
| --- | --- | --- |
| `audio/music/menu_theme.wav` | Start-screen loop (drum machine, pad, bell) | `tools/gen_music.py` |
| `audio/ads/*.wav` | Four ad beds, one per sponsor: excerpts of public-domain 78s (1915-1924) | archive.org, see `CREDITS.md` |
| `audio/sfx/vinyl_crackle.wav` | Record surface noise under every song | `tools/gen_music.py` |
| `audio/sfx/record_skip.wav` | The needle jumping a groove | `tools/gen_music.py` |
| `audio/songs/*.mp3` | Nine public-domain instrumental 78s (1909-1922), plus "Valse Triste" (1915), the creepy song from night 3 | Library of Congress via archive.org, see `CREDITS.md` |
| `audio/songs/` (14 more) | Blues, rock, rap and synth-pop instrumentals by Kevin MacLeod, CC BY 4.0, some unlocking on later nights | incompetech.com, see `CREDITS.md`; levelled by `tools/prep_incompetech.py` |
| `audio/songs/placeholder_loop.wav` | Fallback if a song file is missing | `gen_sfx.py` |

The **Music** audio bus band-limits everything (110 Hz to 5.2 kHz) so it sounds
like it's coming out of an AM radio, and `broadcast.gd` plays the crackle under
every song and makes the record skip every 35 to 80 seconds. (Its base level is
-13 dB because every song is loudness-normalised; see below.) That means any clean
recording you add gets the old-vinyl sound automatically. Add `"skips": false` to
a song in `data/songs.json` if it shouldn't skip (for example the creepy song).

## Adding a real song

1. Put the file in `audio/songs/` (OGG is smallest; MP3 and WAV also work).
2. In `data/songs.json`, add `"file": "res://audio/songs/your_file.ogg"` to the
   song. Its length now comes from the file, so `"length"` is ignored.
3. Add the credit line to `CREDITS.md` (title, artist, licence, link).

## The songs in the record crate

Every song is an **instrumental** recording from 1909 to 1922. US sound
recordings published in 1925 or earlier are public domain in the US (Music
Modernization Act), so they are free to use. The audio is the Library of
Congress *National Jukebox* transfers hosted on the Internet Archive (items
named `loc-jukebox-...`, marked Public Domain); see `CREDITS.md` for each record. Check a record's release year, not the song's,
before adding more, and keep to instrumentals (no vocals).

Good places to find more: search archive.org for `loc-jukebox` items (check
the page says Public Domain Mark, not "by-nc"), and UCSB's DAHR site to look
up whether a record is instrumental.
CC BY or CC0 instrumentals (Free Music Archive, Kevin MacLeod at
incompetech.com) also work; avoid "NC" and "ND" licences.

Don't use anything from YouTube "no copyright" channels unless the page gives a
real licence you can link to in the credits.

## Loudness

All the songs are loudness-normalised to the same target (EBU R128, **-16 LUFS
integrated, -1.5 dBTP**) with ffmpeg's two-pass `loudnorm`, so no record (Valse
Triste used to be the quiet one) jumps out or disappears. The file names didn't
change. The untouched originals were kept in `_captures/orig_songs/` (gitignored).
To normalise a new song the same way:

    ffmpeg -i in.mp3 -af loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json -f null -
    ffmpeg -i in.mp3 -af loudnorm=I=-16:TP=-1.5:LRA=11:measured_I=..:measured_TP=..:measured_LRA=..:measured_thresh=..:offset=..:linear=true -c:a libmp3lame -b:a 128k out.mp3

`"length"` in `data/songs.json` is now the real running time of each file (the
record crate reads the length from the audio file itself and only falls back to
`"length"` for the placeholder tape).

## How the turntable behaves

- **Callers**: when a caller goes on air during a song, the record dips to about
  -13 dB (`DUCK_LEVEL`) and keeps playing underneath; it comes back up when the
  call ends. Ads are still cut.
- **Pause / resume**: the record crate has a Pause button while a song is on.
  The needle is up, so paused time counts as dead air.
- **Queue next**: each record in the crate has a "Queue next" button while a song
  is playing; the queued record drops on as soon as the current one ends (even
  under a caller).
- **F3** (skip 30 s) also seeks the playing record 30 s ahead.
- **Opening record**: each night starts on a random ordinary record, never one
  already used as an opener in this save, and never Marge's songs or Valse
  Triste. A night file can force one with `"opening_song"` plus
  `"opening_forced": true` (night 5 opens on Valse Triste).
- **Night 5** (`"warp_music": true`): the Music bus gets an overdrive, a chorus
  and a 1.9 kHz low-pass, the turntable's speed wobbles, and records skip about
  three times as often, including songs marked `"skips": false`. The effects are
  removed again when the booth scene closes.
