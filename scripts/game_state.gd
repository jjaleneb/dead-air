extends Node
## Autoload singleton (Project Settings > Globals > Autoload, name "GameState").
## Holds everything that must survive between nights, and saves it to disk.
## Any script can reach it as `GameState`, e.g. GameState.set_flag("met_marge").
##
## Deliberately no `class_name`: the autoload name already makes `GameState`
## global, and a class_name with the same name would clash with it.

## Fired when the Static score changes (the booth makes the VHS look worse).
signal static_changed(level: int)
## Fired when the ratings share changes (the HUD shows it under the money).
signal rating_changed(share: float, delta: float)

## Three save slots, one file each. The game saves itself at the end of every night.
const SLOT_COUNT := 3
const SLOT_PATH := "user://save_slot_%d.json"
## Saves from before slots existed are moved into slot 1 the first time.
const OLD_SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

## Which slot is being played (1..SLOT_COUNT). The start screen picks it.
var slot: int = 1

var night: int = 1
## Hidden score that rises when the player breaks rules; decides the ending.
var static_level: int = 0
## Story switches, e.g. "call:trucker_n1:aired" -> true.
var flags: Dictionary = {}
## call id -> "aired" / "hung_up" / "missed"
var call_outcomes: Dictionary = {}
## Every logbook entry ever written: { "night": 1, "time": "12:06 AM", "text": "..." }
var logbook: Array = []
## Ids of songs played, in order (requests and endings will check these).
var songs_played: Array = []
## Money earned from ads, spent in the supply catalog between nights.
var money: int = 0
## Earned so far this night (shown on the end-of-night screen; not saved).
var earned_tonight: int = 0
## The station's ratings share: the job done well (requests, no dead air...) raises
## it, neglect lowers it. Rules in data/ratings.json. Saves from before it existed
## start at the "start" value.
var rating: float = 3.0
## One entry per finished night: {"night": 1, "share": 3.4, "delta": 0.4}.
var rating_history: Array = []
## Tonight's line items for the 5 AM ratings sheet: key -> {"count", "points"} (not saved).
var rating_tonight: Dictionary = {}
var rating_rules: Dictionary = {}
## Ids of everything bought from the catalog.
var owned: Array = []
## Which owned item fills each customisation slot, e.g. { "lamp_shade": "shade_red" }.
var equipped: Dictionary = {}


func _ready() -> void:
	var rf := FileAccess.open("res://data/ratings.json", FileAccess.READ)
	if rf:
		var parsed = JSON.parse_string(rf.get_as_text())
		rating_rules = parsed if parsed is Dictionary else {}
	_migrate_old_save()
	# Running the booth scene directly (F6, dev captures) plays slot 1;
	# the start screen calls start_new() / continue_slot() instead.
	load_game()


# ---------- save slots ----------

func slot_path(n: int) -> String:
	return SLOT_PATH % n


## Summary for the slot list: {} if empty, else night, money and when it was saved.
func slot_info(n: int) -> Dictionary:
	if not FileAccess.file_exists(slot_path(n)):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(slot_path(n)))
	if not data is Dictionary:
		return {}
	return {
		"night": int(data.get("night", 1)),
		"money": int(data.get("money", 0)),
		"saved_at": String(data.get("saved_at", "")),
		"ending": _ending_of(data.get("flags", {})),
	}


## "sign_off", "off_air" ... from a save's flags, or "" if the week isn't over.
func _ending_of(saved_flags) -> String:
	if not saved_flags is Dictionary:
		return ""
	for k in saved_flags:
		if String(k).begins_with("ending:"):
			return String(k).trim_prefix("ending:")
	return ""


## The slot saved most recently (for the Continue button), or 0 if there are none.
func latest_slot() -> int:
	var best := 0
	var best_time := ""
	for n in range(1, SLOT_COUNT + 1):
		var info := slot_info(n)
		if not info.is_empty() and String(info.saved_at) >= best_time:
			best = n
			best_time = info.saved_at
	return best


func start_new(n: int) -> void:
	slot = n
	reset()   # also writes the empty save into the slot


func continue_slot(n: int) -> void:
	slot = n
	load_game()


func delete_slot(n: int) -> void:
	if FileAccess.file_exists(slot_path(n)):
		DirAccess.remove_absolute(slot_path(n))


func _migrate_old_save() -> void:
	if FileAccess.file_exists(OLD_SAVE_PATH) and not FileAccess.file_exists(slot_path(1)):
		DirAccess.rename_absolute(OLD_SAVE_PATH, slot_path(1))


# ---------- story state ----------

func set_flag(flag: String, value: bool = true) -> void:
	flags[flag] = value


func has_flag(flag: String) -> bool:
	return flags.get(flag, false)


func record_call(call_id: String, outcome: String) -> void:
	if call_id.is_empty():
		return
	call_outcomes[call_id] = outcome
	# Also store it as a flag so night files can branch on it with "if_flag".
	set_flag("call:%s:%s" % [call_id, outcome])


func add_log_entry(time_text: String, text: String) -> void:
	logbook.append({ "night": night, "time": time_text, "text": text })


func record_song(song_id: String) -> void:
	if not song_id.is_empty():
		songs_played.append(song_id)


func add_money(amount: int) -> void:
	money += amount
	earned_tonight += amount


func owns(item_id: String) -> bool:
	return item_id in owned


## Buys a catalog item. Returns false if it's already owned or too expensive.
func buy(item: Dictionary) -> bool:
	var id: String = item.get("id", "")
	var price := int(item.get("price", 0))
	if owns(id) or money < price:
		return false
	money -= price
	owned.append(id)
	if item.has("slot"):
		equipped[item["slot"]] = id  # a newly bought shade goes straight on
	save_game()
	return true


func equip(slot_name: String, item_id: String) -> void:
	if owns(item_id):
		equipped[slot_name] = item_id
		save_game()


func add_static(amount: int, reason: String = "") -> void:
	static_level += amount
	print("Static +%d (%s) -> %d" % [amount, reason, static_level])
	static_changed.emit(static_level)


## Adds a ratings line item: `key` is one of the "points" in data/ratings.json.
func add_rating(key: String, count: int = 1) -> void:
	var pts := float(rating_rules.get("points", {}).get(key, 0.0)) * count
	if pts == 0.0:
		return
	var item: Dictionary = rating_tonight.get(key, {"count": 0, "points": 0.0})
	item.count += count
	item.points += pts
	rating_tonight[key] = item
	rating = maxf(0.0, snappedf(rating + pts, 0.01))
	print("Rating %+.2f (%s) -> %.2f" % [pts, key, rating])
	rating_changed.emit(rating, pts)


## Closes the night's book: records tonight's share and change.
func close_ratings() -> Dictionary:
	var before := float(rating_rules.get("start", 3.0)) if rating_history.is_empty() else float(rating_history.back().share)
	var entry := {"night": night, "share": rating, "delta": snappedf(rating - before, 0.01)}
	rating_history = rating_history.filter(func(e): return int(e.night) != night)
	rating_history.append(entry)
	return entry


func advance_night() -> void:
	night += 1
	save_game()


# ---------- saving ----------

func save_game() -> void:
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"night": night,
		"static_level": static_level,
		"flags": flags,
		"call_outcomes": call_outcomes,
		"logbook": logbook,
		"songs_played": songs_played,
		"money": money,
		"owned": owned,
		"equipped": equipped,
		"rating": rating,
		"rating_history": rating_history,
	}
	var file := FileAccess.open(slot_path(slot), FileAccess.WRITE)
	if file == null:
		push_error("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	_clear()
	if not FileAccess.file_exists(slot_path(slot)):
		return  # empty slot: keep the defaults
	var file := FileAccess.open(slot_path(slot), FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION:
		push_warning("Save file unreadable or from another version; starting fresh.")
		return
	# JSON has no integers, only numbers: 3 comes back as 3.0, so convert with int().
	night = int(data.get("night", 1))
	static_level = int(data.get("static_level", 0))
	flags = data.get("flags", {})
	call_outcomes = data.get("call_outcomes", {})
	logbook = data.get("logbook", [])
	songs_played = data.get("songs_played", [])
	money = int(data.get("money", 0))
	owned = data.get("owned", [])
	equipped = data.get("equipped", {})
	rating = float(data.get("rating", rating_rules.get("start", 3.0)))
	rating_history = data.get("rating_history", [])


func reset() -> void:
	_clear()
	save_game()


func _clear() -> void:
	night = 1
	static_level = 0
	flags = {}
	call_outcomes = {}
	logbook = []
	songs_played = []
	money = 0
	owned = []
	equipped = {}
	rating = float(rating_rules.get("start", 3.0))
	rating_history = []
	rating_tonight = {}
