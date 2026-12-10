class_name PickerPanel
extends UIPanel
## A list of choices, one button each. Used for the record crate (songs) and
## the cart machine (ads): the same panel, filled with different items.

signal picked(item: Dictionary)
## The small second button on a row (the record crate's "Queue next").
signal picked_secondary(item: Dictionary)

@export var title: String = "Choose"

var _body: VBoxContainer
## The "header" note from open_with(), so callers can update it live (set_header).
var _header: Label


func _ready() -> void:
	super()
	_body = build_frame(title)


## items: Array of Dictionaries. label_for: turns one item into button text.
## opts (all optional):
##   "header": String shown above the list (e.g. what's on the turntable)
##   "buttons": [{"text": ..., "call": Callable}] a row of buttons under the header
##   "secondary": text for a small second button on each row (emits picked_secondary)
##   "secondary_enabled": bool, default true
func open_with(items: Array, label_for: Callable, enabled: bool = true,
		disabled_note: String = "A caller is on air. Wait until they're done.",
		empty_note: String = "(Nothing here yet.)", opts: Dictionary = {}) -> void:
	clear_children(_body)
	_header = null
	if opts.has("header"):
		_header = _add_note(opts["header"])
	if opts.has("buttons"):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		for spec in opts["buttons"]:
			var hb := Button.new()
			hb.text = spec.get("text", "?")
			var cb: Callable = spec.get("call")
			hb.pressed.connect(func(): cb.call())
			row.add_child(hb)
		_body.add_child(row)
	if items.is_empty():
		_add_note(empty_note)
	elif not enabled:
		_add_note(disabled_note)
	var secondary: String = opts.get("secondary", "")
	for item in items:
		var b := Button.new()
		b.text = label_for.call(item)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not enabled
		b.pressed.connect(_on_pick.bind(item))
		if secondary.is_empty():
			_body.add_child(b)
			continue
		var line := HBoxContainer.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(b)
		var q := Button.new()
		q.text = secondary
		q.disabled = not opts.get("secondary_enabled", true)
		q.pressed.connect(_on_pick_secondary.bind(item))
		line.add_child(q)
		_body.add_child(line)
	open()


func _on_pick_secondary(item: Dictionary) -> void:
	close()
	picked_secondary.emit(item)


func _add_note(text: String) -> Label:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)
	return note


func set_header(text: String) -> void:
	if _header and _header.text != text:
		_header.text = text


func _on_pick(item: Dictionary) -> void:
	close()
	picked.emit(item)
