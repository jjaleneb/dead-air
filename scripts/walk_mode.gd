class_name WalkMode
extends Node
## Getting out of the chair, shared by every special job (breaker, transmitter tube).
## stand_up() swaps the seated camera for a Walker; clicking the chair sits back down.
## Stepping out of the booth itself breaks rule one, once per walk: +1 Static.

signal sat_down
signal left_booth

## The booth's inside, in world x/z: past these you've left it.
const BOOTH_MIN := Vector2(-2.05, -2.05)
const BOOTH_MAX := Vector2(2.05, 1.55)

var booth: Node3D
var walker: Walker
var walking := false
var has_left := false
var _chair: CollisionObject3D


func _ready() -> void:
	_chair = booth.get_node("Chair")
	_chair.collision_layer = 0      # only clickable while you're up and walking


func stand_up(pos: Vector3, yaw_deg: float) -> void:
	if walking:
		return
	walking = true
	has_left = false
	_chair.collision_layer = 1
	booth.camera.set_active(false)
	walker = Walker.new()
	booth.add_child(walker)
	walker.global_position = pos
	walker.look(yaw_deg, -4.0)
	walker.hovered_changed.connect(booth.on_hovered_changed)


func sit_down() -> void:
	if not walking:
		return
	walking = false
	_chair.collision_layer = 0
	walker.release()
	walker.queue_free()
	walker = null
	booth.camera.set_active(true)
	sat_down.emit()


func inside_booth() -> bool:
	if not walker:
		return true
	var p := walker.global_position
	return p.x > BOOTH_MIN.x and p.x < BOOTH_MAX.x and p.z > BOOTH_MIN.y and p.z < BOOTH_MAX.y


func _process(_delta: float) -> void:
	if walking and not has_left and not inside_booth():
		has_left = true
		GameState.add_static(1, "left the booth")
		left_booth.emit()
