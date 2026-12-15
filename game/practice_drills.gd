extends RefCounted

# Putt, chip, pitch. Keep the displayed targets and medal cutoffs in feet.
const BRONZE := [6, 12, 24]
const SILVER := [3, 6, 12]
const GOLD := [0, 3, 6]

var path: String = "user://practice_drills.json"
var streak: int = 0
var last_medal: String = ""
var improved: bool = false
var best_streak: int = 0
var _tenths: Array[int] = [-1, -1, -1]

func begin() -> void:
	streak = 0
	last_medal = ""
	improved = false

func radius(station: int) -> float:
	return BRONZE[station]

func _award(station: int, distance: int) -> String:
	if distance < 0: return ""
	if distance <= GOLD[station] * 10: return "GOLD"
	if distance <= SILVER[station] * 10: return "SILVER"
	if distance <= BRONZE[station] * 10: return "BRONZE"
	return ""

func medal(station: int) -> String:
	return _award(station, _tenths[station])

func best(station: int) -> String:
	return "—" if _tenths[station] < 0 else "%.1f ft" % (_tenths[station] / 10.0)

static func finish_label(origin: Vector3, pin: Vector3, ball: Vector3, feet: float) -> String:
	# Describe the miss relative to the original line to the pin. Turning
	# the camera or deliberately aiming off the cup cannot reverse left/right.
	var line := Vector2(pin.x-origin.x, pin.z-origin.z).normalized()
	var miss := Vector2(ball.x-pin.x, ball.z-pin.z)
	var octant := posmod(roundi(line.angle_to(miss) / (PI/4.0)), 8)
	var side := ["Long", "Long right", "Right", "Short right", "Short", "Short left", "Left", "Long left"]
	return "%s  ·  %.1f ft away" % [side[octant], maxf(0.1, feet)]

func next_goal(station: int, feet: float) -> String:
	var distance := maxi(1, roundi(feet*10.0))
	match last_medal:
		"BRONZE": return "%.1f ft to silver" % ((distance-SILVER[station]*10)/10.0)
		"SILVER": return "Sink for gold" if station == 0 else "%.1f ft to gold" % ((distance-GOLD[station]*10)/10.0)
		"GOLD": return "Gold target hit"
		_: return "%.1f ft to bronze" % ((distance-BRONZE[station]*10)/10.0)

func record(station: int, feet: float, holed: bool, penalty: bool, save: bool = true) -> void:
	if penalty or not is_finite(feet) or feet < 0:
		begin()
		return
	# Compare at HUD precision. Only a confirmed hole-out can count as zero.
	var distance := 0 if holed else maxi(1, roundi(feet * 10.0))
	last_medal = _award(station, distance)
	streak = streak + 1 if last_medal != "" else 0
	improved = _tenths[station] < 0 or distance < _tenths[station]
	if improved: _tenths[station] = distance
	if not improved and streak <= best_streak: return
	best_streak = maxi(streak, best_streak)
	if save:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file: file.store_string(JSON.stringify({"tenths": _tenths, "best_streak": best_streak}))

func load_bests() -> void:
	_tenths.fill(-1)
	best_streak = 0
	if not FileAccess.file_exists(path): return
	var file := FileAccess.open(path, FileAccess.READ)
	if not file: return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary: return
	var distances = data.get("tenths")
	if distances is Array and distances.size() == _tenths.size():
		for i in _tenths.size():
			if _valid_count(distances[i]):
				_tenths[i] = int(distances[i])
	var longest = data.get("best_streak")
	if _valid_count(longest): best_streak = int(longest)

static func _valid_count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 2147483647 and int(value) == value
