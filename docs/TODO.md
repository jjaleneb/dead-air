# To fix later

- [x] **The man in the lot (grey-car man / Management) should look like a real person,
  not a flat black shadow.** Right now he's a Sprite3D silhouette (`art/textures/figure.png`,
  `figure_peek.png`, `figure_hands.png`) placed per call by `"figure"` in the night files.
  Ideas: a modelled/rigged figure in Blender (overcoat, hat, grey face half-lit by the
  flood light) with a few poses for the peek, the second visit and the hand on the glass.

- [x] **Record crate: "On the turntable: … (m:ss left)" should count down live.** It's
  worked out once when the crate opens (`booth.gd` `_open_records()`, built from
  `broadcast.remaining()`), so it freezes. Make that header a Label that updates every
  frame (or every second) while the panel is open, and also follows Pause/Resume and
  the queued record dropping on.

- [x] **Trim Jamie's after-call thoughts.** Not every call needs an `after_thought`: keep
  them only for the strange, out-of-place calls (line 5, the static, the requester, Ray
  past night 2, the 1:17 insomniac, roll call...) and cut them from ordinary ones (lost
  dog, weather, homecoming, bakery...). And no thoughts at all while Jamie is terrified:
  remove them from the grey-car man's calls (`booth_caller_a`, `booth_caller_b`,
  `booth_caller_n5`), and have `booth.gd` skip any thought (after-call, ambient-event
  reactions in `ambience.gd`) while the panic effect is up (`_panic.amount` above ~0.2).

- [x] **Find a new tape deck rewind sound.** `audio/sfx/tape_rewind.wav` (played by the
  reel-to-reel on the desk, `Desk/TapeDeck/Rewind`) is synthesized. Look for a real CC0
  reel-to-reel or cassette rewind on BigSoundBank or Freesound, process it with
  `tools/prep_bigsoundbank.sh` and credit it in CREDITS.md.

- [x] **Jamie reacts to discoveries, not just calls.** A short thought the first time the
  player finds something odd (once per thing per night, never while panicked):
  - the tape deck: a replay that differs from what aired (calls with a `"replay"`, e.g. the
    insomniac's "someone woke me", the static's "is anyone still listening") ->
    "...That's not what she said." / "I didn't hear that on air."
  - the tuning dial: landing on a number station, an old 1971 broadcast, a whisper, the
    echo of the next caller, or the station a few seconds early -> e.g. "Numbers. Who
    reads numbers at this hour?", "That's... KVLT. From 1971?", "Someone's whispering.",
    "That's me. Before I've said it."
  Idea: an optional `"reaction"` field on each dial frequency (and on calls with a replay),
  shown by `dial_panel.gd` / `tape_deck.gd` once the signal is clear.

- [x] **Menus don't update while they're open.** Every panel is built once when it opens,
  so its state goes stale. Example: open the ad carts near the end of a song and they're
  all greyed out ("A record's playing"); when the song ends they stay greyed out until the
  menu is closed and reopened. Same for the record crate (caller on air ends, the
  countdown, queue/pause state), the tape deck ("someone's talking"), the phone panel and
  the request board. Fix: have the open panel refresh itself when the state it depends on
  changes (listen to `broadcast` content changes / `phone.line_changed` / dialogue
  finished, or re-check a few times a second), keeping the scroll position and focus.
  (The record crate's live countdown above is part of this.)

- [x] **Find new door opening and closing sounds.** `audio/sfx/door_open.wav` and
  `door_close.wav` (the booth door and the transmitter-room door, played by
  `breaker_job.gd` / `tube_job.gd`) are synthesized. Find real CC0 recordings of an old
  wooden interior door (creak on opening, latch on closing) on BigSoundBank or Freesound,
  process them with `tools/prep_bigsoundbank.sh` and credit them in CREDITS.md.

- [x] **Remove the night-2 grey car notice and Jamie's reaction to it.** In
  `data/nights/night_2.json`: the wire event `notice_n2_0335` at 03:35 ("STATION NOTICE ...
  Do not touch the grey car") and the thought at 03:38 ("The grey car. There's no car in
  the lot. Just the pickup."). The binder P.S. on night 2 ("The car in the lot is mine")
  is a separate clue and stays unless you say otherwise.

- [x] **Some thoughts react to the logbook before the player has opened it.** They're
  timed events at the start of night 3:
  - 00:02: "...someone's been writing in my logbook."
  - 00:05: "\"3:17 AM. Danny Price, put on air.\" That isn't my writing..."
  - 00:09: "Danny Price. I haven't heard that name since third grade."
  Fix: show these the first time the logbook is opened that night (e.g. an `"on_open":
  {"logbook": [...]}` block in the night file, shown by `booth.gd` after the panel closes),
  maybe keeping a vague early nudge ("Someone's moved my logbook."). The binder thoughts
  (nights 2, 4, 5) are fine as they are, since the binder can be seen on the desk.

- [x] **Move the insomniac off line 4.** Line 4 is the Static's line, and putting it on air
  brings the whispering (`ambience.gd`), so an ordinary caller there sounds wrong. In
  `data/nights/night_3.json` the 01:17 ring for `insomniac_n3` is on line 4: change it to
  line 3. Night 4 has the same problem (`insomniac_n4`, 01:17, line 4): move it to line 3
  too (line 3 is free then; if it's busy the call just retries 5 s later). Everything else
  on line 4 is the Static (nights 1-4) or Jamie's echo (night 5), which is right.

- [x] **Find a footstep sound for walking inside the booth.** `walker.gd` plays the gravel
  steps (`step_gravel_1..4.wav`) everywhere, just quieter indoors (`_footstep()`, carpet
  "faked" by volume). Find real CC0 footsteps on carpet / an old carpeted wooden floor
  (and maybe bare concrete for the transmitter room) on BigSoundBank or Freesound, cut them
  into a few single steps, and have `_footstep()` pick the set by where the walker is
  (booth carpet, transmitter-room concrete, gravel outside). Credit them in CREDITS.md.

- [x] **Each knock makes Jamie more scared.** Count the knocks this night (`ambience.gd`
  `_knock()`); each one raises the panic a step (`booth._panic.set_level`, small and
  fading back), with the reactions escalating ("...?" -> "Who's there?" -> silence/heavy
  breathing), and the man in the lot as the implied knocker.
- [x] **Jamie says Danny's name too early.** After night 3's "wave at me" call
  (`kid_n3_window`) the after-thought is "Nobody ever found me. ...Danny?". He shouldn't
  name him yet; something like "Nobody ever found... who? Who is this?"
- [x] **Why would the grey-car man warn Jamie about himself?** Night 4's rule "If a caller
  describes the booth, hang up and close the blinds" is written by Management, who IS that
  caller. Find a reason (e.g. the rule is a lure/test: he wants Jamie to close the blinds so
  Jamie can't see him walk up to the door; or someone else slipped that rule in; or it's an
  old rule from before him), or replace the rule with something that serves him.
- [x] **Jamie knows who Ray is too soon.** By night 4 he says "Ray? Ray, where are you?"
  and thinks "Ray Delaney. The trucker. Mile marker 14." The trucker should feel familiar
  but not identified: hold back the name connection (and the "How do I know his name is
  Ray?" thought on night 3) until Marge's message on night 5, or keep it to a hunch.
- [ ] **More variety in the record crate.** Almost everything is a waltz. Add other genres
  that fit an 80s AM station (blues, rock, rap/hip-hop, country, soul...). Must be free to
  ship: CC0 / CC BY / public domain, with credits; find real recordings.
- [x] **The knock can happen while Jamie is outside or opening the door.** `ambience.gd`
  should skip "knock" (and probably "footsteps"/"shadow") while `booth._walk.walking`, the
  booth door is open, or a job is running.
- [x] **"Something just went past the window" shows with the blinds shut.** Skip that
  thought (and the visible shadow) when `booth.blinds.closed`; with the blinds shut use
  only the sound, or a shadow through the slats with a different thought.
- [x] **The booth-caller panic can happen with the blinds already shut.** It needs to
  happen, so give it a version that works with the blinds closed: e.g. the slats rattle /
  a hand bends them down (the `blinds_peek` sound), a shape pressed against the slats,
  the door handle tried, or the blinds lifting by themselves.
- [x] **Flesh out both endings.** Off the Air: the giant memorial with the names looks
  tacky; make it more intimate and earned (dawn over the lot, the town's lights, Marge's
  porch light, Danny's school, smaller graves or a single plaque, more beats on the way).
  Sign Off: has no depth; build it out (the manager's note, the figure, Jamie staying,
  the station going on forever, a final turn).
