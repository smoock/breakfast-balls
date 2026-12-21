extends Control
## Phone clubhouse and between-shot screens. The scroll area leaves the primary
## action reachable on short landscape screens and when the keyboard is open.
const GolferPortrait = preload("res://game/golfer_portrait.gd")
const Data = preload("res://game/data.gd")
const Donations = preload("res://game/donations.gd")
const INK := Color("#06392e")
const DEEP := Color("#032a22")
const CARD := Color("#106348")
const CREAM := Color("#fff9e5")
const GOLD := Color("#ffce2c")
const MUTED := Color("#c0ded0")
const PEACH := Color("#ff9362")
# The portraits have a painted green backdrop. Extend it into the frame.
const PORTRAIT_BG := Color("#10352d")
const MODES = preload("res://game/clubhouse.gd").MODES
const RECORDS := [
	["Holes in one", "hole_in_ones", ""], ["Longest drive", "longest_drive", " yd"],
	["Front nine", "front_nine", ""], ["Back nine", "back_nine", ""], ["Full course", "course_total", ""]
]

var hud: Control
var game: Node
var page := ""
var revision := ""
var sheet: PanelContainer
var stack: VBoxContainer
var scroll: ScrollContainer
var content: MarginContainer
var body: VBoxContainer
var footer: HBoxContainer
var targets := {}
var calibration_meter: ProgressBar
var record_labels: Array[Label] = []
var record_status: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_place_sheet)

func _screen() -> String:
	if game.help_open: return "help"
	if game.settings_open: return "settings"
	if game.state == "menu" and hud.course_picker.preview >= 0: return "courses"
	if game.state == "menu": return hud.clubhouse.page
	return "" if game.state in ["aim", "flight", "result"] else game.state

func sync() -> void:
	if page == "calibration" and is_instance_valid(calibration_meter):
		calibration_meter.value = game.calibration_meter()
	var screen := _screen()
	visible = screen != ""
	if screen == "":
		page = ""
		return
	var stamp := ""
	match screen:
		"tour": stamp = str([game.tour.index, _wide_picker()])
		"courses": stamp = str([hud.course_picker.preview, hud.course_picker.tees, size])
		"setup", "golfers": stamp = str([game.course_index, game.tees, size])
		"name_entry": stamp = str(game.name_entry_index)
		"leaderboard": stamp = str([game.record_tees, game.shared_records.status, game.shared_records.books])
		"scorecard", "finished": stamp = str([game.online.revision, game.online.pending, game.can_control_turn()])
		"calibration": stamp = str([game.calibration_player, game.calibration_samples.size()])
	if screen == page and stamp == revision: return
	# A server response can arrive between finger-down and finger-up. Update
	# the record values in place so the Back button keeps the active press.
	if screen == "leaderboard" and page == screen and revision != "#":
		revision = stamp
		_refresh_records()
		return
	var old_scroll := scroll.scroll_vertical if scroll and screen == page and screen != "tour" else 0
	page = screen
	revision = stamp
	queue_redraw()
	if sheet:
		remove_child(sheet)
		sheet.queue_free()
		sheet = null
		scroll = null
	targets.clear()
	# Home shares the desktop canvas and its hit areas. All other phone menus
	# use a scrollable sheet with fixed navigation.
	if page == "home": return
	sheet = PanelContainer.new()
	add_child(sheet)
	sheet.minimum_size_changed.connect(_place_sheet, CONNECT_DEFERRED)
	var panel_style := _style(Color(INK, 0.98), 26)
	panel_style.set_border_width_all(2)
	panel_style.border_color = CARD.lightened(0.2)
	var editing := page in ["setup", "golfers"]
	panel_style.content_margin_top = 7 if editing else 10
	panel_style.content_margin_bottom = 10 if editing else 14
	panel_style.shadow_color = Color(DEEP, 0.55)
	panel_style.shadow_size = 7
	panel_style.shadow_offset = Vector2(0, 4)
	sheet.add_theme_stylebox_override("panel", panel_style)
	stack = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	sheet.add_child(stack)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if editing else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if editing:
		var bar := scroll.get_v_scroll_bar()
		for part in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
			var track := _style(DEEP if part == "scroll" else MUTED, 2)
			track.content_margin_left = 2
			track.content_margin_right = 2
			bar.add_theme_stylebox_override(part, track)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 7
	scroll.follow_focus = true
	stack.add_child(scroll)
	# Keep the outer edges and shadows of raised buttons inside the scroll clip.
	content = MarginContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("margin_top", 2)
	content.add_theme_constant_override("margin_bottom", 6)
	content.minimum_size_changed.connect(_place_sheet, CONNECT_DEFERRED)
	scroll.add_child(content)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	content.add_child(body)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	stack.add_child(footer)
	match page:
		"tour", "tour_result", "tour_recap": hud.tour_ui.mobile(self)
		"courses": _courses()
		"setup": _setup()
		"golfers": _golfers()
		"name_entry": _name_entry()
		"help": _help()
		"settings": _settings()
		"pause": _pause()
		"leaderboard": _records()
		"scorecard", "finished": _scores()
		"replay":
			_title("Shot replay", game.replay_title)
			_button(footer, "Skip replay", "skip", true)
		"calibration":
			_title("Guest timing", "Pass %d of 3" % (game.calibration_samples.size() + 1))
			_label(body, "Tap when the bar reaches halfway.", 16)
			calibration_meter = _meter(body, 28)
			calibration_meter.min_value = -0.85
			calibration_meter.max_value = 0.85
			_button(footer, "Mark center", "calibrate", true)
	_place_sheet()
	if old_scroll: scroll.set_deferred("scroll_vertical", old_scroll)

func _place_sheet() -> void:
	if not sheet: return
	var margin := 8.0
	var width := minf(size.x - margin * 2, 850 if page in ["courses","setup","golfers"] and _wide_picker() else 490)
	var height := minf(size.y - margin * 2, sheet.get_combined_minimum_size().y + content.get_combined_minimum_size().y)
	if page == "courses":
		height = minf(size.y - margin*2, 460 if _wide_picker() else 805)
	var spare := size.y - height - margin * 2
	var top := margin + spare * 0.5
	var left := (size.x - width) * 0.5
	if page == "replay":
		top = margin + spare
	elif page == "name_entry":
		# Leave room for the phone keyboard under the scorecard.
		top = margin + spare * 0.18
	sheet.position = Vector2(left, top).round()
	sheet.size = Vector2(width, height).round()
	queue_redraw()

func _draw() -> void:
	if not sheet or page == "replay": return
	if game.state not in ["menu", "leaderboard", "name_entry", "calibration", "tour", "tour_recap"]:
		draw_rect(Rect2(Vector2.ZERO, size), Color(DEEP, 0.52))
		return
	var vista: Texture2D = hud.vista
	var source := vista.get_size()
	var extent := source * maxf(size.x / source.x, size.y / source.y)
	draw_texture_rect(vista, Rect2(Vector2((size.x - extent.x) * 0.55, 0), extent), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(DEEP, 0.35))

func _style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style

func _label(parent: Control, value: String, pixels: int, color := CREAM, face: Font = null) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_override("font", face if face else hud.font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _title(kicker: String, title: String) -> void:
	var row := _row(stack)
	stack.move_child(row, 0)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", -2)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(header)
	_label(header, kicker.to_upper(), 11, GOLD, hud.bold)
	var heading := _label(header, title, 31 if page != "replay" else 23, CREAM, hud.display_font)
	heading.add_theme_color_override("font_shadow_color", DEEP)
	heading.add_theme_constant_override("shadow_offset_x", 0)
	heading.add_theme_constant_override("shadow_offset_y", 3)

func _row(parent: Control = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var container := parent if parent else body
	container.add_child(row)
	return row

func _card(parent: Control = null) -> HBoxContainer:
	var card := PanelContainer.new()
	var style := _style(PORTRAIT_BG, 16)
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	card.add_theme_stylebox_override("panel", style)
	var container := parent if parent else body
	container.add_child(card)
	return _row(card)

func _image(parent: Control, texture: Texture2D, diameter: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2.ONE * diameter
	parent.add_child(picture)
	return picture

func _portrait(parent: Control, identity: int, diameter: int) -> Control:
	var picture := GolferPortrait.new(identity, GOLD if identity == game.roster[game.active_slot] else PORTRAIT_BG)
	picture.custom_minimum_size = Vector2.ONE * diameter
	parent.add_child(picture)
	return picture

func _meter(parent: Control, thickness: int) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.custom_minimum_size.y = thickness
	meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter.show_percentage = false
	for part in ["background", "fill"]:
		var style := _style(DEEP if part == "background" else GOLD, thickness)
		style.content_margin_left = 0
		style.content_margin_right = 0
		meter.add_theme_stylebox_override(part, style)
	parent.add_child(meter)
	return meter

func _button(parent: Control, caption: String, action: String, accent := false, light := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 50 if parent == footer else 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", hud.bold)
	button.add_theme_font_size_override("font_size", 17 if parent == footer else 14)
	var fill := GOLD if accent else CREAM if light else CARD
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var color := fill
		if state_name == "hover": color = fill.lightened(0.09)
		elif state_name == "pressed": color = fill.darkened(0.12)
		elif state_name == "disabled": color = MUTED
		var style := _style(color, 25)
		style.content_margin_left = 4
		style.content_margin_right = 4
		style.border_width_top = 2
		style.border_color = color.lightened(0.5 if accent else 0.28)
		style.shadow_color = Color("bd7307") if accent else DEEP
		style.shadow_size = 1
		style.shadow_offset = Vector2(0, 1 if state_name == "pressed" else 3)
		button.add_theme_stylebox_override(state_name, style)
		var ink := INK if accent or light else CREAM
		button.add_theme_color_override("font_color" if state_name == "normal" else "font_" + state_name + "_color", ink)
	button.pressed.connect(_act.bind(action))
	parent.add_child(button)
	targets[action] = button
	return button

func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column

func _options(parent: Control, title: String, captions: Array, prefix: String, values: Array, current: int) -> void:
	var group := _column(parent, 3)
	if title != "": _label(group, title, 13, MUTED, hud.bold)
	var row := _row(group)
	for i in range(values.size()):
		var option := _button(row, captions[i], "%s:%d" % [prefix, values[i]], false, values[i] == current)
		option.custom_minimum_size.y = 44
		if prefix == "mode" or prefix == "trio":
			option.add_theme_font_size_override("font_size", 12 if _wide_picker() or size.x < 350 else 13)

func _wide_picker() -> bool:
	return size.x > size.y and size.x >= 540

func _courses() -> void:
	var picker = hud.course_picker
	var index: int = picker.preview
	var course: Dictionary = Data.COURSES[index]
	var wide := _wide_picker()
	var choices := body
	var details := body
	# Give the map the available height, keeping taps stable as details change.
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	if wide:
		# On short landscapes the map and the list must be visible together.
		var columns := _row()
		columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
		choices = VBoxContainer.new()
		details = VBoxContainer.new()
		for column in [choices, details]:
			column.add_theme_constant_override("separation", 6)
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			columns.add_child(column)
		if size.y >= 370: _label(choices, "Choose a Course", 26, CREAM, hud.display_font)
	elif size.y < 690:
		_label(body, "Choose a Course", 27, CREAM, hud.display_font)
	else:
		_title("Clubhouse", "Choose a Course")
	for start in range(0, Data.COURSES.size(), 2):
		var row := _row(choices)
		for i in range(start, mini(start+2, Data.COURSES.size())):
			var tile := _button(row, Data.COURSES[i].name, "course:%d" % i, index == i)
			tile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tile.add_theme_font_size_override("font_size", 13)
			tile.custom_minimum_size.y = 46 if wide or size.y < 640 else 49
	var location := "%s  ·  Par %d" % [course.location, picker.pars[index]]
	var caption := _label(details, location, 13 if wide or size.x < 350 else 15, CREAM, hud.bold)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if picker.image != null:
		var map := _image(details, picker.image, 0)
		map.custom_minimum_size.y = 124
		map.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var credit := _label(details, picker.CREDIT, 11, MUTED)
		credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not wide and size.y >= 690:
		var description := _label(details, course.description, 13)
		description.add_theme_constant_override("line_spacing", -5)
	if game.mode == game.CLOSEST_TO_PIN:
		_label(choices, "Pin Challenge · %s · %s" % [picker.tee_label(index,0), picker.distances[index][0]], 13, GOLD, hud.bold)
	else:
		_tee_buttons(choices, "coursetees", index, picker.tees)
	_button(footer, "Back", "closecourses")
	var choose := _button(footer, "Select course", "choosecourse", true)
	choose.size_flags_stretch_ratio = 1.7

func _tee_buttons(parent: Control, prefix: String, index: int, selected: int) -> void:
	var row := _row(parent)
	for i in 2:
		var label := "%s\n%s" % [game.tee_name(i), hud.course_picker.tee_summary(index,i)]
		var button := _button(row, label, "%s:%d" % [prefix,i], selected == i)
		button.add_theme_font_size_override("font_size", 12)
		button.custom_minimum_size.y = 51

func _setup() -> void:
	var course: Dictionary = Data.COURSES[game.course_index]
	var wide := _wide_picker()
	var short := size.y < (356 if wide else 600)
	var gap := 5 if short else 10
	var choices := body
	var format := body
	body.add_theme_constant_override("separation", gap)
	if not short: _title("Clubhouse", "Round setup")
	elif not wide or size.y >= 320: _label(body, "Round setup", 27, CREAM, hud.display_font)
	if wide:
		var columns := _row()
		columns.add_theme_constant_override("separation", 14)
		choices = _column(columns, gap)
		format = _column(columns, gap)
	var tee: int = 0 if game.mode == game.CLOSEST_TO_PIN else game.tees
	var title := "%s · %s tees  →" % [course.name, course.tees[tee]]
	var course_button := _button(choices, title, "courses")
	course_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	course_button.add_theme_font_size_override("font_size", 13)
	_options(choices, "Players on this device", ["1", "2", "3", "4"], "players", [1,2,3,4], game.player_count)
	_options(format, "Game", MODES, "mode", [0,1,2], game.mode)
	if game.mode == game.CLOSEST_TO_PIN:
		var pins: Array = game.challenge_holes()
		var last := str(pins[2]+1) + (" with a new pin" if pins.find(pins[2]) != 2 else "")
		_label(format, "Play holes %d, %d and %s. One shot per pin." % [pins[0]+1, pins[1]+1, last], 14, MUTED)
	else:
		_options(format, "" if wide else "Round length", ["3 holes", "9 holes", "18 holes"], "holes", [3,9,18], game.round_length)
		if game.round_length == 3:
			var route := "%s · %d–%d" % [course.trio_name, course.trio[0]+1, course.trio[-1]+1]
			_options(format, "", ["Random 3", route], "trio", [0,1], int(game.amen_corner))
		if game.round_length == 9:
			_options(format, "", ["Front nine", "Back nine"], "nine", [0,1], game.nine_side)
	var roster := _button(choices, "Choose golfers  →\n" + hud.clubhouse.roster_summary(), "golfers")
	roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	roster.add_theme_font_size_override("font_size", 13)
	roster.custom_minimum_size.y = 46 if short else 54
	_button(footer, "Back", "home")
	var play := _button(footer, "Play round  →", "play", true)
	play.size_flags_stretch_ratio = 1.7

func _profile(identity: int, show_carry: bool, parent: Control = null) -> void:
	var hero := _card(parent)
	_portrait(hero, identity, 56 if show_carry else 84)
	var bio := VBoxContainer.new()
	bio.add_theme_constant_override("separation", 1)
	bio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio.alignment = BoxContainer.ALIGNMENT_CENTER
	hero.add_child(bio)
	_label(bio, Data.GOLFERS[identity][0], 24, CREAM, hud.display_font)
	_label(bio, Data.GOLFER_PROFILES[identity].archetype, 14, GOLD, hud.bold)
	if show_carry:
		_label(bio, "Driver %d yd · 7 iron %d yd" % [roundi(Data.golfer_carry(identity, 0)), roundi(Data.golfer_carry(identity, 6))], 13, MUTED)

func _golfer_button(row: Control, identity: int, selected: bool) -> void:
	var first_name: String = Data.GOLFERS[identity][0].get_slice(" ", 0)
	var tile := _button(row, first_name, "golfer:%d" % identity, selected)
	var height := 64 if _wide_picker() else 76 if size.y < 830 else 84
	tile.custom_minimum_size.y = height
	tile.add_theme_font_size_override("font_size", 12)
	for state_name in ["normal", "hover", "pressed"]:
		var style := tile.get_theme_stylebox(state_name) as StyleBoxFlat
		style.set_corner_radius_all(14)
		style.set_border_width_all(2)
		style.border_color = GOLD if selected else CARD.lightened(0.18)
		style.content_margin_top = height - 29
		if not selected and state_name == "normal": style.bg_color = PORTRAIT_BG
	var picture := _portrait(tile, identity, 0)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_top = 6
	picture.offset_left = 5
	picture.offset_right = -5
	picture.offset_bottom = -24

func _golfers() -> void:
	var wide := _wide_picker()
	var compact := size.y < (360 if wide else 830)
	var grid := body
	var info := body
	body.add_theme_constant_override("separation", 7)
	if not wide:
		if compact and not hud.just_unlocked: _label(body, "Choose golfers", 27, CREAM, hud.display_font)
		else: _title("Secret golfer unlocked" if hud.just_unlocked else "Clubhouse", "Choose golfers")
	else:
		var columns := _row()
		columns.add_theme_constant_override("separation", 12)
		grid = _column(columns, 6)
		info = _column(columns, 5)
	_options(info if wide else grid, "Players on this device", ["1", "2", "3", "4"], "players", [1,2,3,4], game.player_count)
	if game.player_count > 1:
		var slots := _row(grid)
		for i in game.player_count:
			var label := "P%d" % (i+1) if game.player_count > 2 else "Player %d" % (i+1)
			_button(slots, label, "slot:%d" % i, game.active_slot == i)
	elif wide and not compact:
		_label(grid, "Choose golfers", 27, CREAM, hud.display_font)
	var selected: int = game.roster[game.active_slot]
	var profile: Dictionary = Data.GOLFER_PROFILES[selected]
	for i in range(0, Data.BENGAL, 4):
		var row := _row(grid)
		for j in range(i, mini(i + 4, Data.BENGAL)):
			_golfer_button(row, j, selected == j)
	if game.bengal_unlocked:
		var secret := _button(grid, "Bengal Benedict", "golfer:%d" % Data.BENGAL, selected == Data.BENGAL)
		secret.custom_minimum_size.y = 50
		secret.draw.connect(func():
			hud.portrait(Vector2(27,25),21,Data.BENGAL,CREAM if selected == Data.BENGAL else GOLD,secret)
		)
	_profile(selected, true, info)
	var stats := _column(info, 0 if compact else 2)
	for i in range(Data.STAT_NAMES.size()):
		var row := _row(stats)
		var rating := Data.golfer_rating(selected, i)
		var stat := VBoxContainer.new()
		stat.custom_minimum_size.x = 92 if wide else 140
		# Tighten the two lines within a rating, keeping the five bars distinct.
		stat.add_theme_constant_override("separation", -5 if compact else -1)
		row.add_child(stat)
		_label(stat, Data.STAT_NAMES[i], 13, CREAM, hud.bold)
		if not wide: _label(stat, Data.STAT_HINTS[i], 11, MUTED)
		var meter := _meter(row, 9)
		meter.max_value = 10
		meter.value = rating
		var score := _label(row, "%d/10" % rating, 13, GOLD, hud.bold)
		score.custom_minimum_size.x = 42
		score.size_flags_horizontal = Control.SIZE_SHRINK_END
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(info, " ".join(profile.notes), 13, MUTED)
	_button(footer, "Done", hud.clubhouse.golfer_back, true)

func _name_entry() -> void:
	_title("Player %d of %d" % [game.name_entry_index + 1, game.player_count], "Sign the Scorecard")
	_profile(game.roster[game.name_entry_index], false)
	_label(body, "Scorecard name · 1–5 letters", 14, MUTED, hud.bold)
	var field := LineEdit.new()
	field.text = game.name_entry_value
	field.max_length = 5
	field.select_all_on_focus = true
	field.custom_minimum_size.y = 54
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_font_override("font", hud.bold)
	field.add_theme_font_size_override("font_size", 23)
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("caret_color", INK)
	field.add_theme_color_override("selection_color", GOLD)
	field.add_theme_color_override("font_selected_color", DEEP)
	field.add_theme_stylebox_override("normal", _style(CREAM, 16))
	var outline := _style(Color.TRANSPARENT, 16)
	outline.set_border_width_all(3)
	outline.border_color = GOLD
	field.add_theme_stylebox_override("focus", outline)
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	body.add_child(field)
	targets["name"] = field
	_button(footer, "Back", "cancelname")
	var confirm := _button(footer, "Continue  →", "confirmname", true)
	confirm.size_flags_stretch_ratio = 1.6
	confirm.disabled = field.text.is_empty()
	field.text_changed.connect(func(value: String):
		var cleaned := ""
		for letter in value.to_upper():
			if letter >= "A" and letter <= "Z": cleaned += letter
		if field.text != cleaned:
			var caret := field.caret_column
			field.text = cleaned
			field.caret_column = mini(caret, cleaned.length())
		game.name_entry_value = cleaned
		confirm.disabled = cleaned.is_empty())
	field.text_submitted.connect(func(_value: String): _act("confirmname"))

func _help() -> void:
	_title("Field guide", "How to Swing")
	for entry in [
		["Line it up", "Drag across the fairway to turn toward your target. Open Map and tap a spot to set aim and power."],
		["Choose a club", "Tap the current club to open your bag. Compare distances before making your selection."],
		["Plan the shot", "Tap or drag the power bar. The dots estimate clean carry or putt break. Leave room for trees and rollout."],
		["Time it", "Power pauses at your mark, then keeps climbing. Past 100% you lose contact. Free removes the pause."],
		["Make the swing", "Hold Swing to build power. Lift when the contact needle is near the center. Slide off the button to cancel."],
		["Shape the shot", "Slide sideways within Swing for a draw or fade. Use 4× to speed up a local shot after impact."],
		["Breakfast Ball", "Tap Breakfast Ball after your opening drive for a free retry. That round won’t count toward club records."],
		["Practice medals", "Finish inside the gold ring to build a streak. For gold, sink the putt, chip within 3 ft or pitch within 6 ft."],
		["Read the lie", "Putts use feet. Other clubs show yards. Rough, sand and wind affect the shot."]
	]:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", 2)
		body.add_child(section)
		_label(section, entry[0], 17, GOLD, hud.bold)
		_label(section, entry[1], 15)
	_button(footer, "Got it", "closehelp", true)

func _settings() -> void:
	_title(Data.COURSES[game.course_index].name, "Settings")
	if game.mode != 2:
		_tee_buttons(body, "tees", game.course_index, game.tees)
	else: _label(body, "Pin Challenge uses championship tees.", 16)
	_button(body, "Sound on" if game.sound_enabled else "Sound off", "sound", game.sound_enabled)
	_button(footer, "Done", "closesettings", true)

func _pause() -> void:
	_title("Round paused", "Coffee Break")
	if game.focus_paused: _label(body, "Paused when you left the game.", 15, MUTED)
	if game.tour.active:
		_button(body, "Tour stops", "tour")
		_button(body, "Retry stop", "tour_retry")
	_button(body, "How to swing", "help")
	_button(body, "Send feedback", "feedback")
	var leave := _button(body, "Clubhouse" if game.tour.active else "End round", "menu")
	leave.add_theme_color_override("font_color", PEACH)
	_button(footer, "Back to the fairway", "resume", true)

func _records() -> void:
	_title(Data.COURSES[game.course_index].name, "Club Records")
	_tee_buttons(body, "recordtees", game.course_index, game.record_tees)
	record_labels.clear()
	for entry in RECORDS:
		var row := _card()
		row.custom_minimum_size.y = 36
		_label(row, entry[0], 14, CREAM, hud.bold)
		var value := _label(row, "", 14, GOLD, hud.bold)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		record_labels.append(value)
	record_status = _label(body, "", 14, MUTED)
	_refresh_records()
	_button(footer, "Back to clubhouse", "closeleaderboard", true)

func _refresh_records() -> void:
	var book: Dictionary = game.shared_records.book(game.record_tees)
	for i in range(RECORDS.size()):
		var entry: Array = RECORDS[i]
		var record: Dictionary = book[entry[1]]
		var value := "—" if record.name == "-----" else "%s  ·  %d%s" % [record.name, roundi(record.value), entry[2]]
		record_labels[i].text = value
	record_status.text = game.shared_records.status

func _scores() -> void:
	var finished: bool = game.state == "finished"
	_title("%s · %s" % [Data.COURSES[game.course_index].name, MODES[game.mode]], "Final Results" if finished else "Scorecard")
	_label(body, hud.course_picker.tee_label(game.course_index,game.round_tees), 14, MUTED, hud.bold)
	if finished: _label(body, game.winners_text(), 18, GOLD, hud.bold)
	elif game.hole_done: _label(body, game.hole_message, 16, GOLD)
	for i in range(game.players.size()):
		var player: Dictionary = game.players[i]
		var total := "%d pts" % game.total_score(i) if game.mode == 2 else "%d skins" % player.skins if game.mode == 1 else "%d strokes · %s" % [game.total_score(i), game.relative_score(i)]
		var summary := _card()
		_portrait(summary, player.golfer, 40)
		_label(summary, player.tag, 15, Data.SEAT_COLORS[i], hud.bold)
		var result := _label(summary, total, 15, CREAM, hud.bold)
		result.size_flags_stretch_ratio = 2.5
		result.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var header := _row()
	_cell(header, "Hole / Par", GOLD)
	for p in game.players: _cell(header, p.tag, GOLD)
	for i in range(game.round_holes.size()):
		var row := _row()
		var hole: int = game.round_holes[i]
		var hole_label := "%d / %d\n%d yd" % [hole+1, Data.holes(game.course_index)[hole][1],
			Data.hole_yards(hole,game.round_tees,game.course_index)]
		if game.round_holes.find(hole) != i: hole_label += "\nPin 2"
		_cell(row, hole_label, MUTED)
		for p in game.players:
			var value := str(p.scores[i]) if i < p.scores.size() else "—"
			if game.mode == 2 and i < p.challenge_results.size():
				var shot: Dictionary = p.challenge_results[i]
				value = "Ace" if shot.holed else "%.1f ft" % shot.feet if shot.valid else "Miss"
				value += "\n%d pts" % shot.points
			_cell(row, value, CREAM)
	if game.players.any(func(p): return p.breakfast_used): _label(body, "Breakfast Ball used · Round excluded from club records.", 13, MUTED)
	if finished:
		if Donations.eligible(game):
			_button(body, "Donate", "donate")
			if hud.donation_message != "": _label(body, hud.donation_message, 13)
		if game.online.active:
			if game.online.pending: _label(footer, "Syncing room…", 14)
			elif game.online.seat == 0: _button(footer, "Rematch", "rematch", true)
			else: _label(footer, "The host can start a rematch.", 14)
		else:
			if game.mode == 2: _button(body, "Play again", "retrychallenge")
			_button(footer, "Back to clubhouse", "menu", true)
	elif game.online.active and not game.can_control_turn():
		_label(footer, "Waiting for %s" % game.players[game.player_index].tag, 15, GOLD)
	else:
		var caption := "Back to play"
		if game.hole_done: caption = "Final results" if game.round_position + 1 >= game.round_length else "Next tee"
		_button(footer, caption, "next", true)

func _cell(row: Control, value: String, color: Color) -> void:
	var label := _label(row, value, 14, color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _act(action: String) -> void:
	match action:
		"skip": game.end_replay()
		"calibrate": game.record_calibration_sample()
		_: hud._action(action)
	revision = "#"
	call_deferred("sync")

func visible_targets() -> Dictionary:
	var result := {}
	if not is_visible_in_tree() or not sheet: return result
	for action in targets:
		var control: Control = targets[action]
		var bounds := control.get_global_rect().intersection(get_global_rect())
		if scroll.is_ancestor_of(control): bounds = bounds.intersection(scroll.get_global_rect())
		if bounds.size.x >= 1 and bounds.size.y >= 12:
			result[action] = [bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y]
	return result
