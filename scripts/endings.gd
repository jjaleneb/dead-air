class_name Endings
extends Node
## The two endings, played out in the booth on the final night.
##
##   SIGN OFF     The shift simply ends at 5 AM. The manager's note says the job is
##                yours for good, and while you tune the dial you hear your own voice
##                in the static. (Default: you kept the station on the air.)
##
##   OFF THE AIR  Everyone got what they were waiting for (the night file's
##                "off_air_requires" flags), and you go to the transmitter and pull the
##                plug. The station goes quiet, dawn comes up, you walk out to the
##                empty lot, and the town's names are read off a gravestone, ending
##                with yours.
##
## Names and the host's name live in data/endings.json.

const ENDINGS_PATH := "res://data/endings.json"
const TITLE_SCENE := "res://scenes/main_menu.tscn"
const OUTSIDE_X := 2.45

var booth: Node3D
var _data: Dictionary = {}
var _dawn_walk := false
var _done := false
var _layer: CanvasLayer


func _ready() -> void:
	var f := FileAccess.open(ENDINGS_PATH, FileAccess.READ)
	if f:
		_data = JSON.parse_string(f.get_as_text())
	_layer = CanvasLayer.new()
	_layer.layer = 50          # above the HUD and the shift overlay
	add_child(_layer)


# ---------------------------------------------------------------- off the air

## Called when the player clicks the transmitter on the final night.
func try_pull_plug() -> void:
	for req in booth.director.data.get("off_air_requires", []):
		var flags: Array = req.get("any", [req.get("flag", "")])
		if not flags.any(func(fl): return GameState.has_flag(fl)):
			booth.show_thought(req.get("missing", "Not yet."))
			return
	_off_air()


func _off_air() -> void:
	if _done:
		return
	_done = true
	GameState.set_flag("ending:off_air")
	if not booth.capturing:
		GameState.save_game()
	var director: NightDirector = booth.director
	director.running = false             # no more calls, no 5 AM
	booth.broadcast.enabled = false      # silence doesn't count against you now
	booth.broadcast.cut_power()
	booth.phone.powered = false
	booth.phone.drop_waiting_calls()
	booth.close_all_panels()
	_sfx("res://audio/sfx/breaker_lever.wav", 0.0)
	await get_tree().create_timer(0.25).timeout
	_sfx("res://audio/sfx/power_down.wav", -2.0)
	booth._job._lights(false)            # every light the station powers goes out
	booth.get_node("Back/TubeGlow").visible = false
	booth.get_node("Outside/Figure").visible = false
	await get_tree().create_timer(2.5).timeout
	booth.show_thought("It's quiet. For the first time since I got here, it's really quiet.")
	_dawn(25.0)
	await get_tree().create_timer(6.0).timeout
	booth.show_thought("The sky's getting light. I can go home now.")
	_dawn_walk = true


## Fades the night into a grey-pink dawn over `seconds`.
func _dawn(seconds: float) -> void:
	var moon: DirectionalLight3D = booth.get_node("Moonlight")
	var env: Environment = booth.get_node("WorldEnvironment").environment
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	t.tween_property(moon, "light_color", Color(1.0, 0.78, 0.66), seconds)
	t.tween_property(moon, "light_energy", 0.9, seconds)
	t.tween_property(env, "ambient_light_energy", 0.9, seconds)
	t.tween_property(env, "volumetric_fog_albedo", Color(0.95, 0.85, 0.82), seconds)
	if sky:
		t.tween_property(sky, "sky_top_color", Color(0.36, 0.42, 0.58), seconds)
		t.tween_property(sky, "sky_horizon_color", Color(0.92, 0.66, 0.55), seconds)
		t.tween_property(sky, "ground_horizon_color", Color(0.45, 0.38, 0.36), seconds)
	var lamp := booth.get_node_or_null("Outside/StreetLamp") as Light3D
	if lamp:
		lamp.visible = false


func _process(_delta: float) -> void:
	if not _dawn_walk:
		return
	var walker: Walker = booth._walk.walker
	if walker and walker.global_position.x > OUTSIDE_X:
		_dawn_walk = false
		_leave()


func _leave() -> void:
	booth.show_thought("My car's the only one left in the lot. I don't remember the last time I drove it.")
	await get_tree().create_timer(4.0).timeout
	var black := _black()
	await create_tween().tween_property(black, "modulate:a", 1.0, 2.5).finished
	if booth._walk.walker:
		booth._walk.walker.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	await _gravestone(black)
	_end_card("OFF THE AIR", "The town is put to rest.")


func _gravestone(black: ColorRect) -> void:
	# The memorial stands in the cemetery on the east hill. Carve the names onto its
	# polished panel, cut to the cemetery camera, and lift the black.
	var cem: Node3D = booth.get_node("Cemetery")
	var cam: Camera3D = cem.get_node("Camera")
	_carve_names(cem.get_node("Names"))
	booth.get_node("HUD").hide()
	cam.current = true
	var start := cam.transform
	await create_tween().tween_property(black, "modulate:a", 0.0, 3.0).finished
	# A slow walk in through the mist, then down the names to the last one: yours.
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(cam, "position", Vector3(3.2, 2.35, 0.0), 9.0)
	t.parallel().tween_property(cam, "rotation_degrees:x", -4.0, 9.0)
	t.tween_property(cam, "position", Vector3(2.3, 1.8, 0.0), 8.0)
	t.parallel().tween_property(cam, "rotation_degrees:x", -6.0, 8.0)
	t.tween_property(cam, "position", Vector3(1.15, 1.0, 0.0), 9.0)
	t.parallel().tween_property(cam, "rotation_degrees:x", -8.0, 9.0)
	await t.finished
	await get_tree().create_timer(4.0).timeout
	await create_tween().tween_property(black, "modulate:a", 1.0, 2.5).finished
	cam.transform = start


## Carves the town's names into the memorial panel (about 1.9 m wide and 2 m tall,
## its bottom 0.73 m off the ground): a heading, two columns of names, and the host's
## name alone at the bottom.
func _carve_names(root: Node3D) -> void:
	for c in root.get_children():
		c.queue_free()
	var names: Array = _data.get("names", [])
	_label3d(root, "IN MEMORY OF\nTHE PEOPLE OF COLDWATER", Vector3(0, 2.62, 0), 0.0034, 44)
	_label3d(root, _data.get("date_line", "WHO NEVER WOKE UP"), Vector3(0, 2.4, 0), 0.0024, 34)
	var half := int(ceil(names.size() / 2.0))
	for col in 2:
		var part := names.slice(col * half, (col + 1) * half)
		var lines := PackedStringArray()
		for n in part:
			lines.append(String(n).to_upper())
		var l := _label3d(root, "\n".join(lines), Vector3(-0.47 + col * 0.94, 1.62, 0), 0.0019, 30)
		l.line_spacing = 6.0
	_label3d(root, "~", Vector3(0, 1.0, 0), 0.003, 40)
	_label3d(root, String(_data.get("host_name", "THE NIGHT HOST")).to_upper(), Vector3(0, 0.86, 0), 0.0032, 46)


func _label3d(root: Node3D, text: String, pos: Vector3, px: float, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos + Vector3(0, 0, 0.004)
	l.pixel_size = px
	l.font = UITheme.font_title
	l.font_size = size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Cut into polished granite: pale, dusty letters with a dark lower lip.
	l.modulate = Color(0.78, 0.76, 0.72)
	l.outline_modulate = Color(0.04, 0.04, 0.045, 0.9)
	l.outline_size = 6
	l.shaded = true
	l.double_sided = false
	root.add_child(l)
	return l


func _carved(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 440
	l.add_theme_font_override("font", UITheme.font_title)
	l.add_theme_font_size_override("font_size", size)
	# Cut into the stone: dark letters with a pale lower edge.
	l.add_theme_color_override("font_color", Color(0.13, 0.12, 0.12))
	l.add_theme_color_override("font_shadow_color", Color(0.55, 0.54, 0.52, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


# ---------------------------------------------------------------- sign off

## Called at 5 AM on the final night instead of the shop.
func sign_off() -> void:
	if _done:
		return
	_done = true
	GameState.set_flag("ending:sign_off")
	if not booth.capturing:
		GameState.save_game()
	booth.broadcast.enabled = false
	booth.close_all_panels()
	booth.overlay.hide()
	# The manager's note, on paper, left on the desk.
	var note := _paper_note(_data.get("manager_note",
			"Good work this week.\n\nThe overnight slot is yours. Same time tomorrow night, and every night after that.\n\nThey're all counting on you.\n\n- Management"))
	var holder := _centered(note)
	_layer.add_child(holder)
	booth.show_thought("A note. It wasn't here at midnight.")
	await _wait_for_click(9.0)
	holder.queue_free()
	# The last shot: tune the dial, and hear your own voice in the static.
	booth.camera.lock_angles(44.0, 4.0)
	var hiss := _sfx("res://audio/sfx/am_static.wav", -14.0)
	create_tween().tween_property(hiss, "volume_db", -4.0, 6.0)
	booth.show_thought("Just checking the dial before I go.")
	await get_tree().create_timer(2.5).timeout
	await booth.dialogue.play([
		{"speaker": "echo", "text": "...KVLT 1340. You're on the air. Where are you calling from?", "eerie": true},
		{"speaker": "echo", "text": "...the booth. I'm calling from the booth.", "eerie": true},
		{"speaker": "echo", "text": "...I'll be here tomorrow night. And the night after.", "eerie": true}
	])
	var black := _black()
	await create_tween().tween_property(black, "modulate:a", 1.0, 3.0).finished
	create_tween().tween_property(hiss, "volume_db", -60.0, 4.0)
	_end_card("SIGN OFF", "The station stays on the air.")


# ---------------------------------------------------------------- shared

func _end_card(title: String, line: String) -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	box.modulate.a = 0.0
	_layer.add_child(_centered(box))
	var t := UITheme.title(title, 54)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := Label.new()
	sub.text = line
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.style_osd(sub, 18)
	box.add_child(sub)
	var count := Label.new()
	count.text = "ENDING %s OF 2" % ("1" if title == "SIGN OFF" else "2")
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.style_note(count, 14)
	box.add_child(count)
	await create_tween().tween_property(box, "modulate:a", 1.0, 2.0).finished
	await _wait_for_click(10.0)
	get_tree().change_scene_to_file(TITLE_SCENE)


func _black() -> ColorRect:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.modulate.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(black)
	return black


func _paper_note(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.88, 0.83, 0.7)
	paper.border_color = Color(0.45, 0.35, 0.25)
	paper.set_border_width_all(2)
	paper.set_content_margin_all(34)
	p.add_theme_stylebox_override("panel", paper)
	p.custom_minimum_size = Vector2(440, 0)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 372
	l.add_theme_font_override("font", UITheme.font_body)
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", UITheme.INK)
	p.add_child(l)
	return p


func _centered(child: Control) -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(child)
	return c


func _wait_for_click(timeout: float) -> void:
	var t := 0.0
	while t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.0 and (Input.is_action_just_pressed("ui_accept") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			return


func _sfx(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = &"SFX"
	p.volume_db = db
	add_child(p)
	p.play()
	return p
