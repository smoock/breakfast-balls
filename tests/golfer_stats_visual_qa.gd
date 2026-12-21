extends SceneTree

const Main=preload("res://game/main.gd")
var game: Node3D
var failures: int=0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok: failures+=1; printerr("FAIL: "+label)

func click_action(action: String) -> void:
	game.hud.queue_redraw(); await process_frame; await process_frame
	for button in game.hud.buttons:
		if button[1]!=action: continue
		var event:=InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT
		event.position=button[0].get_center(); event.pressed=true; Input.parse_input_event(event)
		await process_frame; event=event.duplicate(); event.pressed=false; Input.parse_input_event(event)
		await process_frame; return
	check(false,"available button: "+action)

func key(code: Key, pressed: bool=true) -> void:
	var event:=InputEventKey.new(); event.keycode=code; event.pressed=pressed
	Input.parse_input_event(event); await process_frame

func capture(label: String) -> void:
	game._process(0); game._update_camera(1,true); game.hud.queue_redraw()
	await process_frame; await process_frame; await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/breakfast-stats-"+label+".png")
	print("STATS_CAPTURE "+label)

func run() -> void:
	game=Main.new()
	game.preferences_path=OS.get_cache_dir()+"/breakfast-visual-%d.cfg"%OS.get_process_id()
	game.sound_enabled=false
	game.leaderboard_path=OS.get_cache_dir().path_join("breakfast-golfer-visual-records.json")
	root.add_child(game)
	game.records_enabled=false; game.set_process(false); game.set_physics_process(false)
	await click_action("golfers")
	await click_action("players:4")
	for golfer in range(Main.Data.BENGAL):
		await click_action("golfer:%d"%golfer)
		check(game.roster[0]==golfer,"click selects golfer %d"%golfer)
		await capture("golfer-%d"%golfer)
	for golfer in [5,0,6,0,5]:
		await click_action("golfer:%d"%golfer)
	check(game.active_golfer()==Main.Data.BENGAL,"code clicks select Bengal")
	await capture("unlock")
	await click_action("golfer:0")
	await click_action("golfer:%d"%Main.Data.BENGAL)
	check(game.active_golfer()==Main.Data.BENGAL,"secret card reselects Bengal")
	await click_action("golfer:2"); await click_action("slot:1"); await click_action("golfer:5")
	await click_action("slot:0"); await capture("menu")
	check(game.roster[0]==2 and game.roster[1]==5,"each player retains their golfer")
	await click_action("home")
	await click_action("play")
	for tag in ["RORY","BREAD","BALL","THYME"]:
		game.name_entry_value=tag; await key(KEY_ENTER)
	check(game.state=="aim" and game.active_golfer()==2,"selection proceeds through names to tee")
	game.select_club(0); await capture("tee")
	await key(KEY_SPACE); game._process(0.6); await key(KEY_SPACE,false)
	for frame in range(2400):
		if game.state!="flight": break
		game._physics_process(1.0/60)
	check(game.state=="result","rated shot settles through actual keyboard input")
	await key(KEY_ENTER)
	check(game.player_index==1 and game.active_golfer()==5,"next player receives own stats")
	game.hole_index=0; game.players[1].strokes=2
	game.players[1].pos=game.course.pin+Vector3(0,0,7)
	game.players[1].pos.y=game.course.height_at(game.players[1].pos.x,game.players[1].pos.z)+0.22
	game._prepare_turn(); check(game.pressure_reason()=="BIRDIE PUTT","pressure visible before putting")
	await key(KEY_SPACE); game._process(0.4); await capture("pressure")
	game.cancel_swing_input(); game.return_to_menu()
	await click_action("golfers"); await click_action("slot:0"); await click_action("golfer:4")
	await click_action("home"); await click_action("practice")
	await click_action("station:1"); await key(KEY_SPACE); game._process(0.4); await capture("touch")
	check(game.active_golfer()==4 and game.pressure_reason()=="","practice keeps selected short-game specialist")
	print("GOLFER_STATS_VISUAL_QA: %d failures"%failures)
	DirAccess.remove_absolute(game.preferences_path)
	game.free(); quit(1 if failures else 0)
