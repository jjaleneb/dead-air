class_name PlaytestBot
extends Node
## Plays a whole night by itself, fast, for testing. Turned on from
## _captures/request.json with "playtest": {"style": "perfect", "time_scale": 6}.
## Styles: perfect (does every duty, keeps line 5 and the static off the air),
## truth (the same, but airs everything), careless (lets calls ring out, plays a
## record only now and then). At 5 AM it writes the night's ratings to
## _captures/playtest.txt and stops, leaving the game open so the output can be read.

var booth: Node
var style := "perfect"
var _tick := 0.0
var _talk := 0.0


func setup(b: Node, settings: Dictionary) -> void:
	booth = b
	style = String(settings.get("style", "perfect"))
	Engine.time_scale = float(settings.get("time_scale", 6.0))
	print("PLAYTEST start night %d style %s rating %.2f" % [GameState.night, style, GameState.rating])
	booth.director.shift_ended.connect(_on_shift_ended, CONNECT_DEFERRED)
	booth.director.power_cut.connect(_fix_later.bind("power"))
	booth.director.tube_blown.connect(_fix_later.bind("tube"))


# the walk out to the pole or the transmitter takes a while, so fix it after a delay
# (game time, so it scales with time_scale like a player's walk would)

func _fix_later(what: String) -> void:
	await get_tree().create_timer(35.0).timeout
	if booth == null:
		return
	print("PLAYTEST fixed ", what)
	if what == "power":
		booth._job._restore()
	else:
		booth._tube._install()


func _process(delta: float) -> void:
	if booth == null or not booth.director.running:
		return

	# the dialogue box moves on about once a real second

	_talk += delta / Engine.time_scale
	if booth.dialogue.is_active():
		if _talk > 0.25:
			_talk = 0.0
			booth.dialogue._advance()
		return
	_tick += delta / Engine.time_scale
	if _tick < 0.2:
		return
	_tick = 0.0
	_phones()
	_duties()
	_records()


func _phones() -> void:
	var phone = booth.phone
	for i in phone.states.size():
		if phone.states[i] != phone.LineState.RINGING:
			continue
		var cd: Dictionary = phone.calls[i] if phone.calls[i] else {}
		var spooky: bool = cd.get("speaker", "") in ["line5", "kid", "static"]
		match style:
			"careless":
				return
			"perfect":
				if cd.get("contest", false) and not cd.get("contest_winner", false):
					phone.hang_up(i)   # count the rings: only the seventh goes on air
				elif spooky:
					phone.hang_up(i)
				else:
					phone.put_on_air(i)
			_:
				phone.put_on_air(i)
		return


func _duties() -> void:
	if style == "careless":
		return
	var plog = booth.program_log
	var now: float = plog.now_minutes()
	for t in plog.tasks:
		if t.status != "pending":
			continue
		var w: Vector2 = plog.window(t)
		if now < w.x or now > w.y:
			continue
		match t.get("type", ""):
			"station_id":
				booth._on_interacted(&"board")
			"sponsor":
				if booth.broadcast.content != booth.broadcast.Content.AD:
					booth.broadcast.play_ad(booth._find(booth.ads, t.get("ad", "")))

	# read every bulletin, except the true one unless we're telling the truth

	var wire = booth.wire_panel.wire
	for b in wire.bulletins.duplicate():
		if b.get("read", false):
			continue
		if b.get("truth", false) and style == "perfect":
			continue
		wire.read_on_air(b)


func _records() -> void:
	var bc = booth.broadcast
	if bc.content != bc.Content.NONE or bc.caller_on_air():
		return
	if style == "careless" and randf() < 0.7:
		return

	# a sponsor spot that's due goes before the next record

	if style != "careless":
		var plog = booth.program_log
		var now: float = plog.now_minutes()
		for t in plog.tasks:
			var w: Vector2 = plog.window(t)
			if t.status == "pending" and t.get("type", "") == "sponsor" and now >= w.x and now <= w.y:
				if bc.play_ad(booth._find(booth.ads, t.get("ad", ""))):
					return

	# a waiting request first, else anything

	var pick := {}
	for r in booth.requests:
		if r.status == "waiting":
			for s in booth.songs:
				if booth._request_matches(r, s):
					pick = s
					break
		if not pick.is_empty():
			break
	if pick.is_empty():
		pick = booth.songs.pick_random()
	bc.play_song(pick, true)


func _on_shift_ended(_n: int) -> void:
	var lines := PackedStringArray()
	for k in GameState.rating_tonight:
		lines.append("%s x%d %+.2f" % [k, GameState.rating_tonight[k].count, GameState.rating_tonight[k].points])
	print("PLAYTEST end night %d style %s rating %.2f | %s" % [GameState.night, style, GameState.rating, ", ".join(lines)])
	Engine.time_scale = 1.0
	var f := FileAccess.open("res://_captures/playtest.txt", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open("res://_captures/playtest.txt", FileAccess.WRITE)
	f.seek_end()
	f.store_line("night %d %s: %.2f | %s" % [GameState.night, style, GameState.rating, ", ".join(lines)])
	f.close()
	booth = null
