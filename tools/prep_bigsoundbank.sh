#!/bin/bash
# Turns the CC0 BigSoundBank recordings (see CREDITS.md) into the game's ambient-event
# and tuning-dial sounds: trims, muffles, slows the whispers, levels everything.
#   bash tools/prep_bigsoundbank.sh <folder with the downloaded WAVs>
# Run from the project root. Writes into audio/sfx/ (mono, 44.1 kHz, 16-bit).
set -e
SRC=${1:-_captures/bigsoundbank}
OUT=audio/sfx
f() { ls "$SRC"/*"$1"* | head -1; }
norm="loudnorm=I=-20:TP=-2:LRA=11"
enc="-ac 1 -ar 44100 -c:a pcm_s16le"
# Knock on the booth door: the whole take, a little muffled by the door, a small room.
ffmpeg -y -v error -i "$(f 'ID 0015')" -af "lowpass=f=3000,aecho=0.8:0.6:25|45:0.25|0.15,$norm" $enc $OUT/knock.wav
# A phone ringing somewhere else in the building: two rings, through walls.
ffmpeg -y -v error -i "$(f 'ID 0001')" -af "atrim=0:8.6,highpass=f=280,lowpass=f=1100,aecho=0.8:0.7:60|140|230:0.35|0.22|0.12,afade=t=out:st=8.0:d=0.6,$norm" $enc $OUT/phone_distant.wav
# Whispers for line 4 and the dial: slowed and pitched down (the voice goes deeper).
ffmpeg -y -v error -i "$(f 'ID 3255')" -af "asetrate=48000*0.88,aresample=44100,afade=t=in:d=0.3,areverse,afade=t=in:d=0.6,areverse,$norm" $enc $OUT/whisper_loop.wav
ffmpeg -y -v error -i "$(f 'ID 3256')" -af "asetrate=48000*0.86,aresample=44100,afade=t=in:d=0.3,areverse,afade=t=in:d=0.6,areverse,$norm" $enc $OUT/whisper_2.wav
ffmpeg -y -v error -i "$(f 'ID 3256')" -af "atrim=0:7.5,asetrate=48000*0.8,aresample=44100,afade=t=in:d=0.3,afade=t=out:st=8.6:d=0.7,apad=pad_dur=1.0,$norm" $enc $OUT/whisper_name.wav
# Static burst: radio crackle between channels.
ffmpeg -y -v error -i "$(f 'ID 0313')" -af "$norm" $enc $OUT/static_burst.wav
# Someone crossing the gravel outside: six seconds of steps.
ffmpeg -y -v error -i "$(f 'ID 0510')" -af "atrim=0.3:6.8,asetpts=PTS-STARTPTS,afade=t=in:d=0.2,afade=t=out:st=6.0:d=0.5,$norm" $enc $OUT/footsteps_outside.wav
# Something brushing along the blinds outside: the coat rub, dulled by the glass.
ffmpeg -y -v error -i "$(f 'ID 1104')" -af "atrim=0.4:2.8,asetpts=PTS-STARTPTS,lowpass=f=2800,afade=t=in:d=0.15,afade=t=out:st=2.0:d=0.4,$norm" $enc $OUT/shadow_brush.wav
echo bigsoundbank done

# ---- Freesound (CC0) blinds, see CREDITS.md ----
# Opening and closing the booth's venetian blinds (timgormly #145385 / #145386).
ffmpeg -y -v error -i "$(f '145385')" -af "silenceremove=start_periods=1:start_threshold=-50dB,afade=t=out:st=1.4:d=0.2,$norm" $enc $OUT/blinds_open.wav
# The close take rustles quietly for over a second before the slats clack shut; start
# just before the clack so it lands as the slats finish turning (~0.5 s in).
ffmpeg -y -v error -i "$(f '145386')" -af "silenceremove=start_periods=1:start_threshold=-50dB,atrim=start=1.08,asetpts=PTS-STARTPTS,afade=t=in:d=0.04,afade=t=out:st=0.6:d=0.2,$norm" $enc $OUT/blinds_close.wav
cp $OUT/blinds_close.wav $OUT/blinds.wav
# Someone outside bending the slats down to look in, then letting them snap back
# (kyles #450041, the first take), heard through the glass for the shadow event.
ffmpeg -y -v error -i "$(f '450041')" -af "atrim=0.25:2.9,asetpts=PTS-STARTPTS,lowpass=f=4500,afade=t=in:d=0.05,afade=t=out:st=2.3:d=0.35,$norm" $enc $OUT/blinds_peek.wav
echo blinds done

# ---- doors, tape rewind and indoor footsteps (BigSoundBank, CC0) ----
# The booth and transmitter-room doors: an old door creaking open; an apartment door
# pulled shut, latch and all.
ffmpeg -y -v error -i "$(f 'ID 3205')" -af "atrim=0.1:2.95,asetpts=PTS-STARTPTS,afade=t=out:st=2.6:d=0.25,$norm" $enc $OUT/door_open.wav
ffmpeg -y -v error -i "$(f 'ID 1704')" -af "atrim=0.45:3.2,asetpts=PTS-STARTPTS,afade=t=out:st=2.5:d=0.25,$norm" $enc $OUT/door_close.wav
# The tape deck rewinding a recording: the whir lifted with a compressor, ending on
# the stop clunk (tape_deck.gd waits for it to finish before the replay).
ffmpeg -y -v error -i "$(f 'ID 0566')" -af "atrim=0:2.95,asetpts=PTS-STARTPTS,acompressor=threshold=-40dB:ratio=8:attack=5:release=120:makeup=18,afade=t=out:st=2.75:d=0.2,$norm" $enc $OUT/tape_rewind.wav
# Footsteps indoors: steps on an old wooden floor, dulled to carpet for the booth;
# shoes on concrete for the transmitter room. walker.gd picks the set by where you are.
python3 tools/slice_steps.py "$(f 'ID 0165')" $OUT/step_carpet 4 1600
python3 tools/slice_steps.py "$(f 'ID 1318')" $OUT/step_concrete 4 0 2.0
# Gravel underfoot outside, from the same recording as the ambient footsteps.
python3 tools/slice_steps.py "$(f "ID 0510")" $OUT/step_gravel 4
echo doors done
