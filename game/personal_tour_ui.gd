extends RefCounted
## Tour tickets share their labels, goals and actions between the two clubhouse layouts.
const Stops = preload("res://game/personal_tour_stops.gd")
const Data = preload("res://game/data.gd")
const DEEP := Color("032a22")
const INK := Color("06392e")
const CREAM := Color("fff9e5")
const GOLD := Color("ffce2c")
const MUTED := Color("c0ded0")
const BRASS := Color("e5b855")
const MEDALS := [Color("ebaa73"), Color("d7e5e7"), GOLD]
const CHAPTERS := ["Ball flight", "Recovery", "On the green", "Closing rounds"]
const UNSAVED := "Couldn’t save. Progress may be lost when you leave."
var hud: Control
var game: Node
var tour: RefCounted:
	get: return game.tour
var _last_press := Vector2.ZERO
var _last_screen := ""
var _pressed_at := 0

func _init(owner_hud: Control) -> void:
	hud = owner_hud
	game = hud.game

func repeated_press(event: InputEvent) -> bool:
	# A sheet can disappear under a second tap. In landscape the Play button
	# can occupy the same spot as Swing. Leave deliberate aim taps untouched.
	if not (event is InputEventScreenTouch or event is InputEventMouseButton): return false
	if not event.pressed: return false
	var now := Time.get_ticks_msec()
	if tour.active and game.state != _last_screen and now - _pressed_at < 330 and _last_press.distance_to(event.position) < 24:
		return true
	_last_screen = game.state
	_last_press = event.position
	_pressed_at = now
	return false

func entered_play() -> void:
	# Rebuilding the hole can take longer than the interval between taps.
	# Start the guard when play actually becomes available.
	_last_screen = ""
	_pressed_at = Time.get_ticks_msec()

func action(key: String, index: int) -> void:
	match key:
		"tour":
			if game.state == "menu": tour.open()
			else: tour.overview()
		"tour_stop": tour.select(index)
		"tour_play": tour.play()
		"tour_watch": tour.watch()
		"tour_retry": tour.retry()
		"tour_next": tour.advance()
		"tour_recap": tour.recap()

func _medal_counts() -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for stop in Stops.STOPS:
		counts[tour.progress.medal(stop.id)] += 1
	return counts

func _resume(stop: Dictionary) -> bool:
	return tour.progress.checkpoint.get("id", "") == stop.id

func _best(stop: Dictionary) -> String:
	var best: int = tour.progress.best(stop.id)
	return "Best  " + Stops.format_score(stop, best) if best >= 0 else "No best yet"

func _play_label() -> String:
	if _resume(tour.stop): return "Resume stop"
	if tour.progress.best(tour.stop.id) >= 0: return "Replay stop"
	return "Play stop %02d" % (tour.index + 1)

func _location(stop: Dictionary) -> String:
	var holes := PackedStringArray()
	for hole in stop.holes: holes.append(str(hole + 1))
	return "%s  ·  %s %s" % [Data.COURSES[stop.course].name, "Hole" if holes.size() == 1 else "Holes", ", ".join(holes)]

func _best_line() -> String:
	if tour.improved: return "New personal best"
	return _best(tour.stop)

func _headline() -> String:
	if not tour.medal: return "Try again"
	return Stops.MEDALS[tour.medal - 1] + " medal"

func _next_label() -> String:
	return "Season recap" if tour.index == Stops.STOPS.size() - 1 else "Next stop"

func _result_goal() -> String:
	if not tour.medal: return tour.next_goal
	var next := "All 12 stops complete"
	if tour.index + 1 < Stops.STOPS.size():
		next = "Up next   ·   " + Stops.STOPS[tour.index + 1].title
	return next if tour.medal == 3 else tour.next_goal + "    ·    " + next

func _status() -> String:
	if not tour.progress.saved: return UNSAVED
	if not tour.progress.unlocked(tour.stop.id): return "Earn bronze at %s to play this stop." % Stops.STOPS[tour.index - 1].title
	if _resume(tour.stop):
		var lie: Dictionary = tour.progress.checkpoint.state
		return "Resume on hole %d with shot %d." % [tour.stop.holes[lie.scores.size()] + 1, lie.strokes + 1]
	if not tour.progress.checkpoint.is_empty(): return "Starting this stop replaces your unfinished attempt."
	if tour.progress.medal(tour.stop.id): return "Replay as often as you like. Your best stays."
	return "Earn bronze or better to unlock the next stop." if tour.index < Stops.STOPS.size() - 1 else "Earn bronze or better to finish the season."

func _medallion(at: Vector2, level: int, radius: float) -> void:
	var face: Color = MEDALS[level - 1]
	for side in [-1, 1]:
		var ribbon := PackedVector2Array()
		for point in [Vector2(0, 0.5), Vector2(0.65, 0.5), Vector2(0.86, 1.55), Vector2(0.5, 1.35), Vector2(0.2, 1.63)]:
			ribbon.append(at + point * Vector2(side, 1) * radius)
		hud.draw_colored_polygon(ribbon, Color("dd6143"))
	hud.draw_circle(at, radius, face, true, -1, true)
	hud.draw_arc(at, radius * 0.78, 0, TAU, 40, face.darkened(0.35), 1.5, true)
	hud.glint(at, radius * 0.59, INK)

func entry() -> void:
	if game.bengal_unlocked:
		hud.button(Rect2(539, 19, 335, 47), "Personal Tour   ·   12 stops   →", "tour")
		return
	var box := Rect2(619, 34, 254, 106)
	var hover := box.has_point(hud.get_local_mouse_position())
	hud.plate(box, INK if hover else DEEP, 25, CREAM if hover else BRASS, 4)
	_medallion(Vector2(653, 81), 3, 19)
	var remaining := _medal_counts()[0]
	hud.text(Vector2(687, 63), "SOLO   ·   12 STOPS", 12, MUTED, hud.bold)
	hud.text(Vector2(686, 98), "Personal Tour", 27, CREAM, hud.display_font)
	var caption := "Start season  →" if remaining == Stops.STOPS.size() and tour.progress.checkpoint.is_empty() else "%d / 12 complete  →" % (Stops.STOPS.size() - remaining)
	hud.text(Vector2(687, 122), caption, 14, GOLD, hud.bold)
	hud.buttons.append([box, "tour"])

func _route_row(i: int) -> void:
	var stop: Dictionary = Stops.STOPS[i]
	var chapter := floori(i / 3.0)
	var x := 90 + 300 * (chapter % 2)
	var y := 197 + 252 * floori(chapter / 2.0) + 67 * (i % 3)
	if i % 3 == 0:
		hud.text(Vector2(x + 4, y - 15), CHAPTERS[chapter].to_upper(), 13, GOLD, hud.bold)
	var rect := Rect2(x, y, 284, 59)
	var selected: bool = tour.index == i
	var unlocked: bool = tour.progress.unlocked(stop.id)
	var hover := rect.has_point(hud.get_local_mouse_position())
	var medal: int = tour.progress.medal(stop.id)
	var face := CREAM if selected else Color("24745c") if hover else Color("15523f") if unlocked else INK
	hud.plate(rect, face, 15, GOLD if selected else MUTED if hover else Color("54866e") if unlocked else Color("215446"), 2)
	hud.center(Rect2(x + 5, y, 41, 59), "%02d" % (i + 1), 17, INK if selected else GOLD if unlocked else MUTED, hud.bold)
	var ink := INK if selected else CREAM if unlocked else MUTED
	hud.text(Vector2(x + 50, y + 24), stop.title, 15, ink, hud.bold)
	var detail := _best(stop) if tour.progress.best(stop.id) >= 0 else "Ready to play" if unlocked else "Locked"
	if _resume(stop): detail = "In progress"
	if medal: detail = Stops.MEDALS[medal - 1] + "  ·  " + detail
	hud.text(Vector2(x + 50, y + 44), detail, 12, INK if selected else MUTED)
	if medal: _medallion(Vector2(x + 257, y + 25), medal, 13)
	hud.buttons.append([rect, "tour_stop:%d" % i])

func _goals(at: Vector2) -> void:
	var stop: Dictionary = tour.stop
	for i in 3:
		var rect := Rect2(at + Vector2(i * 145, 0), Vector2(138, 99))
		hud.panel(rect, INK, 16)
		_medallion(rect.position + Vector2(69, 20), i + 1, 12)
		hud.center(Rect2(rect.position + Vector2(0, 40), Vector2(138, 24)), Stops.MEDALS[i], 14, MEDALS[i], hud.bold)
		hud.center(Rect2(rect.position + Vector2(0, 64), Vector2(138, 24)), Stops.format_score(stop, stop.goals[i]), 16, CREAM, hud.bold)

func overview() -> void:
	var stop: Dictionary = tour.stop
	hud.draw_texture_rect(hud.vista, Rect2(0, -48, 1280, 848), false)
	hud.draw_rect(Rect2(0, 0, 1280, 800), Color(DEEP, 0.40))
	hud.plate(Rect2(54, 46, 1172, 708), DEEP, 32, BRASS, 6)
	hud.draw_texture_rect(hud.mascot, Rect2(85, 65, 76, 76), false)
	hud.text(Vector2(178, 118), "Personal Tour", 43, CREAM, hud.display_font)
	var completed := Stops.STOPS.size() - _medal_counts()[0]
	hud.draw_string(hud.bold, Vector2(441, 110), "%d / 12 COMPLETE" % completed, HORIZONTAL_ALIGNMENT_RIGHT, 228, 14, GOLD)
	for i in Stops.STOPS.size(): _route_row(i)
	hud.button(Rect2(90, 667, 284, 52), "Clubhouse", "menu")
	if completed == Stops.STOPS.size(): hud.button(Rect2(390, 667, 284, 52), "Season recap", "tour_recap")
	else: hud.center(Rect2(390, 667, 284, 52), "Play solo   ·   Saved on this device" if tour.progress.saved else "Play solo   ·   Saving unavailable", 14, MUTED, hud.bold)

	# Diner ticket with the challenge and the three distances in playing units.
	hud.plate(Rect2(703, 78, 488, 568), CREAM, 24, BRASS)
	hud.text(Vector2(733, 117), "STOP %02d   /   12" % (tour.index + 1), 14, INK, hud.bold)
	hud.draw_string(hud.bold, Vector2(886, 117), _best(stop), HORIZONTAL_ALIGNMENT_RIGHT, 274, 14, INK)
	hud.text(Vector2(733, 175), stop.title, 40, INK, hud.display_font)
	hud.text(Vector2(733, 207), _location(stop), 15, INK, hud.bold)
	hud.draw_dashed_line(Vector2(718, 231), Vector2(1176, 231), Color("99a48c"), 2, 8)
	for x in [703, 1191]: hud.draw_circle(Vector2(x, 231), 10, DEEP, true, -1, true)
	hud.draw_multiline_string(hud.bold, Vector2(733, 271), stop.objective, HORIZONTAL_ALIGNMENT_LEFT, 429, 19, 3, INK)
	_goals(Vector2(733, 349))
	hud.text(Vector2(733, 485), "CADDIE TIP", 13, INK, hud.bold)
	hud.draw_multiline_string(hud.font, Vector2(733, 512), stop.tip, HORIZONTAL_ALIGNMENT_LEFT, 429, 17, 3, INK)
	hud.draw_multiline_string(hud.bold, Vector2(733, 598), _status(), HORIZONTAL_ALIGNMENT_LEFT, 429, 14, 2, INK if tour.progress.saved else Color("aa3b27"))
	var play := Rect2(703, 666, 488, 54)
	if not tour.progress.unlocked(stop.id):
		hud.panel(play, INK, 27)
		hud.center(play, "Locked   ·   Complete stop %02d" % tour.index, 17, MUTED, hud.bold)
		return
	hud.plate(play, GOLD, 28, Color.WHITE if play.has_point(hud.get_local_mouse_position()) else CREAM, 4)
	hud.center(play, _play_label(), 26, INK, hud.display_font)
	hud.center(Rect2(1120, 666, 54, 54), "→", 24, INK, hud.bold)
	hud.buttons.append([play, "tour_play"])

func result() -> void:
	hud.draw_rect(Rect2(0, 0, 1280, 800), Color(DEEP, 0.45))
	hud.plate(Rect2(335, 205, 610, 429), DEEP, 28, BRASS, 6)
	if tour.medal: _medallion(Vector2(640, 178), tour.medal, 46)
	else: hud.draw_texture_rect(hud.mascot, Rect2(591, 134, 98, 98), false)
	hud.glint(Vector2(562, 188), 12, GOLD)
	hud.glint(Vector2(718, 164), 9, CREAM)
	hud.center(Rect2(360, 251, 560, 22), "STOP %02d   ·   %s" % [tour.index + 1, tour.stop.title.to_upper()], 14, GOLD, hud.bold)
	hud.center(Rect2(360, 279, 560, 55), _headline(), 42, CREAM, hud.display_font)
	hud.center(Rect2(360, 342, 560, 29), "%s    ·    %s" % [Stops.format_score(tour.stop, tour.score), _best_line()], 18, GOLD, hud.bold)
	hud.draw_multiline_string(hud.font, Vector2(379, 411), tour.feedback, HORIZONTAL_ALIGNMENT_CENTER, 522, 17, 3, CREAM)
	hud.center(Rect2(352, 476, 576, 30), _result_goal(), 16, MUTED, hud.bold)
	if not tour.progress.saved: hud.center(Rect2(352, 510, 576, 21), UNSAVED, 13, GOLD, hud.bold)
	var watch: bool = tour.can_watch()
	hud.button(Rect2(362, 550, 122 if watch else 161, 51), "Tour stops", "tour")
	if watch: hud.button(Rect2(493, 550, 130, 51), "Watch shot", "tour_watch")
	var retry_x := 632 if watch else 535
	var next_x := 749 if watch else 710
	hud.button(Rect2(retry_x, 550, (next_x - 9 if tour.medal else 918) - retry_x, 51), "Retry", "tour_retry", false, not tour.medal)
	if tour.medal: hud.button(Rect2(next_x, 550, 918 - next_x, 51), _next_label() + "   →", "tour_next", false, true)

func _recap_line() -> String:
	var target: String = tour.progress.goal_id()
	if tour.progress.medal(target) == 3: return "Twelve gold medals. A perfect season!"
	for stop in Stops.STOPS:
		if stop.id == target:
			return "Next target    %s  ·  %s" % [stop.title, Stops.next_goal(stop, tour.progress.best(target))]
	return ""

func recap() -> void:
	var counts := _medal_counts()
	hud.draw_texture_rect(hud.vista, Rect2(0, -48, 1280, 848), false)
	hud.draw_rect(Rect2(0, 0, 1280, 800), Color(DEEP, 0.40))
	hud.plate(Rect2(147, 48, 986, 704), DEEP, 32, BRASS, 6)
	hud.draw_texture_rect(hud.mascot, Rect2(219, 68, 100, 100), false)
	hud.glint(Vector2(211, 95), 11, GOLD)
	hud.glint(Vector2(331, 152), 8, CREAM)
	hud.center(Rect2(320, 77, 640, 24), "PERSONAL TOUR     ·     12 / 12 COMPLETE", 14, GOLD, hud.bold)
	hud.center(Rect2(320, 104, 640, 54), "Season complete!", 48, CREAM, hud.display_font)
	for i in 3:
		var x := 301 + i * 256
		_medallion(Vector2(x, 215), i + 1, 23)
		hud.text(Vector2(x + 40, 226), "%d  %s" % [counts[i + 1], Stops.MEDALS[i]], 22, MEDALS[i], hud.bold)
	hud.plate(Rect2(192, 277, 896, 298), CREAM, 23, BRASS, 3)
	hud.draw_line(Vector2(640, 299), Vector2(640, 553), Color("ccd0b6"), 2)
	for i in Stops.STOPS.size():
		var stop: Dictionary = Stops.STOPS[i]
		var x := 219 + 447 * floori(i / 6.0)
		var y := 318 + 44 * (i % 6)
		_medallion(Vector2(x + 11, y - 8), tour.progress.medal(stop.id), 11)
		hud.text(Vector2(x + 37, y), "%02d   %s" % [i + 1, stop.title], 16, INK, hud.bold)
		hud.draw_string(hud.font, Vector2(x + 244, y), Stops.format_score(stop, tour.progress.best(stop.id)), HORIZONTAL_ALIGNMENT_RIGHT, 145, 16, INK)
	hud.center(Rect2(190, 591, 900, 42), _recap_line() if tour.progress.saved else UNSAVED, 18, GOLD, hud.bold)
	hud.button(Rect2(326, 656, 305, 54), "Clubhouse", "menu")
	hud.button(Rect2(649, 656, 305, 54), "Replay a stop   →", "tour", false, true)

# Phone sheets reuse the scroll container, sticky footer and real touch targets.
func mobile(menus: Control) -> void:
	match game.state:
		"tour": _mobile_overview(menus)
		"tour_result": _mobile_result(menus)
		"tour_recap": _mobile_recap(menus)

func _mobile_overview(m: Control) -> void:
	var stop: Dictionary = tour.stop
	var completed := Stops.STOPS.size() - _medal_counts()[0]
	var kicker := "Personal Tour    ·    Stop %02d / 12" % (tour.index + 1)
	if m._wide_picker(): kicker += "    ·    Scroll for tips and stops"
	m._title(kicker, stop.title)
	m._label(m.body, _location(stop), 13, MUTED, hud.bold)
	m._label(m.body, stop.objective, 17, CREAM, hud.bold)
	var goals: HBoxContainer = m._card()
	for i in 3:
		var label: Label = m._label(goals, Stops.MEDALS[i] + "\n" + Stops.format_score(stop, stop.goals[i]), 13, MEDALS[i], hud.bold)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m._label(m.body, stop.tip, 15)
	var medal: int = tour.progress.medal(stop.id)
	if tour.progress.best(stop.id) >= 0:
		m._label(m.body, _best(stop) + ("  ·  " + Stops.MEDALS[medal - 1] if medal else ""), 14, GOLD, hud.bold)
	m._label(m.body, _status(), 14, MUTED if tour.progress.saved else GOLD, hud.bold)
	m._label(m.body, "SEASON   ·   %d / 12 COMPLETE" % completed, 12, GOLD, hud.bold)
	var row: HBoxContainer
	for i in Stops.STOPS.size():
		if i % 6 == 0:
			row = m._row()
			row.add_theme_constant_override("separation", 3)
		var entry: Dictionary = Stops.STOPS[i]
		var button: Button = m._button(row, "%02d" % (i + 1), "tour_stop:%d" % i, tour.index == i)
		if tour.index == i: continue
		var level: int = tour.progress.medal(entry.id)
		if level: button.add_theme_color_override("font_color", MEDALS[level - 1])
		elif not tour.progress.unlocked(entry.id):
			button.add_theme_stylebox_override("normal", m._style(DEEP, 20))
			button.add_theme_color_override("font_color", MUTED)
	if completed == Stops.STOPS.size(): m._button(m.body, "Season recap", "tour_recap")
	m._button(m.footer, "Clubhouse", "menu")
	if tour.progress.unlocked(stop.id):
		m._button(m.footer, _play_label(), "tour_play", true)
	else:
		m._label(m.footer, "Locked", 15, MUTED, hud.bold).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _mobile_result(m: Control) -> void:
	m._title("Stop %02d   ·   %s" % [tour.index + 1, tour.stop.title], _headline())
	var summary: HBoxContainer = m._card()
	m._image(summary, hud.mascot, 57)
	m._label(summary, Stops.format_score(tour.stop, tour.score) + "\n" + _best_line(), 17, GOLD, hud.bold)
	m._label(m.body, tour.feedback, 16)
	m._label(m.body, _result_goal(), 15, MUTED, hud.bold)
	if not tour.progress.saved: m._label(m.body, UNSAVED, 14, GOLD)
	var row: HBoxContainer = m._row()
	m._button(row, "Tour stops", "tour")
	if tour.can_watch(): m._button(row, "Watch shot", "tour_watch")
	m._button(m.footer, "Retry", "tour_retry", not tour.medal)
	if tour.medal: m._button(m.footer, _next_label(), "tour_next", true)

func _mobile_recap(m: Control) -> void:
	m._title("Personal Tour   ·   12 / 12 complete", "Season complete!")
	var counts := _medal_counts()
	var summary: HBoxContainer = m._card()
	for i in 3:
		var label: Label = m._label(summary, "%d\n%s" % [counts[i + 1], Stops.MEDALS[i]], 16, MEDALS[i], hud.bold)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m._label(m.body, _recap_line(), 15, CREAM, hud.bold)
	if not tour.progress.saved: m._label(m.body, UNSAVED, 14, GOLD)
	for i in Stops.STOPS.size():
		var stop: Dictionary = Stops.STOPS[i]
		var row: HBoxContainer = m._row()
		var name_label: Label = m._label(row, "%02d   %s" % [i + 1, stop.title], 14, CREAM, hud.bold)
		name_label.size_flags_stretch_ratio = 1.4
		var score: Label = m._label(row, Stops.format_score(stop, tour.progress.best(stop.id)), 14, MEDALS[tour.progress.medal(stop.id) - 1], hud.bold)
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	m._button(m.footer, "Clubhouse", "menu")
	m._button(m.footer, "Tour stops", "tour", true)
