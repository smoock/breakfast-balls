extends SceneTree

# Run headless for geometry checks. With a display, pass -- --output=/tmp/pages
# to also capture the enlarged tee and green pages at their actual HUD size.
const Main = preload("res://game/main.gd")
const Book = preload("res://game/yardage_book.gd")
const PLOT := Rect2(Vector2.ZERO, Book.PLOT_SIZE)
var game: Node3D
var book: Book
var output := ""
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: Hole %d %s" % [game.hole_index+1, label])

func mapped(p: Vector2) -> bool:
	var ink := book.terrain._project(p)
	var overlay := book.project(Vector3(p.x,0,p.y), PLOT)
	return PLOT.has_point(ink) and ink.distance_to(overlay) < 0.001

func check_page(detail: bool) -> void:
	var course: Node3D = game.course
	book._prepare(game)
	check(book.green_detail == detail, "switches to the correct scale")
	check(mapped(Book.xz(game.ball_pos)) and mapped(Book.xz(course.pin)), "ball and flag align with the terrain")
	if not detail:
		for crossing: Vector4 in course.bridges:
			var center := Vector2(crossing.x, crossing.y)
			var half := Vector2(crossing.z, crossing.w)
			check(mapped(center-half) and mapped(center+half), "both ends of the bridge fit")
	var fits := true
	for ring in course.layout.green:
		for i in range(0,ring.size(),2):
			if not mapped(course.green_center + Vector2(ring[i],ring[i+1])*0.1):
				fits = false
				break
	check(fits, "entire green fits the sheet")
	var flag := book.project(course.pin, PLOT)
	for guide in book._guides:
		var distance := float(guide.text) * (Book.FOOT if detail else Book.YARD)
		var radius := distance * book.terrain.units
		for point: Vector2 in guide.points:
			if absf(flag.distance_to(point)-radius) > 0.001:
				check(false, "distance arc misses its pin-centred radius")
				return
	check(not book._guides.is_empty(), "distance labels fit")

func capture(view: String) -> void:
	if output.is_empty(): return
	game.hud.reading_book = true
	game.hud.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(game.hud.reading_book, "book stays open for capture")
	var page := root.get_texture().get_image().get_region(Rect2i(game.hud.ENLARGED_BOOK))
	var file := "hole-%02d-%s.png" % [game.hole_index+1,view]
	check(page.save_png(output.path_join(file)) == OK, "saves " + file)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_empty() and (DisplayServer.get_name() == "headless"
			or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK):
		printerr("Page captures require a display and a writable --output=/absolute/path")
		quit(1)
		return
	root.disable_3d = true
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.start_round()
	book = game.hud.yardage_book
	for index in game.round_holes:
		if index != game.hole_index:
			game.round_position = index
			game.hole_index = index
			game.start_hole()
		check_page(false)
		var route := book.world
		await capture("tee")
		var putt: Vector2 = Book.xz(game.course.pin) + Vector2(-1.5,2.5)
		game.players[0].pos = game.course.ground_point(putt.x,putt.y)
		game._prepare_turn()
		check_page(true)
		check(book.world.size.y < route.size.y, "green view enlarges the putting surface")
		await capture("green")
		await process_frame
	game.free()
	print("YARDAGE_SHAPES_TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
