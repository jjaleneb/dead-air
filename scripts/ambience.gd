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
const STEPS := ["res://audio/sfx/step_gravel_1.wav", "res://audio/sfx/step_gravel_2.wav",
		"res://audio/sfx/step_gravel_3.wav", "res://audio/sfx/step_gravel_4.wav"]
const KNOCK_THOUGHTS := ["...?", "Hello?", "Who's there?", "That came from the door.", "...Don't open it."]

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
	match what:
		"footsteps": _footsteps()
		"knock": _knock()
		"phone": _distant_phone()
		"static": _static_burst()
		"shadow": _shadow_pass()
		"flicker": flicker(1.2)


func _footsteps() -> void:
	# Someone crossing the gravel just outside the window, left to right or back.
	var dir := 1.0 if randf() < 0.5 else -1.0
	var count := randi_range(4, 7 + night)
	var start := Vector3(-2.6 * dir, 0.2, -3.6)
	for i in count:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.stream = load(STEPS[randi() % STEPS.size()])
		p.pitch_scale = randf_range(0.82, 0.95)
		p.unit_size = 2.0
		p.volume_db = -4.0 + night
		p.position = start + Vector3(dir * i * 0.65, 0, randf_range(-0.2, 0.2))
		booth.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)
		await get_tree().create_timer(randf_range(0.55, 0.75)).timeout
	if night >= 3 and randf() < 0.4:
		booth.show_thought(["...Footsteps?", "Someone's out on the gravel.", "...?"][randi() % 3])


func _knock() -> void:
	_player3d.stream = load("res://audio/sfx/knock.wav")
	_player3d.position = Vector3(2.3, 1.3, 0.6)   # just outside the booth door
	_player3d.volume_db = -6.0 + night * 1.5
	_player3d.play()
	await get_tree().create_timer(3.6).timeout
	booth.show_thought(KNOCK_THOUGHTS[mini(night - 1 + randi() % 2, KNOCK_THOUGHTS.size() - 1)])


func _distant_phone() -> void:
	_player3d.stream = load("res://audio/sfx/phone_distant.wav")
	_player3d.position = Vector3(-7.0, 1.4, 4.0)   # somewhere else in the building
	_player3d.volume_db = -10.0 + night
	_player3d.play()
	if night >= 2 and randf() < 0.5:
		await get_tree().create_timer(6.5).timeout
		booth.show_thought(["There's no other phone in this building.", "...Who'd be in the offices at this hour?", "...?"][randi() % 3])


func _static_burst() -> void:
	_sfx.stream = load("res://audio/sfx/am_static.wav")
	_sfx.volume_db = -8.0 + night
	_sfx.play(randf() * 1.0)
	flicker(0.4)
	await get_tree().create_timer(randf_range(0.5, 1.3)).timeout
	_sfx.stop()


func _shadow_pass() -> void:
	var dir := 1.0 if randf() < 0.5 else -1.0
	_shadow.position = Vector3(-2.2 * dir, 0.95, -2.7)
	_shadow.visible = true
	_player3d.stream = load("res://audio/sfx/shadow_brush.wav")
	_player3d.position = Vector3(0, 1.4, -2.3)
	_player3d.volume_db = -8.0 + night
	_player3d.play()
	var t := create_tween()
	t.tween_property(_shadow, "position:x", 2.2 * dir, randf_range(1.2, 2.0))
	t.tween_callback(func(): _shadow.visible = false)
	if night >= 3:
		await t.finished
		booth.show_thought(["Something just went past the window.", "...?", "Was that him?"][randi() % 3])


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
