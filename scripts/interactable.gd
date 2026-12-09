class_name Interactable
extends StaticBody3D
## A desk object the player can hover and click.
## Add MeshInstance3D children for the visuals and a CollisionShape3D for clicks.

signal interacted(id: StringName)

## Unique name used by game systems (e.g. "phone", "binder").
@export var id: StringName
## Text shown at the bottom of the screen while hovering.
@export var prompt: String = "Interact"
@export var highlight_color: Color = Color(1.0, 0.85, 0.55)

var _meshes: Array[MeshInstance3D] = []
var _overlay: StandardMaterial3D


func _ready() -> void:
	add_to_group("interactable")
	_collect_meshes(self)
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(highlight_color.r, highlight_color.g, highlight_color.b, 0.18)


func _collect_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			_meshes.append(child as MeshInstance3D)
		_collect_meshes(child)


func set_highlight(on: bool) -> void:
	for mesh in _meshes:
		mesh.material_overlay = _overlay if on else null


func interact() -> void:
	interacted.emit(id)
