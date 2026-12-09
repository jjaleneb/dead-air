class_name PickerPanel
extends UIPanel
## A list of choices, one button each. Used for the record crate (songs) and
## the cart machine (ads): the same panel, filled with different items.

signal picked(item: Dictionary)

@export var title: String = "Choose"

var _body: VBoxContainer


func _ready() -> void:
	super()
	_body = build_frame(title)


## items: Array of Dictionaries. label_for: turns one item into button text.
func open_with(items: Array, label_for: Callable, enabled: bool = true,
		disabled_note: String = "A caller is on air. Wait until they're done.",
		empty_note: String = "(Nothing here yet.)") -> void:
	clear_children(_body)
	if items.is_empty():
		_add_note(empty_note)
	elif not enabled:
		_add_note(disabled_note)
	for item in items:
		var b := Button.new()
		b.text = label_for.call(item)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not enabled
		b.pressed.connect(_on_pick.bind(item))
		_body.add_child(b)
	open()


func _add_note(text: String) -> void:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)


func _on_pick(item: Dictionary) -> void:
	close()
	picked.emit(item)
