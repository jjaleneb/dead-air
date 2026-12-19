# Credits

**Dead Air** by Jalene Burrell.

## Fonts
- **Anton** by Vernon Adams, SIL Open Font License 1.1 (`art/fonts/Anton-OFL.txt`).
- **Fira Sans** by Carrois Apostrophe, SIL Open Font License 1.1 (`art/fonts/FiraSans-OFL.txt`): menu and HUD text.
- **Anonymous Pro** by Mark Simonson, SIL Open Font License 1.1 (`art/fonts/AnonymousPro-OFL.txt`): VCR on-screen display.
- **Cedarville Cursive** by Kimberly Geswein, SIL Open Font License 1.1 (`art/fonts/CedarvilleCursive-OFL.txt`): Management's handwriting (the rules binder, the notes, the ratings sheet's red pen and the ratings chart).
- **Reenie Beanie** by James Grieshaber, SIL Open Font License 1.1 (`art/fonts/ReenieBeanie-OFL.txt`): Jamie's handwriting (the page in the binder on night 5 and the new host's page).
- Poster and texture lettering (`tools/gen_textures.py`) uses Bitter, Anton, Archivo Black,
  Comic Relief and Lora, all SIL Open Font License 1.1. `tools/gen_textures3.py` (Ramblers
  poster, record sleeves, station lettering, van sign-writing) uses Anton, Fira Sans and Lora
  (SIL OFL 1.1) and DejaVu Serif (Bitstream Vera / DejaVu licence, free). Desk-prop labels were set in
  macOS system fonts inside Blender and baked into the model textures.

## Audio
- Vinyl crackle, record skip and the phone, tube and breaker sounds are
  original, synthesized by `tools/gen_music.py`, `gen_sfx.py` and `gen_job_sfx.py`.
  The knocks, whispers, footsteps, doors, blinds and tape rewind are real recordings,
  credited below.
- Glass tap (`audio/sfx/glass_tap.wav`, the man at the window in the Off the Air ending):
  "Tapping, Window, Single, A.wav" by InspectorJ (www.jshaw.co.uk) of Freesound.org, CC BY 4.0,
  https://freesound.org/s/318929/. One tap cut from the take, faded and levelled.
- Menu music (`audio/music/menu_theme.ogg`): "Berlin Town" by Kjartan Abel, CC BY 4.0,
  https://freesound.org/s/564665/ (more at https://kjartan-abel.com/library). Edited to loop
  seamlessly (leading silence trimmed, reverb tail folded over the loop point) and levelled.
- Menu sounds (`audio/sfx/ui_move.wav`, `ui_select.wav`, `ui_back.wav`, `ui_pause.wav`):
  "The Essential Retro Video Game Sound Effects Collection [512 sounds]" by Juhani Junkala
  (SubspaceAudio), CC0, https://opengameart.org/content/512-sound-effects-8-bit-style.
  Files used: `sfx_menu_move1`, `sfx_sounds_pause4_in`, `sfx_sounds_pause4_out`,
  `sfx_sounds_pause2_in`; volume levelled, otherwise unchanged.
- Songs and ad beds: public-domain recordings, listed below. See `docs/MUSIC.md`.
  All songs are levelled to the same volume on the radio (`tools/level_songs.py`); otherwise unchanged.
- Ambient events and dial sounds: CC0 / public-domain recordings from BigSoundBank.com,
  trimmed and processed by `tools/prep_bigsoundbank.sh` (muffled, slowed, levelled):
  - `knock.wav`: "Door" (#0015) by Joseph Sardin (bigsoundbank.com/door-s0015.html)
  - `whisper_loop.wav`: "Whisper #1" (#3255) by Joseph Sardin & Axeline T. (bigsoundbank.com/whisper-1-s3255.html)
  - `whisper_2.wav`, `whisper_name.wav`: "Whisper #2" (#3256) by Joseph Sardin & Axeline T. (bigsoundbank.com/whisper-2-s3256.html)
  - `footsteps_outside.wav`: "Footsteps on gravels #1" (#0510) by Joseph Sardin (bigsoundbank.com/steps-on-gravels-s0510.html)
  - `phone_distant.wav`: "Dial Phone #1" (#0001) by Joseph Sardin (bigsoundbank.com/dial-phone-s0001.html)
  - `static_burst.wav`: "Crackling Radio #2" (#0313) by DenisChardonnet (bigsoundbank.com/crackling-radio-2-s0313.html)
  - `shadow_brush.wav`: "Synthetic Coat Rubbed" (#1104) by Joseph Sardin (bigsoundbank.com/synthetic-coat-rubbed-s1104.html)
- Doors, tape rewind and indoor footsteps: CC0 recordings from BigSoundBank.com, processed by
  `tools/prep_bigsoundbank.sh` (steps cut with `tools/slice_steps.py`):
  - `door_open.wav`: "Creaking Door #2" (#3205) by Joseph Sardin (bigsoundbank.com/creaking-door-2-s3205.html)
  - `door_close.wav`: "Apartment Door, Closing #1" (#1704) by Joseph Sardin (bigsoundbank.com/apartment-door-closing-1-s1704.html)
  - `tape_rewind.wav`: "Cassette Player: Rewind and Stop" (#0566) by Joseph Sardin (bigsoundbank.com/cassette-player-rewind-and-stop-s0566.html)
  - `step_carpet_*.wav`: "Man Footsteps on the Wooden Floor" (#0165) by Joseph Sardin, muffled (bigsoundbank.com/man-footsteps-on-the-wooden-floor-s0165.html)
  - `step_gravel_*.wav`: "Footsteps on gravels #1" (#0510) by Joseph Sardin (bigsoundbank.com/steps-on-gravels-s0510.html)
  - `step_concrete_*.wav`: "Fast Steps on Concrete" (#1318) by Joseph Sardin (bigsoundbank.com/fast-steps-on-concrete-s1318.html)
- Venetian blinds: CC0 recordings from Freesound.org, processed by the same script:
  - `blinds_open.wav`: "Blinds Open.aif" by timgormly (freesound.org/s/145385/)
  - `blinds_close.wav` (and `blinds.wav`): "Blinds Close.aif" by timgormly (freesound.org/s/145386/)
  - `blinds_peek.wav` (the shadow at the window): "venetian blinds bend down to look through and let go snap back into place" by kyles (freesound.org/s/450041/)
  `shadow_brush.wav` ("Synthetic Coat Rubbed") is kept in the folder but no longer used.
  `tools/gen_eerie_sfx.py` still makes synthesized stand-ins (`synth_*.wav`, not used by the game).

## Tools
- Godot 4.7, Blender 4.5 (models in `art/source/desk_props.blend`, including the studio chair,
  the station van and the yard props).
- Generated textures: `tools/gen_textures.py`, `gen_textures2.py`, `gen_textures3.py` (numpy + PIL).

## Songs (record crate)
Public-domain US instrumental recordings (published 1925 or earlier), digitized by the
Library of Congress *National Jukebox* and downloaded from the Internet Archive
(each item marked Public Domain Mark 1.0).
- "Wailana Waltz" by Louise & Ferera, Victor, 1916 (archive.org/details/loc-jukebox-817644-wailana-waltz)
- "Kawaihau Waltz" by Louise & Ferera, Victor, 1915 (archive.org/details/loc-jukebox-15049-kawaihau-waltz)
- "Moe Uhane Waltz" by Louise & Ferera, Victor, 1915 (archive.org/details/loc-jukebox-15050-moe-uhane-waltz)
- "Kilima Waltz" by David K. Kaili & Pale K. Lua, Victor, 1914 (archive.org/details/loc-jukebox-11886-kilima-waltz)
- "Bright Moon Waltz" by Frank Ferera & Anthony J. Franchini, Victor, 1920 (archive.org/details/loc-jukebox-36843-bright-moon-waltz)
- "Missouri Waltz" by Victor Military Band, Victor, 1916 (archive.org/details/loc-jukebox-17181-missouri-waltz)
- "Sallie Johnson" by Eck Robertson, Victor, rec. 1922 (archive.org/details/loc-jukebox-63074-sallie-johnson)
- "Done Gone" by Eck Robertson, Victor, rec. 1922 (archive.org/details/loc-jukebox-63079-done-gone)
- "The Buffalo Rag" by Vess L. Ossman, Victor, 1909 (archive.org/details/loc-jukebox-127251-the-buffalo-rag)
- "Valse Triste" (Sibelius) by Victor Concert Orchestra, cond. Walter B. Rogers, Victor, 1915 (archive.org/details/loc-jukebox-12029-valse-triste), night 3 on

## Ad beds (cart machine)
Short excerpts (16-22 s, faded) of public-domain US instrumental 78s, downloaded from the
Internet Archive (Great 78 Project / George Blood transfers and the LOC National Jukebox).
- Riverside Diner: "Dreamy Melody" by Continental Dance Orchestra, Grey Gull, 1923 (archive.org/details/78_dreamy-melody_continental-dance-orchestra-koeler-magine-naret_gbia0086259a)
- Coldwater Bakery: "Watermelon Whispers" by George Hamilton Green, Emerson, 1920 (archive.org/details/78_watermelon-whispers_george-hamilton-green-geo-h-green_gbia0289416a)
- Coldwater Mining Co.: "American Republic March" by Coast Artillery Band, Grey Gull, 1924 (archive.org/details/78_american-republic-march_coast-artillery-band_gbia0045315b)
- County Fair: "Over the Waves" by Pietro Deiro (accordion), Victor, 1915 (archive.org/details/loc-jukebox-13857-over-the-waves)

## Songs by Kevin MacLeod (CC BY 4.0)
Blues, rock, rap and synth-pop records in the crate, loudness-normalised by
`tools/level_songs.py`; otherwise unchanged. Each:
"<Title>" Kevin MacLeod (incompetech.com), licensed under Creative Commons: By Attribution 4.0,
http://creativecommons.org/licenses/by/4.0/

- "Slow Burn" Kevin MacLeod (incompetech.com)
- "Whiskey on the Mississippi" Kevin MacLeod (incompetech.com)
- "I Feel You" Kevin MacLeod (incompetech.com)
- "MTA" Kevin MacLeod (incompetech.com)
- "Newer Wave" Kevin MacLeod (incompetech.com)
- "Porch Blues" Kevin MacLeod (incompetech.com)
- "Twisted" Kevin MacLeod (incompetech.com)
- "Too Cool" Kevin MacLeod (incompetech.com)
- "Dirt Rhodes" Kevin MacLeod (incompetech.com)
- "Eighties Action" Kevin MacLeod (incompetech.com)
- "Galactic Rap" Kevin MacLeod (incompetech.com)
- "OctoBlues" Kevin MacLeod (incompetech.com)
- "Motherlode" Kevin MacLeod (incompetech.com)
- "Griphop" Kevin MacLeod (incompetech.com)
