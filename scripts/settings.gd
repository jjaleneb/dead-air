extends Node
## Autoload "Settings": player options that apply to every save slot.
## Stored in user://settings.cfg (a ConfigFile, i.e. an .ini file) so they
## survive between sessions. Anything that depends on a setting listens to
## `changed` and re-reads the values.

signal changed

const PATH := "user://settings.cfg"
## Quality presets: which expensive screen effects are switched on.
const QUALITY := {
	"low":    { "ssao": false, "ssil": false, "fog": false, "glow": true, "shadows": false },
	"medium": { "ssao": true,  "ssil": false, "fog": true,  "glow": true, "shadows": true },
	"high":   { "ssao": true,  "ssil": true,  "fog": true,  "glow": true, "shadows": true },
}

var fullscreen: bool = false
var vsync: bool = true
## 3D render resolution as a fraction of the window (1.0 = native, sharpest).
## Below 1.0 the image is upscaled with AMD FSR, which keeps it fairly crisp.
var render_scale: float = 1.0
var quality: String = "high"
var vhs_enabled: bool = true
## 0..1, how strong the VHS look is at its calmest (it grows with Static).
var vhs_strength: float = 0.6
var master_volume: float = 1.0
var music_volume: float = 0.8


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return   # first launch: defaults
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	vsync = cfg.get_value("video", "vsync", vsync)
	render_scale = cfg.get_value("video", "render_scale", render_scale)
	quality = cfg.get_value("video", "quality", quality)
	vhs_enabled = cfg.get_value("video", "vhs_enabled", vhs_enabled)
	vhs_strength = cfg.get_value("video", "vhs_strength", vhs_strength)
	master_volume = cfg.get_value("audio", "master", master_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	if not QUALITY.has(quality):
		quality = "high"


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "vhs_enabled", vhs_enabled)
	cfg.set_value("video", "vhs_strength", vhs_strength)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.save(PATH)


## Applies the window, render and volume settings. Scene-specific parts (the
## booth's WorldEnvironment, the VHS shader) are applied by those scenes via
## apply_to_environment() and vhs_amount() when `changed` fires.
func apply() -> void:
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	vp.scaling_3d_scale = render_scale
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if render_scale >= 0.999 else Viewport.SCALING_3D_MODE_FSR
	_set_bus_volume("Master", master_volume)
	_set_bus_volume("Music", music_volume, -13.0)   # songs are loudness-normalised to -16 LUFS
	changed.emit()


## Call after changing any value: applies it and writes the file.
func commit() -> void:
	apply()
	save_settings()


func apply_to_environment(env: Environment, shadow_lights: Array = []) -> void:
	var q: Dictionary = QUALITY[quality]
	env.ssao_enabled = q.ssao
	env.ssil_enabled = q.ssil
	env.volumetric_fog_enabled = q.fog
	env.glow_enabled = q.glow
	for light in shadow_lights:
		(light as Light3D).shadow_enabled = q.shadows


## Strength for the VHS shader. `static_level` is GameState.static_level: the more
## rules the player has broken, the worse the tape gets.
func vhs_amount(static_level: int = 0) -> float:
	if not vhs_enabled:
		return 0.0
	return vhs_strength * (0.55 + 0.45 * clampf(static_level / 8.0, 0.0, 1.0))


func _set_bus_volume(bus_name: String, linear: float, base_db: float = 0.0) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, base_db + linear_to_db(maxf(linear, 0.001)))
