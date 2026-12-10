class_name RequestsPanel
extends UIPanel
## The request board: the sticky notes on the desk. Every caller who asked for a
## particular record tonight gets a line: who asked, the song, and whether it's
## gone out yet. booth.gd keeps the list (see _track_request).

const STATUS_TEXT := {
	"waiting": "not played yet",
	"played": "PLAYED",
	"late": "played (late)",
	"wrong": "wrong record",
	"missed": "MISSED",
}

var _list: VBoxContainer


func _ready() -> void:
	super()
	use_paper_style()
	_list = build_frame("REQUESTS  -  TONIGHT")


func open_with(requests: Array) -> void:
	clear_children(_list)
	if requests.is_empty():
		_line("(No requests yet tonight. Callers who ask for a record end up on a sticky note here.)", Color(0.3, 0.25, 0.2))
	for r in requests:
		var status: String = r.get("status", "waiting")
		var done := status in ["played", "late"]
		var mark := "[x]" if done else "[  ]"
		_line("%s  %s\n        \"%s\"  -  %s" % [mark, r.get("who", "Caller"), r.get("title", "?"), STATUS_TEXT.get(status, status)],
				Color(0.15, 0.32, 0.12) if done else (Color(0.55, 0.12, 0.08) if status in ["missed", "wrong"] else UITheme.INK))
	open()


func _line(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", color)
	_list.add_child(l)
