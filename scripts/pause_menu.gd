class_name PauseMenu
extends CanvasLayer
## Esc during a shift: pauses the game and shows Resume / Settings / Quit.
## Built in code and added by booth.gd, so the booth scene needs no edits.
## process_mode ALWAYS keeps this menu running while the rest of the tree is paused.

const TITLE_SCENE := "res://scenes/main_menu.tscn"

var _dim: ColorRect
var _settings: SettingsPanel
var _night: Label
var _buttons: Control


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.01, 0.01, 0.8)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.theme = UITheme.theme   # a CanvasLayer cuts off the root window's theme
	add_child(_dim)

	# Menu sits on the left, like the start screen, not dead centre.
	var center := MarginContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 96)
	center.add_theme_constant_override("margin_top", 120)
	_dim.add_child(center)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = 360
	center.add_child(box)

	var title := UITheme.title("PAUSED", 64, UITheme.CREAM)
	title.add_theme_color_override("font_shadow_color", Color(UITheme.HOT, 0.45))
	title.add_theme_constant_override("shadow_outline_size", 10)
	box.add_child(title)
	_night = Label.new()
	UITheme.style_osd(_night, 17, UITheme.AMBER)
	box.add_child(_night)
	box.add_child(UITheme.rule(360))
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	box.add_child(gap)

	_button(box, "Resume", close)
	_button(box, "Settings", func(): _settings.open())
	_button(box, "Quit to title", _quit_to_title)
	_button(box, "Quit game", func(): get_tree().quit())

	var note := Label.new()
	note.text = "The station saves at the end of each shift.\nQuitting now restarts tonight from 12:00 AM."
	UITheme.style_note(note, 13)
	note.custom_minimum_size.y = 50
	note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	box.add_child(note)
	_buttons = box

	# Button hints along the bottom, like the start screen.
	var hints := UITheme.prompt_bar([["ENTER", "SELECT"], ["ESC", "RESUME"]])
	hints.anchor_top = 1.0
	hints.anchor_bottom = 1.0
	hints.offset_left = 96
	hints.offset_top = -64
	hints.offset_bottom = -34
	_dim.add_child(hints)

	_settings = SettingsPanel.new()
	_settings.theme = UITheme.theme
	_settings.set_anchors_preset(Control.PRESET_CENTER)
	_settings.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_settings.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_settings)
	_settings.closed.connect(func(): UITheme.focus_first(_buttons))
	hide()


func _button(box: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(action)
	box.add_child(b)


func open() -> void:
	_night.text = "NIGHT %d  ◆  SLOT %d" % [GameState.night, GameState.slot]
	show()
	get_tree().paused = true
	UITheme.play_pause()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # walking captures the mouse
	UITheme.focus_first(_buttons)


func close() -> void:
	_settings.close()
	hide()
	get_tree().paused = false


func _quit_to_title() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	# The settings panel handles its own Esc first (it is a child, so it sees
	# the event before this node does); a second Esc resumes.
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UITheme.play_back()
		close()
