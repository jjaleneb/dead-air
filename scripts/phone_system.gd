class_name PhoneSystem
extends Node
## Owns the five phone lines: which call is on each, what state it's in,
## the ringing sound, and the light in each key of the call director on the desk.
## Line 5 is on the panel from night 1, but it stays dark and silent until night 2.

enum LineState { IDLE, RINGING, SCREENING, HOLD, ON_AIR }

signal line_changed(line: int, state: LineState)
## outcome is "aired", "hung_up" or "missed". speaker is the caller's id, e.g. "marge".
signal call_ended(call_id: String, outcome: String, speaker: String)
## Fired after an on-air conversation finishes, with the whole call (the tape deck records it).
signal call_aired(call_data: Dictionary)

const LINE_COUNT := 5
## Line 5 (index 4) cannot ring before this night.
const LINE_5_FIRST_NIGHT := 2
## Seconds a call rings before the caller gives up.
const RING_TIMEOUT := 20.0

@export var dialogue: DialogueBox
@export var ringer: AudioStreamPlayer3D
@export var handset: AudioStreamPlayer
## The call director model. Its five keys use materials named DA_line1..DA_line5
## (set in Blender), so the lights replace exactly those surfaces.
@export var panel_model: Node3D

var states: Array[LineState] = []
var calls: Array = []          # Dictionary or null per line
var _ring_time: Array[float] = []
var _lights: Array[StandardMaterial3D] = []
var _blink: float = 0.0


func _init() -> void:
	# Runs the moment this node is created, before ANY node's _ready().
	# Other nodes (like PhonePanel) read `states` in their own _ready(),
	# and some of those run before ours, so the data has to exist already.
	for i in LINE_COUNT:
		states.append(LineState.IDLE)
		calls.append(null)
		_ring_time.append(0.0)


func _ready() -> void:
	# Exported node references (button_meshes, ringer) are only filled in
	# after _init(), so the lights are set up here instead.
	for i in LINE_COUNT:
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.roughness = 0.35
		_lights.append(mat)
	if panel_model:
		_attach_lights(panel_model)
	ringer.finished.connect(_on_ring_finished)
	_update_lights()


## False during a power cut: nothing can ring.
var powered := true


# ---------- actions ----------

func ring(line: int, call_data: Dictionary) -> bool:
	if not powered:
		return false   # dead lines during a power cut; the director tries again later
	if states[line] != LineState.IDLE:
		return false
	if line == 4 and GameState.night < LINE_5_FIRST_NIGHT:
		push_warning("Line 5 can't ring before night %d." % LINE_5_FIRST_NIGHT)
		return false
	calls[line] = call_data
	_ring_time[line] = 0.0
	_set_state(line, LineState.RINGING)
	if not ringer.playing:
		ringer.play()
	return true


func screen(line: int) -> void:
	if states[line] not in [LineState.RINGING, LineState.HOLD]:
		return
	if dialogue.is_active():
		return  # one conversation at a time, or the text box would be overwritten
	_set_state(line, LineState.SCREENING)
	handset.play()
	await dialogue.play(calls[line].get("screen", []), true)
	if states[line] == LineState.SCREENING:
		_set_state(line, LineState.HOLD)


func put_on_air(line: int) -> void:
	if states[line] not in [LineState.RINGING, LineState.HOLD, LineState.SCREENING]:
		return
	if LineState.ON_AIR in states:
		return  # one caller on air at a time
	if dialogue.is_active():
		return
	_set_state(line, LineState.ON_AIR)
	await dialogue.play(calls[line].get("on_air", []), true)
	call_aired.emit(calls[line])
	_end_call(line, "aired")


func hold(line: int) -> void:
	if states[line] in [LineState.RINGING, LineState.SCREENING]:
		_set_state(line, LineState.HOLD)


func hang_up(line: int) -> void:
	if states[line] in [LineState.IDLE, LineState.ON_AIR]:
		return
	handset.play()
	_end_call(line, "hung_up")


## Ends every call still ringing or on hold as "missed" (used at 5 AM).
func drop_waiting_calls() -> void:
	for i in LINE_COUNT:
		if states[i] in [LineState.RINGING, LineState.HOLD]:
			_end_call(i, "missed")


## Takes a call off a line that's still ringing or on hold without ending it: no
## "missed", no penalty. Returns the call so it can ring again later.
func withdraw(line: int):
	if states[line] not in [LineState.RINGING, LineState.HOLD]:
		return null
	var c = calls[line]
	calls[line] = null
	_set_state(line, LineState.IDLE)
	return c


func is_busy() -> bool:
	return dialogue.is_active()


# ---------- internals ----------

func _end_call(line: int, outcome: String) -> void:
	var call_id: String = calls[line].get("id", "") if calls[line] else ""
	var speaker: String = calls[line].get("speaker", "caller") if calls[line] else ""
	calls[line] = null
	_set_state(line, LineState.IDLE)
	call_ended.emit(call_id, outcome, speaker)


func _set_state(line: int, state: LineState) -> void:
	states[line] = state
	if LineState.RINGING not in states:
		ringer.stop()
	_update_lights()
	line_changed.emit(line, state)


func _on_ring_finished() -> void:
	# The ring sample is one ring cycle; replay it while anything is still ringing.
	if LineState.RINGING in states:
		ringer.play()


func _process(delta: float) -> void:
	_blink += delta
	for i in LINE_COUNT:
		if states[i] == LineState.RINGING:
			_ring_time[i] += delta
			if _ring_time[i] >= RING_TIMEOUT:
				_end_call(i, "missed")
	_update_lights()


## Finds every mesh surface in the panel model whose material is DA_lineN and gives
## it line N's light material. Surface overrides leave the rest of the model alone.
func _attach_lights(root: Node) -> void:
	for child in root.get_children():
		_attach_lights(child)
	var mesh_node := root as MeshInstance3D
	if mesh_node == null or mesh_node.mesh == null:
		return
	for s in mesh_node.mesh.get_surface_count():
		var mat := mesh_node.mesh.surface_get_material(s)
		if mat and mat.resource_name.begins_with("DA_line"):
			var index := int(mat.resource_name.substr(7)) - 1
			if index >= 0 and index < _lights.size():
				mesh_node.set_surface_override_material(s, _lights[index])


func _update_lights() -> void:
	var fast_on := fmod(_blink, 0.5) < 0.25
	var slow_on := fmod(_blink, 1.6) < 0.8
	for i in _lights.size():
		# Unlit: the yellowed cream plastic of the key, no glow.
		var color := Color(0.85, 0.79, 0.64)
		var energy := 0.0
		match states[i]:
			LineState.RINGING:
				color = Color(1.0, 0.65, 0.15)
				energy = 2.5 if fast_on else 0.1
			LineState.SCREENING:
				color = Color(1.0, 0.65, 0.15)
				energy = 2.0
			LineState.HOLD:
				color = Color(0.3, 0.55, 1.0)
				energy = 1.8 if slow_on else 0.3
			LineState.ON_AIR:
				color = Color(1.0, 0.12, 0.1)
				energy = 3.0
		_lights[i].albedo_color = color if energy == 0.0 else color.lightened(0.2)
		_lights[i].emission = color
		_lights[i].emission_energy_multiplier = energy
