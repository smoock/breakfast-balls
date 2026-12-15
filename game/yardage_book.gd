extends RefCounted
## A printed hole plan with a live shot overlay. The art is rendered once per view.
const Terrain = preload("res://game/yardage_terrain.gd")
const INK := Color("#23463b")
const PAPER := Color("#fff9e5")
const FOIL := Color("#ffce2c")
const AIM := Color("#a84022")
const PLOT_ORIGIN := Vector2(5, 52)
const PLOT_SIZE := Vector2(224, 265)
const CARD_SIZE := PLOT_SIZE + Vector2(10, 91)
const YARD := 0.9144
const FOOT := YARD / 3.0

var viewport := SubViewport.new()
var terrain := Terrain.new()
var world := Rect2(-100, -450, 200, 480)
var green_detail := false
var _surface_id := 0
var _anchor := Vector2.ZERO
var _guides: Array[Dictionary] = []

func attach(hud: Control) -> void:
	viewport.name = "YardageArtwork"
	viewport.size = Vector2i(PLOT_SIZE * 2)
	viewport.disable_3d = true
	viewport.gui_disable_input = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	terrain.scale = Vector2.ONE * 2.0
	viewport.add_child(terrain)
	hud.add_child(viewport)

static func xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _plot_scale(plot: Rect2) -> float:
	return minf(plot.size.x/world.size.x, plot.size.y/world.size.y)

func project(p: Vector3, plot: Rect2) -> Vector2:
	return plot.get_center() + (xz(p) - world.get_center()) * _plot_scale(plot)

func plan_at(game: Node, point: Vector2, card: Rect2) -> bool:
	if not game.can_plan() or not card.has_point(point):
		return false
	# Undo the HUD's page transform first, then invert the same projection used
	# to draw the flag and the shot. The green inset has its own scale.
	var local := (point - card.position) * CARD_SIZE / card.size
	var plot := Rect2(PLOT_ORIGIN, PLOT_SIZE)
	if not plot.has_point(local):
		return false
	_prepare(game)
	game.plan_at(world.get_center() + (local - plot.get_center()) / _plot_scale(plot))
	return true

func _prepare(game: Node) -> void:
	var course: Node3D = game.course
	var pin := xz(course.pin)
	# Hold the sheet steady through the stroke and its replay. Reframe at the next lie.
	var anchor := xz(game.ball_pos) if game.state == "aim" else xz(game.shot_origin)
	var detail: bool = not game.overview and (anchor.distance_to(pin) <= 34.0
		or (course.green_bounds.has_point(anchor) and course.green_uv(anchor).length_squared() <= 1.0))
	var surface_id: int = course.terrain_mesh.get_instance_id()
	var same_page := _surface_id == surface_id and detail == green_detail
	if same_page and _anchor.is_equal_approx(anchor):
		return
	_surface_id = surface_id
	_anchor = anchor
	green_detail = detail
	# The flag can sit on either shelf of a long green. Frame the actual
	# perimeter while keeping distance rings centred on the day's hole.
	var extent: Rect2 = course.green_bounds
	if detail:
		extent = extent.expand(anchor).grow(5.5)
	else:
		var tee := xz(course.tee)
		extent = extent.expand(tee - Vector2(10, 0)).expand(tee + Vector2(10, 8))
		for i in range(33):
			var z := lerpf(tee.y, course.green_center.y, i / 32.0)
			var width: float = course.fairway_width(z) + 9.0
			var route: float = course.center_x(z)
			extent = extent.expand(Vector2(route-width, z)).expand(Vector2(route+width, z))
		for hazard: Vector4 in course.bunkers + course.ponds:
			var center := Vector2(hazard.x, hazard.y)
			var radii := Vector2(hazard.z, hazard.w)
			extent = extent.expand(center-radii).expand(center+radii)
		# Include the actual crossings. Long stretches of creek may run
		# off the page without shrinking the playing corridor.
		for bridge: Vector4 in course.bridges:
			var center := Vector2(bridge.x, bridge.y)
			var half := Vector2(bridge.z, bridge.w)
			extent = extent.expand(center-half).expand(center+half)
		extent = extent.expand(anchor).grow(12.0)
	# Uniform scale and deliberate margins keep circles round and the pin below the title.
	var meters_per_pixel := maxf(extent.size.x/(PLOT_SIZE.x-18), extent.size.y/(PLOT_SIZE.y-30))
	var span := PLOT_SIZE * meters_per_pixel
	var next_world := Rect2(extent.get_center() - span * 0.5, span)
	if same_page and world.is_equal_approx(next_world): return
	world = next_world
	terrain.configure(course, world, PLOT_SIZE, detail)
	_build_guides(course)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_guides(course: Node3D) -> void:
	_guides.clear()
	var plot := Rect2(Vector2.ZERO, PLOT_SIZE)
	var pin := xz(course.pin)
	var center := project(course.pin, plot)
	var to_tee := xz(course.tee).distance_to(pin)
	var scale := PLOT_SIZE.x/world.size.x
	var marks := [15, 30, 45] if green_detail else [100, 150, 200, 300, 400]
	for distance: int in marks:
		var radius := distance * (FOOT if green_detail else YARD)
		if not green_detail and radius > to_tee - 15: continue
		var angle := PI * 0.5
		var half_arc := 0.78
		if not green_detail:
			# Find where the true pin-centred arc meets the playable corridor on a dogleg.
			var near_z := pin.y
			var far_z: float = course.tee.z
			for i in range(12):
				var z := (near_z + far_z) * 0.5
				if Vector2(course.center_x(z), z).distance_to(pin) < radius: near_z = z
				else: far_z = z
			angle = (Vector2(course.center_x(near_z), near_z)-pin).angle()
			half_arc = asin(clampf((course.fairway_width(near_z)+8.0)/radius, 0.0, 0.86))
		var points := PackedVector2Array()
		for i in range(17):
			var at := lerpf(angle - half_arc, angle + half_arc, i / 16.0)
			points.append(center + Vector2.from_angle(at) * radius * scale)
		var right_label := points[0] + Vector2(3, -5)
		var left_label := points[-1] - Vector2(23, 5)
		var positions := PackedVector2Array()
		for label_pos in [right_label, left_label]:
			if plot.grow(-3).encloses(Rect2(label_pos, Vector2(23, 14))):
				positions.append(label_pos)
		if not positions.is_empty():
			_guides.append({"points": points, "positions": positions, "text": str(distance)})

func paint(hud: Control, game: Node, at: Vector2, can_enlarge := false, enlarged := false) -> void:
	_prepare(game)
	var card := Rect2(at, CARD_SIZE)
	var plot := Rect2(at + PLOT_ORIGIN, PLOT_SIZE)
	hud.panel(Rect2(card.position+Vector2(1,3), card.size), Color(0.03,0.10,0.075,0.32), 11)
	hud.panel(card, Color("#032f26"), 18, Color("#d5ad57"))
	hud.text(at+Vector2(14,26), "Yardage book", 23, PAPER, hud.display_font)
	if can_enlarge:
		var icon := at + Vector2(171, 17)
		hud.draw_line(icon+Vector2(-4,4),icon+Vector2(4,-4),FOIL,1.3,true)
		hud.draw_polyline(PackedVector2Array([icon+Vector2(-1,-4),icon+Vector2(4,-4),icon+Vector2(4,1)]),FOIL,1.3,true)
		hud.draw_polyline(PackedVector2Array([icon+Vector2(-4,-1),icon+Vector2(-4,4),icon+Vector2(1,4)]),FOIL,1.3,true)
	var page := "%02d" % (game.hole_index + 1)
	hud.draw_string(hud.serif, at+Vector2(card.size.x-46,27), page, HORIZONTAL_ALIGNMENT_RIGHT, 31, 22, FOIL)
	hud.text(at+Vector2(15,43), "GREEN DETAIL   /   FEET TO PIN" if green_detail else "HOLE PLAN   /   YARDS TO PIN", 10, FOIL, hud.bold)
	hud.draw_texture_rect(viewport.get_texture(), plot, false)
	hud.draw_rect(plot, Color("#a6ad8d"), false, 1.0)
	var ball := project(game.ball_pos,plot)
	var aim := project(game.marker.position,plot)
	for guide in _guides:
		var points: PackedVector2Array = guide.points
		var placed := PackedVector2Array()
		for p in points: placed.append(plot.position + p)
		hud.draw_polyline(placed, Color(0.18,0.31,0.23,0.78), 1.0, true)
		var label: String = guide.text
		var width: float = hud.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,10).x
		var label_at: Vector2 = plot.position + guide.positions[0]
		for pos: Vector2 in guide.positions:
			label_at = plot.position + pos
			var clearance := Rect2(label_at-Vector2(1,1),Vector2(width+5,14)).grow(7)
			if not clearance.has_point(ball) and (game.state != "aim" or not clearance.has_point(aim)):
				break
		hud.panel(Rect2(label_at-Vector2(1,1),Vector2(width+5,14)), Color("#f3eedc"), 3)
		hud.text(label_at+Vector2(1,10),label,10,INK,hud.bold)
	_draw_live(hud, game, plot)
	_draw_marginalia(hud, plot)
	if enlarged and game.can_plan() and not game.preview.is_empty():
		var lie: String = game.preview.lie
		var summary := "%s · %d%% · %s · %s" % [game.Data.CLUBS[game.club][1],
			roundi(game.preview_power() * 100.0), game.preview_distance_text(), lie.capitalize()]
		var font_size := 13
		while font_size > 9 and hud.bold.get_string_size(summary, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > plot.size.x:
			font_size -= 1
		var hint := "Tap to set aim and power" if hud.mobile_layout else "Click to set aim and power"
		hud.center(Rect2(plot.position.x, plot.end.y+2, plot.size.x, 18), summary, font_size, PAPER, hud.bold)
		hud.center(Rect2(plot.position.x, plot.end.y+20, plot.size.x, 15), hint, 11, FOIL)
		return
	var key := Vector2(at.x+19, plot.end.y+20)
	_ball(hud, key, 4.7, game.Data.SEAT_COLORS[game.player_index] if game.online.active else Color("#fffdf1"))
	hud.text(key+Vector2(10,4),"Ball",12,PAPER)
	_target(hud, key+Vector2(67,0), FOIL, 4.7)
	hud.text(key+Vector2(78,4),"Aim",12,PAPER)
	_flag(hud, key+Vector2(144,3), true)
	hud.text(key+Vector2(158,4),"Pin",12,PAPER)

# The pocket map uses the same cached terrain, coordinate frame and live lie as the book.
func paint_thumbnail(hud: Control, game: Node, bounds: Rect2) -> void:
	_prepare(game)
	var paper_size := PLOT_SIZE * minf(bounds.size.x/PLOT_SIZE.x, bounds.size.y/PLOT_SIZE.y)
	var plot := Rect2(bounds.get_center()-paper_size/2,paper_size)
	hud.draw_texture_rect(viewport.get_texture(),plot,false)
	var pin := project(game.course.pin,plot)
	var ball := project(game.ball_pos,plot)
	var target := project(game.marker.position,plot)
	var edges := plot.grow(-1.5)
	var route := _aim_segments(game, plot, edges)
	if not route.is_empty():
		hud.draw_multiline(route,AIM,1.3,true)
		if edges.has_point(target): hud.draw_arc(target,2.5,0,TAU,12,AIM,1.3,true)
	hud.draw_line(pin,pin-Vector2(0,5),INK,1.5,true)
	hud.draw_circle(pin-Vector2(-1.5,5),2,AIM,true,-1,true)
	if game.online.active:
		for i in range(game.players.size()):
			if not game.has_parked_ball(i): continue
			var p := project(game.players[i].pos,plot)
			if edges.has_point(p): _ball(hud,p,1.5,game.Data.SEAT_COLORS[i])
	_ball(hud,ball,2,game.Data.SEAT_COLORS[game.player_index] if game.online.active else Color("#fffdf1"))

func _draw_marginalia(hud: Control, plot: Rect2) -> void:
	# The pointer and measured bar stay clear of the diagram on every page.
	var north := plot.position + Vector2(15, 19)
	hud.draw_circle(north, 11, Color("#eeeadae6"), true, -1, true)
	hud.text(north+Vector2(-4,-2),"N",9,INK,hud.bold)
	var tip := north + Vector2(0, 0)
	hud.draw_colored_polygon(PackedVector2Array([tip,tip+Vector2(3.4,8),tip+Vector2(0,6),tip+Vector2(-3.4,8)]),INK)
	var units := 15 if green_detail else 50
	var length := units * (FOOT if green_detail else YARD) * PLOT_SIZE.x / world.size.x
	var start := plot.position + Vector2(9, plot.size.y-10)
	var caption := "%d %s" % [units, "ft" if green_detail else "yd"]
	hud.panel(Rect2(start-Vector2(4,10),Vector2(length+38,17)),Color("#eeeadaea"),3)
	hud.draw_rect(Rect2(start,Vector2(length,3)),INK)
	hud.draw_rect(Rect2(start+Vector2(length*.5,1),Vector2(maxf(1,length*.5-1),1)),PAPER)
	hud.draw_line(start+Vector2(0,-3),start+Vector2(0,3),INK,1)
	hud.draw_line(start+Vector2(length,-3),start+Vector2(length,3),INK,1)
	hud.text(start+Vector2(length+5,4),caption,10,INK,hud.bold)

static func _ball(hud: Control, p: Vector2, radius: float, color:=Color("#fffdf1")) -> void:
	hud.draw_circle(p, radius+1.6, INK, true, -1, true)
	hud.draw_circle(p, radius, color, true, -1, true)

static func _flag(hud: Control, p: Vector2, on_dark := false) -> void:
	var pole := PAPER if on_dark else INK
	hud.draw_circle(p,2.5,pole,true,-1,true)
	hud.draw_line(p,p+Vector2(0,-14),pole,1.7,true)
	var flag := PackedVector2Array([p+Vector2(0,-14),p+Vector2(10,-11),p+Vector2(0,-7)])
	hud.draw_colored_polygon(flag,FOIL)
	flag.append(flag[0])
	hud.draw_polyline(flag,pole,1.0,true)

static func _target(hud: Control, p: Vector2, color: Color, radius: float) -> void:
	hud.draw_arc(p,radius,0,TAU,24,color,1.6,true)
	hud.draw_circle(p,1.3,color,true,-1,true)

# Intersect the actual line with the page instead of changing its bearing near an edge.
static func clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> PackedVector2Array:
	var d := b - a
	var entry := 0.0
	var exit_at := 1.0
	for axis in range(2):
		if absf(d[axis]) < 0.00001:
			if a[axis] < rect.position[axis] or a[axis] > rect.end[axis]: return PackedVector2Array()
			continue
		var t0 := (rect.position[axis] - a[axis])/d[axis]
		var t1 := (rect.end[axis] - a[axis])/d[axis]
		entry = maxf(entry, minf(t0,t1))
		exit_at = minf(exit_at, maxf(t0,t1))
		if entry > exit_at: return PackedVector2Array()
	return PackedVector2Array([a + entry*d, a + exit_at*d])

func _aim_segments(game: Node, plot: Rect2, edges: Rect2) -> PackedVector2Array:
	var path: PackedVector3Array = game.preview.get("points", PackedVector3Array())
	var a := project(game.ball_pos, plot)
	if path.size() < 2:
		return clip_segment(a, project(game.marker.position, plot), edges)
	var segments := PackedVector2Array()
	for i in range(1, path.size()):
		var b := project(path[i], plot)
		if edges.has_point(a) and edges.has_point(b):
			segments.append(a)
			segments.append(b)
		else:
			segments.append_array(clip_segment(a, b, edges))
		a = b
	return segments

static func _dashes(segments: PackedVector2Array) -> PackedVector2Array:
	# Keep the dash spacing in page pixels even as a putt slows to a stop.
	# Drawing each short segment independently would turn the line solid.
	var lines := PackedVector2Array()
	var phase := 0.0
	for i in range(0, segments.size(), 2):
		var a := segments[i]
		var delta := segments[i+1] - a
		var length := delta.length()
		if length < 0.001:
			continue
		var direction := delta / length
		var start := -phase
		while start < length:
			if start + 5.0 > 0.0:
				lines.append(a + direction * maxf(start, 0.0))
				lines.append(a + direction * minf(start + 5.0, length))
			start += 9.0
		phase = fmod(phase + length, 9.0)
	return lines

func _draw_live(hud: Control, game: Node, plot: Rect2) -> void:
	var pin := project(game.course.pin,plot)
	var ball := project(game.ball_pos,plot)
	var edges := plot.grow(-7)
	# Clip a flight path as independent segments; an out-of-view loop must not draw a chord.
	var lines := PackedVector2Array()
	for i in range(1,game.trail.size()):
		lines.append_array(clip_segment(project(game.trail[i-1],plot),project(game.trail[i],plot),edges))
	if lines.size() >= 2: hud.draw_multiline(lines, AIM, 1.7, true)
	if game.state == "aim":
		var target := project(game.marker.position,plot)
		var route := _aim_segments(game, plot, edges)
		var dashes := _dashes(route)
		if not dashes.is_empty() and ball.distance_to(target) > 1.0:
			hud.draw_multiline(dashes, AIM, 1.8, true)
			if edges.has_point(target):
				_target(hud,target,AIM,5)
			else:
				var direction := (route[-1]-route[-2]).normalized()
				var tip := route[-1]
				hud.draw_polyline(PackedVector2Array([tip-direction.rotated(.57)*7,tip,tip-direction.rotated(-.57)*7]),AIM,2,true)
	_flag(hud,pin)
	if game.online.active:
		hud._other_balls(plot)
	else:
		for i in range(game.players.size()):
			if i == game.player_index or game.players[i].done: continue
			var p := project(game.players[i].pos,plot)
			if edges.has_point(p):
				hud.draw_circle(p,4.7,INK,true,-1,true)
				hud.draw_circle(p,3.4,Color(game.Data.GOLFERS[game.players[i].golfer][2]),true,-1,true)
				var label_at := Vector2(clampf(p.x+5,plot.position.x+2,plot.end.x-14),p.y-4)
				hud.draw_string_outline(hud.bold,label_at,str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,10,3,PAPER)
				hud.text(label_at,str(i+1),10,INK,hud.bold)
	var color: Color=game.Data.SEAT_COLORS[game.player_index] if game.online.active else Color("#fffdf1")
	if edges.has_point(ball): _ball(hud,ball,4.3,color)
	else:
		var segment := clip_segment(pin,ball,edges)
		if segment.size() == 2: _ball(hud,segment[1],4.3,color)
