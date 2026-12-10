class_name BreakerJob
extends Node
## Special job: the power goes out and the main breaker is on the utility pole out
## in the lot. Fixing it means getting out of the chair and breaking the station's
## first rule (don't leave the booth), while the dead-air meter keeps filling on
## its battery.
##
##   power cut (night event "power_cut", or F9 in debug builds)
##     -> booth goes dark, phones die, the record stops
##   click the booth door -> stand up and walk (WASD + mouse, flashlight)
##   step outside        -> +1 Static ("left the booth", counted by WalkMode)
##   pull the breaker    -> power back on
##   click the chair     -> sit back down
##
## Created by booth.gd, which passes clicks on "booth_door" and "breaker" here.

const DOOR_OPEN_DEG := -95.0      # swings into the booth (outward would hit the brick)
const LEVER_ON_DEG := 0.0
const LEVER_OFF_DEG := 120.0
## Things that stay lit when the station loses power: they're on their own supply.
const KEEP_LIT := ["DeadAirMeter", "Tower", "TowerBeacon", "Hills", "Sun"]

var booth: Node3D
var walk: WalkMode
var power_out := false

var _dark_lights: Array[Light3D] = []
var _dark_surfaces: Array = []      # [MeshInstance3D, surface index, previous override]
var _door_open := false
var _door: Node3D
var _lever: Node3D
var _sfx: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _outside := false


func _ready() -> void:
	_door = booth.get_node("BoothDoor")
	_lever = booth.get_node("Outside/LeverPivot")
	_set_lever(LEVER_ON_DEG)
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = &"SFX"
	add_child(_sfx)
	_wind = AudioStreamPlayer.new()
	_wind.bus = &"SFX"
	_wind.stream = load("res://audio/sfx/wind_loop.wav")
	_wind.volume_db = -10.0
	_wind.finished.connect(func(): if _outside: _wind.play())
	add_child(_wind)
	walk.sat_down.connect(_on_sat_down)


# ---------- power ----------

func start() -> void:
	if power_out:
		return
	power_out = true
	_play("res://audio/sfx/power_down.wav")
	booth.broadcast.cut_power()
	booth.phone.powered = false
	booth.phone.drop_waiting_calls()
	booth.close_all_panels()
	_set_lever(LEVER_OFF_DEG)
	_lights(false)
	booth.show_thought("Power's gone. The main breaker's out on the pole in the lot.")


func _restore() -> void:
	power_out = false
	_play("res://audio/sfx/breaker_lever.wav")
	_tween_lever(LEVER_ON_DEG)
	booth.phone.powered = true
	_lights(true)
	booth.show_thought("Lights. Now get back in there and put something on the air.")


## Switches every light and glowing surface the station powers.
func _lights(on: bool) -> void:
	if not on:
		_dark_lights.clear()
		for l in booth.find_children("*", "Light3D", true, false):
			var light := l as Light3D
			if light is DirectionalLight3D or not light.visible or _keeps_power(light):
				continue
			light.visible = false
			_dark_lights.append(light)
		_dark_surfaces.clear()
		for m in booth.find_children("*", "MeshInstance3D", true, false):
			var mesh := m as MeshInstance3D
			if not mesh.mesh or _keeps_power(mesh):
				continue
			for s in mesh.mesh.get_surface_count():
				var mat := mesh.get_active_material(s) as BaseMaterial3D
				if mat and mat.emission_enabled:
					var dark := mat.duplicate() as BaseMaterial3D
					dark.emission_enabled = false
					dark.albedo_color = mat.albedo_color.darkened(0.6)
					_dark_surfaces.append([mesh, s, mesh.get_surface_override_material(s)])
					mesh.set_surface_override_material(s, dark)
	else:
		for light in _dark_lights:
			if is_instance_valid(light):
				light.visible = true
		for entry in _dark_surfaces:
			if is_instance_valid(entry[0]):
				(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], entry[2])
		_dark_lights.clear()
		_dark_surfaces.clear()


func _keeps_power(node: Node) -> bool:
	if walk.walker and walk.walker.is_ancestor_of(node):
		return true   # the flashlight runs on batteries
	var path := str(booth.get_path_to(node))
	for name in KEEP_LIT:
		if path.begins_with(name) or ("/" + name) in path:
			return true
	return false


# ---------- clicks from booth.gd ----------

func on_interact(id: StringName) -> void:
	match id:
		&"booth_door":
			if walk.walking:
				_swing_door(not _door_open)
			elif power_out:
				walk.stand_up(Vector3(0.25, 0.0, 1.0), -90.0)   # facing the door
				_swing_door(true)
			else:
				booth.show_thought("I don't need to leave right now.")
		&"breaker":
			if power_out:
				_restore()
			else:
				booth.show_thought("It's on. Leave it alone.")


func _on_sat_down() -> void:
	_outside = false
	_wind.stop()
	if _door_open:
		_swing_door(false)
	if power_out:
		booth.show_thought("Still dark. The breaker's not going to flip itself.")


func _process(_delta: float) -> void:
	if not walk.walking:
		return
	var out := walk.walker.global_position.x > 2.45
	if out and not _outside:
		_outside = true
		_wind.play()
		if power_out:
			booth.show_thought("Don't think about the rule. Just get to the pole.")
	elif not out and _outside:
		_outside = false
		_wind.stop()


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F9:
		start()


# ---------- door and lever ----------

func _swing_door(open: bool) -> void:
	_door_open = open
	_play("res://audio/sfx/door_open.wav" if open else "res://audio/sfx/door_close.wav")
	var t := create_tween()
	t.tween_property(_door, "rotation:y", deg_to_rad(DOOR_OPEN_DEG if open else 0.0), 1.1 if open else 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_lever(deg: float) -> void:
	_lever.rotation = Vector3(deg_to_rad(deg), -PI / 2.0, 0.0)


func _tween_lever(deg: float) -> void:
	var t := create_tween()
	t.tween_property(_lever, "rotation:x", deg_to_rad(deg), 0.18).set_trans(Tween.TRANS_BACK)


func _play(path: String) -> void:
	_sfx.stream = load(path)
	_sfx.play()
