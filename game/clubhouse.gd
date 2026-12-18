extends RefCounted
## Desktop round builder. Each action uses the same rectangle for painting and hit testing.
const Data = preload("res://game/data.gd")
const Donations = preload("res://game/donations.gd")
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
var last_pick := -1
var picked_at := -1.0
var reduce_motion: bool

func _init(owner_hud: Control) -> void:
	hud = owner_hud
	game = hud.game
	reduce_motion = DisplayServer.accessibility_should_reduce_animation() == 1

func paint() -> void:
	# Leave the illustrated horizon open above both panels.
	hud.draw_texture_rect(hud.vista, Rect2(0,-48,1280,848), false)
	hud.draw_set_transform(Vector2(144,108), -0.065)
	hud.wordmark(Vector2.ZERO, 54)
	hud.draw_set_transform(Vector2.ZERO)
	hud.draw_texture_rect(hud.mascot, Rect2(22,14,123,123), false)
	hud.glint(Vector2(36,47),10)
	hud.glint(Vector2(126,124),8,GOLD)
	hud.glint(Vector2(470,41),13)
	_course_button()
	_round_options()
	_team()
	_profile()
	hud.draw_rect(Rect2(0,752,1280,48),Color("02261fef"))
	if game.state == "menu" and Donations.eligible(game):
		var note: String = hud.donation_message
		hud.text(Vector2(50,781),note if note != "" else "Optional support  ·  Stripe checkout",12,MUTED)
	var tip := "Each pin starts at 100 points. Lose one per foot away. Miss the green and score 0." if game.mode==2 else "Press B after your opening drive for one do-over. Club records won’t count."
	hud.glint(Vector2(511,776),10,GOLD)
	hud.text(Vector2(530,781),tip,13,CREAM)

func _course_button() -> void:
	var box := Rect2(895,34,351,106)
	var hovered := box.has_point(hud.get_local_mouse_position())
	var tee: int = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
	hud.plate(box, INK if hovered else DEEP, 25, CREAM if hovered else BRASS, 4)
	_flag(Vector2(923,89),GOLD)
	hud.text(Vector2(953,64),"COURSE",12,MUTED,hud.bold)
	var change := Rect2(1090,44,141,28)
	hud.panel(change,CREAM if hovered else GOLD,14)
	hud.center(change,"Change course  →",13,INK,hud.bold)
	hud.text(Vector2(952,100),Data.COURSES[game.course_index].name,27,CREAM,hud.display_font)
	hud.text(Vector2(953,123),hud.course_picker.summary(game.course_index,tee).to_upper(),12,GOLD,hud.bold)
	hud.buttons.append([box,"courses"])

func _round_options() -> void:
	hud.plate(Rect2(29,165,439,571),INK,26,BRASS,5)
	hud.text(Vector2(55,215),"Your round",36,CREAM,hud.display_font)
	var tee: int = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
	var tee_name: String = hud.course_picker.tee_label(game.course_index,tee)
	hud.draw_string(hud.bold,Vector2(239,210),tee_name.to_upper(),HORIZONTAL_ALIGNMENT_RIGHT,200,11,MUTED)
	hud.draw_line(Vector2(55,232),Vector2(442,232),Color("49816a"))
	hud.text(Vector2(55,266),"PLAYERS",13,CREAM,hud.bold)
	hud.text(Vector2(132,266),"on this device",13,MUTED)
	for i in 4:
		var rect := Rect2(55+i*99,279,90,43)
		hud.button(rect,str(i+1),"players:%d"%(i+1),game.player_count==i+1)
	hud.text(Vector2(55,353),"GAME",13,CREAM,hud.bold)
	for i in 3:
		hud.button(Rect2(55+i*132,365,123,41),MODES[i],"mode:%d"%i,game.mode==i)
	hud.text(Vector2(55,431),RULES[game.mode],14,MUTED)
	hud.text(Vector2(55,460),"ROUND LENGTH" if game.mode != 2 else "CHALLENGE ROUTE",13,CREAM,hud.bold)
	if game.mode == 2:
		hud.plate(Rect2(55,473,387,86),DEEP,17,Color("36745e"),1)
		var pins: Array = game.challenge_holes()
		for i in 3:
			var hole: int = pins[i]
			var alternate := pins.find(hole) != i
			var label := "Hole %d" % (hole+1) + (" · Pin 2" if alternate else "")
			hud.center(Rect2(55+i*129,478,129,38),label,15 if alternate else 19,GOLD,hud.bold)
			hud.center(Rect2(55+i*129,514,129,30),"%d yd"%Data.hole_yards(hole,0,game.course_index),15,CREAM)
	else:
		for i in 3:
			var holes: int = [3,9,18][i]
			hud.button(Rect2(55+i*132,471,123,41),"%d holes"%holes,"holes:%d"%holes,game.round_length==holes)
		match game.round_length:
			3:
				var course: Dictionary = Data.COURSES[game.course_index]
				var route := "%s · %d–%d" % [course.trio_name, course.trio[0]+1, course.trio[-1]+1]
				hud.button(Rect2(55,525,146,36),"Random 3","trio:0",not game.amen_corner)
				hud.button(Rect2(211,525,231,36),route,"trio:1",game.amen_corner)
			9:
				hud.button(Rect2(55,525,188,36),"Front 9 · 1–9","nine:0",game.nine_side==0)
				hud.button(Rect2(254,525,188,36),"Back 9 · 10–18","nine:1",game.nine_side==1)
			18:
				hud.center(Rect2(55,524,387,39),"The full course · All 18 holes",15,MUTED,hud.bold)
	var play := Rect2(55,577,387,57)
	var hovered := play.has_point(hud.get_local_mouse_position())
	hud.plate(play,GOLD,28,Color.WHITE if hovered else Color("fff6b0"),5)
	_flag(Vector2(89,606),INK)
	hud.center(play,"Let’s golf!",30,INK,hud.display_font)
	hud.center(Rect2(381,577,54,57),"→",24,INK,hud.bold)
	hud.buttons.append([play,"play"])
	for i in 3:
		hud.button(Rect2(55+i*132,649,123,34),["How to swing","Leaderboard","Settings"][i],["help","leaderboard","settings"][i])
	var practice := Rect2(55,692,387,37)
	hud.plate(practice,Color.WHITE if practice.has_point(hud.get_local_mouse_position()) else CREAM,17,Color("ffeeb3"))
	hud.center(practice,hud.course_picker.practice_label(),15,INK,hud.bold)
	hud.buttons.append([practice,"practice"])

func _flag(at: Vector2, color: Color) -> void:
	hud.draw_set_transform(at+Vector2(-4,11),0,Vector2(1,0.4))
	hud.draw_arc(Vector2.ZERO,12,0,TAU,32,color,3.5,true)
	hud.draw_set_transform(Vector2.ZERO)
	hud.draw_line(at+Vector2(-4,-15),at+Vector2(-4,11),color,3,true)
	hud.draw_colored_polygon(PackedVector2Array([at+Vector2(-4,-15),at+Vector2(13,-9),at+Vector2(-4,-2)]),color)

func _team() -> void:
	hud.plate(Rect2(486,165,764,571),DEEP,26,BRASS,5)
	hud.text(Vector2(513,215),"Pick your golfer",35,CREAM,hud.display_font)
	for i in game.player_count:
		var label := "P%d  %s"%[i+1, Data.GOLFERS[game.roster[i]][0].split(" ")[0]]
		hud.button(Rect2(744+122*i,184,114,38),label,"slot:%d"%i,game.active_slot==i)
	var pick: int = game.roster[game.active_slot]
	if last_pick != pick:
		last_pick = pick
		picked_at = game.total_time
	var t := clampf((game.total_time-picked_at)/0.32,0,1)
	var lift := 0.0 if reduce_motion else sin(t*PI)
	for i in Data.BENGAL:
		var rect := Rect2(509+(i%4)*182,239+int(i/4)*139,171,126)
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

# Keep the original eight targets in place when the extra pick appears.
func _secret_golfer(selected: bool, lift: float) -> void:
	var rect := Rect2(539,76,335,72)
	var hovered := rect.has_point(hud.get_local_mouse_position())
	var face := GOLD if selected else Color("24745c") if hovered else DEEP
	var ink := INK if selected else CREAM
	hud.plate(rect,face,36,CREAM if selected or hovered else BRASS,5)
	hud.portrait(Vector2(581,112),30+lift*3,Data.BENGAL,CREAM if selected else GOLD)
	var label := "GOLFER UNLOCKED!" if hud.just_unlocked else "SECRET MENU"
	hud.text(Vector2(629,101),label,12,INK if selected else GOLD,hud.bold)
	hud.text(Vector2(628,133),Data.GOLFERS[Data.BENGAL][0],27,ink,hud.display_font)
	hud.glint(Vector2(841,105),9+3*lift,CREAM if selected else GOLD)
	hud.buttons.append([rect,"golfer:%d"%Data.BENGAL])

func _profile() -> void:
	var id: int = game.roster[game.active_slot]
	var profile: Dictionary = Data.GOLFER_PROFILES[id]
	hud.plate(Rect2(509,517,717,198),CREAM,19,Color("ffe097"))
	hud.text(Vector2(532,553),Data.GOLFERS[id][0],29,INK,hud.display_font)
	hud.text(Vector2(533,578),profile.archetype.to_upper(),12,Color("136448"),hud.bold)
	for i in profile.notes.size():
		hud.text(Vector2(533,604+i*20),profile.notes[i],12 if hud.font.get_string_size(profile.notes[i],HORIZONTAL_ALIGNMENT_LEFT,-1,13).x>262 else 13,INK)
	hud.draw_line(Vector2(533,642),Vector2(786,642),Color("cac3a6"))
	for i in 2:
		var x := 534 + i*137
		hud.text(Vector2(x,664),"DRIVER CARRY" if i==0 else "7 IRON CARRY",10,Color("506953"),hud.bold)
		hud.text(Vector2(x,691),"%d yd"%roundi(Data.golfer_carry(id,i*6)),20,INK,hud.bold)
	hud.draw_line(Vector2(807,537),Vector2(807,695),Color("cac3a6"))
	for i in Data.STAT_NAMES.size():
		var y := 545+i*36
		var rating := Data.golfer_rating(id,i)
		hud.text(Vector2(828,y),Data.STAT_NAMES[i],13,INK,hud.bold)
		hud.text(Vector2(927,y),Data.STAT_HINTS[i],11,Color("506953"))
		hud.draw_string(hud.bold,Vector2(1148,y),"%d/10"%rating,HORIZONTAL_ALIGNMENT_RIGHT,57,13,INK)
		for tick in 10:
			hud.panel(Rect2(828+tick*38,y+6,35,8),Color("087954") if tick<rating else Color("d6d7bd"),4)
