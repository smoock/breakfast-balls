extends Control

var game: Node
var storage_path: String="user://player_feedback_v1.json"
var endpoint: String="https://breakfast-balls.vercel.app/api/feedback"
var pending: Array=[]
var receipts: Array=[]
var request: HTTPRequest
var busy: bool=false
var request_kind: String=""
var retry_in: float=0.0
var snapshot: Dictionary={}
var category: OptionButton
var title_input: LineEdit
var description: TextEdit
var status_label: Label
var history_label: Label
var submit_button: Button
var captured_state: String=""
var status_index: int=0
var form_panel: PanelContainer
var form_scroll: ScrollContainer
var form_layout_mobile := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	z_index=100
	var shade:=ColorRect.new(); shade.color=Color(0.02,0.08,0.05,0.87)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(shade)
	var panel:=PanelContainer.new(); panel.position=Vector2(280,60); panel.size=Vector2(720,680)
	var style:=StyleBoxFlat.new(); style.bg_color=Color("f5efd9"); style.set_corner_radius_all(18)
	style.content_margin_left=30; style.content_margin_right=30; style.content_margin_top=24; style.content_margin_bottom=24
	panel.add_theme_stylebox_override("panel",style); add_child(panel)
	form_panel = panel
	var column:=VBoxContainer.new(); column.add_theme_constant_override("separation",10); panel.add_child(column)
	var heading:=Label.new(); heading.text="Help shape the next round."; heading.add_theme_font_size_override("font_size",28); heading.add_theme_color_override("font_color",Color("173d33")); column.add_child(heading)
	var hint:=Label.new(); hint.text="Report a bug or share an idea. Every suggestion is reviewed by the creator."; hint.add_theme_font_size_override("font_size",14); hint.add_theme_color_override("font_color",Color("496458")); column.add_child(hint)
	category=OptionButton.new(); category.name="Category"; category.add_item("Bug"); category.add_item("Suggestion"); category.add_item("Other"); column.add_child(category)
	title_input=LineEdit.new(); title_input.name="FeedbackTitle"; title_input.placeholder_text="A short title"; title_input.max_length=120; column.add_child(title_input)
	description=TextEdit.new(); description.name="FeedbackDescription"; description.placeholder_text="What happened? What would you like to change?"; description.custom_minimum_size=Vector2(0,190); description.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY; column.add_child(description)
	var privacy:=Label.new(); privacy.text="Includes game version, platform, hole and shot context. No player names or room tokens.\nPlease leave out passwords and personal information."; privacy.add_theme_font_size_override("font_size",12); privacy.add_theme_color_override("font_color",Color("496458")); column.add_child(privacy)
	status_label=Label.new(); status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; status_label.custom_minimum_size.y=40; status_label.add_theme_color_override("font_color",Color("173d33")); column.add_child(status_label)
	history_label=Label.new(); history_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; history_label.custom_minimum_size.y=90; history_label.add_theme_font_size_override("font_size",13); history_label.add_theme_color_override("font_color",Color("496458")); column.add_child(history_label)
	var row:=HBoxContainer.new(); column.add_child(row)
	submit_button=Button.new(); submit_button.name="SendFeedback"; submit_button.text="Send feedback"; submit_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL; submit_button.pressed.connect(submit); row.add_child(submit_button)
	var close:=Button.new(); close.name="CloseFeedback"; close.text="Back to game"; close.pressed.connect(close_form); row.add_child(close)
	for control in [category,title_input,description,submit_button,close]:
		var field_style:=StyleBoxFlat.new(); field_style.bg_color=Color("fffdf5"); field_style.border_color=Color("9caf9a"); field_style.set_border_width_all(1); field_style.set_corner_radius_all(7)
		field_style.content_margin_left=12; field_style.content_margin_right=12; field_style.content_margin_top=8; field_style.content_margin_bottom=8
		if control==submit_button: field_style.bg_color=Color("eec66c"); field_style.border_color=Color("eec66c")
		control.add_theme_stylebox_override("normal",field_style)
		control.add_theme_stylebox_override("hover",field_style)
		control.add_theme_stylebox_override("pressed",field_style)
		control.add_theme_color_override("font_color",Color("173d33"))
		control.add_theme_color_override("font_hover_color",Color("173d33"))
		control.add_theme_color_override("font_pressed_color",Color("173d33"))
		control.add_theme_color_override("font_focus_color",Color("173d33"))
		control.add_theme_color_override("font_placeholder_color",Color("65735c"))
		control.add_theme_color_override("caret_color",Color("173d33"))
		var focus:=StyleBoxFlat.new(); focus.bg_color=Color.TRANSPARENT; focus.border_color=Color("b1892b"); focus.set_border_width_all(2); focus.set_corner_radius_all(7)
		control.add_theme_stylebox_override("focus",focus)
	for label in [heading, hint, privacy]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form_scroll = ScrollContainer.new()
	form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	form_scroll.scroll_deadzone = 7
	form_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	form_scroll.hide()
	add_child(form_scroll)
	resized.connect(_layout_form.call_deferred)
	_layout_form()
	request=HTTPRequest.new(); request.timeout=12; add_child(request); request.request_completed.connect(_completed)
	if OS.has_feature("web"):
		endpoint=str(JavaScriptBridge.get_interface("location").origin)+"/api/feedback"
	if FileAccess.file_exists(storage_path):
		var file:=FileAccess.open(storage_path,FileAccess.READ)
		var saved=JSON.parse_string(file.get_as_text()) if file else null
		if saved is Dictionary:
			if saved.get("pending") is Array: pending=saved.pending.slice(0,20)
			if saved.get("receipts") is Array: receipts=saved.receipts.slice(0,20)
	hide()

func _layout_form() -> void:
	if not is_instance_valid(form_panel): return
	var mobile: bool = game.hud.mobile_layout
	if mobile != form_layout_mobile:
		form_layout_mobile = mobile
		form_scroll.visible = mobile
		form_panel.reparent(form_scroll if mobile else self)
		form_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if mobile:
			form_panel.custom_minimum_size = Vector2.ZERO
			var style := form_panel.get_theme_stylebox("panel") as StyleBoxFlat
			style.content_margin_left = 14
			style.content_margin_right = 14
		else:
			var style := form_panel.get_theme_stylebox("panel") as StyleBoxFlat
			style.content_margin_left = 30
			style.content_margin_right = 30
			form_panel.position = Vector2(280,60)
			form_panel.size = Vector2(720,680)

func open_form() -> void:
	if visible: return
	snapshot={"build":str(ProjectSettings.get_setting("application/config/version","development")),"platform":OS.get_name(),"state":game.state,
		"mode":game.mode,"hole":game.hole_index+1,"club":game.club,"shot_style":game.shot_style,"input_style":game.input_style,
		"tees":game.round_tees,"practice":game.practice_active,"online":game.online.active,"ball":[game.ball_pos.x,game.ball_pos.y,game.ball_pos.z]}
	game.cancel_swing_input()
	captured_state=game.state
	game.pause_play()
	_layout_form()
	show()
	if form_layout_mobile: form_scroll.scroll_vertical = 0
	else: title_input.grab_focus()
	status_label.text=""; _history()
	status_index=0
	if not busy and pending.is_empty() and not receipts.is_empty() and not game.qa_mode and DisplayServer.get_name()!="headless": _send_status()

func close_form() -> void:
	hide(); game.cancel_swing_input()
	if captured_state!="pause" and game.state=="pause": game.resume_play()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		close_form(); get_viewport().set_input_as_handled()

func submit() -> void:
	var title: String=title_input.text.strip_edges()
	var details: String=description.text.strip_edges()
	if title.length()<3 or details.length()<10 or details.length()>4000:
		status_label.text="Add a title (3–120 characters) and details (10–4,000 characters)."; return
	if pending.size()>=20:
		status_label.text="There are 20 reports waiting to send. Reconnect before adding more."; return
	var receipt: String=Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(32)).replace("+","-").replace("/","_").replace("=","")
	pending.append({"op":"submit","id":Crypto.new().generate_random_bytes(16).hex_encode(),"receipt":receipt,"kind":["bug","suggestion","other"][category.selected],"title":title,"description":details,"context":snapshot.duplicate(true)})
	_save(); title_input.text=""; description.text=""; status_label.text="Saved on this device. Sending…"; retry_in=0; _history()
	if not busy: _send_next()

func _process(delta: float) -> void:
	if busy or pending.is_empty() or game.qa_mode or DisplayServer.get_name()=="headless": return
	retry_in=maxf(0,retry_in-delta)
	if retry_in<=0: _send_next()

func _send_next() -> void:
	if pending.is_empty() or busy or game.qa_mode or DisplayServer.get_name()=="headless": return
	request_kind="submit"; _send(pending[0])

func _send_status() -> void:
	request_kind="status"; _send({"op":"status","id":receipts[status_index].id,"receipt":receipts[status_index].receipt})

func _send(payload: Dictionary) -> void:
	busy=true
	var error: Error=request.request(endpoint,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if error!=OK: _failed()

func _failed() -> void:
	busy=false; retry_in=60
	status_label.text="Not sent yet. Saved here and will retry when connected." if request_kind=="submit" else "Could not refresh status. Showing the last saved update."

func _completed(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		_failed()
		if code==429: retry_in=3600; status_label.text="Submission limit reached. Saved here; retrying later."
		if code in [400,409,413] and request_kind=="submit":
			var rejected: Dictionary=pending.pop_front(); rejected["status"]="not_sent"; receipts.push_front(rejected); _save(); _history()
			status_label.text="This report could not be accepted. Please check the text and send a new report."
		return
	var value=JSON.parse_string(body.get_string_from_utf8())
	if not value is Dictionary or not value.has("id") or not value.has("status"): _failed(); return
	busy=false; retry_in=0
	if request_kind=="submit":
		var sent: Dictionary=pending.pop_front(); receipts.push_front({"id":sent.id,"receipt":sent.receipt,"title":sent.title,"status":value.status})
		receipts=receipts.slice(0,20); status_label.text="Thanks! Your feedback is in the review inbox."
	else:
		for receipt in receipts:
			if receipt.id==value.id: receipt["status"]=value.status; receipt["release"]=value.get("release","")
	_save(); _history()
	if request_kind=="status" and visible and pending.is_empty():
		status_index+=1
		if status_index<mini(3,receipts.size()): _send_status()

func _history() -> void:
	var lines: Array=["YOUR RECENT FEEDBACK"]
	if not pending.is_empty(): lines.append("%d saved report(s) waiting to send"%pending.size())
	for receipt in receipts.slice(0,3):
		lines.append(str(receipt.title).left(55)+" · "+str(receipt.status).replace("_"," ")+(" · "+str(receipt.release) if receipt.get("release") else ""))
	if lines.size()==1: lines.append("Your submissions and status will appear here.")
	history_label.text="\n".join(lines)

func _save() -> void:
	var file:=FileAccess.open(storage_path,FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({"pending":pending,"receipts":receipts}))
