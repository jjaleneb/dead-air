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
