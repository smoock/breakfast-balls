extends RefCounted
## The same three editable rows and play buttons fit the desktop, portrait
## and short landscape canvases. Each painted rectangle is also its hit area.
const Data = preload("res://game/data.gd")
const INK := Color("06392e")
const DEEP := Color("032d24")
const CREAM := Color("fff9e5")
const GOLD := Color("ffce2c")
const MUTED := Color("b5dac8")
const LINE := Color("407865")
const DONATE := Rect2(1114, 724, 106, 46)

var hud: Control
var game: Node
var phone: bool

func _init(owner_hud: Control) -> void:
	hud = owner_hud
	game = hud.game

func paint() -> void:
	phone = hud.mobile_layout
	var size: Vector2 = hud.size
	var short := phone and size.y < 490
	var width := minf(440, size.x - 24) if phone else 482.0
	var x := roundf((size.x - width) / 2) if phone else 64.0
	var row := clampf(roundf(size.y * 0.092), 44 if short else 54, 72) if phone else 87.0
	var play_h := 48.0 if short else 56.0 if phone else 68.0
	var card_h := 3 * row + play_h + (32 if phone else 49)
	var other_h := 48.0 if short else 64.0 if phone else 82.0
	var gap := 8.0 if short else 12.0 if phone else 18.0
	var nav_h := 44.0 if short else 50.0 if phone else 58.0
	var y := size.y - (card_h + gap * 2 + other_h + nav_h + 54) if phone else 165.0
	# A narrow landscape canvas can also be too short for the stacked rows.
	if phone and size.x > size.y and (size.x >= 460 or y < 0):
		_landscape(size)
		return
	_scenery(size, y)
	if phone:
		_brand(Rect2(x, maxf(0, y - 92), width, minf(y, 92)))
	else:
		_logo(Vector2(x + 8, 126), 74)
		_mascot(Vector2(905, 452), 298)
	_round(Rect2(x, y, width, card_h), row, play_h)
	y += card_h + gap
	var half := (width - gap) * 0.5
	_alternative(Rect2(x, y, half, other_h), "tour")
	_alternative(Rect2(x + half + gap, y, half, other_h), "practice")
	_nav(Rect2(x, y + other_h + gap, width, nav_h))
	if phone:
		_support(Rect2(x, size.y - 51, width, 46))
	else:
		_support(Rect2(993, DONATE.position.y, 227, DONATE.size.y))

func _landscape(size: Vector2) -> void:
	_scenery(size, size.y, true)
	var gap := 12.0
	var width := minf(800, size.x - gap * 2)
	var left := roundf(width * 0.54)
	var row := clampf(floorf((size.y - 100) / 3), 44, 68)
	var h := row * 3 + 72
	var origin := ((size - Vector2(width, h)) * 0.5).round()
	_round(Rect2(origin, Vector2(left, h)), row, 48)
	var x := origin.x + left + gap
	var w := width - left - gap
	var y := origin.y + h
	var tile_h := 48.0 if h < 248 else 56.0
	_brand(Rect2(x, origin.y, w, h - (tile_h * 2 + 112)))
	_alternative(Rect2(x, y - 106 - tile_h * 2, w, tile_h), "tour")
	_alternative(Rect2(x, y - 98 - tile_h, w, tile_h), "practice")
	_nav(Rect2(x, y - 90, w, 46))
	_support(Rect2(x, y - 44, w, 44))

func _scenery(size: Vector2, top: float, landscape := false) -> void:
	var bounds := Rect2(Vector2.ZERO, size)
	var art: Vector2 = hud.vista.get_size()
	var extent := size
	if phone:
		extent = art * maxf(size.x / art.x, (size.y if landscape else clampf(top * 1.35, 320, size.x * 1.08)) / art.y)
	hud.draw_rect(bounds, DEEP)
	hud.draw_texture_rect(hud.vista, Rect2(Vector2((size.x - extent.x) * 0.69, 0), extent), false)
	var end := minf(size.y, extent.y)
	var start := end * (0.48 if phone else 0.70)
	var bottom := DEEP if end < size.y else Color(DEEP, 0.88)
	hud.draw_polygon(PackedVector2Array([Vector2(0,start), Vector2(size.x,start), Vector2(size.x,end), Vector2(0,end)]),
		PackedColorArray([Color(DEEP,0), Color(DEEP,0), bottom, bottom]))

func _logo(at: Vector2, pixels: int) -> void:
	hud.draw_set_transform(at, -0.055)
	hud.wordmark(Vector2.ZERO, pixels)
	hud.draw_set_transform(Vector2.ZERO)

func _brand(box: Rect2) -> void:
	if box.size.y < 34: return
	var d := minf(box.size.y * 0.92, box.size.x * 0.21)
	var pixels := mini(int(box.size.y * 0.64), int((box.size.x - d - 16) / 6.25))
	var width: float = hud.display_font.get_string_size("Breakfast Balls", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var start := box.get_center() - Vector2((width + d + 7) * 0.5, 0)
	hud.draw_texture_rect(hud.mascot, Rect2(start - Vector2(0, d/2), Vector2.ONE * d), false)
	_logo(start + Vector2(d + 7, pixels * 0.47), pixels)

func _mascot(at: Vector2, diameter: float) -> void:
	# Ground the ball on a lacquered tee, clear of the illustrated flag.
	var base := at + Vector2(0, diameter * 0.75)
	hud.draw_set_transform(base, -0.06, Vector2(1, 0.16))
	for i in 8:
		hud.draw_circle(Vector2.ZERO, 152 - i * 15, Color("002c1b19"), true, -1, true)
	hud.draw_set_transform(Vector2.ZERO)
	var lacquer := PackedColorArray([Color("741c12"), Color("ca3015"), Color("ff7033"), Color("ffb673"), Color("f14b18"), Color("a3230a")])
	var last := Vector2.ZERO
	for cut in [Vector2(9,0), Vector2(10,-54), Vector2(13,-67), Vector2(18,-77), Vector2(32,-89), Vector2(34,-95)]:
		if last != Vector2.ZERO:
			for i in lacquer.size()-1:
				var l := 2.0*i/(lacquer.size()-1) - 1.0
				var r := 2.0*(i+1)/(lacquer.size()-1) - 1.0
				hud.draw_polygon(PackedVector2Array([base+Vector2(l*last.x,last.y),base+Vector2(r*last.x,last.y),
					base+Vector2(r*cut.x,cut.y),base+Vector2(l*cut.x,cut.y)]),
					PackedColorArray([lacquer[i],lacquer[i+1],lacquer[i+1],lacquer[i]]))
		last = cut
	# A few blades of grass soften the contact between the tee and turf.
	for i in 18:
		var foot := base + Vector2(i*1.8-16, sin(i*3.7)*2+3)
		var tip := foot + Vector2(cos(i*4.1)*6,-10+sin(i*2.3)*6)
		hud.draw_colored_polygon(PackedVector2Array([foot-Vector2(2,0),foot+Vector2(2,0),tip]),
			Color("194723").lerp(Color("819d23"),absf(cos(i*5.4))*0.75))
	hud.draw_texture_rect(hud.mascot, Rect2(at - Vector2.ONE * diameter/2, Vector2.ONE * diameter), false)
	hud.glint(at + Vector2(-165,-31), 17)
	hud.glint(at + Vector2(159,-99), 23)
	hud.glint(at + Vector2(183,-125), 9, GOLD)

func _hot(box: Rect2) -> bool:
	return not phone and box.has_point(hud.get_local_mouse_position())

func _round(box: Rect2, row_h: float, play_h: float) -> void:
	hud.plate(box, DEEP, 24 if phone else 32, Color("f3cc72"), 5)
	var inset := 10 if phone else 20
	var row := Rect2(box.position + Vector2(inset, 8 if phone else 13), Vector2(box.size.x-inset*2, row_h))
	var course: Dictionary = Data.COURSES[game.course_index]
	var tee: int = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
	var players := "1 player" if game.player_count == 1 else "%d players" % game.player_count
	_choice(row, "courses", "Course   ·   %s tees" % course.tees[tee], course.name)
	row.position.y += row_h
	_choice(row, "setup", "Round setup", hud.clubhouse.format_summary())
	row.position.y += row_h
	_choice(row, "golfers", players, hud.clubhouse.roster_summary())
	var play := Rect2(row.position.x, box.end.y-play_h-(12 if phone else 21), row.size.x, play_h)
	hud.plate(play, GOLD, 36, Color.WHITE if _hot(play) else Color("fff6a7"), 4)
	hud.center(play, "Play round", 26 if phone else 34, INK, hud.display_font)
	hud.center(Rect2(play.end.x-55,play.position.y,46,play_h), "→", 23 if phone else 29, INK, hud.bold)
	hud.buttons.append([play, "play"])

func _choice(box: Rect2, action: String, title: String, value: String) -> void:
	var mid := box.get_center().y
	var x := box.position.x + (51 if phone else 75)
	var icon := Vector2(box.position.x + (24 if phone else 35), mid)
	if action != "courses":
		hud.draw_line(box.position + Vector2(9,0), box.position + Vector2(box.size.x-9,0), LINE, 1)
	if _hot(box): hud.panel(box.grow(-2), INK.lightened(0.06), 14)
	match action:
		"courses": _flag(icon)
		"setup": _sliders(icon)
		"golfers": hud.portrait(icon, 19 if phone else 28, game.roster[0], GOLD)
	var chevron := Vector2(box.end.x - (13 if phone else 22), mid)
	hud.draw_polyline(PackedVector2Array([chevron+Vector2(-4,-6), chevron+Vector2(2,0), chevron+Vector2(-4,6)]), GOLD, 2.5, true)
	hud.text(Vector2(x, mid - (5 if phone else 9)), title.to_upper(), 11 if phone else 13, MUTED, hud.bold)
	var pixels := 17 if phone else 23
	var available := chevron.x - x - 10
	if action == "golfers" and game.player_count > 1 and hud.bold.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x > available:
		value = "%s + %d more" % [value.get_slice(",", 0), game.player_count - 1]
	while pixels > 11 and hud.bold.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x > available:
		pixels -= 1
	hud.text(Vector2(x, mid + (15 if phone else 21)), value, pixels, CREAM, hud.bold)
	hud.buttons.append([box, action])

func _flag(at: Vector2) -> void:
	var scale := 0.82 if phone else 1.15
	hud.draw_set_transform(at, 0, Vector2(scale,scale*0.36))
	hud.draw_arc(Vector2(0,31), 16, 0, TAU, 36, GOLD, 3.5, true)
	hud.draw_set_transform(at, 0, Vector2.ONE * scale)
	hud.draw_line(Vector2(-4,-17),Vector2(-4,12),GOLD,3,true)
	hud.draw_colored_polygon(PackedVector2Array([Vector2(-4,-17),Vector2(13,-11),Vector2(-4,-4)]),GOLD)
	hud.draw_set_transform(Vector2.ZERO)

func _sliders(at: Vector2) -> void:
	var width := 12 if phone else 16
	for i in 3:
		var mid := at + Vector2(0, (i-1) * (8 if phone else 11))
		hud.draw_line(mid - Vector2(width,0), mid + Vector2(width,0), GOLD, 2, true)
		var knob := mid + Vector2(5 if i == 1 else -5, 0)
		hud.draw_circle(knob, 4 if phone else 5, GOLD, true, -1, true)
		hud.draw_circle(knob, 2, DEEP, true, -1, true)

func _alternative(box: Rect2, action: String) -> void:
	var tour := action == "tour"
	var narrow := phone and box.size.x < 202
	var icon := Vector2(box.position.x + (23 if phone else 34), box.get_center().y)
	var x := icon.x + (20 if phone else 30)
	hud.plate(box, Color.WHITE if _hot(box) else CREAM, 17 if phone else 22, Color("ffeda1"), 3)
	if tour:
		hud.tour_ui.medallion(icon - Vector2(0,4), 3, 11 if phone else 16)
	else:
		for radius in [14, 9, 4]:
			hud.draw_circle(icon, radius * (0.86 if phone else 1.2), INK if radius != 9 else CREAM, true, -1, true)
		hud.draw_circle(icon, 4, Color("eb653a"), true, -1, true)
	var title := "Personal Tour" if tour else "Practice"
	var note: String = hud.tour_ui.entry_caption() if tour else hud.course_picker.practice_label()
	var pixels := (13 if box.size.x < 155 else 15) if narrow else 17 if phone else 21
	hud.text(Vector2(x,icon.y - 1), title, pixels, INK, hud.bold)
	hud.text(Vector2(x,icon.y + (15 if phone else 21)), note, 11 if narrow else 12 if phone else 14, Color("426352"))
	hud.buttons.append([box, action])

func _nav(box: Rect2) -> void:
	hud.plate(box, DEEP, 24, LINE, 2)
	var short := box.size.x < 355
	var labels := ["Help" if short else "How to swing", "Records" if short else "Leaderboard", "Settings"]
	var item := Rect2(box.position, Vector2(box.size.x/3, box.size.y))
	for i in 3:
		if i > 0:
			hud.draw_line(item.position + Vector2(0,13), item.position + Vector2(0,item.size.y-13), LINE)
		hud.center(item, labels[i], 12 if phone else 16, GOLD if _hot(item) else CREAM, hud.bold)
		hud.buttons.append([item, ["help","leaderboard","settings"][i]])
		item.position.x += item.size.x

func _support(box: Rect2) -> void:
	if not hud.donation_message.is_empty():
		if phone:
			hud.center(box, hud.donation_message, 11, CREAM)
			return
		hud.center(Rect2(box.position.x-45,box.position.y-29,box.size.x+45,26),hud.donation_message,12,CREAM)
	var feedback := Rect2(box.position, Vector2(box.size.x - (box.size.x/2 if phone else DONATE.size.x), box.size.y))
	hud.center(feedback, "Send feedback", 13 if phone else 15, GOLD if _hot(feedback) else CREAM, hud.bold)
	hud.buttons.append([feedback, "feedback"])
	if phone:
		var donate := Rect2(feedback.end.x,box.position.y,feedback.size.x,box.size.y)
		hud.center(donate, "Donate", 13, CREAM, hud.bold)
		hud.buttons.append([donate, "donate"])
