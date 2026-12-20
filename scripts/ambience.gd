class_name Ambience
extends Node
## The booth getting stranger as the week goes on. Two things run here:
##
## * Random ambient events, scheduled per night with a rising rate: footsteps on
##   the gravel outside, a knock on the booth door, a phone ringing somewhere
##   else in the building, a static burst, a shadow passing the blinds. Line 4
##   (the Static) also brings whispering with it when it goes on air.
## * The lights flickering, more often each night.
##
## A night file can override the defaults with an "ambience" block:
##   "ambience": { "every": [40, 80], "flicker_every": [15, 40],
##                 "events": ["footsteps", "knock", "phone", "static", "shadow"],
##                 "whisper_chance": 0.8 }

const DEFAULTS := {
	1: {"every": [150, 240], "flicker_every": [140, 260], "events": ["footsteps", "phone"], "whisper_chance": 0.0},
	2: {"every": [100, 170], "flicker_every": [80, 160], "events": ["footsteps", "phone", "static"], "whisper_chance": 0.25},
	3: {"every": [60, 110], "flicker_every": [40, 90], "events": ["footsteps", "phone", "static", "knock", "shadow"], "whisper_chance": 0.6},
	4: {"every": [35, 70], "flicker_every": [18, 45], "events": ["footsteps", "knock", "static", "shadow", "phone", "footsteps"], "whisper_chance": 0.9},
	5: {"every": [22, 50], "flicker_every": [8, 25], "events": ["footsteps", "knock", "static", "shadow", "shadow", "knock"], "whisper_chance": 1.0},
}
## Each knock tonight is worse than the last: the reaction, and the fear (a panic step).
const KNOCK_THOUGHTS := ["...?", "Hello? ...Who's there?", "That's the door. Someone's at the door.", "Don't open it. Don't open it.", ""]
var _knocks := 0
var _knock_token := 0

## Footsteps outside and the phone ringing in the empty offices: every time it happens
## tonight, Jamie's thought about it is a step worse (later nights start further along).
## No panic effect for these: only the knock and the man in the lot do that.
const FOOTSTEP_THOUGHTS := [
	"...Someone out there this late?",
	"Someone's out on the gravel again.",
	"Someone's walking right past the window.",
	"Those steps again. They stop right outside.",
	"He's walking the lot. Back and forth.",
	"...Stop. Please just stop.",
]
const PHONE_THOUGHTS := [
	"A phone, somewhere in the offices. Someone's working late?",
	"That phone again. Nobody's answering it.",
	"There's nobody in the offices. I checked.",
	"There's no other phone in this building.",
	"It's ringing for me. I'm not going back there.",
	"Stop ringing. Stop ringing.",
]


## The thought for the `count`th time something happened tonight, worse each time.
func _escalate(lines: Array, count: int) -> String:
	return lines[clampi(count - 1 + int((night - 1) / 2.0), 0, lines.size() - 1)]

var booth: Node3D
var night := 1
var cfg: Dictionary = {}
var enabled := true

var _next_event := 0.0
var _next_flicker := 0.0
var _player3d: AudioStreamPlayer3D
var _sfx: AudioStreamPlayer
var _whisper: AudioStreamPlayer
var _shadow: Sprite3D

# him, for the walk past the window: the same model as at the glass, hand trailing on it

var _walker: Node3D
var _flicker_lights: Array[Light3D] = []


func setup(n: int, night_data: Dictionary) -> void:
	night = clampi(n, 1, 5)
	cfg = DEFAULTS[night].duplicate()
	cfg.merge(night_data.get("ambience", {}), true)
	_player3d = AudioStreamPlayer3D.new()
	_player3d.bus = &"SFX"
	_player3d.unit_size = 3.0
	booth.add_child(_player3d)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = &"SFX"
	add_child(_sfx)
	_whisper = AudioStreamPlayer.new()
	_whisper.bus = &"Phone"
	_whisper.stream = load("res://audio/sfx/whisper_loop.wav")
	_whisper.finished.connect(func(): if _whisper.has_meta("on"): _whisper.play())
	add_child(_whisper)
	# A shadow that slides past the window, outside, behind the blinds.
	_shadow = Sprite3D.new()
	_shadow.texture = load("res://art/textures/figure.png")
	_shadow.pixel_size = 0.0026
	_shadow.modulate = Color(0, 0, 0, 0.9)
	_shadow.shaded = false
	_shadow.visible = false
	booth.add_child(_shadow)
	_walker = (load("res://art/models/man_glass.glb") as PackedScene).instantiate()
	_walker.visible = false
	booth.get_node("Outside").add_child(_walker)
	for path in ["DeskLamp", "LampBulbGlow", "RoomFill", "ShelfGlow", "Outside/StreetLamp"]:
		var l := booth.get_node_or_null(path) as Light3D
		if l:
			l.set_meta("base_energy", l.light_energy)
			_flicker_lights.append(l)
	_next_event = _rand(cfg.every)
	_next_flicker = _rand(cfg.flicker_every)
	booth.phone.line_changed.connect(_on_line_changed)


func _rand(r: Array) -> float:
	return randf_range(float(r[0]), float(r[1]))


func _process(delta: float) -> void:
	if not enabled or not booth.broadcast.enabled:
		return
	_next_event -= delta
	if _next_event <= 0.0:
		_next_event = _rand(cfg.every)
		var events: Array = cfg.events
		if not events.is_empty():
			trigger(events[randi() % events.size()])
	_next_flicker -= delta
	if _next_flicker <= 0.0:
		_next_flicker = _rand(cfg.flicker_every)
		flicker(randf_range(0.25, 0.4 + night * 0.25))


## Runs one event by name (also used by the dev captures).
func trigger(what: String) -> void:
	if booth._job.power_out and what in ["static", "shadow"]:
		return
	# Nothing knocks on (or walks past) the booth while Jamie is out of the chair:
	# he'd be standing right there, or the door is open.
	if booth._walk.walking and what in ["knock", "footsteps", "shadow"]:
		return
	# he's already at the glass: he can't also be walking past it

	if not booth._threat.is_empty() and what in ["footsteps", "shadow"]:
		return
	match what:
		"footsteps": _footsteps()
		"knock": _knock()
		"phone": _distant_phone()
		"static": _static_burst()
		"shadow": _shadow_pass()
		"flicker": flicker(1.2)


func _footsteps() -> void:
	# Someone crossing the gravel just outside the window, left to right or back
	# (a real recording of steps, carried along the front of the booth).
	var dir := 1.0 if randf() < 0.5 else -1.0
	walk_sound(-3.0 * dir, 3.0 * dir, -3.6, 6.5)
	_heard["footsteps"] = _heard.get("footsteps", 0) + 1
	var count: int = _heard["footsteps"]
	await get_tree().create_timer(3.5).timeout
	booth.show_reaction(_escalate(FOOTSTEP_THOUGHTS, count))


## Gravel steps outside, carried from x `from` to x `to` along the front of the booth.
func walk_sound(from: float, to: float, z: float, seconds: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = &"SFX"
	p.stream = load("res://audio/sfx/footsteps_outside.wav")
	p.pitch_scale = randf_range(0.9, 1.0)
	p.unit_size = 4.0
	p.volume_db = 2.0 + night
	p.position = Vector3(from, 0.3, z)
	booth.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	create_tween().tween_property(p, "position:x", to, seconds / p.pitch_scale)
	return p


## He walks up to his spot at the window: steps first, then he's there.
func arrive(x: float, z: float) -> void:
	var side := -1.0 if x > 0.0 else 1.0
	walk_sound(x + 3.5 * side, x, z - 0.8, 3.0)
	await get_tree().create_timer(2.4).timeout


## He walks off again.
func leave(x: float, z: float) -> void:
	var side := 1.0 if x > 0.0 else -1.0
	walk_sound(x, x + 4.0 * side, z - 0.8, 4.0)


## How many times each sound has happened tonight: the first always gets a thought.
var _heard := {}


func _knock() -> void:
	_knocks += 1
	_player3d.stream = load("res://audio/sfx/knock.wav")
	_player3d.position = Vector3(2.3, 1.3, 0.6)   # just outside the booth door
	_player3d.volume_db = -6.0 + night * 1.5 + mini(_knocks, 4)
	_player3d.play()
	# Fear builds with every knock (unless the man in the lot is already driving it).
	_knock_token += 1
	var token := _knock_token
	if booth._threat.is_empty():
		booth._panic.set_level(clampf(0.12 * _knocks, 0.12, 0.55), 0.25)
	await get_tree().create_timer(4.3).timeout
	var text: String = KNOCK_THOUGHTS[mini(_knocks - 1, KNOCK_THOUGHTS.size() - 1)]
	if not text.is_empty():
		booth.show_reaction(text)
	await get_tree().create_timer(5.0).timeout
	if token == _knock_token and booth._threat.is_empty():
		booth._panic.calm()


func _distant_phone() -> void:
	_player3d.stream = load("res://audio/sfx/phone_distant.wav")
	_player3d.position = Vector3(-7.0, 1.4, 4.0)   # somewhere else in the building
	_player3d.volume_db = -10.0 + night
	_player3d.play()
	_heard["phone"] = _heard.get("phone", 0) + 1
	var count: int = _heard["phone"]
	await get_tree().create_timer(5.5).timeout
	booth.show_reaction(_escalate(PHONE_THOUGHTS, count))


func _static_burst() -> void:
	_sfx.stream = load("res://audio/sfx/static_burst.wav")
	_sfx.volume_db = -8.0 + night
	_sfx.play(randf() * 2.0)
	flicker(0.4)
	await get_tree().create_timer(randf_range(0.5, 1.3)).timeout
	_sfx.stop()


func _shadow_pass() -> void:
	# Blinds shut: you only hear something brush along the slats, and they bow in.
	if booth.blinds.closed:
		_player3d.stream = load("res://audio/sfx/blinds_peek.wav")
		_player3d.position = Vector3(0, 1.4, -2.3)
		_player3d.volume_db = -10.0 + night
		_player3d.play()
		if night >= 3:
			await get_tree().create_timer(2.0).timeout
			booth.show_reaction(["Something's pressing on the blinds.", "...?", "Is someone out there?"][randi() % 3])
		return

	# blinds open: it's him, sliding past the glass with his hand dragging on it,
	# his steps on the gravel and the squeak of his palm going with him

	var dir := 1.0 if randf() < 0.5 else -1.0
	var secs := randf_range(2.2, 3.0)
	_walker.position = Vector3(-2.6 * dir, 0.0, -2.65)
	_walker.visible = true
	walk_sound(-2.6 * dir, 2.6 * dir, -3.0, secs * 1.4)
	var brush := AudioStreamPlayer3D.new()
	brush.bus = &"SFX"
	brush.stream = load("res://audio/sfx/shadow_brush.wav")
	brush.unit_size = 3.0
	brush.volume_db = 0.0 + night
	brush.position = Vector3(-2.0 * dir, 1.3, -2.3)
	booth.add_child(brush)
	brush.play()
	brush.finished.connect(brush.queue_free)
	create_tween().tween_property(brush, "position:x", 2.0 * dir, secs)
	var t := create_tween()
	t.tween_property(_walker, "position:x", 2.6 * dir, secs)
	t.tween_callback(func(): _walker.visible = false)
	if night >= 3:
		await t.finished
		if not booth.blinds.closed:
			booth.show_reaction(["Something just went past the window.", "...?", "Was that him?"][randi() % 3])


## The booth's lights stutter for `seconds`.
func flicker(seconds: float) -> void:
	if booth._job.power_out:
		return
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		var dim := randf_range(0.05, 0.6)
		for l in _flicker_lights:
			if is_instance_valid(l):
				l.light_energy = l.get_meta("base_energy") * (dim if randf() < 0.8 else 1.0)
		await get_tree().create_timer(randf_range(0.03, 0.12)).timeout
		for l in _flicker_lights:
			if is_instance_valid(l):
				l.light_energy = l.get_meta("base_energy")
		await get_tree().create_timer(randf_range(0.02, 0.15)).timeout
	for l in _flicker_lights:
		if is_instance_valid(l):
			l.light_energy = l.get_meta("base_energy")


## Line 4 brings the whole town with it: whispering under the static while it's on air.
func _on_line_changed(line: int, state: PhoneSystem.LineState) -> void:
	if line != 3:
		return
	if state == PhoneSystem.LineState.ON_AIR or state == PhoneSystem.LineState.SCREENING:
		if randf() < float(cfg.get("whisper_chance", 0.0)) and not _whisper.has_meta("on"):
			_whisper.set_meta("on", true)
			_whisper.volume_db = -14.0 + night * 2.0
			_whisper.pitch_scale = randf_range(0.9, 1.05)
			_whisper.play()
	elif _whisper.has_meta("on"):
		_whisper.remove_meta("on")
		_whisper.stop()
