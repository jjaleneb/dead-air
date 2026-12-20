extends Control

## Start screen: Continue / New Game / Load Game / Settings / Quit, over a slowly
## drifting still of the booth, with the VHS look and the 80s menu theme.
## Everything is built in code (like the panels) so the .tscn stays tiny.

const BOOTH_SCENE := "res://scenes/booth.tscn"
const MENU_LOOP_OFFSET := 133.583333  # seconds; see the menu music setup in _ready()
const CAPTURE_REQUEST := "res://_captures/request.json"
const FONT_TITLE := preload("res://art/fonts/Anton-Regular.ttf")

var _music: AudioStreamPlayer
var _main_box: VBoxContainer
var _slots_panel: PanelContainer
var _slots_list: VBoxContainer
var _slots_title: Label
var _settings: SettingsPanel
var _fade: ColorRect
var _counter: Label
var _backdrop: ColorRect
var _tape_time := 0.0
var _mode := "load"          # what the slot list is for: "load" or "new"
var _confirm_slot := 0       # slot waiting for "overwrite?" confirmation
var _force_signed_off := false   # dev captures: show the after-Sign-Off title screen


func _ready() -> void:
	# Dev screenshots are taken in the booth, so skip the menu for them.
	if OS.is_debug_build() and FileAccess.file_exists(CAPTURE_REQUEST):
		var req = JSON.parse_string(FileAccess.get_file_as_string(CAPTURE_REQUEST))
		if req is Dictionary and req.get("enabled", false):
			if req.get("menu", false):
				_force_signed_off = req.get("signed_off", false)
				_capture_menu.call_deferred()   # screenshots of the menu itself
			else:
				get_tree().change_scene_to_file.call_deferred(BOOTH_SCENE)
				return
	set_anchors_preset(PRESET_FULL_RECT)
	_build_background()
	_build_title_and_buttons()
	_build_slots_panel()
	_settings = SettingsPanel.new()
	_center(_settings)
	add_child(_settings)
	_settings.closed.connect(func(): UITheme.focus_first(_main_box))
	_slots_panel.visibility_changed.connect(_update_backdrop)
	_settings.visibility_changed.connect(_update_backdrop)
	_build_post()
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(PRESET_FULL_RECT)
	_fade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 1.2)

	_music = AudioStreamPlayer.new()
	# "Berlin Town" by Kjartan Abel (CC BY 4.0), prepared by hand: the 3 s of silence
	# at the start trimmed, then the song played once to the end of bar 50, then
	# bars 1-50 again with the song's reverb tail mixed over the restart. Looping
	# from LOOP_OFFSET to the end of the file repeats those 50 bars (90 BPM,
	# 133.33 s) seamlessly, with no gap or cut-off tail.
	var song := load("res://audio/music/menu_theme.ogg") as AudioStreamOggVorbis
	song.loop = true
	song.loop_offset = MENU_LOOP_OFFSET
	_music.stream = song

	# up a little so it sits over the menu blips (peaks stay under -2 dB)

	_music.volume_db = 3.0
	# If looping is ever lost, restart it anyway.
	_music.finished.connect(_music.play)
	add_child(_music)
	_music.play()


# ---------- dev screenshots ----------

func _capture_menu() -> void:
	await get_tree().create_timer(2.0).timeout
	await _shot("menu_main")
	_open_slots("load")
	await _shot("menu_slots")
	_slots_panel.hide()
	_settings.open()
	await _shot("menu_settings")
	get_tree().quit()


func _shot(shot_name: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var path := "res://_captures/%s.png" % shot_name
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	print("Captured ", path)


# ---------- building ----------

func _build_background() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://art/ui/menu_bg.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.pivot_offset = Vector2(640, 360)
	add_child(bg)
	# A very slow push in, then back out, forever: the room breathes.
	var t := create_tween().set_loops()
	t.tween_property(bg, "scale", Vector2(1.06, 1.06), 24.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(bg, "scale", Vector2(1.0, 1.0), 24.0).set_trans(Tween.TRANS_SINE)
	# After Sign Off the shift never ended: the booth window glows, and he's in it.
	var latest := GameState.latest_slot()
	if _force_signed_off or (latest > 0 and GameState.slot_info(latest).get("ending", "") == "sign_off"):
		_add_signed_off_window(bg)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.01, 0.55)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)


## A warm glow over the window in menu_bg.png (its window spans these fractions of
## the picture) and a faint figure standing in it. Children of the background, so
## they breathe with it.
func _add_signed_off_window(bg: Control) -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.62, 0.3, 0.55))
	grad.set_color(1, Color(1.0, 0.55, 0.25, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var glow := TextureRect.new()
	glow.texture = tex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = MOUSE_FILTER_IGNORE
	glow.anchor_left = 0.25; glow.anchor_right = 0.75
	glow.anchor_top = 0.02; glow.anchor_bottom = 0.62
	bg.add_child(glow)
	var pulse := create_tween().set_loops()
	pulse.tween_property(glow, "modulate:a", 0.55, 3.0).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(glow, "modulate:a", 1.0, 3.0).set_trans(Tween.TRANS_SINE)
	var fig := TextureRect.new()
	fig.texture = load("res://art/textures/figure.png")
	fig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	fig.mouse_filter = MOUSE_FILTER_IGNORE
	fig.modulate = Color(0.05, 0.04, 0.04, 0.85)
	fig.anchor_left = 0.585; fig.anchor_right = 0.635
	fig.anchor_top = 0.24; fig.anchor_bottom = 0.5
	bg.add_child(fig)


func _build_title_and_buttons() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_top", 84)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	# The logo is a picture (tools/gen_ui.py) so it can have the sunset
	# gradient, cut lines and a real soft glow.
	var logo := TextureRect.new()
	logo.texture = load("res://art/ui/title_logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.custom_minimum_size = Vector2(600, 186)
	logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	logo.position.x = -24
	col.add_child(logo)
	var sub := Label.new()
	sub.text = "KVLT 1340 AM  ◆  THE OVERNIGHT SHIFT"
	UITheme.style_osd(sub, 19, UITheme.AMBER)
	col.add_child(sub)
	col.add_child(UITheme.rule(520))
	var gap := Control.new()
	gap.custom_minimum_size.y = 44
	col.add_child(gap)

	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 6)
	_main_box.custom_minimum_size.x = 380
	_main_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(_main_box)
	var latest := GameState.latest_slot()
	if latest > 0:
		var info := GameState.slot_info(latest)
		if info.get("ending", "") == "sign_off" or _force_signed_off:
			_menu_button("Continue  ·  Night 6", func(): _continue_loop(latest))
		else:
			_menu_button("Continue  ·  Night %d" % info.night, func(): _continue(latest))
	_menu_button("New Game", func(): _open_slots("new"))
	_menu_button("Load Game", func(): _open_slots("load"))
	_menu_button("Settings", func(): _settings.open())
	_menu_button("Quit", func(): get_tree().quit())
	UITheme.focus_first(_main_box)
	_build_osd()


func _menu_button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = 48
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(action)
	_main_box.add_child(b)


## VCR on-screen display in the corners: a blinking PLAY with a running tape
## counter up top, and PS3-style button hints along the bottom.
func _build_osd() -> void:
	var top := HBoxContainer.new()
	top.anchor_left = 1.0
	top.anchor_right = 1.0
	top.grow_horizontal = GROW_DIRECTION_BEGIN
	top.offset_left = -60
	top.offset_right = -60
	top.offset_top = 44
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(top)
	var play := Label.new()
	play.text = "PLAY   "
	UITheme.style_osd(play, 26)
	top.add_child(play)
	var arrow := Control.new()   # the play triangle (the OSD font has no glyph for it)
	arrow.custom_minimum_size = Vector2(16, 30)
	var tri := Polygon2D.new()
	tri.polygon = PackedVector2Array([Vector2(1, 8), Vector2(15, 16), Vector2(1, 24)])
	tri.color = UITheme.CREAM
	arrow.add_child(tri)
	play.add_child(arrow)
	arrow.position = Vector2(64, 0)
	var t := play.create_tween().set_loops()
	t.tween_property(play, "modulate:a", 0.15, 0.05).set_delay(0.9)
	t.tween_property(play, "modulate:a", 1.0, 0.05).set_delay(0.5)
	_counter = Label.new()
	UITheme.style_osd(_counter, 26)
	top.add_child(_counter)
	var sp := Label.new()
	sp.text = "SP"
	UITheme.style_osd(sp, 18, UITheme.AMBER)
	top.add_child(sp)

	var bottom := HBoxContainer.new()
	bottom.anchor_top = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = 96
	bottom.offset_right = -60
	bottom.offset_top = -64
	bottom.offset_bottom = -34
	bottom.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bottom)
	bottom.add_child(UITheme.prompt_bar([["ENTER", "SELECT"], ["ESC", "BACK"]]))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	bottom.add_child(spacer)
	var stamp := Label.new()
	stamp.text = "OCT 13 1987   11:58 PM"
	UITheme.style_osd(stamp, 17, Color(UITheme.CREAM, 0.7))
	bottom.add_child(stamp)


func _process(delta: float) -> void:
	if _counter == null:
		return
	_tape_time += delta
	var s := int(_tape_time)
	@warning_ignore("integer_division")
	_counter.text = "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


func _build_slots_panel() -> void:
	# Dims the start screen behind the slot list and settings.
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.02, 0.0, 0.0, 0.62)
	_backdrop.set_anchors_preset(PRESET_FULL_RECT)
	_backdrop.hide()
	add_child(_backdrop)
	_slots_panel = PanelContainer.new()
	_slots_panel.add_theme_stylebox_override("panel", UIPanel.dark_style())
	_center(_slots_panel)
	add_child(_slots_panel)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_slots_panel.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 700
	margin.add_child(v)
	_slots_title = UITheme.title("", 24)
	v.add_child(_slots_title)
	v.add_child(UITheme.rule())
	_slots_list = VBoxContainer.new()
	_slots_list.add_theme_constant_override("separation", 6)
	v.add_child(_slots_list)
	var back := Button.new()
	back.text = "BACK (ESC)"
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	back.pressed.connect(_close_slots)
	v.add_child(back)
	_slots_panel.hide()


func _build_post() -> void:
	var post := ColorRect.new()
	post.set_anchors_preset(PRESET_FULL_RECT)
	post.mouse_filter = MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/film_post.gdshader")
	mat.set_shader_parameter("vhs_amount", Settings.vhs_amount(3))
	post.material = mat
	add_child(post)
	Settings.changed.connect(func(): mat.set_shader_parameter("vhs_amount", Settings.vhs_amount(3)))
	# The post effect reads the screen, so it must sit above the background but
	# below the buttons: move it right after the dimming rect.
	move_child(post, 2)


func _center(panel: Control) -> void:
	panel.set_anchors_preset(PRESET_CENTER)
	panel.grow_horizontal = GROW_DIRECTION_BOTH
	panel.grow_vertical = GROW_DIRECTION_BOTH


# ---------- slots ----------

func _open_slots(mode: String) -> void:
	_mode = mode
	_confirm_slot = 0
	_refresh_slots()
	_slots_panel.show()
	UITheme.focus_first(_slots_list)


func _update_backdrop() -> void:
	_backdrop.visible = _slots_panel.visible or _settings.visible


func _close_slots() -> void:
	_slots_panel.hide()
	UITheme.focus_first(_main_box)


func _refresh_slots() -> void:
	UIPanel.clear_children(_slots_list)
	_slots_title.text = "START A NEW SHIFT IN WHICH SLOT?" if _mode == "new" else "LOAD A SAVED SHIFT"
	for n in range(1, GameState.SLOT_COUNT + 1):
		var info := GameState.slot_info(n)
		var row := HBoxContainer.new()
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 40
		if info.is_empty():
			b.text = "SLOT %d   ·   EMPTY" % n
			b.disabled = _mode == "load"
		else:
			b.text = "SLOT %d   ·   NIGHT %d   ·   $%d" % [n, info.night, info.money]
			var when := String(info.get("saved_at", "")).substr(0, 16).replace("T", "  ")
			if when != "":
				b.text += "   ·   " + when
		if _mode == "new" and _confirm_slot == n:
			b.text = "SLOT %d   ·   OVERWRITE THIS SAVE? CLICK AGAIN." % n
		b.pressed.connect(_on_slot_pressed.bind(n, info.is_empty()))
		row.add_child(b)
		if not info.is_empty():
			var del := Button.new()
			del.text = "DELETE"
			del.pressed.connect(func(): GameState.delete_slot(n); _refresh_slots())
			row.add_child(del)
		_slots_list.add_child(row)


func _on_slot_pressed(n: int, empty: bool) -> void:
	if _mode == "load":
		_continue(n)
	elif empty or _confirm_slot == n:
		GameState.start_new(n)
		_go_to_booth()
	else:
		_confirm_slot = n   # ask before wiping a save
		_refresh_slots()


func _continue(n: int) -> void:
	GameState.continue_slot(n)
	_go_to_booth()


## After Sign Off: back into the booth at midnight, briefly, and out again.
func _continue_loop(n: int) -> void:
	GameState.continue_slot(n)
	GameState.set_meta("loop_vignette", true)
	_go_to_booth()


func _go_to_booth() -> void:
	_fade.mouse_filter = MOUSE_FILTER_STOP
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.8)
	t.parallel().tween_property(_music, "volume_db", -40.0, 0.8)
	t.tween_callback(func(): get_tree().change_scene_to_file(BOOTH_SCENE))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _slots_panel and _slots_panel.visible:
		get_viewport().set_input_as_handled()
		UITheme.play_back()
		_close_slots()
