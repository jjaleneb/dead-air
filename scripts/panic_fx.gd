class_name PanicFX
extends Node
## A slight panic: the edges of the screen darken and pulse with a heartbeat, the
## breathing goes shallow, and the view trembles a little. booth.gd starts it when
## a caller describes the booth and calms it once the blinds are shut.

const SHADER := """
shader_type canvas_item;
uniform float amount = 0.0;      // 0 calm .. 1 full panic
uniform float pulse = 0.0;       // heartbeat thump, 0..1
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p * vec2(1.25, 1.0));
	float edge = smoothstep(0.22, 0.72, d + pulse * 0.08 * amount);
	vec3 tint = mix(vec3(0.0), vec3(0.16, 0.0, 0.0), pulse * 0.6);
	COLOR = vec4(tint, min(1.0, edge * amount * (1.05 + pulse * 0.25)));
}
"""

var camera: Camera3D
var amount := 0.0
var _target := 0.0
var _beat_time := 0.0
var _pulse := 0.0
var _rect: ColorRect
var _mat: ShaderMaterial
var _heart: AudioStreamPlayer
var _breath: AudioStreamPlayer
var _t := 0.0


func setup(hud: Node, cam: Camera3D) -> void:
	camera = cam
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	_rect.material = _mat
	hud.add_child(_rect)
	hud.move_child(_rect, 0)   # under the HUD text, over the 3D view
	_heart = _player("res://audio/sfx/heartbeat.wav")
	_breath = _player("res://audio/sfx/breath_panic.wav")
	_breath.finished.connect(func(): if amount > 0.05: _breath.play())


func _player(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = &"SFX"
	p.volume_db = -80.0
	add_child(p)
	return p


var _rise := 0.5


func start() -> void:
	set_level(1.0, 0.5)


## Eases toward `target` (0..1) at `rise` per second. The booth caller drives this
## line by line: a faint unease while he chats, then a fast climb once he starts
## describing the room. Higher panic also rises faster.
func set_level(target: float, rise: float = 0.5) -> void:
	_target = clampf(target, 0.0, 1.0)
	_rise = rise
	if _target > 0.05 and not _breath.playing:
		_breath.play()


func calm() -> void:
	_target = 0.0


func _process(delta: float) -> void:
	_t += delta
	# Panic comes on in a couple of seconds and fades out more slowly.
	amount = move_toward(amount, _target, delta * (_rise if _target > amount else 0.25))
	if amount <= 0.001:
		_mat.set_shader_parameter("amount", 0.0)
		if _breath.playing:
			_breath.stop()
		if camera:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
		return
	# Heartbeat: 70 bpm calm to 125 bpm at full panic.
	var bpm := lerpf(70.0, 125.0, amount)
	_beat_time -= delta
	if _beat_time <= 0.0:
		_beat_time = 60.0 / bpm
		_pulse = 1.0
		_heart.volume_db = linear_to_db(maxf(amount, 0.01)) - 2.0
		_heart.pitch_scale = lerpf(1.0, 1.15, amount)
		_heart.play()
	_pulse = move_toward(_pulse, 0.0, delta * 3.5)
	_mat.set_shader_parameter("amount", amount)
	_mat.set_shader_parameter("pulse", _pulse)
	_breath.volume_db = linear_to_db(maxf(amount, 0.01)) - 6.0
	# A slight tremble, plus a jolt on each beat.
	if camera:
		var shake := 0.0025 * amount + 0.003 * _pulse * amount
		camera.h_offset = sin(_t * 31.0) * shake + sin(_t * 17.3) * shake * 0.6
		camera.v_offset = cos(_t * 27.0) * shake
