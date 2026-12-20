extends Node3D
## Root of the booth scene. Connects the systems to each other and to the HUD:
## desk objects -> panels and actions, phone -> GameState and logbook,
## night director -> clock/thoughts, broadcast -> now-playing text,
## and runs the start-of-night and end-of-night screens.

const SONGS_PATH := "res://data/songs.json"
const ADS_PATH := "res://data/ads.json"
const OUTCOME_WORDS := { "aired": "put on air", "hung_up": "hung up", "missed": "missed" }
## Dev tool: if this file exists (and says "enabled": true), the game takes
## screenshots from fixed camera angles into _captures/ and quits.
const CAPTURE_REQUEST := "res://_captures/request.json"

@onready var camera: SeatedCamera = $Player/Camera
@onready var phone: PhoneSystem = $PhoneSystem
@onready var blinds: Blinds = $Blinds
@onready var director: NightDirector = $NightDirector
@onready var broadcast: Broadcast = $Broadcast
@onready var dialogue: DialogueBox = $HUD/DialogueBox
@onready var phone_panel: PhonePanel = $HUD/PhonePanel
@onready var record_panel: PickerPanel = $HUD/RecordPanel
@onready var cart_panel: PickerPanel = $HUD/CartPanel
@onready var binder_panel: BinderPanel = $HUD/BinderPanel
@onready var logbook_panel: LogbookPanel = $HUD/LogbookPanel
@onready var dial_panel: DialPanel = $HUD/DialPanel
@onready var tape_panel: PickerPanel = $HUD/TapePanel
@onready var wire_panel: WirePanel = $HUD/WirePanel
@onready var requests_panel: RequestsPanel = $HUD/RequestsPanel
@onready var tapes: TapeDeck = $Tapes
@onready var shop_panel: ShopPanel = $HUD/ShopPanel
@onready var money_label: Label = $HUD/Money
## The ratings share, in blue under the money (built in code).
var rating_label: Label
var _rating_delta: Label
var ratings_sheet: RatingsSheet
## Tonight's scheduled duties (station IDs, sponsor spots, wire reads) and the clipboard.
var program_log: ProgramLog
var program_log_panel: ProgramLogPanel
var _dead_air_tonight := 0
@onready var lamp_model: Node3D = $Props/Lamp
@onready var decor_root: Node3D = $Desk/Decor
@onready var prompt_label: Label = $HUD/Prompt
@onready var log_label: Label = $HUD/Log
@onready var clock_label: Label = $HUD/Clock
@onready var now_playing_label: Label = $HUD/NowPlaying
@onready var thought_label: Label = $HUD/Thought
@onready var overlay: ColorRect = $HUD/ShiftOverlay
@onready var overlay_label: Label = $HUD/ShiftOverlay/Text

var songs: Array = []
var ads: Array = []
var _pause: PauseMenu
@onready var _film: ShaderMaterial = $Post/Film.material
var _panels: Array[UIPanel] = []
var _thought_tween: Tween
var _walk: WalkMode
var _job: BreakerJob
var _tube: TubeJob
var endings: Endings
var ambience: Ambience
## True while the dev screenshot tool is running, so nothing it triggers touches the save.
var capturing := false


func _ready() -> void:
	prompt_label.text = ""
	log_label.text = ""
	now_playing_label.text = ""
	thought_label.modulate.a = 0.0
	_style_hud()
	songs = _load_array(SONGS_PATH)
	ads = _load_array(ADS_PATH)
	_panels = [phone_panel, record_panel, cart_panel, binder_panel, logbook_panel,
			dial_panel, tape_panel, wire_panel, requests_panel]

	camera.hovered_changed.connect(_on_hovered_changed)
	for node in get_tree().get_nodes_in_group("interactable"):
		(node as Interactable).interacted.connect(_on_interacted)
	phone.call_ended.connect(_on_call_ended)
	phone.call_ended.connect(_booth_rule_call_ended)
	blinds.toggled.connect(_on_blinds_toggled)
	blinds.reopened_by_themselves.connect(_on_blinds_reopened)
	_panic = PanicFX.new()
	add_child(_panic)
	_panic.setup($HUD, camera)
	phone.line_changed.connect(_check_forbidden_line)
	phone.call_aired.connect(_on_call_aired)
	dialogue.line_shown.connect(_on_line_shown)
	broadcast.song_started.connect(_on_song_started)
	director.clock_changed.connect(func(text): clock_label.text = text)
	director.thought.connect(_show_thought)
	director.shift_ended.connect(_on_shift_ended)
	broadcast.now_playing_changed.connect(_on_now_playing_changed)
	broadcast.dead_air_limit_reached.connect(func():
			_dead_air_tonight += 1
			GameState.add_rating("dead_air")
			_show_thought("Dead air. The binder was pretty clear about that."))
	broadcast.ad_jammed.connect(_on_ad_jammed_rating)
	GameState.rating_changed.connect(_on_rating_changed)
	_build_rating_hud()
	record_panel.picked.connect(_on_record_picked)
	record_panel.picked_secondary.connect(_on_record_queued)
	director.skipped.connect(broadcast.skip_ahead)
	dial_panel.broadcast = broadcast
	dial_panel.discovered.connect(show_reaction)
	tapes.replay_differed.connect(_on_replay_differed)
	logbook_panel.closed.connect(func(): _on_panel_closed("logbook"))
	binder_panel.closed.connect(func(): _on_panel_closed("binder"))
	cart_panel.picked.connect(broadcast.play_ad)
	tape_panel.picked.connect(tapes.play)
	director.wire_received.connect(func(_b): _show_thought("The wire's printing something."))
	broadcast.ad_completed.connect(_on_ad_completed)
	broadcast.ad_jammed.connect(func(): _show_thought("The cart's jammed! Click the cart machine, quick."))
	broadcast.ad_lost.connect(func(ad): _show_thought("Lost the %s spot. No pay for that one." % ad.get("title", "")))
	shop_panel.bought.connect(_on_bought)

	_light_up_models()
	# Special jobs: both share the walk mode (getting out of the chair).
	_walk = WalkMode.new()
	_walk.booth = self
	add_child(_walk)
	_job = BreakerJob.new()
	_job.booth = self
	_job.walk = _walk
	add_child(_job)
	director.power_cut.connect(_job.start)
	endings = Endings.new()
	endings.booth = self
	add_child(endings)
	_tube = TubeJob.new()
	_tube.booth = self
	_tube.walk = _walk
	add_child(_tube)
	director.tube_blown.connect(_tube.start)
	_pause = PauseMenu.new()
	add_child(_pause)
	Settings.changed.connect(_apply_settings)
	GameState.static_changed.connect(_on_static_changed)
	_apply_settings()
	if OS.is_debug_build() and FileAccess.file_exists(CAPTURE_REQUEST):
		var req = JSON.parse_string(FileAccess.get_file_as_string(CAPTURE_REQUEST))
		if req is Dictionary and req.get("enabled", false) and req.has("night"):
			GameState.night = int(req["night"])   # dev screenshots of a later night
	_begin_night()
	if OS.is_debug_build() and FileAccess.file_exists(CAPTURE_REQUEST):
		_run_captures()


func _begin_night() -> void:
	var n := GameState.night
	# fired: the next shift is let go

	if GameState.has_flag("fired") and not GameState.has_meta("loop_vignette"):
		_apply_night_props(mini(n, 5))
		_apply_decay(mini(n, 5))
		ambience = Ambience.new()
		ambience.booth = self
		add_child(ambience)
		ambience.enabled = false
		endings.let_go()
		return

	# Continue after Sign Off: just the booth at midnight, the phone ringing, then back out.
	if GameState.has_meta("loop_vignette"):
		GameState.remove_meta("loop_vignette")
		_apply_night_props(1)
		_apply_decay(1)
		endings.loop_vignette()
		return
	if not director.start_night(n):
		_show_overlay("That's all the nights so far.\n\nMore shifts coming soon.\n\n(F8 restarts from night 1)")
		return
	broadcast.dead_air_limit = float(director.data.get("dead_air_limit", 15))
	broadcast.apply_ad_settings(director.data.get("ads", {}))
	GameState.earned_tonight = 0
	GameState.rating_tonight = {}
	_dead_air_tonight = 0
	program_log.setup(director.data)

	# tonight's ratings tier, for callers and binder notes that change with it

	for t in ["low", "mid", "high"]:
		GameState.flags.erase("rating:" + t)
	GameState.set_flag("rating:" + endings.share_tier())
	_draw_ratings_chart()
	_update_rating()
	_apply_night_props(n)
	_apply_decay(n)
	ambience = Ambience.new()
	ambience.booth = self
	add_child(ambience)
	ambience.setup(n, director.data)
	_apply_logbook_edits(n)
	_apply_decor()
	_update_money()
	broadcast.set_warped(bool(director.data.get("warp_music", false)))
	# Shut blinds open again by themselves after a while, sooner each night, so they
	# can't just stay closed; and the man in the lot only rings while they're open.
	blinds.reopen_after = float(director.data.get("blinds_reopen", [0, 30, 26, 22, 18, 15][clampi(n, 0, 5)]))
	director.ring_filter = func(c: Dictionary) -> bool: return not (c.get("describes_booth", false) and blinds.closed)
	var opening := _pick_opening_song(n)
	if not opening.is_empty():
		broadcast.play_song(opening)   # the previous host left a record spinning
	# Black screen with the night title, then fade into the booth.
	_show_overlay("NIGHT %d\n\n12:00 AM" % n)
	await get_tree().create_timer(2.0).timeout
	var fade := create_tween()
	fade.tween_property(overlay, "modulate:a", 0.0, 1.5)
	fade.tween_callback(overlay.hide)
	broadcast.enabled = true


func _on_shift_ended(n: int) -> void:
	program_log.close_night()
	if _dead_air_tonight == 0:
		GameState.add_rating("clean_night")
	var entry := GameState.close_ratings()

	# the last night: no shop, no next shift. the ratings pick the ending at 5 am

	if director.data.get("final", false):
		if endings.below_floor():
			endings.let_go()
		elif endings.is_number_one():
			endings.number_one()
		else:
			endings.sign_off()
		return
	broadcast.enabled = false
	_close_panels()
	_show_overlay("5:00 AM\n\nNight %d complete." % n, 2.0)
	await get_tree().create_timer(3.0).timeout
	# The overnight ratings book comes first, then the catalog.

	# the ratings bonus on top of the ad money

	var bonus := int(round(GameState.rating * float(GameState.rating_rules.get("pay_per_point", 2))))
	GameState.add_money(bonus)
	GameState.earned_tonight += bonus
	_update_money()
	entry["bonus"] = bonus
	ratings_sheet.open_with(entry, GameState.rating_tonight)
	await ratings_sheet.closed

	# under the floor from night 3 on: no catalog, and the next shift is the last

	if n >= 3 and endings.below_floor():
		GameState.set_flag("fired")
		GameState.advance_night()
		get_tree().reload_current_scene()
		return
	# Spend the night's ad money before the next shift. The catalog sits above the
	# black overlay; closing it (its button or Esc) starts the next night.
	shop_panel.open()
	await shop_panel.closed
	GameState.advance_night()   # also saves
	get_tree().reload_current_scene()


# ---------- desk interactions ----------

func _on_interacted(id: StringName) -> void:
	if id == &"chair":
		_walk.sit_down()
		return
	if id in [&"booth_door", &"breaker"]:
		_job.on_interact(id)
		return
	if id in [&"back_door", &"transmitter"] or String(id).begins_with("tube_box_"):
		_tube.on_interact(id)
		return
	if _walk.walking:
		show_thought("I should sit down first.")
		return
	if id == &"blinds":
		blinds.toggle()   # works with or without power
		return
	if _job.power_out:
		show_thought("Nothing. No power.")
		return
	match id:
		&"phone":
			_open(phone_panel)
		&"records":
			_open_records()
		&"carts":
			if broadcast.jammed:
				broadcast.fix_jam()   # clicking a jammed machine re-seats the cart
				_show_thought("Got it. Back on.")
				return
			_open_carts()
		&"binder":
			_close_panels()
			binder_panel.open_with(director.rules(), director.night, director.data.get("handwritten", []), _binder_ps())
		&"logbook":
			_close_panels()
			logbook_panel.open_with(GameState.logbook)
		&"board":
			_close_panels()
			if not _do_check():
				broadcast.station_id(director.clock_text())
		&"dial":
			_open(dial_panel)
		&"tape_deck":
			_open_tapes()
		&"wire":
			_open(wire_panel)
		&"program_log":
			_open(program_log_panel)
		&"requests":
			_close_panels()
			requests_panel.open_with(requests)
		_:
			_show_thought("Not now. I'll figure that out later.")


func _open(panel: UIPanel) -> void:
	_close_panels()
	panel.open()


func _close_panels() -> void:
	# Only one panel at a time, so they never stack on top of each other.
	for p in _panels:
		p.close()


func _speaker_name(speaker: String) -> String:
	return dialogue.speakers.get(speaker, {}).get("name", "Caller")


func _on_call_ended(call_id: String, outcome: String, speaker: String) -> void:
	GameState.record_call(call_id, outcome)
	_rate_call(call_id, outcome, speaker)
	var who := _speaker_name(speaker)
	# You only learn who rang if you picked up; a missed call is just "Unknown".
	if outcome == "missed":
		who = "Unknown caller"
	GameState.add_log_entry(director.clock_text(), "%s, %s" % [who, OUTCOME_WORDS.get(outcome, outcome)])
	print("Call ended: ", call_id, " -> ", outcome)
	_after_thought(call_id, outcome)


## "after_thought" on a call: what the host thinks once it's over (aired or hung up).
func _after_thought(call_id: String, outcome: String) -> void:
	if outcome == "missed":
		return
	var text: String = director.data.get("calls", {}).get(call_id, {}).get("after_thought", "")
	if text.is_empty():
		return
	await get_tree().create_timer(1.4).timeout
	if not dialogue.is_active():
		show_reaction(text)


## Jamie is too frightened to think in words: the man in the lot is on the line or
## at the window, or the knocking has got to him.
func panicked() -> bool:
	return not _threat.is_empty() or _panic.amount > 0.45 or _panic._target > 0.45


## A reaction thought (after a call, to a sound, to something found). Dropped while
## Jamie is panicking: no inner commentary when he's terrified.
func show_reaction(text: String) -> void:
	if panicked() or text.is_empty():
		return
	_show_thought(text)


## "on_open" in the night file: thoughts that wait until the player has actually
## looked at something, e.g. {"logbook": ["...", "..."]}. Shown one after another
## once the panel is closed, the first time it's opened that night.
var _on_open_done := {}


func _on_panel_closed(what: String) -> void:
	# Remember that it was looked at tonight (endings check e.g. "opened:logbook:n3").
	GameState.set_flag("opened:%s:n%d" % [what, GameState.night])
	var lines: Array = director.data.get("on_open", {}).get(what, [])
	if lines.is_empty() or _on_open_done.has(what):
		return
	_on_open_done[what] = true
	for line in lines:
		show_reaction(line)
		await get_tree().create_timer(5.4).timeout


## A tape replay with lines that never went out on air.
var _replays_noticed := {}


func _on_replay_differed(call_data: Dictionary) -> void:
	var id: String = call_data.get("id", "")
	if _replays_noticed.has(id):
		return
	_replays_noticed[id] = true
	await get_tree().create_timer(0.8).timeout
	show_reaction(call_data.get("replay_thought", "...That's not what went out on air."))


# ---------- rules and requests the game checks by itself ----------

var _penalized_calls := {}
var _pending_request := {}


## "forbidden_lines" in the night file: picking up one of those lines (screening it
## or putting it on air) breaks the rule once per call: +1 Static and a flag.
func _check_forbidden_line(line: int, state: PhoneSystem.LineState) -> void:
	if state not in [PhoneSystem.LineState.SCREENING, PhoneSystem.LineState.ON_AIR]:
		return
	# "screen_breaks_rule": screening this caller (asking who they are, who the song
	# is for...) is itself against the rules.
	var c = phone.calls[line]
	if c != null and c.get("describes_booth", false) and _threat.get("call", "") != c.get("id", ""):
		_start_booth_threat(c.get("id", ""))
	if c != null and state == PhoneSystem.LineState.SCREENING and c.has("screen_breaks_rule") \
			and not _penalized_calls.has(c.get("id", "") + ":screen"):
		_penalized_calls[c.get("id", "") + ":screen"] = true
		GameState.add_static(1, c["screen_breaks_rule"])
		GameState.set_flag("broke:screen:%s" % c.get("id", ""))
	var forbidden: Array = director.data.get("forbidden_lines", []).map(func(x): return int(x))
	if not ((line + 1) in forbidden) or phone.calls[line] == null:
		return
	var call_id: String = phone.calls[line].get("id", "")
	if _penalized_calls.has(call_id):
		return
	_penalized_calls[call_id] = true
	GameState.add_static(1, "picked up line %d" % (line + 1))
	GameState.set_flag("broke:line%d:night%d" % [line + 1, director.night])


## A call with "request": "<song id>" waits for the next record you put on:
## the right one sets "request:<call>:played", anything else "request:<call>:wrong".
## Night 4's rule: "If a caller describes the booth, hang up and close the blinds."
## A call with "describes_booth": true starts a slight panic (and puts someone out in
## the lot) as soon as you hear it. Airing the call, or leaving it on hold until it
## drops, costs +1 Static. After the call, the blinds have to be shut within
## "blinds_seconds" (night file, default 15) or it costs +1 Static more. The panic
## eases once the call is over and the blinds are shut.
var _threat := {}
var _panic: PanicFX


const FIGURE_DEFAULT := {"pose": "peek", "pos": [1.35, -2.65], "yaw": 0.0, "flip": false}


func _start_booth_threat(call_id: String) -> void:
	_threat = {"call": call_id, "ended": false}
	# Not full panic straight away: a faint unease while he talks like any caller.
	# The lines themselves ("panic": 0..1) push it up once he describes the room.
	_panic.set_level(0.1, 0.03)
	var c: Dictionary = director.data.get("calls", {}).get(call_id, {})
	_place_figure(c.get("figure", FIGURE_DEFAULT))

	# you hear him walk up before he's at the glass

	var fig := $Outside/Figure as Node3D
	var threat := _threat
	if ambience and not blinds.closed:
		await ambience.arrive(fig.position.x, fig.position.z)
	if _threat == threat:
		fig.visible = not blinds.closed


## He's right outside, peeking round the edge of the booth window. Where he stands
## and how he leans changes each time he comes ("figure" on the call).
func _place_figure(f: Dictionary) -> void:
	var fig := $Outside/Figure as Node3D
	var p: Array = f.get("pos", FIGURE_DEFAULT.pos)
	# [x, z] on the ground (an old [x, y, z] still works: y is ignored, he stands on the lot)
	var x := float(p[0])
	var z := float(p[p.size() - 1])
	fig.position = Vector3(x, 0.0, z)
	fig.rotation = Vector3(0.0, deg_to_rad(float(f.get("yaw", 0.0))), 0.0)
	var sc := float(f.get("scale", 1.0))
	# Mirrored when he's on the other side, so he still leans in toward the glass.
	fig.scale = Vector3(-sc if bool(f.get("flip", false)) else sc, sc, sc)
	var pose := str(f.get("pose", "peek")).capitalize()
	for child in fig.get_children():
		(child as Node3D).visible = child.name == pose


func _on_line_shown(line: Dictionary) -> void:
	if _threat.is_empty() or _threat.get("ended", false) or not line.has("panic"):
		return
	var level := float(line["panic"])
	# The higher it goes, the faster it climbs (and the heartbeat speeds with it).
	_panic.set_level(level, lerpf(0.04, 0.7, level))


func _booth_rule_call_ended(call_id: String, outcome: String, _speaker: String) -> void:
	if _threat.get("call", "") != call_id:
		return
	_threat["ended"] = true
	if outcome == "aired":
		GameState.add_static(1, "let a caller describe the booth on air")
		GameState.set_flag("broke:booth_caller:%s" % call_id)
	elif outcome == "missed":
		GameState.add_static(1, "didn't hang up on the caller")
		GameState.set_flag("broke:booth_caller:%s" % call_id)
	if blinds.closed:
		_end_booth_threat()
		return
	var threat := _threat
	await get_tree().create_timer(float(director.data.get("blinds_seconds", 15))).timeout
	if _threat == threat and not blinds.closed:
		GameState.add_static(1, "left the blinds open")
		GameState.set_flag("broke:blinds:%s" % call_id)


var _reopen_count := 0


func _on_blinds_reopened() -> void:
	_reopen_count += 1
	if director.night >= 2:
		show_reaction(["...I didn't touch them.", "The blinds are open again.", "...?", "They won't stay shut."][mini(_reopen_count - 1, 3)])


## The man in the lot only calls, and only stands at the window, while the blinds
## are open. Shutting them takes his ringing (or held) call off the line, to ring
## again once they're open, and he isn't at the glass behind shut slats; if they
## open again while he's still on the line, he's back.
func _on_blinds_toggled(closed: bool) -> void:
	if closed:
		for i in PhoneSystem.LINE_COUNT:
			var c = phone.calls[i]
			if c != null and c.get("describes_booth", false):
				var taken = phone.withdraw(i)
				if taken != null:
					director.ring_again(taken.get("id", ""), i)
	if not _threat.is_empty():
		if closed and _threat["ended"]:
			_end_booth_threat()
		else:
			$Outside/Figure.visible = not closed


func _end_booth_threat() -> void:
	GameState.set_flag("blinds:closed:%s" % _threat.get("call", ""))
	_threat = {}
	_panic.calm()
	var fig := $Outside/Figure as Node3D
	if fig.visible and ambience:
		ambience.leave(fig.position.x, fig.position.z)
	fig.visible = false


## With "request_required": true, ignoring the request breaks the rules: playing a
## different record, or none within "request_within" seconds (default 60), costs
## +1 Static and sets "request:<call>:missed" in place of "wrong".
var requests: Array = []


func _track_request(call_data: Dictionary) -> void:
	var genre: String = call_data.get("genre_request", "")
	var title := ""
	if genre.is_empty():
		var song := _find(songs, call_data["request"])
		title = song.get("title", call_data["request"])
	else:

		# a dedication: any record of that kind will do

		title = "anything %s" % genre
	requests.append({"call": call_data.get("id", ""), "song": call_data.get("request", ""),
			"genre": genre, "title": title,
			"who": call_data.get("request_from", _speaker_name(call_data.get("speaker", ""))),
			"status": "waiting"})


# does this record answer the request (the exact song, or any record of the genre)

func _request_matches(r: Dictionary, song: Dictionary) -> bool:
	if not String(r.get("genre", "")).is_empty():
		return song.get("genre", "") == r.genre
	return song.get("id", "") == r.get("song", "")


# ratings key for a request: request_played, or genre_played for dedications

func _request_key(r: Dictionary, status: String) -> String:
	return ("genre_" if not String(r.get("genre", "")).is_empty() else "request_") + status


func _set_request_status(call_id: String, status: String) -> void:
	for r in requests:
		if r.call == call_id and r.status in ["waiting", "wrong", "missed"]:
			r.status = status
			GameState.add_rating(_request_key(r, status))


func _on_call_aired(call_data: Dictionary) -> void:
	if not (call_data.has("request") or call_data.has("genre_request")):
		return
	_track_request(call_data)
	var req := {"call": call_data.get("id", ""), "song": call_data.get("request", ""),
			"genre": call_data.get("genre_request", ""),
			"required": call_data.get("request_required", false)}
	_pending_request = req
	if req["required"]:
		await get_tree().create_timer(float(call_data.get("request_within", 60))).timeout
		if _pending_request == req:   # still waiting: they never played anything
			_pending_request = {}
			GameState.set_flag("request:%s:missed" % req["call"])
			_set_request_status(req["call"], "missed")
			GameState.add_static(1, "ignored a request")


func _on_song_started(song: Dictionary) -> void:
	# an earlier request on the board that finally gets its record

	for r in requests:
		if not _request_matches(r, song):
			continue
		if r.status in ["wrong", "missed"]:
			r.status = "late"
			GameState.add_rating(_request_key(r, "late"))
		elif r.status == "waiting" and r.call != _pending_request.get("call", ""):
			r.status = "played"
			GameState.add_rating(_request_key(r, "played"))
	if _pending_request.is_empty():
		return
	var req := _pending_request
	_pending_request = {}
	if _request_matches(req, song):
		GameState.set_flag("request:%s:played" % req["call"])
		_set_request_status(req["call"], "played")
	elif req["required"]:
		GameState.set_flag("request:%s:missed" % req["call"])
		_set_request_status(req["call"], "missed")
		GameState.add_static(1, "played the wrong request")
	else:
		GameState.set_flag("request:%s:wrong" % req["call"])
		_set_request_status(req["call"], "wrong")


# time and weather checks: a caller with "ask" wants one, and for 25 s after the
# call the board reads the time (or the latest wire weather) instead of a station id

var _pending_check := {}


func _start_check(kind: String) -> void:
	_pending_check = {"kind": kind, "until": Time.get_ticks_msec() + 25000}
	await get_tree().create_timer(2.5).timeout
	show_thought("They want the %s. I can give it on the board." % kind)


func _do_check() -> bool:
	if _pending_check.is_empty() or Time.get_ticks_msec() > int(_pending_check.until):
		_pending_check = {}
		return false
	if not broadcast.can_talk():
		return false
	var kind: String = _pending_check.kind
	_pending_check = {}
	var lines := [{"speaker": "host", "text": "It's %s here in Coldwater. You're listening to KVLT 1340." % director.clock_text()}]
	if kind == "weather":
		var text := "Cold and foggy in the valley tonight. Bundle up out there."
		for b in wire_panel.wire.bulletins:
			if String(b.get("id", "")).begins_with("wx"):
				text = String(b.get("text", text)).split(". ")[0] + "."
		lines = [{"speaker": "host", "text": "The weather: " + text}]
	GameState.add_rating("time_check")
	broadcast.talk("Time check" if kind == "time" else "Weather", lines)
	return true


## "logbook_edits" in the night file rewrite earlier pages, once per save:
##   {"night": 1, "match": "The Trucker", "text": "..."}  replaces every entry from
##       that night whose text contains "match"
##   {"night": 1, "time": "3:17 AM", "add": "..."}         slips in an entry that was
##       never written
func _apply_logbook_edits(n: int) -> void:
	var edits: Array = director.data.get("logbook_edits", [])
	if edits.is_empty() or GameState.has_flag("logbook_edited:night%d" % n):
		return
	for e in edits:
		var on_night := int(e.get("night", 1))
		if e.has("add"):
			GameState.logbook.append({"night": on_night, "time": e.get("time", "?"), "text": e["add"]})
			continue
		for entry in GameState.logbook:
			if int(entry.get("night", 0)) == on_night and String(e.get("match", "")) in String(entry.get("text", "")):
				entry["text"] = e.get("text", entry["text"])
	# Keep the pages in order: by night, then by clock time.
	GameState.logbook.sort_custom(func(a, b):
		return [int(a.night), _minutes(a.time)] < [int(b.night), _minutes(b.time)])
	GameState.set_flag("logbook_edited:night%d" % n)


static func _minutes(t: String) -> int:
	var hm := t.replace(" AM", "").split(":")
	if hm.size() < 2:
		return 0
	return (int(hm[0]) % 12) * 60 + int(hm[1])


func _ad_label(ad: Dictionary) -> String:
	var length := int(float(ad.length) * broadcast.length_multiplier)
	var pay := "paid" if broadcast.paid_tonight(ad.id) else "pays $%d" % broadcast.ad_pay(ad)
	return "%s   (%d s, %s)" % [ad.title, length, pay]


func _on_bought(_item: Dictionary) -> void:
	_apply_decor()
	_update_money()


func _on_ad_completed(ad: Dictionary, amount: int) -> void:
	if amount > 0:
		_show_thought("+$%d from %s." % [amount, ad.get("title", "the sponsor")])
	else:
		_show_thought("They already paid for that spot tonight.")
	_update_money()


## The record crate: every record with its real running time, plus the
## turntable's pause button and "queue next" for when a record's already on.
func _open_records() -> void:
	_close_panels()
	_notice_new_records()
	var opts := {}
	if broadcast.song_playing():
		opts["header"] = _turntable_text()
		var buttons := [{"text": "Resume" if broadcast.paused else "Pause",
				"call": func(): _toggle_record_pause()}]
		if not broadcast.queued.is_empty():
			buttons.append({"text": "Clear queue", "call": func(): broadcast.clear_queue(); _open_records()})
		opts["buttons"] = buttons
		opts["secondary"] = "Queue next"
	record_panel.open_with(_available_songs(),
			func(s): return "%s  -  %s   (%s)" % [s.title, s.artist, _fmt_len(_song_seconds(s))],
			not broadcast.caller_on_air(), "A caller is on air. Wait until they're done.",
			"(Nothing here yet.)", opts)


func _toggle_record_pause() -> void:
	var now_paused := broadcast.toggle_pause()
	_show_thought("Needle's up. That's dead air." if now_paused else "And we're back.")
	_open_records()


## Open menus follow the game: rebuilt when what they depend on changes (a record
## ending, a caller going off air...), and the record crate's countdown ticks live.
var _menu_sig := {}
var _menu_tick := 0.0


func _process(delta: float) -> void:
	_menu_tick -= delta
	if _menu_tick > 0.0:
		return
	_menu_tick = 0.2
	if record_panel.visible:
		var sig := [broadcast.song_playing(), broadcast.caller_on_air(), broadcast.paused,
				broadcast.queued.get("id", ""), broadcast.now_song().get("id", "")]
		if _menu_sig.get("records") != sig:
			var first := not _menu_sig.has("records")
			_menu_sig["records"] = sig
			if not first:
				_open_records()
		else:
			record_panel.set_header(_turntable_text())
	else:
		_menu_sig.erase("records")
	if cart_panel.visible:
		var sig := [broadcast.caller_on_air(), broadcast.song_playing(), broadcast.jammed,
				ads.filter(func(a): return broadcast.paid_tonight(a.id)).size(), broadcast.content]
		if _menu_sig.get("carts") != sig:
			var first := not _menu_sig.has("carts")
			_menu_sig["carts"] = sig
			if not first and not broadcast.jammed:
				_open_carts()
	else:
		_menu_sig.erase("carts")
	if tape_panel.visible:
		var sig := [tapes.can_play(), tapes.recordings.size()]
		if _menu_sig.get("tapes") != sig:
			var first := not _menu_sig.has("tapes")
			_menu_sig["tapes"] = sig
			if not first:
				_open_tapes()
	else:
		_menu_sig.erase("tapes")
	if requests_panel.visible:
		var sig := requests.map(func(r): return r.status)
		if _menu_sig.get("requests") != sig:
			var first := not _menu_sig.has("requests")
			_menu_sig["requests"] = sig
			if not first:
				requests_panel.open_with(requests)
	else:
		_menu_sig.erase("requests")


func _open_carts() -> void:
	_close_panels()
	var song_on := broadcast.song_playing()
	cart_panel.open_with(ads, _ad_label, not broadcast.caller_on_air() and not song_on,
			"A record's playing. Ads go on after it ends." if song_on
			else "A caller is on air. Wait until they're done.")


func _open_tapes() -> void:
	_close_panels()
	tape_panel.open_with(tapes.recordings,
			func(r): return "%s   %s" % [r.time, _speaker_name(r.call.get("speaker", ""))],
			tapes.can_play(),
			"Someone's talking. Wait until they're done.",
			"No calls recorded yet. Put someone on air first.")


func _turntable_text() -> String:
	var t := int(ceil(broadcast.remaining()))
	var text := "On the turntable: %s  (%d:%02d left)%s" % [broadcast.now_song().get("title", "?"),
			int(t / 60.0), t % 60, "  - PAUSED" if broadcast.paused else ""]
	if not broadcast.queued.is_empty():
		text += "\nUp next: " + String(broadcast.queued.get("title", ""))
	return text


func _on_record_picked(song: Dictionary) -> void:
	broadcast.play_song(song)


func _on_record_queued(song: Dictionary) -> void:
	broadcast.queue_song(song)
	_show_thought("%s is up next." % song.get("title", "That one"))


var _length_cache := {}


## A record's real running time, read from its audio file (songs.json "length"
## is only a fallback for the placeholder tape).
func _song_seconds(song: Dictionary) -> float:
	var id: String = song.get("id", "")
	if not _length_cache.has(id):
		var stream := broadcast._stream_for(song)
		_length_cache[id] = stream.get_length() if stream != broadcast._placeholder else float(song.get("length", 45))
	return _length_cache[id]


static func _fmt_len(seconds: float) -> String:
	var t := int(round(seconds))
	return "%d:%02d" % [int(t / 60.0), t % 60]


## Each night starts on a different ordinary record, picked at random. Marge's
## songs and Valse Triste never open a night; a night file can still force one
## ("opening_song" with "opening_forced": true, as night 5 does with Valse Triste).
const SPECIAL_SONGS := ["moonlight_miller_lake", "moe_uhane_grange", "valse_triste"]


func _pick_opening_song(n: int) -> Dictionary:
	if director.data.get("opening_forced", false):
		return _find(songs, director.data.get("opening_song", ""))
	var pool := _available_songs().filter(func(s): return not s.id in SPECIAL_SONGS)
	var fresh := pool.filter(func(s): return not GameState.has_flag("opening:" + s.id))
	if fresh.is_empty():
		fresh = pool
	if fresh.is_empty():
		return {}
	var song: Dictionary = fresh[randi() % fresh.size()]
	GameState.set_flag("opening:" + song.id)
	print("Night %d opens with %s" % [n, song.id])
	return song


## Songs on the shelf: the extra ones need the second record crate. New records turn
## up in the crate every night; with the second crate bought, every record marked
## "early_with" is on the shelf from the start (story songs like Valse Triste still wait).
func _available_songs() -> Array:
	return songs.filter(func(s): return (not s.has("requires") or GameState.owns(s.requires)) \
			and (int(s.get("from_night", 1)) <= GameState.night \
				or (s.has("early_with") and GameState.owns(s.early_with))))


## The first time the crate opens on a night that brought new records (and they
## weren't already on the shelf thanks to the second crate), Jamie notices them.
var _new_records_noticed := false


func _notice_new_records() -> void:
	if _new_records_noticed:
		return
	_new_records_noticed = true
	var fresh := songs.filter(func(s): return int(s.get("from_night", 1)) == GameState.night \
			and s.has("early_with") and not GameState.owns(s.early_with))
	if not fresh.is_empty():
		show_reaction("Someone left a few new records in the crate.")


## Shows bought decor in the booth and applies the equipped lamp shade colour.
## The lamp model's shade has its own material (DA_lampshade), so only the shade
## changes colour, not the brass neck and base.
func _apply_decor() -> void:
	for child in decor_root.get_children():
		child.visible = GameState.owns(child.name.to_snake_case())
	var shade_id: String = GameState.equipped.get("lamp_shade", "")
	var shade_mat: StandardMaterial3D = null
	for item in shop_panel.items:
		if item.id == shade_id and item.has("color"):
			shade_mat = StandardMaterial3D.new()
			shade_mat.albedo_color = Color(item.color[0], item.color[1], item.color[2])
			shade_mat.roughness = 0.45
	_override_surfaces(lamp_model, "DA_lampshade", shade_mat)


## The desk slowly changes with the town (moodboards: alive, slipping, dead).
func _apply_night_props(n: int) -> void:
	var dead := n >= 5
	$Desk/Binder/Closed.visible = not dead
	$Desk/Binder/Open.visible = dead
	$Desk/Logbook/Notepad.visible = not dead
	$Desk/Logbook/Log.visible = dead
	$Props/Mug.visible = not dead
	$Props/MugDead.visible = dead
	$Props/DonutBox.visible = n <= 3
	$Props/CoffeeJar.visible = not dead
	$Props/Ashtray.visible = n >= 3
	$Walls/Alive.visible = not dead
	$Walls/Dead.visible = dead
	# Outside: the house and truck rot away on the last night; the TV goes dark from night 3.
	$Outside/House/Alive.visible = not dead
	$Outside/House/Dead.visible = dead
	$Outside/House/PorchLight.visible = not dead
	$Outside/House/TVGlow.visible = n < 3
	$Outside/Pickup/Alive.visible = not dead
	$Outside/Pickup/Dead.visible = dead
	var tv := _glow_material(Color(0.5, 0.62, 1.0), Color(0.45, 0.6, 1.0), 1.3) if n < 3 \
			else _glow_material(Color(0.02, 0.02, 0.025), Color.BLACK, 0.0)
	_override_surfaces($Outside/House/Alive, "DA_house_tv", tv)
	# Coldwater's windows and the Bijou's marquee: lit for the first three nights, then
	# the town goes dark ("every light in Coldwater is out except one window").
	var town_lit := n < 4
	var win := _glow_material(Color(1.0, 0.78, 0.5), Color(1.0, 0.68, 0.32), 1.6) if town_lit \
			else _glow_material(Color(0.03, 0.03, 0.035), Color.BLACK, 0.0)
	var bulbs := _glow_material(Color(1.0, 0.85, 0.55), Color(1.0, 0.75, 0.4), 3.0) if n < 3 \
			else _glow_material(Color(0.1, 0.09, 0.08), Color.BLACK, 0.0)
	_override_surfaces($Outside/Town, "DA_town_window", win)
	_override_surfaces($Outside/Town, "DA_marquee", bulbs)
	_override_surfaces($Outside/StationExt, "DA_sign_neon", _glow_material(Color(1.0, 0.35, 0.2), Color(1.0, 0.25, 0.1), 4.0))
	_override_surfaces($Outside/StationExt, "DA_flood_lens", _glow_material(Color(1.0, 0.9, 0.7), Color(1.0, 0.85, 0.6), 5.0))


## Everything slowly goes wrong as the week goes on: barely there on nights 1-2,
## noticeable on 3, impossible to miss on 4-5. Posters tilt and slip, water stains
## spread across the ceiling and walls, ceiling tiles sag and fall out, dust
## settles on the desk, and the fog outside thickens.
const DECAY := {
	# night: [poster tilt deg, stain scale, dust alpha, lot fog density, sag, holes]
	1: [0.0, 0.0, 0.0, 0.025, 0, 0],
	2: [0.6, 0.35, 0.12, 0.028, 0, 0],
	3: [2.0, 0.7, 0.35, 0.034, 1, 0],
	4: [5.0, 1.0, 0.6, 0.042, 1, 1],
	5: [8.5, 1.3, 0.85, 0.055, 2, 2],
}


func _apply_decay(n: int) -> void:
	var d: Array = DECAY.get(clampi(n, 1, 5))
	var tilt: float = d[0]
	# Posters and cards on the walls tilt, each its own way, more every night.
	var i := 0
	for path in ["Walls/Banner", "Walls/TeamPhoto", "Walls/Card1", "Walls/Card2", "Walls/Card3",
			"Walls/PrintRight", "Walls/Calendar", "Walls/Alive/PrintLeft", "Walls/Records/Sleeve1",
			"Walls/Records/Sleeve2", "Walls/Records/Sleeve3", "Desk/Decor/Poster"]:
		var item := get_node_or_null(path) as Node3D
		i += 1
		if item == null:
			continue
		var sgn := -1.0 if i % 2 == 0 else 1.0
		var amount := tilt * (0.5 + float((i * 37) % 10) / 10.0) * sgn
		# Start from the item's original hang, so applying decay again (Sign Off
		# snaps the booth back to night 1) doesn't add up.
		if not item.has_meta("base_basis"):
			item.set_meta("base_basis", item.transform.basis)
		item.transform.basis = item.get_meta("base_basis")
		# Every wall item's local Z points out of its wall, so this turns it in the wall's plane.
		item.rotate_object_local(Vector3.BACK, deg_to_rad(amount))
	# The listener card nearest the door has come unpinned by night 4.
	var card := get_node_or_null("Walls/Card3") as Node3D
	if card:
		card.visible = n < 4
	var fallen := get_node_or_null("Decay/FallenCard") as Node3D
	if fallen:
		fallen.visible = n >= 4
	# Stains spread: the decals grow (and show up at all from night 2).
	for st in get_node("Decay/Stains").get_children():
		var decal := st as Decal
		if not decal.has_meta("base"):
			decal.set_meta("base", decal.size)
		decal.visible = d[1] > 0.0
		var base: Vector3 = decal.get_meta("base")
		decal.size = Vector3(base.x * d[1], base.y, base.z * d[1])
	# Dust and grime on the desk and everything on it.
	var dust := get_node("Decay/Dust") as Decal
	dust.visible = d[2] > 0.0
	dust.modulate = Color(1, 1, 1, d[2])
	# Ceiling tiles: one sags from night 3; tiles go missing on 4 and 5.
	$Decay/Ceiling/Sag1.visible = d[4] >= 1
	$Decay/Ceiling/Sag2.visible = d[4] >= 2
	$Decay/Ceiling/Hole1.visible = d[5] >= 1
	$Decay/Ceiling/Hole2.visible = d[5] >= 2
	$Decay/Ceiling/Hanging.visible = d[5] >= 2
	# Fog thickens outside.
	var mist := ($Outside/LotMist as FogVolume).material as FogMaterial
	if mist:
		mist.density = d[3]
	var side := ($Outside/SideMist as FogVolume).material as FogMaterial
	if side:
		side.density = d[3] * 1.2
	# The yard goes to ruin: more litter each night, the van's tyres flat by night 4.
	for k in range(1, 4):
		var litter := get_node_or_null("Outside/Yard/Litter%d" % k) as Node3D
		if litter:
			litter.visible = n >= k + 1
	var lamp := get_node_or_null("Outside/Station/MgmtLamp") as Light3D
	if lamp:
		lamp.visible = n >= 4   # someone's working late in the manager's office
	var van := get_node_or_null("Outside/Yard/Van") as Node3D
	if van:
		van.position.y = -0.06 if n >= 4 else 0.0
		van.rotation_degrees.z = 1.6 if n >= 4 else 0.0


## Meter faces, the tuner dial and the lamp bulb are exported unlit; light them here
## so their glow can be tuned in one place (and switched off later in the story).
func _light_up_models() -> void:
	var amber := _glow_material(Color(1.0, 0.72, 0.38), Color(1.0, 0.6, 0.22), 1.1)
	# The transmitter room's equipment rack: modulation meters and pilot lamps.
	_override_surfaces($Back/Dressing/Rack, "DA_rack_meter", _glow_material(Color(1.0, 0.75, 0.45), Color(1.0, 0.62, 0.3), 1.2))
	_override_surfaces($Back/Dressing/Rack, "DA_rack_lamp", _glow_material(Color(1.0, 0.25, 0.08), Color(1.0, 0.18, 0.05), 3.0))
	_override_surfaces($Desk/MixingBoard/Model, "DA_meter_face", amber)
	_override_surfaces($Desk/TapeDeck/Model, "DA_meter_face", amber)
	_override_surfaces($Desk/TapeDeck/Model, "DA_amber_lamp", _glow_material(Color(1, 0.55, 0.15), Color(1, 0.5, 0.12), 2.5))
	_override_surfaces($Desk/Tuner/Model, "DA_meter_face", amber)
	_override_surfaces($Desk/Tuner/Model, "DA_dial", _glow_material(Color(1.0, 0.7, 0.35), Color(1.0, 0.55, 0.2), 1.4))
	_override_surfaces(lamp_model, "DA_bulb", _glow_material(Color(1, 0.9, 0.7), Color(1, 0.8, 0.5), 4.0))
	# Outside: lit windows, porch light, the sodium streetlight and the red beacons.
	var house := $Outside/House/Alive
	_override_surfaces(house, "DA_house_window", _glow_material(Color(1, 0.75, 0.45), Color(1, 0.62, 0.3), 1.6))
	_override_surfaces(house, "DA_porch_light", _glow_material(Color(1, 0.85, 0.6), Color(1, 0.75, 0.45), 4.0))
	_override_surfaces($Outside/Streetlight/Model, "DA_street_lens", _glow_material(Color(1, 0.6, 0.25), Color(1, 0.55, 0.2), 5.0))
	var beacon := _glow_material(Color(1, 0.1, 0.08), Color(1, 0.08, 0.05), 6.0)
	_override_surfaces($Outside/Tower/Model, "DA_beacon", beacon)
	_override_surfaces($Outside/Hills/Headframe/Model, "DA_beacon", beacon)
	# Lava lamp (shop decor): tinted see-through glass with glowing wax inside.
	var lava := $Desk/Decor/LavaLamp/Model
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(1.0, 0.55, 0.2, 0.32)
	glass.roughness = 0.08
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.42, 0.12)
	glass.emission_energy_multiplier = 0.45
	_override_surfaces(lava, "DA_lava_glass", glass)
	_override_surfaces(lava, "DA_lava_wax", _glow_material(Color(1, 0.5, 0.15), Color(1, 0.38, 0.08), 2.2))


static func _glow_material(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat


## Sets (or clears, with null) the override on every surface under `root` whose
## material is called `mat_name` in Blender. Returns how many surfaces matched.
static func _override_surfaces(root: Node, mat_name: String, mat: Material) -> int:
	var count := 0
	for child in root.get_children():
		count += _override_surfaces(child, mat_name, mat)
	var mesh_node := root as MeshInstance3D
	if mesh_node and mesh_node.mesh:
		for s in mesh_node.mesh.get_surface_count():
			var m := mesh_node.mesh.surface_get_material(s)
			if m and m.resource_name == mat_name:
				mesh_node.set_surface_override_material(s, mat)
				count += 1
	return count


# ---------- HUD ----------

## Gives the HUD the VCR on-screen-display look (see UITheme): monospace,
## hard black edges, the clock in tape-counter red.
func _style_hud() -> void:
	# UI under a CanvasLayer doesn't inherit the root window's theme, so hand
	# it to each top-level HUD control (paper panels keep their own copy).
	for c in $HUD.get_children():
		if c is Control and (c as Control).theme == null:
			(c as Control).theme = UITheme.theme
	UITheme.style_osd(clock_label, 30, Color(1.0, 0.33, 0.27))
	UITheme.style_osd(money_label, 20, Color(0.62, 0.92, 0.5))
	UITheme.style_osd(now_playing_label, 16)
	UITheme.style_osd(log_label, 15, Color(UITheme.CREAM, 0.75))
	UITheme.style_osd(prompt_label, 20, UITheme.CREAM)
	UITheme.style_osd(overlay_label, 34, UITheme.CREAM)
	thought_label.add_theme_font_override("font", UITheme.font_light)
	thought_label.add_theme_font_size_override("font_size", 21)
	thought_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	thought_label.add_theme_constant_override("outline_size", 5)
	# The dialogue box drops the scene's flat white-bordered box for the shared panel.
	if dialogue.get_theme_stylebox("panel") is StyleBoxFlat:
		dialogue.remove_theme_stylebox_override("panel")
	var name_label := dialogue.get_node("Margin/VBox/Name") as Label
	name_label.add_theme_font_override("font", UITheme.font_title)
	name_label.add_theme_font_size_override("font_size", 20)
	var hint := dialogue.get_node("Margin/VBox/Hint") as Label
	hint.text = "ENTER ◆"
	UITheme.style_osd(hint, 13, UITheme.AMBER)

func _update_money() -> void:
	money_label.text = "$%d" % GameState.money


func _on_now_playing_changed(text: String) -> void:
	now_playing_label.text = text
	var dead := text.begins_with("DEAD AIR") or text.begins_with("CART JAMMED") or text.begins_with("PAUSED")
	now_playing_label.modulate = Color(1, 0.3, 0.25) if dead else Color(0.85, 0.82, 0.75)


func _on_hovered_changed(target: Interactable) -> void:
	prompt_label.text = target.prompt if target else ""


# ---------- ratings ----------

# the binder's p.s., plus management's line about last night's numbers

func _binder_ps() -> String:
	var ps: String = director.data.get("binder_ps", "")
	var by: Dictionary = director.data.get("binder_ps_by_rating", {})
	var line: String = by.get(endings.share_tier(), "")
	if line.is_empty():
		return ps
	return (ps + "\n" + line) if not ps.is_empty() else line


# the ratings chart on the right wall: graph paper with a grease-pencil line through
# every night's share so far, drawn into a texture once a night

const CHART_PX := Vector2i(504, 408)
var _chart_vp: SubViewport


func _draw_ratings_chart() -> void:
	var board := get_node_or_null("Walls/RatingsChart") as Node3D
	if board == null:
		return
	if _chart_vp == null:
		_chart_vp = SubViewport.new()
		_chart_vp.size = CHART_PX
		_chart_vp.transparent_bg = false
		_chart_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(_chart_vp)
		var canvas := Control.new()
		canvas.size = Vector2(CHART_PX)
		canvas.draw.connect(func(): _paint_chart(canvas))
		_chart_vp.add_child(canvas)
		var face := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.42, 0.34)
		face.mesh = quad
		face.position = Vector3(0, 0, 0.004)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _chart_vp.get_texture()
		mat.roughness = 0.9
		face.material_override = mat
		board.add_child(face)
	_chart_vp.get_child(0).queue_redraw()

	# the redraw lands next frame, so render the texture after it

	await get_tree().process_frame
	_chart_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _paint_chart(c: Control) -> void:
	var w := float(CHART_PX.x)
	var h := float(CHART_PX.y)
	c.draw_rect(Rect2(0, 0, w, h), Color(0.9, 0.9, 0.8))
	var left := 64.0
	var right := w - 24.0
	var top := 70.0
	var bottom := h - 44.0

	# graph paper

	for i in range(0, 41):
		var y := lerpf(bottom, top, i / 40.0)
		c.draw_line(Vector2(left, y), Vector2(right, y), Color(0.55, 0.75, 0.6, 0.55 if i % 4 == 0 else 0.25), 1.0)
	for i in range(0, 21):
		var x := lerpf(left, right, i / 20.0)
		c.draw_line(Vector2(x, top), Vector2(x, bottom), Color(0.55, 0.75, 0.6, 0.55 if i % 4 == 0 else 0.25), 1.0)
	c.draw_line(Vector2(left, top), Vector2(left, bottom), Color(0.2, 0.25, 0.25), 2.0)
	c.draw_line(Vector2(left, bottom), Vector2(right, bottom), Color(0.2, 0.25, 0.25), 2.0)

	# management's heading and the scale

	c.draw_string(UITheme.font_manager, Vector2(left, 46), "KVLT 1340  overnight share", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.12, 0.1, 0.16))
	for v in [0, 2, 4, 6, 8, 10]:
		var y := lerpf(bottom, top, v / 10.0)
		c.draw_string(UITheme.font_osd, Vector2(left - 34, y + 6), str(v), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.2, 0.25, 0.25))
	var px := func(n: int) -> float: return lerpf(left + 30, right - 20, (n - 1) / 4.0)
	for n in range(1, 6):
		c.draw_string(UITheme.font_osd, Vector2(px.call(n) - 6, bottom + 28), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.2, 0.25, 0.25))

	# the line: each finished night, then tonight's starting share

	var points := PackedVector2Array()
	var start := float(GameState.rating_rules.get("start", 3.0))
	points.append(Vector2(left, lerpf(bottom, top, start / 10.0)))
	for e in GameState.rating_history:
		var n := int(e.get("night", 1))
		if n < GameState.night:
			points.append(Vector2(px.call(n), lerpf(bottom, top, clampf(float(e.share), 0.0, 10.0) / 10.0)))
	var red := Color(0.72, 0.1, 0.08)
	if points.size() > 1:
		c.draw_polyline(points, red, 5.0, true)
	for p in points.slice(1):
		c.draw_circle(p, 6.0, red)


func _build_rating_hud() -> void:
	rating_label = Label.new()
	rating_label.name = "Rating"
	rating_label.anchor_left = 1.0
	rating_label.anchor_right = 1.0
	rating_label.offset_left = -220.0
	rating_label.offset_right = -16.0
	rating_label.offset_top = 100.0
	rating_label.offset_bottom = 124.0
	rating_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	rating_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rating_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(rating_label)
	$HUD.move_child(rating_label, money_label.get_index() + 1)
	UITheme.style_osd(rating_label, 18, Color(0.45, 0.72, 1.0))
	# The change floats up beside it for a moment (+0.15 / -0.10).
	_rating_delta = Label.new()
	_rating_delta.anchor_left = 1.0
	_rating_delta.anchor_right = 1.0
	_rating_delta.offset_left = -330.0
	_rating_delta.offset_right = -130.0
	_rating_delta.offset_top = 100.0
	_rating_delta.offset_bottom = 124.0
	_rating_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rating_delta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rating_delta.modulate.a = 0.0
	$HUD.add_child(_rating_delta)
	UITheme.style_osd(_rating_delta, 16, Color(0.45, 0.72, 1.0))
	program_log = ProgramLog.new()
	program_log.name = "ProgramLog"
	program_log.booth = self
	program_log.director = director
	program_log.broadcast = broadcast
	add_child(program_log)
	wire_panel.wire.bulletin_read.connect(program_log.on_bulletin_read)
	program_log_panel = ProgramLogPanel.new()
	program_log_panel.name = "ProgramLogPanel"
	program_log_panel.log_node = program_log
	$HUD.add_child(program_log_panel)
	_panels.append(program_log_panel)
	ratings_sheet = RatingsSheet.new()
	ratings_sheet.name = "RatingsSheet"
	$HUD.add_child(ratings_sheet)
	_panels.append(ratings_sheet)
	_update_rating()


func _update_rating() -> void:
	if rating_label:
		rating_label.text = "%.1f SHARE" % GameState.rating


func _on_rating_changed(_share: float, delta: float) -> void:
	_update_rating()
	_rating_delta.text = "%+.2f" % delta
	_rating_delta.add_theme_color_override("font_color", Color(0.45, 0.72, 1.0) if delta > 0 else Color(1.0, 0.45, 0.4))
	_rating_delta.offset_top = 100.0
	_rating_delta.offset_bottom = 124.0
	_rating_delta.modulate.a = 1.0
	var t := create_tween().set_parallel(true)
	t.tween_property(_rating_delta, "offset_top", 88.0, 1.6)
	t.tween_property(_rating_delta, "offset_bottom", 112.0, 1.6)
	t.tween_property(_rating_delta, "modulate:a", 0.0, 1.6).set_delay(0.6)
	var flash := create_tween()
	rating_label.modulate = Color(1.6, 1.6, 1.6)
	flash.tween_property(rating_label, "modulate", Color.WHITE, 0.8)


## Hanging up on a regular costs listeners; so does putting the wrong things on the air.
func _rate_call(call_id: String, outcome: String, speaker: String) -> void:
	program_log.on_call_ended(call_id, outcome)
	if outcome == "aired":
		var ask: String = director.data.get("calls", {}).get(call_id, {}).get("ask", "")
		if not ask.is_empty():
			_start_check(ask)
	var rules := GameState.rating_rules
	if outcome == "hung_up":
		var regular: bool = speaker in rules.get("regulars", []) or \
				rules.get("regular_calls", []).any(func(c): return call_id.begins_with(c))
		if regular:
			GameState.add_rating("hung_up_regular")
	elif outcome == "missed":

		# a listener left ringing (line 5, the kid, the static, contest callers and
		# the man in the lot don't count: leaving those is right, or punished already)

		var cd: Dictionary = director.data.get("calls", {}).get(call_id, {})
		if speaker in ["kid", "line5", "static"] or cd.get("contest", false) or cd.get("describes_booth", false):
			pass
		elif speaker in rules.get("regulars", []) or rules.get("regular_calls", []).any(func(c): return call_id.begins_with(c)):
			GameState.add_rating("missed_regular")
		else:
			GameState.add_rating("call_missed")
	elif outcome == "aired":
		if speaker in ["kid", "line5"]:
			GameState.add_rating("truth_line5")
		elif speaker == "static":
			GameState.add_rating("truth_static")


func _on_ad_jammed_rating() -> void:
	await get_tree().create_timer(30.0).timeout
	if broadcast.jammed:
		GameState.add_rating("jam_left")


func _show_overlay(text: String, fade_in: float = 0.0) -> void:
	overlay_label.text = text
	overlay.show()
	if fade_in > 0.0:
		overlay.modulate.a = 0.0
		create_tween().tween_property(overlay, "modulate:a", 1.0, fade_in)
	else:
		overlay.modulate.a = 1.0


## Public hooks for helper nodes (the breaker job).
func show_thought(text: String) -> void:
	_show_thought(text)


func on_hovered_changed(target: Interactable) -> void:
	_on_hovered_changed(target)


func close_all_panels() -> void:
	_close_panels()


func _show_thought(text: String) -> void:
	thought_label.text = text
	if _thought_tween:
		_thought_tween.kill()  # a new thought replaces one still on screen
	_thought_tween = create_tween()
	_thought_tween.tween_property(thought_label, "modulate:a", 1.0, 0.6)
	_thought_tween.tween_interval(4.0)
	_thought_tween.tween_property(thought_label, "modulate:a", 0.0, 1.2)


func _on_static_changed(_level: int) -> void:
	_apply_settings()


## Graphics quality and the VHS strength (which grows with the Static score).
func _apply_settings() -> void:
	Settings.apply_to_environment($WorldEnvironment.environment, [$DeskLamp])
	_film.set_shader_parameter("vhs_amount", Settings.vhs_amount(GameState.static_level))


# ---------- dev screenshots ----------

func _run_captures() -> void:
	var req = JSON.parse_string(FileAccess.get_file_as_string(CAPTURE_REQUEST))
	if not req is Dictionary or not req.get("enabled", false):
		return

	# a playtest: the bot plays the whole night instead of taking shots

	if req.has("playtest"):
		capturing = true
		if req.has("share"):
			GameState.rating = float(req.share)
			_update_rating()
		var bot := PlaytestBot.new()
		add_child(bot)
		bot.setup(self, req.playtest)
		return
	print("Captures: waiting ", req.get("wait", 5.0), " s")
	await get_tree().create_timer(float(req.get("wait", 5.0))).timeout
	print("Captures: starting")
	capturing = true
	if req.get("hide_hud", false):
		$HUD.hide()
	if req.get("show_decor", false):   # show every shop item, owned or not
		for d in $Desk/Decor.get_children():
			d.show()
	if req.has("skip_seconds"):
		director.elapsed += float(req.skip_seconds)   # e.g. jump to 3 AM for the echo
	for shot in req.get("shots", []):
		if not shot.get("keep_camera", false):   # endings move the camera themselves
			camera.lock_angles(float(shot.get("yaw", 0)), float(shot.get("pitch", 0)))
		_capture_open(String(shot.get("open", "")), true)
		if shot.has("walker"):   # [x, z, yaw, pitch]: stand up and look from there
			var w: Array = shot["walker"]
			_tube.debug_walk(w[0], w[1], w[2], w[3])
			# Off the walkable ground (the lot, the garage side) the walker would fall:
			# "freeze" holds him in place, and a 5th value lifts the eye (e.g. for the roof).
			_walk.walker.set_physics_process(not shot.get("freeze", false))
			if w.size() > 4:
				_walk.walker.global_position.y = float(w[4])
		# Give fog, shadows and the temporal effects a moment to settle at the new angle.
		await get_tree().create_timer(float(shot.get("delay", 0.6))).timeout
		# Waiting for frame_post_draw hangs while macOS isn't drawing the window
		# (covered, or the display asleep), so render the frame ourselves.
		await get_tree().process_frame
		RenderingServer.force_draw(false)   # render now even if macOS isn't drawing the window
		var image := get_viewport().get_texture().get_image()
		var path := "res://_captures/%s.png" % shot.get("name", "shot")
		image.save_png(ProjectSettings.globalize_path(path))
		_dev_log("%s static=%d flags=%s" % [path, GameState.static_level,
				GameState.flags.keys().filter(func(k): return k.begins_with("broke") or k.begins_with("request") or k.begins_with("blinds"))] + " panic=%.2f" % _panic.amount
				+ " | np='%s' db=%.1f pos=%.1f pitch=%.2f dead=%.1f" % [now_playing_label.text, broadcast.music.volume_db,
				broadcast.music.get_playback_position(), broadcast.music.pitch_scale, broadcast.dead_air]
				+ " fig=%s@%s" % [$Outside/Figure.visible, $Outside/Figure.global_position]
				+ " blinds=%s thought='%s'" % [blinds.closed, thought_label.text if thought_label else ""])
		print("Captured ", path, "  content=", broadcast.content, " music_db=", snappedf(broadcast.music.volume_db, 0.1),
				" paused=", broadcast.music.stream_paused, " pos=", snappedf(broadcast.music.get_playback_position(), 0.1), " static=", GameState.static_level,
				" flags=", GameState.flags.keys().filter(func(k): return k.begins_with("broke") or k.begins_with("request")))
		_capture_open(String(shot.get("open", "")), false)
	get_tree().quit()


## Lets a capture shot show a menu or panel ("open": "pause", "phone", ...).
func _capture_open(what: String, show_it: bool) -> void:
	if what.begins_with("say_"):   # "say_danny": answer the last-words card
		if show_it:
			endings._choice.id = what.trim_prefix("say_")
		return
	if what.begins_with("dawn_"):   # "dawn_high": the dawn town lights for a ratings tier
		if show_it:
			endings._dawn(0.1)
			endings._porch_light()
			endings._town_lights(what.trim_prefix("dawn_"))
		return
	if what.begins_with("aired_"):   # "aired_teen_n2": that call goes out on air and ends

		if show_it:
			var cid := what.trim_prefix("aired_")
			var cd: Dictionary = director.data.get("calls", {}).get(cid, {}).duplicate()
			cd["id"] = cid
			_on_call_aired(cd)
			_rate_call(cid, "aired", cd.get("speaker", ""))
		return
	if what.begins_with("play_"):   # "play_slow_burn": put that record on

		if show_it:
			broadcast.play_song(_find(songs, what.trim_prefix("play_")), true)
		return
	if what == "board":   # click the board (station id, or a time / weather check)

		if show_it:
			_on_interacted(&"board")
		return
	if what.begins_with("hist_"):   # "hist_3.4_4.6": past nights' shares, for the wall chart
		GameState.rating_history.clear()
		var parts := what.substr(5).split("_")
		for i in parts.size():
			GameState.rating_history.append({"night": i + 1, "share": float(parts[i]), "delta": 0.0})
		_draw_ratings_chart()
		return
	if what.begins_with("share_"):   # "share_1.2": set the ratings share

		if show_it:
			GameState.rating = float(what.trim_prefix("share_"))
			_update_rating()
		return
	if what == "close_sheet":

		if show_it: ratings_sheet.close()
		return
	if what == "let_go":

		if show_it: endings.let_go()
		return
	if what == "number_one":

		if show_it: endings.number_one()
		return
	if what.begins_with("rate_"):   # "rate_request_played": add a ratings line item
		if show_it:
			GameState.add_rating(what.trim_prefix("rate_"))
		return
	if what == "shift_end":   # 5 AM now: the ratings sheet, then the catalog
		if show_it:
			_on_shift_ended(GameState.night)
		return
	if what.begins_with("flag_"):   # "flag_opened:logbook:n3": set a story flag
		if show_it:
			GameState.set_flag(what.trim_prefix("flag_"))
		return
	if what.begins_with("dial_"):   # "dial_1290": open the receiver tuned to 1290 kHz
		if show_it:
			_open(dial_panel)
			dial_panel._slider.value = float(what.trim_prefix("dial_"))
		else:
			_close_panels()
		return
	match what:
		"ad_test":   # stop the record, run the shortest ad, and leave the carts open
			if show_it:
				broadcast._stop()
				broadcast.jam_chance = 0.0
				broadcast.play_ad(ads.reduce(func(a, b): return a if a.get("length", 99) < b.get("length", 99) else b))
				_open_carts()
		"carts":
			if show_it: _on_interacted(&"carts")
			else: _close_panels()
		"wire":
			if show_it: _open(wire_panel)
		"program_log":
			if show_it: _open(program_log_panel)
		"station_id":
			if show_it: broadcast.station_id(director.clock_text())
			else: _close_panels()
		"logbook":
			if show_it: logbook_panel.open_with(GameState.logbook)
			else: _close_panels()
		"clues":   # pretend every last request on the final night was met
			if show_it:
				for req in director.data.get("off_air_requires", []):
					GameState.set_flag(req.get("any", [req.get("flag", "")])[0])
		"pull_plug":
			if show_it:
				_tube.debug_walk(-4.3, 0.35, 90, -8)
				endings.try_pull_plug()
		"walk_out":
			if show_it: _tube.debug_walk(3.2, 0.9, -90, 2)
		"cemetery":   # the path between the headstones, names cut, at dawn
			if show_it:
				endings._carve_names($Cemetery/Names)
				endings._dawn(0.1)
				$Cemetery/Camera.current = true
				$Cemetery/Camera.position = Vector3(10.5, 1.45, 0.0)
				$Cemetery/Camera.rotation_degrees = Vector3(-6.0, 90.0, 0.0)
		"cem_danny":   # close on Danny's stone (Stone2) and the flowers at its foot
			if show_it:
				$Cemetery/Camera.position = Vector3(7.3, 1.15, 0.35)
				$Cemetery/Camera.rotation_degrees = Vector3(-22.0, 25.0, 0.0)
		"cem_close":
			if show_it:
				$Cemetery/Camera.position = Vector3(4.2, 1.3, 0.0)
				$Cemetery/Camera.rotation_degrees = Vector3(-10.0, 112.0, 0.0)
		"cem_name":
			if show_it:
				$Cemetery/Camera.position = Vector3(-1.2, 1.2, 0.0)
				$Cemetery/Camera.rotation_degrees = Vector3(-20.0, 90.0, 0.0)
		"last_calls":
			if show_it: endings._last_calls()
		"last_words":   # the last broadcast card (pick with "say_<id>")
			if show_it: endings._last_broadcast()
		"next":   # skip ahead one dialogue line
			if show_it and dialogue.visible:
				if dialogue._typing:
					dialogue._finish_typing()
				dialogue._advance()
		"so_reflect":   # Sign Off: his reflection in the window, behind the chair
			if show_it: endings._show_reflection()
		"so_reset":   # Sign Off: midnight, the booth snaps back to night 1
			if show_it: endings._reset_to_night_one()
		"so_loop":   # Sign Off: the trucker's first call again, warped, on its own
			if show_it: endings._trucker_loop()
		"so_vignette":   # Continue after Sign Off: midnight, line 1 ringing, back to the title
			if show_it:
				_apply_night_props(1)
				_apply_decay(1)
				endings.loop_vignette()
		"so_log":   # Sign Off: the logbook racing on to tonight
			if show_it: endings._endless_logbook()
		"tap_glass":
			if show_it: endings._tap_on_glass()
		"ticket":
			if show_it:
				endings.place_ticket()
				endings._dawn(0.1)
		"off_air":   # straight into the ending, as if the plug was pulled
			if show_it:
				endings._last_said = "sleep"
				endings._off_air()
		"sign_off":
			if show_it: endings.sign_off()
		"ring_booth":   # ring the night's first booth-describing caller on line 2 and screen it
			if show_it:
				for cid in director.data.get("calls", {}):
					var c: Dictionary = director.data.calls[cid]
					if c.get("describes_booth", false):
						var data := c.duplicate()
						data["id"] = cid
						phone.hang_up(1)
						phone.ring(1, data)
						phone.screen(1)
						break
		"blinds":
			if show_it: blinds.toggle()
		"requests":   # air the night's request calls, then open the board
			if show_it:
				for cid in director.data.get("calls", {}):
					var rc: Dictionary = director.data.calls[cid]
					if rc.has("request"):
						var data := rc.duplicate()
						data["id"] = cid
						_on_call_aired(data)
				if not requests.is_empty():
					broadcast.play_song(_find(songs, requests[0].song))
				_close_panels()
				requests_panel.open_with(requests)
			else: _close_panels()
		"figure":    # show the man outside as the night's first booth caller places him
			if show_it:
				for cid in director.data.get("calls", {}):
					if director.data.calls[cid].get("describes_booth", false):
						_place_figure(director.data.calls[cid].get("figure", FIGURE_DEFAULT))
						$Outside/Figure.visible = true
						break
		"figure_b":  # ...and the second one (night 4's booth_caller_b)
			if show_it:
				var n := 0
				for cid in director.data.get("calls", {}):
					if director.data.calls[cid].get("describes_booth", false):
						n += 1
						if n == 2:
							_place_figure(director.data.calls[cid].get("figure", FIGURE_DEFAULT))
							$Outside/Figure.visible = true
		"screen_line":   # screen whatever line rings first
			if show_it:
				for i in PhoneSystem.LINE_COUNT:
					if phone.states[i] == PhoneSystem.LineState.RINGING:
						phone.screen(i)
						break
		"hangup_all":
			if show_it:
				for i in PhoneSystem.LINE_COUNT:
					phone.hang_up(i)
		"screen3":
			if show_it: phone.screen(2)
		"request":  # pretend Marge's request aired, then play her song
			if show_it:
				_on_call_aired({"id": "marge_n2", "request": "moonlight_miller_lake"})
				broadcast.play_song(_find(songs, "moonlight_miller_lake"))
		"screen5":  # pick up line 5 (breaks night 2's rule)
			if show_it: phone.screen(4)
		"caller":   # a caller goes on air over the record (fades it down)
			if show_it: phone._set_state(0, PhoneSystem.LineState.ON_AIR)
		"caller_end":
			if show_it: phone._set_state(0, PhoneSystem.LineState.IDLE)
		"pause":
			if show_it: _pause.open()
			else: _pause.close()
		"phone":
			if show_it: phone_panel.open()
			else: phone_panel.close()
		"records":
			if show_it: _open_records()
			else: record_panel.close()
		"queue":   # queue a second record behind the one playing, then open the crate
			if show_it:
				broadcast.queue_song(_find(songs, "coal_town_shuffle"))
				_open_records()
			else: record_panel.close()
		"amb_knock", "amb_footsteps", "amb_phone", "amb_static", "amb_shadow", "amb_flicker":
			if show_it: ambience.trigger(what.trim_prefix("amb_"))
		"advance":   # press Enter on the dialogue box (finish the line, go to the next)
			if show_it and dialogue.is_active():
				dialogue._finish_typing()
				dialogue._advance()
		"skip30":   # what F3 does
			if show_it:
				director.elapsed += 30.0
				director.skipped.emit(30.0)
		"pause_record":
			if show_it: broadcast.toggle_pause()
		"resume_record":
			if show_it: broadcast.toggle_pause()
		"binder":
			if show_it: binder_panel.open_with(director.rules(), director.night, director.data.get("handwritten", []), _binder_ps())
			else: binder_panel.close()
		"thought":
			if show_it: _show_thought("The wire's printing something.")
		"power":
			if show_it: _job.start()
		"fix":
			if show_it: _job.on_interact(&"breaker")
		"sit":
			if show_it: _walk.sit_down()
		"blow":
			if show_it: _tube.start()
		"take":
			if show_it: _tube.on_interact(&"tube_box_833A")
		"install":
			if show_it: _tube.on_interact(&"transmitter")


# ---------- helpers ----------

static func _load_array(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text()) if file else null
	if not parsed is Array:
		push_error("Missing or invalid: %s" % path)
		return []
	return parsed


static func _find(items: Array, id: String) -> Dictionary:
	for item in items:
		if item.get("id", "") == id:
			return item
	return {}


func _unhandled_input(event: InputEvent) -> void:
	# Open panels close themselves on Esc first (UIPanel); otherwise Esc pauses.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_pause.open()


func _dev_log(text: String) -> void:
	if not OS.is_debug_build():
		return
	var path := "res://_captures/log.txt"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(text)
	f.close()
