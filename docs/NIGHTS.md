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
