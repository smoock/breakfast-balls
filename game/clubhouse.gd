extends RefCounted
## Shared navigation and round labels, plus the desktop setup and roster sheets.
const Data = preload("res://game/data.gd")
const Home = preload("res://game/clubhouse_home.gd")
const INK := Color("06392e")
const DEEP := Color("032a22")
const CREAM := Color("fff9e5")
const GOLD := Color("ffce2c")
const MUTED := Color("c0ded0")
const BRASS := Color("e5b855")
const MODES := ["Stroke Play", "Skins", "Pin Challenge"]
const RULES := ["Fewest shots wins the round.", "Win a hole to take the pot. Ties carry over.", "One shot per pin. Highest score wins."]

var hud: Control
var game: Node
var home: Home
var page := "home"
var golfer_back := "home"
var last_pick := -1
var picked_at := -1.0
var reduce_motion: bool

func _init(owner_hud: Control) -> void:
	hud = owner_hud
	game = hud.game
	home = Home.new(hud)
	reduce_motion = DisplayServer.accessibility_should_reduce_animation() == 1

func show_page(next: String) -> void:
	if next == "golfers": golfer_back = page
	page = next
	hud.menu_focus = ""
	hud.queue_redraw()

func roster_summary() -> String:
	if game.player_count == 1: return Data.GOLFERS[game.roster[0]][0]
	var names := PackedStringArray()
	for i in game.player_count:
		names.append(Data.GOLFERS[game.roster[i]][0].get_slice(" ", 0))
	return ", ".join(names)

func format_summary() -> String:
	var route := "3 pins" if game.mode == game.CLOSEST_TO_PIN else "18 holes"
	if game.mode != game.CLOSEST_TO_PIN:
		if game.round_length == 3:
			route = Data.COURSES[game.course_index].trio_name if game.amen_corner else "Random 3"
		elif game.round_length == 9:
			route = "Front 9" if game.nine_side == 0 else "Back 9"
	return "%s · %s" % [MODES[game.mode], route]

func paint() -> void:
	if hud.home_visible():
		home.paint()
		return
	hud.draw_texture_rect(hud.vista, Rect2(0,0,1280,800), false)
	if game.state != "menu" or game.settings_open or game.help_open or game.parsec_setup_open: return
	hud.draw_rect(Rect2(0,0,1280,800), Color(DEEP,0.44))
	if page == "setup": _round_options()
	else: _team()

func _round_options() -> void:
	var course: Dictionary = Data.COURSES[game.course_index]
	hud.plate(Rect2(324,48,632,704), DEEP, 32, BRASS, 6)
	hud.text(Vector2(364,115), "Round setup", 43, CREAM, hud.display_font)
	var tee: int = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
	var course_label := "%s   ·   %s tees     →" % [course.name, course.tees[tee]]
	hud.button(Rect2(364,142,552,50), course_label, "courses")
	hud.text(Vector2(364,231), "PLAYERS ON THIS DEVICE", 13, MUTED, hud.bold)
	for i in 4:
		hud.button(Rect2(364+i*140,245,132,46), str(i+1), "players:%d"%(i+1), game.player_count==i+1)
	hud.text(Vector2(364,330), "GAME", 13, MUTED, hud.bold)
	for i in 3:
		hud.button(Rect2(364+i*187,344,178,46), MODES[i], "mode:%d"%i, game.mode==i)
	hud.text(Vector2(364,416), RULES[game.mode], 15, MUTED)
	if game.mode == game.CLOSEST_TO_PIN:
		hud.text(Vector2(364,454), "CHALLENGE ROUTE", 13, MUTED, hud.bold)
		var pins: Array = game.challenge_holes()
		for i in 3:
			var hole: int = pins[i]
			var label := "Hole %d" % (hole + 1) + (" · Pin 2" if pins.find(hole) != i else "")
			hud.center(Rect2(364+i*184,467,184,42), label, 20, GOLD, hud.bold)
			hud.center(Rect2(364+i*184,508,184,34), "%d yd"%Data.hole_yards(hole,0,game.course_index), 16, CREAM)
		hud.center(Rect2(364,540,552,32), "100 points per pin. Lose one per foot away. Miss the green and score 0.", 14, MUTED)
	else:
		hud.text(Vector2(364,454), "ROUND LENGTH", 13, MUTED, hud.bold)
		for i in 3:
			var holes: int = [3,9,18][i]
			hud.button(Rect2(364+i*187,468,178,46), "%d holes"%holes, "holes:%d"%holes, game.round_length==holes)
		match game.round_length:
			3:
				var route := "%s · %d–%d" % [course.trio_name, course.trio[0]+1, course.trio[-1]+1]
				hud.button(Rect2(364,526,270,44), "Random 3", "trio:0", not game.amen_corner)
				hud.button(Rect2(646,526,270,44), route, "trio:1", game.amen_corner)
			9:
				hud.button(Rect2(364,526,270,44), "Front 9 · 1–9", "nine:0", game.nine_side==0)
				hud.button(Rect2(646,526,270,44), "Back 9 · 10–18", "nine:1", game.nine_side==1)
			18:
				hud.center(Rect2(364,526,552,44), "The full course · All 18 holes", 16, MUTED)
	hud.button(Rect2(364,593,552,48), "Choose golfers   ·   " + roster_summary() + "   →", "golfers")
	hud.button(Rect2(364,670,182,52), "Back", "home")
	hud.button(Rect2(560,670,356,52), "Play round   →", "play", false, true)

func _team() -> void:
	hud.plate(Rect2(252,26,776,748),DEEP,30,BRASS,5)
	hud.text(Vector2(282,85),"Choose golfers",38,CREAM,hud.display_font)
	hud.text(Vector2(604,78),"PLAYERS",13,MUTED,hud.bold)
	for i in 4:
		hud.button(Rect2(685+i*80,49,72,44),str(i+1),"players:%d"%(i+1),game.player_count==i+1)
	if game.player_count > 1:
		var width: float = 728.0 / game.player_count
		for i in game.player_count:
			var label := "P%d  %s"%[i+1, Data.GOLFERS[game.roster[i]][0].get_slice(" ",0)]
			hud.button(Rect2(282+width*i,109,width-11,42),label,"slot:%d"%i,game.active_slot==i)
	else:
		hud.text(Vector2(282,137), "Select a golfer to compare their skills and carry distances.", 16, MUTED)
	var pick: int = game.roster[game.active_slot]
	if last_pick != pick:
		last_pick = pick
		picked_at = game.total_time
	var t := clampf((game.total_time-picked_at)/0.32,0,1)
	var lift := 0.0 if reduce_motion else sin(t*PI)
	for i in Data.BENGAL:
		var rect := Rect2(282+(i%4)*182,167+int(i/4)*139,171,126)
		var selected := i == pick
		var hovered := rect.has_point(hud.get_local_mouse_position())
		var accent := Color(Data.GOLFERS[i][2])
		var y := rect.position.y
		var face := GOLD if selected else Color("24745c") if hovered else Color("15523f")
		hud.plate(rect,face,19,CREAM if selected or hovered else Color("49836b"),3)
		var center := rect.position + Vector2(rect.size.x*0.5,50)
		var radius := (44.0+3*lift) if selected else 43.0 if hovered else 41.0
		hud.portrait(center, radius, i, CREAM if selected else accent)
		if selected:
			var badge := rect.position+Vector2(146,24)
			hud.draw_circle(badge,13,INK,true,-1,true)
			hud.draw_polyline(PackedVector2Array([badge+Vector2(-6,0),badge+Vector2(-1,5),badge+Vector2(6,-5)]),CREAM,3,true)
			hud.glint(rect.position+Vector2(27,43),11+3*lift)
			hud.glint(rect.position+Vector2(40,24),6)
		hud.center(Rect2(rect.position.x,y+92,171,31),Data.GOLFERS[i][0],15,INK if selected else CREAM,hud.bold)
		hud.buttons.append([rect,"golfer:%d"%i])
	if game.bengal_unlocked:
		_secret_golfer(pick == Data.BENGAL, lift)
	_profile()
	hud.button(Rect2(683,684,316,56),"Done",golfer_back,false,true)

# Keep the original eight targets in place when the extra pick appears.
func _secret_golfer(selected: bool, lift: float) -> void:
	var rect := Rect2(282,677,335,72)
	var hovered := rect.has_point(hud.get_local_mouse_position())
	var face := GOLD if selected else Color("24745c") if hovered else DEEP
	var ink := INK if selected else CREAM
	hud.plate(rect,face,36,CREAM if selected or hovered else BRASS,5)
	hud.portrait(Vector2(324,713),30+lift*3,Data.BENGAL,CREAM if selected else GOLD)
	var label := "GOLFER UNLOCKED!" if hud.just_unlocked else "SECRET MENU"
	hud.text(Vector2(372,702),label,12,INK if selected else GOLD,hud.bold)
	hud.text(Vector2(371,734),Data.GOLFERS[Data.BENGAL][0],27,ink,hud.display_font)
	hud.glint(Vector2(584,706),9+3*lift,CREAM if selected else GOLD)
	hud.buttons.append([rect,"golfer:%d"%Data.BENGAL])

func _profile() -> void:
	var id: int = game.roster[game.active_slot]
	var profile: Dictionary = Data.GOLFER_PROFILES[id]
	hud.plate(Rect2(282,445,717,198),CREAM,19,Color("ffe097"))
	hud.text(Vector2(305,481),Data.GOLFERS[id][0],29,INK,hud.display_font)
	hud.text(Vector2(306,506),profile.archetype.to_upper(),12,Color("136448"),hud.bold)
	for i in profile.notes.size():
		hud.text(Vector2(306,532+i*20),profile.notes[i],12 if hud.font.get_string_size(profile.notes[i],HORIZONTAL_ALIGNMENT_LEFT,-1,13).x>262 else 13,INK)
	hud.draw_line(Vector2(306,570),Vector2(559,570),Color("cac3a6"))
	for i in 2:
		var x := 307 + i*137
		hud.text(Vector2(x,592),"DRIVER CARRY" if i==0 else "7 IRON CARRY",10,Color("506953"),hud.bold)
		hud.text(Vector2(x,619),"%d yd"%roundi(Data.golfer_carry(id,i*6)),20,INK,hud.bold)
	hud.draw_line(Vector2(580,465),Vector2(580,623),Color("cac3a6"))
	for i in Data.STAT_NAMES.size():
		var y := 473+i*36
		var rating := Data.golfer_rating(id,i)
		hud.text(Vector2(601,y),Data.STAT_NAMES[i],13,INK,hud.bold)
		hud.text(Vector2(700,y),Data.STAT_HINTS[i],11,Color("506953"))
		hud.draw_string(hud.bold,Vector2(921,y),"%d/10"%rating,HORIZONTAL_ALIGNMENT_RIGHT,57,13,INK)
		for tick in 10:
			hud.panel(Rect2(601+tick*38,y+6,35,8),Color("087954") if tick<rating else Color("d6d7bd"),4)
