extends Node2D

# Static cartography for the yardage book. Coordinates and pen widths are in
# logical page pixels; the owning SubViewport supplies the print supersampling.
const CONTOUR := Color("#acaf8c85")
const GREEN_EDGE := Color("#67885c")
const PINE_INK := [Color("#849b80"), Color("#82967b"), Color("#90a485")]
const LEAF_INK := [Color("#9dad86"), Color("#a6b38b"), Color("#93a581")]

var target_course: Node3D
var extent := Rect2()
var page := Vector2.ZERO
var detail := false
var units := 1.0
var survey: Sprite2D

func configure(course: Node3D, world: Rect2, sheet_size: Vector2, green_detail: bool) -> void:
	target_course = course
	extent = world
	page = sheet_size
	detail = green_detail
	units = sheet_size.x / maxf(world.size.x, 0.001)
	if not survey:
		survey = Sprite2D.new()
		survey.centered = false
		survey.show_behind_parent = true
		var ink := ShaderMaterial.new()
		ink.shader = preload("res://game/yardage_map.gdshader")
		survey.material = ink
		add_child(survey)
	survey.texture = course.mapped.texture
	survey.scale = sheet_size / survey.texture.get_size()
	course.mapped.configure_context(survey.material)
	survey.material.set_shader_parameter("page",Vector4(world.position.x,world.position.y,world.size.x,world.size.y))
	survey.material.set_shader_parameter("map_extent",course.mapped.extent)
	survey.material.set_shader_parameter("sandhills",course.mapped.native_sand)
	queue_redraw()

func _project(p: Vector2) -> Vector2:
	return (p - extent.position) * units

func _draw() -> void:
	if target_course == null or page.x <= 0: return
	var map_bounds := Rect2(-175,-target_course.length_m-95,350,target_course.length_m+160)
	_contours(extent.intersection(map_bounds),1.0 if detail else 2.0)
	_woodland()
	for building: Array in target_course.buildings:
		var corners := PackedVector2Array()
		for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			corners.append(_project(building[0]+(side*building[1]).rotated(-building[2])))
		draw_colored_polygon(corners,Color("b8ac92"))
		corners.append(corners[0])
		draw_polyline(corners,Color("857c6c"),0.75,true)
	for wall: Array in target_course.walls:
		draw_line(_project(wall[0]),_project(wall[1]),Color("655b49"),maxf(0.8,units*0.44),true)
	if detail: _contours(target_course.green_bounds.intersection(extent),0.15,true)
	var start: Vector3 = target_course.tee
	_oval(_project(Vector2(start.x,start.z)),Vector2(8,5)*units, Color("#abbf83"),GREEN_EDGE,0.65)
	for crossing: Vector4 in target_course.bridges: _bridge(crossing)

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
					if green and target_course.mapped.lie_at((v+w)*0.5) != "GREEN": continue
					lines.append(_project(v))
					lines.append(_project(w))
	if lines.size() >= 2:
		draw_multiline(lines, Color("#7697679c") if green else CONTOUR, 0.7, true)
