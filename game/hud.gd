extends Control

const Data=preload("res://game/data.gd")
const GolferPortrait = preload("res://game/golfer_portrait.gd")
const Donations=preload("res://game/donations.gd")
const INK=Color("06392e")
const CREAM=Color("fff9e5")
const GOLD=Color("ffce2c")
const MUTED=Color("c0ded0")
const VIEWS=["Golfer","Flyover","Green"]
var yardage_book = preload("res://game/yardage_book.gd").new()
var reading_book := false
var setting_power := false
const POWER_BAR := Rect2(527,703,293,44)
const ENLARGED_BOOK := Rect2(406,18,468,712)
var game: Node
var font: Font=ThemeDB.fallback_font
var bold: Font=ThemeDB.fallback_font
var serif: Font=ThemeDB.fallback_font
var display_font: Font = preload("res://game/assets/fonts/Lobster-Regular.ttf")
var mascot: Texture2D = preload("res://game/assets/mascot.webp")
var vista: Texture2D = preload("res://game/assets/landscape/clubhouse.webp")
const Clubhouse = preload("res://game/clubhouse.gd")
var clubhouse: Clubhouse
var menu_focus := ""
var home_press := ""
const TourUI = preload("res://game/personal_tour_ui.gd")
var tour_ui: TourUI
const CoursePicker = preload("res://game/course_picker.gd")
var course_picker: CoursePicker
var buttons: Array=[]
# An egg-and-thyme sandwich: Bready, Ernie, Justin, Ernie, Bready.
const BENGAL_CODE := [5,0,6,0,5]
var golfer_picks: Array[int]=[]
var just_unlocked := false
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
var online_link_visible := false
var last_mobile_state := ""
var last_window_size := Vector2i.ZERO

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	yardage_book.attach(self)
	course_picker = CoursePicker.new(self)
	clubhouse = Clubhouse.new(self)
	tour_ui = TourUI.new(self)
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
	donate_button.pressed.connect(_action.bind("donate"))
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

func home_visible() -> bool:
	return (game.state == "menu" and clubhouse.page == "home" and course_picker.preview < 0
		and not game.help_open and not game.settings_open and not game.parsec_setup_open)

func touch_targets() -> Dictionary:
	if game.player_feedback != null and game.player_feedback.visible: return {}
	if mobile_layout and not home_visible():
		if mobile_menus.visible: return mobile_menus.visible_targets()
		var play_targets := {}
		for action in mobile_play.targets:
			var r: Rect2 = mobile_play.targets[action]
			play_targets[action] = [r.position.x, r.position.y, r.size.x, r.size.y]
		return play_targets
	var targets := {}
	for button_data in buttons:
		var action: String = button_data[1]
		if game.state in ["menu","name_entry","leaderboard"] or action.begins_with("tour") or (game.tour.active and action in ["menu", "pause", "skip"]):
			var box: Rect2 = button_data[0]
			targets[action] = [box.position.x, box.position.y, box.size.x, box.size.y]
	if donate_button.visible:
		var box := donate_button.get_rect()
		targets["donate"] = [box.position.x, box.position.y, box.size.x, box.size.y]
	return targets

func _process(_delta: float) -> void:
	if browser_launcher != null:
		var can_open_room: bool = home_visible() and not game.online.active and not game.player_feedback.visible
		if online_link_visible != can_open_room:
			online_link_visible = can_open_room
			browser_launcher.setClubhouse(can_open_room)
	if course_picker.preview >= 0 and (game.state != "menu" or game.online.active):
		course_picker.close()
	# Fixed logical-size windows can resize without changing the viewport rect.
	if get_window().size != last_window_size: _update_mobile_view()
	if mobile_layout:
		mobile_menus.sync()
		var view := "%s/%s" % [game.state, mobile_menus.visible]
		if view != last_mobile_state:
			mobile_play.cancel_input()
			last_mobile_state = view
	var show_donate: bool = not mobile_layout and (game.state != "menu" or home_visible()) and Donations.eligible(game)
	donate_button.visible=show_donate
	if not Donations.eligible(game) or (game.state == "menu" and not home_visible()): donation_message=""
	var on_home: bool=game!=null and game.state=="menu"
	if on_home!=donation_home_style:
		donation_home_style=on_home
		donation_message=""
		donate_button.position=Clubhouse.Home.DONATE.position if on_home else Vector2(1016,677)
		donate_button.size=Clubhouse.Home.DONATE.size if on_home else Vector2(132,36)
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

# The same pressed edges and highlights are used for the clubhouse and the shot controls.
var _faces := {}
func plate(r: Rect2, fill: Color, radius: int = 18, rim := Color("66927b"), depth: int = 3) -> void:
	var rounded := mini(radius, int(minf(r.size.x, r.size.y) * 0.5))
	var key := [r.size, fill, rounded, rim, depth]
	if not _faces.has(key):
		var shell := StyleBoxFlat.new()
		shell.bg_color = rim if rim.a > 0 else fill
		shell.shadow_color = Color("011e17a6")
		shell.shadow_size = depth + 1
		shell.shadow_offset = Vector2(0, depth)
		shell.set_corner_radius_all(rounded)
		var inset := 1.3
		var corners := [Vector2(r.size.x-rounded, rounded), r.size-Vector2.ONE*rounded,
			Vector2(rounded, r.size.y-rounded), Vector2.ONE*rounded]
		var edges := PackedVector2Array()
		var colors := PackedColorArray()
		# Leave a thin, lighter lip at the top of the face.
		var top := fill.lightened(0.30 if fill == GOLD else 0.055)
		var bottom := fill.lerp(Color("ffb308"),0.8) if fill == GOLD else Color("fff0bf") if fill == CREAM else fill.darkened(0.09)
		for corner in range(4):
			for i in range(9):
				var direction := Vector2.UP.rotated((corner+i/8.0)*PI/2.0)
				var point: Vector2 = corners[corner] + direction*(rounded-inset)
				edges.append(point)
				colors.append(top.lerp(bottom,point.y/r.size.y))
		_faces[key] = [shell, edges, colors]
	var face: Array = _faces[key]
	draw_style_box(face[0], r)
	draw_polygon(Transform2D(0,r.position)*face[1], face[2])

func glint(at: Vector2, extent: float, color := CREAM) -> void:
	var points := PackedVector2Array()
	for point in preload("res://game/splash.gd").STAR:
		points.append(at + point*extent)
	draw_colored_polygon(points, color)

func wordmark(at: Vector2, pixels: int) -> void:
	var pos := at
	var edge := maxi(3, roundi(pixels*0.13))
	for word in ["Breakfast ", "Balls"]:
		var color := CREAM if word == "Breakfast " else GOLD
		draw_string_outline(display_font,pos+Vector2(0,edge*0.50),word,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,edge+1,Color("01251c"))
		draw_string_outline(display_font,pos,word,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,edge,Color("095039"))
		text(pos+Vector2(0,edge*0.28),word,pixels,color.darkened(0.32),display_font)
		text(pos,word,pixels,color,display_font)
		pos.x += display_font.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x

func button(r: Rect2,s: String,action: String,selected: bool=false,primary: bool=false) -> void:
	var hover: bool=r.has_point(get_local_mouse_position())
	var on_home: bool = game.state=="menu" and not game.settings_open and course_picker.preview < 0
	var face := CREAM if selected and on_home else GOLD if primary or selected else Color("11674f") if hover else Color("145744")
	var line := Color("fff7bf") if primary or selected else Color("b4ddbe") if hover else Color("4b8670")
	var pressed := hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var box := Rect2(r.position+Vector2(0,2 if pressed else 0),r.size)
	plate(box,face,24,line,1 if pressed else 3)
	var pixels := 16
	while pixels>11 and bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x>r.size.x-13:
		pixels-=1
	center(box,s,pixels,INK if primary or selected else CREAM,bold)
	buttons.append([r,action])

func _draw() -> void:
	if game==null: return
	if _faces.size()>160: _faces.clear()
	buttons.clear()
	if mobile_layout:
		if home_visible(): clubhouse.home.paint()
		elif not mobile_menus.visible: mobile_play.draw_hud()
		return
	if game.state == "menu" and course_picker.preview >= 0:
		course_picker.paint()
		return
	if reading_book and not _can_read_book(): reading_book=false
	if game.state in ["tour", "tour_result", "tour_recap"]:
		match game.state:
			"tour": tour_ui.overview()
			"tour_result": tour_ui.result()
			"tour_recap": tour_ui.recap()
		return
	if reading_book:
		draw_rect(Rect2(Vector2.ZERO,size), Color(0.035,0.10,0.075,0.72))
		draw_set_transform(Vector2(406,18),0,Vector2(2,2))
		yardage_book.paint(self,game,Vector2.ZERO,false,true)
		draw_set_transform(Vector2.ZERO)
		var close_rect := Rect2(531,741,218,44)
		panel(close_rect,GOLD.lightened(0.09) if close_rect.has_point(get_global_mouse_position()) else GOLD,9)
		center(close_rect,"Close book",16,INK,bold)
		return
	if game.state in ["menu","name_entry","leaderboard","calibration"]:
		clubhouse.paint()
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
		if game.state=="pause": button(Rect2(464,560,352,42),"Send feedback","feedback")
		elif game.online.active and game.state in ["aim","result","finished"]: button(Rect2(1080,95,164,32),"Send feedback","feedback")

	if menu_focus != "" and game.state == "menu":
		var target: Array = touch_targets().get(menu_focus, [])
		if not target.is_empty():
			var rect := Rect2(target[0], target[1], target[2], target[3])
			draw_rect(rect.grow(3), GOLD, false, 3, true)

func _settings() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.78))
	panel(Rect2(270,76,740,650),CREAM,18)
	text(Vector2(306,115),"CLUBHOUSE SETTINGS",12,Color("647454"),bold)
	text(Vector2(306,165),"Make it your game",39,INK,display_font)
	text(Vector2(306,205),"SWING INPUT",12,INK,bold)
	button(Rect2(306,219,250,40),"Keyboard","input:0",game.input_style==0)
	button(Rect2(568,219,406,40),"Mouse & Trackpad","input:1",game.input_style==1)
	text(Vector2(306,298),"TEES",12,INK,bold)
	if game.mode==2:
		text(Vector2(306,336),"Pin Challenge always uses championship tees.",16,INK)
	else:
		for i in 2:
			var label := "%s · %s" % [course_picker.tee_label(game.course_index,i), course_picker.distances[game.course_index][i]]
			button(Rect2(306+i*340,310,328,40),label,"tees:%d" % i,game.tees==i)
	text(Vector2(306,375),"%s · Each tee has its own record book." % Data.COURSES[game.course_index].name,13,Color("647454"))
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
		text(Vector2(306,589),"Choose the number of players in Round setup. Player 1 hosts.",13,Color("647454"))
	text(Vector2(306,675),"ESC  Back to clubhouse",12,Color("647454"))
	button(Rect2(714,647,260,44),"DONE","closesettings",false,true)

func _name_entry() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color("00201acc"))
	var identity: int = game.roster[game.name_entry_index]
	plate(Rect2(344,192,592,431),CREAM,32,Color("f4c657"),6)
	portrait(Vector2(640,190),59,identity,GOLD)
	glint(Vector2(567,190),13,GOLD)
	glint(Vector2(716,187),10)
	center(Rect2(374,254,532,30),"PLAYER %d OF %d    /    %s"%[game.name_entry_index+1,game.player_count,Data.GOLFERS[identity][0].to_upper()],13,INK,bold)
	center(Rect2(374,281,532,54),"Sign the scorecard",40,INK,display_font)
	for i in 5:
		var r:=Rect2(455+i*77,362,62,68)
		var active: bool = i==game.name_entry_value.length()
		plate(r,INK,16,GOLD if active else Color("619c6c"))
		center(r,game.name_entry_value.substr(i,1),31,CREAM,bold)
		if active: draw_line(r.position+Vector2(16,52),r.position+Vector2(46,52),GOLD,3)
	center(Rect2(390,450,500,25),"1–5 letters  ·  Backspace to edit  ·  Enter to confirm",13,INK)
	button(Rect2(493,498,294,53),"Next golfer   →" if game.name_entry_index+1<game.player_count else "Tee off   →","confirmname",false,not game.name_entry_value.is_empty())
	button(Rect2(555,565,170,38), "Back", "cancelname")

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
	center(Rect2(355,169,570,30),"%s  ·  CLUB RECORDS" % Data.COURSES[game.course_index].name.to_upper(),12,Color("647454"),bold)
	center(Rect2(355,199,570,32),"Club legends live here.",28,INK,serif)
	for i in 2:
		button(Rect2(394+i*252,239,240,28),course_picker.tee_label(game.course_index,i),"recordtees:%d" % i,game.record_tees==i)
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
	if count>1 and not game.cup_closeup():
		var at: int=clampi(int((game.replay_time/game.replay_duration)*(count-1)),0,count-1)
		for n in range(1,7):
			var index: int=at-n*maxi(1,count/90)
			if index<0: continue
			var p: Vector3=game.replay_path[index]
			if not game.camera.is_position_behind(p):
				var screen: Vector2=game.camera.unproject_position(p)
				draw_circle(screen,7.0-n*0.65,Color(0.94,0.74,0.25,0.38-float(n)*0.045))
	button(Rect2(1026,748,232,45),"Skip replay    ↵","skip")

func portrait(at: Vector2, radius: float, identity: int, rim: Color, canvas: CanvasItem = null) -> void:
	GolferPortrait.draw_on(canvas if canvas != null else self, at, radius, identity, rim)

func _game_hud() -> void:
	draw_pin_target()
	# Keep the shooter's layout stable while the server saves a swing.
	var watching: bool=game.online.active and not game.online.owns_turn()
	var h: Array=Data.holes(game.course_index)[game.hole_index]
	plate(Rect2(24,22,1232,77),Color("032f26"),26,Color("d5ad57"),4)
	draw_texture_rect(mascot,Rect2(33,29,63,63),false)
	wordmark(Vector2(99,60),26)
	var course_name: String = Data.COURSES[game.course_index].name.to_upper()
	text(Vector2(102,82),course_name,10 if bold.get_string_size(course_name,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x>165 else 11,GOLD,bold)
	for x in [275,488,604,845]:
		draw_line(Vector2(x,41),Vector2(x,80),Color("477360"),1)
	text(Vector2(295,53),"PRACTICE · 1 / 2 / 3" if game.practice_active else "HOLE %02d · %d/%d"%[game.hole_index+1,game.round_position+1,game.round_length],14,GOLD,bold)
	var title: String = ["24-foot putt","22-yard chip","55-yard pitch"][game.practice_station] if game.practice_active else h[0]
	var pixels := 19
	while pixels > 12 and bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x > 180: pixels -= 1
	text(Vector2(295,79),title,pixels,CREAM,bold)
	if game.tour.active and game.tour.stop.holes.size() == 1:
		var stop: Dictionary = game.tour.stop
		text(Vector2(502,53),"BRONZE",16,CREAM,bold)
		text(Vector2(502,77),TourUI.Stops.format_score(stop, stop.goals[0]),13,MUTED)
	else:
		text(Vector2(505,53),"CALM" if game.practice_active else "PAR %d"%h[1],17,CREAM,bold)
		text(Vector2(505,77),"NO WIND" if game.practice_active else "%d YARDS"%Data.hole_yards(game.hole_index,game.round_tees,game.course_index),12,MUTED)
	if game.tour.active:
		text(Vector2(627,53),"PERSONAL TOUR  ·  %02d / 12" % (game.tour.index+1),14,GOLD,bold)
		text(Vector2(627,78),game.tour.stop.brief,14,CREAM,bold)
	else:
		text(Vector2(629,53),"STREAK %d  ·  BEST %d"%[game.drills.streak,game.drills.best_streak] if game.practice_active else "CLOSEST TO PIN" if game.mode==2 else "STROKE PLAY" if game.mode==0 else "SKINS · POT %d"%game.skin_pot,14,GOLD,bold)
		var tee: String = course_picker.tee_label(game.course_index,game.round_tees).to_upper()
		if game.remote_timing_enabled: tee = Data.COURSES[game.course_index].tees[game.round_tees].to_upper()+" TEES · REMOTE"
		text(Vector2(629,78),"R RETRY · 1/2/3 STATION" if game.practice_active else tee,12,MUTED)
	if game.online.active:
		plate(Rect2(866,40,105,39),Color("104f3d"),19,Color("508462"))
		var status: String="SYNCING…" if game.online.pending else "WATCHING" if watching else "YOUR TURN"
		center(Rect2(866,40,105,39),status,12,GOLD,bold)
	elif game.tour.active and game.tour.stop.kind != "strokes":
		button(Rect2(866,40,105,39),"Retry","tour_retry")
	else: button(Rect2(866,40,105,39),"Retry" if game.practice_active else "Card","retrypractice" if game.practice_active else "card")
	if watching:
		button(Rect2(981,40,105,39),"V  "+VIEWS[game.online.view],"overview",game.online.view!=0)
	else: button(Rect2(981,40,105,39),"Return" if game.overview else "Flyover","overview",game.overview)
	button(Rect2(1096,40,62,39),"?","help")
	button(Rect2(1168,40,65,39),"Snd" if game.online.active else "Ⅱ","sound" if game.online.active else "pause")
	if game.players.is_empty(): return
	var p: Dictionary=game.players[game.player_index]
	if game.state=="aim":
		if game.club==13: _green_grid()
		draw_plan(Rect2(338,112,673,448))
	plate(Rect2(24,117,308,91),Color("06392e"),23,Color("b99e54"))
	portrait(Vector2(67,162),34,p.golfer,Data.SEAT_COLORS[game.player_index] if game.online.active else GOLD)
	var owner: String="P%d · %s"%[game.player_index+1,p.tag]
	if game.online.active and game.can_control_turn() and game.online.seat!=game.player_index:
		owner="Covering "+p.tag
	text(Vector2(113,145),owner+" · "+game.relative_score(game.player_index),12,GOLD,bold)
	text(Vector2(113,171),Data.GOLFERS[p.golfer][0],18,CREAM,bold)
	text(Vector2(113,193),"SHOT %d  /  %s"%[p.strokes+1 if game.state=="aim" else p.strokes,game.course.lie_at(game.ball_pos)],12,MUTED)
	# Keep the flag and the line to the cup clear under pressure.
	var pressure: String = game.pressure_reason()
	var hint: String = game.multiplayer_hint()
	if not pressure.is_empty():
		var badge := Rect2(24,328 if p.breakfast_used or game.mode==2 or hint!="" else 292,308,33)
		panel(badge,INK,9,GOLD)
		center(badge,"%s · COMPOSURE %d/10"%[pressure,Data.golfer_rating(p.golfer,Data.GolferStat.COMPOSURE)],12,GOLD,bold)
	if game.practice_active:
		var station: int = game.practice_station
		plate(Rect2(24,292,308,183),INK,18,Color("5f967a"))
		text(Vector2(40,317),"FINISH WITHIN %d FT FOR BRONZE" % game.drills.radius(station),12,GOLD,bold)
		for i in range(3):
			var x := 36+i*98
			button(Rect2(x,332,92,39),["Putt","Chip","Pitch"][i],"station:%d"%i,station==i)
			center(Rect2(x,374,92,21),game.drills.best(i),13,CREAM,bold)
			center(Rect2(x,396,92,18),game.drills.medal(i),11,GOLD,bold)
		draw_line(Vector2(40,424),Vector2(316,424),Color("537465"))
		var gold: String = "Sink it" if station==0 else "Within %d ft" % game.drills.GOLD[station]
		text(Vector2(40,453),"Silver %d ft   ·   Gold   %s" % [game.drills.SILVER[station],gold],14,CREAM)
	if game.mode==2 or hint!="":
		panel(Rect2(24,290,308,31),INK,9)
		center(Rect2(24,290,308,31),hint.to_upper() if hint!="" else "ONE SHOT · HIT THE GREEN · 100 PTS MAX",12,GOLD,bold)
	elif p.breakfast_used:
		panel(Rect2(24,290,222,29),INK,8)
		center(Rect2(24,290,222,29),"BREAKFAST BALL USED",11,GOLD,bold)
	if game.online.active and game.state=="aim" and (game.online.turn_cue>0 or game.online.recap!=""):
		_turn_banner()
	if game.breakfast_flash>0 and game.state=="aim":
		plate(Rect2(370,300,540,94),INK,24,GOLD)
		center(Rect2(385,309,510,38),"Fresh egg. Fresh start!",31,CREAM,display_font)
		center(Rect2(385,353,510,27),"Breakfast Ball served · Your next shot counts",14,GOLD,bold)
	# Wind compass.
	plate(Rect2(24,220,163,59),Color("033b30"),28,Color("90ad77"))
	var wind_angle: float=atan2(game.wind.x,-game.wind.y)-game.aim
	var v:=Vector2(sin(wind_angle),-cos(wind_angle))
	var origin:=Vector2(57,249)
	draw_circle(origin,21,Color("04251f"),true,-1,true)
	draw_arc(origin,21,0,TAU,40,Color("97c0a2"),1.5,true)
	for i in 8:
		var dir:=Vector2.from_angle(i*TAU/8)
		draw_line(origin+dir*18,origin+dir*21,MUTED,1.5,true)
	if game.wind.length()>0.1:
		var left:=v.orthogonal()*5
		draw_colored_polygon(PackedVector2Array([origin+v*16,origin+left,origin-left]),GOLD)
		draw_colored_polygon(PackedVector2Array([origin-v*16,origin+left,origin-left]),CREAM)
	draw_circle(origin,2.5,Color("ed8451"),true,-1,true)
	text(Vector2(92,244),"WIND",11,MUTED,bold)
	text(Vector2(92,265),"%d mph"%roundi(game.wind.length()),17,CREAM,bold)
	yardage_book.paint(self,game,_book_corner(),_can_read_book())
	if game.online.active and game.state in ["aim","flight","result"]:
		_other_balls()
	if game.state in ["aim","flight","result"] and not (game.state=="flight" and game.swing_elapsed<=1.65):
		# Small flag label anchors the distance to the world.
		var pin3: Vector3=game.course.pin+Vector3(0,5.0,0)
		if not game.camera.is_position_behind(pin3):
			var screen: Vector2=game.camera.unproject_position(pin3)
			if screen.x>340 and screen.x<1000 and screen.y>140 and screen.y<510 and not (game.state=="result" and screen.y>190 and screen.x>524 and screen.x<764):
				plate(Rect2(screen-Vector2(52,32),Vector2(104,30)),INK,15,Color("d5ad57"),2)
				center(Rect2(screen-Vector2(52,32),Vector2(104,30)),game.distance_text(),15,GOLD,bold)
	if game.state=="flight": _ball_tracker()
	if game.online.active:
		_live_scores(not watching,370 if not pressure.is_empty() else 331)
	if not watching: _bag()
	_swing_pad()
	draw_rect(Rect2(0,765,1280,35),Color("02261fe6"))
	text(Vector2(26,787),"ONLINE · H Help · M Book · V Switch view · Leave room above the game" if game.online.active else "H  Help     M  Book     V  Flyover     R  Retry     ESC  Pause" if game.practice_active or game.tour.active else "H  Help     M  Book     V  Flyover     TAB  Scorecard     ESC  Pause",12,Color("e9ebd6"))
	text(Vector2(639,787),"V  Golfer / Flyover / Green · Only your view changes" if watching else "R retry · 1 putt / 2 chip / 3 pitch" if game.practice_active else "Hold Space · Release on center" if game.input_style==0 else "Click gold pad · Pull down · Return & release",12,Color("e9ebd6"))
	if game.state=="flight" and game.swing_elapsed>1.65:
		panel(Rect2(423,116,418,72),INK,12)
		center(Rect2(423,120,418,29),game.last_shot,16,GOLD,bold)
		center(Rect2(423,151,418,27),game.shot_progress_text().to_upper(),14,CREAM)

func _turn_banner() -> void:
	var cue: bool=game.online.turn_cue>0
	var recap: String=game.online.recap
	var box:=Rect2(354,111,658,45)
	plate(box,GOLD if cue else INK,20,Color("d5ad57"),2)
	if recap.is_empty():
		center(box,"YOUR TURN",18,INK,bold)
		return
	text(Vector2(373,139),"YOUR TURN" if cue else "LAST SHOT",13,INK if cue else GOLD,bold)
	draw_string(bold,Vector2(482,139),recap,HORIZONTAL_ALIGNMENT_LEFT,512,13,INK if cue else CREAM)

func _seat_badge(at: Vector2,index: int) -> void:
	draw_circle(at,11,INK,true,-1,true)
	draw_circle(at,9,Data.SEAT_COLORS[index],true,-1,true)
	center(Rect2(at-Vector2(9,9),Vector2(18,18)),str(index+1),11,INK,bold)

func _live_scores(compact: bool,compact_top: float=0.0) -> void:
	# Keep seats in a stable order. Include this hole's strokes or pin points
	# until they are committed to the scorecard at the end of the hole.
	var count: int=game.players.size()
	var box:=Rect2(24,compact_top,287,43+count*31) if compact else Rect2(24,577,914,179)
	var score_x: float=172 if compact else 293
	var hole_x: float=223 if compact else 459
	var distance_x: float=275 if compact else 823
	var heading_y: float=box.position.y+24
	var row_height: float=(box.size.y-43)/count
	plate(box,Color("032f26"),19,Color("d5ad57"),2)
	text(Vector2(42,heading_y),"GROUP" if compact else "LIVE STANDINGS",11,GOLD,bold)
	center(Rect2(score_x-30,heading_y-16,60,24),["TOTAL","SKINS","PTS"][game.mode],11,GOLD,bold)
	center(Rect2(hole_x-25,heading_y-16,50,24),"PIN" if game.mode==2 else "HOLE",11,GOLD,bold)
	if not compact: text(Vector2(596,heading_y),"LIE",11,GOLD,bold)
	center(Rect2(distance_x-32,heading_y-16,64,24),"TO CUP",11,GOLD,bold)
	for i in range(count):
		var player: Dictionary=game.players[i]
		var current: bool=i==game.player_index
		var y: float=box.position.y+34+row_height*(i+0.5)
		var color: Color=GOLD if current else CREAM
		var size: int=13 if compact else 16
		if current:
			panel(Rect2(33,y-row_height/2+1,box.size.x-18,row_height-2),Color("315648"),7)
		_seat_badge(Vector2(49,y),i)
		text(Vector2(67,y+5),player.tag,size,color,bold)
		if i==game.online.seat and not compact: text(Vector2(160,y+4),"YOU",11,MUTED,bold)
		var pin_shot: Dictionary=player.challenge_shot
		var hole: int=int(pin_shot.get("points",0)) if game.mode==2 else player.strokes
		var total: int=game.total_score(i)
		if game.mode==1: total=player.skins
		elif player.scores.size()==game.round_position: total+=hole
		var waiting: bool=pin_shot.is_empty() if game.mode==2 else player.strokes==0
		center(Rect2(score_x-24,y-12,48,24),str(total),size,color,bold)
		center(Rect2(hole_x-24,y-12,48,24),"—" if waiting else str(hole),size,color)
		var pos: Vector3=game.ball_pos if current else player.pos
		var yards: float=Vector2(pos.x-game.course.pin.x,pos.z-game.course.pin.z).length()/game.YARD
		var distance: String="%.1f ft"%(yards*3.0) if yards<10 else "%d yd"%roundi(yards)
		var lie: String="Tee" if player.strokes==0 else game.course.lie_at(pos).capitalize()
		if current and game.state=="flight": lie="In flight" if game.in_air else "Rolling"
		elif player.done and game.mode!=2:
			lie="Finished"; distance="—"
		elif not pin_shot.is_empty():
			lie="In the cup" if pin_shot.holed else "Green" if pin_shot.valid else "Missed green"
			distance="%.1f ft"%pin_shot.feet if pin_shot.valid else "—"
		if not compact: text(Vector2(596,y+5),lie,size,color)
		center(Rect2(distance_x-35,y-12,70,24),distance,size,color)

func _other_balls(maprect: Rect2=Rect2(), view_area := Rect2(340,211,680,335)) -> void:
	# The dot stays on the actual lie. Move only its label when balls cluster.
	var on_map: bool=maprect.has_area()
	var area:=maprect if on_map else view_area
	var occupied: Array[Rect2]=[]
	if on_map:
		for pos in [game.ball_pos,game.course.pin]:
			occupied.append(Rect2(_map_point(pos,maprect)-Vector2(8,9),Vector2(16,18)))
	else:
		for pos in [game.ball.global_position,game.course.pin+Vector3(0,5,0)]:
			if not game.camera.is_position_behind(pos):
				occupied.append(Rect2(game.camera.unproject_position(pos)-Vector2(55,34),Vector2(110,50)))
	for i in range(game.players.size()):
		var player: Dictionary=game.players[i]
		if not game.has_parked_ball(i): continue
		var position_3d: Vector3=player.pos if on_map else game.parked_balls[i].global_position
		if not on_map and game.camera.is_position_behind(position_3d): continue
		var point: Vector2=_map_point(player.pos,maprect) if on_map else game.camera.unproject_position(position_3d)
		if not area.has_point(point): continue
		var half:=Vector2(11,11) if on_map else Vector2(40,12)
		var offset:=Vector2(26,19) if on_map else Vector2(48,26)
		var color: Color=Data.SEAT_COLORS[i]
		for direction in [Vector2(1,-1),Vector2(-1,-1),Vector2(1,1),Vector2(-1,1),Vector2(2,0),Vector2(-2,0)]:
			var label:=Rect2(point+offset*direction-half,half*2)
			if not area.encloses(label) or occupied.any(func(r): return r.intersects(label)): continue
			occupied.append(label)
			draw_line(point,label.get_center(),INK,3,true)
			draw_line(point,label.get_center(),color,1,true)
			if on_map: _seat_badge(label.get_center(),i)
			else:
				panel(label,INK,7,color)
				center(label,player.tag,12,color,bold)
			break
		draw_circle(point,4 if on_map else 6,INK,true,-1,true)
		draw_circle(point,2.5 if on_map else 4,color,true,-1,true)

func _bag() -> void:
	plate(Rect2(24,577,914,179),Color("032f26"),23,Color("d5ad57"))
	text(Vector2(45,605),"CURRENT CLUB",12,GOLD,bold)
	text(Vector2(45,639),Data.CLUBS[game.club][0],30,CREAM,display_font)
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
	text(Vector2(299,605),"TO THE CUP",12,GOLD,bold)
	text(Vector2(299,650),game.distance_text(),34,CREAM,bold)
	var elev: float=(game.course.pin.y-game.ball_pos.y)*3.28084
	text(Vector2(300,676),"%s %.0f ft  ·  %s"%["↑" if elev>=0 else "↓",absf(elev),game.course.lie_at(game.ball_pos).capitalize()],13,MUTED)
	button(Rect2(299,704,197,34),["Topspin","Neutral spin","Backspin"][game.spin+1],"spin")
	draw_line(Vector2(512,597),Vector2(512,735),Color("41634c"),1)
	text(Vector2(527,605),"CLUBS    Q / E",12,GOLD,bold)
	text(Vector2(808,605),"AIM    ← / →",12,GOLD,bold)
	for i in range(14):
		var r:=Rect2(527+(i%7)*54,620+int(i/7)*42,47,34)
		var over := r.has_point(get_local_mouse_position())
		plate(r,GOLD if game.club==i else Color("24745c") if over else Color("134d3c"),12,CREAM if game.club==i or over else Color("477b61"),2)
		center(r,Data.CLUBS[i][1],13,INK if game.club==i else CREAM,bold)
		buttons.append([r,"selectclub:%d"%i])
	if game.state=="aim" and game.can_control_turn():
		power_ruler(POWER_BAR)
		button(Rect2(831,709,68,32),"Free","free",game.planned_power==0.0)
	else:
		text(Vector2(527,728),game.last_shot,12,MUTED)

func _swing_pad() -> void:
	plate(Rect2(958,577,298,179),GOLD,24,Color("fff8ba"),4)
	if game.online.active and not game.can_control_turn():
		var golfer: String=game.players[game.player_index].tag
		var spin_label: String=["Topspin","Neutral spin","Backspin"][game.spin+1]
		center(Rect2(970,592,274,28),"SYNCING ROOM…" if game.online.pending else golfer+"'S SHOT",14,INK,bold)
		center(Rect2(970,619,274,42),Data.CLUBS[game.club][0],25,INK,display_font)
		center(Rect2(970,660,274,33),game.range_text(),14,INK,bold)
		center(Rect2(970,696,274,35),spin_label if game.club!=13 else "Read the break",14,INK)
		return
	text(Vector2(978,603),"CONTACT SPEED    %.2f×"%game.contact_speed(),11,INK,bold)
	glint(Vector2(1229,605),12,CREAM)
	glint(Vector2(1213,595),6,CREAM)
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
		var mouse: bool = game.input_style==1
		center(Rect2(969,614,276,40),"Hold & drag" if mouse else "Hold Space",32,INK,display_font)
		center(Rect2(968,659,278,21),"Pull down, return and release" if mouse else "Release on center",15,INK,bold)
		center(Rect2(968,682,278,23),"Move sideways to shape the shot" if mouse else "A / D   Shape    ·    ↑ / ↓   Power",12,INK)
		draw_line(Vector2(982,713),Vector2(1232,713),Color("c39626"))
		center(Rect2(964,719,286,23),"Power pauses at %d%%"%roundi(game.planned_power*100) if game.planned_power>0 else "Past 100% costs accuracy",12,INK,bold)

func _arrow(a: Vector2,b: Vector2,c: Color,width: float=1.0) -> void:
	draw_line(a,b,c,width,true)
	var dir: Vector2=(b-a).normalized()
	draw_line(b,b-dir.rotated(0.55)*7,c,width,true)
	draw_line(b,b-dir.rotated(-0.55)*7,c,width,true)

func _map_point(p: Vector3,r: Rect2) -> Vector2:
	return yardage_book.project(p,r)

func _ball_tracker() -> void:
	if game.impact_pending or game.cup_closeup():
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

# Sample the green once per target. The camera and book project the same arcs,
# leaving gaps wherever a finish inside the distance would be off the green.
var _pin_key := []
var _pin_arcs := PackedVector3Array()

func pin_arcs() -> PackedVector3Array:
	var feet: int = game.pin_target_feet()
	if feet==0: return PackedVector3Array()
	var pin: Vector3 = game.course.pin
	var key := [game.course.terrain_mesh.get_instance_id(),pin,feet]
	if key==_pin_key: return _pin_arcs
	_pin_key=key
	_pin_arcs.clear()
	var previous := Vector3.ZERO
	var on_green := false
	for i in range(65):
		var offset: Vector2 = Vector2.from_angle(i*TAU/64.0)*feet*game.YARD/3.0
		var point: Vector3 = game.course.ground_point(pin.x+offset.x,pin.z+offset.y,0.07)
		var valid: bool = game.course.lie_at(point)=="GREEN"
		if valid and on_green:
			_pin_arcs.append(previous)
			_pin_arcs.append(point)
		previous=point
		on_green=valid
	return _pin_arcs

func draw_pin_target(plot := Rect2()) -> void:
	var arcs := pin_arcs()
	if arcs.is_empty(): return
	var camera: Camera3D = game.camera
	var lines := PackedVector2Array()
	for i in range(0,arcs.size(),2):
		var a := arcs[i]
		var b := arcs[i+1]
		if plot.has_area():
			lines.append_array(yardage_book.clip_segment(yardage_book.project(a,plot),yardage_book.project(b,plot),plot))
		elif not camera.is_position_behind(a) and not camera.is_position_behind(b):
			lines.append(camera.unproject_position(a))
			lines.append(camera.unproject_position(b))
	if lines.is_empty(): return
	draw_multiline(lines,Color(INK,0.7),3.5,true)
	draw_multiline(lines,GOLD,1.8,true)

func draw_plan(area: Rect2) -> void:
	if game.preview.is_empty() or not game.can_control_turn(): return
	var camera: Camera3D = game.camera
	if game.practice_active or (game.tour.active and game.tour.stop.kind == "pin"):
		var radii: Array
		if game.tour.active:
			# Tour distances are stored in tenths of a foot.
			radii = game.tour.stop.goals.map(func(goal): return goal / 10.0)
		else:
			var station: int = game.practice_station
			radii = [game.drills.radius(station), game.drills.SILVER[station], game.drills.GOLD[station]]
		# Concentric goals follow the actual contours and medal distances.
		for radius in radii:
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
				draw_polyline(ring, Color(GOLD,0.85) if radius==radii[0] else Color(CREAM,0.5),1.8,true)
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
	draw_rect(Rect2(Vector2.ZERO,size),Color("022b232e"))
	plate(Rect2(350,275,580,273),Color("032f26"),26,GOLD,6)
	draw_texture_rect(mascot,Rect2(585,192,110,102),false)
	glint(Vector2(574,249),13,GOLD)
	glint(Vector2(708,233),9,CREAM)
	center(Rect2(368,291,544,27),practice_banner() if game.practice_active else game.last_shot,12,GOLD,bold)
	var title: String = game.result_title.capitalize()
	var result_size := 34
	while result_size>18 and display_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,result_size).x>540:
		result_size-=1
	center(Rect2(363,321,554,47),title,result_size,CREAM,display_font)
	center(Rect2(365,375,550,30),game.result_detail,13,MUTED)
	center(Rect2(365,411,550,26),game.shot_feedback(),14,CREAM,bold)
	if game.record_notice!="": center(Rect2(365,447,550,22),game.record_notice,11,GOLD,bold)
	elif game.practice_active:
		for i in range(3): button(Rect2(408+i*158,443,148,29),["1 Putt","2 Chip","3 Pitch"][i],"station:%d"%i,game.practice_station==i)
	if game.online.active and not game.can_control_turn():
		var note: String="Waiting for "+game.players[game.player_index].tag+" to decide" if game.breakfast_offer else "Next turn shortly…"
		center(Rect2(374,487,532,43),"Saving shot…" if game.online.pending else note,15,GOLD,bold)
	elif game.can_take_breakfast_ball():
		button(Rect2(374,487,233,43),"PLAY IT    ↵","continue",false,true)
		button(Rect2(619,487,287,43),"BREAKFAST BALL    B","breakfast")
	elif game.online.active and game.online.result_delay>0:
		center(Rect2(365,447,550,22),"Continuing in %d…"%ceili(game.online.result_delay),13,GOLD,bold)
		button(Rect2(493,487,294,43),"CONTINUE NOW    ↵","continue",false,true)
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
	plate(Rect2(95,100,1090,628 if game.state=="finished" else 565),CREAM,26,GOLD,6)
	text(Vector2(130,148),Data.COURSES[game.course_index].name.to_upper(),12,Color("647454"),bold)
	text(Vector2(130,194),"Final results" if game.state=="finished" else "Your scorecard",41,INK,display_font)
	draw_texture_rect(mascot,Rect2(1047,113,90,90),false)
	draw_string(bold,Vector2(565,183),course_picker.tee_label(game.course_index,game.round_tees).to_upper()+" / "+("STROKE" if game.mode==0 else "SKINS"),HORIZONTAL_ALIGNMENT_RIGHT,465,13,INK)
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
			var data: Array = Data.holes(game.course_index)[hole]
			var value: int=Data.hole_yards(hole,game.round_tees,game.course_index) if row==0 else data[1] if row==1 else data[4]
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
				_score_mark(Vector2(startx+i*cell+cell/2,y+19),score-Data.holes(game.course_index)[game.round_holes[i]][1])
			center(Rect2(startx+i*cell,y,cell,37),value,13,c,bold)
		center(Rect2(1103,y,57,37),str(game.total_score(pi)),16,INK,bold)
		if game.mode==1: text(Vector2(145,y+38),"%d skins"%game.players[pi].skins,9,Color("647454"))
	text(Vector2(133,534),"Circle: birdie · Double circle: eagle or better · Square: bogey · Double square: double bogey or worse",11,Color("647454"))
	var msg: String=game.winners_text() if game.state=="finished" else game.hole_message if game.hole_done else "Round in progress · Lowest total wins." if game.mode==0 else "Unique low score wins the pot. Ties carry forward."
	text(Vector2(133,558),msg,16,INK,bold)
	if game.players.any(func(p): return p.breakfast_used): text(Vector2(133,625),"* Breakfast Ball used · Round excluded from club records",12,Color("647454"))
	if game.state=="finished":
		text(Vector2(133,586),"Same time next Sunday?",14,Color("647454"))
		if game.online.active: _rematch_control()
		else: button(Rect2(844,593,304,44),"BACK TO THE CLUBHOUSE","menu",false,true)
		_donation_footer()
	elif game.online.active and not game.can_control_turn():
		center(Rect2(720,593,428,44),"Waiting for "+game.players[game.player_index].tag,14,INK,bold)
	else:
		button(Rect2(844,593,304,44),"FINAL RESULTS  →" if game.hole_done and game.round_position+1>=game.round_length else "NEXT TEE  →" if game.hole_done else "BACK TO PLAY","next",false,true)

func _rematch_control() -> void:
	if game.online.seat == 0 and not game.online.pending:
		button(Rect2(844,593,304,44),"REMATCH    →","rematch",false,true)
	else:
		center(Rect2(720,593,428,44),"Syncing room…" if game.online.pending else "The host can start a rematch.",14,INK,bold)

func _challenge_scorecard() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.64))
	plate(Rect2(95,106,1090,622 if game.state=="finished" else 559),CREAM,26,GOLD,6)
	draw_texture_rect(mascot,Rect2(1031,124,105,105),false)
	text(Vector2(130,149),Data.COURSES[game.course_index].name.to_upper()+(" · FINAL RESULTS" if game.state=="finished" else " · THE SCORECARD"),12,Color("647454"),bold)
	text(Vector2(130,195),"Closest to pin",43,INK,display_font)
	draw_string(bold,Vector2(545,183),course_picker.tee_label(game.course_index,game.round_tees).to_upper(),HORIZONTAL_ALIGNMENT_RIGHT,465,13,INK)
	text(Vector2(130,225),"100 points minus feet from the cup (rounded up) · Missed green: 0",14,Color("647454"))
	panel(Rect2(122,243,1038,38),INK,5)
	text(Vector2(139,268),"GOLFER",12,CREAM,bold)
	for i in range(3):
		var label := "HOLE %d" % (game.round_holes[i]+1)
		if game.round_holes.find(game.round_holes[i]) != i: label += " · PIN 2"
		center(Rect2(477+i*170,243,160,38),label,13,CREAM,bold)
	center(Rect2(1003,243,145,38),"TOTAL / 300",12,GOLD,bold)
	text(Vector2(139,299),"YARDS",12,Color("6d795f"),bold)
	text(Vector2(139,323),"HANDICAP",12,Color("6d795f"),bold)
	for i in range(3):
		var hole: int=game.round_holes[i]
		center(Rect2(477+i*170,281,160,24),str(Data.hole_yards(hole,game.round_tees,game.course_index)),12,Color("6d795f"))
		center(Rect2(477+i*170,305,160,24),str(Data.holes(game.course_index)[hole][4]),12,Color("6d795f"))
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
		if game.online.active: _rematch_control()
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
	plate(Rect2(425,245,430,374),INK,30,GOLD)
	draw_texture_rect(mascot,Rect2(590,180,100,100),false)
	center(Rect2(450,275,380,47),"Coffee break",35,CREAM,display_font)
	if game.focus_paused: center(Rect2(444,316,392,25),"Paused when you left the game.",13,MUTED)
	button(Rect2(464,349,352,46),"BACK TO THE FAIRWAY","resume",false,true)
	button(Rect2(464,410,352,42),"How to swing","help")
	if game.tour.active:
		button(Rect2(464,460,170,42),"Tour stops","tour")
		button(Rect2(646,460,170,42),"Retry stop","tour_retry")
		button(Rect2(464,510,352,42),"Back to clubhouse","menu")
	else: button(Rect2(464,466,352,42),"End round & return to menu","menu")

func _help() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1280,800),Color(0.02,0.08,0.05,0.8))
	panel(Rect2(228,70,824,665),CREAM,18)
	text(Vector2(269,120),"THE BREAKFAST BALLS FIELD GUIDE",12,Color("6a775b"),bold)
	text(Vector2(269,171),"A little touch goes a long way",38,INK,display_font)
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
	if game.online.active:
		rows[7]=["WATCH THE GROUP", "While watching, press V to switch between golfer, flyover and green views."]
	for i in range(rows.size()):
		var y: float=252+i*49
		text(Vector2(269,y),rows[i][0],12,INK,bold)
		text(Vector2(269,y+20),rows[i][1],14,Color("65735c"))
	text(Vector2(269,653),"Pressure: birdie+ putts, carryover skins & final pin. Composure steadies timing.",12,Color("65735c"))
	text(Vector2(269,685),"Press B after your opening drive for a free Breakfast Ball.",13,INK,bold)
	text(Vector2(269,706),"Taking a retry excludes that round from club records.",13,Color("65735c"))
	button(Rect2(715,674,295,40),"GOT IT. LET'S GOLF.","closehelp",false,true)

func _book_corner() -> Vector2:
	return Vector2(1022,134 if game.online.active else 117)

func _can_read_book() -> bool:
	return (game.state == "aim" and not game.players.is_empty() and not game.help_open
		and not game.settings_open and not game.parsec_setup_open)

func _menu_key(event: InputEventKey) -> bool:
	if not event.pressed or event.echo: return false
	var code := event.keycode
	if code == KEY_ESCAPE:
		menu_focus = ""
		if game.settings_open or game.help_open or game.parsec_setup_open: return false
		if clubhouse.page == "home": return false
		_action(clubhouse.golfer_back if clubhouse.page == "golfers" else "home")
		return true
	if not mobile_layout and not buttons.is_empty():
		# Include the native Donate button in the same order as the canvas controls.
		var actions := touch_targets().keys()
		if code in [KEY_TAB, KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT]:
			var backward := code in [KEY_UP, KEY_LEFT] or (code == KEY_TAB and event.shift_pressed)
			var index := actions.find(menu_focus)
			if index == -1 and backward: index = 0
			menu_focus = actions[posmod(index + (-1 if backward else 1), actions.size())]
			queue_redraw()
			return true
		if code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and menu_focus != "":
			if menu_focus in actions:
				_action(menu_focus)
				return true
	if code == KEY_H: menu_focus = ""
	if game.settings_open or game.help_open or game.parsec_setup_open: return false
	if clubhouse.page == "golfers" and code in [KEY_ENTER, KEY_KP_ENTER]:
		_action(clubhouse.golfer_back)
		return true
	return false

func _home_input(event: InputEvent) -> void:
	# Only finish a tap on the row where it started. Consume the emulated mouse
	# event too, so a tap never reaches the next sheet or a practice swing.
	if event is InputEventScreenTouch:
		if event.index != 0: return
		if event.canceled:
			home_press = ""
			return
	elif event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or event.device == InputEvent.DEVICE_ID_EMULATION: return
	else: return
	var target := ""
	for entry in buttons:
		if entry[0].has_point(event.position):
			target = entry[1]
			break
	if event.pressed: home_press = target
	else:
		if target != "" and target == home_press: _action(target)
		home_press = ""

func _input(event: InputEvent) -> void:
	if game.player_feedback!=null and game.player_feedback.visible: return
	if tour_ui.repeated_press(event):
		get_viewport().set_input_as_handled()
		return
	if course_picker.preview >= 0 and game.state == "menu" and event is InputEventKey:
		if event.pressed and not event.echo: course_picker.handle_key(event.keycode)
		get_viewport().set_input_as_handled()
		return
	if game.state == "menu":
		if event is InputEventKey and _menu_key(event):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed: menu_focus = ""
	if mobile_layout:
		if home_visible() and (event is InputEventScreenTouch or event is InputEventMouseButton):
			_home_input(event)
			get_viewport().set_input_as_handled()
		elif not mobile_menus.visible and mobile_play.handle_input(event):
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

func reset_golfer_picks() -> void:
	golfer_picks.clear()
	just_unlocked=false

func _pick_golfer(identity: int) -> void:
	if game.state!="menu" or identity<0 or identity>=Data.GOLFERS.size(): return
	if identity==Data.BENGAL and not game.bengal_unlocked: return
	game.roster[game.active_slot]=identity
	just_unlocked=false
	if game.bengal_unlocked: return
	# Keep the last five picks so a mistype can be followed by an immediate retry.
	golfer_picks.append(identity)
	if golfer_picks.size()>BENGAL_CODE.size(): golfer_picks.pop_front()
	if golfer_picks==BENGAL_CODE:
		golfer_picks.clear()
		game.roster[game.active_slot]=Data.BENGAL
		just_unlocked=true
		game.unlock_bengal()

func _action(action: String) -> void:
	var parts: PackedStringArray=action.split(":")
	var value: int=int(parts[1]) if parts.size()>1 else 0
	if game.online.active:
		var local_actions: Array=["help","closehelp","sound","input","overview","feedback","rematch","donate"]
		var turn_actions: Array=["shotstyle","club","selectclub","spin","continue","breakfast","next","free"]
		if not parts[0] in local_actions:
			if not parts[0] in turn_actions or not game.can_control_turn(): return
	if parts[0] != "golfer": reset_golfer_picks()
	if parts[0] not in ["players","mode","holes","nine","trio","slot","golfer","input","tees","sound","remote"]:
		menu_focus = ""
	match parts[0]:
		"tour", "tour_stop", "tour_play", "tour_watch", "tour_retry", "tour_next", "tour_recap":
			tour_ui.action(parts[0], value)
		"courses", "course", "coursetees", "choosecourse", "closecourses":
			course_picker.action(parts[0], value)
		"home", "setup", "golfers": clubhouse.show_page(action)
		"cancelname": game.state = "menu"
		"donate":
			donation_message = Donations.open_checkout(game)
			get_tree().create_timer(3.5).timeout.connect(func(): donation_message = "")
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
		"golfer": _pick_golfer(value)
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
			if game.online.active: game.online.cycle_view()
			elif game.state=="aim": game.overview=not game.overview
		"continue": game.advance_turn()
		"breakfast": game.take_breakfast_ball()
		"retrychallenge":
			if game.state=="finished" and game.mode==2: game.start_round()
		"card":
			if game.state=="aim" and not game.practice_active:
				game.cancel_swing_input(); game.score_return="aim"; game.state="scorecard"
		"next": game.next_hole()
		"rematch": game.online.request_rematch()
		"pause":
			game.pause_play()
		"resume": game.resume_play()
		"menu": game.return_to_menu()
	if game.tour.active and game.state == "aim" and parts[0] in ["tour_play", "tour_retry", "next", "continue", "resume"]:
		tour_ui.entered_play()
	queue_redraw()
