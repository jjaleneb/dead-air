class_name DialPanel
extends UIPanel
## The AM receiver on the left shelf. Drag the slider across the band:
## mostly static, but some frequencies carry something. Which frequencies, and
## what they say, comes from the night file's "frequencies" list.
##
##   { "freq": 610, "kind": "numbers", "text": "...seven... four..." }
##   { "freq": 880, "kind": "broadcast", "text": "...", "from": "02:00" }
##   { "freq": 1520, "kind": "echo", "from": "03:30" }   <- hears the NEXT caller early

const BAND_MIN := 530
const BAND_MAX := 1700
const OWN_FREQ := 1340
## How close (in kHz) you must be to hear a station at all; the antenna upgrade widens it.
const CAPTURE := 12.0
const CAPTURE_WITH_ANTENNA := 20.0
## Signal strength needed before words come through clearly.
const CLEAR := 0.6

@export var director: NightDirector

var _freq_label: Label
var _slider: HSlider
var _text: Label
var _static: AudioStreamPlayer
var _signal: AudioStreamPlayer
var _streams: Dictionary = {}


func _ready() -> void:
	super()
	var body := build_frame("AM RECEIVER")

	_freq_label = Label.new()
	UITheme.style_osd(_freq_label, 40, UITheme.AMBER)
	_freq_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_freq_label)

	_slider = HSlider.new()
	_slider.min_value = BAND_MIN
	_slider.max_value = BAND_MAX
	_slider.step = 1
	_slider.value = OWN_FREQ
	_slider.custom_minimum_size.y = 32
	_slider.value_changed.connect(func(_v): _retune())
	body.add_child(_slider)

	var band := Label.new()
	band.text = "530                                    1000                                    1340                1700"
	UITheme.style_note(band, 12)
	body.add_child(band)

	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.y = 70
	_text.add_theme_font_size_override("font_size", 18)
	body.add_child(_text)

	# Both players go through the Phone bus: its band-pass is exactly what makes AM radio sound thin.
	_static = _make_player("res://audio/sfx/am_static.wav")
	_signal = _make_player("")
	_streams = {
		"numbers": load("res://audio/sfx/numbers_chime.wav"),
		"broadcast": load("res://audio/songs/placeholder_loop.wav"),
	}


func _make_player(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Phone"
	if not path.is_empty():
		p.stream = load(path)
	p.finished.connect(p.play)  # these are short loops: replay when they end
	add_child(p)
	return p


func open() -> void:
	super()
	_static.play()
	_retune()


func close() -> void:
	_static.stop()
	_signal.stop()
	super()


func _retune() -> void:
	var freq := int(_slider.value)
	_freq_label.text = "%d kHz" % freq

	var station := _nearest_station(freq)
	var strength := 0.0
	if not station.is_empty():
		strength = clampf(1.0 - absf(freq - station["freq"]) / _capture(), 0.0, 1.0)

	# Static fades out as a signal fades in. linear_to_db turns 0..1 volume into decibels.
	_static.volume_db = linear_to_db(maxf(1.0 - strength * 0.85, 0.05)) - 6.0
	_update_signal_audio(station, strength)
	_text.text = _transcript(station, strength, freq)


func _update_signal_audio(station: Dictionary, strength: float) -> void:
	var kind: String = station.get("kind", "")
	var stream: AudioStream = _streams.get(kind)
	if stream == null or strength <= 0.0:
		_signal.stop()
		return
	if _signal.stream != stream:
		_signal.stream = stream
		_signal.pitch_scale = 0.8 if kind == "broadcast" else 1.0  # old tape runs slow
	if not _signal.playing:
		_signal.play()
	_signal.volume_db = linear_to_db(strength) - 4.0


func _transcript(station: Dictionary, strength: float, freq: int) -> String:
	if absi(freq - OWN_FREQ) <= 2:
		return "KVLT 1340. That's you."
	if station.is_empty() or strength <= 0.0:
		return "(static)"
	var text: String = station.get("text", "")
	if station.get("kind", "") == "echo":
		text = _echo_text()
	if strength < CLEAR:
		return _garble(text, strength / CLEAR)
	return text


## The echo frequency plays the booth's own future: the next caller's first words.
func _echo_text() -> String:
	var next := director.peek_next_call()
	if next.is_empty():
		return "...nothing. Just your own breathing."
	var screen: Array = next.get("screen", [])
	var first: String = screen[0].get("text", "") if not screen.is_empty() else ""
	return "...%s..." % first


## Replaces most letters with dashes when the signal is weak; `clarity` 0..1.
## Seeded by the text so the same words garble the same way while you hold still.
static func _garble(text: String, clarity: float) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var out := ""
	for ch in text:
		out += ch if ch == " " or rng.randf() < clarity else "-"
	return out


func _capture() -> float:
	return CAPTURE_WITH_ANTENNA if GameState.owns("better_antenna") else CAPTURE


func _nearest_station(freq: int) -> Dictionary:
	var best := {}
	var best_dist := _capture()
	for station in director.data.get("frequencies", []):
		if station.has("from") and director.elapsed < director.time_to_seconds(station["from"]):
			continue  # this station hasn't started broadcasting yet tonight
		var dist := absf(freq - float(station.get("freq", 0)))
		if dist < best_dist:
			best_dist = dist
			best = station
	return best
