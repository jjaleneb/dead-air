# Writing a night

Each shift is one file, `data/nights/night_N.json`. `night_director.gd` reads it,
runs the clock from 12:00 AM to 5:00 AM over `duration_seconds`, and fires every
entry in `events` when its time comes. Times are clock strings (`"02:30"`) or
seconds into the shift (`90`).

## Event types

| type | fields | what happens |
| --- | --- | --- |
| `ring` | `call`, `line` (1-5) | A caller from `calls` rings that line. Busy lines retry every 5 s. |
| `thought` | `text` | The host thinks a line at the top of the screen. |
| `wire` | `title`, `text` | A bulletin prints on the weather wire. |
| `flag` | `flag`, `value` | Sets a story flag in the save. |
| `static` | `amount`, `reason` | Adds to the Static score. |
| `power_cut` | (none) | **Breaker job.** The booth loses power: lights, phones and the record die, and the dead-air meter keeps filling on its battery. The player has to leave the booth (+1 Static), walk to the utility pole in the lot and pull the main breaker, then sit back down. See `scripts/breaker_job.gd`. |

## Night settings the game checks for you

- `"forbidden_lines": [5]`: picking up one of these lines (Screen or On Air) breaks
  the rule: +1 Static once per call, and the flag `broke:line5:night2` is set.
  Letting it ring out or hanging up is safe.
- A call with `"request": "<song id>"`: after it airs, the next record you put on is
  checked. The right song sets `request:<call id>:played`, any other sets
  `request:<call id>:wrong`. Follow-up calls branch on these with `if_flag` /
  `unless_flag` (night 2's Marge calls back either way).

- Add `"request_required": true` (and optionally `"request_within": 75`, seconds) to
  make the request a rule: a wrong record, or none in time, costs +1 Static and sets
  `request:<call id>:missed` (night 3's Valse Triste caller).
- A call with `"screen_breaks_rule": "<reason>"` costs +1 Static if the player screens
  it (the screen lines can show the host asking the forbidden question). Putting the
  caller straight on air is safe.
- `"logbook_edits"`: earlier pages change when the night starts (once per save).
  `{"night": 1, "match": "The Trucker", "text": "..."}` rewrites every night-1 entry
  containing "The Trucker"; `{"night": 1, "time": "3:17 AM", "add": "..."}` slips in
  an entry that was never written.
- `"on_open": {"logbook": [...], "binder": [...]}`: thoughts shown the first time the
  player closes that panel this night (so Jamie only reacts after reading it).
- `"blinds_reopen": 40`: seconds before closed blinds swing open by themselves
  (default per night: 30, 26, 22, 18, 15). For the last 4 s the slats shiver and rattle as a warning. They can't stay shut.
- A call with `"describes_booth": true` only rings while the blinds are open
  (`night_director.ring_filter`); it retries until they are.
- `"figure": {"pose": "peek" | "crouch" | "glass", "pos": [x, z], "yaw": 0, "flip": false}`
  on a booth caller: which model of the man stands outside the window, and where.
- A dial frequency can have `"reaction"`: Jamie's thought the first time it comes in clear.
- A call can have `"replay_thought"`: Jamie's thought after replaying its tape, when the
  replay differs (`"replay"` lines).
- Songs in `data/songs.json` can have `"from_night": 3` to appear in the crate only
  from that night on.
- `"tube_blown"` event: **Tube job.** A transmitter tube blows and the signal fades
  over 75 s (see `scripts/tube_job.gd`).

Any event can take `if_flag` or `unless_flag` to run only when a flag is (or isn't) set.

Example, for a later night:

```json
{ "type": "power_cut", "at": "02:40" }
```

## Debug keys (editor runs only)

| key | does |
| --- | --- |
| F3 | skip ahead 30 seconds |
| F4 | end the shift now |
| F8 | wipe the save and restart night 1 |
| F9 | cut the power (test the breaker job) |
| F10 | blow a transmitter tube (test the tube job) |

While walking: WASD to move, the mouse to look, left click or E to use things.

### `tube_blown`
A tube in the transmitter blows. The signal fades into AM static over 75 s; at zero
the station is off the air and the dead-air meter counts. Fix: click the left door,
walk into the transmitter room, take the **833A** from the shelf (one box is marked
BAD), click the transmitter to seat it, then click the chair. Leaving the booth
costs +1 Static. Debug key: **F10**. Code: `scripts/tube_job.gd`, walking shared with
the breaker job in `scripts/walk_mode.gd`.

## New fields (December batch)

### On a call
- `"after_thought": "..."` - what Jamie thinks once the call is over (shown if
  the call was aired or hung up, not if it was missed). Even "...?" helps.
- `"request_from": "Marge"` - the name shown on the request board for a call
  with `"request"` (defaults to the speaker's name). Every request call is
  listed on the board (click the sticky notes on the desk) with its status:
  not played yet / PLAYED / played (late) / wrong record / MISSED.
- `"figure": {"pos": [x, y, z], "scale": 1.0, "flip": false, "texture": "res://..."}`
  - where the man in the lot stands while a `describes_booth` caller is on the
  line. Night 4's two calls and night 5's each use a different spot and pose
  (`figure_peek.png` peeking round the window edge, `figure_hands.png` with a
  hand on the glass).

### On a dialogue line
- `"panic": 0.0..1.0` - for booth-describing callers. The panic effect starts
  faint (0.1, rising very slowly) when the call comes in and moves toward each
  line's value as the line appears; higher values rise faster. Write low values
  while he chats normally and 0.6-1.0 once he describes the room.

### On a night
- `"binder_ps": "..."` - a postscript under Management's signature in the binder.
- `"frequencies"` - every night now has its own dial list. Kinds: `numbers`,
  `broadcast`, `echo` (next caller's first words), `1971` (an old KVLT broadcast
  from the night of the gas), `whisper` (optional `"sound"`), and `ahead` (your
  own station a few seconds early; `"seconds"`, optional `"text"` with `{song}`
  and `{seconds}`). `"from": "02:00"` keeps a station silent until then.
- `"opening_forced": true` with `"opening_song"` - force the opening record
  (otherwise it's random; see docs/MUSIC.md).
- `"warp_music": true` - night 5's distorted music.
- `"ambience": {"every": [min, max], "flicker_every": [min, max], "events": [...],
  "whisper_chance": 0..1}` - overrides the random ambient events
  (`scripts/ambience.gd`; defaults rise from night 1 to 5). Events: `footsteps`,
  `knock`, `phone`, `static`, `shadow`.

### Deterioration
`booth.gd` `DECAY` sets, per night, how far the posters tilt, how big the water
stains are, how thick the dust on the desk is, the fog density outside, and how
many ceiling tiles sag or fall out (nodes under `Decay/` in the scene). Litter
in the lot and the van's flat tyres follow the night too, and a lamp is on in
the manager's office upstairs on nights 4-5.

## Story notes
The man in the lot who describes the booth is the grey-car man who took Danny
Price, and he is also the station manager, "Management", who writes the binder
rules. His rules keep the station on the air so the town keeps sleeping and
never remembers, and so his crime stays buried. Clues are seeded from night 1:
the homecoming girl mentions the grey car, the night-2 station notice about the
grey car, the binder P.S. lines, the night-3 wire about the contractor who laid
the east wing's floor now managing KVLT, the kid's and the requester's lines on
nights 3-4, and on night 4 he says "Management" out loud.

## Capture hooks added
`queue`, `pause_record`, `resume_record`, `skip30`, `advance` (press Enter on
the dialogue box), `requests`, `figure`, `figure_b`, `amb_knock`,
`amb_footsteps`, `amb_phone`, `amb_static`, `amb_shadow`, `amb_flicker`, and
`dial_<kHz>` (e.g. `dial_1290`). A shot can also have `"freeze": true` (hold
the walker in place off the walkable ground) and a 5th walker value for eye
height.

## Off the Air ending (December rework)

- Clicking the transmitter with every `off_air_requires` flag set first plays **the last
  broadcast**: Jamie sits down and picks one of three lines (`last_words` in
  data/endings.json overrides the defaults in endings.gd). The east wing line only shows
  with the Danny clues: Danny's calls aired on at least two nights (line 5 on night 2,
  the kid on nights 3, 4, 5) and the logbook opened on night 3 (`opened:logbook:n3`).
  The choice sets `last_words:<id>`.
- Then the blinds lift, the man taps the glass once (`glass_tap.wav`), and the next
  transmitter click pulls the plug. The clock blinks and stays at that minute.
- Last calls: `last_calls`, then `last_calls_told` (east wing line) or
  `last_calls_stopped`, and `last_calls_high` when the ratings tier is high.
- Dawn: porch lights along the town by ratings tier (low: Marge's only; mid: three houses;
  high: every house and the windows). Until ratings exist the tier is "mid".
- The truck: leaves (`leaf_litter.glb`) on the hood and windshield and a 1987 ticket.
- Cemetery: fresh flowers (`grave_flowers.glb`) at Danny's stone after the east wing line.
- Every panel close sets `opened:<panel>:n<night>`.
- New capture hooks: `last_words`, `say_<id>`, `tap_glass`, `ticket`, `off_air`,
  `dawn_<tier>`, `flag_<flag>`, `next`, `cem_danny`.

## Sign Off ending (December rework)

- The manager's note gets one line by ratings tier (`note_line` in data/endings.json
  overrides the defaults in endings.gd). Until ratings exist the tier is "mid".
- While he waves under the streetlight, his reflection stands behind Jamie's chair in the
  window glass; the camera turns around to an empty booth.
- Midnight again: `_reset_to_night_one()` puts the booth back the way it was on night 1
  (`_apply_night_props(1)` and `_apply_decay(1)`; poster tilt is now reapplied from each
  item's original hang, so decay can be applied more than once).
- The trucker's first call comes in again (`loop_call`), slowed, and plays itself: dialogue
  lines with `"auto": <seconds>` advance on their own.
- The logbook races from night 12 to tonight: night N is 1987-10-14 + N days, printed with
  today's real date.
- Saves that ended at Sign Off show "Continue · Night 6" on the title screen, with the
  booth window glowing and a figure in it; Continue plays a short midnight vignette
  (`loop_vignette()`) and returns to the title.
- Capture hooks: `so_reflect`, `so_reset`, `so_loop`, `so_log`, `so_vignette`; a shot with
  `"keep_camera": true` leaves the camera to the ending. Menu captures take
  `"signed_off": true` to show the after-Sign-Off title screen.

## Ratings (step 3: core)

- `GameState.rating` is KVLT's share (starts at 3.0, saved; old saves start at 3.0).
  `GameState.add_rating(key)` adds a line item; the points per key, the rivals, tier names
  and Management's remarks live in `data/ratings.json`.
- Shown in blue under the money ("3.4 SHARE"); each change floats up beside it.
- Hooked up so far: requests played / late / wrong / missed, dead air past the limit,
  hanging up on a regular (trucker, Marge, the insomniac), a jammed cart left for 30 s,
  a night with no dead air, and the truth actions (line 5 / the kid on the air, the static
  on the air).
- At 5 AM the overnight book (`scripts/ratings_sheet.gd`) comes before the catalog: the
  market table, tonight's line items, the share and tier, and a red-pen remark.
  `GameState.close_ratings()` records `rating_history`.
- Capture hooks: `rate_<key>` adds a line item, `shift_end` runs 5 AM.

## Program log (step 4: scheduled tasks)

- `"tasks"` in a night file (see scripts/program_log.gd for the full format):
  - `station_id` at `"at"` (within `"within"` minutes, default 5): click the board.
  - `sponsor`: play the ad `"ad"` between `"after"` and `"before"`.
  - `wire_read`: read the bulletin `"wire"` on air before `"before"` (default 5 AM).
- Done in time: +points; still open when the window closes (or at 5 AM): the `_missed`
  key. Points and sheet labels are in data/ratings.json.
- Any bulletin read on air counts (+wire_read); one with `"truth": true` (the night 3
  vigil) brings complaints instead (truth_vigil).
- A record starting within 2 s of the last one ending is a clean segue (+0.03, at most
  five a night); queueing the next record makes it easy.
- The clipboard on the desk (`program_log.glb`, `program_log_panel.gd`) lists tonight's
  tasks with their times and ticks them off live.
- Capture hooks: `program_log`, `station_id`.

## Requests, contests and checks (step 5)

- Every record has a `"genre"` in data/songs.json: waltz, fiddle, rag, blues, rock, rap,
  synth pop.
- `"genre_request": "rock"` on a call is a dedication: any record of that genre counts
  (genre_played / genre_wrong / genre_late in data/ratings.json). It shows on the request
  board as "anything rock". `"request": "<song id>"` still asks for one exact record.
- `"ask": "time"` or `"ask": "weather"` on a call: for 25 s after it airs, clicking the
  board reads the time (or the newest weather bulletin) instead of a station ID
  (+time_check).
- Contests: seven calls with `"contest": true`, the seventh with `"contest_winner": true`,
  ringing three game minutes apart, plus a `contest` task naming the winner's call. The
  winner on the air is +contest; hanging up on them or letting them ring out fumbles it.
- New calls: nurse_n1 (rock), insomniac_n2 (now asks for a waltz), teen_n2 (rap) and the
  2:58 diner contest, dot_n3 (blues), insomniac_n3 (time check), homecoming_n4 (The
  Buffalo Rag), synth_n4 (synth pop), trucker_n4 (weather check) and the 2:42 contest.
- Capture hooks: `aired_<call>`, `play_<song>`, `board`.

## Let Go and Number One (step 6)

- The floor (`"floor"` in data/ratings.json, 1.5) is checked at 5 AM on nights 3, 4 and 5.
  Under it on night 3 or 4: the overnight book says "See me.", the catalog is skipped, the
  flag `fired` is set, and the next shift opens straight into Let Go. Under it on night 5:
  Let Go plays at 5 AM in place of Sign Off.
- Number One: at 5 AM on night 5, a share above every rival's night-5 share (8.4) plays
  Number One in place of Sign Off. Pulling the plug before 5 AM is still Off the Air.
- Text in data/endings.json can override: `pink_slip`, `let_go_call`, `let_go_static`,
  `new_host_page`, `number_one_rules`, `number_one_radio`.
- End cards now count to four: Sign Off 1, Off the Air 2, Let Go 3, Number One 4.
- Capture hooks: `share_<n>` sets the share, `let_go`, `number_one`, `close_sheet`.

## Management's handwriting and step 7

- Everything Management writes is in Cedarville Cursive (`UITheme.font_manager`): the rules binder and its P.S., the Sign Off note, the Let Go pink slip, the Number One rules, the red pen on the ratings sheet and the heading on the ratings chart. Jamie's own writing stays in Reenie Beanie (`UITheme.font_jamie`).
- Number One: the rules are in Management's hand but signed J. Ward, so the thought is now "J. Ward. That's my name. I don't remember signing it."
- Ratings chart: graph paper on the right wall (`Walls/RatingsChart`, drawn by `booth._draw_ratings_chart` into a SubViewport texture at the start of each night). Red line through the starting share and every finished night's share.
- Binder notes by tier: `binder_ps_by_rating` (low / mid / high) on nights 2 to 5 adds one line under the P.S. (`booth._binder_ps`).
- Tier flags: `rating:low`, `rating:mid` or `rating:high` is set at the start of each night. Gated calls: night 2 `still_on_n2` (low, 2:22), night 3 `whole_street_n3` (high, 3:05), night 4 `everyone_n4` (high) or `gone_off_n4` (Marge, low) at 3:30.
- Ratings bonus: $2 per share point (`pay_per_point` in data/ratings.json) added at the end of each shift, shown on the ratings sheet.
- Capture hook `hist_3.4_4.6_5.9` fills past nights' shares for chart shots.

## Step 8: tuning and the four test runs

Simulated five nights from data/ratings.json and each night's tasks, requests, contests, checks, wire bulletins and line 5 / static calls (start 3.0):

| Run | N1 | N2 | N3 | N4 | N5 | Ending |
|---|---|---|---|---|---|---|
| Perfect (everything done, nothing true aired, no dead air) | 4.1 | 5.5 | 6.8 | 8.3 | 9.35 | Number One |
| Near perfect (one slip a night) | 3.65 | 4.6 | 5.45 | 6.5 | 7.1 | Sign Off / high-tier Off the Air |
| Truth (perfect, but airs line 5, the kid, the static and the vigil) | 3.88 | 4.38 | 4.9 | 5.95 | 6.78 | Sign Off (mid) |
| Average (most tasks, half the requests, one dead air a night) | 3.49 | 4.05 | 4.67 | 5.36 | 5.85 | Sign Off (mid) |
| Careless (misses tasks, three dead airs a night) | 2.2 | 1.25 | 0.3 | 0 | 0 | Let Go on night 3 |

- Change: KQRS 98 FM now fades (8.1, 8.0, 7.8, 7.6, 7.4) instead of climbing to 8.4, so Number One means a clean run, not a flawless one, and a perfect run passes KQRS on the night 4 sheet first. Fits the story: by night 5 the whole town is tuned to KVLT.
- In-game checks (captures): night 5 at 7.6 starts Number One, at 6.0 Sign Off, at 1.2 Let Go; night 3 at 1.2 shows "See me." and fires.
- Fix: the paper notes from `_paper_note()` had the HUD theme's drop shadow behind the ink. It's now cleared on that label (and on the binder text).

## M7: sound mix and playtesting

- Records and ads now play at about the same loudness: each one has a `gain_db` in data/songs.json / data/ads.json (measured to -16 LUFS, never pushing a peak past -1 dB), added in `broadcast._apply_volume()`. Loud tracks (Too Cool, Twisted, MTA, Griphop) come down 2-4 dB; the four ads go up about 3 dB.
- Quiet real recordings brought up (peak-normalised in place): door_open/close, blinds_open/close/blinds, blinds_peek, heartbeat, shadow_brush. Note: tools/prep_bigsoundbank.sh still writes them at its old level; rerunning it would undo this.
- Playtest bot (`scripts/playtest_bot.gd`): `_captures/request.json` with `"playtest": {"style": "perfect" | "truth" | "careless", "time_scale": 8}` (and optional `"share"`) plays a whole night by itself (calls, records, requests, sponsor spots, wire, station IDs, the breaker and tube jobs) and appends the night's ratings to `_captures/playtest.txt`. No script errors on any night.
- Fixes from the playtests:
  - Night 1 diner spot window now to 1:30 (a single opening record could cover all of 0:00-1:00, and ads wait for the record).
  - Night 1 Route 9 fog bulletin moved from 4:00 to 3:00 (the last record of the night usually covered it).
  - Night 2 fair spot window now 2:00-3:30 (was 30 minutes).
  - Night 2 diner contest moved to 3:25-3:43 (it overlapped the 3:00 station ID and the 3:15 power cut, so the seventh caller rang while you were out at the breaker). Thought moved to 3:23.
  - Calls left ringing now cost a little: `call_missed` -0.05, `missed_regular` -0.10. Line 5, the kid, the static, contest callers and the man in the lot are exempt. Before this, ignoring the phone all night cost nothing.
- The man at the window: you hear him walk up on the gravel before he appears at the glass, and walk off when he goes. The "shadow" ambient event is now him (the same model) sliding past the window with his hand on the glass, with his steps and the brush of his palm. Footsteps are louder. Footsteps / shadow events are skipped while he's already at the window.
- Menu balance: the menu blips were drowning the theme. UI sounds down 6 dB (move -16, select / back / pause -15) and the menu theme up 3 dB (`_music.volume_db = 3.0` in main_menu.gd; its peaks stay under -2 dB).
