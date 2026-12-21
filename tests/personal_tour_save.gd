extends SceneTree

const Save = preload("res://game/personal_tour_save.gd")
const Stops = preload("res://game/personal_tour_stops.gd")
const OPEN := Stops.STOPS[0]
const SECOND := Stops.STOPS[1]
const FINAL := Stops.STOPS[11]
const ROUTE := [OPEN, SECOND, FINAL]
const FRESH := {"scores":[], "strokes":0, "pos":[]}
const LIE := [1.541235089, 0.224185, -74.0463528]

var path := "user://tour-test-%d.json" % Time.get_ticks_usec()
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func write(raw: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(raw)
	file.close()

func _initialize() -> void:
	var progress := Save.new(ROUTE, path)
	check(progress.next_id() == OPEN.id and progress.best(OPEN.id) == -1, "fresh profile")
	check(progress.begin(FINAL.id, FRESH) == -1 and progress.begin("unknown", FRESH) == -1, "locked and unknown")
	var attempt := progress.begin(OPEN.id, FRESH)
	check(progress.saved and attempt > 0, "first checkpoint persists")
	progress = Save.new(ROUTE, path)
	check(progress.checkpoint.attempt == attempt and progress.checkpoint.state == FRESH, "reload before first shot")
	check(not progress.settle(attempt, 1, {"scores":[], "strokes":1, "pos":LIE}), "single shots finish directly")
	check(progress.finish(attempt, -1) and progress.best(OPEN.id) == -1, "penalty gives no result")
	check(not progress.finish(attempt, 0), "no double finish")
	var stale_tab := Save.new(ROUTE, path)
	attempt = progress.begin(OPEN.id, FRESH)
	check(progress.finish(attempt, OPEN.goals[0] + 1) and not progress.unlocked(SECOND.id), "near miss leaves next locked")
	attempt = progress.begin(OPEN.id, FRESH)
	check(progress.finish(attempt, OPEN.goals[0]) and progress.unlocked(SECOND.id), "exact bronze unlocks")
	var stale_attempt := stale_tab.begin(OPEN.id, FRESH)
	check(stale_tab.finish(stale_attempt, OPEN.goals[0] + 20) and not stale_tab.saved, "stale session cannot erase progress")
	progress = Save.new(ROUTE, path)
	check(not progress.finish(attempt, 0) and progress.medal(OPEN.id) == 1, "settled result cannot repeat after reload")
	attempt = progress.begin(OPEN.id, FRESH)
	check(progress.finish(attempt, OPEN.goals[0] + 9) and progress.best(OPEN.id) == OPEN.goals[0], "worse replay")
	attempt = progress.begin(SECOND.id, FRESH)
	check(progress.finish(attempt, 0) and progress.medal(SECOND.id) == 3, "hole out stays zero")
	var reordered := Save.new([SECOND, OPEN, FINAL], path)
	check(reordered.best(OPEN.id) == OPEN.goals[0] and reordered.best(SECOND.id) == 0, "stable IDs survive reordering")

	var stale := progress.begin(FINAL.id, FRESH)
	attempt = progress.begin(FINAL.id, FRESH)
	var first := {"scores":[], "strokes":2, "pos":LIE.duplicate()}
	check(not progress.settle(stale, 1, first) and not progress.finish(stale, -1), "retry rejects stale swing")
	check(progress.settle(attempt, 1, first), "penalty counts as one settled swing and two strokes")
	first.pos.clear()
	progress.checkpoint.state.scores.append(100)
	check(progress.checkpoint.state.pos == LIE and progress.checkpoint.state.scores.is_empty(), "checkpoint snapshots are independent")
	progress = Save.new(ROUTE, path)
	check(progress.next_id() == FINAL.id and progress.checkpoint.state.strokes == 2 and progress.checkpoint.state.pos == LIE, "exact settled lie restored")
	check(not progress.settle(attempt, 1, {"scores":[3], "strokes":0, "pos":[]}), "duplicate settlement ignored")
	check(not progress.settle(attempt, 3, {"scores":[3], "strokes":0, "pos":[]}), "skipped swing ignored")
	check(not progress.finish(attempt, 3), "cannot finish short round after one hole")
	check(not progress.settle(attempt, 2, {"scores":[4], "strokes":0, "pos":[]}), "penalty cannot sink a ball")
	check(progress.settle(attempt, 2, {"scores":[3], "strokes":0, "pos":[]}), "save next tee immediately")
	progress = Save.new(ROUTE, path)
	check(progress.checkpoint.state.scores == [3] and progress.checkpoint.step == 2, "hole completed exactly once")
	check(not progress.settle(attempt, 3, {"scores":[2], "strokes":2, "pos":LIE}), "previous hole immutable")
	check(progress.settle(attempt, 3, {"scores":[3, 1], "strokes":0, "pos":[]}), "next hole")
	check(not progress.finish(attempt, 6) and not progress.finish(attempt, -1), "penalty cannot finish a round early")
	check(progress.finish(attempt, 5) and not progress.finish(attempt, 5), "finale awards once")
	progress = Save.new(ROUTE, path)
	check(progress.checkpoint.is_empty() and progress.medal(FINAL.id) == 3 and progress.next_id() == OPEN.id, "completed season suggests improvement")
	progress.begin(SECOND.id, FRESH)
	check(Save.new(ROUTE, path).next_id() == SECOND.id, "resume takes precedence over suggestions")
	progress.abandon()
	check(Save.new(ROUTE, path).checkpoint.is_empty(), "abandon persisted")
	check(not FileAccess.file_exists(path + ".tmp"), "atomic replace complete")

	test_pickup()
	test_malformed()
	DirAccess.remove_absolute(path)
	print("PERSONAL_TOUR_SAVE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func test_pickup() -> void:
	write("")
	var stop: Dictionary = Stops.STOPS[7]
	var progress := Save.new([stop], path)
	var attempt := progress.begin(stop.id, FRESH)
	var pickup: int = Save.Data.holes(stop.course)[stop.holes[0]][1] + 5
	for step in range(1, pickup):
		check(progress.settle(attempt, step, {"scores":[], "strokes":step, "pos":LIE}), "ordinary stroke before pickup")
	check(progress.finish(attempt, pickup + 1), "pickup after a final penalty")
	check(Save.new([stop], path).best(stop.id) == pickup + 1, "pickup score restored without a medal")

func test_malformed() -> void:
	for raw in ["{", "null", "[]", "", "X".repeat(Save.MAX_BYTES + 1)]:
		write(raw)
		check(Save.new(ROUTE, path).next_id() == OPEN.id, "damaged save starts fresh")
	var data := {"version":1, "serial":7, "bests":{OPEN.id:1, SECOND.id:0, FINAL.id:0},
		"checkpoint":{"id":FINAL.id, "attempt":7, "step":1, "state":{}}}
	for bad in [null, true, "7", -1, 1.5, 1000000, [], {}]:
		data.bests[SECOND.id] = bad
		write(JSON.stringify(data))
		var progress := Save.new(ROUTE, path)
		check(progress.medal(OPEN.id) == 3 and progress.best(SECOND.id) == -1 and progress.best(FINAL.id) == -1, "bad score isolated")
	data.bests[SECOND.id] = 0
	for bad in [null, [], {}, FRESH, {"scores":[1, 1, 1], "strokes":0, "pos":[]}, {"scores":[2], "strokes":0, "pos":[]},
		{"scores":[-1], "strokes":0, "pos":[]}, {"scores":[], "strokes":1.5, "pos":LIE},
		{"scores":[], "strokes":1, "pos":[1, 2]}, {"scores":[], "strokes":1, "pos":["4", 2, 3]},
		{"scores":[], "strokes":1, "pos":[156, 0, 0]}, {"scores":[], "strokes":3, "pos":LIE}]:
		data.checkpoint.state = bad
		write(JSON.stringify(data))
		var progress := Save.new(ROUTE, path)
		check(progress.checkpoint.is_empty() and progress.medal(SECOND.id) == 3, "invalid checkpoint leaves bests intact")
	data.checkpoint.state = {"scores":[], "strokes":1, "pos":LIE}
	data.checkpoint.attempt = 6
	write(JSON.stringify(data))
	check(Save.new(ROUTE, path).checkpoint.is_empty(), "stale attempt cannot resume")
	data.checkpoint.attempt = 7
	data.bests.clear()
	write(JSON.stringify(data))
	check(Save.new(ROUTE, path).checkpoint.is_empty(), "locked attempt cannot resume")
	data.version = Save.VERSION + 1
	var future := JSON.stringify(data)
	write(future)
	var older := Save.new(ROUTE, path)
	older.begin(OPEN.id, FRESH)
	check(not older.saved and FileAccess.get_file_as_string(path) == future, "newer save protected")
