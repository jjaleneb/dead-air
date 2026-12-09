class_name PhonePanel
extends UIPanel
## The close-up phone UI that opens when you click the desk phone.
## One row per line: its status, plus Screen / On Air / Hold / Hang up buttons.
## The rows are built in code so changing LINE_COUNT needs no scene edits.

@export var phone: PhoneSystem

const STATE_TEXT := {
	PhoneSystem.LineState.IDLE: "—",
	PhoneSystem.LineState.RINGING: "RINGING",
	PhoneSystem.LineState.SCREENING: "screening...",
	PhoneSystem.LineState.HOLD: "on hold",
	PhoneSystem.LineState.ON_AIR: "ON AIR",
}

var _rows: Array[Dictionary] = []

@onready var _list: VBoxContainer = $Margin/VBox/Lines


func _ready() -> void:
	super()  # UIPanel._ready() hides the panel
	for i in PhoneSystem.LINE_COUNT:
		_rows.append(_build_row(i))
	phone.line_changed.connect(func(_line, _state): _refresh())
	$Margin/VBox/Close.pressed.connect(close)
	$Margin/VBox/Close.text = "CLOSE (ESC)"
	_refresh()


func open() -> void:
	super()
	_refresh()


func _build_row(i: int) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_list.add_child(row)

	var label := Label.new()
	label.custom_minimum_size.x = 250
	UITheme.style_osd(label, 16)
	row.add_child(label)

	var buttons := {}
	for action in ["Screen", "On Air", "Hold", "Hang up"]:
		var b := Button.new()
		b.text = action.to_upper()
		b.add_theme_font_size_override("font_size", 14)
		row.add_child(b)
		buttons[action] = b
	# bind(i) bakes this row's line number into each callback.
	buttons["Screen"].pressed.connect(_on_screen.bind(i))
	buttons["On Air"].pressed.connect(_on_air.bind(i))
	buttons["Hold"].pressed.connect(phone.hold.bind(i))
	buttons["Hang up"].pressed.connect(phone.hang_up.bind(i))
	return {"label": label, "buttons": buttons}


func _on_screen(line: int) -> void:
	close()  # get the panel out of the way so the dialogue box is readable
	phone.screen(line)


func _on_air(line: int) -> void:
	close()
	phone.put_on_air(line)


func _refresh() -> void:
	var someone_on_air := PhoneSystem.LineState.ON_AIR in phone.states
	for i in _rows.size():
		var state: PhoneSystem.LineState = phone.states[i]
		var label: Label = _rows[i].label
		var buttons: Dictionary = _rows[i].buttons
		var caller := ""
		if phone.calls[i] and state != PhoneSystem.LineState.RINGING:
			caller = "  ·  " + _speaker_name(phone.calls[i].get("speaker", ""))
		label.text = "LINE %d   %s%s" % [i + 1, STATE_TEXT[state], caller]
		var col := UITheme.CREAM
		if state == PhoneSystem.LineState.RINGING:
			col = Color(1.0, 0.42, 0.32)
		elif state == PhoneSystem.LineState.ON_AIR:
			col = UITheme.AMBER
		elif state == PhoneSystem.LineState.IDLE:
			col = Color(UITheme.DIM, 0.7)
		label.add_theme_color_override("font_color", col)

		var idle := state == PhoneSystem.LineState.IDLE
		var on_air := state == PhoneSystem.LineState.ON_AIR
		buttons["Screen"].disabled = idle or on_air or state == PhoneSystem.LineState.SCREENING
		buttons["On Air"].disabled = idle or on_air or someone_on_air
		buttons["Hold"].disabled = state not in [PhoneSystem.LineState.RINGING, PhoneSystem.LineState.SCREENING]
		buttons["Hang up"].disabled = idle or on_air


func _speaker_name(id: String) -> String:
	return phone.dialogue.speakers.get(id, {}).get("name", "Caller")
