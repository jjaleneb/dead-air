class_name LogbookPanel
extends UIPanel
## The call log, shown as a sheet of paper. Entries are written automatically
## when a call ends and are kept in GameState, so earlier nights' pages remain
## (and later nights can change them).

const MAX_LINES := 14

var _text: Label


func _ready() -> void:
	super()
	use_paper_style()
	var body := build_frame("CALL LOG")
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 17)
	body.add_child(_text)


func open_with(entries: Array) -> void:
	var lines := PackedStringArray()
	# Newest at the bottom, like a real logbook; only the last page shows.
	for entry in entries.slice(maxi(0, entries.size() - MAX_LINES)):
		lines.append("Night %d   %8s   %s" % [int(entry.night), entry.time, entry.text])
	_text.text = "\n".join(lines) if not lines.is_empty() else "(No calls logged yet.)"
	open()
