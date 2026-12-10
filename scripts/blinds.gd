class_name Blinds
extends Node3D
## The venetian blinds over the booth window. Clicking them (id "blinds") tilts
## every slat shut or open. Night 4's rule: if a caller describes the booth, hang
## up and close the blinds (booth.gd checks `closed`).

signal toggled(closed: bool)

const OPEN_DEG := 8.0       # slats nearly level: you can see the lot
const SHUT_DEG := 80.0      # slats overlap: nothing gets through
## A few slats sit out of line: bent from years of someone peeking through.
const BENT := {7: 14.0, 8: -9.0, 19: 11.0}

var closed := false
var _slats: Array[Node3D] = []
var _sfx: AudioStreamPlayer3D
## Real recordings of venetian blinds opening and closing (Freesound, CC0).
var _open_sound: AudioStream = preload("res://audio/sfx/blinds_open.wav")
var _close_sound: AudioStream = preload("res://audio/sfx/blinds_close.wav")


func _ready() -> void:
	for s in $Slats.get_children():
		_slats.append(s)
	_sfx = AudioStreamPlayer3D.new()
	_sfx.stream = _close_sound
	_sfx.bus = &"SFX"
	_sfx.position = Vector3(0.9, 1.6, 0)
	add_child(_sfx)
	_apply(OPEN_DEG, false)


func toggle() -> void:
	set_closed(not closed)


func set_closed(shut: bool, instant: bool = false) -> void:
	if shut == closed and not instant:
		return
	closed = shut
	if instant:
		_apply(SHUT_DEG if shut else OPEN_DEG, false)
	else:
		_sfx.stream = _close_sound if shut else _open_sound
		_sfx.play()
		_apply(SHUT_DEG if shut else OPEN_DEG, true)
	toggled.emit(closed)
	_reopen_token += 1
	if shut and reopen_after > 0.0:
		_reopen_later(_reopen_token)


func _reopen_later(token: int) -> void:
	await get_tree().create_timer(reopen_after).timeout
	if token == _reopen_token and closed:
		set_closed(false)
		reopened_by_themselves.emit()


## The blinds won't stay shut: this long after they're closed, they tilt open again
## by themselves (booth.gd sets it per night). 0 = they stay shut.
signal reopened_by_themselves
var reopen_after := 0.0
var _reopen_token := 0


func _apply(deg: float, animate: bool) -> void:
	for i in _slats.size():
		# Bent slats stay a little crooked even when shut.
		var target := deg_to_rad(deg + BENT.get(i, 0.0) * (0.35 if deg > 45.0 else 1.0))
		if animate:
			var t := create_tween()
			t.tween_interval(i * 0.012)   # the tilt ripples down the stack
			t.tween_property(_slats[i], "rotation:x", target, 0.35).set_trans(Tween.TRANS_SINE)
		else:
			_slats[i].rotation.x = target
