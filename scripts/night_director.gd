class_name NightDirector
extends Node
## Runs one night: loads data/nights/night_N.json, keeps the in-game clock,
## and fires each event (calls, thoughts, flags) when its time comes.
##
## Debug keys (only in debug builds, i.e. when run from the editor):
##   F3  skip ahead 30 seconds     F4  end the shift now     F8  wipe the save
##   F9  cut the power (breaker job)      F10 blow a transmitter tube (tube job)

signal shift_started(night: int)
signal clock_changed(text: String)
signal thought(text: String)
signal shift_ended(night: int)
signal wire_received(bulletin: Dictionary)
## A "power_cut" event: the booth loses power until the breaker is reset.
signal power_cut
## A "tube_blown" event: the transmitter loses a tube and the signal starts to fade.
signal tube_blown
## F3 (debug): the clock jumped ahead this many seconds; the record on the
## turntable jumps with it.
signal skipped(seconds: float)

const NIGHT_PATH := "res://data/nights/night_%d.json"
## The shift runs from midnight (0) to 5 AM (300 minutes).
const SHIFT_MINUTES := 300.0
## If a call's line is busy, try again this many seconds later.
const BUSY_RETRY := 5.0

@export var phone: PhoneSystem

var night: int = 0
var data: Dictionary = {}
var duration: float = 900.0   # real seconds for the whole shift
var elapsed: float = 0.0
var running: bool = false

## Set by booth.gd: returns false to hold a call back (it tries again a few seconds
## later). The man in the lot only rings while the blinds are open.
var ring_filter: Callable
var _events: Array = []
var _next: int = 0
var _last_clock: String = ""


func clock_text() -> String:
	return _last_clock


func rules() -> Array:
	return data.get("rules", [])


## The tuning dial's "echo" frequency uses this to hear the next caller early:
## returns the next call still due to ring (its data plus "at"), or {} if none.
func peek_next_call() -> Dictionary:
	for i in range(_next, _events.size()):
		var e: Dictionary = _events[i]
		if e.get("type", "") == "ring" and _conditions_met(e):
			var call_data: Dictionary = data.get("calls", {}).get(e.get("call", ""), {})
			if not call_data.is_empty():
				var result := call_data.duplicate()
				result["at"] = e["at"]
				return result
	return {}


## Elapsed seconds for a clock time like "03:00", for comparing against `elapsed`.
func time_to_seconds(at) -> float:
	return _to_seconds(at)


static func night_exists(n: int) -> bool:
	return FileAccess.file_exists(NIGHT_PATH % n)


func start_night(n: int) -> bool:
	var file := FileAccess.open(NIGHT_PATH % n, FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("night_%d.json is not valid JSON" % n)
		return false

	night = n
	data = parsed
	duration = float(data.get("duration_seconds", 900))
	elapsed = 0.0
	_next = 0
	_events = []
	for e in data.get("events", []):
		var event: Dictionary = e.duplicate()
		event["at"] = _to_seconds(event.get("at", 0))
		_events.append(event)
	# Events may be written in any order; run them in time order.
	_events.sort_custom(func(a, b): return a["at"] < b["at"])

	running = true
	shift_started.emit(n)
	_update_clock()
	return true


## Accepts seconds (90) or a clock time ("01:30" = 1:30 AM) and returns seconds.
func _to_seconds(at) -> float:
	if at is String and ":" in at:
		var parts: PackedStringArray = at.split(":")
		var minutes := int(parts[0]) * 60 + int(parts[1])
		return minutes / SHIFT_MINUTES * duration
	return float(at)


func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	while _next < _events.size() and _events[_next]["at"] <= elapsed:
		_run(_events[_next])
		_next += 1
	_update_clock()
	if elapsed >= duration:
		_end_shift()


func _run(event: Dictionary) -> void:
	if not _conditions_met(event):
		return
	match event.get("type", ""):
		"ring":
			_ring(event)
		"thought":
			thought.emit(event.get("text", ""))
		"wire":
			wire_received.emit(event)
		"flag":
			GameState.set_flag(event.get("flag", ""), event.get("value", true))
		"power_cut":
			power_cut.emit()
		"tube_blown":
			tube_blown.emit()
		"static":
			GameState.add_static(int(event.get("amount", 1)), event.get("reason", ""))
		var unknown:
			push_warning("night_%d: unknown event type '%s'" % [night, unknown])


func _ring(event: Dictionary) -> void:
	var call_id: String = event.get("call", "")
	var calls: Dictionary = data.get("calls", {})
	if not calls.has(call_id):
		push_warning("night_%d: no call called '%s'" % [night, call_id])
		return
	var call_data: Dictionary = calls[call_id].duplicate()
	call_data["id"] = call_id
	if ring_filter.is_valid() and not ring_filter.call(call_data):
		_retry_later(event)
		return
	# Night files count lines 1-4 like the player does; code counts 0-3.
	var line := int(event.get("line", 1)) - 1
	if not phone.ring(line, call_data):
		_retry_later(event)


## Rings a call again a little later (a call taken off the line before it was answered).
func ring_again(call_id: String, line: int) -> void:
	_retry_later({"type": "ring", "call": call_id, "line": line + 1, "at": elapsed})


func _retry_later(event: Dictionary) -> void:
	var again := event.duplicate()
	again["at"] = elapsed + BUSY_RETRY
	# Insert it after the current event, keeping the list in time order.
	var i := _next + 1
	while i < _events.size() and _events[i]["at"] <= again["at"]:
		i += 1
	_events.insert(i, again)


func _conditions_met(event: Dictionary) -> bool:
	if event.has("if_flag") and not GameState.has_flag(event["if_flag"]):
		return false
	if event.has("unless_flag") and GameState.has_flag(event["unless_flag"]):
		return false
	return true


func _update_clock() -> void:
	var minutes := int(minf(elapsed / duration, 1.0) * SHIFT_MINUTES)
	var hour := int(minutes / 60.0)
	var text := "%d:%02d AM" % [12 if hour == 0 else hour, minutes % 60]
	if text != _last_clock:
		_last_clock = text
		clock_changed.emit(text)


func _end_shift() -> void:
	running = false
	phone.drop_waiting_calls()
	shift_ended.emit(night)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F3 when running:
				elapsed += 30.0
				skipped.emit(30.0)
			KEY_F4 when running:
				elapsed = duration
			KEY_F8:
				# Works any time, even on the "no more nights" screen.
				GameState.reset()
				get_tree().reload_current_scene()
