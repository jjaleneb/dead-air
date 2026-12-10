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
@onready var tapes: TapeDeck = $Tapes
@onready var shop_panel: ShopPanel = $HUD/ShopPanel
@onready var money_label: Label = $HUD/Money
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
			dial_panel, tape_panel, wire_panel]

	camera.hovered_changed.connect(_on_hovered_changed)
	for node in get_tree().get_nodes_in_group("interactable"):
		(node as Interactable).interacted.connect(_on_interacted)
	phone.call_ended.connect(_on_call_ended)
	phone.call_ended.connect(_booth_rule_call_ended)
	blinds.toggled.connect(_on_blinds_toggled)
	_panic = PanicFX.new()
	add_child(_panic)
	_panic.setup($HUD, camera)
	phone.line_changed.connect(_check_forbidden_line)
	phone.call_aired.connect(_on_call_aired)
	broadcast.song_started.connect(_on_song_started)
	director.clock_changed.connect(func(text): clock_label.text = text)
	director.thought.connect(_show_thought)
	director.shift_ended.connect(_on_shift_ended)
	broadcast.now_playing_changed.connect(_on_now_playing_changed)
	broadcast.dead_air_limit_reached.connect(
			func(): _show_thought("Dead air. The binder was pretty clear about that."))
	record_panel.picked.connect(broadcast.play_song)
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
	if not director.start_night(n):
		_show_overlay("That's all the nights so far.\n\nMore shifts coming soon.\n\n(F8 restarts from night 1)")
		return
	broadcast.dead_air_limit = float(director.data.get("dead_air_limit", 15))
	broadcast.apply_ad_settings(director.data.get("ads", {}))
	GameState.earned_tonight = 0
	_apply_night_props(n)
	_apply_logbook_edits(n)
	_apply_decor()
	_update_money()
	var opening := _find(songs, director.data.get("opening_song", ""))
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
	if director.data.get("final", false):
		endings.sign_off()   # the last night: no shop, no next shift
		return
	broadcast.enabled = false
	_close_panels()
	_show_overlay("5:00 AM\n\nNight %d complete." % n, 2.0)
	await get_tree().create_timer(3.0).timeout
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
			_close_panels()
			record_panel.open_with(_available_songs(),
					func(s): return "%s  -  %s   (%d s)" % [s.title, s.artist, int(s.length)],
					not broadcast.caller_on_air())
		&"carts":
			if broadcast.jammed:
				broadcast.fix_jam()   # clicking a jammed machine re-seats the cart
				_show_thought("Got it. Back on.")
				return
			_close_panels()
			var song_on := broadcast.song_playing()
			cart_panel.open_with(ads, _ad_label, not broadcast.caller_on_air() and not song_on,
					"A record's playing. Ads go on after it ends." if song_on
					else "A caller is on air. Wait until they're done.")
		&"binder":
			_close_panels()
			binder_panel.open_with(director.rules(), director.night, director.data.get("handwritten", []))
		&"logbook":
			_close_panels()
			logbook_panel.open_with(GameState.logbook)
		&"board":
			_close_panels()
			broadcast.station_id(director.clock_text())
		&"dial":
			_open(dial_panel)
		&"tape_deck":
			_close_panels()
			tape_panel.open_with(tapes.recordings,
					func(r): return "%s   %s" % [r.time, _speaker_name(r.call.get("speaker", ""))],
					tapes.can_play(),
					"Someone's talking. Wait until they're done.",
					"No calls recorded yet. Put someone on air first.")
		&"wire":
			_open(wire_panel)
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
	var who := _speaker_name(speaker)
	# You only learn who rang if you picked up; a missed call is just "Unknown".
	if outcome == "missed":
		who = "Unknown caller"
	GameState.add_log_entry(director.clock_text(), "%s, %s" % [who, OUTCOME_WORDS.get(outcome, outcome)])
	print("Call ended: ", call_id, " -> ", outcome)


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


func _start_booth_threat(call_id: String) -> void:
	_threat = {"call": call_id, "ended": false}
	_panic.start()
	$Outside/Figure.visible = true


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


func _on_blinds_toggled(closed: bool) -> void:
	if closed and not _threat.is_empty() and _threat["ended"]:
		_end_booth_threat()


func _end_booth_threat() -> void:
	GameState.set_flag("blinds:closed:%s" % _threat.get("call", ""))
	_threat = {}
	_panic.calm()
	$Outside/Figure.visible = false


## With "request_required": true, ignoring the request breaks the rules: playing a
## different record, or none within "request_within" seconds (default 60), costs
## +1 Static and sets "request:<call>:missed" in place of "wrong".
func _on_call_aired(call_data: Dictionary) -> void:
	if not call_data.has("request"):
		return
	var req := {"call": call_data.get("id", ""), "song": call_data["request"],
			"required": call_data.get("request_required", false)}
	_pending_request = req
	if req["required"]:
		await get_tree().create_timer(float(call_data.get("request_within", 60))).timeout
		if _pending_request == req:   # still waiting: they never played anything
			_pending_request = {}
			GameState.set_flag("request:%s:missed" % req["call"])
			GameState.add_static(1, "ignored a request")


func _on_song_started(song: Dictionary) -> void:
	if _pending_request.is_empty():
		return
	var req := _pending_request
	_pending_request = {}
	var right: bool = song.get("id", "") == req["song"]
	if right:
		GameState.set_flag("request:%s:played" % req["call"])
	elif req["required"]:
		GameState.set_flag("request:%s:missed" % req["call"])
		GameState.add_static(1, "played the wrong request")
	else:
		GameState.set_flag("request:%s:wrong" % req["call"])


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


## Songs on the shelf: the extra ones need the second record crate.
func _available_songs() -> Array:
	return songs.filter(func(s): return (not s.has("requires") or GameState.owns(s.requires)) \
			and int(s.get("from_night", 1)) <= GameState.night)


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
	var dead := text.begins_with("DEAD AIR") or text.begins_with("CART JAMMED")
	now_playing_label.modulate = Color(1, 0.3, 0.25) if dead else Color(0.85, 0.82, 0.75)


func _on_hovered_changed(target: Interactable) -> void:
	prompt_label.text = target.prompt if target else ""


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
		camera.lock_angles(float(shot.get("yaw", 0)), float(shot.get("pitch", 0)))
		_capture_open(String(shot.get("open", "")), true)
		if shot.has("walker"):   # [x, z, yaw, pitch]: stand up and look from there
			var w: Array = shot["walker"]
			_tube.debug_walk(w[0], w[1], w[2], w[3])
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
				GameState.flags.keys().filter(func(k): return k.begins_with("broke") or k.begins_with("request") or k.begins_with("blinds"))] + " panic=%.2f" % _panic.amount)
		print("Captured ", path, "  content=", broadcast.content, " music_db=", snappedf(broadcast.music.volume_db, 0.1),
				" paused=", broadcast.music.stream_paused, " pos=", snappedf(broadcast.music.get_playback_position(), 0.1), " static=", GameState.static_level,
				" flags=", GameState.flags.keys().filter(func(k): return k.begins_with("broke") or k.begins_with("request")))
		_capture_open(String(shot.get("open", "")), false)
	get_tree().quit()


## Lets a capture shot show a menu or panel ("open": "pause", "phone", ...).
func _capture_open(what: String, show_it: bool) -> void:
	match what:
		"carts":
			if show_it: _on_interacted(&"carts")
			else: _close_panels()
		"wire":
			if show_it: _open(wire_panel)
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
		"cemetery":   # look at the memorial with the names carved, at dawn
			if show_it:
				endings._carve_names($Cemetery/Names)
				endings._dawn(0.1)
				$Cemetery/Camera.current = true
		"cem_close":
			if show_it:
				$Cemetery/Camera.position = Vector3(2.3, 1.8, 0.0)
				$Cemetery/Camera.rotation_degrees.x = -6.0
		"cem_name":
			if show_it:
				$Cemetery/Camera.position = Vector3(1.15, 1.0, 0.0)
				$Cemetery/Camera.rotation_degrees.x = -8.0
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
			if show_it: record_panel.open_with(songs, func(s): return "%s  -  %s" % [s.get("title", ""), s.get("artist", "")])
			else: record_panel.close()
		"binder":
			if show_it: binder_panel.open_with(director.rules(), director.night, director.data.get("handwritten", []))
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
