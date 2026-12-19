class_name ProgramLogPanel
extends UIPanel
## The clipboard on the desk: tonight's station IDs, sponsor spots and wire reads,
## with their times and whether they've gone out (program_log.gd keeps the list).

var log_node: ProgramLog
var _list: VBoxContainer


func _ready() -> void:
	super()
	use_paper_style()
	_list = build_frame("KVLT 1340  -  PROGRAM LOG")
	custom_minimum_size = Vector2(560, 0)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH


func open() -> void:
	_rebuild()
	super()
	if not log_node.changed.is_connected(_on_changed):
		log_node.changed.connect(_on_changed)


func _on_changed() -> void:
	if visible:
		_rebuild()


func _rebuild() -> void:
	clear_children(_list)
	if log_node.tasks.is_empty():
		_line("(Nothing scheduled tonight. Just keep the music going.)", Color(0.3, 0.25, 0.2))
		return
	var tasks := log_node.tasks.duplicate()
	tasks.sort_custom(func(a, b): return log_node.window(a).y < log_node.window(b).y)
	for t in tasks:
		var w := log_node.window(t)
		var when := ""
		match t.get("type", ""):
			"station_id": when = _clock(ProgramLog.minutes(t.get("at", "01:00")))
			"sponsor", "wire_read": when = "by " + _clock(w.y)
			"contest": when = _clock(w.x + 5)
		var mark := "[x]" if t.status == "done" else ("[-]" if t.status == "missed" else "[  ]")
		var color := Color(0.15, 0.32, 0.12) if t.status == "done" else (Color(0.55, 0.12, 0.08) if t.status == "missed" else UITheme.INK)
		_line("%s  %-9s %s%s" % [mark, when, t.get("label", t.get("id", "")), "   MISSED" if t.status == "missed" else ""], color)
	_line("Station ID: click the board.  Spots: the cart machine.  Bulletins: the wire.  Contest: the seventh ring.", Color(0.3, 0.25, 0.2))


static func _clock(m: float) -> String:
	var mins := int(m)
	var h := int(mins / 60.0) % 12
	return "%d:%02d" % [12 if h == 0 else h, mins % 60]


func _line(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", color)
	_list.add_child(l)
