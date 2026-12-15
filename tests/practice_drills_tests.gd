extends SceneTree

const Drills = preload("res://game/practice_drills.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _initialize() -> void:
	var path := OS.get_cache_dir().path_join("breakfast-drills-%d.json" % Time.get_ticks_usec())
	var drills := Drills.new()
	var pin := Vector3(8,0,-9)
	check(Drills.finish_label(pin+Vector3.BACK, pin, pin+Vector3(-1,2,1),4.6) == "Short left  ·  4.6 ft away", "miss measured in the golfer's frame")
	check(Drills.finish_label(pin+Vector3.LEFT, pin, pin+Vector3(0,-2,1),3.3).begins_with("Right"), "right when facing east")
	drills.path = path
	drills.load_bests()
	drills.begin()
	for i in 3:
		check(drills.best(i) == "—" and drills.medal(i) == "", "fresh station %d" % i)
		drills.record(i, drills.radius(i) + 0.1, false, false, false)
		check(drills.last_medal == "" and drills.streak == 0, "outside target")
		check(drills.next_goal(i, drills.radius(i)+0.1) == "0.1 ft to bronze", "miss shows distance to target")
		drills.record(i, drills.radius(i), false, false, false)
		check(drills.last_medal == "BRONZE" and drills.improved, "outer target edge")
		drills.record(i, [3.0, 6.0, 12.0][i], false, false, false)
		check(drills.medal(i) == "SILVER", "silver edge")
		drills.record(i, [0.0, 3.0, 6.0][i], i == 0, false, false)
		check(drills.medal(i) == "GOLD" and drills.streak == 3, "gold and consecutive hits")
	check(not FileAccess.file_exists(drills.path), "disabled saving leaves no file")

	drills = Drills.new()
	drills.path = path
	drills.record(0, 0.01, false, false)
	check(drills.last_medal == "SILVER", "near miss cannot round to holed")
	check(drills.next_goal(0,0.01) == "Sink for gold", "only holing out earns putting gold")
	drills.record(0, 0.0, true, false)
	drills.record(1, 4.47, false, false)
	check(drills.best(1) == "4.5 ft" and drills.improved, "distance at HUD precision")
	drills.record(1, 4.46, false, false)
	check(not drills.improved and drills.streak == 4, "tie extends streak without a new distance best")
	drills.record(2, 0.0, false, true)
	check(drills.streak == 0 and drills.best(2) == "—" and drills.last_medal == "", "penalty clears streak without a best")
	drills.record(1, 14.0, false, false)
	check(drills.last_medal == "" and drills.medal(1) == "SILVER", "miss keeps best medal")
	drills.record(2, 20.0, false, false)
	drills.begin()
	check(drills.streak == 0 and not drills.improved and drills.last_medal == "", "new session")
	check(drills.best_streak == 4 and drills.medal(2) == "BRONZE", "begin retains bests")

	var next := Drills.new()
	next.path = drills.path
	next.load_bests()
	check(next.best_streak == 4 and next.streak == 0, "only record streak restores")
	check(next.best(0) == "0.0 ft" and next.medal(0) == "GOLD", "cup record restores")
	check(next.best(1) == "4.5 ft" and next.best(2) == "20.0 ft", "station records restore independently")
	var file := FileAccess.open(next.path, FileAccess.WRITE)
	file.store_string('{"tenths":[null, "bad", -4], "best_streak":"bad"}')
	file.close()
	next.load_bests()
	check(next.best_streak == 0 and next.best(0) == "—" and next.medal(1) == "" and next.best(2) == "—", "invalid save fields are ignored")
	DirAccess.remove_absolute(next.path)
	print("PRACTICE_DRILLS_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
