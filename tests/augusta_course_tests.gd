extends SceneTree

# Rebuild each hole and inspect the playable surfaces in world coordinates.
# Positive approach offsets on Z are short of the green, negative ones long.
const Course = preload("res://game/course.gd")
const Data = preload("res://game/data.gd")
const YARD := 0.9144
const YARDS := [445, 585, 350, 240, 495, 180, 450, 570, 460,
	495, 520, 155, 545, 440, 550, 170, 450, 465]
var course := Course.new()
var checks := 0
var failures := 0
var max_grade := 0.0
var max_error := 0.0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: Hole %d %s" % [course.hole_index + 1, label])

func lie(point: Vector2) -> String:
	return course.lie_at(Vector3(point.x, 0, point.y))

func height(point: Vector2) -> float:
	return course.height_at(point.x, point.y)

func route(t: float) -> Vector2:
	var z := -course.length_m * t
	return Vector2(course.center_x(z), z)

func check_route(tees: int = 0) -> void:
	# Integrate the actual centerline to the middle of the green independently
	# of the length solver. The offset flag moves without changing the card.
	var previous := Vector2(course.tee.x, course.tee.z)
	var start := -course.tee.z / course.length_m
	var metres := 0.0
	for i in range(1, 513):
		var point := route(lerpf(start, 1.0, i / 512.0))
		metres += previous.distance_to(point)
		previous = point
	var yards := Data.hole_yards(course.hole_index, tees)
	var error := absf(metres / YARD - yards)
	max_error = maxf(max_error, error)
	if tees == 0:
		check(yards == YARDS[course.hole_index], "championship yardage")
	check(error < 0.1, "route %.2f yd should measure %d yd" % [metres / YARD, yards])
	check(previous.distance_to(course.green_center) < 0.01, "route reaches green center")
	check(course.lie_at(course.tee) == "TEE", "starts on the tee")
	var tee := Vector2(course.tee.x, course.tee.z)
	for side in [Vector2.LEFT, Vector2.RIGHT]:
		check(absf(height(tee + side * 5.0) - height(tee)) < 0.01, "level tee markers")

func check_green() -> void:
	var cup := Vector2(course.pin.x, course.pin.z)
	var uv := course.green_uv(cup)
	check(lie(cup) == "GREEN" and uv.length() < 1.0, "cup on putting surface")
	check(absf(height(cup) + 0.1 - course.pin.y) < 0.001, "cup seated on terrain")
	check(course.green_point(uv).distance_to(cup) < 0.01, "cup survives green projection")
	for i in 8:
		var rim := Vector2.from_angle(TAU * i / 8.0)
		check(lie(cup + rim * 1.5) == "GREEN", "clear putting surface around cup")
		check(course.green_bounds.has_point(course.green_point(rim)), "bounds contain rim")
		check(lie(course.green_point(rim * 1.04)) != "GREEN", "outside rim is off green")
	# Match the terrain samples used for roll. Strong transitions should sit
	# between shelves, leaving the actual hole on a playable grade.
	var dx := Vector2(0.3, 0)
	var dz := Vector2(0, 0.3)
	var grade := Vector2(height(cup+dx)-height(cup-dx), height(cup+dz)-height(cup-dz)).length() / 0.6
	max_grade = maxf(max_grade, grade)
	check(grade <= 0.05, "cup sits on %.2f%% grade" % (100 * grade))

func check_hole(number: int) -> void:
	var center := course.green_center
	var climb := height(center) - height(route(0.0))
	match number:
		1:
			check(climb > 5 and center.x > 20, "uphill right bend")
		2:
			check(center.x < -80 and climb < -12, "downhill left sweep")
		3:
			check(lie(center + Vector2(-14, 6)) == "BUNKER" and course.bunkers.size() == 5, "left trap and four driving bunkers")
		4:
			check(climb < -4 and course.bunkers.size() == 2, "downhill par three between bunkers")
		5:
			check(climb > 12 and lie(route(0.6) + Vector2.LEFT * 17) == "BUNKER", "inside of rising left turn guarded by sand")
		6:
			check(climb < -8 and height(center + Vector2(8,-4)) > height(center) + 0.5, "high tee and raised back-right shelf")
		7:
			check(course.fairway_width(route(0.6).y) < 16 and course.bunkers.size() == 5, "narrow drive and five greenside traps")
		8:
			check(climb > 20 and height(center + Vector2(-16, 9)) > height(center) + 1, "climb to a mounded target")
		9:
			var valley := height(route(0.62))
			check(valley < height(route(0.0)) - 15 and valley < height(center) - 12, "valley before steep approach")
			check(height(center) > height(center + Vector2(0,14)) + 1, "false front")
		10:
			check(climb < -28 and center.x < -80, "long downhill bend")
			check(lie(route(0.83)) == "BUNKER", "central cross bunker")
		11:
			check(lie(center + Vector2(-20, 4)) == "WATER", "pond tight on left")
			check(lie(center + Vector2(20, 10)) == "FAIRWAY", "dry bailout right")
		12:
			check(course.green_point(Vector2.RIGHT).y < course.green_point(Vector2.LEFT).y - 6, "right end requires longer carry")
			check(lie(center + Vector2(0, 23)) == "WATER" and course.bunkers.size() == 3, "creek crossing and three traps")
		13:
			var elbow := route(0.56)
			check(lie(elbow + Vector2.LEFT * (course.fairway_width(elbow.y) + 6)) == "WATER", "stream hugs inside bend")
			check(height(elbow + Vector2.RIGHT * 10) - height(elbow + Vector2.LEFT * 10) > 0.8, "fairway feeds toward stream")
			check(lie(center + Vector2(0, 20)) == "WATER", "stream wraps across approach")
		14:
			check(course.bunkers.is_empty() and height(center + Vector2.RIGHT * 10) > height(center + Vector2.LEFT * 10) + 1, "bunkerless contoured green")
		15:
			check(height(route(0.38)) > height(center) + 12, "downhill approach after crest")
			check(lie(center + Vector2(0, 30)) == "WATER" and lie(center + Vector2(0,-48)) == "WATER", "water short and long")
		16:
			check(lie(route(0.5)) == "WATER", "tee-to-green line crosses the lake")
			check(height(center + Vector2.RIGHT * 7) > height(center + Vector2.LEFT * 7) + 1, "right shelf feeds left basin")
		17:
			check(climb > 8 and course.bunkers.size() == 2, "raised green with two traps")
		18:
			check(climb > 16 and center.x > 60, "uphill right finish")
			check(height(center + Vector2.UP * 6) - height(center + Vector2.DOWN * 6) > 0.8, "upper back tier")
	if number in [12, 13, 15]:
		check(not course.bridges.is_empty(), "footbridge present")
		for bridge: Vector4 in course.bridges:
			var mid := Vector2(bridge.x, bridge.y)
			var half := Vector2(bridge.z, bridge.w)
			check(lie(mid-half) != "WATER" and lie(mid+half) != "WATER", "footbridge spans two dry banks")
			check(course.terrain_lie_at(Vector3(mid.x,0,mid.y))=="WATER", "channel under the deck")
			check(lie(mid)=="BRIDGE" and height(mid)>course.terrain_height_at(mid.x,mid.y)+0.3, "ball can land on the deck")
			for side in [-1.0,1.0]:
				check(lie(mid+side*half.orthogonal().normalized()*1.5)=="WATER", "both sides of bridge remain water")

func run() -> void:
	root.add_child(course)
	for index in YARDS.size():
		course.build(index)
		check_route()
		check_green()
		check_hole(index + 1)
		await process_frame
		if Data.CLUB_TEE_ADVANCE[index] > 0:
			var original_pin := course.pin
			course.build(index, 1)
			check_route(1)
			check(course.pin.is_equal_approx(original_pin), "club tees preserve the target")
			await process_frame
	course.free()
	print("AUGUSTA_COURSE_TESTS: %d checks, %d failures, max error %.3f yd, max cup grade %.2f%%" % [checks, failures, max_error, max_grade * 100])
	quit(1 if failures else 0)
