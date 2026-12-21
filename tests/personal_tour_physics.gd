extends SceneTree

# Play bronze, silver and gold in order, using Retry between attempts.
# Each route lists the power percentages with the starting club at each lie.
# Less ambitious putts leave longer routes to the cup on the same holes.
const Main = preload("res://game/main.gd")
const Tour = preload("res://game/personal_tour_stops.gd")
const ROUTES := {
	"first_pour": [[82], [90], [95]],
	"sea_breeze": [[90], [90], [90]],
	"running_start": [[70], [73], [75]],
	"side_order": [[59], [62], [70]],
	"creek_crossing": [[66], [71], [74]],
	"sand_save": [[50], [54], [59]],
	"read_the_break": [[45], [55], [59]],
	"double_green": [[59,8,12], [59,20], [59]],
	"up_and_down": [[74,10,9,10], [74,10,17], [74,26]],
	"links_pair": [
		[91,20,30,12,10, 92,20,30,25],
		[91,20,30,25, 92,20,30,25],
		[91,55,8, 92,55,10],
	],
	"island_time": [
		[100,93,15,10,10,15, 92,15,15,15,16],
		[100,93,15,10,25, 92,15,15,31],
		[100,93,46, 92,59],
	],
	"sunday_special": [
		[100,85,77,59, 93,18,20,20,18, 100,100,20,20,20,20,20,15,8],
		[100,85,77,59, 93,20,20,35, 100,100,30,30,30,26],
		[100,85,77,59, 93,59, 100,100,59,11],
	],
}

# First-shot adjustments on the phone HUD. A tap is one degree with a
# club or 1/4 degree with the putter. Single-shot retries keep the last aim.
const TAPS := {
	"sea_breeze": [0, -1, -2],
	"read_the_break": [0, 0, 10],
	"double_green": [0, 0, -14],
}

var game: Node3D
var checks := 0
var failures := 0
var shots := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func swing(power: int) -> void:
	game.plan_power(power / 100.0)
	game.begin_charged_swing()
	# Release on the first square-face beat in the visible power hold.
	var period: float = PI / (5.6 * game.contact_speed())
	var time := ceilf(game.planned_power / game.POWER_RATE / period) * period
	game._process(time)
	check(game.power_ready(), "reachable release for %s" % game.tour.stop.id)
	game.release_charged_swing()
	shots += 1
	check(game.state == "flight" and game.shot_face == 0, "centered contact launches the ball")
	for frame in 2400:
		if game.state != "flight": break
		game._physics_process(1.0 / Engine.physics_ticks_per_second)
	check(game.state in ["result", "tour_result"], "ball settles within 40 seconds")
	check(not "PENALTY" in game.result_title and not "PICKUP" in game.result_title, "complete each hole without relief")
	if game.state == "result": game.advance_turn()
	if game.state == "scorecard": game.next_hole()

func play(stop: Dictionary, level: int) -> void:
	check(game.tour.stop.id == stop.id and game.tour.progress.unlocked(stop.id), "ready for " + stop.id)
	if game.state == "tour_result": game.tour.retry()
	else: game.tour.play()
	check(game.state == "aim" and game.course_index == stop.course and game.round_holes == stop.holes,
		"playable course and card for " + stop.id)
	var taps: int = TAPS[stop.id][level - 1] if TAPS.has(stop.id) else 0
	for tap in absi(taps):
		game.hud.mobile_play._activate("aim:1" if taps > 0 else "aim:-1")
	for power in ROUTES[stop.id][level - 1]:
		if game.state != "aim":
			check(false, "unexpected end of route for " + stop.id)
			return
		swing(power)
	var value: int = game.tour.score
	var label := "%s on %s" % [Tour.MEDALS[level - 1], stop.title]
	print("  %s  ·  %s" % [label, Tour.format_score(stop, value)])
	check(game.state == "tour_result" and game.tour.medal == level, "earn " + label)
	check(game.tour.progress.best(stop.id) == value and game.tour.progress.medal(stop.id) == level, "save " + label)
	check(not game.tour.feedback.is_empty() and not game.tour.next_goal.is_empty(), "feedback for " + stop.id)
	if stop.kind == "strokes":
		check(game.players[0].scores.size() == stop.holes.size() and game.total_score(0) == value,
			"every hole counts once on " + stop.id)
	if level == 3: game.tour.advance()

func run() -> void:
	var path := OS.get_cache_dir().path_join("breakfast-season-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	game = Main.new()
	game.tour.path = path
	game.leaderboard_path = path + ".records"
	game.preferences_path = path + ".cfg"
	game.drills.path = path + ".practice"
	game.sound_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.tour.open()
	check(Tour.STOPS.size() == 12 and ROUTES.size() == 12, "full season")
	for stop in Tour.STOPS:
		for level in [1, 2, 3]:
			play(stop, level)
			if failures: break
			await process_frame
		if failures: break
	check(game.state == "tour_recap", "final shot leads to the season recap")
	game.return_to_menu()
	game.free()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("PERSONAL_TOUR_PHYSICS: %d shots, %d checks, %d failures" % [shots, checks, failures])
	quit(1 if failures else 0)
