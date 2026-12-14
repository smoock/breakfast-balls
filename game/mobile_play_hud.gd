extends RefCounted

const Data = preload("res://game/data.gd")
const INK := Color("#173d33")
const PANEL := Color("#153b31f5")
const BUTTON := Color("#285046")
const RULE := Color("#537367")
const PAPER := Color("#f5efd9")
const FOIL := Color("#eec66c")
const MUTED := Color("#bed0c1")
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
	var fill := FOIL if selected else BUTTON
	hud.panel(rect, fill.lightened(0.06) if action == pressed_action else fill, 9, RULE if not selected else Color.TRANSPARENT)
	hud.center(rect, label, font_size, INK if selected else PAPER, hud.bold)

func _line(rect: Rect2, label: String, font_size: int, color: Color, face: Font) -> void:
	hud.draw_string(face, Vector2(rect.position.x, rect.get_center().y + font_size * 0.34),
		label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, font_size, color)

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
	_draw_header()
	match game.state:
		"aim":
			if game.can_control_turn():
				_draw_controls()
			else:
				_status("Saving shot…" if game.online.pending else "Waiting for %s" % game.players[game.player_index].tag)
		"flight":
			_draw_ball()
			var message: String = "%s  ·  %s" % ["In flight" if game.in_air else "Rolling", game.shot_distance_text(game.shot_distance)]
			if game.online.active:
				_status(message)
			else:
				var speed := Rect2(hud.size.x-90,hud.size.y-52,82,44)
				var travel := Rect2(8,speed.position.y,speed.position.x-14,44)
				hud.panel(travel,PANEL,10,RULE)
				hud.center(travel,message,15,PAPER,hud.bold)
				_button(speed,"1×" if game.fast_flight else "4×  →","speed",game.fast_flight)
			if not game.impact_pending:
				var shot := Rect2(8,80,minf(hud.size.x-16,304),27)
				hud.panel(shot,PANEL,7)
				hud.center(shot,game.last_shot,12,FOIL,hud.bold)
		"result": _draw_result()

func _draw_header() -> void:
	var width := hud.size.x
	var margin := 8.0
	var show_map: bool = game.state == "aim"
	var more_rect := Rect2(width - 60, margin, 52, 48)
	_button(more_rect, "More", "more", false, 13)
	var info_end := more_rect.position.x - 6
	if show_map:
		var map := Rect2(info_end - 69, margin, 69, 74)
		hud.panel(map, PANEL, 9, RULE)
		hud.yardage_book.paint_thumbnail(hud, game, Rect2(map.position + Vector2(6,4), Vector2(57,48)))
		hud.center(Rect2(map.position + Vector2(0,52), Vector2(69,19)), "Map", 12, FOIL, hud.bold)
		targets["map"] = map
		info_end = map.position.x - 6
	var info := Rect2(margin, margin, minf(info_end-margin, 304), 68)
	hud.panel(info, PANEL, 10)
	var column := Rect2(info.position + Vector2(10,3), Vector2(info.size.x-16,20))
	var hole := "Hole %d · Par %d" % [game.hole_index+1, Data.HOLES[game.hole_index][1]]
	if game.practice_active: hole = "Practice · " + ["Putt", "Chip", "Pitch"][game.practice_station]
	_line(column, hole, 14, FOIL, hud.bold)
	column.position.y += 20
	_line(column, "%s to pin" % game.distance_text(), 18, PAPER, hud.serif)
	var player: Dictionary = game.players[game.player_index]
	column.position.y += 22
	var stroke: int = player.strokes + (1 if game.state == "aim" else 0)
	_line(column, "%s · Shot %d · %s" % [player.tag, stroke, game.course.lie_at(game.ball_pos).capitalize()], 12, MUTED, hud.font)
	if game.state != "aim": return
	if game.practice_active:
		var i: int = game.practice_station
		var goal := Rect2(margin,info.end.y+4,minf(width-16,304),27)
		hud.panel(goal,PANEL,7)
		hud.center(goal,"Inside %d ft   ·   Best %s   ·   Streak %d" % [game.drills.radius(i),game.drills.best(i),game.drills.streak],12,FOIL,hud.bold)
		return
	var wind := Rect2(margin, info.end.y+4, 83, 25)
	hud.panel(wind, PANEL, 7)
	var angle: float = atan2(game.wind.x, -game.wind.y) - game.aim
	var vector := Vector2(sin(angle), -cos(angle)) * 7
	var center := wind.position + Vector2(13,12)
	if game.wind.length() > 0.1: hud._arrow(center-vector, center+vector, FOIL, 1.5)
	else: hud.draw_circle(center, 2.5, FOIL)
	_line(Rect2(wind.position+Vector2(26,0), Vector2(56,25)), "%d mph" % roundi(game.wind.length()), 12, PAPER, hud.bold)
	var callout: String = game.pressure_reason()
	if game.breakfast_flash>0.0: callout="FRESH BALL"
	elif callout=="" and game.mode==2: callout="FINISH ON GREEN"
	elif callout=="" and game.mode==1: callout="POT %d" % game.skin_pot
	if callout!="":
		var badge := Rect2(96,84,145,25)
		hud.panel(badge,PANEL,7)
		hud.center(badge,callout,11,FOIL,hud.bold)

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
		targets["bag"] = club
		hud.panel(club, PANEL, 9, RULE)
		var name := str(Data.CLUBS[game.club][0])
		if club.size.x < 110: name = Data.CLUBS[game.club][1]
		elif game.club == 9 and club.size.x < 140: name = "Pitch wedge"
		_line(Rect2(club.position+Vector2(10,2),Vector2(club.size.x-24,24)), name, 16, PAPER, hud.bold)
		var range_value: String = game.shot_distance_text(game.club_range()) if game.club == 13 else "%d yd" % roundi(game.club_range()*game.lie_factor())
		if club.size.x >= 110: range_value += " roll" if game.club == 13 else " carry"
		_line(Rect2(club.position+Vector2(10,25),Vector2(club.size.x-16,22)), range_value, 12, MUTED, hud.font)
		var chevron := Vector2(club.end.x-12, club.get_center().y)
		hud.draw_polyline(PackedVector2Array([chevron+Vector2(-3,2),chevron+Vector2(1,-2),chevron+Vector2(5,2)]), FOIL, 1.6, true)
		for direction in [-1, 1]:
			var rect := left if direction < 0 else right
			_button(rect, "", "aim:%d" % direction)
			var point := rect.get_center()
			hud._arrow(point-Vector2(direction*7,0), point+Vector2(direction*7,0), PAPER, 2)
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
		hud.panel(bar,PANEL,9,RULE)
		hud.power_ruler(bar)
		_button(Rect2(bar.end.x+5,bar.position.y,57,46),"Free","free",game.planned_power==0.0,13)
		if compact and hud.size.y>=570:
			var hint := Rect2(8,bar.position.y-29,bar_width,24)
			hud.panel(hint,PANEL,6)
			var message := "Swipe to aim  ·  Tap the bar to set power"
			if game.planned_power>0.0: message="Power pauses at %d%%  ·  Release on center" % roundi(game.planned_power*100)
			hud.center(hint,message,12,MUTED,hud.font)
	var instruction := "Hold to putt" if game.club == 13 else "Hold to swing"
	if charging:
		instruction = "Release" if short_screen else "Release on center"
		if game.power_ready(): instruction = "On target  ·  Lift in gold" if compact else "Lift in gold"
	_button(swing, instruction, "swing", true, 14 if short_screen else 16)

func _draw_meter(swing: Rect2) -> void:
	var width := maxf(218,swing.size.x)
	var meter := Rect2(swing.end.x-width,swing.position.y-72,width,64)
	hud.panel(meter, PANEL, 9, RULE)
	var power: float = game.swing_power()
	_line(Rect2(meter.position+Vector2(10,1),Vector2(76,27)), "%d%%" % roundi(power*100), 19,
		Color("#ffac8f") if power>1 else FOIL, hud.bold)
	_line(Rect2(meter.position+Vector2(76,2),Vector2(meter.size.x-80,26)), game.power_distance_text(power), 13, PAPER, hud.font)
	var rail := Rect2(meter.position+Vector2(13,41),Vector2(meter.size.x-26,5))
	hud.draw_rect(rail,RULE)
	var half: float = rail.size.x*0.5*game.meter_half_width()
	hud.draw_rect(Rect2(rail.get_center()-Vector2(half,5), Vector2(half*2,10)),FOIL)
	var needle: float = rail.get_center().x+rail.size.x*0.5*game.face_meter()
	hud.draw_line(Vector2(needle,rail.position.y-6),Vector2(needle,rail.end.y+6),PAPER,3,true)
	if game.path_offset != 0.0:
		hud.draw_circle(rail.get_center()+Vector2(game.path_offset*rail.size.x*0.5,13),3,FOIL)

func _draw_map() -> void:
	hud.draw_rect(Rect2(Vector2.ZERO,hud.size),Color("#091d16cc"))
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

func _sheet_frame(title: String, width: float, height: float, close_action: String) -> Rect2:
	hud.draw_rect(Rect2(Vector2.ZERO,hud.size),Color("#091d16bf"))
	var frame := Rect2((hud.size-Vector2(width,height))/2, Vector2(width,height))
	hud.panel(frame,PANEL,14,RULE)
	_line(Rect2(frame.position+Vector2(14,6),Vector2(width-98,45)), title, 23, PAPER, hud.serif)
	_button(Rect2(frame.end.x-77,frame.position.y+6,68,44), "Done", close_action, false, 14)
	return frame

func _draw_bag() -> void:
	var width := minf(590,hud.size.x-16)
	var columns := 7 if hud.size.x >= 540 else 4
	if hud.size.y < 340:
		columns = mini(7,floori((width-16)/48))
	var rows := ceili(float(Data.CLUBS.size())/columns)
	var height := 119.0 + rows*50
	var frame := _sheet_frame("Your bag", width, height, "closebag")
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

func _draw_more() -> void:
	var actions := []
	if game.state == "aim":
		actions.append(["Tee view" if game.overview else "Flyover","overview"])
		if game.practice_active:
			actions.append_array([["Putt station","station:0"],["Chip station","station:1"],["Pitch station","station:2"]])
		elif not game.online.active: actions.append(["Scorecard","card"])
	actions.append(["Sound on" if game.sound_enabled else "Sound off","sound"])
	actions.append(["How to play","help"])
	if not game.online.active: actions.append(["Pause","pause"])
	actions.append(["Feedback","feedback"])
	var columns := 3 if hud.size.x >= 540 else 2
	var rows := ceili(float(actions.size())/columns)
	var width := minf(500,hud.size.x-16)
	var frame := _sheet_frame("On the course", width, 67+rows*50, "closemore")
	var cell_width := (width-20-(columns-1)*6)/columns
	for i in range(actions.size()):
		var cell := Rect2(frame.position+Vector2(10+(i%columns)*(cell_width+6),57+floori(float(i)/columns)*50),Vector2(cell_width,44))
		_button(cell,actions[i][0],actions[i][1],false,14)

func _draw_ball() -> void:
	if game.impact_pending: return
	var bounds := Rect2(15,96,hud.size.x-30,hud.size.y-160)
	var raw: Vector2 = game.camera.unproject_position(game.ball.global_position)
	var behind: bool = game.camera.is_position_behind(game.ball.global_position)
	if behind: raw = Vector2(hud.size.x/2,bounds.position.y-30)
	var at := raw.clamp(bounds.position,bounds.end)
	hud.draw_circle(at,9,Color("#102b2566"),true,-1,true)
	hud.draw_arc(at,10,0,TAU,32,PAPER,2,true)
	if raw.distance_squared_to(at) > 4:
		hud._arrow(at,at+at.direction_to(raw)*14,FOIL,2)
	else: hud.draw_circle(at,2.5,PAPER,true,-1,true)

func _status(message: String) -> void:
	var width := minf(360,hud.size.x-16)
	var rect := Rect2((hud.size.x-width)/2,hud.size.y-52,width,44)
	hud.panel(rect,PANEL,10,RULE)
	hud.center(rect,message,16,PAPER,hud.bold)

func _draw_result() -> void:
	var width := minf(450,hud.size.x-16)
	var has_record: bool = not game.record_notice.is_empty()
	var height := 207 if has_record else 185
	var rect := Rect2((hud.size.x-width)/2,hud.size.y-height-8,width,height)
	hud.panel(rect,PANEL,14,FOIL)
	var inner_width := width-24
	var x := rect.position.x+12
	var y := rect.position.y
	_line(Rect2(x,y+5,inner_width,20), hud.practice_banner() if game.practice_active else game.last_shot,12,FOIL,hud.bold)
	# Two lines leave room for the longer hole-out and water-penalty messages.
	hud.draw_multiline_string(hud.bold, Vector2(x,y+45),game.result_title,
		HORIZONTAL_ALIGNMENT_LEFT,inner_width,16,2,PAPER)
	hud.draw_multiline_string(hud.font, Vector2(x,y+82),game.result_detail,
		HORIZONTAL_ALIGNMENT_LEFT,inner_width,13,2,MUTED)
	_line(Rect2(x,y+106,inner_width,20),game.shot_feedback(),13,PAPER,hud.font)
	if has_record: _line(Rect2(x,y+126,inner_width,21),game.record_notice,12,FOIL,hud.bold)
	var next := Rect2(x,rect.end.y-54,inner_width,44)
	if not game.can_control_turn():
		hud.center(next,"Saving shot…" if game.online.pending else "Waiting for %s" % game.players[game.player_index].tag,15,FOIL,hud.bold)
	elif game.can_take_breakfast_ball():
		next.size.x = (inner_width-6)*0.45
		_button(next,"Play it","continue",true)
		_button(Rect2(next.end.x+6,next.position.y,inner_width-next.size.x-6,44),"Breakfast Ball","breakfast")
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
