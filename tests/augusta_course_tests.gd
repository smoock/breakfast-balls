extends SceneTree

# Rebuild each hole and inspect the playable surfaces in world coordinates.
# Positive approach offsets on Z are short of the green, negative ones long.
const Course = preload("res://game/course.gd")
const Data = preload("res://game/data.gd")
const YARD := 0.9144
const YARDS := [445, 585, 350, 240, 495, 180, 450, 570, 460,
	495, 520, 155, 545, 440, 550, 170, 450, 465]
const MEMBER_YARDS := [365, 515, 340, 170, 400, 165, 330, 480, 395,
	450, 400, 145, 455, 380, 475, 145, 370, 385]
# Interior points on the hole's own sand, in metres from the green center.
# Adjacent holes are also playable and their bunkers remain in the map.
const SAND := [
	[[-9,135],[-14,13]], [[100,229],[14,-1],[-5,18]],
	[[-37,99],[-28,104],[-31,91],[-33,75],[-23,0]], [[-20,9],[4,15]],
	[[-15,-12],[32,158],[33,178]], [[-7,23]],
	[[6,-11],[15,11],[1,13],[-15,-10],[-12,10]], [[10,251]], [[0,17],[-14,11]],
	[[14,10],[23,78]], [[9,-17]], [[-3,-12],[3,-16],[1,9]],
	[[1,31],[-18,7],[-19,-15],[-12,-24]], [], [[20,11]],
	[[14,18],[-15,-1],[12,-13]], [[6,14],[-14,13]], [[-65,136],[-61,116],[-16,22],[12,10]]
]
const GREENSIDE := [1,2,1,2,1,1,5,0,2,1,1,3,4,0,1,3,2,2]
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
	check(yards == (YARDS if tees == 0 else MEMBER_YARDS)[course.hole_index], "published tee yardage")
	check(error < 0.1, "route %.2f yd should measure %d yd" % [metres / YARD, yards])
	check(previous.distance_to(course.green_center) < 0.01, "route reaches green center")
	check(course.lie_at(course.tee) == "TEE", "starts on the tee")
	var tee := Vector2(course.tee.x, course.tee.z)
	for side in [Vector2.LEFT, Vector2.RIGHT]:
		check(absf(height(tee + side * 5.0) - height(tee)) < 0.01, "level tee markers")

func outline(ring: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, ring.size(), 2):
		points.append(course.green_center + Vector2(ring[i], ring[i+1]) * 0.1)
	return points

func check_green() -> void:
	var cup := Vector2(course.pin.x, course.pin.z)
	check(cup.distance_to(course.green_center) > 2.5, "tournament cup is separate from yardage target")
	check(lie(cup) == "GREEN", "cup on putting surface")
	check(absf(height(cup) + 0.1 - course.pin.y) < 0.001, "cup seated on terrain")
	var rim := outline(course.layout.green[0])
	for vertex in rim:
		check(course.green_bounds.grow(0.01).has_point(vertex), "bounds contain green outline")
	for i in 16:
		var direction := Vector2.from_angle(TAU * i / 16.0)
		var edge := cup + direction * 1.5
		check(lie(edge) == "GREEN", "clear putting surface around cup")
		for step in 200:
			if lie(edge) != "GREEN": break
			edge += direction * 0.25
		check(lie(edge) != "GREEN", "leaving the putting surface changes lie")
		var distance := INF
		for j in rim.size():
			var closest := Geometry2D.get_closest_point_to_segment(edge, rim[j-1], rim[j])
			distance = minf(distance, edge.distance_to(closest))
		check(distance < 0.45, "ball exits within the scan step plus half a mask cell of the edge")
	# Match the terrain samples used for roll. Keep the hole on a playable grade.
	var dx := Vector2(0.3, 0)
	var dz := Vector2(0, 0.3)
	var grade := Vector2(height(cup+dx)-height(cup-dx), height(cup+dz)-height(cup-dz)).length() / 0.6
	max_grade = maxf(max_grade, grade)
	check(grade <= 0.025, "cup sits on %.2f%% grade" % (100 * grade))

func check_hole(number: int) -> void:
	var center := course.green_center
	var climb := height(center) - height(route(0.0))
	var greenside := 0
	for ring in course.layout.get("bunker", []):
		var polygon := outline(ring)
		var average := Vector2.ZERO
		for p in polygon: average += p
		var offset := (average / polygon.size() - center).abs()
		if offset.x < 26 and offset.y < 33: greenside += 1
	check(greenside == GREENSIDE[number-1], "greenside bunker count")
	for sample in SAND[number-1]:
		check(lie(center + Vector2(sample[0], sample[1])) == "BUNKER", "mapped sand at %s" % str(sample))
	match number:
		1:
			check(climb > 3 and route(0.5).x < -15, "uphill right bend")
		2:
			check(route(0.5).x > 70 and climb < -24, "downhill left sweep")
		3:
			check(climb > 3 and route(0.5).x < 0, "short, rising right turn")
		4:
			check(climb < -7, "downhill par three between bunkers")
		5:
			check(route(0.5).x > 40 and height(center) > height(route(0.375)) + 5, "rising left turn guarded by sand")
		6:
			check(climb < -6 and height(center + Vector2(7,-4)) > height(center + Vector2(-7,4)) + 0.5, "high tee and raised back-right shelf")
		7:
			check(course.fairway_width(route(0.625).y) < 16 and climb > 3, "narrow drive to a raised green")
		8:
			check(climb > 17, "steep climb to a mounded target")
		9:
			var valley := INF
			for station in range(40,91): valley = minf(valley, height(route(station / 100.0)))
			check(valley < height(route(0.0)) - 12 and valley < height(center) - 5, "valley before steep approach")
			check(height(center) > height(center + Vector2(0,14)) + 0.5, "false front")
		10:
			check(climb < -28 and route(0.5).x > 45, "long downhill bend")
		11:
			check(lie(center + Vector2(-20,4)) == "WATER", "pond tight on left")
			check(lie(center + Vector2(20,10)) == "FAIRWAY", "dry bailout right")
		12:
			check(lie(center + Vector2(9,8)) == "WATER" and lie(center + Vector2(-9,8)) == "GREEN", "right end requires longer carry")
			check(lie(center + Vector2(0,23)) == "WATER", "Rae's Creek crossing")
			check(course.pin.x > 9 and course.pin.z < center.y-5, "Sunday pin over the creek on the right")
		13:
			check(route(0.5).x > 110, "strong left turn")
			for offset in [Vector2(93.5,173),Vector2(38,80),Vector2(15,50),Vector2(11,28),Vector2(21,20),Vector2(17,0)]:
				check(lie(center + offset) == "WATER", "tributary wraps the bend and approach")
			var elbow := route(0.56)
			check(height(elbow + Vector2.RIGHT * 10) - height(elbow + Vector2.LEFT * 10) > 0.8, "fairway feeds toward stream")
		14:
			# The neighbouring tees and greens have sand. Stay on Chinese Fir.
			for ring in course.layout.bunker:
				for vertex in outline(ring):
					if vertex.y < center.y-30 or vertex.y > 0: continue
					check(absf(vertex.x - course.center_x(vertex.y)) > 25, "no bunkers along the fourteenth")
			check(height(center + Vector2.LEFT * 7) > height(center + Vector2.RIGHT * 7) + 0.6, "contoured green slopes right")
		15:
			check(height(route(0.38)) > height(center) + 6, "downhill approach after crest")
			check(lie(center + Vector2(0,30)) == "WATER" and lie(center + Vector2(0,-60)) == "WATER", "water short and long")
		16:
			check(course.pin.x < -8 and course.pin.z < center.y-3, "Sunday pin by the left bunker")
			check(lie(route(0.5)) == "WATER", "tee-to-green line crosses the lake")
			check(height(center + Vector2.RIGHT * 7) > height(center + Vector2.LEFT * 7) + 0.45, "right shelf feeds left basin")
		17:
			check(climb > 8, "raised green with two traps")
		18:
			check(climb > 16 and route(0.5).x < -35, "uphill right finish")
			check(height(center + Vector2.UP * 7) - height(center + Vector2.DOWN * 7) > 0.45, "upper back tier")
	check(course.bridges.size() == {12:2, 13:2, 15:1}.get(number, 0), "mapped crossings")
	for bridge: Vector4 in course.bridges:
		var mid := Vector2(bridge.x, bridge.y)
		var half := Vector2(bridge.z, bridge.w)
		check(lie(mid-half) != "WATER" and lie(mid+half) != "WATER", "footbridge spans two dry banks")
		check(course.terrain_lie_at(Vector3(mid.x,0,mid.y)) == "WATER", "channel under the deck")
		check(lie(mid) == "BRIDGE" and height(mid) > course.terrain_height_at(mid.x,mid.y) + 0.3, "ball can land on the deck")
		for side in [-1.0,1.0]:
			check(lie(mid + side * half.orthogonal().normalized() * 1.5) == "WATER", "both sides of bridge remain water")

func run() -> void:
	root.add_child(course)
	for index in YARDS.size():
		course.build(index)
		check_route()
		check_green()
		check_hole(index + 1)
		await process_frame
		var original_pin := course.pin
		course.build(index, 1)
		check_route(1)
		check(course.pin.is_equal_approx(original_pin), "Member tees preserve the target")
		await process_frame
	course.free()
	print("AUGUSTA_COURSE_TESTS: %d checks, %d failures, max error %.3f yd, max cup grade %.2f%%" % [checks, failures, max_error, max_grade * 100])
	quit(1 if failures else 0)
