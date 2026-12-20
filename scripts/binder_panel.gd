class_name BinderPanel
extends UIPanel
## The station rules binder, shown as a sheet of paper.
## The rules come from the current night's file, so they can change each night.

var _text: Label
## Night 5: a page in the host's own handwriting, after Management's rules.
var _hand: Label


func _ready() -> void:
	super()
	use_paper_style()
	var body := build_frame("KVLT 1340  -  STATION RULES")
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# the rules are in management's own hand, fountain pen

	_text.add_theme_font_override("font", UITheme.font_manager)
	_text.add_theme_font_size_override("font_size", 24)
	_text.add_theme_color_override("font_color", Color(0.12, 0.1, 0.16))
	_text.add_theme_constant_override("line_spacing", -2)
	_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	body.add_child(_text)
	_hand = Label.new()
	_hand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hand.add_theme_font_override("font", UITheme.font_jamie)
	_hand.add_theme_font_size_override("font_size", 30)
	_hand.add_theme_color_override("font_color", Color(0.1, 0.13, 0.32))   # blue-black biro
	_hand.add_theme_constant_override("line_spacing", -6)
	_hand.hide()
	body.add_child(_hand)


func open_with(rules: Array, night: int, handwritten: Array = [], ps: String = "") -> void:
	var lines := PackedStringArray()
	for i in rules.size():
		lines.append("%d.  %s" % [i + 1, rules[i]])
	if rules.is_empty():
		lines.append("(This page is blank.)")
	lines.append("")
	lines.append("- Management, night %d" % night)
	if not ps.is_empty():
		lines.append(ps)   # a small postscript under the signature, a little worse each night
	_text.text = "\n".join(lines)
	_hand.visible = not handwritten.is_empty()
	_hand.text = "\n".join(handwritten)
	open()
