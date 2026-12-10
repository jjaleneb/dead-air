class_name Walker
extends CharacterBody3D
## First-person walking for the few moments the host leaves the chair (special
## jobs like the breaker). WASD to walk, the mouse to look, left click or E to use
## whatever Interactable is in the middle of the screen. Carries a flashlight.
##
## Created and removed by breaker_job.gd; the seated camera is switched off while
## this one is active.

signal hovered_changed(target: Interactable)

const SPEED := 1.9
const MOUSE_SENS := 0.0022
const STEP_EVERY := 0.55            # seconds between footsteps at walking pace
## Footsteps per floor: gravel outside, carpet in the booth, concrete in the
## transmitter room (real recordings, see CREDITS.md).
const STEP_SETS := {
	"gravel": ["res://audio/sfx/step_gravel_1.wav", "res://audio/sfx/step_gravel_2.wav",
			"res://audio/sfx/step_gravel_3.wav", "res://audio/sfx/step_gravel_4.wav"],
	"carpet": ["res://audio/sfx/step_carpet_1.wav", "res://audio/sfx/step_carpet_2.wav",
			"res://audio/sfx/step_carpet_3.wav", "res://audio/sfx/step_carpet_4.wav"],
	"concrete": ["res://audio/sfx/step_concrete_1.wav", "res://audio/sfx/step_concrete_2.wav",
			"res://audio/sfx/step_concrete_3.wav", "res://audio/sfx/step_concrete_4.wav"],
}
const STEP_DB := {"gravel": -8.0, "carpet": -14.0, "concrete": -11.0}
## The transmitter room is west of this x (behind the booth's left door).
const TX_ROOM_X := -2.2

var camera: Camera3D
var flashlight: SpotLight3D
var outdoors_x := 2.4               # past this x you're outside the booth (gravel steps)
var _pitch := 0.0
var _hovered: Interactable = null
var _step_timer := 0.0
var _steps := {}
var _step_player: AudioStreamPlayer
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.22
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)

	camera = Camera3D.new()
	camera.position.y = 1.6
	camera.fov = 70.0
	camera.near = 0.03
	add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.light_cull_mask = 0xFFFFF & ~2   # not what's held in hand (layer 2)
	flashlight.light_color = Color(1.0, 0.93, 0.8)
	flashlight.light_energy = 4.0
	flashlight.spot_range = 14.0
	flashlight.spot_angle = 24.0
	flashlight.spot_attenuation = 0.9
	flashlight.shadow_enabled = true
	flashlight.light_volumetric_fog_energy = 0.8
	flashlight.position = Vector3(0.12, -0.12, -0.05)   # held low and to the right
	camera.add_child(flashlight)

	for floor_name in STEP_SETS:
		_steps[floor_name] = STEP_SETS[floor_name].map(func(p): return load(p))
	_step_player = AudioStreamPlayer.new()
	_step_player.bus = &"SFX"
	_step_player.volume_db = -8.0
	add_child(_step_player)

	camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Turns the body and tilts the head (degrees). Used when spawning and by captures.
func look(yaw_deg: float, pitch_deg: float) -> void:
	rotation.y = deg_to_rad(yaw_deg)
	_pitch = deg_to_rad(pitch_deg)
	camera.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, deg_to_rad(-75), deg_to_rad(70))
		camera.rotation.x = _pitch
	var use: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E)
	if use and _hovered:
		get_viewport().set_input_as_handled()
		_hovered.interact()


func _physics_process(delta: float) -> void:
	# The pause menu frees the mouse; take it back once the game resumes.
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var input := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized() * SPEED if input.length() > 0.1 else Vector3.ZERO
	velocity.x = dir.x
	velocity.z = dir.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()

	if dir != Vector3.ZERO and is_on_floor():
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = STEP_EVERY
			_footstep()
	else:
		_step_timer = 0.1
	_update_hover()


func _footstep() -> void:
	var floor_name := "carpet"
	if global_position.x > outdoors_x:
		floor_name = "gravel"
	elif global_position.x < TX_ROOM_X:
		floor_name = "concrete"
	var sounds: Array = _steps[floor_name]
	_step_player.stream = sounds[randi() % sounds.size()]
	_step_player.pitch_scale = randf_range(0.92, 1.08)
	_step_player.volume_db = STEP_DB[floor_name]
	_step_player.play()


func _update_hover() -> void:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 2.2
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target: Interactable = null
	if not hit.is_empty() and hit.collider is Interactable:
		target = hit.collider
	if target == _hovered:
		return
	if _hovered:
		_hovered.set_highlight(false)
	_hovered = target
	if _hovered:
		_hovered.set_highlight(true)
	hovered_changed.emit(_hovered)


func release() -> void:
	# queue_free() leaves this node alive until the end of the frame, and
	# _physics_process would grab the mouse straight back: stop it first.
	set_physics_process(false)
	set_process_unhandled_input(false)
	if _hovered:
		_hovered.set_highlight(false)
		_hovered = null
		hovered_changed.emit(null)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Put the cursor back in the middle so the seated view doesn't swing to an edge.
	var vp := get_viewport()
	if vp:
		vp.warp_mouse(vp.get_visible_rect().size / 2.0)
