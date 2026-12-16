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
##                "off_air_requires" flags). At the transmitter Jamie first sits back
##                down for one last thing on the air (three lines; naming the east wing
##                needs the Danny clues), then the man taps the glass once and Jamie
##                pulls the plug anyway. The clock stops, the dead phone rings to say
##                goodbye (Danny's words follow what Jamie said), porch lights come on
##                at dawn (more of them the higher the ratings), Jamie's own truck sits
##                under a year of leaves with a 1987 ticket on it, and the last shot
##                walks between the plain headstones, past Danny's, to Jamie's.
##
## Names and the host's name live in data/endings.json.

const ENDINGS_PATH := "res://data/endings.json"
const TITLE_SCENE := "res://scenes/main_menu.tscn"
const OUTSIDE_X := 2.45
## Where the man stands to tap on the glass while Jamie heads for the transmitter.
## The parking ticket under the truck's wiper, in the truck's own space (Outside/Pickup).
const TICKET_POS := Vector3(0.25, 1.22, 1.0)
const TICKET_ROT := Vector3(-55.0, 0.0, 4.0)
## Leaves on the truck: [position, rotation in degrees, scale] for the hood and the windshield.
const LEAVES := [[Vector3(0.0, 1.17, 1.75), Vector3(0, 20, 0), Vector3(0.62, 1, 0.62)], [Vector3(0.0, 1.21, 1.1), Vector3(0, 0, 0), Vector3(0.6, 1, 0.16)]]
const LEAF_LITTER := preload("res://art/models/leaf_litter.glb")
const GRAVE_FLOWERS := preload("res://art/models/grave_flowers.glb")
const TAP_FIGURE := {"pose": "glass", "pos": [-0.75, -2.72], "yaw": 8.0, "flip": false}
## The three things Jamie can say with the mic live for the last time. "needs":
## "danny" only shows once the Danny clues are found. Overridable in endings.json.
const LAST_WORDS := [
	{"id": "sleep", "text": "This is KVLT 1340, Coldwater. Go to sleep."},
	{"id": "danny", "needs": "danny", "text": "Danny Price is behind the east wing of Coldwater Elementary. Under the floor. Somebody go get him."},
	{"id": "goodnight", "text": "That's the end of the overnight. Goodnight, everybody."},
]

var booth: Node3D
var _data: Dictionary = {}
var _dawn_walk := false
var _done := false
var _layer: CanvasLayer
## Off the Air: what Jamie said on the air last ("" until then), and the choice in
## progress (a capture can fill in "id" to pick for it).
var _last_said := ""
var _broadcasting := false
var _choice := {"id": ""}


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
	if _broadcasting:
		return
	if _last_said.is_empty():
		_last_broadcast()
		return
	_off_air()


## The Danny clues: his calls (line 5 on night 2, the kid after that) went out on air
## on at least two nights, and the logbook was opened on night 3, where someone wrote
## "Danny Price, put on air".
func danny_clues() -> bool:
	var nights := 0
	for calls in [["line5_n2_a", "line5_n2_b", "line5_n2_c"], ["kid_n3_house", "kid_n3_window"], ["kid_n4"], ["kid_n5"]]:
		if calls.any(func(c): return GameState.has_flag("call:%s:aired" % c)):
			nights += 1
	return nights >= 2 and GameState.has_flag("opened:logbook:n3")


## The ratings share once it exists (GameState.rating); the middle of the road until then.
func share() -> float:
	var r = GameState.get("rating")
	return float(r) if r != null else 5.5


## "low" under 4.0, "high" over 7.0, "mid" between.
func share_tier() -> String:
	var r := share()
	return "low" if r < 4.0 else ("high" if r > 7.0 else "mid")


## Before the plug: back in the chair, the mic live one last time.
func _last_broadcast() -> void:
	_broadcasting = true
	booth.show_thought("Not yet. One last thing on the air.")
	await get_tree().create_timer(2.0).timeout
	booth.close_all_panels()
	booth._walk.sit_down()
	await get_tree().create_timer(1.0).timeout
	_last_said = await _choose_last_words()
	GameState.set_flag("last_words:" + _last_said)
	var text := ""
	for l in _data.get("last_words", LAST_WORDS):
		if l.get("id", "") == _last_said:
			text = l.get("text", "")
	await booth.dialogue.play([{"speaker": "host", "text": text}])
	await get_tree().create_timer(1.2).timeout
	booth.show_thought("That's it. Now the transmitter.")
	booth._tube.on_interact(&"back_door")   # up, facing the transmitter room, door open
	_broadcasting = false
	await get_tree().create_timer(2.5).timeout
	_tap_on_glass()


## A paper card with the lines Jamie could say. Resolves to the chosen id.
func _choose_last_words() -> String:
	_choice.id = ""
	var card := _paper_note("")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.get_child(0).queue_free()
	card.add_child(box)
	var head := Label.new()
	head.text = "The mic's live. Last thing on the air:"
	head.add_theme_font_override("font", UITheme.font_body)
	head.add_theme_font_size_override("font_size", 20)
	head.add_theme_color_override("font_color", UITheme.INK)
	box.add_child(head)
	var choice := _choice
	for l in _data.get("last_words", LAST_WORDS):
		if l.get("needs", "") == "danny" and not danny_clues():
			continue
		var id: String = l.get("id", "")
		var b := Button.new()
		b.text = "\"%s\"" % l.get("text", "")
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(372, 0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", UITheme.font_body)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func(): choice.id = id)
		box.add_child(b)
	var holder := _centered(card)
	_layer.add_child(holder)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UITheme.focus_first(box)
	while _choice.id == "":
		await get_tree().process_frame
	UITheme.play_select()
	holder.queue_free()
	return _choice.id


## On the way to the transmitter the blinds lift by themselves and he's at the glass:
## no call, no words, one tap. Jamie keeps walking.
func _tap_on_glass() -> void:
	booth.blinds.reopen_after = 0.0
	booth.blinds.set_closed(false)
	await get_tree().create_timer(1.0).timeout
	booth._place_figure(TAP_FIGURE)
	booth.get_node("Outside/Figure").visible = true
	await get_tree().create_timer(1.2).timeout
	_sfx("res://audio/sfx/glass_tap.wav", -4.0)
	await get_tree().create_timer(1.6).timeout
	if not _done:
		booth.show_thought("He tapped on the glass. ...Keep walking.")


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
	place_ticket()
	booth.get_node("Back/TubeGlow").visible = false
	booth.get_node("Outside/Figure").visible = false
	await get_tree().create_timer(2.5).timeout
	booth.show_thought("It's quiet. For the first time since I got here, it's really quiet.")
	await get_tree().create_timer(4.5).timeout
	# The clock stopped with the transmitter, at the minute the plug came out.
	var clock: Label = booth.clock_label
	var blink := create_tween().set_loops(3)
	blink.tween_property(clock, "modulate:a", 0.2, 0.35)
	blink.tween_property(clock, "modulate:a", 1.0, 0.35)
	booth.show_thought("The clock's stopped. %s." % clock.text)
	await get_tree().create_timer(4.0).timeout
	await _last_calls()
	_dawn(25.0)
	_porch_light()
	_town_lights(share_tier())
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
	var lines: Array = _data.get("last_calls", [
		{"speaker": "trucker", "text": "Evening, son. Reckon I'll take the long way home this time. Lake road."},
		{"speaker": "trucker", "text": "Marge left the porch light on. She always does."},
		{"speaker": "marge", "text": "He's home, honey. Took him long enough. Thank you for playing our song."},
	]).duplicate()
	# Danny's goodbye follows what Jamie said on the air.
	if _last_said == "danny":
		lines.append_array(_data.get("last_calls_told", [
			{"speaker": "kid", "text": "Jamie? You told. You finally told somebody."},
			{"speaker": "host", "text": "...Danny?"},
			{"speaker": "kid", "text": "I'm not cold anymore. Go home, Jamie. It's morning."}
		]))
	else:
		lines.append_array(_data.get("last_calls_stopped", [
			{"speaker": "kid", "text": "Jamie? You stopped. That's enough. That's enough for now."},
			{"speaker": "host", "text": "...Danny?"},
			{"speaker": "kid", "text": "Go home, Jamie. It's morning. Somebody will find me."}
		]))
	# With most of the town listening, everyone gets to say it.
	if share_tier() == "high":
		lines.append_array(_data.get("last_calls_high", [
			{"speaker": "static", "text": "Thank you, KVLT. Thank you for keeping us company."},
			{"speaker": "static", "text": "Shaft three, signing off. Goodnight, son."}
		]))
	await booth.dialogue.play(lines)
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


## Dawn over Coldwater, by how many were listening: low, only Marge's porch;
## mid, a few porch lights along Main Street; high, every porch, street by street,
## and the windows come up with them.
func _town_lights(tier: String) -> void:
	if tier == "low":
		return
	var town := booth.get_node("Outside/Town") as Node3D
	var houses: Array = town.get_children().filter(func(n): return String(n.name).begins_with("House") or String(n.name).begins_with("Bungalow"))
	houses.sort_custom(func(a, b): return (a as Node3D).position.z > (b as Node3D).position.z)
	if tier == "mid":
		houses = houses.slice(0, 3)
	var delay := 3.0
	for h in houses:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.8, 0.52)
		light.light_energy = 0.0
		light.omni_range = 7.0
		light.position = Vector3(0.0, 2.3, 3.6)
		(h as Node3D).add_child(light)
		var t := create_tween()
		t.tween_interval(delay)
		t.tween_property(light, "light_energy", 5.0, 2.5)
		delay += 1.6
	if tier == "high":
		var win := StandardMaterial3D.new()
		win.albedo_color = Color(1.0, 0.78, 0.5)
		win.emission_enabled = true
		win.emission = Color(1.0, 0.68, 0.32)
		win.emission_energy_multiplier = 0.0
		booth._override_surfaces(town, "DA_town_window", win)
		create_tween().tween_property(win, "emission_energy_multiplier", 1.6, delay + 3.0)


## Jamie's truck after a long time parked: leaves drifted on the hood and the
## windshield, and a parking ticket tucked under the wiper.
func place_ticket() -> void:
	var truck := booth.get_node("Outside/Pickup") as Node3D
	if truck.has_node("Ticket"):
		return
	for l in LEAVES:
		var leaves := LEAF_LITTER.instantiate() as Node3D
		leaves.position = l[0]
		leaves.rotation_degrees = l[1]
		leaves.scale = l[2]
		truck.add_child(leaves)
	var t := Node3D.new()
	t.name = "Ticket"
	t.position = TICKET_POS
	t.rotation_degrees = TICKET_ROT
	truck.add_child(t)
	var paper := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.24)
	paper.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.8, 0.62)
	m.roughness = 0.95
	paper.material_override = m
	t.add_child(paper)
	var l := Label3D.new()
	l.text = "CITY OF COLDWATER\nPARKING CITATION\n\nOCT 19 1987\nKVLT LOT"
	l.font_size = 22
	l.pixel_size = 0.0011
	l.modulate = Color(0.25, 0.08, 0.06)
	l.outline_size = 0
	l.position = Vector3(0, 0, 0.002)
	l.shaded = true
	l.double_sided = false
	t.add_child(l)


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
	booth.show_thought("Leaves all over the windshield. Like it's been parked there for years.")
	await get_tree().create_timer(4.5).timeout
	booth.show_thought("A ticket under the wiper. October 19th, 1987.")
	await get_tree().create_timer(4.5).timeout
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
		# Somebody went and got him: fresh flowers at the foot of Danny's stone.
		if who == "DANNY PRICE" and (_last_said == "danny" or GameState.has_flag("last_words:danny")):
			var fl := GRAVE_FLOWERS.instantiate() as Node3D
			fl.position = Vector3(0.05, 0.0, 0.34)
			fl.rotation_degrees = Vector3(0, 70, 0)
			fl.add_to_group(&"carved")
			stone.add_child(fl)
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
