extends Node2D

# Static cartography for the yardage book. Coordinates and pen widths are in
# logical page pixels; the owning SubViewport supplies the print supersampling.
const PAPER := Color("#ede9d6")
const ROUGH := Color("#e4e5ce")
const CONTOUR := Color("#acaf8c85")
const FIRST_CUT := Color("#bdcda2")
const FAIRWAY := Color("#86aa77")
const MOWN := Color("#91b380")
const GREEN := Color("#b6cf8b")
const GREEN_EDGE := Color("#67885c")
const SAND := Color("#ead098")
const SAND_EDGE := Color("#9a8158")
const WATER := Color("#669ba4")
const WATER_EDGE := Color("#437981")
const PINE_INK := [Color("#849b80"), Color("#82967b"), Color("#90a485")]
const LEAF_INK := [Color("#9dad86"), Color("#a6b38b"), Color("#93a581")]

var target_course: Node3D
var extent := Rect2()
var page := Vector2.ZERO
var detail := false
var units := 1.0

func configure(course: Node3D, world: Rect2, sheet_size: Vector2, green_detail: bool) -> void:
	target_course = course
	extent = world
	page = sheet_size
	detail = green_detail
	units = sheet_size.x / maxf(world.size.x, 0.001)
	queue_redraw()

func _project(p: Vector2) -> Vector2:
	return (p - extent.position) * units

func _draw() -> void:
	if target_course == null or page.x <= 0: return
	draw_rect(Rect2(Vector2.ZERO, page), PAPER)
	var hole_length: float = target_course.length_m
	var playable := Rect2(-155.0, -hole_length-65.0, 310.0, hole_length+110.0)
	draw_rect(Rect2(_project(playable.position), playable.size * units), ROUGH)
	var ground := Rect2(-175.0, -hole_length-95.0, 350.0, hole_length+160.0)
	_contours(extent.intersection(ground), 2.0 if not detail else 1.0)
	_woodland()
	_routing()
	_green()
	var tee: Vector3 = target_course.tee
	_oval(_project(Vector2(tee.x, tee.z)), Vector2(8,5) * units, Color("#abbf83"), GREEN_EDGE, 0.65)
	for e: Vector4 in target_course.bunkers:
		_sand(e)
	_water()
	for bridge: Vector4 in target_course.bridges:
		_bridge(bridge)

func _green() -> void:
	var radii: Vector2 = target_course.green_radii
	var collar := 1.0 + 1.8/minf(radii.x, radii.y)
	var edge := PackedVector2Array()
	var fringe := PackedVector2Array()
	var samples := 96 if detail else 48
	for i in range(samples):
		var uv := Vector2.from_angle(TAU*i/samples)
		edge.append(_project(target_course.green_point(uv)))
		fringe.append(_project(target_course.green_point(uv*collar)))
	draw_colored_polygon(fringe, Color("#99b882"))
	draw_colored_polygon(edge, GREEN)
	if detail:
		_contours(target_course.green_bounds.intersection(extent), 0.15, true)
	edge.append(edge[0])
	draw_polyline(edge, GREEN_EDGE, 0.65, true)

func _oval(center: Vector2, radii: Vector2, fill: Color, ink := Color.TRANSPARENT, pen := 0.7) -> void:
	var ring := PackedVector2Array()
	var points := clampi(ceili(maxf(radii.x, radii.y)*0.9), 24, 80)
	for i in range(points):
		ring.append(center + Vector2.from_angle(TAU*i/points) * radii)
	draw_colored_polygon(ring, fill)
	if ink.a > 0:
		ring.append(ring[0])
		draw_polyline(ring, ink, pen, true)

func _woodland() -> void:
	# Each printing block is anchored at a real tree. Overlapping low-contrast
	# crown washes mass the groves; the darker pine boughs and oak lobes break up
	# their edges without competing with a live ball or aim marker.
	var plants: Array[Vector4] = []
	for tree: Vector3 in target_course.trees:
		if not extent.grow(12.0).has_point(Vector2(tree.x, tree.z)): continue
		var height: float = 2.0*(tree.y-target_course.height_at(tree.x, tree.z))
		var foot := _project(Vector2(tree.x, tree.z))
		var radius := clampf(height * units * 0.29, 1.5, 14.0)
		var seed_value := int(absf(tree.x*127.0 + tree.z*221.0))
		plants.append(Vector4(foot.x, foot.y, radius, seed_value))
	plants.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	for plant in plants:
		var center := Vector2(plant.x, plant.y)
		var wash := PackedVector2Array()
		for i in range(14):
			var a := TAU*i/14
			var radius := plant.z * (1.30 + 0.13*sin(3.0*a+plant.w))
			wash.append(center + Vector2.from_angle(a)*radius*Vector2(1.08,0.80))
		draw_colored_polygon(wash, Color("#c7cfb3"))
	for plant in plants:
		var p := Vector2(plant.x, plant.y)
		var r := plant.z
		var stamp := int(plant.w)
		if stamp % 5 < 3:
			var bough := PackedVector2Array([
				Vector2(0.08,-1.32), Vector2(0.49,-0.44), Vector2(0.28,-0.47),
				Vector2(0.76,0.03), Vector2(0.50,-0.02), Vector2(0.95,0.51),
				Vector2(0.13,0.39), Vector2(0.08,0.70), Vector2(-0.10,0.70),
				Vector2(-0.11,0.41), Vector2(-0.90,0.50), Vector2(-0.48,0.03),
				Vector2(-0.69,0.00), Vector2(-0.28,-0.46), Vector2(-0.46,-0.40)])
			for i in range(bough.size()):
				bough[i] = p + bough[i]*r
			draw_colored_polygon(bough, PINE_INK[stamp % PINE_INK.size()])
			if r > 3.2:
				draw_line(p+Vector2(-0.55,0.17)*r, p+Vector2(-0.12,0.04)*r, Color("#beccaa"), 0.65, true)
		else:
			var crown := PackedVector2Array()
			for i in range(30):
				var a := TAU*i/30
				var scallop := 0.83 + 0.13*cos(5.0*a+stamp) + 0.08*cos(3.0*a)
				crown.append(p+Vector2.from_angle(a)*scallop*r*Vector2(1.10,0.94))
			draw_colored_polygon(crown, LEAF_INK[stamp % LEAF_INK.size()])
			if r > 3.2:
				draw_arc(p+Vector2(-0.04,-0.01)*r, r*.60, 3.65, 4.93, 8, Color("#c6cfac"), 0.7, true)

func _routing() -> void:
	var far_z := maxf(-target_course.length_m, extent.position.y-1)
	var near_z := minf(-15.0, extent.end.y+1)
	if far_z >= near_z: return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var sections := clampi(ceili((near_z-far_z)*units/2.8), 10, 140)
	for cut in [7.0, 0.0]:
		left.clear()
		right.clear()
		for i in range(sections+1):
			var z := lerpf(far_z, near_z, float(i)/sections)
			var x: float = target_course.center_x(z)
			var width: float = target_course.fairway_width(z) + cut
			left.append(_project(Vector2(x-width,z)))
			right.append(_project(Vector2(x+width,z)))
		var body := left.duplicate()
		var reversed := right.duplicate()
		reversed.reverse()
		body.append_array(reversed)
		draw_colored_polygon(body, FIRST_CUT if cut else FAIRWAY)
		if cut == 0.0:
			# Soft fairway bands follow the mow across the course's changing width.
			# Clipped fills keep every highlight within the real fairway outline.
			var period := maxf(18.0, 7.0 / units)
			var spacing := period * units
			var edge := Rect2(body[0], Vector2.ZERO)
			for vertex in body: edge = edge.expand(vertex)
			var slant := -0.19
			var first := floori((edge.position.y-edge.position.x*slant)/spacing)-1
			var last := ceili((edge.end.y-edge.end.x*slant)/spacing)+1
			for stripe in range(first,last+1):
				var x0 := edge.position.x-1.0
				var x1 := edge.end.x+1.0
				var y0 := stripe*spacing+x0*slant
				var y1 := stripe*spacing+x1*slant
				var band := PackedVector2Array([Vector2(x0,y0),Vector2(x1,y1),
					Vector2(x1,y1+spacing*0.47),Vector2(x0,y0+spacing*0.47)])
				for clipped in Geometry2D.intersect_polygons(body,band):
					if clipped.size() > 2:
						draw_colored_polygon(clipped, MOWN)
			draw_polyline(left, Color("#688c64"), 0.55, true)
			draw_polyline(right, Color("#688c64"), 0.55, true)

func _sand(e: Vector4) -> void:
	var edge := PackedVector2Array()
	var samples := 64 if detail else 32
	for i in range(samples):
		var uv := Vector2.from_angle(TAU*i/samples)
		edge.append(_project(target_course.bunker_point(e, uv)))
	var bounds := Rect2(edge[0], Vector2.ZERO)
	for point in edge: bounds = bounds.expand(point)
	if not bounds.intersects(Rect2(Vector2.ZERO,page)): return
	draw_colored_polygon(edge, SAND)
	edge.append(edge[0])
	draw_polyline(edge, SAND_EDGE, 0.75, true)
	var radii := Vector2(e.z, e.w)*units
	if minf(radii.x,radii.y) < 2.1: return
	var marks := PackedVector2Array()
	var count := clampi(roundi((radii.x+radii.y)*0.48), 3, 22)
	for i in range(count):
		var a := lerpf(0.12, 2.70, (i+0.5)/count)
		var uv := Vector2.from_angle(a)
		marks.append(_project(target_course.bunker_point(e, uv*0.84)))
		marks.append(_project(target_course.bunker_point(e, uv*0.69)))
	draw_multiline(marks, Color("#ad905b"), 0.72, true)

func _water() -> void:
	var path := PackedVector2Array()
	for p in target_course.creek_points: path.append(_project(p))
	# Ink the whole bank before filling the water. Overlapping pond lobes
	# merge into one lake and the creek joins it without an interior seam.
	for inset: float in [-0.6, 0.0, 0.8]:
		var ink := WATER_EDGE if inset < 0 else Color("#b5d1c8") if inset == 0 else WATER
		for e: Vector4 in target_course.ponds:
			var center := _project(Vector2(e.x,e.y))
			var radii := Vector2(e.z,e.w)*units - Vector2.ONE*inset
			if minf(radii.x,radii.y) < 0.1: continue
			if not Rect2(center-radii,radii*2.0).intersects(Rect2(Vector2.ZERO,page)): continue
			_oval(center, radii, ink)
		if path.size() < 2: continue
		var radius: float = maxf(0.35, target_course.creek_radius*units - inset)
		draw_polyline(path, ink, 2.0*radius, true)
		for point in path:
			draw_circle(point, radius, ink, true, -1.0, true)

func _bridge(span: Vector4) -> void:
	var center := _project(Vector2(span.x, span.y))
	var half := Vector2(span.z, span.w)*units
	var a := center-half
	var b := center+half
	var width := maxf(2.6, 2.45*units)
	var coping := Color("#80684a")
	draw_line(a, b, coping, width, true)
	draw_line(a, b, Color("#e7c996"), width-1.2, true)
	if width >= 5.0:
		var sill := half.orthogonal().normalized() * (width*0.5 + 0.8)
		for end in [a,b]:
			draw_line(end-sill, end+sill, coping, 0.85, true)

func _contours(bounds: Rect2, interval: float, green := false) -> void:
	if not bounds.has_area(): return
	# March the same height function as the ball. Clip the fine contours in
	# the course's unit disk, then map the cut points back to the green edge.
	var cols := clampi(ceili(bounds.size.x*units/6.5), 4, 56)
	var rows := clampi(ceili(bounds.size.y*units/6.5), 4, 64)
	var step := bounds.size/Vector2(cols,rows)
	var heights := PackedFloat32Array()
	heights.resize((cols+1)*(rows+1))
	for y in range(rows+1):
		for x in range(cols+1):
			var at := bounds.position+Vector2(x,y)*step
			heights[y*(cols+1)+x] = target_course.height_at(at.x, at.y)
	var lines := PackedVector2Array()
	for y in range(rows):
		for x in range(cols):
			var idx := y*(cols+1)+x
			var a := bounds.position+Vector2(x,y)*step
			var h0 := heights[idx]
			var h1 := heights[idx+1]
			var h2 := heights[idx+cols+2]
			var h3 := heights[idx+cols+1]
			var low := minf(minf(h0,h1),minf(h2,h3))
			var high := maxf(maxf(h0,h1),maxf(h2,h3))
			for level in range(floori(low/interval)+1, floori(high/interval)+1):
				var elevation := level*interval
				var pts := PackedVector2Array()
				if (h0 < elevation) != (h1 < elevation):
					pts.append(a+Vector2(step.x*(elevation-h0)/(h1-h0),0))
				if (h1 < elevation) != (h2 < elevation):
					pts.append(a+Vector2(step.x,step.y*(elevation-h1)/(h2-h1)))
				if (h2 < elevation) != (h3 < elevation):
					pts.append(a+Vector2(step.x*(elevation-h3)/(h2-h3),step.y))
				if (h3 < elevation) != (h0 < elevation):
					pts.append(a+Vector2(0,step.y*(elevation-h0)/(h3-h0)))
				for i in range(0,pts.size()-1,2):
					var v := pts[i]
					var w := pts[i+1]
					if green:
						var start: Vector2 = target_course.green_uv(v)
						var delta: Vector2 = target_course.green_uv(w)-start
						var length_sq := delta.length_squared()
						if length_sq < 0.0000001: continue
						var proj := start.dot(delta)
						var discriminant := proj*proj-length_sq*(start.length_squared()-1.0)
						if discriminant <= 0: continue
						var dist := sqrt(discriminant)
						var lo := maxf(0.0,(-proj-dist)/length_sq)
						var hi := minf(1.0,(-proj+dist)/length_sq)
						if lo >= hi: continue
						if hi < 1.0: w = target_course.green_point(start+delta*hi)
						if lo > 0.0: v = target_course.green_point(start+delta*lo)
					lines.append(_project(v))
					lines.append(_project(w))
	if lines.size() >= 2:
		draw_multiline(lines, Color("#7697679c") if green else CONTOUR, 0.7, true)
