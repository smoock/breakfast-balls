extends RefCounted

# Keep a single settled lie. Swing, result and replay animations are transient.
# Best scores are the only source of medals and unlocks, even after a retry.
const Stops = preload("res://game/personal_tour_stops.gd")
const Data = preload("res://game/data.gd")
const VERSION := 1
const WEB_KEY := "breakfast-balls.personal-tour"
const MAX_BYTES := 32768

var saved := true
var checkpoint: Dictionary:
	get: return _checkpoint.duplicate(true)
var _checkpoint := {}
var _stops := {}
var _bests := {}
var _serial := 0
var _path: String
var _read_only := false
var _previous := ""

func _init(stops: Array, path: String = "user://personal_tour.json") -> void:
	for stop in stops:
		_stops[stop.id] = stop
	_path = path
	_load_progress()

func best(id: String) -> int:
	return _bests.get(id, -1)

func medal(id: String) -> int:
	return Stops.medal(_stops[id], best(id)) if _stops.has(id) else 0

func unlocked(id: String) -> bool:
	for key in _stops:
		if key == id: return true
		if medal(key) == 0: return false
	return false

func next_id() -> String:
	return _checkpoint.id if not _checkpoint.is_empty() else goal_id()

func goal_id() -> String:
	# Complete the route first. After the finale, work on the earliest
	# bronze before recommending a silver. Keep a perfect season on 12.
	var suggestion: String = _stops.keys().back()
	var lowest := 3
	for id in _stops:
		var level := medal(id)
		if level == 0: return id
		if level < lowest:
			suggestion = id
			lowest = level
	return suggestion

func begin(id: String, state: Dictionary) -> int:
	if not unlocked(id) or not _valid_state(_stops[id], 0, state): return -1
	_serial = _serial % 2147483647 + 1
	_checkpoint = {"id":id, "attempt":_serial, "step":0, "state":state.duplicate(true)}
	_store()
	return _serial

func settle(attempt: int, step: int, state: Dictionary) -> bool:
	if _checkpoint.is_empty() or _checkpoint.attempt != attempt or step != _checkpoint.step + 1:
		return false
	if not _valid_state(_stops[_checkpoint.id], step, state): return false
	var previous: Dictionary = _checkpoint.state
	var holes_added: int = state.scores.size() - previous.scores.size()
	if holes_added != (1 if state.strokes == 0 else 0): return false
	if state.scores.slice(0, previous.scores.size()) != previous.scores: return false
	if not _valid_swing(_stops[_checkpoint.id], previous, _total(state), holes_added == 1): return false
	_checkpoint.step = step
	_checkpoint.state = state.duplicate(true)
	_store()
	return true

func finish(attempt: int, score: int) -> bool:
	if _checkpoint.is_empty() or _checkpoint.attempt != attempt: return false
	var id: String = _checkpoint.id
	var stop: Dictionary = _stops[id]
	if score == -1 and stop.kind == "strokes": return false
	if score != -1 and not _valid_score(stop, score): return false
	if stop.kind == "strokes":
		var state: Dictionary = _checkpoint.state
		if state.scores.size() != stop.holes.size() - 1 or not _valid_swing(stop, state, score, true):
			return false
	if score >= 0 and (best(id) < 0 or score < best(id)): _bests[id] = score
	abandon()
	return true

func abandon() -> void:
	_checkpoint = {}
	_store()

static func _count(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and value >= low and value <= high and int(value) == value

static func _valid_score(stop: Dictionary, value: Variant) -> bool:
	if stop.kind != "strokes": return _count(value, 0, 32768)
	var maximum := 0
	for hole in stop.holes:
		# A penalty on the last swing can exceed the pickup mark by one.
		maximum += Data.holes(stop.course)[hole][1] + 6
	return _count(value, stop.holes.size(), maximum)

static func _total(state: Dictionary) -> int:
	var total: int = state.strokes
	for score in state.scores: total += int(score)
	return total

static func _valid_swing(stop: Dictionary, previous: Dictionary, total: int, done: bool) -> bool:
	var delta := total - _total(previous)
	if delta == 1: return true
	if delta != 2: return false
	# A penalty can end a hole only by reaching the pickup limit.
	var hole: int = stop.holes[previous.scores.size()]
	return not done or previous.strokes + 2 >= Data.holes(stop.course)[hole][1] + 5

static func _valid_state(stop: Dictionary, step: int, state: Variant) -> bool:
	if not state is Dictionary or not state.get("scores") is Array or not state.get("pos") is Array:
		return false
	var hole: int = state.scores.size()
	if hole >= stop.holes.size() or hole > step: return false
	if step > 0 and stop.kind != "strokes": return false
	var holes: Array = Data.holes(stop.course)
	var minimum_swings := 0
	var maximum_swings := 0
	for i in hole:
		var pickup: int = holes[stop.holes[i]][1] + 5
		if not _count(state.scores[i], 1, pickup + 1): return false
		# Below pickup, the last swing must be a clean hole-out.
		minimum_swings += ceili((state.scores[i] + (1 if state.scores[i] < pickup else 0)) / 2.0)
		maximum_swings += mini(state.scores[i], pickup)
	var current: Array = holes[stop.holes[hole]]
	if not _count(state.get("strokes"), 0, current[1] + 4): return false
	minimum_swings += ceili(state.strokes / 2.0)
	if step < minimum_swings or step > maximum_swings + state.strokes: return false
	if state.strokes == 0: return state.pos.is_empty()
	if state.pos.size() != 3: return false
	for axis in state.pos:
		if not (axis is int or axis is float) or not is_finite(axis): return false
	return absf(state.pos[0]) <= 155 and absf(state.pos[1]) <= 330 \
		and state.pos[2] >= -current[2] * 0.9144 - 65 and state.pos[2] <= 45

func _read() -> Variant:
	if OS.has_feature("web"):
		# IndexedDB sync can lag a quick reload. Keep the entire snapshot in
		# one synchronous, atomic localStorage value, isolated from live play.
		return JavaScriptBridge.eval("try { localStorage.getItem('%s') || '' } catch { null }" % WEB_KEY, true)
	if not FileAccess.file_exists(_path): return ""
	var file := FileAccess.open(_path, FileAccess.READ)
	if not file: return null
	return file.get_as_text() if file.get_length() <= MAX_BYTES else ""

func _load_progress() -> void:
	var raw = _read()
	if not raw is String:
		_read_only = true
		saved = false
		return
	_previous = raw
	if raw.is_empty() or raw.length() > MAX_BYTES: return
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary: return
	var data: Dictionary = json.data
	if not _count(data.get("version"), VERSION, VERSION):
		# An older build must not overwrite a newer season file.
		if _count(data.get("version"), VERSION + 1, 2147483647):
			_read_only = true
			saved = false
		return
	if data.get("bests") is Dictionary:
		for id in _stops:
			var value = data.bests.get(id)
			if _valid_score(_stops[id], value): _bests[id] = int(value)
	if not _count(data.get("serial"), 1, 2147483647): return
	_serial = int(data.serial)
	var cp = data.get("checkpoint")
	if not cp is Dictionary or not cp.get("id") is String or not unlocked(cp.id): return
	if not _count(cp.get("attempt"), _serial, _serial) or not _count(cp.get("step"), 0, 1024): return
	if not _valid_state(_stops[cp.id], int(cp.step), cp.get("state")): return
	# JSON numbers are floats in Godot. Restore integer strokes, preserving
	# the full precision of the ball position.
	var scores := []
	for score in cp.state.scores: scores.append(int(score))
	_checkpoint = {"id":cp.id, "attempt":_serial, "step":int(cp.step),
		"state":{"scores":scores, "strokes":int(cp.state.strokes), "pos":cp.state.pos}}

func _store() -> void:
	# A stale tab can keep playing in memory without rolling another session
	# back to an older checkpoint or erasing a better score.
	saved = false
	if _read_only or _read() != _previous: return
	var raw := JSON.stringify({"version":VERSION, "serial":_serial,
		"bests":_bests, "checkpoint":_checkpoint}, "", true, true)
	if OS.has_feature("web"):
		# Read back the value. A successful setItem returns undefined, and the
		# web bridge can lose a boolean completion value from a try block.
		JavaScriptBridge.eval("try { localStorage.setItem('%s', %s) } catch {}" % [WEB_KEY, JSON.stringify(raw)], true)
		saved = _read() == raw
	else:
		saved = _write_file(raw)
	if saved: _previous = raw

func _write_file(raw: String) -> bool:
	# Replace only after the whole checkpoint and its bests have written.
	var temp := _path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file: return false
	var written := file.store_string(raw)
	file.flush()
	written = written and file.get_error() == OK
	file.close()
	if written and DirAccess.rename_absolute(temp, _path) == OK: return true
	DirAccess.remove_absolute(temp)
	return false
