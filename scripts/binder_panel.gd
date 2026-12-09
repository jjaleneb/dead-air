class_name BinderPanel
extends UIPanel
## The station rules binder, shown as a sheet of paper.
## The rules come from the current night's file, so they can change each night.

var _text: Label


func _ready() -> void:
	super()
	use_paper_style()
	var body := build_frame("KVLT 1340  -  STATION RULES")
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 18)
	body.add_child(_text)


func open_with(rules: Array, night: int) -> void:
	var lines := PackedStringArray()
	for i in rules.size():
		lines.append("%d.  %s" % [i + 1, rules[i]])
	if rules.is_empty():
		lines.append("(This page is blank.)")
	lines.append("")
	lines.append("- Management   (night %d)" % night)
	_text.text = "\n\n".join(lines)
	open()
