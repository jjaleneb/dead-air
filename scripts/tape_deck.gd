class_name TapeDeck
extends Node
## The reel-to-reel: every call that goes out on air is recorded. Rewinding and
## playing it back usually sounds the same... unless the call has a "replay"
## version in the night file, in which case the tape says something else.

signal recordings_changed
## A tape replay that doesn't match what went out on air finished playing.
signal replay_differed(call_data: Dictionary)

@export var phone: PhoneSystem
@export var dialogue: DialogueBox
@export var director: NightDirector
## Short rewind whirr played before each playback (lives on the 3D deck).
@export var rewind_sound: AudioStreamPlayer3D

## { "call": <call data>, "time": "12:06 AM" } in recording order. Tonight only.
var recordings: Array = []


func _ready() -> void:
	phone.call_aired.connect(_record)


func _record(call_data: Dictionary) -> void:
	recordings.append({ "call": call_data, "time": director.clock_text() })
	recordings_changed.emit()


func can_play() -> bool:
	return not dialogue.is_active()


func play(recording: Dictionary) -> void:
	if not can_play():
		return
	rewind_sound.play()
	await rewind_sound.finished
	var call_data: Dictionary = recording["call"]
	var lines: Array = call_data.get("replay", call_data.get("on_air", []))
	if call_data.has("replay"):
		# The player heard the tape change. Night files can react to this flag.
		GameState.set_flag("tape:%s:heard_replay" % call_data.get("id", ""))
	# Played through the phone bus: a recording of a phone call sounds like one.
	await dialogue.play(lines, true)
	if call_data.has("replay"):
		replay_differed.emit(call_data)
