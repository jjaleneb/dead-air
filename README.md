# Dead Air

*A liminal horror game about one overnight radio host, five shifts, and a rule binder that stops making sense.*

You're the new overnight host at **KVLT 1340 AM**, a small-town station, working midnight to 5 AM. The station manager is never there. All you have is a binder of rules — and they seem normal at first.

Take calls. Run the board. Keep the log. Don't leave dead air. And whatever you do, don't take calls from line 5.

## Status

🚧 In development: nights 1-5 are playable start to finish (milestones 1-6 done) as of 12/10/26.

## Built with

- [Godot 4.7](https://godotengine.org/) (GDScript)
- Blender 4.5 (desk props, `art/source/desk_props.blend`)
- Python generators in `tools/` for the scene layout, textures and audio

## Controls

| Action | Input |
| --- | --- |
| Look around the booth | Move the mouse toward the screen edges |
| Interact with desk objects | Left click |
| Pause / settings | Esc |

## Project structure

```
scenes/       Godot scenes (booth, menu, endings)
scripts/      GDScript systems (camera, interaction, phones, night director)
data/nights/  One JSON file per night's events
audio/        Calls, songs, sound effects, ambience
shaders/      Retro rendering shaders
art/          Models, textures, UI, fonts
tools/        Python generators (booth layout, textures, music)
docs/         Notes (how to add songs: docs/MUSIC.md)
```

## Roadmap

- [x] **M1 — Booth and controls:** greybox booth, seated camera, click-to-interact, retro shaders
- [x] **M2 — Phone system:** four lines, hold / on air, phone filter, text dialogue
- [x] **M3 — Night director:** JSON nights, timed events, save system
- [x] **M4 — Board and binder:** songs, ads, dead-air meter, rules binder, logbook
- [x] **M5 — Signature mechanics:** tuning dial, tape deck, weather wire
- [x] **M6 — Content:** nights 1–5, town changes, four endings
- [ ] **M7 — Polish and release:** sound mix, playtesting (itch.io page later)
