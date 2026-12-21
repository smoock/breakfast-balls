extends RefCounted

const Data = preload("res://game/data.gd")
const INK := Color("#06392e")
const PANEL := Color("#032a22f7")
const BUTTON := Color("#106348")
const RULE := Color("#559478")
const PAPER := Color("#fff9e5")
const FOIL := Color("#ffce2c")
const MUTED := Color("#c0ded0")
const PEACH := Color("#ff9362")
const BRASS := Color("#c89b42")
const NO_POINTER := -2
const MOUSE_POINTER := -1

var hud: Control
var game: Node:
	get: return hud.game
var targets: Dictionary = {}
var sheet := ""
var pointer := NO_POINTER
var pressed_action := ""
var last_position := Vector2.ZERO
var pressed_state := ""
var drawn_state := ""
var drawn_player := -1
var map_card := Rect2()
var swing_origin := Vector2.ZERO

func _init(owner_hud: Control) -> void:
	hud = owner_hud

func modal_open() -> bool:
	return hud.reading_book or sheet != ""

func release_pointer() -> void:
	pointer = NO_POINTER
	pressed_action = ""
	pressed_state = ""

func cancel_input() -> void:
	if pointer != NO_POINTER:
		game.cancel_swing_input()
	release_pointer()
	sheet = ""
	hud.reading_book = false
	targets.clear()

func _button(rect: Rect2, label: String, action: String, selected := false, font_size := 15) -> void:
	targets[action] = rect
	var light := action.begins_with("aim:") or (action == "free" and selected)
	var fill := PAPER if light else FOIL if selected else BUTTON
	var rim := BRASS if light else PAPER if selected else RULE
	var pressed := action == pressed_action
	var capsule := light or action in ["swing", "continue", "breakfast", "closemap", "more"]
	hud.plate(rect, fill.darkened(0.07) if pressed else fill, 24 if capsule else 14, rim, 1 if pressed else 3)
	if not label.is_empty():
		hud.center(rect, label, font_size, INK if selected or light else PAPER, hud.bold)

func _line(rect: Rect2, label: String, font_size: int, color: Color, face: Font) -> void:
	hud.draw_string(face, Vector2(rect.position.x, rect.get_center().y + font_size * 0.34),
		label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, font_size, color)

func _flag_badge(at: Vector2) -> void:
	hud.draw_circle(at, 17, FOIL, true, -1, true)
	hud.draw_circle(at, 15, INK, true, -1, true)
	hud.panel(Rect2(at+Vector2(-10,5), Vector2(20,6)), MUTED, 3)
	hud.draw_circle(at+Vector2(-3,7), 2, INK, true, -1, true)
	hud.draw_line(at+Vector2(-3,7), at+Vector2(-3,-10), PAPER, 1.6, true)
	hud.draw_colored_polygon(PackedVector2Array([at+Vector2(-2,-10), at+Vector2(10,-6), at+Vector2(-2,-2)]), PEACH)

func _compass(at: Vector2) -> void:
	hud.draw_arc(at, 10, 0, TAU, 24, RULE, 1.2, true)
	if game.wind.length() > 0.1:
		var angle: float = atan2(game.wind.x, -game.wind.y) - game.aim
		var tip := Vector2(sin(angle), -cos(angle)) * 9
		var side := tip.orthogonal() * 0.36
		hud.draw_colored_polygon(PackedVector2Array([at-tip, at+side, at-side]), MUTED)
		hud.draw_colored_polygon(PackedVector2Array([at+tip, at+side, at-side]), FOIL)
	hud.draw_circle(at, 2, PEACH, true, -1, true)

func draw_hud() -> void:
	if drawn_state != game.state or drawn_player != game.player_index:
		cancel_input()
	drawn_state = game.state
	drawn_player = game.player_index
	targets.clear()
	if game.players.is_empty(): return
	if hud.reading_book:
		_draw_map()
		return
	if sheet == "bag" and game.state == "aim" and game.can_control_turn():
		_draw_bag()
		return
	if sheet == "more":
		_draw_more()
		return
	sheet = ""
	if game.online.active:
		hud.draw_pin_target()
	_draw_header()
	match game.state:
		"aim":
			if game.can_control_turn():
				_draw_controls()
			else:
				_status("Syncing…" if game.online.pending else "Watching %s · %s" % [game.players[game.player_index].tag, Data.CLUBS[game.club][1]])
				# Reuse the compact group board only when it leaves the fairway clear.
				var top := hud.size.y - 52
				var height: float = 43 + game.players.size()*31
				if hud.size.y > height+300 and hud.size.x >= 303:
					top = hud.size.y-height-62
					hud.draw_set_transform(Vector2((hud.size.x-287)/2-24,top),0,Vector2.ONE)
					hud._live_scores(true)
					hud.draw_set_transform(Vector2.ZERO)
				if hud.size.x < 560 and top >= 270:
					if _recap(Rect2(8,top-32,hud.size.x-16,26)): top -= 32
				if game.online.view == 2 and top > 125:
					hud._other_balls(Rect2(), Rect2(8,112,hud.size.x-16,top-120))
		"flight":
			_draw_ball()
			var message: String = game.shot_progress_text()
			if game.online.active:
				_status(message)
			else:
				var speed := Rect2(hud.size.x-90,hud.size.y-52,82,44)
				var travel := Rect2(8,speed.position.y,speed.position.x-14,44)
				hud.plate(travel,PANEL,22,RULE,2)
				hud.center(travel,message,15,PAPER,hud.bold)
				_button(speed,"1×" if game.fast_flight else "4×  →","speed",game.fast_flight)
			if not game.impact_pending:
				var shot := Rect2(8,80,minf(hud.size.x-16,304),27)
				hud.plate(shot,PANEL,14,BRASS,1)
				hud.center(shot,game.last_shot,12,FOIL,hud.bold)
		"result": _draw_result()

func _draw_header() -> void:
	var width := hud.size.x
	var margin := 8.0
	var show_map: bool = game.state == "aim"
	var more_rect := Rect2(width - 60, margin, 52, 48)
	_button(more_rect, "", "more")
	for i in [-1,0,1]:
		hud.draw_circle(more_rect.get_center()+Vector2(i*8,-7),2.2,FOIL,true,-1,true)
	hud.center(Rect2(more_rect.position+Vector2(0,22),Vector2(52,19)), "More", 12, PAPER, hud.bold)
	var info_end := more_rect.position.x - 6
	if show_map:
		var map := Rect2(info_end - 69, margin, 69, 74)
		hud.plate(map, BUTTON if pressed_action == "map" else PANEL, 15, BRASS, 2)
		hud.yardage_book.paint_thumbnail(hud, game, Rect2(map.position + Vector2(6,4), Vector2(57,48)))
		hud.center(Rect2(map.position + Vector2(0,52), Vector2(69,19)), "Map", 12, FOIL, hud.bold)
		targets["map"] = map
		info_end = map.position.x - 6
	var info := Rect2(margin, margin, minf(info_end-margin, 228), 68)
	hud.plate(info, PANEL, 19, BRASS, 2)
	_flag_badge(info.position+Vector2(25,25))
	var column := Rect2(info.position+Vector2(49,3),Vector2(info.size.x-57,20))
	var hole := "Hole %d" % (game.hole_index+1)
	var detail := "Par %d" % Data.holes(game.course_index)[game.hole_index][1]
	if game.practice_active:
		hole = "Practice"
		detail = ["Putt", "Chip", "Pitch"][game.practice_station]
	elif game.tour.active and game.tour.stop.holes.size() == 1:
		detail = "Finish" if game.tour.stop.kind == "strokes" else "1 shot"
	_line(column, hole, 17, FOIL, hud.display_font)
	var chip := Rect2(info.end.x-54,info.position.y+5,45,18)
	hud.panel(chip,BUTTON,9)
	hud.center(chip,detail,11,PAPER,hud.bold)
	column.position.y += 21
	var distance := "%s to pin" % game.distance_text()
	var size := 19
	while size > 13 and hud.bold.get_string_size(distance,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > column.size.x:
		size -= 1
	_line(column, distance, size, PAPER, hud.bold)
	var player: Dictionary = game.players[game.player_index]
	column = Rect2(info.position+Vector2(12,45),Vector2(info.size.x-22,18))
	var stroke: int = player.strokes + (1 if game.state == "aim" else 0)
	var lie: String = game.course.lie_at(game.ball_pos).capitalize()
	var status := "%s · Shot %d · %s" % [player.tag, stroke, lie]
	if hud.font.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x > column.size.x:
		status = "%s · #%d · %s" % [player.tag, stroke, lie]
	_line(column, status, 12, MUTED, hud.font)
	if game.state != "aim": return
	if game.practice_active:
		var i: int = game.practice_station
		var goal := Rect2(margin,84,minf(width-16,304),25)
		hud.plate(goal,PANEL,14,RULE,1)
		hud.center(goal,"Inside %d ft   ·   Best %s   ·   Streak %d" % [game.drills.radius(i),game.drills.best(i),game.drills.streak],12,FOIL,hud.bold)
		return
	var wind := Rect2(margin, info.end.y+5, 85, 27)
	hud.plate(wind, PANEL, 14, RULE, 1)
	_compass(wind.position+Vector2(15,13.5))
	_line(Rect2(wind.position+Vector2(30,0), Vector2(53,27)), "%d mph" % roundi(game.wind.length()), 12, PAPER, hud.bold)
	if game.tour.active:
		var goal := Rect2(98, 84, minf(width - 106, 222), 25)
		hud.plate(goal, PANEL, 13, BRASS, 1)
		hud.center(goal, "%02d   ·   %s" % [game.tour.index + 1, game.tour.stop.brief], 12, FOIL, hud.bold)
		return
	if game.online.active:
		# Landscape leaves a gap between the hole card and map, above the fairway.
		if width >= 560 and not game.keyboard_charge:
			var gap := Rect2(info.end.x+6,margin,info_end-info.end.x-6,46)
			_recap(gap)
		var hint: String = game.multiplayer_hint()
		if game.can_control_turn() and (game.online.turn_cue > 0 or (game.online.seat != game.player_index and hint.is_empty())):
			var cue := Rect2(96,84,150,25)
			hud.panel(cue,FOIL,12)
			hud.center(cue,"Your turn" if game.online.seat == game.player_index else "Covering "+player.tag,13,INK,hud.bold)
			return
		if not hint.is_empty() and game.breakfast_flash <= 0.0:
			var room := minf(width-106,280)
			var pixels := 12 if hud.bold.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x <= room-20 else 11
			var span: float = hud.bold.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x+20
			if span <= room:
				var prompt := Rect2(98,84,span,25)
				hud.plate(prompt,PANEL,13,BRASS,1)
				hud.center(prompt,hint,pixels,FOIL,hud.bold)
				return
	var callout: String = game.pressure_reason()
	if game.breakfast_flash>0.0: callout="FRESH BALL"
	elif callout=="" and game.mode==2: callout="FINISH ON GREEN"
	elif callout=="" and game.mode==1: callout="POT %d" % game.skin_pot
	if callout!="":
		var badge := Rect2(98,84,145,25)
		hud.plate(badge,PANEL,13,BRASS,1)
		hud.center(badge,callout,11,FOIL,hud.bold)

func _recap(slot: Rect2) -> bool:
	var recap: String = game.online.recap
	if recap.is_empty(): return false
	var stacked := slot.size.y >= 44
	var label := "Last shot"
	var inset := 0 if stacked else 68
	var pixels := 12
	while pixels >= 11:
		var span: float = hud.font.get_string_size(recap,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x + inset + 24
		if span <= slot.size.x:
			var card := Rect2(slot.get_center().x-span*0.5,slot.position.y,span,slot.size.y)
			hud.plate(card,PANEL,13,RULE,1)
			var title := Rect2(card.position,Vector2(span,21)) if stacked else Rect2(card.position+Vector2(6,0),Vector2(inset,card.size.y))
			hud.center(title,label,11,FOIL,hud.bold)
			var body := Rect2(card.position+Vector2(0,19),Vector2(span,22)) if stacked else Rect2(card.position+Vector2(inset,0),Vector2(span-inset,card.size.y))
			hud.center(body,recap,pixels,PAPER,hud.font)
			return true
		pixels -= 1
	return false

func _club_badge(at: Vector2) -> void:
	# The head silhouette matches the club in hand.
	hud.draw_circle(at, 18, BUTTON, true, -1, true)
	hud.draw_arc(at, 18, 0, TAU, 32, RULE, 1, true)
	var grip := at+Vector2(8,-11)
	var heel := at+Vector2(-2,8)
	hud.draw_line(grip,heel,PAPER,2,true)
	hud.draw_line(grip,grip.lerp(heel,0.39),FOIL,3.5,true)
	if game.club == 13:
		hud.panel(Rect2(heel+Vector2(-9,-1),Vector2(13,4)), FOIL, 1)
	elif game.club < 4:
		hud.panel(Rect2(heel+Vector2(-10,-5),Vector2(13,9)), FOIL, 4)
	else:
		hud.draw_colored_polygon(PackedVector2Array([heel+Vector2(-10,-5),heel+Vector2(1,-1),heel+Vector2(1,3),heel+Vector2(-11,3)]),FOIL)

func _draw_club(club: Rect2) -> void:
	targets["bag"] = club
	hud.plate(club, BUTTON if pressed_action == "bag" else PANEL, 19, RULE, 2)
	var inset := 11
	if club.size.x >= 158:
		_club_badge(club.position+Vector2(26,26))
		inset = 52
	var name := str(Data.CLUBS[game.club][0])
	var room := club.size.x - inset - 21
	if game.club == 9 and room < 130: name = "Pitch wedge"
	if hud.bold.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x > room:
		name = Data.CLUBS[game.club][1]
	_line(Rect2(club.position+Vector2(inset,3),Vector2(room,23)), name, 15, PAPER, hud.bold)
	var distance: String = game.shot_distance_text(game.club_range()) if game.club == 13 else "%d yd" % roundi(game.club_range()*game.lie_factor())
	if room >= 80: distance += " roll" if game.club == 13 else " carry"
	_line(Rect2(club.position+Vector2(inset,25),Vector2(room+5,22)), distance, 12, MUTED, hud.font)
	var tip := Vector2(club.end.x-14, club.get_center().y-2)
	hud.draw_polyline(PackedVector2Array([tip+Vector2(-5,4),tip,tip+Vector2(5,4)]),FOIL,2.2,true)

func _swing_button(rect: Rect2, label: String, size: int) -> void:
	_button(rect, "", "swing", true)
	var caption := rect
	var width: float = hud.bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	if width+60 < rect.size.x:
		# A ball on a tee sits just before the prompt, clear of the thumb target.
		var at := rect.get_center()-Vector2(width*0.5+6,2)
		hud.draw_colored_polygon(PackedVector2Array([at+Vector2(-5,7),at+Vector2(5,7),at+Vector2(0,15)]),INK)
		hud.draw_circle(at,9,INK,true,-1,true)
		hud.draw_circle(at,7,PAPER,true,-1,true)
		for d in [Vector2(4,0),Vector2(2,3),Vector2(-2,4)]:
			hud.draw_circle(at+d,1,RULE,true,-1,true)
		caption.position.x += 14
	hud.center(caption,label,size,INK,hud.bold)

func _draw_controls() -> void:
	var width := hud.size.x
	var bottom := hud.size.y - 8.0
	var short_screen := width < 560 and hud.size.y < 350
	var compact := width < 560 and not short_screen
	var swing_width := width-16 if compact else minf(228,width*0.36)
	if short_screen: swing_width = minf(156,width*0.33)
	var dock_width := width-16 if compact else minf(272,width-22-swing_width)
	var club := Rect2(8, bottom - (106 if compact else 52), dock_width - 106, 52)
	var left := Rect2(club.end.x+5, club.position.y, 48, 52)
	var right := Rect2(left.end.x+5, left.position.y, 48, 52)
	var swing := Rect2(width-swing_width-8,bottom-48,swing_width,48)
	var charging: bool = game.keyboard_charge
	if not charging or not compact:
		_draw_club(club)
		for direction in [-1, 1]:
			var rect := left if direction < 0 else right
			_button(rect, "", "aim:%d" % direction)
			var point := rect.get_center()
			hud._arrow(point-Vector2(direction*9,0), point+Vector2(direction*9,0), INK, 2.8)
	var bar_width := dock_width if compact else minf(width-16,332)
	var bar := Rect2(8,club.position.y-51,bar_width-62,46)
	var area := Rect2(0,109,width,maxf(0,bar.position.y-111))
	targets["aimcourse"] = area
	if game.club == 13: hud._green_grid(area, false)
	hud.draw_plan(area)
	if charging:
		_draw_meter(swing)
	else:
		targets["power"] = bar
		hud.plate(bar,PANEL,16,BRASS if game.planned_power > 0 else RULE,2)
		hud.power_ruler(bar)
		_button(Rect2(bar.end.x+5,bar.position.y,57,46),"Free","free",game.planned_power==0.0,13)
		# The previous shot can use the idle hint strip. Power instructions take priority.
		var show_recap := false
		if game.online.active and compact and hud.size.y >= 500 and game.planned_power == 0.0:
			show_recap = _recap(Rect2(8,bar.position.y-31,bar_width,26))
		if compact and hud.size.y>=570 and not show_recap:
			var message := "Swipe to aim  ·  Tap the bar to set power"
			if game.planned_power>0.0: message="Power pauses at %d%%  ·  Release on center" % roundi(game.planned_power*100)
			var hint_width := minf(bar_width,hud.font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+26)
			var hint := Rect2((width-hint_width)/2,bar.position.y-29,hint_width,24)
			hud.panel(hint,Color(PANEL,0.89),12)
			hud.center(hint,message,12,PAPER,hud.font)
	var instruction := "Hold to putt" if game.club == 13 else "Hold to swing"
	if charging:
		instruction = "Release" if short_screen else "Release on center"
		if game.power_ready(): instruction = "On target  ·  Lift in gold" if compact else "Lift in gold"
	_swing_button(swing, instruction, 14 if short_screen else 17)

func _draw_meter(swing: Rect2) -> void:
	var width := maxf(218,swing.size.x)
	var meter := Rect2(swing.end.x-width,swing.position.y-72,width,64)
	var power: float = game.swing_power()
	var accent := PEACH if power > 1.0 else FOIL
	hud.plate(meter, PANEL, 18, accent if game.power_ready() else RULE, 2)
	_line(Rect2(meter.position+Vector2(10,1),Vector2(76,27)), "%d%%" % roundi(power*100), 19,
		accent, hud.bold)
	_line(Rect2(meter.position+Vector2(76,2),Vector2(meter.size.x-80,26)), game.power_distance_text(power), 13, PAPER, hud.font)
	# The thin upper strip follows charge. The lower rail always shows face timing.
	var charge := Rect2(meter.position+Vector2(13,29),Vector2(meter.size.x-26,3))
	hud.panel(charge,BUTTON,2)
	hud.panel(Rect2(charge.position,Vector2(charge.size.x*minf(power,1.0),3)),accent,2)
	if game.planned_power > 0:
		var mark := charge.position+Vector2(charge.size.x*game.planned_power,0)
		hud.draw_line(mark-Vector2(0,2),mark+Vector2(0,5),PAPER,2,true)
	var rail := Rect2(meter.position+Vector2(13,43),Vector2(meter.size.x-26,6))
	hud.panel(rail,RULE,3)
	var half: float = rail.size.x*0.5*game.meter_half_width()
	hud.panel(Rect2(rail.get_center()-Vector2(half,6), Vector2(half*2,12)),FOIL,3)
	var needle: float = rail.get_center().x+rail.size.x*0.5*game.face_meter()
	hud.panel(Rect2(needle-3,rail.position.y-6,6,18),INK,3)
	hud.panel(Rect2(needle-1.5,rail.position.y-5,3,16),PAPER,2)
	if game.path_offset != 0.0:
		hud.draw_circle(rail.get_center()+Vector2(game.path_offset*rail.size.x*0.5,12),3,FOIL,true,-1,true)

func _draw_map() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO,hud.size),Color(PANEL,0.80))
	var card: Vector2 = hud.yardage_book.CARD_SIZE
	var landscape := hud.size.x > hud.size.y and (hud.size.x >= 500 or hud.size.y < 390)
	var available := hud.size-Vector2(132,16) if landscape else hud.size-Vector2(20,68)
	var scale_factor := minf(available.x/card.x, available.y/card.y)
	var scaled := card*scale_factor
	var origin := Vector2((hud.size.x-scaled.x-(116 if landscape else 0))/2,(hud.size.y-scaled.y-(0 if landscape else 52))/2)
	hud.draw_set_transform(origin,0,Vector2.ONE*scale_factor)
	map_card=Rect2(origin,scaled)
	if game.can_plan(): targets["plan"] = map_card
	hud.yardage_book.paint(hud,game,Vector2.ZERO,false,true)
	hud.draw_set_transform(Vector2.ZERO)
	var close := Rect2(origin.x+scaled.x+10,origin.y,106,46) if landscape else Rect2((hud.size.x-156)/2,origin.y+scaled.y+6,156,46)
	_button(close, "Close map", "closemap", true)

func _sheet_frame(title: String, width: float, height: float, close_action: String, detail := "") -> Rect2:
	hud.draw_rect(Rect2(Vector2.ZERO,hud.size),Color(PANEL,0.74))
	var frame := Rect2((hud.size-Vector2(width,height))/2, Vector2(width,height))
	hud.plate(frame,PANEL,23,BRASS,4)
	if close_action == "closebag":
		_club_badge(frame.position+Vector2(31,29))
	else:
		_flag_badge(frame.position+Vector2(31,29))
	var pixels := 25 if detail == "" else 21
	while pixels > 13 and hud.display_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x > width-138:
		pixels -= 1
	var title_height := 45 if detail == "" else 27
	_line(Rect2(frame.position+Vector2(57,5),Vector2(width-138,title_height)), title, pixels, PAPER, hud.display_font)
	if detail != "":
		_line(Rect2(frame.position+Vector2(57,31),Vector2(width-138,20)), detail, 12, FOIL, hud.font)
	_button(Rect2(frame.end.x-77,frame.position.y+6,68,44), "Done", close_action, false, 14)
	return frame

func _draw_bag() -> void:
	var width := minf(590,hud.size.x-16)
	var columns := 7 if hud.size.x >= 540 else 4
	if hud.size.y < 340:
		columns = mini(7,floori((width-16)/48))
	var rows := ceili(float(Data.CLUBS.size())/columns)
	var height := 119.0 + rows*50
	var frame := _sheet_frame("Your Bag", width, height, "closebag")
	var start := frame.position+Vector2(10,57)
	var cell_width := (width-20-(columns-1)*4)/columns
	for i in range(Data.CLUBS.size()):
		var col := i % columns
		var row := floori(float(i)/columns)
		var cell := Rect2(start+Vector2(col*(cell_width+4),row*50),Vector2(cell_width,46))
		var selected: bool = game.club == i
		_button(cell, "", "selectclub:%d" % i, selected)
		hud.center(Rect2(cell.position,Vector2(cell.size.x,26)),Data.CLUBS[i][1],15,INK if selected else PAPER,hud.bold)
		var range_yards: float = game.club_range(i)
		var distance := "%d ft" % roundi(range_yards*3) if i == 13 else "%d yd" % roundi(range_yards*game.lie_factor(i))
		hud.center(Rect2(cell.position+Vector2(0,24),Vector2(cell.size.x,18)),distance,12,INK if selected else MUTED,hud.font)
	var spin := Rect2(start.x,frame.end.y-55,width-20,45)
	var wedge: bool = game.club >= 9 and game.club <= 12
	if wedge: spin.size.x = (spin.size.x-6)/2
	_button(spin, ["Topspin","Neutral spin","Backspin"][game.spin+1], "spin")
	if wedge:
		var style := Rect2(spin.end.x+6,spin.position.y,spin.size.x,spin.size.y)
		_button(style, "Shot: " + Data.SHOT_STYLES[game.style_index()].name, "shotstyle:%d" % ((game.style_index()+1)%3))

func _next_view() -> String:
	return hud.VIEWS[(game.online.view+1)%hud.VIEWS.size()]

func _draw_more() -> void:
	var actions := []
	if game.online.active and not game.online.owns_turn() and game.state in ["aim","flight"]:
		actions.append([_next_view()+" view","overview"])
	elif game.state == "aim":
		actions.append(["Tee view" if game.overview else "Flyover","overview"])
		if game.practice_active:
			actions.append_array([["Putt station","station:0"],["Chip station","station:1"],["Pitch station","station:2"]])
		elif game.tour.active:
			if game.tour.stop.kind == "strokes": actions.append(["Scorecard", "card"])
			actions.append_array([["Retry stop","tour_retry"],["Tour stops","tour"]])
		elif not game.online.active: actions.append(["Scorecard","card"])
	actions.append(["Sound on" if game.sound_enabled else "Sound off","sound"])
	actions.append(["How to play","help"])
	if not game.online.active: actions.append(["Pause","pause"])
	actions.append(["Feedback","feedback"])
	var columns := 3 if hud.size.x >= 540 else 2
	var rows := ceili(float(actions.size())/columns)
	var width := minf(500,hud.size.x-16)
	var course: Dictionary = Data.COURSES[game.course_index]
	var detail := ""
	if game.tour.active:
		detail = "Stop %02d   ·   %s" % [game.tour.index + 1, game.tour.stop.title]
	elif not game.practice_active:
		var hole := "%d · %s" % [game.hole_index+1, course.holes[game.hole_index][0]]
		detail = "%s · %d yd" % [hole, Data.hole_yards(game.hole_index,game.round_tees,game.course_index)]
		if hud.font.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x > width-138:
			detail = hole
	var frame := _sheet_frame(course.name, width, 67+rows*50, "closemore", detail)
	var cell_width := (width-20-(columns-1)*6)/columns
	for i in range(actions.size()):
		var cell := Rect2(frame.position+Vector2(10+(i%columns)*(cell_width+6),57+floori(float(i)/columns)*50),Vector2(cell_width,44))
		var selected: bool = game.practice_active and actions[i][1] == "station:%d" % game.practice_station
		_button(cell,actions[i][0],actions[i][1],selected,14)

func _draw_ball() -> void:
	if game.impact_pending or game.cup_closeup(): return
	var bounds := Rect2(15,96,hud.size.x-30,hud.size.y-160)
	var raw: Vector2 = game.camera.unproject_position(game.ball.global_position)
	var behind: bool = game.camera.is_position_behind(game.ball.global_position)
	if behind: raw = Vector2(hud.size.x/2,bounds.position.y-30)
	var at := raw.clamp(bounds.position,bounds.end)
	hud.draw_circle(at,11,Color(PANEL,0.55),true,-1,true)
	hud.draw_arc(at,10,0,TAU,32,PAPER,2,true)
	hud.draw_arc(at,13,-PI*0.8,-PI*0.2,12,FOIL,2,true)
	if raw.distance_squared_to(at) > 4:
		hud._arrow(at,at+at.direction_to(raw)*14,FOIL,2)
	else: hud.draw_circle(at,2.5,PAPER,true,-1,true)

func _status(message: String) -> void:
	var width := minf(360,hud.size.x-16)
	var rect := Rect2((hud.size.x-width)/2,hud.size.y-52,width,44)
	if not game.online.active or game.online.owns_turn() or game.online.pending:
		hud.plate(rect,PANEL,22,BRASS,2)
		hud.center(rect,message,16,PAPER,hud.bold)
		return
	# Keep the entire pill tappable even while the shot distance is changing.
	targets["overview"] = rect
	hud.plate(rect,BUTTON if pressed_action == "overview" else PANEL,22,BRASS,2)
	var chip := Rect2(rect.end.x-115,rect.position.y+5,110,34)
	var text_area := Rect2(rect.position+Vector2(6,0),Vector2(width-125,44))
	var pixels := 14 if hud.bold.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x < text_area.size.x else 12
	hud.center(text_area,message,pixels,PAPER,hud.bold)
	hud.panel(chip,FOIL,17)
	var camera := chip.position+Vector2(18,17)
	hud.panel(Rect2(camera-Vector2(9,5),Vector2(12,10)),INK,2)
	hud.draw_colored_polygon(PackedVector2Array([camera+Vector2(2,0),camera+Vector2(9,-5),camera+Vector2(9,5)]),INK)
	hud.center(Rect2(chip.position+Vector2(29,0),Vector2(61,34)),_next_view(),13,INK,hud.bold)
	var arrow := chip.position+Vector2(98,17)
	hud.draw_polyline(PackedVector2Array([arrow-Vector2(4,5),arrow,arrow+Vector2(-4,5)]),INK,2,true)

func _draw_result() -> void:
	var width := minf(450,hud.size.x-16)
	var has_record: bool = not game.record_notice.is_empty()
	var height := 207 if has_record else 185
	var rect := Rect2((hud.size.x-width)/2,hud.size.y-height-8,width,height)
	hud.plate(rect,PANEL,22,BRASS,4)
	var inner_width := width-24
	var x := rect.position.x+12
	var y := rect.position.y
	var banner: String = hud.practice_banner() if game.practice_active else game.last_shot
	var title: String = game.result_title
	var heading_width := inner_width
	if hud.mascot != null and hud.bold.get_string_size(banner,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x <= inner_width-53:
		hud.draw_texture_rect(hud.mascot,Rect2(rect.end.x-56,y+10,43,43),false)
		heading_width -= 53
	_line(Rect2(x,y+5,heading_width,20),banner,12,FOIL,hud.bold)
	# Reserve up to two lines for long penalty messages and preserve the scoring units.
	var headline := title.capitalize()
	if not game.practice_active and game.mode != game.CLOSEST_TO_PIN and hud.display_font.get_string_size(headline,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x <= heading_width:
		_line(Rect2(x,y+24,heading_width,32),headline,24,PAPER,hud.display_font)
	else:
		hud.draw_multiline_string(hud.bold,Vector2(x,y+42),title,HORIZONTAL_ALIGNMENT_LEFT,heading_width,16,2,PAPER)
	hud.draw_multiline_string(hud.font, Vector2(x,y+82),game.result_detail,
		HORIZONTAL_ALIGNMENT_LEFT,inner_width,13,2,MUTED)
	_line(Rect2(x,y+106,inner_width,20),game.shot_feedback(),13,PAPER,hud.font)
	if has_record: _line(Rect2(x,y+126,inner_width,21),game.record_notice,12,FOIL,hud.bold)
	var next := Rect2(x,rect.end.y-54,inner_width,44)
	if not game.can_control_turn():
		var note: String = "Waiting for %s to decide" % game.players[game.player_index].tag if game.breakfast_offer else "Next turn shortly…"
		hud.center(next,"Saving shot…" if game.online.pending else note,15,FOIL,hud.bold)
	elif game.can_take_breakfast_ball():
		next.size.x = (inner_width-6)*0.45
		_button(next,"Play it","continue",true)
		_button(Rect2(next.end.x+6,next.position.y,inner_width-next.size.x-6,44),"Breakfast Ball","breakfast")
	elif game.online.active and game.online.result_delay > 0:
		_button(next,"Continue now · %ds" % ceili(game.online.result_delay),"continue",true)
	else:
		if game.practice_active:
			next.size.x = (inner_width-6)*0.48
			var station: int = (game.practice_station+1)%3
			_button(Rect2(next.end.x+6,next.position.y,inner_width-next.size.x-6,44),["Putt","Chip","Pitch"][station]+"  →","station:%d" % station)
		_button(next,"Try again" if game.practice_active else "Continue","continue",true)

func handle_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		if modal_open() and event.pressed and event.keycode in [KEY_ESCAPE, KEY_M, KEY_ENTER]:
			cancel_input()
			hud.queue_redraw()
			return true
		return modal_open() or pointer != NO_POINTER
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return true
	if event is InputEventScreenTouch:
		if event.canceled:
			if event.index == pointer: game.cancel_swing_input()
		elif event.pressed: _press(event.index,event.position)
		else: _release(event.index,event.position)
	elif event is InputEventScreenDrag:
		_move(event.index,event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed: _press(MOUSE_POINTER,event.position)
			else: _release(MOUSE_POINTER,event.position)
	elif event is InputEventMouseMotion:
		_move(MOUSE_POINTER,event.position)
	else: return false
	return true

func _press(id: int, at: Vector2) -> void:
	if pointer != NO_POINTER or game.keyboard_charge or game.dragging: return
	# The fairway is a fallback hit area. Check explicit controls first.
	var action := ""
	for key: String in targets:
		if key != "aimcourse" and targets[key].has_point(at):
			action = key
			break
	if action == "" and targets.has("aimcourse") and targets.aimcourse.has_point(at): action = "aimcourse"
	if action == "": return
	pointer = id
	pressed_action = action
	pressed_state = game.state
	last_position = at
	if game.state == "aim" and game.can_control_turn():
		if action == "swing":
			swing_origin = at
			game.begin_charged_swing()
		elif action == "power": hud.set_power_at(targets.power,at.x)
		elif action == "aimcourse": game.aiming_drag = true
	hud.queue_redraw()

func _move(id: int, at: Vector2) -> void:
	if id != pointer: return
	if pressed_state != game.state:
		game.cancel_swing_input()
		return
	if pressed_action == "swing" and not targets.get("swing",Rect2()).has_point(at):
		game.cancel_swing_input()
	elif pressed_action == "power" and targets.has("power"):
		hud.set_power_at(targets.power,at.x)
	elif pressed_action == "swing" and game.club!=13:
		# A small thumb drift should not shape an otherwise straight shot.
		var dx := at.x-swing_origin.x
		game.path_offset = signf(dx)*clampf((absf(dx)-12.0)/65.0,0.0,1.0)
	elif pressed_action == "aimcourse" and game.aiming_drag and game.can_control_turn():
		game.adjust_aim((at.x-last_position.x)*0.004)
	last_position = at

func _release(id: int, at: Vector2) -> void:
	if id != pointer: return
	var action := pressed_action
	var allowed: bool = pressed_state == game.state and targets.get(action,Rect2()).has_point(at)
	release_pointer()
	if action == "swing":
		if allowed and game.keyboard_charge and game.can_control_turn():
			game.release_charged_swing()
		else: game.cancel_swing_input()
	elif action == "aimcourse": game.aiming_drag = false
	elif action == "plan" and allowed: hud.yardage_book.plan_at(game,at,map_card)
	elif action == "power":
		if allowed: hud.set_power_at(targets.power,at.x)
	elif allowed: _activate(action)
	hud.queue_redraw()

func _activate(action: String) -> void:
	targets.clear()
	match action:
		"bag", "more":
			game.cancel_swing_input()
			sheet = action
		"map":
			game.cancel_swing_input()
			hud.reading_book = true
		"closemap", "closebag", "closemore": cancel_input()
		"aim:-1", "aim:1":
			game.adjust_aim(deg_to_rad(1.0 if action == "aim:1" else -1.0))
		_:
			if action != "spin" and not action.begins_with("shotstyle:"): sheet = ""
			hud._action(action)
