class_name DialogueBox
extends PanelContainer
## Undertale-style text box: the speaker's name and text appear in their colour,
## letters type out one by one with a blip, and "eerie" lines type slowly in silence.
##
## Usage:  await dialogue_box.play(lines, on_phone)
## Each line is a Dictionary: { "speaker": "marge", "text": "...", "eerie": false }

signal finished
## Each line as it starts typing (booth.gd reads per-line fields such as "panic").
signal line_shown(line: Dictionary)

const SPEAKERS_PATH := "res://data/speakers.json"
const EERIE_SPEED_SCALE := 0.35
## Punctuation that makes the typing pause briefly, like a breath.
const PAUSE_CHARS := {".": 0.25, ",": 0.12, "?": 0.25, "!": 0.25}

var speakers: Dictionary = {}

var _lines: Array = []
var _index: int = 0
var _typing: bool = false
var _char_timer: float = 0.0
var _chars_per_sec: float = 40.0
var _silent: bool = false
var _on_phone: bool = false

@onready var _name_label: Label = $Margin/VBox/Name
@onready var _text_label: Label = $Margin/VBox/Text
@onready var _hint_label: Label = $Margin/VBox/Hint
@onready var _blip_phone: AudioStreamPlayer = $BlipPhone
@onready var _blip_room: AudioStreamPlayer = $BlipRoom


func _ready() -> void:
	speakers = _load_json(SPEAKERS_PATH)
	hide()


func play(lines: Array, on_phone: bool = false) -> void:
	_lines = lines
	_index = 0
	_on_phone = on_phone
	show()
	_show_line()
	await finished


func is_active() -> bool:
	return visible


func _show_line() -> void:
	var line: Dictionary = _lines[_index]
	var info: Dictionary = speakers.get(line.get("speaker", "caller"), {})
	var color := Color.html(info.get("color", "#ffffff"))
	var eerie: bool = line.get("eerie", false)

	_name_label.text = info.get("name", "???")
	_name_label.modulate = color
	_text_label.text = line.get("text", "")
	_text_label.modulate = color
	_text_label.visible_characters = 0
	_hint_label.hide()

	_chars_per_sec = info.get("chars_per_sec", 40.0) * (EERIE_SPEED_SCALE if eerie else 1.0)
	_silent = eerie or info.get("silent", false)
	var pitch: float = info.get("blip_pitch", 1.0)
	_blip_phone.pitch_scale = pitch
	_blip_room.pitch_scale = pitch

	_char_timer = 0.0
	_typing = true
	line_shown.emit(line)


func _process(delta: float) -> void:
	if not _typing:
		return
	_char_timer -= delta
	while _char_timer <= 0.0 and _typing:
		_text_label.visible_characters += 1
		var shown := _text_label.visible_characters
		var total := _text_label.get_total_character_count()
		if shown >= total:
			_finish_typing()
			return
		var ch := _text_label.text[shown - 1]
		_char_timer += 1.0 / _chars_per_sec + PAUSE_CHARS.get(ch, 0.0)
		# Blip on every other letter, never on spaces: one blip per letter sounds like a buzz.
		if not _silent and ch != " " and shown % 2 == 1:
			_blip()


func _blip() -> void:
	var player := _blip_phone if _on_phone and _current_speaker() != "host" else _blip_room
	player.play()


func _current_speaker() -> String:
	return _lines[_index].get("speaker", "caller")


func _finish_typing() -> void:
	_typing = false
	_text_label.visible_characters = -1  # -1 = show everything
	_hint_label.show()
	# "auto": seconds -> the line moves on by itself (the player isn't in control).
	var line: Dictionary = _lines[_index] if _index < _lines.size() else {}
	if line.has("auto"):
		_hint_label.hide()
		var at := _index
		await get_tree().create_timer(float(line.auto)).timeout
		if visible and _index == at and not _typing:
			_advance()


func _advance() -> void:
	if _typing:
		_finish_typing()  # first press: skip the typing
		return
	_index += 1
	if _index >= _lines.size():
		hide()
		finished.emit()
	else:
		_show_line()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_advance()


static func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open %s" % path)
		return {}
	var data = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}
