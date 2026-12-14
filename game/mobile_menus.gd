extends Control
## Phone clubhouse and between-shot screens. The scroll area leaves the primary
## action reachable on short landscape screens and when the keyboard is open.
const Data = preload("res://game/data.gd")
const Donations = preload("res://game/donations.gd")
const INK := Color("#173d33")
const CARD := Color("#214a3c")
const CREAM := Color("#f5efd9")
const GOLD := Color("#eec66c")
const MUTED := Color("#c3d3c4")
const MODES := ["Stroke Play", "Skins", "Pin Challenge"]
const RECORDS := [
	["Holes in one", "hole_in_ones", ""], ["Longest drive", "longest_drive", " yd"],
	["Front nine", "front_nine", ""], ["Back nine", "back_nine", ""], ["Full course", "course_total", ""]
]

var hud: Control
var game: Node
var subpage := ""
var page := ""
var revision := ""
var sheet: PanelContainer
var stack: VBoxContainer
var scroll: ScrollContainer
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
	if game.state == "menu": return subpage if subpage != "" else "home"
	return "" if game.state in ["aim", "flight", "result"] else game.state

func sync() -> void:
	if page == "calibration" and is_instance_valid(calibration_meter):
		calibration_meter.value = game.calibration_meter()
	if game.state != "menu": subpage = ""
	var screen := _screen()
	visible = screen != ""
	if screen == "":
		page = ""
		return
	var stamp := ""
	match screen:
		"name_entry": stamp = str(game.name_entry_index)
		"leaderboard": stamp = str([game.record_tees, game.shared_records.status, game.shared_records.books])
		"scorecard", "finished": stamp = str([game.online.revision, game.can_control_turn()])
		"calibration": stamp = str([game.calibration_player, game.calibration_samples.size()])
	if screen == page and stamp == revision: return
	# A server response can arrive between finger-down and finger-up. Update
	# the record values in place so the Back button keeps the active press.
	if screen == "leaderboard" and page == screen and revision != "#":
		revision = stamp
		_refresh_records()
		return
	var old_scroll := scroll.scroll_vertical if scroll and screen == page else 0
	page = screen
	revision = stamp
	if sheet:
		remove_child(sheet)
		sheet.queue_free()
	targets.clear()
	sheet = PanelContainer.new()
	add_child(sheet)
	sheet.minimum_size_changed.connect(_place_sheet, CONNECT_DEFERRED)
	var panel_style := _style(Color(0.055, 0.16, 0.12, 0.96), 0)
	panel_style.border_width_top = 2
	panel_style.border_color = GOLD
	panel_style.content_margin_top = 8
	panel_style.content_margin_bottom = 8
	sheet.add_theme_stylebox_override("panel", panel_style)
	stack = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	sheet.add_child(stack)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.scroll_deadzone = 7
	stack.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	footer = HBoxContainer.new()
	stack.add_child(footer)
	match page:
		"home": _home()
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
			calibration_meter = ProgressBar.new()
			calibration_meter.min_value = -0.85
			calibration_meter.max_value = 0.85
			calibration_meter.custom_minimum_size.y = 28
			calibration_meter.show_percentage = false
			body.add_child(calibration_meter)
			_button(footer, "Mark center", "calibrate", true)
	_place_sheet()
	if old_scroll: scroll.set_deferred("scroll_vertical", old_scroll)

func _place_sheet() -> void:
	if not sheet: return
	var width := minf(size.x, 530)
	var top := 0.0
	var left := (size.x - width) * 0.5
	if page == "home":
		if size.x > size.y * 1.3:
			width = clampf(size.x * 0.52, 295, 490)
			left = 0
		else:
			top = clampf(size.y - 558, 0, size.y * 0.32)
	elif page == "replay":
		top = maxf(0, size.y - 168)
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.offset_left = left
	sheet.offset_right = left + width - size.x
	sheet.offset_top = top
	sheet.offset_bottom = 0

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
	label.add_theme_font_override("font", face if face else hud.font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _title(kicker: String, title: String) -> void:
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 0)
	stack.add_child(header)
	stack.move_child(header, 0)
	_label(header, kicker.to_upper(), 11, GOLD, hud.bold)
	_label(header, title, 26, CREAM, hud.serif)

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	return row

func _button(parent: Control, caption: String, action: String, accent := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", hud.bold)
	button.add_theme_font_size_override("font_size", 14)
	var fill := GOLD if accent else CARD
	for state_name in ["normal", "hover", "pressed"]:
		var style := _style(fill if state_name == "normal" else fill.lightened(0.09), 7)
		style.content_margin_left = 4
		style.content_margin_right = 4
		button.add_theme_stylebox_override(state_name, style)
		button.add_theme_color_override("font_color" if state_name == "normal" else "font_" + state_name + "_color", INK if accent else CREAM)
	button.pressed.connect(_act.bind(action))
	parent.add_child(button)
	targets[action] = button
	return button

func _options(title: String, captions: Array, prefix: String, values: Array, current: int) -> void:
	_label(body, title, 13, MUTED, hud.bold)
	var row := _row()
	for i in range(values.size()):
		_button(row, captions[i], "%s:%d" % [prefix, values[i]], values[i] == current)

func _home() -> void:
	_title("The Early Bird Golf Club", "Breakfast Balls.")
	_label(body, "Magnolia Pines", 22, CREAM, hud.serif)
	var routing := "%d holes" % (3 if game.mode == 2 else game.round_length)
	if game.mode != 2 and game.round_length == 3 and game.amen_corner: routing="Amen Corner"
	_label(body, "%s · %s · %d %s" % [MODES[game.mode], routing, game.player_count, "golfer" if game.player_count == 1 else "golfers"], 15, MUTED)
	_button(body, "Set up round", "setup")
	_button(body, "Short-game practice", "practice")
	var row := _row()
	_button(row, "How to swing", "help")
	_button(row, "Settings", "settings")
	_button(body, "Leaderboard", "leaderboard")
	row = _row()
	_button(row, "Send feedback", "feedback")
	_button(row, "Donate", "donate")
	if hud.donation_message != "": _label(body, hud.donation_message, 13, MUTED)
	_button(footer, "Let's golf  →", "play", true)

func _setup() -> void:
	_title("Clubhouse", "Set up round")
	_options("Golfers on this device", ["1", "2", "3", "4"], "players", [1,2,3,4], game.player_count)
	_options("Game", MODES, "mode", [0,1,2], game.mode)
	if game.mode == 2:
		_label(body, "Play holes 6, 12 and 16. Each golfer gets one shot at each pin.", 15, MUTED)
	else:
		_options("Holes", ["3", "9", "18"], "holes", [3,9,18], game.round_length)
		if game.round_length == 3:
			_options("Three-hole route", ["Random 3", "Amen Corner"], "trio", [0,1], int(game.amen_corner))
		if game.round_length == 9:
			_options("Starting nine", ["Front nine", "Back nine"], "nine", [0,1], game.nine_side)
	_button(body, "Choose golfers", "golfers")
	for i in range(game.player_count):
		_label(body, "P%d   %s" % [i + 1, Data.GOLFERS[game.roster[i]][0]], 15)
	_button(footer, "Done", "home", true)

func _golfers() -> void:
	_title("Round setup", "Choose golfers")
	var slots := _row()
	for i in range(game.player_count):
		_button(slots, "P%d" % (i + 1), "slot:%d" % i, game.active_slot == i)
	var selected: int = game.roster[game.active_slot]
	var profile: Dictionary = Data.GOLFER_PROFILES[selected]
	var hero := _row()
	var portrait := TextureRect.new()
	portrait.texture = load("res://game/assets/portraits/golfer-%d.png" % selected)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(76, 76)
	hero.add_child(portrait)
	var bio := VBoxContainer.new()
	bio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(bio)
	_label(bio, Data.GOLFERS[selected][0], 20, CREAM, hud.serif)
	_label(bio, profile.archetype, 14, GOLD)
	for i in range(0, Data.GOLFERS.size(), 2):
		var row := _row()
		for j in range(i, i + 2):
			_button(row, Data.GOLFERS[j][0], "golfer:%d" % j, selected == j)
	_label(body, "Driver %d yd · 7 iron %d yd" % [roundi(Data.golfer_carry(selected, 0)), roundi(Data.golfer_carry(selected, 6))], 16)
	for i in range(Data.STAT_NAMES.size()):
		_label(body, "%s   %d/10   ·   %s" % [Data.STAT_NAMES[i], Data.golfer_rating(selected,i), Data.STAT_HINTS[i]], 14, MUTED)
	_button(footer, "Done", "setup", true)

func _name_entry() -> void:
	_title("Player %d of %d" % [game.name_entry_index + 1, game.player_count], "Sign the scorecard")
	_label(body, "Scorecard name · 1–5 letters", 15, MUTED)
	var field := LineEdit.new()
	field.text = game.name_entry_value
	field.max_length = 5
	field.select_all_on_focus = true
	field.custom_minimum_size.y = 48
	field.add_theme_font_size_override("font_size", 20)
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	body.add_child(field)
	targets["name"] = field
	var confirm := _button(footer, "Continue  →", "confirmname", true)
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
	_button(body, "Back to clubhouse", "menu")

func _help() -> void:
	_title("Field guide", "How to swing")
	for entry in [
		["Line it up", "Drag across the fairway to turn toward your target. Open Map and tap a spot to set aim and power."],
		["Choose a club", "Tap the current club to open your bag. Compare distances before making your selection."],
		["Plan the shot", "Tap or drag the power bar. The dots estimate clean carry or putt break. Leave room for trees and rollout."],
		["Time it", "Power pauses at your mark, then keeps climbing. Past 100% you lose contact. Free removes the pause."],
		["Make the swing", "Hold Swing to build power. Lift when the contact needle is near the center. Slide off the button to cancel."],
		["Shape the shot", "Slide sideways within Swing for a draw or fade. Use 4× to speed up a local shot after impact."],
		["Practice medals", "Finish inside the gold ring to build a streak. For gold, sink the putt, chip within 3 ft or pitch within 6 ft."],
		["Read the lie", "Putts use feet. Other clubs show yards. Rough, sand and wind affect the shot."]
	]:
		_label(body, entry[0], 17, GOLD, hud.bold)
		_label(body, entry[1], 16)
	_button(footer, "Got it", "closehelp", true)

func _settings() -> void:
	_title("Clubhouse", "Settings")
	if game.mode != 2:
		_options("Tees", ["Championship", "Club tees"], "tees", [0,1], game.tees)
	else: _label(body, "Pin Challenge uses championship tees.", 16)
	_button(body, "Sound on" if game.sound_enabled else "Sound off", "sound", game.sound_enabled)
	_button(footer, "Done", "closesettings", true)

func _pause() -> void:
	_title("Round paused", "Coffee break.")
	if game.focus_paused: _label(body, "Paused when you left the game.", 15, MUTED)
	_button(body, "How to swing", "help")
	_button(body, "Send feedback", "feedback")
	_button(body, "End round", "menu")
	_button(footer, "Back to the fairway", "resume", true)

func _records() -> void:
	_title("Magnolia Pines", "Club records")
	_options("Tees", ["Championship", "Club tees"], "recordtees", [0,1], game.record_tees)
	record_labels.clear()
	for entry in RECORDS: record_labels.append(_label(body, "", 16))
	record_status = _label(body, "", 14, MUTED)
	_refresh_records()
	_button(footer, "Back to clubhouse", "closeleaderboard", true)

func _refresh_records() -> void:
	var book: Dictionary = game.shared_records.book(game.record_tees)
	for i in range(RECORDS.size()):
		var entry: Array = RECORDS[i]
		var record: Dictionary = book[entry[1]]
		var value := "—" if record.name == "-----" else "%s  ·  %d%s" % [record.name, roundi(record.value), entry[2]]
		record_labels[i].text = "%s     %s" % [entry[0], value]
	record_status.text = game.shared_records.status

func _scores() -> void:
	var finished: bool = game.state == "finished"
	_title(MODES[game.mode], "Final results" if finished else "Scorecard")
	if finished: _label(body, game.winners_text(), 18, GOLD, hud.bold)
	elif game.hole_done: _label(body, game.hole_message, 16, GOLD)
	for i in range(game.players.size()):
		var player: Dictionary = game.players[i]
		var total := "%d pts" % game.total_score(i) if game.mode == 2 else "%d skins" % player.skins if game.mode == 1 else "%d strokes · %s" % [game.total_score(i), game.relative_score(i)]
		_label(body, "%s   %s" % [player.tag, total], 16, CREAM, hud.bold)
	var header := _row()
	_cell(header, "Hole / Par", GOLD)
	for p in game.players: _cell(header, p.tag, GOLD)
	for i in range(game.round_holes.size()):
		var row := _row()
		var hole: int = game.round_holes[i]
		_cell(row, "%d / %d" % [hole + 1, Data.HOLES[hole][1]], MUTED)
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
		if game.online.active: _label(footer, "Leave the room above to play again.", 14)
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
		"setup", "golfers": subpage = action
		"home": subpage = ""
		"donate": hud.donation_message = Donations.open_checkout(game)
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
