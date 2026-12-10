# Music and ads: what's in the game and how to add real songs

Everything below is either original (generated in code) or public domain, so
the repository is safe to make public:

| File | What it is | Made by |
| --- | --- | --- |
| `audio/music/menu_theme.wav` | Start-screen loop (drum machine, pad, bell) | `tools/gen_music.py` |
| `audio/ads/*.wav` | Four ad beds, one per sponsor: excerpts of public-domain 78s (1915-1924) | archive.org, see `CREDITS.md` |
| `audio/sfx/vinyl_crackle.wav` | Record surface noise under every song | `tools/gen_music.py` |
| `audio/sfx/record_skip.wav` | The needle jumping a groove | `tools/gen_music.py` |
| `audio/songs/*.mp3` | Nine public-domain instrumental 78s (1909-1922), plus "Valse Triste" (1915), the creepy song from night 3 | Library of Congress via archive.org, see `CREDITS.md` |
| `audio/songs/placeholder_loop.wav` | Fallback if a song file is missing | `gen_sfx.py` |

The **Music** audio bus band-limits everything (110 Hz to 5.2 kHz) so it sounds
like it's coming out of an AM radio, and `broadcast.gd` plays the crackle under
every song and makes the record skip every 35 to 80 seconds. That means any clean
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
