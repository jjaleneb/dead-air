class_name SeatedCamera
extends Camera3D
## First-person camera for a player who never leaves the chair.
## Moving the mouse toward the screen edges turns the head; left click
## interacts with whatever Interactable is under the cursor.

signal hovered_changed(target: Interactable)

@export var max_yaw_deg: float = 70.0
@export var max_pitch_up_deg: float = 30.0
@export var max_pitch_down_deg: float = 40.0
## Higher = snappier head movement.
@export var look_smoothing: float = 6.0
@export var interact_distance: float = 3.0

var _base_basis: Basis
var _yaw: float = 0.0
var _pitch: float = 0.0
var _hovered: Interactable = null
## Set by the dev screenshot tool: the camera holds a fixed angle and ignores the mouse.
var locked: bool = false


func _ready() -> void:
	_base_basis = transform.basis
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Turns the chair view on or off (off while the host is up and walking).
func set_active(on: bool) -> void:
	set_process(on)
	set_process_unhandled_input(on)
	if _hovered:
		_hovered.set_highlight(false)
		_hovered = null
		hovered_changed.emit(null)
	if on:
		make_current()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Points the camera at a fixed angle (degrees) and stops following the mouse.
func lock_angles(yaw_deg: float, pitch_deg: float) -> void:
	locked = true
	_yaw = deg_to_rad(yaw_deg)
	_pitch = deg_to_rad(pitch_deg)
	transform.basis = _base_basis * Basis.from_euler(Vector3(_pitch, _yaw, 0.0))


func _process(delta: float) -> void:
	if locked:
		return
	var viewport := get_viewport()
	var screen_size := viewport.get_visible_rect().size
	var mouse := viewport.get_mouse_position()

	# -1..1 across the screen, 0 at the center.
	var nx := clampf(mouse.x / screen_size.x * 2.0 - 1.0, -1.0, 1.0)
	var ny := clampf(mouse.y / screen_size.y * 2.0 - 1.0, -1.0, 1.0)

	var target_yaw := -nx * deg_to_rad(max_yaw_deg)
	var pitch_limit := max_pitch_up_deg if ny < 0.0 else max_pitch_down_deg
	var target_pitch := -ny * deg_to_rad(pitch_limit)

	var t := 1.0 - exp(-look_smoothing * delta)
	_yaw = lerpf(_yaw, target_yaw, t)
	_pitch = lerpf(_pitch, target_pitch, t)
	transform.basis = _base_basis * Basis.from_euler(Vector3(_pitch, _yaw, 0.0))

	_update_hover(mouse)


func _update_hover(mouse: Vector2) -> void:
	var from := project_ray_origin(mouse)
	var to := from + project_ray_normal(mouse) * interact_distance
	var query := PhysicsRayQueryParameters3D.create(from, to)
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


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and _hovered:
		_hovered.interact()
