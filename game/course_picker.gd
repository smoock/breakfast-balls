extends RefCounted
## Course and tee previews are shared by both clubhouses. Back leaves the
## current round untouched, including the tee preference during Pin Challenge.
const Data = preload("res://game/data.gd")
const INK := Color("06392e")
const DEEP := Color("032a22")
const CREAM := Color("fff9e5")
const GOLD := Color("ffce2c")
const BRASS := Color("e5b855")
const MUTED := Color("c0ded0")
const CREDIT := "© OpenStreetMap contributors"

var hud: Control
var game: Node
var preview := -1
var tees := 0
var image: Texture2D
var pars: Array[int] = []
var distances: Array = []

func _init(owner_hud: Control) -> void:
	hud = owner_hud
	game = hud.game
	for course in Data.COURSES:
		var par := 0
		var yards := [0, 0]
		for hole in course.holes:
			par += hole[1]
			yards[0] += hole[2]
			yards[1] += hole[3]
		pars.append(par)
		distances.append([_yards(yards[0]), _yards(yards[1])])

func _yards(distance: int) -> String:
	var digits := str(distance)
	return digits.insert(digits.length() - 3, ",") + " yd"

func summary(index: int, tee: int) -> String:
	return "%d holes   ·   Par %d   ·   %s" % [Data.holes(index).size(), pars[index], distances[index][tee]]

func tee_label(index: int, tee: int) -> String:
	return "%s · %s" % [game.tee_name(tee), Data.COURSES[index].tees[tee]]

func tee_summary(index: int, tee: int) -> String:
	return "%s · %s" % [Data.COURSES[index].tees[tee], distances[index][tee]]

func practice_label() -> String:
	return "Short-game practice" if game.course_index == 0 else "Practice at " + Data.COURSES[0].name

func action(key: String, value: int) -> void:
	if game.state != "menu" or game.online.active: return
	if key == "courses":
		tees = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
		_show(game.course_index)
	elif preview >= 0:
		match key:
			"course": _show(value)
			"coursetees":
				if game.mode != game.CLOSEST_TO_PIN: tees = clampi(value, 0, 1)
			"choosecourse":
				game.select_course(preview)
				if game.mode != game.CLOSEST_TO_PIN: game.tees = tees
				close()
			"closecourses": close()

func _show(index: int) -> void:
	if index < 0 or index >= Data.COURSES.size(): return
	preview = index
	image = Data.map_preview(index)

func close() -> void:
	preview = -1
	image = null

func handle_key(code: Key) -> void:
	match code:
		KEY_ESCAPE: close()
		KEY_ENTER, KEY_KP_ENTER: action("choosecourse", 0)
		KEY_UP: _show(posmod(preview - 1, Data.COURSES.size()))
		KEY_DOWN: _show((preview + 1) % Data.COURSES.size())
		KEY_LEFT, KEY_RIGHT: action("coursetees", 1 - tees)
	hud.queue_redraw()

func paint() -> void:
	hud.draw_texture_rect(hud.vista, Rect2(0,-48,1280,848), false)
	hud.draw_rect(Rect2(0,0,1280,800), Color(DEEP,0.48))
	hud.plate(Rect2(95,34,1090,722), DEEP, 32, BRASS, 6)
	hud.text(Vector2(140,102), "Choose a course", 42, CREAM, hud.display_font)
	hud.glint(Vector2(484,70), 11, GOLD)
	hud.glint(Vector2(509,94), 7, CREAM)
	for i in Data.COURSES.size():
		var course: Dictionary = Data.COURSES[i]
		var rect := Rect2(127,134 + 84*i,411,74)
		var selected := i == preview
		var hover := rect.has_point(hud.get_local_mouse_position())
		var face := GOLD if selected else Color("24745c") if hover else Color("15523f")
		hud.plate(rect, face, 18, CREAM if selected or hover else Color("49836b"))
		var y := rect.position.y
		hud.text(Vector2(148,y+31), course.name, 19, INK if selected else CREAM, hud.bold)
		hud.text(Vector2(148,y+55), course.location, 14, INK if selected else MUTED)
		var badge := Rect2(424,y+20,99,34)
		hud.panel(badge, INK if selected else DEEP, 17)
		hud.center(badge, distances[i][tees], 14, GOLD if selected else CREAM, hud.bold)
		hud.buttons.append([rect,"course:%d" % i])
	hud.center(Rect2(127,632,411,28), "↑ ↓  Browse courses      ·      Enter  Select", 13, MUTED, hud.bold)
	hud.button(Rect2(127,672,411,52), "Back", "closecourses")
	_preview_card()
	var use_course := Rect2(565,670,589,56)
	hud.plate(use_course, GOLD, 28, Color.WHITE if use_course.has_point(hud.get_local_mouse_position()) else CREAM, 4)
	hud.center(use_course, "Select course", 29, INK, hud.display_font)
	hud.center(Rect2(1092,670,50,56), "→", 24, INK, hud.bold)
	hud.buttons.append([use_course,"choosecourse"])

func _preview_card() -> void:
	var course: Dictionary = Data.COURSES[preview]
	hud.plate(Rect2(565,60,589,590), CREAM, 23, BRASS)
	hud.text(Vector2(596,103), course.name, 33, INK, hud.display_font)
	hud.draw_string(hud.bold, Vector2(967,99), "18 HOLES  ·  PAR %d" % pars[preview],
		HORIZONTAL_ALIGNMENT_RIGHT, 155, 13, INK)
	var frame := Rect2(595,121,528,396)
	hud.panel(frame.grow(3), INK, 4)
	if image != null:
		hud.draw_texture_rect(image, frame, false)
		hud.draw_string(hud.font, Vector2(595,534), CREDIT, HORIZONTAL_ALIGNMENT_RIGHT, 528, 11, INK)
	hud.draw_multiline_string(hud.font, Vector2(595,557), course.description,
		HORIZONTAL_ALIGNMENT_LEFT, 528, 15, 2, INK)
	if game.mode == game.CLOSEST_TO_PIN:
		hud.center(Rect2(583,590,553,41), "Pin Challenge   ·   %s   ·   %s" % [tee_label(preview,0),
			distances[preview][0]], 15, INK, hud.bold)
	else:
		for i in 2:
			var label := "%s  ·  %s" % [tee_label(preview,i),distances[preview][i]]
			hud.button(Rect2(583+282*i,590,271,41), label, "coursetees:%d" % i, i == tees)
