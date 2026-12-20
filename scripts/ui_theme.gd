extends Node
## "UITheme" autoload: the game's whole UI look, built once in code and set on
## the root window so every Control in every scene inherits it.
##
## Style: 80s broadcast gear seen through a PS3-era menu. Smoked-glass panels
## with scanlines and amber corner brackets, letter-spaced type, and a hot
## red-to-amber highlight bar behind the selected item that fades out to the
## right. The highlight follows keyboard focus, and hovering a button gives it
## focus, so mouse and keyboard look the same and the last pick stays lit.
##
## Textures and sounds come from tools/gen_ui.py.

const AMBER := Color(1.0, 0.69, 0.36)
const HOT := Color(0.84, 0.27, 0.18)
const CREAM := Color(0.95, 0.89, 0.78)
const DIM := Color(0.66, 0.58, 0.5)
const INK := Color(0.07, 0.05, 0.04)

const UI_DIR := "res://art/ui/"

var theme: Theme
var font_body: FontVariation      # Fira Sans Medium, everyday text
var font_light: FontVariation     # Fira Sans Light, small notes
var font_button: FontVariation    # Fira Sans SemiBold, wide spacing
var font_osd: FontVariation       # Anonymous Pro Bold, VCR on-screen display
var font_title: FontVariation     # Anton, spaced out

# management's handwriting (cedarville cursive), and jamie's (reenie beanie)

var font_manager: Font
var font_jamie: Font

var _move: AudioStreamPlayer
var _select: AudioStreamPlayer
var _back: AudioStreamPlayer
var _pause: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # menus work while paused
	_build_fonts()
	theme = _build_theme()
	get_tree().root.theme = theme
	_move = _player("ui_move.wav", -16.0)
	_select = _player("ui_select.wav", -15.0)
	_back = _player("ui_back.wav", -15.0)
	_pause = _player("ui_pause.wav", -15.0)
	get_tree().node_added.connect(_on_node_added)


# ---------- sounds ----------

func _player(file: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/sfx/" + file)
	p.volume_db = db
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(p)
	return p


func play_move() -> void:
	_move.play()


func play_select() -> void:
	_select.play()


func play_back() -> void:
	_back.play()


func play_pause() -> void:
	_pause.play()


## Every button gets hover-to-focus, a tick on move, a blip on press and a
## quick brightness flash when it lights up.
func _on_node_added(node: Node) -> void:
	# A theme set on the root window doesn't reach UI under a CanvasLayer (the
	# HUD, the pause menu), so give the top Control of each UI tree the theme.
	if node is Control and not (node.get_parent() is Control) and (node as Control).theme == null:
		(node as Control).theme = theme
	if not node is BaseButton:
		return
	var b := node as BaseButton
	b.mouse_entered.connect(func():
		if not b.disabled and b.focus_mode != Control.FOCUS_NONE and not b.has_focus():
			b.grab_focus())
	b.focus_entered.connect(func():
		if b.is_inside_tree() and b.is_visible_in_tree():
			play_move()
			_flash(b))
	b.pressed.connect(func():
		var t := (b as Button).text.to_lower() if b is Button else ""
		if t.begins_with("back") or t.begins_with("close") or t.begins_with("resume"):
			play_back()
		else:
			play_select())


func _flash(c: Control) -> void:
	c.modulate = Color(1.5, 1.35, 1.2)
	var t := c.create_tween()
	t.tween_property(c, "modulate", Color.WHITE, 0.18)


# ---------- fonts ----------

func _variation(path: String, spacing: int, space_extra: int = 0) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(path)
	f.spacing_glyph = spacing
	f.spacing_space = space_extra
	return f


func _build_fonts() -> void:
	font_body = _variation("res://art/fonts/FiraSans-Medium.ttf", 0)
	font_light = _variation("res://art/fonts/FiraSans-Light.ttf", 1)
	font_button = _variation("res://art/fonts/FiraSans-SemiBold.ttf", 3, 4)
	font_osd = _variation("res://art/fonts/AnonymousPro-Bold.ttf", 1)
	font_title = _variation("res://art/fonts/Anton-Regular.ttf", 6, 8)
	font_manager = load("res://art/fonts/CedarvilleCursive.ttf")
	font_jamie = load("res://art/fonts/ReenieBeanie.ttf")


# ---------- styles ----------

func _tex(file: String, margins: Vector4, content: Vector4 = Vector4(-1, -1, -1, -1)) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UI_DIR + file)
	s.texture_margin_left = margins.x
	s.texture_margin_top = margins.y
	s.texture_margin_right = margins.z
	s.texture_margin_bottom = margins.w
	if content.x >= 0:
		s.content_margin_left = content.x
		s.content_margin_top = content.y
		s.content_margin_right = content.z
		s.content_margin_bottom = content.w
	return s


## The smoked-glass panel. Its centre tiles so the scanlines stay crisp.
func panel_style() -> StyleBoxTexture:
	var s := _tex("panel.png", Vector4(24, 24, 24, 24), Vector4(10, 10, 10, 10))
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	return s


func _flat(bg: Color, border: Color, width: int = 1, pad: Vector4 = Vector4(10, 6, 10, 6)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_body
	t.default_font_size = 18

	# Panels
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())

	# Labels
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)

	# Buttons: the highlight bar lives on focus (see _on_node_added)
	var pad := Vector4(22, 9, 22, 9)
	var normal := _tex("btn_normal.png", Vector4(8, 6, 8, 6), pad)
	var lit := _tex("btn_hover.png", Vector4(8, 6, 8, 6), pad)
	var pressed := _tex("btn_pressed.png", Vector4(8, 6, 8, 6), pad)
	var disabled := normal.duplicate()
	disabled.modulate_color = Color(1, 1, 1, 0.35)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", normal)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", lit)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_font("font", "Button", font_button)
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", Color(CREAM, 0.78))
	t.set_color("font_hover_color", "Button", CREAM)
	t.set_color("font_focus_color", "Button", Color(1, 0.97, 0.9))
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.45))
	t.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.5))
	t.set_constant("outline_size", "Button", 2)

	# Checkboxes: amber squares, no bar
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 2
	empty.content_margin_right = 2
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(st, "CheckBox", empty)
	t.set_stylebox("focus", "CheckBox", _tex("btn_hover.png", Vector4(8, 6, 8, 6), Vector4(2, 0, 2, 0)))
	t.set_icon("checked", "CheckBox", load(UI_DIR + "check_on.png"))
	t.set_icon("unchecked", "CheckBox", load(UI_DIR + "check_off.png"))
	t.set_icon("checked_disabled", "CheckBox", load(UI_DIR + "check_on.png"))
	t.set_icon("unchecked_disabled", "CheckBox", load(UI_DIR + "check_off.png"))

	# Option button + its dropdown
	var ob := _flat(Color(0.04, 0.03, 0.025, 0.9), Color(0.48, 0.2, 0.15), 1, Vector4(12, 6, 30, 6))
	var ob_hi := _flat(Color(0.12, 0.05, 0.04, 0.95), AMBER, 1, Vector4(12, 6, 30, 6))
	t.set_stylebox("normal", "OptionButton", ob)
	t.set_stylebox("hover", "OptionButton", ob_hi)
	t.set_stylebox("pressed", "OptionButton", ob_hi)
	t.set_stylebox("focus", "OptionButton", ob_hi)
	t.set_icon("arrow", "OptionButton", load(UI_DIR + "arrow_down.png"))
	t.set_font("font", "OptionButton", font_button)
	t.set_font_size("font_size", "OptionButton", 15)
	t.set_stylebox("panel", "PopupMenu", panel_style())
	t.set_stylebox("hover", "PopupMenu", _tex("btn_hover.png", Vector4(8, 6, 8, 6)))
	t.set_font("font", "PopupMenu", font_button)
	t.set_font_size("font_size", "PopupMenu", 15)
	t.set_color("font_color", "PopupMenu", Color(CREAM, 0.8))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	# Sliders
	var track := _tex("slider_track.png", Vector4(3, 3, 3, 3))
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill := _tex("slider_fill.png", Vector4(2, 2, 2, 2))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", load(UI_DIR + "slider_grabber.png"))
	t.set_icon("grabber_highlight", "HSlider", load(UI_DIR + "slider_grabber_hl.png"))

	# Scrollbars: a thin amber line
	var sb_bg := _flat(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	var sb_grab := _flat(Color(AMBER, 0.55), Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	var sb_grab_hi := _flat(AMBER, Color(0, 0, 0, 0), 0, Vector4(3, 3, 3, 3))
	t.set_stylebox("scroll", "VScrollBar", sb_bg)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hi)
	return t


# ---------- helpers for building screens ----------

## A big spaced-out Anton heading with a soft red glow around it.
func title(text: String, size: int = 28, color: Color = AMBER) -> Label:
	var l := Label.new()
	l.text = text
	style_title(l, size, color)
	return l


func style_title(l: Label, size: int = 28, color: Color = AMBER) -> void:
	l.add_theme_font_override("font", font_title)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(HOT, 0.35))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", maxi(6, int(size / 5.0)))


## VCR on-screen-display text: monospace, white-ish, hard black edge.
func style_osd(l: Label, size: int = 18, color: Color = CREAM) -> void:
	l.add_theme_font_override("font", font_osd)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.add_theme_color_override("font_shadow_color", Color(HOT, 0.4))   # a red chroma ghost
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 0)


## Small grey note text.
func style_note(l: Label, size: int = 14) -> void:
	l.add_theme_font_override("font", font_light)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(DIM, 0.9))


## The thin glowing line that sits under headings.
func rule(width: float = 0.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(UI_DIR + "rule.png")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(width, 3)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A row of button hints like "[ENTER] SELECT   [ESC] BACK", PS3-style.
func prompt_bar(items: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for pair in items:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override("panel", _flat(Color(AMBER, 0.12), Color(AMBER, 0.85), 1, Vector4(7, 1, 7, 1)))
		var kl := Label.new()
		kl.text = pair[0]
		style_osd(kl, 13, AMBER)
		kl.add_theme_constant_override("outline_size", 0)
		kl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		key.add_child(kl)
		h.add_child(key)
		var al := Label.new()
		al.text = pair[1]
		al.add_theme_font_override("font", font_button)
		al.add_theme_font_size_override("font_size", 14)
		al.add_theme_color_override("font_color", Color(CREAM, 0.75))
		h.add_child(al)
		row.add_child(h)
	return row


## Gives keyboard focus to the first enabled button under `root`, so the
## highlight bar shows as soon as a menu opens.
func focus_first(root: Node) -> void:
	for c in root.find_children("*", "BaseButton", true, false):
		var b := c as BaseButton
		if b.is_visible_in_tree() and not b.disabled:
			b.grab_focus.call_deferred()
			return
