class_name UIPanel
extends PanelContainer
## Base class for every pop-up panel (phone, records, carts, binder, logbook).
## Handles opening, closing, and closing with Esc, so each panel only has to
## describe its own contents.

signal closed

var _paper := false


func _ready() -> void:
	hide()
	# Panels in the booth scene come with a plain flat box; drop it so the
	# shared smoked-glass panel from the UITheme shows instead.
	if has_theme_stylebox_override("panel") and get_theme_stylebox("panel") is StyleBoxFlat:
		remove_theme_stylebox_override("panel")
	var scene_title := get_node_or_null("Margin/VBox/Title") as Label
	if scene_title:
		scene_title.text = scene_title.text.to_upper()
		UITheme.style_title(scene_title, 24)


func open() -> void:
	show()
	UITheme.focus_first(self)


func close() -> void:
	if visible:
		hide()
		closed.emit()


## Builds the standard frame (margin, title, body, Close button) and returns
## the body container for the subclass to fill.
func build_frame(title: String, close_text: String = "Close (Esc)") -> VBoxContainer:
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 4)
	var title_label := UITheme.title(title.to_upper(), 24)
	if _paper:   # dark red ink on the paper sheets, no glow
		title_label.add_theme_color_override("font_color", Color(0.5, 0.14, 0.1))
		title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	heading.add_child(title_label)
	heading.add_child(UITheme.rule())
	vbox.add_child(heading)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(body)

	var close_button := Button.new()
	close_button.text = close_text.to_upper()
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.pressed.connect(close)
	vbox.add_child(close_button)
	return body


## Gives the panel the look of a sheet of paper (binder, logbook).
func use_paper_style() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.88, 0.83, 0.7)
	paper.set_border_width_all(2)
	paper.border_color = Color(0.45, 0.35, 0.25)
	paper.set_corner_radius_all(2)
	add_theme_stylebox_override("panel", paper)
	# A theme_override only affects this one node, but a Theme is inherited by
	# every child, so all the labels and buttons inside get dark ink.
	var ink: Theme = UITheme.theme.duplicate()   # keep the shared look, swap the ink
	# Heavier, near-black ink: the light body weight washed out on the cream paper.
	var heavy := FontVariation.new()
	heavy.base_font = UITheme.font_body
	heavy.variation_embolden = 0.6
	ink.default_font = heavy
	ink.set_color("font_color", "Label", UITheme.INK)
	ink.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	# Buttons keep dark ink in every state: the red highlight bar fades out to
	# almost nothing on paper, so cream text on it was unreadable.
	for st in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color",
			"font_hover_pressed_color"]:
		ink.set_color(st, "Button", UITheme.INK)
	ink.set_color("font_disabled_color", "Button", Color(UITheme.INK, 0.45))
	ink.set_color("font_outline_color", "Button", Color(0, 0, 0, 0))
	ink.set_constant("outline_size", "Button", 0)
	theme = ink
	_paper = true


## The shared smoked-glass panel (menus use it for settings and save slots).
static func dark_style() -> StyleBox:
	return UITheme.panel_style()


static func clear_children(node: Node) -> void:
	for child in node.get_children():
		child.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UITheme.play_back()
		close()
