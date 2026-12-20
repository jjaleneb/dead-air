class_name Broadcast
extends Node
## Tracks what is going out over the air right now: a song, an ad, the host
## talking, a caller, or nothing at all (dead air). Runs the dead-air meter on
## the desk and breaks the "no dead air" rule when silence lasts too long.

enum Content { NONE, SONG, AD, TALK }

## A record went on (requests check which one).
signal song_started(song: Dictionary)
signal now_playing_changed(text: String)
signal dead_air_limit_reached
## An ad played all the way through; `amount` is what it paid (0 if already paid tonight).
signal ad_completed(ad: Dictionary, amount: int)
signal ad_jammed
signal ad_lost(ad: Dictionary)
## A record went straight into the next one with no gap (a clean segue).
signal segued
## The host read a station ID on the air.
signal station_id_read

const STATION_ID := [
	{ "speaker": "host", "text": "You're listening to KVLT 1340 AM, the Voice of the Valley." },
	{ "speaker": "host", "text": "It's {time}. Stay with us." },
]
## Songs and ads without their own "file" fall back to the placeholder tape;
## ads are sped up so they sound different from songs.
const AD_PITCH := 1.4
## A record that starts within this many milliseconds of the last one ending is a segue.
const SEGUE_MS := 2000
var _song_ended_ms := -1
## Record surface noise under every song, and an occasional skip, so any song
## (even a clean modern recording) sounds like it's coming off old vinyl.
const CRACKLE_PATH := "res://audio/sfx/vinyl_crackle.wav"
const SKIP_PATH := "res://audio/sfx/record_skip.wav"
const CRACKLE_DB := -10.0
## Seconds between skips while a song plays (random in this range).
const SKIP_EVERY := Vector2(35.0, 80.0)

@export var phone: PhoneSystem
@export var dialogue: DialogueBox
@export var music: AudioStreamPlayer
@export var meter_bar: MeshInstance3D

## Set by the booth when the shift starts; no dead air is counted before that.
var enabled: bool = false
var dead_air_limit: float = 15.0
var dead_air: float = 0.0
var content: Content = Content.NONE

## Tonight's ad difficulty, from the night file's "ads" block (see apply_ad_settings).
var pay_multiplier: float = 1.0
var length_multiplier: float = 1.0
var jam_chance: float = 0.0
var jam_window: float = 5.0
## True while a cart is jammed and waiting for the player to fix it.
var jammed: bool = false

var _ad: Dictionary = {}
var _jam_at: float = -1.0      # seconds left on the ad when it will jam; -1 = it won't
var _jam_timer: float = 0.0
var _paid_tonight: Dictionary = {}

var _title: String = ""
var _remaining: float = 0.0
var _placeholder: AudioStream
var _crackle: AudioStreamPlayer
var _skip: AudioStreamPlayer
var _skip_in: float = 0.0
var _song: Dictionary = {}
var _broke_rule: bool = false
var _last_text: String = ""
var _meter_mat: StandardMaterial3D
var _bar_width: float = 0.44
var _bar_x: float = 0.0
var _blink: float = 0.0
## A caller put on air during a song: the record dips under the caller and keeps
## playing quietly in the background, then comes back up when the call ends.
## (Ads still get cut.)
const DUCK_TIME := 1.2
## How loud the record stays under a caller (0..1 of its normal volume).
const DUCK_LEVEL := 0.22
var _ducked := false
var _duck := 1.0               # 0..1, multiplies the music volume
var _duck_tween: Tween
var _base_db := 0.0

# per-record loudness fix ("gain_db" in songs.json / ads.json), so every record
# plays at about the same level

var _item_db := 0.0

## The record player's pause button: the needle is lifted, nothing goes out
## (counts as dead air), and the song picks up where it left off.
var paused := false
## "Queue next": a record waiting to go on as soon as the current one ends.
var queued: Dictionary = {}
signal queue_changed(song: Dictionary)

## Night 5: everything that goes out sounds wrong (see set_warped).
var warped := false
var _warp_t := 0.0
const WARP_TAG := "DA_warp"


func _ready() -> void:
	_placeholder = music.stream
	_base_db = music.volume_db
	_crackle = _make_player(CRACKLE_PATH, CRACKLE_DB)
	_crackle.finished.connect(_on_crackle_finished)
	_skip = _make_player(SKIP_PATH, -6.0)
	_meter_mat = StandardMaterial3D.new()
	_meter_mat.emission_enabled = true
	meter_bar.material_override = _meter_mat
	_bar_x = meter_bar.position.x
	if meter_bar.mesh is BoxMesh:
		_bar_width = (meter_bar.mesh as BoxMesh).size.x
	phone.line_changed.connect(_on_line_changed)
	music.finished.connect(_on_music_finished)


# ---------- what the player can put on air ----------

func play_song(song: Dictionary, from_queue: bool = false) -> bool:
	if caller_on_air() and not from_queue:
		return false
	var stream := _stream_for(song)
	# A real recording plays to its end; the placeholder tape loops for "length".
	var length := stream.get_length() if stream != _placeholder else float(song.get("length", 45))
	_start(Content.SONG, "%s  -  %s" % [song.get("title", "?"), song.get("artist", "?")],
			length, 1.0, stream)
	_song = song
	_crackle.play()
	_skip_in = randf_range(SKIP_EVERY.x, SKIP_EVERY.y) * (0.35 if warped else 1.0)
	if caller_on_air():   # a queued record dropping in under a caller starts low
		_duck_song(true)
	GameState.record_song(song.get("id", ""))
	# Within two seconds of the last record ending: a clean segue.
	if _song_ended_ms >= 0 and Time.get_ticks_msec() - _song_ended_ms <= SEGUE_MS:
		segued.emit()
	_song_ended_ms = -1
	song_started.emit(song)
	return true


## Pause / resume the record on the turntable. Returns the new paused state.
func toggle_pause() -> bool:
	if content != Content.SONG:
		paused = false
		return false
	paused = not paused
	music.stream_paused = paused
	_crackle.stream_paused = paused
	return paused


func queue_song(song: Dictionary) -> void:
	queued = song
	queue_changed.emit(queued)


func clear_queue() -> void:
	queued = {}
	queue_changed.emit(queued)


func now_song() -> Dictionary:
	return _song


## The record left to play, in seconds (0 if nothing's on).
func remaining() -> float:
	return _remaining if content in [Content.SONG, Content.AD] else 0.0


## F3 (skip 30 s): the record jumps ahead with the clock.
func skip_ahead(seconds: float) -> void:
	if content != Content.SONG:
		return
	_remaining -= seconds
	if _remaining <= 0.0:
		_finish()
		return
	if music.stream != _placeholder and music.playing:
		music.seek(minf(music.get_playback_position() + seconds, music.stream.get_length() - 0.5))


## Night 5: the Music bus gets a distortion, a lowpass that swallows the top end
## and a slow wobble on the turntable's speed; records skip far more often.
func set_warped(on: bool) -> void:
	warped = on
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0:
		return
	for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, i).resource_name.begins_with(WARP_TAG):
			AudioServer.remove_bus_effect(bus, i)
	if not on:
		music.pitch_scale = 1.0
		return
	var dist := AudioEffectDistortion.new()
	dist.resource_name = WARP_TAG + "_dist"
	dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
	dist.drive = 0.62
	dist.pre_gain = 4.0
	dist.post_gain = -7.0
	dist.keep_hf_hz = 3000.0
	AudioServer.add_bus_effect(bus, dist)
	var chorus := AudioEffectChorus.new()   # a seasick double of the record
	chorus.resource_name = WARP_TAG + "_chorus"
	chorus.voice_count = 2
	chorus.dry = 0.7
	chorus.wet = 0.55
	AudioServer.add_bus_effect(bus, chorus)
	var lp := AudioEffectLowPassFilter.new()
	lp.resource_name = WARP_TAG + "_lp"
	lp.cutoff_hz = 1900.0
	lp.resonance = 0.8
	AudioServer.add_bus_effect(bus, lp)


func _exit_tree() -> void:
	if warped:
		set_warped(false)   # the bus outlives this scene (menu, next night)


func apply_ad_settings(settings: Dictionary) -> void:
	pay_multiplier = float(settings.get("pay_multiplier", 1.0))
	length_multiplier = float(settings.get("length_multiplier", 1.0))
	jam_chance = float(settings.get("jam_chance", 0.0))
	jam_window = float(settings.get("jam_window", 5.0))
	if GameState.owns("fresh_carts"):
		jam_chance *= 0.5


func play_ad(ad: Dictionary) -> bool:
	if caller_on_air() or song_playing():
		return false
	var length := float(ad.get("length", 15)) * length_multiplier
	var stream := _stream_for(ad)
	# Later nights stretch the spots: the jingle loops until the time is up.
	_start(Content.AD, "AD: %s" % ad.get("title", "?"), length,
			AD_PITCH if stream == _placeholder else 1.0, stream)
	_ad = ad
	# Decide now whether this cart will jam, and when: somewhere in the middle half.
	_jam_at = randf_range(0.25, 0.75) * length if randf() < jam_chance else -1.0
	return true


## The player clicked the cart machine while it was jammed: the ad carries on.
## Transmitter tube job: the signal fades to nothing over `seconds`, with AM hiss
## rising under it. At zero the station is off the air (counts as dead air).
var signal_strength := 1.0
var _fade_rate := 0.0
var _hiss: AudioStreamPlayer


func start_fade(seconds: float) -> void:
	_fade_rate = 1.0 / maxf(seconds, 1.0)
	if not _hiss:
		_hiss = _make_player("res://audio/sfx/am_static.wav", -40.0)
		_hiss.finished.connect(func(): if _fade_rate > 0.0 or signal_strength < 1.0: _hiss.play())
	_hiss.play()


func restore_signal() -> void:
	_fade_rate = 0.0
	signal_strength = 1.0
	_apply_volume()
	if _hiss:
		_hiss.stop()


func _update_signal(delta: float) -> void:
	if _fade_rate <= 0.0:
		return
	signal_strength = maxf(0.0, signal_strength - _fade_rate * delta)
	_apply_volume()
	_hiss.volume_db = linear_to_db(maxf(1.0 - signal_strength, 0.02)) - 4.0


## The power cut: whatever was playing stops dead (the meter keeps counting on battery).
func cut_power() -> void:
	if content in [Content.SONG, Content.AD]:
		_stop()


func fix_jam() -> void:
	if not jammed:
		return
	jammed = false
	music.play()


func ad_pay(ad: Dictionary) -> int:
	return int(round(float(ad.get("pays", 0)) * pay_multiplier))


func station_id(time_text: String) -> void:
	var lines: Array = []
	for line in STATION_ID:
		var copy: Dictionary = line.duplicate()
		copy["text"] = String(copy["text"]).format({"time": time_text})
		lines.append(copy)
	if caller_on_air() or dialogue.is_active():
		return
	station_id_read.emit()
	await talk("Station ID", lines)


## Puts the host's voice on air (station IDs, weather bulletins). Returns false
## if it can't right now because a caller is on air or someone is already talking.
func talk(title: String, lines: Array) -> bool:
	if caller_on_air() or dialogue.is_active():
		return false
	_stop()  # talking over a song: the song stops, like a real DJ break
	content = Content.TALK
	_title = title
	await dialogue.play(lines, false)
	if content == Content.TALK:
		_stop()
	return true


func can_talk() -> bool:
	return not caller_on_air() and not dialogue.is_active()


## Ads and wire bulletins wait until the record is done.
func song_playing() -> bool:
	return content == Content.SONG


func caller_on_air() -> bool:
	return PhoneSystem.LineState.ON_AIR in phone.states


func is_live() -> bool:
	# A jammed cart is silent, so it doesn't count as being on air.
	if signal_strength <= 0.0:
		return false   # the transmitter's dead: nobody hears anything
	if paused and not caller_on_air():
		return false   # needle up: nothing's going out
	return (content != Content.NONE and not jammed) or caller_on_air()


# ---------- internals ----------

func _start(kind: Content, title: String, length: float, pitch: float, stream: AudioStream = null) -> void:
	content = kind
	_title = title
	_remaining = length
	music.stream = stream if stream else _placeholder
	music.pitch_scale = pitch
	if stream == null:
		_item_db = 0.0
	_apply_volume()
	paused = false
	music.stream_paused = false
	music.play()


## The song's or ad's own audio ("file" in songs.json / ads.json), or the
## placeholder tape if it has none or the file is missing.
func _stream_for(item: Dictionary) -> AudioStream:
	var path: String = item.get("file", "")
	_item_db = float(item.get("gain_db", 0.0))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return _placeholder


func _make_player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = &"Music"
	p.volume_db = db
	add_child(p)
	return p


func _on_crackle_finished() -> void:
	if content == Content.SONG:
		_crackle.play()   # the crackle file is a short loop


## The needle jumps: a click, and the song drops out for a moment.
func _record_skip() -> void:
	_skip.play()
	music.stream_paused = true
	await get_tree().create_timer(randf_range(0.08, 0.18) * (2.5 if warped else 1.0)).timeout
	music.stream_paused = paused


func _stop() -> void:
	content = Content.NONE
	_title = ""
	_ad = {}
	_song = {}
	_crackle.stop()
	paused = false
	music.stream_paused = false
	_crackle.stream_paused = false
	if _duck_tween:
		_duck_tween.kill()
	_ducked = false
	_duck = 1.0
	_apply_volume()
	jammed = false
	music.stop()


func _jam() -> void:
	_jam_at = -1.0  # a cart jams at most once
	jammed = true
	_jam_timer = jam_window
	music.stop()
	ad_jammed.emit()


func _finish() -> void:
	var ad := _ad
	var was_ad := content == Content.AD
	_stop()
	if not was_ad:
		_song_ended_ms = Time.get_ticks_msec()
		if not queued.is_empty():   # the queued record drops straight on
			var next := queued
			clear_queue()
			play_song(next, true)
		return
	# Each sponsor pays once per night, so the same ad can't be looped for money.
	var id: String = ad.get("id", "")
	var amount := 0 if _paid_tonight.has(id) else ad_pay(ad)
	_paid_tonight[id] = true
	if amount > 0:
		GameState.add_money(amount)
	ad_completed.emit(ad, amount)


func paid_tonight(ad_id: String) -> bool:
	return _paid_tonight.has(ad_id)


func _on_line_changed(_line: int, state: PhoneSystem.LineState) -> void:
	if state == PhoneSystem.LineState.ON_AIR:
		if content == Content.SONG and not _ducked:
			_duck_song(true)        # the record dips under the caller and keeps playing
		elif content == Content.AD:
			_stop()                 # an ad is just cut
	elif _ducked and not caller_on_air():
		_duck_song(false)           # call's over: bring the record back up


func _duck_song(down: bool) -> void:
	_ducked = down
	if _duck_tween:
		_duck_tween.kill()
	# The record keeps turning under the caller, just quieter.
	_duck_tween = create_tween()
	_duck_tween.tween_method(func(v: float): _duck = v; _apply_volume(), _duck, DUCK_LEVEL if down else 1.0, DUCK_TIME)


func _apply_volume() -> void:
	var v := _duck * (maxf(signal_strength, 0.02) if _fade_rate > 0.0 else 1.0)
	music.volume_db = _base_db + _item_db + linear_to_db(maxf(v, 0.0005))
	_crackle.volume_db = CRACKLE_DB + linear_to_db(maxf(_duck, 0.0005))


func _on_music_finished() -> void:
	# The placeholder tape (and the ad jingles) loop until the item's time is up.
	if content in [Content.SONG, Content.AD] and not jammed:
		music.play()


func _process(delta: float) -> void:
	_update_signal(delta)
	if content == Content.AD and jammed:
		_jam_timer -= delta
		if _jam_timer <= 0.0:
			var lost := _ad
			_stop()
			ad_lost.emit(lost)
	elif content in [Content.SONG, Content.AD] and not paused:
		_remaining -= delta
		if warped and content == Content.SONG:
			_warp_t += delta   # warped turntable: slow wow plus a faster flutter
			music.pitch_scale = 1.0 + 0.035 * sin(_warp_t * 0.9) + 0.008 * sin(_warp_t * 7.3)
		if content == Content.SONG and (_song.get("skips", true) or warped):
			_skip_in -= delta
			if _skip_in <= 0.0:
				_skip_in = randf_range(SKIP_EVERY.x, SKIP_EVERY.y) * (0.3 if warped else 1.0)
				_record_skip()
		if content == Content.AD and _jam_at >= 0.0 and _remaining <= _jam_at:
			_jam()
		elif _remaining <= 0.0:
			_finish()

	if enabled and not is_live():
		dead_air += delta
		if dead_air >= dead_air_limit and not _broke_rule:
			_broke_rule = true  # one penalty per silence, not one per frame
			GameState.add_static(1, "dead air")
			dead_air_limit_reached.emit()
	else:
		dead_air = 0.0
		_broke_rule = false

	_update_meter(delta)
	_update_text()


func _update_meter(delta: float) -> void:
	_blink += delta
	var f := clampf(dead_air / dead_air_limit, 0.0, 1.0)
	# Scale the bar from its left edge: shrink it, then shift it left by half the lost width.
	meter_bar.scale.x = maxf(f, 0.001)
	meter_bar.position.x = _bar_x - (1.0 - f) * _bar_width / 2.0
	var color := Color(0.2, 0.9, 0.3).lerp(Color(1.0, 0.6, 0.1), f)
	if f >= 1.0:
		color = Color(1.0, 0.1, 0.08)
	_meter_mat.albedo_color = color.darkened(0.4)
	_meter_mat.emission = color
	var flashing := f >= 1.0 and fmod(_blink, 0.4) < 0.2
	_meter_mat.emission_energy_multiplier = 0.2 if flashing else 1.5 + f * 1.5


func _update_text() -> void:
	var text := ""
	if jammed:
		text = "CART JAMMED!  Fix it: %d s" % int(ceil(_jam_timer))
	elif caller_on_air():
		text = "ON AIR: CALLER" + ("   (record under)" if _ducked else "")
	elif content == Content.TALK:
		text = "ON AIR: " + _title
	elif content != Content.NONE:
		var secs := int(ceil(_remaining))
		text = "%s   %d:%02d" % [_title, int(secs / 60.0), secs % 60]
		if paused:
			text = "PAUSED  " + text + "   DEAD AIR %d s" % int(dead_air)
		elif not queued.is_empty():
			text += "   NEXT: " + String(queued.get("title", ""))
	elif enabled:
		text = "DEAD AIR  %d s" % int(dead_air)
	if text != _last_text:
		_last_text = text
		now_playing_changed.emit(text)
