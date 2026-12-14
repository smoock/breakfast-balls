extends Control

const Data=preload("res://game/data.gd")
const Donations=preload("res://game/donations.gd")
const INK=Color("173d33")
const CREAM=Color("f5efd9")
const GOLD=Color("eec66c")
const MUTED=Color("a8bdb0")
var yardage_book = preload("res://game/yardage_book.gd").new()
var reading_book := false
var setting_power := false
const POWER_BAR := Rect2(527,703,293,44)
const ENLARGED_BOOK := Rect2(406,18,468,712)
var game: Node
var font: Font=ThemeDB.fallback_font
var bold: Font=ThemeDB.fallback_font
var serif: Font=ThemeDB.fallback_font
var buttons: Array=[]
var swing_rect:=Rect2(958,594,286,160)
var donate_button: Button
var donation_message: String=""
var donation_home_style: bool=false
var mobile_layout := false
const MobilePlay = preload("res://game/mobile_play_hud.gd")
var mobile_play: MobilePlay
const MobileMenus = preload("res://game/mobile_menus.gd")
var mobile_menus: MobileMenus
var browser_launcher: JavaScriptObject
var last_mobile_state := ""
var last_window_size := Vector2i.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	yardage_book.attach(self)
	mobile_play = MobilePlay.new(self)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	donate_button=Button.new()
	donate_button.name="Donate"
	donate_button.text="Donate"
	donate_button.position=Vector2(1016,677)
	donate_button.size=Vector2(132,36)
	donate_button.flat=true
	donate_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	donate_button.tooltip_text="Optional one-time support. Opens Stripe checkout in your browser."
	donate_button.add_theme_color_override("font_color",INK)
	donate_button.add_theme_color_override("font_hover_color",INK)
	donate_button.add_theme_color_override("font_focus_color",INK)
	donate_button.add_theme_color_override("font_pressed_color",INK)
	donate_button.add_theme_font_size_override("font_size",15)
	var donate_hover:=StyleBoxFlat.new()
	donate_hover.bg_color=Color("e8e5cf")
	donate_hover.set_corner_radius_all(6)
	donate_button.add_theme_stylebox_override("hover",donate_hover)
	donate_button.add_theme_stylebox_override("pressed",donate_hover)
	var donate_focus:=StyleBoxFlat.new()
	donate_focus.bg_color=Color.TRANSPARENT
	donate_focus.border_color=INK
	donate_focus.set_border_width_all(2)
	donate_focus.set_corner_radius_all(6)
	donate_button.add_theme_stylebox_override("focus",donate_focus)
	donate_button.pressed.connect(func():
		donation_message=Donations.open_checkout(game)
		queue_redraw())
	donate_button.hide()
	add_child(donate_button)
	# Ship the browser's typefaces and UI glyphs instead of depending on the host.
	if game.is_web():
		var math_symbols: FontFile=load("res://game/assets/fonts/NotoSansMath-UI.ttf")
		var basic_symbols: FontFile=load("res://game/assets/fonts/NotoSansSymbols-UI.ttf")
		var web_body: FontFile=load("res://game/assets/fonts/NotoSans-Regular-Latin.ttf")
		var web_bold: FontFile=load("res://game/assets/fonts/NotoSans-Bold-Latin.ttf")
		var title_face: FontFile=load("res://game/assets/fonts/LibreBaskerville.ttf")
		for face in [math_symbols,basic_symbols,web_body,web_bold,title_face]:
			face.allow_system_fallback=false
		web_body.fallbacks=[math_symbols,basic_symbols]
		web_bold.fallbacks=[math_symbols,basic_symbols]
		font=web_body; bold=web_bold
		title_face.fallbacks=[font]
		var web_title:=FontVariation.new()
		web_title.base_font=title_face
		web_title.variation_opentype={"wght":700.0}
		serif=web_title
	else:
		var heading:=SystemFont.new()
		heading.font_names=PackedStringArray(["Avenir Next","Noto Sans"]); heading.font_weight=700
		bold=heading
		var title:=SystemFont.new()
		title.font_names=PackedStringArray(["Georgia","Noto Serif"]); title.font_weight=700
		serif=title
	donate_button.add_theme_font_override("font",bold)
	mobile_menus = MobileMenus.new()
	mobile_menus.hud = self
	mobile_menus.game = game
	mobile_menus.hide()
	add_child(mobile_menus)
	if OS.has_feature("web"):
		browser_launcher = JavaScriptBridge.get_interface("BreakfastLaunch")
	get_window().size_changed.connect(_update_mobile_view.call_deferred)
	_update_mobile_view()

func _update_mobile_view() -> void:
	var window := get_window()
	var physical := window.size
	if physical.x <= 0 or physical.y <= 0: return
	var phone := OS.has_feature("android") or OS.has_feature("ios") or "--mobile-layout" in OS.get_cmdline_user_args()
	if browser_launcher != null:
		phone = bool(browser_launcher.phoneLayout)
	if mobile_layout == phone and last_window_size == physical: return
	if mobile_layout or phone:
		if mobile_layout and phone:
			# Keep the open map or bag available when the player turns the phone.
			game.cancel_swing_input()
			mobile_play.targets.clear()
		else:
			mobile_play.cancel_input()
		mobile_layout = phone
		game.set_mobile_shadows(phone)
		# The phone web canvas uses CSS pixels. Native screens can have several
		# physical pixels per touch coordinate. Keep the short edge hand-sized.
		var density := 1.0 if OS.has_feature("web") else maxf(1.0, minf(physical.x, physical.y) / 420.0)
		window.content_scale_size = Vector2i(Vector2(physical) / density) if phone else Vector2i(1280,800)
		mobile_menus.visible = phone
		if phone: mobile_menus.sync()
		queue_redraw()
	last_window_size = physical

func touch_targets() -> Dictionary:
	if not mobile_layout: return {}
	if mobile_menus.visible: return mobile_menus.visible_targets()
	var result := {}
	for action in mobile_play.targets:
		var r: Rect2 = mobile_play.targets[action]
		result[action] = [r.position.x, r.position.y, r.size.x, r.size.y]
	return result

func _process(_delta: float) -> void:
	# Fixed logical-size windows can resize without changing the viewport rect.
	if get_window().size != last_window_size: _update_mobile_view()
	if mobile_layout:
		mobile_menus.sync()
		var view := "%s/%s" % [game.state, mobile_menus.visible]
		if view != last_mobile_state:
			mobile_play.cancel_input()
			last_mobile_state = view
	var show_donate: bool=not mobile_layout and game!=null and Donations.eligible(game)
	donate_button.visible=show_donate
	if not Donations.eligible(game): donation_message=""
	var on_home: bool=game!=null and game.state=="menu"
	if on_home!=donation_home_style:
		donation_home_style=on_home
		donation_message=""
		donate_button.position=Vector2(326,757) if on_home else Vector2(1016,677)
		donate_button.size=Vector2(111,32) if on_home else Vector2(132,36)
		for color_name in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
			donate_button.add_theme_color_override(color_name,CREAM if on_home else INK)
		var hover_style: StyleBoxFlat=donate_button.get_theme_stylebox("hover")
		hover_style.bg_color=Color("285046") if on_home else Color("e8e5cf")
		var focus_style: StyleBoxFlat=donate_button.get_theme_stylebox("focus")
		focus_style.border_color=CREAM if on_home else INK

func _donation_footer() -> void:
	if not Donations.eligible(game): return
	draw_line(Vector2(133,662),Vector2(1148,662),Color("d4d8c5"),1)
	var message: String=donation_message if donation_message!="" else "Enjoyed your round? Support Breakfast Balls — entirely optional."
	text(Vector2(133,689),message,13,INK)
	text(Vector2(133,711),"Stripe checkout · Test mode · No real money" if Donations.IS_SANDBOX else "One-time support · Secure checkout by Stripe",11,Color("647454"))

func panel(r: Rect2,c: Color,radius: int=14,border: Color=Color.TRANSPARENT) -> void:
	var s:=StyleBoxFlat.new(); s.bg_color=c
	s.set_corner_radius_all(radius)
	if border.a>0: s.set_border_width_all(1); s.border_color=border
	draw_style_box(s,r)

func text(at: Vector2,s: String,size: int=16,c: Color=CREAM,f: Font=null) -> void:
	draw_string(font if f==null else f,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,size,c)

func center(r: Rect2,s: String,size: int=16,c: Color=CREAM,f: Font=null) -> void:
	var ff: Font=font if f==null else f
	var width: float=ff.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	text(Vector2(r.get_center().x-width/2,r.get_center().y+size*0.34),s,size,c,ff)

func button(r: Rect2,s: String,action: String,selected: bool=false,primary: bool=false) -> void:
	var hover: bool=r.has_point(get_global_mouse_position())
	var col: Color=GOLD if primary or selected else Color("285046")
	if hover: col=col.lightened(0.09)
	panel(r,col,9,Color("557366") if not primary else Color.TRANSPARENT)
	center(r,s,16,INK if primary or selected else CREAM,bold)
	buttons.append([r,action])

func _draw() -> void:
	if game==null: return
	buttons.clear()
	if mobile_layout:
		if not mobile_menus.visible: mobile_play.draw_hud()
		return
	if reading_book and not _can_read_book(): reading_book=false
	if reading_book:
		draw_rect(Rect2(Vector2.ZERO,size), Color(0.035,0.10,0.075,0.72))
		draw_set_transform(Vector2(406,18),0,Vector2(2,2))
		yardage_book.paint(self,game,Vector2.ZERO,false,true)
		draw_set_transform(Vector2.ZERO)
		var close_rect := Rect2(531,741,218,44)
		panel(close_rect,GOLD.lightened(0.09) if close_rect.has_point(get_global_mouse_position()) else GOLD,9)
		center(close_rect,"Close book",16,INK,bold)
		return
	if game.state in ["menu","name_entry","leaderboard","calibration"]: _menu()
	else: _game_hud()
	if game.state=="name_entry": _name_entry()
	if game.state=="calibration": _calibration()
	if game.state=="leaderboard": _leaderboard()
	if game.state=="replay": _replay_overlay()
	if game.state=="result": _result()
	if game.state in ["scorecard","finished"]: _scorecard()
	if game.state=="pause": _pause()
	if game.settings_open: _settings()
	if game.help_open: _help()
	if game.parsec_setup_open: _parsec_setup()
	if not game.settings_open and not game.help_open and not game.parsec_setup_open:
		if game.state=="menu": button(Rect2(1060,744,184,38),"Send feedback","feedback")
		elif game.state=="pause": button(Rect2(464,560,352,42),"Send feedback","feedback")
		elif game.online.active and game.state in ["aim","result","finished"]: button(Rect2(1080,95,164,32),"Send feedback","feedback")

func _menu() -> void:
	# A clubhouse scorecard laid over a moving course vista.
	draw_rect(Rect2(0,0,472,800),INK)
	draw_rect(Rect2(472,0,4,800),GOLD)
	text(Vector2(38,43),"THE EARLY BIRD GOLF CLUB",13,GOLD,bold)
	text(Vector2(32,116),"Breakfast",58,CREAM,serif)
	text(Vector2(32,179),"Balls.",72,CREAM,serif)
	draw_line(Vector2(38,204),Vector2(434,204),Color("527160"),1)
	text(Vector2(38,237),"Good swings. Bad puns. Great mornings.",17,CREAM)
	text(Vector2(38,273),"YOUR FOURSOME · SAME DEVICE" if game.is_web() else "YOUR FOURSOME",12,GOLD,bold)
	for i in range(4): button(Rect2(38+i*100,287,91,38),str(i+1)+(" player" if i==0 else " players"),"players:%d"%(i+1),game.player_count==i+1)
	text(Vector2(38,357),"THE GAME",12,GOLD,bold)
	button(Rect2(38,371,126,41),"Stroke Play","mode:0",game.mode==0)
	button(Rect2(173,371,126,41),"Skins","mode:1",game.mode==1)
	button(Rect2(308,371,129,41),"Pin Challenge","mode:2",game.mode==2)
	text(Vector2(38,435),"Closest to pin · One shot. Make it count." if game.mode==2 else "Lowest total wins." if game.mode==0 else "Win the hole. Ties carry the skin.",14,MUTED)
	text(Vector2(38,470),"MAKE A MORNING OF IT",12,GOLD,bold)
	if game.mode==2:
		panel(Rect2(38,484,399,44),Color("285046"),9)
		center(Rect2(38,484,399,44),"3 PAR-3s  ·  HOLES 6 / 12 / 16",16,GOLD,bold)
		text(Vector2(38,554),"1–4 players · Highest total wins · 300 max",13,MUTED)
	else:
		for i in range(3):
			var holes: int=[3,9,18][i]
			button(Rect2(38+i*135,484,126,40),str(holes)+" holes","holes:%d"%holes,game.round_length==holes)
	if game.mode!=2 and game.round_length==9:
		button(Rect2(38,535,194,28),"FRONT 9 · 1–9","nine:0",game.nine_side==0)
		button(Rect2(243,535,194,28),"BACK 9 · 10–18","nine:1",game.nine_side==1)
	elif game.mode!=2 and game.round_length==3:
		button(Rect2(38,533,154,33),"Random 3","trio:0",not game.amen_corner)
		button(Rect2(203,533,234,33),"Amen Corner · 11–13","trio:1",game.amen_corner)
	elif game.mode!=2: text(Vector2(38,554),"The full course · All 18 holes",13,MUTED)
	button(Rect2(38,574,399,60),"LET'S GOLF    →","play",false,true)
	button(Rect2(38,649,126,40),"How to swing","help")
	button(Rect2(174,649,126,40),"Leaderboard","leaderboard")
	button(Rect2(310,649,127,40),"Settings","settings")
	button(Rect2(38,704,399,44),"Short-game practice","practice")
	if game.state=="menu" and Donations.eligible(game):
		text(Vector2(38,778),donation_message if donation_message!="" else "Optional support · Stripe checkout",11,MUTED)
	panel(Rect2(502,25,745,56),Color(0.06,0.19,0.15,0.84),12)
	text(Vector2(522,48),"MAGNOLIA PINES",17,CREAM,bold)
	text(Vector2(522,68),"18 Augusta-inspired holes · 7,565 yards from the tips",12,Color("d4e0bf"))
	center(Rect2(1125,29,103,44),"PAR 72",16,GOLD,bold)
	panel(Rect2(504,111,740,361),Color(0.065,0.19,0.15,0.94),16)
	text(Vector2(526,143),"PICK YOUR ALTER EGO",13,GOLD,bold)
	for i in range(game.player_count):
		button(Rect2(526+i*170,158,160,33),"P%d  %s"%[i+1,Data.GOLFERS[game.roster[i]][0].split(" ")[0]],"slot:%d"%i,game.active_slot==i)
	for i in range(8):
		var x: float=526+(i%4)*175
		var y: float=205+int(i/4)*130
		var r:=Rect2(x,y,162,120)
		var selected: bool=game.roster[game.active_slot]==i
		panel(r,Color("37624f") if selected else Color("21473b"),10,GOLD if selected else Color("436350"))
		_avatar(Vector2(x+81,y+40),Color(Data.GOLFERS[i][2]),1.1,i)
		if selected: text(Vector2(x+120,y+25),"P%d"%(game.active_slot+1),13,GOLD,bold)
		var name: Array=Data.GOLFERS[i][0].split(" ")
		text(Vector2(x+12,y+92),name[0],15,CREAM,bold)
		text(Vector2(x+12,y+111),name[1],15,CREAM,bold)
		buttons.append([r,"golfer:%d"%i])

	_golfer_stats()
	panel(Rect2(504,728,740,61),Color(0.065,0.19,0.15,0.94),12)
	text(Vector2(526,750),"DINER SPECIAL · CLOSEST TO PIN" if game.mode==2 else "FIRST TEE SPECIAL · THE BREAKFAST BALL",12,GOLD,bold)
	text(Vector2(526,773),"3 pins · One shot each · Green: 100 minus feet away · Miss: 0 · No mulligans" if game.mode==2 else "B at the first tee-shot result: retry once, clear the shot + penalty, forgo records.",12,MUTED)

func _golfer_stats() -> void:
	var identity: int=game.roster[game.active_slot]
	var profile: Dictionary=Data.GOLFER_PROFILES[identity]
	panel(Rect2(504,484,740,232),Color(0.065,0.19,0.15,0.96),16)
	text(Vector2(526,512),Data.GOLFERS[identity][0],23,CREAM,serif)
	text(Vector2(526,537),profile.archetype.to_upper(),12,GOLD,bold)
	for i in range(profile.notes.size()): text(Vector2(526,570+i*21),profile.notes[i],13,MUTED)
	text(Vector2(526,629),"STOCK CARRY · LEVEL GROUND",10,MUTED,bold)
	text(Vector2(526,655),"Driver  %d yd"%roundi(Data.golfer_carry(identity,0)),19,CREAM,bold)
	text(Vector2(526,681),"7 Iron  %d yd"%roundi(Data.golfer_carry(identity,6)),19,CREAM,bold)
	draw_line(Vector2(810,505),Vector2(810,691),Color("436350"),1)
	for i in range(Data.STAT_NAMES.size()):
		var y: float=512+i*37
		var rating: int=Data.golfer_rating(identity,i)
		text(Vector2(830,y),Data.STAT_NAMES[i],13,CREAM,bold)
		text(Vector2(925,y),Data.STAT_HINTS[i],10,MUTED)
		text(Vector2(1192,y),"%d/10"%rating,11,GOLD,bold)
		panel(Rect2(830,y+8,392,12),Color("102b24"),3,Color("4b6a56"))
		panel(Rect2(830,y+8,392*float(rating)/10.0,12),GOLD,3)
		for tick in range(1,10): draw_line(Vector2(830+tick*39.2,y+9),Vector2(830+tick*39.2,y+19),Color("173d33"),2)
	text(Vector2(830,701),"Higher is better · Equal totals, different strengths",11,MUTED)

func _settings() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.78))
	panel(Rect2(270,76,740,650),CREAM,18)
	text(Vector2(306,115),"CLUBHOUSE SETTINGS",12,Color("647454"),bold)
	text(Vector2(306,165),"Make it your game.",34,INK,serif)
	text(Vector2(306,205),"SWING INPUT",12,INK,bold)
	button(Rect2(306,219,250,40),"Keyboard","input:0",game.input_style==0)
	button(Rect2(568,219,406,40),"Mouse & Trackpad","input:1",game.input_style==1)
	text(Vector2(306,298),"TEES",12,INK,bold)
	if game.mode==2:
		text(Vector2(306,336),"Pin Challenge always uses championship tees.",16,INK)
	else:
		button(Rect2(306,310,328,40),"Championship","tees:0",game.tees==0)
		button(Rect2(646,310,328,40),"Club tees","tees:1",game.tees==1)
	text(Vector2(306,375),"Club tees shorten holes 3, 5, 7 & 14. Each setup has its own record book.",13,Color("647454"))
	draw_line(Vector2(306,397),Vector2(974,397),Color("d4d0ba"),1)
	text(Vector2(306,430),"SOUND",12,INK,bold)
	button(Rect2(720,407,254,40),"Sound: "+("on" if game.sound_enabled else "off"),"sound",game.sound_enabled)
	text(Vector2(306,483),"PLAY WITH FRIENDS",12,INK,bold)
	if game.is_web():
		text(Vector2(306,520),"Play together, here or online.",19,INK,bold)
		text(Vector2(306,554),"Use the web room lobby to invite friends on their own computers.",13,Color("647454"))
		text(Vector2(306,589),"Club records are shared across players. Swing guidance saves here.",13,Color("647454"))
	else:
		button(Rect2(306,497,328,42),"Parsec remote play","parsec")
		button(Rect2(646,497,328,42),"Guest timing: "+("on" if game.remote_timing_enabled else "off"),"remote",game.remote_timing_enabled)
		text(Vector2(306,566),"Parsec shares your game with guests. Enable timing to calibrate their swings.",13,Color("647454"))
		text(Vector2(306,589),"Choose the player count on the home screen. Player 1 hosts.",13,Color("647454"))
	text(Vector2(306,675),"ESC  Back to clubhouse",12,Color("647454"))
	button(Rect2(714,647,260,44),"DONE","closesettings",false,true)

func _name_entry() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.72))
	panel(Rect2(344,185,592,430),CREAM,18)
	center(Rect2(374,220,532,32),"SIGN THE SCORECARD",12,Color("647454"),bold)
	center(Rect2(374,258,532,54),"Make a name for yourself.",29,INK,serif)
	center(Rect2(374,317,532,26),"PLAYER %d OF %d"%[game.name_entry_index+1,game.player_count],12,Color("647454"),bold)
	var start_x: float=451
	for i in range(5):
		var r:=Rect2(start_x+i*77,367,62,68)
		panel(r,INK,8,GOLD if i==game.name_entry_value.length() else Color("456354"))
		var letter: String=game.name_entry_value.substr(i,1) if i<game.name_entry_value.length() else ""
		center(r,letter,31,CREAM,bold)
	center(Rect2(390,457,500,25),"1–5 letters · Backspace edits · Enter confirms",13,Color("647454"))
	button(Rect2(493,511,294,46),"CONTINUE    ↵","confirmname",false,not game.name_entry_value.is_empty())
	text(Vector2(372,585),"ESC  Return to clubhouse",12,Color("647454"))

func _calibration() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.78))
	panel(Rect2(300,145,680,510),CREAM,18)
	center(Rect2(335,181,610,30),"REMOTE TIMING CHECK",12,Color("647454"),bold)
	center(Rect2(335,222,610,48),"Hand the controls to %s."%game.player_tags[game.calibration_player],30,INK,serif)
	center(Rect2(350,283,580,24),"Click or release SPACE when the needle reaches the center.",14,Color("647454"))
	center(Rect2(350,313,580,22),"Three passes estimate the guest's end-to-end delay.",12,Color("647454"))
	var meter:=Rect2(390,390,500,54)
	panel(meter,Color("d9c98f"),9)
	draw_rect(Rect2(631,390,18,54),Color("7c9951"))
	draw_line(Vector2(640,382),Vector2(640,452),INK,2,true)
	var needle_x: float=640.0+game.calibration_meter()*270.0
	draw_line(Vector2(needle_x,380),Vector2(needle_x,454),INK,4,true)
	center(Rect2(390,470,500,30),"PASS %d OF 3"%[game.calibration_samples.size()+1],13,INK,bold)
	for i in range(3):
		draw_circle(Vector2(610+i*30,526),8,GOLD if i<game.calibration_samples.size() else Color("c7c3ae"))
	center(Rect2(390,557,500,24),"Player 1 hosts and needs no correction.",12,Color("647454"))
	text(Vector2(335,622),"ESC  Disable remote timing and return to clubhouse",12,Color("647454"))

func _parsec_setup() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.80))
	panel(Rect2(300,120,680,560),CREAM,18)
	center(Rect2(335,156,610,30),"PARSEC REMOTE PLAY",12,Color("647454"),bold)
	center(Rect2(335,197,610,48),"Invite the foursome—no green fees.",29,INK,serif)
	var steps: Array=[
		["01", "Open Parsec and enable Hosting on this computer."],
		["02", "Choose Share in Parsec and send the link to your guests."],
		["03", "Accept each guest, then grant keyboard and mouse access."],
		["04", "Enable Guest timing in Settings; choose players on the home screen."]
	]
	for i in range(steps.size()):
		var y: float=286+i*67
		draw_circle(Vector2(365,y-5),20,GOLD)
		center(Rect2(345,y-25,40,40),steps[i][0],12,INK,bold)
		text(Vector2(402,y),steps[i][1],14,Color("65735c"))
	button(Rect2(390,570,238,46),"OPEN PARSEC","openparsec",false,true)
	button(Rect2(652,570,238,46),"BACK TO SETTINGS" if game.settings_open else "BACK TO CLUBHOUSE","closeparsec")
	center(Rect2(350,634,580,20),"Guests share the active player's mouse or Space-bar swing.",12,Color("647454"))

func _record_line(y: float,label: String,key: String,suffix: String) -> void:
	var record: Dictionary=game.shared_records.book(game.record_tees)[key]
	var empty: bool=str(record.name)=="-----"
	text(Vector2(394,y),label,14,Color("647454"),bold)
	text(Vector2(606,y),str(record.name),18,INK,bold)
	var value: String="—" if empty else ("%d%s"%[roundi(float(record.value)),suffix])
	text(Vector2(757,y),value,18,INK,serif)

func _leaderboard() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.72))
	panel(Rect2(325,132,630,536),CREAM,18)
	center(Rect2(355,169,570,30),"THE MAGNOLIA PINES RECORD BOOK",12,Color("647454"),bold)
	center(Rect2(355,199,570,32),"Club legends live here.",28,INK,serif)
	button(Rect2(394,239,240,28),"Championship","recordtees:0",game.record_tees==0)
	button(Rect2(646,239,240,28),"Club tees","recordtees:1",game.record_tees==1)
	draw_line(Vector2(378,273),Vector2(902,273),Color("c9c5ad"),1)
	_record_line(304,"HOLES IN ONE","hole_in_ones"," total")
	_record_line(354,"LONGEST DRIVE","longest_drive"," yd")
	_record_line(404,"BEST FRONT NINE","front_nine","")
	_record_line(454,"BEST BACK NINE","back_nine","")
	_record_line(504,"BEST COURSE TOTAL","course_total","")
	draw_line(Vector2(378,536),Vector2(902,536),Color("c9c5ad"),1)
	center(Rect2(355,542,570,28),game.shared_records.status,12,Color("647454"))
	button(Rect2(493,577,294,44),"BACK TO THE CLUBHOUSE","closeleaderboard",false,true)

func _replay_overlay() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,56),Color(0.015,0.05,0.035,0.92))
	draw_rect(Rect2(0,744,1280,56),Color(0.015,0.05,0.035,0.92))
	panel(Rect2(392,91,496,77),Color(0.04,0.15,0.11,0.94),12,GOLD)
	center(Rect2(408,101,464,22),"BREAKFAST BALLS REPLAY",11,GOLD,bold)
	center(Rect2(408,126,464,29),game.replay_title,18,CREAM,bold)
	var count: int=game.replay_path.size()
	if count>1:
		var at: int=clampi(int((game.replay_time/game.replay_duration)*(count-1)),0,count-1)
		for n in range(1,7):
			var index: int=at-n*maxi(1,count/90)
			if index<0: continue
			var p: Vector3=game.replay_path[index]
			if not game.camera.is_position_behind(p):
				var screen: Vector2=game.camera.unproject_position(p)
				draw_circle(screen,7.0-n*0.65,Color(0.94,0.74,0.25,0.38-float(n)*0.045))
	button(Rect2(1026,748,232,45),"Skip replay    ↵","skip")

var portraits: Dictionary={}

func _avatar(at: Vector2,c: Color,scale_value: float=1.0,identity: int=0) -> void:
	if not portraits.has(identity): portraits[identity]=load("res://game/assets/portraits/golfer-%d.png"%identity)
	if portraits[identity]!=null:
		draw_texture_rect(portraits[identity],Rect2(at-Vector2.ONE*32*scale_value,Vector2.ONE*64*scale_value),false)
		return
	draw_set_transform(at,0,Vector2.ONE*scale_value)
	draw_circle(Vector2.ZERO,29,c.darkened(0.64))
	draw_arc(Vector2.ZERO,29,0,TAU,48,c.lightened(0.3),1.5,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-23,21),Vector2(-16,11),Vector2(16,11),Vector2(23,21),Vector2(17,26),Vector2(-17,26)]),c)
	var skin: Color=[Color("d5a17a"),Color("e5b78e"),Color("bd855f"),Color("cfa77f"),Color("b88160"),Color("e3bd98"),Color("ba8e6e"),Color("d0a380")][identity%8]
	draw_style_box(_portrait_head(skin),Rect2(-12,-17,24,34))
	draw_circle(Vector2(-12,-1),3,skin); draw_circle(Vector2(12,-1),3,skin)
	var hair: Color=Color("4e362b") if identity%3 else Color("a17b49")
	if identity in [0,4,5]:
		draw_arc(Vector2(0,5),10,0,PI,20,hair,6,true)
	if identity in [2,6]:
		draw_arc(Vector2(0,-11),12,PI,TAU,24,hair,8,true)
	else:
		draw_arc(Vector2(0,-11),13,PI,TAU,24,CREAM if identity%2 else c,9,true)
		draw_line(Vector2(-14,-12),Vector2(19 if identity%2 else -20,-12),CREAM if identity%2 else c,4,true)
	if identity in [0,3,7]:
		for x in [-6,6]: draw_style_box(_portrait_head(INK),Rect2(x-5,-4,10,6))
		draw_line(Vector2(-2,-2),Vector2(2,-2),INK,2,true)
	else:
		for x in [-5,5]:
			draw_line(Vector2(x-3,-6),Vector2(x+2,-5),hair,2,true)
			draw_circle(Vector2(x,-2),1.5,INK)
	draw_line(Vector2(0,0),Vector2(2,4),skin.darkened(0.24),1.5,true)
	draw_arc(Vector2(0,5),5,0.2,2.7,12,CREAM,1.5,true)
	draw_colored_polygon(PackedVector2Array([Vector2(-9,13),Vector2(0,19),Vector2(-4,23)]),CREAM)
	draw_colored_polygon(PackedVector2Array([Vector2(9,13),Vector2(0,19),Vector2(4,23)]),CREAM)
	draw_set_transform(Vector2.ZERO)

func _portrait_head(color: Color) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new(); box.bg_color=color
	box.set_corner_radius_all(7)
	return box

func _game_hud() -> void:
	var h: Array=Data.HOLES[game.hole_index]
	panel(Rect2(24,22,1232,77),Color(0.06,0.18,0.14,0.94),14)
	text(Vector2(43,54),"Breakfast Balls.",25,CREAM,serif)
	text(Vector2(44,78),"MAGNOLIA PINES",11,GOLD,bold)
	draw_line(Vector2(273,38),Vector2(273,81),Color("53745c"),1)
	text(Vector2(295,53),"PRACTICE · 1 / 2 / 3" if game.practice_active else "HOLE %02d · %d/%d"%[game.hole_index+1,game.round_position+1,game.round_length],14,GOLD,bold)
	text(Vector2(295,79),["24-foot putt","22-yard chip","55-yard pitch"][game.practice_station] if game.practice_active else h[0],17 if h[0].length()>17 else 19,CREAM,bold)
	text(Vector2(505,53),"CALM" if game.practice_active else "PAR %d"%h[1],17,CREAM,bold)
	text(Vector2(505,77),"NO WIND" if game.practice_active else "%d YARDS"%Data.hole_yards(game.hole_index,game.round_tees),12,MUTED)
	text(Vector2(629,53),"STREAK %d  ·  BEST %d"%[game.drills.streak,game.drills.best_streak] if game.practice_active else "CLOSEST TO PIN" if game.mode==2 else "STROKE PLAY" if game.mode==0 else "SKINS · POT %d"%game.skin_pot,14,GOLD,bold)
	text(Vector2(629,78),"R RETRY · 1/2/3 STATION" if game.practice_active else game.tee_name(game.round_tees).to_upper()+(" · REMOTE" if game.remote_timing_enabled else ""),12,MUTED)
	if game.online.active:
		panel(Rect2(866,40,105,39),Color("284d3f"),8)
		center(Rect2(866,40,105,39),"ONLINE",12,GOLD,bold)
	else: button(Rect2(866,40,105,39),"Retry" if game.practice_active else "Card","retrypractice" if game.practice_active else "card")
	button(Rect2(981,40,105,39),"Return" if game.overview else "Flyover","overview",game.overview)
	button(Rect2(1096,40,62,39),"?","help")
	button(Rect2(1168,40,65,39),"Snd" if game.online.active else "Ⅱ","sound" if game.online.active else "pause")
	if game.players.is_empty(): return
	var p: Dictionary=game.players[game.player_index]
	if game.state=="aim":
		if game.club==13: _green_grid()
		draw_plan(Rect2(338,112,673,448))
	panel(Rect2(24,117,308,91),Color(0.07,0.20,0.15,0.90),12)
	_avatar(Vector2(60,160),Color(Data.GOLFERS[p.golfer][2]),0.78,p.golfer)
	text(Vector2(91,146),"P%d · %s · %s"%[game.player_index+1,p.tag,game.relative_score(game.player_index)],12,GOLD,bold)
	text(Vector2(91,171),Data.GOLFERS[p.golfer][0],19,CREAM,bold)
	text(Vector2(91,192),"SHOT %d  /  %s"%[p.strokes+1 if game.state=="aim" else p.strokes,game.course.lie_at(game.ball_pos)],12,MUTED)
	# Keep the flag and the line to the cup clear under pressure.
	var pressure: String = game.pressure_reason()
	if not pressure.is_empty():
		var badge := Rect2(24,328 if p.breakfast_used or game.mode==2 else 292,308,33)
		panel(badge,INK,9,GOLD)
		center(badge,"%s · COMPOSURE %d/10"%[pressure,Data.golfer_rating(p.golfer,Data.GolferStat.COMPOSURE)],12,GOLD,bold)
	if game.practice_active:
		var station: int = game.practice_station
		panel(Rect2(24,292,308,183),Color("103427ef"),12)
		text(Vector2(40,317),"FINISH WITHIN %d FT FOR BRONZE" % game.drills.radius(station),12,GOLD,bold)
		for i in range(3):
			var x := 36+i*98
			button(Rect2(x,332,92,39),["Putt","Chip","Pitch"][i],"station:%d"%i,station==i)
			center(Rect2(x,374,92,21),game.drills.best(i),13,CREAM,bold)
			center(Rect2(x,396,92,18),game.drills.medal(i),11,GOLD,bold)
		draw_line(Vector2(40,424),Vector2(316,424),Color("537465"))
		var gold: String = "Sink it" if station==0 else "Within %d ft" % game.drills.GOLD[station]
		text(Vector2(40,453),"Silver %d ft   ·   Gold   %s" % [game.drills.SILVER[station],gold],14,CREAM)
	if p.breakfast_used:
		panel(Rect2(24,290,222,29),INK,8)
		center(Rect2(24,290,222,29),"BREAKFAST BALL USED",11,GOLD,bold)
	if game.mode==2:
		panel(Rect2(24,290,308,31),INK,9)
		center(Rect2(24,290,308,31),"ONE SHOT · HIT THE GREEN · 100 PTS MAX",12,GOLD,bold)
	if game.breakfast_flash>0 and game.state=="aim":
		panel(Rect2(370,300,540,94),INK,16,GOLD)
		center(Rect2(385,309,510,38),"FRESH EGG. FRESH START.",25,CREAM,serif)
		center(Rect2(385,353,510,27),"Breakfast Ball served · Your next shot counts",14,GOLD,bold)
	# Wind compass.
	panel(Rect2(24,220,174,61),Color(0.07,0.20,0.15,0.88),12)
	var wind_angle: float=atan2(game.wind.x,-game.wind.y)-game.aim
	var v:=Vector2(sin(wind_angle),-cos(wind_angle))
	_arrow(Vector2(54,250)-v*12,Vector2(54,250)+v*12,GOLD,2)
	text(Vector2(80,247),"%d MPH"%roundi(game.wind.length()),16,CREAM,bold)
	text(Vector2(80,267),"WIND",10,MUTED)
	yardage_book.paint(self,game,_book_corner(),_can_read_book())
	if game.state in ["aim","flight","result"] and not (game.state=="flight" and game.swing_elapsed<=1.65):
		# Small flag label anchors the distance to the world.
		var pin3: Vector3=game.course.pin+Vector3(0,5.0,0)
		if not game.camera.is_position_behind(pin3):
			var screen: Vector2=game.camera.unproject_position(pin3)
			if screen.x>340 and screen.x<1000 and screen.y>140 and screen.y<510:
				panel(Rect2(screen-Vector2(52,32),Vector2(104,30)),INK,7)
				center(Rect2(screen-Vector2(52,32),Vector2(104,30)),game.distance_text(),15,GOLD,bold)
	if game.state=="flight": _ball_tracker()
	panel(Rect2(24,577,914,179),Color(0.06,0.18,0.14,0.96),14)
	text(Vector2(45,605),"THE BAG",11,GOLD,bold)
	text(Vector2(45,639),Data.CLUBS[game.club][0],27,CREAM,serif)
	var range_label: String=game.range_text()
	text(Vector2(45,665),range_label,15,MUTED)
	text(Vector2(45,688),"Surface-adjusted estimate" if game.club==13 else "Low flight · more rollout" if game.style_index()==2 else "Lofted flight · soft landing" if game.style_index()==1 else "Lie-adjusted carry baseline",11,MUTED)
	if game.club>=9 and game.club<=12:
		for i in range(3): button(Rect2(45+i*73,704,68,29),Data.SHOT_STYLES[i].name,"shotstyle:%d"%i,game.style_index()==i)
		text(Vector2(45,748),"X shot type · Q / E club",10,MUTED)
	else:
		button(Rect2(45,706,44,33),"‹","club:-1")
		button(Rect2(98,706,44,33),"›","club:1")
		text(Vector2(157,728),"Q / E",11,MUTED)
	draw_line(Vector2(277,597),Vector2(277,735),Color("41634c"),1)
	text(Vector2(299,605),"TO THE CUP",11,GOLD,bold)
	text(Vector2(299,650),game.distance_text(),35,CREAM,bold)
	var elev: float=(game.course.pin.y-game.ball_pos.y)*3.28084
	text(Vector2(300,676),"%s %.0f ft  ·  %s"%["↑" if elev>=0 else "↓",absf(elev),game.course.lie_at(game.ball_pos).capitalize()],13,MUTED)
	button(Rect2(299,704,197,34),["Topspin","Neutral spin","Backspin"][game.spin+1],"spin")
	text(Vector2(527,605),"CLUB   ·   Q / E                AIM   ·   ← →",11,GOLD,bold)
	for i in range(14):
		var r:=Rect2(527+(i%7)*54,620+int(i/7)*42,47,34)
		panel(r,GOLD if game.club==i else Color("284d3f"),6)
		center(r,Data.CLUBS[i][1],13,INK if game.club==i else CREAM,bold)
		buttons.append([r,"selectclub:%d"%i])
	if game.state=="aim" and game.can_control_turn():
		power_ruler(POWER_BAR)
		button(Rect2(831,709,68,32),"Free","free",game.planned_power==0.0)
	else:
		text(Vector2(527,728),game.last_shot,12,MUTED)
	_swing_pad()
	text(Vector2(26,783),"ONLINE · H Help · M Book · V Flyover · Leave room above the game" if game.online.active else "H  Help     M  Book     V  Flyover     R  Retry     ESC  Pause" if game.practice_active else "H  Help     M  Book     V  Flyover     TAB  Scorecard     ESC  Pause",12,Color("e9ebd6"))
	text(Vector2(639,783),"Waiting for "+p.tag if game.online.active and not game.can_control_turn() else "R retry · 1 putt / 2 chip / 3 pitch" if game.practice_active else "Hold Space · Release on center" if game.input_style==0 else "Click gold pad · Pull down · Return & release",12,Color("e9ebd6"))
	if game.state=="flight" and game.swing_elapsed>1.65:
		panel(Rect2(423,116,418,72),INK,12)
		center(Rect2(423,120,418,29),game.last_shot,16,GOLD,bold)
		center(Rect2(423,151,418,27),"%s  ·  %s"%[game.shot_distance_text(game.shot_distance),"IN FLIGHT" if game.in_air else "ROLLING"],14,CREAM)

func _swing_pad() -> void:
	panel(Rect2(958,577,298,179),GOLD,14)
	if game.online.active and not game.can_control_turn():
		center(Rect2(970,595,274,35),"SYNCING ROOM…" if game.online.pending else "WATCHING THE FAIRWAY",12,INK,bold)
		center(Rect2(970,640,274,36),game.players[game.player_index].tag+"'S TURN",18,INK,bold)
		center(Rect2(970,690,274,42),"Your controls unlock on your turn.",11,INK)
		return
	text(Vector2(976,602),"CONTACT SPEED  %.2f×"%game.contact_speed(),11,INK,bold)
	if game.state=="flight" and not game.online.active:
		center(Rect2(966,615,280,52),game.shot_shape,21,INK,bold)
		button(Rect2(977,682,258,47),"Normal speed   F" if game.fast_flight else "Fast forward   4×   F","speed")
		return
	if game.state!="aim":
		center(Rect2(966,623,280,80),game.shot_shape,18,INK,bold); return
	var power: float=game.swing_power()
	if game.dragging or game.keyboard_charge:
		text(Vector2(976,635),"%d%%"%roundi(power*100),28,Color("9b3329") if power>1 else INK,bold)
		panel(Rect2(1080,620,151,10),Color("c5a45c"),4)
		panel(Rect2(1080,620,151*minf(power,1),10),Color("9b3329") if power>1 else INK,4)
		text(Vector2(976,660),game.power_distance_text(power),16,INK,bold)
		text(Vector2(976,682),"OVERSWING · CONTACT LOSS" if power>1 else "ON TARGET · RELEASE ON CENTER" if game.power_ready() else "PATH %+.0f%%"%(game.path_offset*100),10,Color("9b3329") if power>1 else INK,bold)
		draw_line(Vector2(1003,710),Vector2(1217,710),INK,2,true)
		# The visible sweet spot uses the same forgiveness as shot resolution.
		var sweet_half: float=106.0*game.meter_half_width()
		draw_rect(Rect2(1110-sweet_half,703,sweet_half*2,14),Color("7c9951"))
		var needle: float=1110+game.face_meter()*106
		draw_line(Vector2(needle,699),Vector2(needle,721),INK,3,true)
		text(Vector2(992,743),"RELEASE IN GREEN FOR A PURE STRIKE" if game.power_ready() else "RELEASE WITH THE NEEDLE CENTERED",10,INK,bold)
	else:
		if game.input_style==0:
			text(Vector2(976,634),"01  Hold SPACE for power",14,INK,bold)
			text(Vector2(976,660),"02  Release on center",14,INK,bold)
			text(Vector2(976,687),"A / D adjusts swing path",12,INK)
			text(Vector2(976,709),"↑ ↓  Set power   ·   C  Free swing",12,INK)
		else:
			text(Vector2(976,628),"01  Click & hold here",13,INK,bold)
			text(Vector2(976,651),"02  Pull down for power",13,INK,bold)
			text(Vector2(976,674),"03  Return & release on center",12,INK,bold)
			text(Vector2(976,698),"Sideways pull sets swing path",11,INK)
			text(Vector2(976,716),"Trackpad: keep the click held",11,INK)
		text(Vector2(976,742),"Power pauses at %d%% · Time your release"%roundi(game.planned_power*100) if game.planned_power>0 else "Past 100% = overswing penalty",11,INK)

func _arrow(a: Vector2,b: Vector2,c: Color,width: float=1.0) -> void:
	draw_line(a,b,c,width,true)
	var dir: Vector2=(b-a).normalized()
	draw_line(b,b-dir.rotated(0.55)*7,c,width,true)
	draw_line(b,b-dir.rotated(-0.55)*7,c,width,true)

func _map_point(p: Vector3,r: Rect2) -> Vector2:
	return yardage_book.project(p,r)

func _ball_tracker() -> void:
	if game.impact_pending:
		return
	var raw: Vector2=game.camera.unproject_position(game.ball.global_position)
	if game.camera.is_position_behind(game.ball.global_position): raw=Vector2(640,130)
	var p:=Vector2(clampf(raw.x,355,1005),clampf(raw.y,135,505))
	var offscreen: bool=p.distance_to(raw)>5
	draw_circle(p,15,Color(0.05,0.14,0.17,0.55))
	draw_arc(p,15,0,TAU,48,CREAM,2.5,true)
	draw_arc(p,20,0,TAU,48,GOLD,1.5,true)
	if offscreen: _arrow(p,p+(raw-p).normalized()*32,GOLD,2)
	else: draw_circle(p,3,CREAM)
	var height: float=maxf(0,game.ball_pos.y-game.course.height_at(game.ball_pos.x,game.ball_pos.z))
	var label_pos:=Vector2(clampf(p.x-110,340,790),p.y+29 if p.y<440 else p.y-66)
	panel(Rect2(label_pos,Vector2(220,38)),INK,8)
	center(Rect2(label_pos,Vector2(220,38)),"%s · %d FT · %.1f s"%["AIR" if game.in_air else "ROLL",roundi(height*3.28084),game.shot_time],14,GOLD,bold)

# One ruler for both the compact touch dock and the desktop bag. The little
# white pin marks the nominal cup distance, not an automatic shot solution.
func set_power_at(rect: Rect2, x: float) -> void:
	game.plan_power(clampf((x-rect.position.x-12.0)/(rect.size.x-24.0),0.04,1.0))

func power_ruler(rect: Rect2) -> void:
	var power: float = game.preview_power()
	var free: bool = game.planned_power == 0.0
	var charging: bool = game.dragging or game.keyboard_charge
	var danger: bool = game.preview.get("lie","") in ["OUT OF BOUNDS","WATER"]
	var accent := Color("ffad8a") if danger else GOLD
	var label := "Set power" if free else "%d%%" % roundi(power*100)
	if charging and free: label = "Full shot"
	if game.power_ready(): label = "On target"
	var terrain: String = game.preview.get("lie","").capitalize()
	var reading: String = "%s · %s" % [game.preview_distance_text(),terrain]
	if rect.size.x < 240 and terrain.length() > 8: reading = game.preview_distance_text()
	var x := rect.position.x+12.0
	var y := rect.position.y+16.0
	var width := rect.size.x-24.0
	text(Vector2(x,y),label,12,GOLD,bold)
	draw_string(font,Vector2(x+68,y),reading,HORIZONTAL_ALIGNMENT_RIGHT,width-68,12,accent if danger else CREAM)
	var rail := Rect2(x,y+11,width,5)
	panel(rail,Color("537465"),2)
	var level: float = minf(game.swing_power(),1.0) if charging else power
	panel(Rect2(rail.position,Vector2(width*level,5)),MUTED if free and not charging else accent,2)
	var fraction: float = game.distance_to_pin()/(game.club_range()*(1.0 if game.club==13 else game.lie_factor()))
	if fraction <= 1.0:
		var pin := Vector2(x+fraction*width,rail.position.y)
		draw_line(pin-Vector2(0,4),pin+Vector2(0,10),Color.WHITE,2)
	var dot := Vector2(x+width*power,rail.get_center().y)
	draw_circle(dot,7,INK,true,-1,true)
	draw_circle(dot,5,CREAM if free else accent,true,-1,true)

func draw_plan(area: Rect2) -> void:
	if game.preview.is_empty() or not game.can_control_turn(): return
	var camera: Camera3D = game.camera
	if game.practice_active:
		var station: int = game.practice_station
		# Concentric goals follow the actual contours and medal distances.
		for radius in [game.drills.radius(station),game.drills.SILVER[station],game.drills.GOLD[station]]:
			if radius <= 0: continue
			var ring := PackedVector2Array()
			for i in range(49):
				var direction := Vector2.from_angle(i*TAU/48.0)
				var pin: Vector3 = game.course.pin
				var offset: Vector2 = direction*radius*game.YARD/3.0
				var p: Vector3 = game.course.ground_point(pin.x+offset.x,pin.z+offset.y,0.07)
				if camera.is_position_behind(p): break
				var screen := camera.unproject_position(p)
				if not area.has_point(screen): break
				ring.append(screen)
			if ring.size()==49:
				draw_polyline(ring, Color(GOLD,0.85) if radius==game.drills.radius(station) else Color(CREAM,0.5),1.8,true)
	# For a free swing the ring and yardage book show stock distance. Keep
	# the fairway clear until a shot is planned, except when reading a green.
	if game.planned_power==0.0 and game.club!=13 and not game.overview: return
	var previous := Vector2(-100,-100)
	var dots := PackedVector2Array()
	var points: PackedVector3Array = game.preview.points
	for i in range(1,points.size()):
		var p := points[i]
		if game.club==13: p.y-=game.BALL_GROUND_CLEARANCE-0.07
		if camera.is_position_behind(p): continue
		var screen := camera.unproject_position(p)
		if not area.has_point(screen): continue
		if previous.distance_squared_to(screen)<36: continue
		dots.append(screen)
		previous=screen
	for point in dots:
		draw_circle(point,2.7,Color(INK,0.65),true,-1,true)
		draw_circle(point,1.7,CREAM,true,-1,true)
	if camera.is_position_behind(game.preview.target): return
	var end := camera.unproject_position(game.preview.target)
	if not area.grow(-8).has_point(end): return
	var tint := Color("ff9672") if game.preview.lie in ["WATER","OUT OF BOUNDS"] else GOLD
	draw_arc(end,7,0,TAU,24,INK,4,true)
	draw_arc(end,7,0,TAU,24,tint,2,true)

func practice_banner() -> String:
	var medal: String = game.drills.last_medal
	var prefix := "NEW BEST  ·  " if game.drills.improved else ""
	if medal.is_empty(): return prefix+"OUTSIDE TARGET"
	return prefix+"%s  ·  STREAK %d" % [medal, game.drills.streak]

func _green_grid(play_area := Rect2(340,110,670,460), show_caption := true) -> void:
	for x in range(-5,6):
		for z in range(-5,6):
			var p: Vector3=game.course.pin+Vector3(x*2,0,z*2)
			p.y=game.course.height_at(p.x,p.z)+0.24
			var q: Vector3=p+Vector3(1.6,0,0); q.y=game.course.height_at(q.x,q.z)+0.24
			if not game.camera.is_position_behind(p) and not game.camera.is_position_behind(q):
				var a: Vector2=game.camera.unproject_position(p); var b: Vector2=game.camera.unproject_position(q)
				if play_area.has_point(a) and play_area.has_point(b): draw_line(a,b,Color(0.9,1,0.75,0.24),1,true)
	var p: Vector3=game.ball_pos
	var slope:=Vector3(game.course.height_at(p.x-0.5,p.z)-game.course.height_at(p.x+0.5,p.z),0,game.course.height_at(p.x,p.z-0.5)-game.course.height_at(p.x,p.z+0.5))
	var downhill: Vector3=p+slope.normalized()*3.0
	downhill.y=game.course.height_at(downhill.x,downhill.z)+0.24
	if not game.camera.is_position_behind(p) and not game.camera.is_position_behind(downhill):
		var a: Vector2=game.camera.unproject_position(p)
		var b: Vector2=game.camera.unproject_position(downhill)
		if not show_caption and (not play_area.has_point(a) or not play_area.has_point(b)): return
		var d: Vector2=(b-a).normalized()
		draw_line(a,b,GOLD,2,true)
		draw_line(b,b-d.rotated(0.5)*10,GOLD,2,true)
		draw_line(b,b-d.rotated(-0.5)*10,GOLD,2,true)
	if show_caption: text(Vector2(375,541),"Break shown in dots  ·  Arrow points downhill",14,CREAM,bold)

func _result() -> void:
	buttons.clear()
	panel(Rect2(350,275,580,273),INK,18,GOLD)
	center(Rect2(368,291,544,27),practice_banner() if game.practice_active else game.last_shot,12,GOLD,bold)
	center(Rect2(363,326,554,43),game.result_title,22,CREAM,bold)
	center(Rect2(365,375,550,30),game.result_detail,13,MUTED)
	center(Rect2(365,411,550,26),game.shot_feedback(),14,CREAM,bold)
	if game.record_notice!="": center(Rect2(365,447,550,22),game.record_notice,11,GOLD,bold)
	elif game.practice_active:
		for i in range(3): button(Rect2(408+i*158,443,148,29),["1 Putt","2 Chip","3 Pitch"][i],"station:%d"%i,game.practice_station==i)
	if game.online.active and not game.can_control_turn():
		center(Rect2(374,487,532,43),"Saving shot…" if game.online.pending else "Waiting for "+game.players[game.player_index].tag+" to continue",15,GOLD,bold)
	elif game.can_take_breakfast_ball():
		button(Rect2(374,487,233,43),"PLAY IT    ↵","continue",false,true)
		button(Rect2(619,487,287,43),"BREAKFAST BALL    B","breakfast")
	else: button(Rect2(493,487,294,43),"RETRY SHOT    ↵" if game.practice_active else "CONTINUE    ↵","continue",false,true)

func _score_mark(at: Vector2,relative_to_par: int) -> void:
	if relative_to_par==0: return
	if relative_to_par<0:
		draw_circle(at,14,Color("e9c974"))
		draw_arc(at,14,0,TAU,48,INK,1.3,true)
		if relative_to_par<=-2: draw_arc(at,17,0,TAU,48,INK,1.3,true)
	else:
		draw_rect(Rect2(at-Vector2(13,13),Vector2(26,26)),INK,false,1.3)
		if relative_to_par>=2: draw_rect(Rect2(at-Vector2(16,16),Vector2(32,32)),INK,false,1.3)

func _scorecard() -> void:
	if game.mode==2:
		_challenge_scorecard()
		return
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.64))
	panel(Rect2(95,100,1090,628 if game.state=="finished" else 565),CREAM,18)
	text(Vector2(130,148),"THE CLUBHOUSE" if game.state=="finished" else "THE SCORECARD",12,Color("647454"),bold)
	text(Vector2(130,194),"Breakfast Balls.",38,INK,serif)
	text(Vector2(755,183),game.tee_name(game.round_tees).to_upper()+" / "+("STROKE" if game.mode==0 else "SKINS"),13,INK,bold)
	var cell: float=43.0
	var startx: float=329.0
	panel(Rect2(122,219,1038,37),INK,5)
	text(Vector2(139,243),"GOLFER",12,CREAM,bold)
	for i in range(game.round_holes.size()): center(Rect2(startx+i*cell,219,cell,37),str(game.round_holes[i]+1),12,CREAM)
	center(Rect2(1103,219,57,37),"TOT",12,GOLD,bold)
	var total_yards: int=0
	var total_par: int=0
	for row in range(3):
		var row_y: float=259+row*28
		text(Vector2(139,row_y+18),["YARDS","PAR","HANDICAP"][row],12,Color("6d795f"),bold)
		for i in range(game.round_holes.size()):
			var hole: int=game.round_holes[i]
			var value: int=Data.hole_yards(hole,game.round_tees) if row==0 else Data.HOLES[hole][1] if row==1 else Data.HOLE_HANDICAPS[hole]
			center(Rect2(startx+i*cell,row_y,cell,26),str(value),12,Color("6d795f"))
			if row==0: total_yards+=value
			elif row==1: total_par+=value
		center(Rect2(1103,row_y,57,26),str(total_yards) if row==0 else str(total_par) if row==1 else "—",12,Color("6d795f"),bold)
	draw_line(Vector2(133,344),Vector2(1148,344),Color("d4d0ba"),1)
	for pi in range(game.players.size()):
		var y: float=349+pi*43
		if pi%2==0: panel(Rect2(122,y-1,1038,40),Color("e8e5cf"),4)
		text(Vector2(139,y+25),"%s · %s%s"%[game.players[pi].tag,Data.GOLFERS[game.players[pi].golfer][0].split(" ")[0]," *" if game.players[pi].breakfast_used else ""],14,INK,bold)
		for i in range(game.round_holes.size()):
			var value: String="—"
			var c: Color=Color("a3ab94")
			if i<game.players[pi].scores.size():
				var score: int=game.players[pi].scores[i]
				value=str(score); c=INK
				_score_mark(Vector2(startx+i*cell+cell/2,y+19),score-Data.HOLES[game.round_holes[i]][1])
			center(Rect2(startx+i*cell,y,cell,37),value,13,c,bold)
		center(Rect2(1103,y,57,37),str(game.total_score(pi)),16,INK,bold)
		if game.mode==1: text(Vector2(145,y+38),"%d skins"%game.players[pi].skins,9,Color("647454"))
	text(Vector2(133,534),"Circle: birdie · Double circle: eagle or better · Square: bogey · Double square: double bogey or worse",11,Color("647454"))
	var msg: String=game.winners_text() if game.state=="finished" else game.hole_message if game.hole_done else "Round in progress · Lowest total wins." if game.mode==0 else "Unique low score wins the pot. Ties carry forward."
	text(Vector2(133,558),msg,16,INK,bold)
	if game.players.any(func(p): return p.breakfast_used): text(Vector2(133,625),"* Breakfast Ball used · Round excluded from club records",12,Color("647454"))
	if game.state=="finished":
		text(Vector2(133,586),"Same time next Sunday?",14,Color("647454"))
		if game.online.active: center(Rect2(775,593,373,44),"Leave the room above to play again.",13,INK)
		else: button(Rect2(844,593,304,44),"BACK TO THE CLUBHOUSE","menu",false,true)
		_donation_footer()
	elif game.online.active and not game.can_control_turn():
		center(Rect2(720,593,428,44),"Waiting for "+game.players[game.player_index].tag,14,INK,bold)
	else:
		button(Rect2(844,593,304,44),"FINAL RESULTS  →" if game.hole_done and game.round_position+1>=game.round_length else "NEXT TEE  →" if game.hole_done else "BACK TO PLAY","next",false,true)

func _challenge_scorecard() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.64))
	panel(Rect2(95,106,1090,622 if game.state=="finished" else 559),CREAM,18)
	text(Vector2(130,149),"DINER SPECIAL · FINAL RESULTS" if game.state=="finished" else "DINER SPECIAL · THE SCORECARD",12,Color("647454"),bold)
	text(Vector2(130,195),"Closest to pin.",38,INK,serif)
	text(Vector2(130,225),"100 points minus feet from the cup (rounded up) · Missed green: 0",14,Color("647454"))
	panel(Rect2(122,243,1038,38),INK,5)
	text(Vector2(139,268),"GOLFER",12,CREAM,bold)
	for i in range(3): center(Rect2(477+i*170,243,160,38),"HOLE %d"%(game.round_holes[i]+1),13,CREAM,bold)
	center(Rect2(1003,243,145,38),"TOTAL / 300",12,GOLD,bold)
	text(Vector2(139,299),"YARDS",12,Color("6d795f"),bold)
	text(Vector2(139,323),"HANDICAP",12,Color("6d795f"),bold)
	for i in range(3):
		var hole: int=game.round_holes[i]
		center(Rect2(477+i*170,281,160,24),str(Data.hole_yards(hole,game.round_tees)),12,Color("6d795f"))
		center(Rect2(477+i*170,305,160,24),str(Data.HOLE_HANDICAPS[hole]),12,Color("6d795f"))
	for pi in range(game.players.size()):
		var p: Dictionary=game.players[pi]
		var y: float=336+pi*47
		if pi%2==0: panel(Rect2(122,y,1038,44),Color("e8e5cf"),4)
		text(Vector2(139,y+27),"%s · %s"%[p.tag,Data.GOLFERS[p.golfer][0]],14,INK,bold)
		for i in range(3):
			var label: String="—"
			if i<p.challenge_results.size():
				var shot: Dictionary=p.challenge_results[i]
				label="ACE · 100 pts" if shot.holed else "%.1f ft · %d pts"%[shot.feet,shot.points] if shot.valid else "MISS · 0 pts"
			center(Rect2(477+i*170,y,160,44),label,13,INK)
		center(Rect2(1003,y,145,44),str(game.total_score(pi)),19,INK,bold)
	var message: String=game.winners_text() if game.state=="finished" else game.hole_message if game.hole_done else "One shot per golfer. Highest three-hole total wins."
	text(Vector2(133,553),message,16,INK,bold)
	if game.state=="finished":
		if game.online.active: center(Rect2(720,593,428,44),"Leave the room above to play again.",13,INK)
		else:
			button(Rect2(133,593,284,44),"ANOTHER SERVING","retrychallenge",false,true)
			button(Rect2(844,593,304,44),"BACK TO THE CLUBHOUSE","menu")
		_donation_footer()
	elif game.online.active and not game.can_control_turn():
		center(Rect2(720,593,428,44),"Waiting for "+game.players[game.player_index].tag,14,INK,bold)
	else:
		button(Rect2(844,593,304,44),"FINAL RESULTS  →" if game.hole_done and game.round_position==2 else "NEXT PIN  →" if game.hole_done else "BACK TO PLAY","next",false,true)

func _pause() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.65))
	panel(Rect2(425,245,430,304),INK,18,GOLD)
	center(Rect2(450,275,380,47),"Coffee break.",36,CREAM,serif)
	if game.focus_paused: center(Rect2(444,316,392,25),"Paused when you left the game.",13,MUTED)
	button(Rect2(464,349,352,46),"BACK TO THE FAIRWAY","resume",false,true)
	button(Rect2(464,410,352,42),"How to swing","help")
	button(Rect2(464,466,352,42),"End round & return to menu","menu")

func _help() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.8))
	panel(Rect2(228,70,824,665),CREAM,18)
	text(Vector2(269,120),"THE BREAKFAST BALLS FIELD GUIDE",12,Color("6a775b"),bold)
	text(Vector2(269,171),"A little touch goes a long way.",32,INK,serif)
	button(Rect2(269,192,250,34),"Keyboard","input:0",game.input_style==0)
	button(Rect2(533,192,330,34),"Mouse & Trackpad","input:1",game.input_style==1)
	var rows: Array=[
		["LINE IT UP", "Drag or press ← / → to aim. M opens the yardage book. V opens flyover."],
		["CHOOSE YOUR SHOT", "Q / E selects clubs. Wedges: X cycles Full / Pitch / Chip."],
		["BUILD POWER", "Hold SPACE. Power keeps building; past 100% loses contact." if game.input_style==0 else "Click near the TOP of the gold pad. Hold the click and pull down."],
		["TIME CONTACT", "Release SPACE with the face needle centered. A / D adjusts path." if game.input_style==0 else "Return toward your start; release the click with the needle centered."],
		["FIND YOUR TOUCH", "Pitch flies higher and stops sooner. Chip flies low and runs out."],
		["PLAN YOUR SHOT", "Click the map or power bar. During the pause, release in green for pure contact. C clears."],
		["READ THE DOTS", "Dots estimate clean carry or putt break. Allow for trees, bounce and roll."],
		["PRACTICE & PLAY", "R retries a drill. 1 / 2 / 3 switches stations. F speeds up local shots."]
	]
	for i in range(rows.size()):
		var y: float=252+i*49
		text(Vector2(269,y),rows[i][0],12,INK,bold)
		text(Vector2(269,y+20),rows[i][1],14,Color("65735c"))
	text(Vector2(269,653),"Pressure: birdie+ putts, carryover skins & final pin. Composure steadies timing.",12,Color("65735c"))
	button(Rect2(715,674,295,40),"GOT IT. LET'S GOLF.","closehelp",false,true)

func _book_corner() -> Vector2:
	return Vector2(1022,134 if game.online.active else 117)

func _can_read_book() -> bool:
	return (game.state == "aim" and not game.players.is_empty() and not game.help_open
		and not game.settings_open and not game.parsec_setup_open)

func _input(event: InputEvent) -> void:
	if game.player_feedback!=null and game.player_feedback.visible: return
	if mobile_layout:
		if not mobile_menus.visible and mobile_play.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	var click: bool = event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
	var key_press: bool = event is InputEventKey and event.pressed and not event.echo
	if reading_book and _can_read_book():
		if click and yardage_book.plan_at(game,event.position,ENLARGED_BOOK):
			queue_redraw()
		elif click or (key_press and event.keycode in [KEY_M,KEY_ESCAPE,KEY_ENTER]):
			reading_book=false
			queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if setting_power and event is InputEventMouse:
		if event is InputEventMouseMotion:
			set_power_at(POWER_BAR,event.position.x)
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			setting_power=false
		get_viewport().set_input_as_handled()
		return
	if click and game.can_plan() and POWER_BAR.has_point(event.position):
		setting_power=true
		set_power_at(POWER_BAR,event.position.x)
		get_viewport().set_input_as_handled()
		return
	var wants_book: bool = (key_press and event.keycode == KEY_M) or (click and Rect2(_book_corner(), yardage_book.CARD_SIZE).has_point(event.position))
	if wants_book and _can_read_book():
		game.cancel_swing_input()
		reading_book=true
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if click:
		for i in range(buttons.size()-1,-1,-1):
			if buttons[i][0].has_point(event.position):
				_action(buttons[i][1]); get_viewport().set_input_as_handled(); return

func _action(action: String) -> void:
	var parts: PackedStringArray=action.split(":")
	var value: int=int(parts[1]) if parts.size()>1 else 0
	if game.online.active:
		var local_actions: Array=["help","closehelp","sound","input","overview","feedback"]
		var turn_actions: Array=["shotstyle","club","selectclub","spin","continue","breakfast","next","free"]
		if not parts[0] in local_actions:
			if not parts[0] in turn_actions or not game.can_control_turn(): return
	match parts[0]:
		"feedback": game.player_feedback.open_form()
		"settings":
			if game.state=="menu": game.settings_open=true
		"closesettings": game.settings_open=false
		"input": game.set_input_style(value)
		"tees": game.tees=clampi(value,0,1)
		"recordtees": game.record_tees=clampi(value,0,1)
		"shotstyle": game.set_shot_style(value)
		"practice": game.start_practice()
		"station": game.set_practice_station(value)
		"retrypractice": game.retry_practice()
		"players": game.player_count=value; game.active_slot=mini(game.active_slot,value-1); game.mode=0 if value==1 and game.mode==1 else game.mode
		"mode": game.mode=value; game.player_count=maxi(2,game.player_count) if value==1 else game.player_count
		"holes": game.round_length=value
		"nine": game.nine_side=value
		"trio": game.amen_corner=value==1
		"slot": game.active_slot=value
		"golfer": game.roster[game.active_slot]=value
		"play": game.begin_name_entry()
		"confirmname": game._accept_name_entry()
		"leaderboard": game.record_tees=game.tees; game.state="leaderboard"; game.shared_records.refresh()
		"closeleaderboard": game.state="menu"
		"help": game.help_open=true; game.cancel_swing_input()
		"closehelp": game.help_open=false
		"sound": game.toggle_sound()
		"remote":
			if not game.is_web(): game.remote_timing_enabled=not game.remote_timing_enabled
		"parsec":
			if not game.is_web(): game.parsec_setup_open=true
		"openparsec": game.open_parsec()
		"closeparsec": game.parsec_setup_open=false
		"club": game.change_club(value)
		"selectclub":
			game.select_club(value)
		"spin": game.change_spin()
		"free": game.plan_power(0.0)
		"speed": game.toggle_speed()
		"skip": game.end_replay()
		"overview":
			if game.state=="aim": game.overview=not game.overview
		"continue": game.advance_turn()
		"breakfast": game.take_breakfast_ball()
		"retrychallenge":
			if game.state=="finished" and game.mode==2: game.start_round()
		"card":
			if game.state=="aim" and not game.practice_active:
				game.cancel_swing_input(); game.score_return="aim"; game.state="scorecard"
		"next": game.next_hole()
		"pause":
			game.pause_play()
		"resume": game.resume_play()
		"menu": game.return_to_menu()
	queue_redraw()
