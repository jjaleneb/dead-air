class_name WeatherWire
extends Node
## The teleprinter by the desk. Night files send it bulletins ("type": "wire");
## it clatters, its lamp lights up, and the player can read the bulletin on air.

signal bulletins_changed
## A bulletin just went out on air (the program log and the ratings count it).
signal bulletin_read(bulletin: Dictionary)

@export var director: NightDirector
@export var broadcast: Broadcast
@export var teletype: AudioStreamPlayer3D
@export var lamp: MeshInstance3D

## Bulletins received tonight, newest last. Each is the night event plus "read": bool.
var bulletins: Array = []

var _lamp_mat: StandardMaterial3D


func _ready() -> void:
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.emission_enabled = true
	lamp.material_override = _lamp_mat
	director.wire_received.connect(_receive)
	_update_lamp()


func _receive(event: Dictionary) -> void:
	var bulletin := event.duplicate()
	bulletin["read"] = false
	bulletins.append(bulletin)
	teletype.play()
	_update_lamp()
	bulletins_changed.emit()


func unread_count() -> int:
	return bulletins.filter(func(b): return not b["read"]).size()


func read_on_air(bulletin: Dictionary) -> void:
	if bulletin["read"] or not broadcast.can_talk() or broadcast.song_playing():
		return
	bulletin["read"] = true
	_update_lamp()
	bulletins_changed.emit()
	GameState.set_flag("wire:%s:read" % bulletin.get("id", ""))
	bulletin_read.emit(bulletin)
	await broadcast.talk(bulletin.get("title", "Bulletin"), _to_lines(bulletin.get("text", "")))


## Splits a bulletin into one dialogue line per sentence, so it reads at a natural pace.
static func _to_lines(text: String) -> Array:
	var lines: Array = []
	for sentence in text.split(". ", false):
		var s := sentence.strip_edges()
		if not s.ends_with(".") and not s.ends_with("!") and not s.ends_with("?"):
			s += "."
		lines.append({ "speaker": "host", "text": s })
	return lines


func _update_lamp() -> void:
	var lit := unread_count() > 0
	var color := Color(1.0, 0.75, 0.2) if lit else Color(0.25, 0.2, 0.1)
	_lamp_mat.albedo_color = color.darkened(0.4)
	_lamp_mat.emission = color
	_lamp_mat.emission_energy_multiplier = 2.5 if lit else 0.1
