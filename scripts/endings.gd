class_name Endings
extends Node
## The two endings, played out in the booth on the final night.
##
##   SIGN OFF     The shift ends at 5 AM, but morning never comes. The manager's note
##                says the job is yours for good, the blinds open by themselves and he
##                waves from under the streetlight, the clock goes back to midnight, you
##                hear your own voice in the static, and the logbook fills itself in,
##                night after night. (Default: you kept the station on the air.)
##
##   OFF THE AIR  Everyone got what they were waiting for (the night file's
##                "off_air_requires" flags), and you go to the transmitter and pull the
##                plug. The dead phone lights up one last time to say goodbye, Marge's
##                porch light comes on as dawn breaks, there's no grey car in the lot,
##                and the last shot walks between two rows of plain headstones to a new
##                one at the end: yours.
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
	booth.ambience.enabled = false       # no more knocks or footsteps: he's gone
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
	await get_tree().create_timer(5.0).timeout
	await _last_calls()
	_dawn(25.0)
	_porch_light()
	await get_tree().create_timer(8.0).timeout
	booth.show_thought("The sky's getting light. I can go home now.")
	_dawn_walk = true


## With the power off, the phone rings anyway, once, and they all say goodbye.
func _last_calls() -> void:
	var ring := _sfx("res://audio/sfx/phone_ring.wav", -9.0)
	await get_tree().create_timer(2.2).timeout
	ring.stop()
	booth.show_thought("The phone. There's no power to the phone.")
	await get_tree().create_timer(2.5).timeout
	var hiss := _sfx("res://audio/sfx/am_static.wav", -26.0)
	await booth.dialogue.play(_data.get("last_calls", [
		{"speaker": "trucker", "text": "Evening, son. Reckon I'll take the long way home this time. Lake road."},
		{"speaker": "trucker", "text": "Marge left the porch light on. She always does."},
		{"speaker": "marge", "text": "He's home, honey. Took him long enough. Thank you for playing our song."},
		{"speaker": "kid", "text": "Jamie? You told. You finally told somebody."},
		{"speaker": "host", "text": "...Danny?"},
		{"speaker": "kid", "text": "I'm not cold anymore. Go home, Jamie. It's morning."}
	]))
	create_tween().tween_property(hiss, "volume_db", -60.0, 3.0).finished.connect(hiss.queue_free)
	await get_tree().create_timer(2.0).timeout


## The house across the lot is dead on the last night; its porch light comes on
## anyway as the sun comes up, and stays on for Jamie's walk out to the lot.
func _porch_light() -> void:
	var porch := booth.get_node_or_null("Outside/House/PorchLight") as OmniLight3D
	if porch == null:
		return
	porch.light_energy = 0.0
	porch.visible = true
	var t := create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(porch, "light_energy", 6.0, 6.0)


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
	booth.show_thought("Marge's porch light is on. Ray made it home.")
	await get_tree().create_timer(4.5).timeout
	booth.show_thought("No grey car in the lot. Just mine.")
	await get_tree().create_timer(4.0).timeout
	booth.show_thought("I don't remember the last time I drove it.")
	await get_tree().create_timer(3.5).timeout
	var black := _black()
	await create_tween().tween_property(black, "modulate:a", 1.0, 2.5).finished
	if booth._walk.walker:
		booth._walk.walker.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.5).timeout
	await _cemetery(black)
	_end_card("OFF THE AIR", "Coldwater finally gets some sleep.")


func _cemetery(black: ColorRect) -> void:
	# The cemetery on the east hill at dawn: a slow walk up the path between the two
	# rows of plain stones, one name each, to the new stone at the end.
	var cem: Node3D = booth.get_node("Cemetery")
	var cam: Camera3D = cem.get_node("Camera")
	_carve_names(cem.get_node("Names"))
	booth.get_node("HUD").hide()
	cam.current = true
	var start := cam.transform
	cam.position = Vector3(10.5, 1.45, 0.0)
	cam.rotation_degrees = Vector3(-6.0, 90.0, 0.0)
	await create_tween().tween_property(black, "modulate:a", 0.0, 3.0).finished
	# Up the path at walking pace, glancing left and right at the names.
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(cam, "position:x", 0.4, 26.0)
	var look := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for yaw in [90.0, 112.0, 70.0, 108.0, 74.0, 90.0]:
		look.tween_property(cam, "rotation_degrees:y", yaw, 26.0 / 6.0)
	await t.finished
	# Then down, to the one at the end.
	var down := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	down.tween_property(cam, "position", Vector3(-1.2, 1.2, 0.0), 7.0)
	down.parallel().tween_property(cam, "rotation_degrees", Vector3(-20.0, 90.0, 0.0), 7.0)
	await down.finished
	await get_tree().create_timer(5.0).timeout
	await create_tween().tween_property(black, "modulate:a", 1.0, 3.0).finished
	cam.transform = start


## Cuts a name into each of the plain headstones along the path (Stone0, Stone1, ...),
## and the host's name into the new one at the end (StoneLast).
func _carve_names(root: Node3D) -> void:
	for c in root.get_tree().get_nodes_in_group(&"carved"):
		c.queue_free()
	var names: Array = _data.get("names", [])
	var date: String = _data.get("stone_date", "OCTOBER 1987")
	var i := 0
	for stone in root.get_children():
		if not String(stone.name).begins_with("Stone") or stone.name == "StoneLast":
			continue
		if i >= names.size():
			stone.visible = false
			continue
		var parts := String(names[i]).split(",", false, 1)
		var who := parts[0].strip_edges().to_upper()
		var l := _label3d(stone, who, Vector3(0, 0.66, 0.075), 0.0016, 30)
		l.width = 280.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if parts.size() > 1:
			_label3d(stone, parts[1].strip_edges().to_upper(), Vector3(0, 0.5, 0.075), 0.0012, 26)
		_label3d(stone, date, Vector3(0, 0.36, 0.075), 0.0011, 26)
		i += 1
	var last := root.get_node_or_null("StoneLast") as Node3D
	if last:
		var host := String(_data.get("host_name", "THE NIGHT HOST")).to_upper()
		_label3d(last, host, Vector3(0, 0.62, 0.052), 0.0018, 34)
		_label3d(last, _data.get("host_line", "NIGHT HOST\nKVLT 1340"), Vector3(0, 0.42, 0.052), 0.0012, 26)
		_label3d(last, date, Vector3(0, 0.24, 0.052), 0.0011, 26)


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
	l.add_to_group(&"carved")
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
	booth.director.running = false      # the clock stops at five... for now
	booth.ambience.enabled = false
	booth.broadcast.enabled = false
	booth.close_all_panels()
	booth.overlay.hide()
	booth.show_thought("Five o'clock. That's the shift.")
	await get_tree().create_timer(3.0).timeout
	# The manager's note, on paper, left on the desk.
	var note := _paper_note(_data.get("manager_note",
			"Good work this week.\n\nThe overnight slot is yours. Same time tomorrow night, and every night after that.\n\nThey're all counting on you.\n\n- Management"))
	var holder := _centered(note)
	_layer.add_child(holder)
	booth.show_thought("A note. It wasn't here at midnight.")
	await _wait_for_click(12.0)
	holder.queue_free()
	# The blinds open on their own, and he's out under the streetlight, waving.
	booth.camera.lock_angles(0.0, 3.0)
	booth.blinds.reopen_after = 0.0
	booth.blinds.set_closed(false)
	var fig := booth.get_node("Outside/Figure") as Node3D
	booth._place_figure({"pose": "glass", "pos": [2.1, -6.0], "yaw": -16.0})
	fig.visible = true
	await get_tree().create_timer(1.6).timeout
	booth.show_thought("...I didn't touch them.")
	await get_tree().create_timer(3.2).timeout
	booth.show_thought("He's under the streetlight. Waving. He waved like that outside the school.")
	await get_tree().create_timer(4.5).timeout
	booth.blinds.set_closed(true)
	await get_tree().create_timer(1.2).timeout
	fig.visible = false
	# Morning doesn't come. The clock goes back to midnight.
	booth.director.clock_changed.emit("12:00 AM")
	_sfx("res://audio/sfx/numbers_chime.wav", -10.0)
	booth.show_thought("The clock says midnight. It was five a second ago.")
	await get_tree().create_timer(3.8).timeout
	booth.show_thought("Same time tomorrow night. That's what the note said.")
	await get_tree().create_timer(3.2).timeout
	# Tune the dial, and hear your own voice in the static.
	booth.camera.lock_angles(44.0, 4.0)
	var hiss := _sfx("res://audio/sfx/am_static.wav", -14.0)
	create_tween().tween_property(hiss, "volume_db", -4.0, 6.0)
	booth.show_thought("Just checking the dial.")
	await get_tree().create_timer(2.5).timeout
	await booth.dialogue.play(_data.get("sign_off_static", [
		{"speaker": "echo", "text": "...KVLT 1340. You're on the air. Where are you calling from?", "eerie": true},
		{"speaker": "echo", "text": "...the booth. I'm calling from the booth.", "eerie": true},
		{"speaker": "host", "text": "Who is this?"},
		{"speaker": "echo", "text": "...it's Jamie. It's always been Jamie. Keep the music playing.", "eerie": true},
		{"speaker": "echo", "text": "...I'll be here tomorrow night. And the night after.", "eerie": true}
	]))
	create_tween().tween_property(hiss, "volume_db", -22.0, 3.0)
	# The logbook fills itself in, night after night, in your handwriting.
	await _endless_logbook()
	var black := _black()
	await create_tween().tween_property(black, "modulate:a", 1.0, 3.0).finished
	create_tween().tween_property(hiss, "volume_db", -60.0, 4.0)
	_end_card("SIGN OFF", "The station stays on the air.")


func _endless_logbook() -> void:
	var lines := PackedStringArray()
	for n in [6, 7, 8, 9, 10, 11, 12, 13]:
		lines.append("Night %d.  12:00 AM.  On the air. Everything normal." % n)
	lines.append("...")
	for n in [364, 365, 366]:
		lines.append("Night %d.  12:00 AM.  On the air. Everything normal." % n)
	lines.append("...")
	lines.append("Night 2,191.  12:00 AM.  On the air. Everything normal.")
	lines.append("")
	lines.append("    - J. Ward, Overnights")
	var page := _paper_note("\n".join(lines))
	page.custom_minimum_size.x = 620
	var label := page.get_child(0) as Label
	label.custom_minimum_size.x = 552
	label.add_theme_font_size_override("font_size", 17)
	label.visible_ratio = 0.0
	var holder := _centered(page)
	_layer.add_child(holder)
	var scratch := _sfx("res://audio/sfx/teletype.wav", -22.0)
	await create_tween().tween_property(label, "visible_ratio", 1.0, 9.0).finished
	scratch.stop()
	await _wait_for_click(6.0)
	holder.queue_free()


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
