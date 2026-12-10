class_name WirePanel
extends UIPanel
## The teleprinter's paper roll: tonight's bulletins, newest first, each with a
## "Read on air" button.

@export var wire: WeatherWire

var _body: VBoxContainer


func _ready() -> void:
	super()
	use_paper_style()
	_body = build_frame("WEATHER WIRE  -  VALLEY NEWS SERVICE")
	wire.bulletins_changed.connect(_on_bulletins_changed)


func _on_bulletins_changed() -> void:
	if visible:
		_rebuild()  # a new bulletin arrived while the paper was open


func open() -> void:
	_rebuild()
	super()


func _rebuild() -> void:
	clear_children(_body)
	if wire.bulletins.is_empty():
		_add_label("(The paper is blank. Nothing has come over the wire yet.)")
		return
	var song_on: bool = wire.broadcast.song_playing()
	if song_on:
		_add_label("(A record's playing. Read these after it ends.)")
	var bulletins := wire.bulletins.duplicate()
	bulletins.reverse()  # newest first
	for b in bulletins:
		_add_label("%s\n%s" % [b.get("title", "BULLETIN"), b.get("text", "")])
		var button := Button.new()
		button.text = "ALREADY READ" if b["read"] else "READ ON AIR"
		button.disabled = b["read"] or not wire.broadcast.can_talk() or song_on
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.pressed.connect(_on_read.bind(b))
		_body.add_child(button)


func _add_label(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Teleprinter type, printed in plain black ink: no glow or outline on the paper.
	label.add_theme_font_override("font", UITheme.font_osd)
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", UITheme.INK)
	_body.add_child(label)


func _on_read(bulletin: Dictionary) -> void:
	close()
	wire.read_on_air(bulletin)
