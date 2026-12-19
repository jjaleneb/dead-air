class_name RatingsSheet
extends UIPanel
## The overnight ratings book, typed on paper and waiting at 5 AM before the catalog:
## the Coldwater market (KVLT and three rivals from data/ratings.json), tonight's line
## items, and a word from Management in red pen.

var _body: VBoxContainer


func _ready() -> void:
	super()
	use_paper_style()
	_body = build_frame("COLDWATER MARKET  -  OVERNIGHT BOOK", "Continue")
	custom_minimum_size = Vector2(700, 0)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH


## entry: GameState.close_ratings(); items: GameState.rating_tonight.
func open_with(entry: Dictionary, items: Dictionary) -> void:
	clear_children(_body)
	var rules := GameState.rating_rules
	var n := int(entry.get("night", 1))
	_line("NIGHT %d  -  12 MIDNIGHT TO 5 AM" % n, 15, Color(UITheme.INK, 0.7))
	# The market table: everyone's share tonight, best first.
	var rows := [{"call": "KVLT 1340", "format": "Overnight", "share": float(entry.share), "delta": float(entry.delta), "us": true}]
	for r in rules.get("rivals", []):
		var sh: Array = r.get("share", [0.0])
		var now := float(sh[clampi(n - 1, 0, sh.size() - 1)])
		var was := float(sh[clampi(n - 2, 0, sh.size() - 1)]) if n > 1 else now
		rows.append({"call": r.call, "format": r.format, "share": now, "delta": now - was, "us": false})
	rows.sort_custom(func(a, b): return a.share > b.share)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 22)
	for h in ["RANK", "STATION", "FORMAT", "SHARE", "CHANGE"]:
		grid.add_child(_cell(h, 14, Color(UITheme.INK, 0.6)))
	for i in rows.size():
		var r: Dictionary = rows[i]
		var col := Color(0.12, 0.25, 0.55) if r.us else UITheme.INK
		grid.add_child(_cell("#%d" % (i + 1), 18, col))
		grid.add_child(_cell(r.call, 18, col))
		grid.add_child(_cell(r.format, 18, col))
		grid.add_child(_cell("%.1f" % r.share, 18, col))
		grid.add_child(_cell(("%+.1f" % r.delta) if absf(r.delta) >= 0.05 else "-", 18, col))
	_body.add_child(grid)
	_body.add_child(UITheme.rule())
	# KVLT's line items.
	_line("KVLT 1340 TONIGHT", 15, Color(UITheme.INK, 0.6))
	var labels: Dictionary = rules.get("labels", {})
	var keys := items.keys()
	keys.sort_custom(func(a, b): return float(items[a].points) > float(items[b].points))
	if keys.is_empty():
		_line("Nothing of note.", 17, UITheme.INK)
	for k in keys:
		var it: Dictionary = items[k]
		var text := "%s%s" % [labels.get(k, k), (" (%d)" % it.count) if int(it.count) > 1 else ""]
		var row := HBoxContainer.new()
		var a := _cell(text, 17, UITheme.INK)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		row.add_child(_cell("%+.2f" % float(it.points), 17,
				Color(0.15, 0.35, 0.12) if float(it.points) > 0 else Color(0.55, 0.12, 0.08)))
		_body.add_child(row)
	var tier := ""
	for t in rules.get("tiers", []):
		if float(entry.share) < float(t.below):
			tier = t.name
			break
	_line("Share %.1f  (%+.2f)  -  %s" % [float(entry.share), float(entry.delta), tier], 19, Color(0.12, 0.25, 0.55))
	if entry.has("bonus"):
		_line("Ratings bonus in tonight's envelope: $%d" % int(entry.bonus), 17, Color(0.15, 0.35, 0.12))
	# Management's red pen.
	var d := float(entry.delta)
	var key := "flat"
	var fired := n >= 3 and float(entry.share) < float(rules.get("floor", 1.5))
	if d <= -0.5: key = "down_big"
	elif d < -0.05: key = "down"
	elif d >= 1.0: key = "up_big"
	elif d > 0.05: key = "up"
	if fired: key = "fired"
	var pen := _line(rules.get("remarks", {}).get(key, ""), 24, Color(0.62, 0.08, 0.06))
	pen.add_theme_font_override("font", UITheme.font_manager)
	pen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	open()


func _cell(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


func _line(text: String, px: int, color: Color) -> Label:
	var l := _cell(text, px, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(l)
	return l


# number one: everyone in coldwater is listening, and every other station is silent

func open_number_one() -> void:
	clear_children(_body)
	var rules := GameState.rating_rules
	_line("NIGHT 5  -  12 MIDNIGHT TO 5 AM", 15, Color(UITheme.INK, 0.7))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 22)
	for h in ["RANK", "STATION", "FORMAT", "SHARE"]:
		grid.add_child(_cell(h, 14, Color(UITheme.INK, 0.6)))
	var blue := Color(0.12, 0.25, 0.55)
	for c in ["#1", "KVLT 1340", "Overnight", "100.0"]:
		grid.add_child(_cell(c, 18, blue))
	for r in rules.get("rivals", []):
		for c in ["-", r.call, r.format, "0.0"]:
			grid.add_child(_cell(c, 18, UITheme.INK))
	_body.add_child(grid)
	_body.add_child(UITheme.rule())
	_line("Every radio in Coldwater is tuned to KVLT 1340.", 18, blue)
	var pen := _line(rules.get("remarks", {}).get("number_one", "They're all listening now. Every one of them."), 24, Color(0.62, 0.08, 0.06))
	pen.add_theme_font_override("font", UITheme.font_manager)
	pen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	open()
