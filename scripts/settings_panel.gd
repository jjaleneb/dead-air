class_name SettingsPanel
extends UIPanel
## The options screen, used by both the start screen and the pause menu.
## Every control writes straight into the Settings autoload and commits, so
## changes show immediately and are remembered next launch.

const QUALITY_NAMES := ["low", "medium", "high"]


func _ready() -> void:
	super()
	custom_minimum_size = Vector2(540, 0)
	add_theme_stylebox_override("panel", UIPanel.dark_style())
	var body := build_frame("SETTINGS", "Back (Esc)")

	_check(body, "Fullscreen", Settings.fullscreen, func(on): Settings.fullscreen = on)
	_check(body, "VSync", Settings.vsync, func(on): Settings.vsync = on)

	var quality := OptionButton.new()
	for q in QUALITY_NAMES:
		quality.add_item(q.capitalize())
	quality.selected = QUALITY_NAMES.find(Settings.quality)
	quality.item_selected.connect(func(i): Settings.quality = QUALITY_NAMES[i]; Settings.commit())
	_row(body, "Graphics quality", quality)

	# Render resolution: Auto picks it from the screen size (best on a Retina Mac).
	var res := OptionButton.new()
	var choices := [0, 100, 90, 80, 70, 60, 50]
	for c in choices:
		res.add_item("Auto (recommended)" if c == 0 else "%d%%" % c)
	var current := 0 if Settings.render_auto else int(round(Settings.render_scale * 10.0)) * 10
	res.selected = maxi(choices.find(current), 0)
	res.item_selected.connect(func(i):
		Settings.render_auto = choices[i] == 0
		if choices[i] > 0:
			Settings.render_scale = choices[i] / 100.0
		Settings.commit())
	_row(body, "Render resolution", res)
	_check(body, "VHS tape effect", Settings.vhs_enabled, func(on): Settings.vhs_enabled = on)
	_slider(body, "VHS strength", 0, 100, Settings.vhs_strength * 100.0, "%d%%",
			func(v): Settings.vhs_strength = v / 100.0)
	_slider(body, "Master volume", 0, 100, Settings.master_volume * 100.0, "%d%%",
			func(v): Settings.master_volume = v / 100.0)
	_slider(body, "Music volume", 0, 100, Settings.music_volume * 100.0, "%d%%",
			func(v): Settings.music_volume = v / 100.0)

	var hint := Label.new()
	hint.text = "For a sharp full-screen picture without lag: Fullscreen on, Render resolution Auto.\nStill slow? Graphics quality Medium."
	UITheme.style_note(hint, 13)
	body.add_child(hint)


func _row(body: Control, text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text.to_upper()
	label.custom_minimum_size.x = 210
	label.add_theme_font_override("font", UITheme.font_button)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(UITheme.CREAM, 0.8))
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	body.add_child(row)


func _check(body: Control, text: String, value: bool, setter: Callable) -> void:
	var box := CheckBox.new()
	box.button_pressed = value
	box.toggled.connect(func(on): setter.call(on); Settings.commit())
	_row(body, text, box)


func _slider(body: Control, text: String, lo: float, hi: float, value: float, fmt: String, setter: Callable) -> void:
	var row := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = 5
	slider.value = value
	slider.custom_minimum_size.x = 160
	var readout := Label.new()
	readout.text = fmt % value
	readout.custom_minimum_size.x = 56
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UITheme.style_osd(readout, 16, UITheme.AMBER)
	# Apply while dragging, but only write the file when the drag ends.
	slider.value_changed.connect(func(v): setter.call(v); readout.text = fmt % v; Settings.apply())
	slider.drag_ended.connect(func(_changed): Settings.save_settings())
	row.add_child(slider)
	row.add_child(readout)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(body, text, row)
