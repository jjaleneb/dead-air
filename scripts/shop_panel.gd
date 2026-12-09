class_name ShopPanel
extends UIPanel
## The station supply catalog, shown after each shift. Spend ad money on
## upgrades (which change how the game plays) and decor (which changes the booth).
## Closing it (the "Start next shift" button or Esc) moves on to the next night.

signal bought(item: Dictionary)

const SHOP_PATH := "res://data/shop.json"

var items: Array = []
var _summary: Label
var _list: VBoxContainer


func _ready() -> void:
	super()
	use_paper_style()
	var body := build_frame("VALLEY BROADCAST SUPPLY  -  CATALOG", "Start next shift")
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 18)
	body.add_child(_summary)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	body.add_child(_list)

	var file := FileAccess.open(SHOP_PATH, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text()) if file else null
	items = parsed if parsed is Array else []


func open() -> void:
	_rebuild()
	super()


func _rebuild() -> void:
	_summary.text = "Tonight's ad money: $%d        In the drawer: $%d" % [
			GameState.earned_tonight, GameState.money]
	clear_children(_list)
	for item in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_list.add_child(row)

		var label := Label.new()
		label.text = "%s  ($%d)\n%s" % [item.name, int(item.price), item.desc]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 14)
		row.add_child(label)

		var button := Button.new()
		button.custom_minimum_size.x = 110
		_set_button(button, item)
		row.add_child(button)


## One button per item, whose text and action depend on whether you own it yet.
func _set_button(button: Button, item: Dictionary) -> void:
	var id: String = item.id
	var slot: String = item.get("slot", "")
	if not GameState.owns(id):
		button.text = "Buy"
		button.disabled = GameState.money < int(item.price)
		button.pressed.connect(_on_buy.bind(item))
	elif slot.is_empty():
		button.text = "Owned"
		button.disabled = true
	elif GameState.equipped.get(slot, "") == id:
		button.text = "In use"
		button.disabled = true
	else:
		button.text = "Use"
		button.pressed.connect(_on_equip.bind(item))


func _on_buy(item: Dictionary) -> void:
	if GameState.buy(item):
		bought.emit(item)
	# Rebuild on the next frame: this button is being pressed right now,
	# and freeing it mid-signal is asking for trouble.
	_rebuild.call_deferred()


func _on_equip(item: Dictionary) -> void:
	GameState.equip(item.slot, item.id)
	bought.emit(item)
	_rebuild.call_deferred()
