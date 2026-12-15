extends SceneTree

const Main = preload("res://game/main.gd")
const Book = preload("res://game/yardage_book.gd")
const CARDS := [
	Rect2(Vector2(406, 18), Book.CARD_SIZE * 2.0),
	Rect2(Vector2(10, 108), Book.CARD_SIZE * 1.53),
	Rect2(Vector2(148, 8), Book.CARD_SIZE * 0.92)
]
var game: Node3D
var book: Book
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func tap_position(world: Vector3, card: Rect2) -> Vector2:
	var at := book.project(world, Rect2(Book.PLOT_ORIGIN, Book.PLOT_SIZE))
	return card.position + at * (card.size / Book.CARD_SIZE)

func check_page(heading: float, power: float) -> void:
	book._prepare(game)
	var reach: float = game.club_range() * game.YARD
	var point: Vector3 = game.ball_pos + Vector3(sin(heading), 0, -cos(heading)) * reach * power
	for card: Rect2 in CARDS:
		game.plan_power(0.0)
		check(book.plan_at(game, tap_position(point, card), card), "accepts tap on plot")
		check(absf(game.aim - heading) < 0.0001, "scale and origin preserve bearing")
		check(is_equal_approx(game.preview_power(), power), "distance sets selected club power")
		check(game.preview.target == game.marker.position, "marker follows the projected line")
		check(game.state == "aim" and game.players[0].strokes == 0, "planning costs no stroke")
		for y in [0.0, 0.08, 0.96, 1.1]:
			check(not book.plan_at(game, card.position + card.size * Vector2(0.5, y), card), "ignore margins and legend")

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.records_enabled = false
	game.round_length = 18
	game.start_round()
	book = game.hud.yardage_book
	check_page(0.08, 0.65)
	check(not book.green_detail, "tee uses the hole plan")
	var card: Rect2 = CARDS[0]
	var pin := tap_position(game.course.pin, card)
	var before: float = game.aim
	game.online.active = true
	check(not book.plan_at(game, pin, card), "spectator cannot change the plan")
	game.online.active = false
	game.begin_charged_swing()
	check(not book.plan_at(game, pin, card), "charged swing locks the plan")
	game.cancel_swing_input()
	game.pause_play()
	check(not book.plan_at(game, pin, card), "pausing locks the plan")
	game.resume_play()
	check(game.aim == before and is_equal_approx(game.preview_power(), 0.65), "ignored taps preserve aim and power")
	check(book.plan_at(game, pin, card) and game.preview_power() == 1.0, "distant target caps power")
	game.start_practice()
	check_page(-0.32, 0.71)
	check(book.green_detail and "ft" in game.preview_distance_text(), "green inset uses feet")
	var plot := Rect2(Book.PLOT_ORIGIN, Book.PLOT_SIZE)
	var segments := book._aim_segments(game, plot, plot.grow(-7))
	check(segments.size() > 2, "guide follows the sampled putt")
	check(segments[0] == book.project(game.ball_pos, plot), "path starts at ball")
	check(segments[-1] == book.project(game.preview.target, plot), "path ends at projected rest")
	var mid := segments[segments.size() >> 1]
	var nearest := Geometry2D.get_closest_point_to_segment(mid, segments[0], segments[-1])
	check(mid.distance_to(nearest) > 0.2, "break remains visible on the sheet")
	var clipped := book._aim_segments(game, plot, Rect2(segments[0] - Vector2(10, 10), Vector2(20, 20)))
	check(clipped.size() >= 2 and clipped[-1].distance_to(segments[0]) <= 14.15, "guide clips at the page edge")
	var dashes := Book._dashes(clipped)
	check(dashes.size() >= 2 and dashes.size() % 2 == 0, "dashes drawn in pairs")
	game.free()
	print("YARDAGE_PLAN_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
