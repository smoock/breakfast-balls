extends SceneTree

# Use full launches on level turf to isolate the line and pace at the lip.
const Main = preload("res://game/main.gd")
const FlatGreen = preload("res://tests/putt_test_course.gd")
const STEP := 1.0 / 60.0
var game: Main
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func check_geometry() -> void:
	var cup: MeshInstance3D = game.course.get_node("Cup")
	var vertices: PackedVector3Array = cup.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var rim := 0
	var depth := 0.0
	var radius_error := 0.0
	for v in vertices:
		var world := v + cup.position
		var below: float = game.course.height_at(world.x,world.z) - world.y
		depth = maxf(depth,below)
		if absf(below) < 0.001:
			rim += 1
			radius_error = maxf(radius_error,absf(Vector2(v.x,v.z).length()-Main.CupMotion.RADIUS))
	check(rim >= 32 and radius_error < 0.001, "sloped opening follows the collision radius")
	check(absf(depth-Main.Course.CUP_DEPTH) < 0.001 and depth > game.ball.mesh.radius*2,
		"cup floor is below the entire ball")
	check(is_equal_approx(game.ball.mesh.radius,Main.CupMotion.BALL_RADIUS), "cover and collision radii match")

func settle() -> Dictionary:
	var path := {"depth":0.0, "hop":0.0, "turn":0.0, "below":0, "entry":Vector3.ZERO}
	var previous := Vector2.ZERO
	for tick in 900:
		if game.state != "flight": break
		game._physics_process(STEP)
		if game.state != "flight": break
		var height := game.ball.position.y-Main.BALL_RADIUS
		if game.lip_bounce: path.hop = maxf(path.hop,height)
		if game.cup_motion == null: continue
		if path.entry == Vector3.ZERO: path.entry = game.velocity
		path.depth = maxf(path.depth,-height)
		var offset := game._cup_offset(game.ball_pos)
		if game.ball.position.y < 0:
			path.below += 1
			check(game.ball.visible and not game.players[0].done, "drop is visible before scoring")
			check(offset.length()+Main.BALL_RADIUS <= Main.Course.CUP_RADIUS+0.0001, "cover clears liner")
		elif offset.length() > Main.Course.CUP_RADIUS-Main.BALL_RADIUS and previous != Vector2.ZERO:
			path.turn += previous.angle_to(offset)
		previous = offset
	if game.state == "replay": game.end_replay()
	check(game.state == "result" and game.shot_time < 10.0, "shot settles without timing out")
	return path

func play(offset: float, distance: float, expected: bool, chip := false, fast := false) -> Dictionary:
	var player: Dictionary = game.players[0]
	player.done = false
	player.strokes = 2
	player.pos = Vector3(offset, Main.BALL_GROUND_CLEARANCE, 0.0 if chip else 4.0)
	game._prepare_turn()
	game.aim = 0.0
	if chip:
		game.select_club(9)
		game.set_shot_style(2)
	game.shoot(distance/(game.club_range()*Main.YARD))
	if fast: game.toggle_speed()
	var path := settle()
	check(player.done == expected and game.ball.visible != expected,
		"offset %.2f m, distance %.2f m, expected hole-out %s" % [offset,distance,expected])
	return path

func check_putts() -> void:
	var drop := play(0.0,4.0,true)
	check(drop.below >= 5 and drop.depth > 0.25, "ball descends progressively into the hole")
	game._begin_replay("TEST")
	var replay_drop := false
	for frame in 360:
		if game.state != "replay": break
		game._process(STEP)
		if game.ball.visible and game.ball.position.y < -Main.BALL_RADIUS:
			replay_drop = true
	check(replay_drop and game.state == "result" and not game.ball.visible, "replay shows the drop and restores the result")
	check(game.players[0].strokes == 3, "replay scores no additional stroke")
	play(0.0,3.7,false)
	var hard := play(0.0,6.7,false)
	check(hard.depth > 0.01 and hard.hop > 0.04 and game.ball_pos.z < -Main.Course.CUP_RADIUS,
		"overhit centre putt dips, hits the back lip and hops clear")
	var finish := game.ball_pos
	var trail := game.trail.duplicate()
	play(0.0,6.7,false,false,true)
	check(finish == game.ball_pos and trail == game.trail,"fast forward preserves the entire rebound")
	for side in [-1.0,1.0]:
		play(side*0.14,4.2,true)
		play(side*0.14,5.2,false)
		play(side*0.44,4.0,false)
		var graze := play(side*0.239,4.0,false)
		check(graze.entry != Vector3.ZERO, "a grazing putt touches the rim and settles")
		var soft := play(side*0.17,4.2,true)
		var firm := play(side*0.17,4.4,false)
		check(soft.turn*side < -0.8 and firm.turn*side < -2.0, "both paces trace the rim on side %d" % side)
		check(game.ball_pos.x*side < -0.24, "lip-out redirects across the line")
		var miss := game.ball_pos
		game.advance_turn()
		check(game.ball_pos == miss and game.players[0].strokes == 3, "near miss keeps its lie and stroke")
		game.plan_at(Vector2.ZERO)
		game.shoot(game.preview_power())
		settle()
		check(game.players[0].done and game.players[0].strokes == 4, "short follow-up drops for par")

func check_approaches(flat: FlatGreen) -> void:
	flat.pin = Vector3(0,0,-20)
	flat.test_lie = "FAIRWAY"
	flat.transition = true
	var rolling := play(0.0,15.4,true,true)
	check(rolling.below > 0 and game.shot_roll > 4.0, "fairway chip rolls into the opening")
	var miss := play(0.4,15.0,false,true)
	check(miss.depth == 0.0 and is_equal_approx(game.ball_pos.x,0.4), "no capture or attraction outside the rim")
	var hot := play(0.0,17.5,false,true)
	check(hot.depth > 0.0 and hot.hop > 0.05, "fast chip rebounds from the far edge")
	var dunk := play(0.0,20.05,true,true)
	check(dunk.entry.y < -4.0 and dunk.below >= 3, "airborne chip enters before turf bounce")
	var flyover := play(0.0,24.0,false,true)
	check(flyover.entry == Vector3.ZERO and game.ball_pos.z < -24, "airborne crossing clears the hole")
	var clip := Main.CupMotion.new(Vector2(0,-Main.Course.CUP_RADIUS+0.001),Vector3(0,-14,-22))
	var outcome := clip.advance(STEP/Main.ShotGuide.SUBSTEPS)
	check(outcome == Main.CupMotion.Outcome.OUT and clip.velocity.y>0 and clip.velocity.length()<6,
		"steep contact on the far edge rebounds and loses speed")

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.start_round()
	check_geometry()
	var flat := FlatGreen.new()
	flat.pin = Vector3.ZERO
	flat.tee = Vector3(0,0,100)
	game.add_child(flat)
	game.course = flat
	game.wind = Vector2.ZERO
	check_putts()
	check_approaches(flat)
	game.free()
	print("PUTTING_PRECISION_TESTS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
