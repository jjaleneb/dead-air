class_name ProgramLog
extends Node
## Tonight's scheduled duties from the night file's "tasks", kept on the clipboard on
## the desk (program_log_panel.gd). Each one done in its window raises the ratings;
## each one let slip lowers them (points in data/ratings.json).
##
##   {"id": "sid_1", "type": "station_id", "at": "01:00", "label": "Station ID"}
##       read a station ID (click the board) within "within" minutes (default 5) of "at"
##   {"id": "diner", "type": "sponsor", "ad": "diner_ad", "before": "01:00", "label": "..."}
##       play that ad between "after" (default midnight) and "before"
##   {"id": "road", "type": "wire_read", "wire": "wx_0400", "label": "..."}
##       read that bulletin on air before "before" (default 5 AM)
##   {"id": "contest", "type": "contest", "call": "contest_n2_7", "after": "02:55", "before": "03:45"}
##       put the seventh caller (that call) on the air
##
## Every bulletin read on air also counts on its own (+wire_read), unless it has
## "truth": true (the vigil): that one brings complaints instead.

signal changed

const SHIFT_MINUTES := 300.0
const SEGUE_CAP := 5

var booth: Node
var director: NightDirector
var broadcast: Broadcast
## Each task plus "status": "pending" / "done" / "missed".
var tasks: Array = []
var _segues := 0


func setup(night_data: Dictionary) -> void:
	tasks.clear()
	_segues = 0
	for t in night_data.get("tasks", []):
		var task: Dictionary = t.duplicate()
		task["status"] = "pending"
		tasks.append(task)
	broadcast.station_id_read.connect(_on_station_id)
	broadcast.ad_completed.connect(_on_ad_completed)
	broadcast.segued.connect(_on_segue)
	changed.emit()


## Minutes since midnight on the shift clock, from the director's elapsed time.
func now_minutes() -> float:
	return minf(director.elapsed / director.duration, 1.0) * SHIFT_MINUTES


static func minutes(at: String) -> float:
	var p := at.split(":")
	return float(int(p[0]) * 60 + int(p[1])) if p.size() == 2 else 0.0


func window(task: Dictionary) -> Vector2:
	match task.get("type", ""):
		"station_id":
			var at := minutes(task.get("at", "01:00"))
			var w := float(task.get("within", 5))
			return Vector2(at - w, at + w)
		_:
			return Vector2(minutes(task.get("after", "00:00")), minutes(task.get("before", "05:00")))


func _process(_delta: float) -> void:
	if not director.running:
		return
	var now := now_minutes()
	for t in tasks:
		if t.status != "pending":
			continue
		if now > window(t).y:
			_missed(t)


func _on_station_id() -> void:
	var now := now_minutes()
	for t in tasks:
		if t.status == "pending" and t.get("type", "") == "station_id":
			var w := window(t)
			if now >= w.x and now <= w.y:
				_done(t)
				return


func _on_ad_completed(ad: Dictionary, _amount: int) -> void:
	var now := now_minutes()
	for t in tasks:
		if t.status == "pending" and t.get("type", "") == "sponsor" and t.get("ad", "") == ad.get("id", ""):
			var w := window(t)
			if now >= w.x and now <= w.y:
				_done(t)
				return


func _on_segue() -> void:
	if _segues < SEGUE_CAP:
		_segues += 1
		GameState.add_rating("segue")


## Called by the weather wire when a bulletin goes out on air.
func on_bulletin_read(bulletin: Dictionary) -> void:
	GameState.add_rating("truth_vigil" if bulletin.get("truth", false) else "wire_read")
	for t in tasks:
		if t.status == "pending" and t.get("type", "") == "wire_read" and t.get("wire", "") == bulletin.get("id", ""):
			_done(t)


# the contest winner on the air wins the contest; hanging up on them or letting
# the call ring out fumbles it

func on_call_ended(call_id: String, outcome: String) -> void:
	for t in tasks:
		if t.status == "pending" and t.get("type", "") == "contest" and t.get("call", "") == call_id:
			if outcome == "aired":
				_done(t)
			else:
				_missed(t)


## 5 AM: whatever's still open was missed.
func close_night() -> void:
	for t in tasks:
		if t.status == "pending":
			_missed(t)


func _done(t: Dictionary) -> void:
	t.status = "done"
	if t.get("type", "") != "wire_read":   # a bulletin read already counted itself
		GameState.add_rating(t.get("type", ""))
	changed.emit()


func _missed(t: Dictionary) -> void:
	t.status = "missed"
	GameState.add_rating(String(t.get("type", "")) + "_missed")
	changed.emit()
