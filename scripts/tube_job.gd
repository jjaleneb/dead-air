class_name TubeJob
extends Node
## Special job: a tube in the transmitter blows. The signal fades into static over
## FADE_SECONDS while listeners drift off; once it's gone the station is off the air
## and the dead-air meter counts. The spares are on the shelf in the transmitter
## room behind the left door, and only one box holds the tube the socket needs.
##
##   tube blows (night event "tube_blown", or F10 in debug builds)
##   click the left door  -> stand up, walk into the transmitter room
##   read the socket label (V2 833A), take the right box from the shelf
##   click the transmitter -> seat the new tube, signal comes back
##   click the chair      -> sit back down (+1 Static if you left the booth)
##
## Created by booth.gd, which passes clicks on "back_door", "transmitter" and
## "tube_box_*" here.

const FADE_SECONDS := 75.0
const NEEDED := "833A"
const DOOR_OPEN_DEG := 95.0       # swings into the booth

var booth: Node3D
var walk: WalkMode
var blown := false
var holding := ""                 # tube type in hand, "" if none

var _door: Node3D
var _door_open := false
var _tx_model: Node3D
var _tube_glow: OmniLight3D
var _bulb: OmniLight3D
var _bulb_base := 0.9
var _flicker := 0.0
var _held: Node3D
var _sfx: AudioStreamPlayer
var _v2_lit: Material
var _v2_dead: Material


func _ready() -> void:
	_door = booth.get_node("BackDoor")
	_tx_model = booth.get_node("Back/Transmitter/Model")
	_tube_glow = booth.get_node("Back/TubeGlow")
	_bulb = booth.get_node("Back/BackBulb")
	_bulb_base = _bulb.light_energy
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = &"SFX"
	add_child(_sfx)
	var glow := _glow(Color(1.0, 0.55, 0.22), 2.2)
	_v2_lit = glow
	_v2_dead = StandardMaterial3D.new()
	(_v2_dead as StandardMaterial3D).albedo_color = Color(0.12, 0.1, 0.09)
	(_v2_dead as StandardMaterial3D).roughness = 0.2
	booth._override_surfaces(_tx_model, "DA_tube_glow", glow)
	booth._override_surfaces(_tx_model, "DA_tube_v2", _v2_lit)
	booth._override_surfaces(_tx_model, "DA_tx_meter", _glow(Color(1.0, 0.75, 0.45), 0.9))
	booth._override_surfaces(_tx_model, "DA_pilot_green", _glow(Color(0.2, 1.0, 0.3), 2.5))
	booth._override_surfaces(_tx_model, "DA_pilot_red", _glow(Color(0.25, 0.04, 0.03), 0.0))
	walk.sat_down.connect(_on_sat_down)


static func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = energy > 0.0
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


# ---------- the tube goes ----------

func start() -> void:
	if blown:
		return
	blown = true
	_play("res://audio/sfx/tube_pop.wav")
	booth._override_surfaces(_tx_model, "DA_tube_v2", _v2_dead)
	booth._override_surfaces(_tx_model, "DA_pilot_green", _glow(Color(0.05, 0.2, 0.06), 0.0))
	booth._override_surfaces(_tx_model, "DA_pilot_red", _glow(Color(1.0, 0.1, 0.06), 3.0))
	_tube_glow.light_energy = 0.25
	booth.broadcast.start_fade(FADE_SECONDS)
	booth.show_thought("That pop came from the transmitter room. The signal's going.")


func _install() -> void:
	blown = false
	holding = ""
	_drop_held()
	_play("res://audio/sfx/tube_seat.wav")
	booth._override_surfaces(_tx_model, "DA_tube_v2", _v2_lit)
	booth._override_surfaces(_tx_model, "DA_pilot_green", _glow(Color(0.2, 1.0, 0.3), 2.5))
	booth._override_surfaces(_tx_model, "DA_pilot_red", _glow(Color(0.25, 0.04, 0.03), 0.0))
	_tube_glow.light_energy = 0.5
	booth.broadcast.restore_signal()
	booth.show_thought("It's warming up... there. Full power. Back to the chair.")


# ---------- clicks from booth.gd ----------

func on_interact(id: StringName) -> void:
	var s := String(id)
	if s == "back_door":
		if walk.walking:
			_swing_door(not _door_open)
		elif blown or booth.director.data.get("final", false):
			walk.stand_up(Vector3(-0.3, 0.0, 1.0), 90.0)    # facing the left door
			_swing_door(true)
		else:
			booth.show_thought("I don't need to go in here right now.")
	elif s == "transmitter":
		if not blown and booth.director.data.get("final", false):
			booth.endings.try_pull_plug()   # the last night: let it go quiet
		elif not blown:
			booth.show_thought("Humming along. Don't touch anything.")
		elif holding == NEEDED:
			_install()
		elif holding != "":
			booth.show_thought("That won't fit. The V2 socket takes an %s." % NEEDED)
		else:
			booth.show_thought("V2's gone black. The label says %s. Spares are on the shelf." % NEEDED)
	elif s.begins_with("tube_box_"):
		var kind := s.trim_prefix("tube_box_")
		if not blown:
			booth.show_thought("Spare tubes. Hopefully I never need them.")
		elif kind == "833A_bad":
			booth.show_thought("'Bad, do not use.' Somebody put it back anyway.")
		else:
			holding = kind
			_hold_tube()
			_play("res://audio/sfx/tube_seat.wav", -14.0)
			booth.show_thought("Got %s %s. Careful, it's heavy glass." % ["an" if kind[0] in "8aeiou" else "a", kind])


func _on_sat_down() -> void:
	_drop_held()
	if _door_open:
		_swing_door(false)
	if blown:
		booth.show_thought("The signal's still fading. I have to fix that tube.")


# ---------- holding the tube ----------

func _hold_tube() -> void:
	_drop_held()
	_held = (load("res://art/models/tube.glb") as PackedScene).instantiate()
	walk.walker.camera.add_child(_held)
	_held.position = Vector3(0.26, -0.34, -0.7)
	_held.rotation_degrees = Vector3(8, 20, -10)
	_held.scale = Vector3.ONE * 0.55
	# Keep the flashlight from blowing it out: it sits right in the beam.
	for m in _held.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(m as MeshInstance3D).layers = 2


func _drop_held() -> void:
	if _held and is_instance_valid(_held):
		_held.queue_free()
	_held = null


# ---------- door, bulb, sound ----------

func _swing_door(open: bool) -> void:
	_door_open = open
	_play("res://audio/sfx/door_open.wav" if open else "res://audio/sfx/door_close.wav")
	var t := create_tween()
	t.tween_property(_door, "rotation:y", deg_to_rad(DOOR_OPEN_DEG if open else 0.0), 1.1 if open else 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	# The bare bulb in the transmitter room never quite settles.
	_flicker -= delta
	if _flicker <= 0.0:
		_flicker = randf_range(0.05, 0.6)
		_bulb.light_energy = _bulb_base * (randf_range(0.2, 0.6) if randf() < 0.12 else randf_range(0.85, 1.0))


func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F10:
		start()


func _play(path: String, db: float = 0.0) -> void:
	_sfx.stream = load(path)
	_sfx.volume_db = db
	_sfx.play()


## Dev screenshots: stand somewhere and look (degrees).
func debug_walk(x: float, z: float, yaw: float, pitch: float) -> void:
	if not walk.walking:
		walk.stand_up(Vector3(x, 0.0, z), yaw)
	walk.walker.global_position = Vector3(x, 0.0, z)
	walk.walker.look(yaw, pitch)
