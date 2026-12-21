extends SceneTree

const Main=preload("res://game/main.gd")
const Data=preload("res://game/data.gd")
const Online=preload("res://game/online_session.gd")
const Bridge=preload("res://game/web_bridge.gd")
var host: Node3D
var guest: Node3D
var host_messages: Array=[]
var guest_messages: Array=[]
var checks: int=0
var failures: int=0
var revision: int=0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: "+label)

func build_game() -> Node3D:
	var game=Main.new()
	game.sound_enabled=false; game.records_enabled=true
	game.preferences_path=OS.get_cache_dir()+"/breakfast-online-preferences.cfg"
	game.leaderboard_path=OS.get_cache_dir()+"/breakfast-online-records.json"
	root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	game.qa_mode=true; game.qa_step=1
	return game

func key(game: Node,code: Key,pressed: bool=true) -> void:
	var event:=InputEventKey.new(); event.keycode=code; event.pressed=pressed
	game._input(event)

func commit(sender: Node,receiver: Node,messages: Array) -> Dictionary:
	check(not messages.is_empty(),"transition emitted to room bridge")
	if messages.is_empty(): return {}
	var event: Dictionary=messages.pop_front()
	var snapshot: Dictionary=event.snapshot
	check(Online.valid_snapshot(snapshot),"outgoing snapshot satisfies schema")
	revision+=1
	sender.online.receive(wire({"type":"ack","revision":revision,"canAct":sender.online.seat==snapshot.player_index}))
	receiver.online.receive(wire({"type":"apply","seat":1 if sender==host else 0,"revision":revision,"snapshot":snapshot,"canAct":(1 if sender==host else 0)==int(snapshot.player_index)}))
	return event

func simulate(game: Node) -> void:
	for frame in range(2400):
		if game.state!="flight": return
		game._physics_process(1.0/60.0)
	check(false,"shot physically settles")

func wire(value) -> String:
	return JSON.stringify(value,"",false,true)

func same_round() -> bool:
	return same_value(host.online.snapshot(),guest.online.snapshot())

func same_value(a,b) -> bool:
	# JSON can round the last bit of a GDScript double. Scores, indexes, flags
	# and strings must still match exactly; only float scalars get tolerance.
	if typeof(a)!=typeof(b): return false
	if a is float: return absf(a-b)<=1e-9*maxf(1.0,maxf(absf(a),absf(b)))
	if a is Array:
		if a.size()!=b.size(): return false
		for index in range(a.size()):
			if not same_value(a[index],b[index]): return false
		return true
	if a is Dictionary:
		if a.size()!=b.size(): return false
		for field in a:
			if not b.has(field) or not same_value(a[field],b[field]): return false
		return true
	return a==b

func check_online_setup() -> void:
	var current: Dictionary=host.online.snapshot()
	var prep: Dictionary={"club":11,"spin":-1,"shot_style":2,"aim":0.3}
	var preview: Dictionary={"type":"preview","revision":revision,"prep":prep}
	host.online.receive(wire(preview))
	check(host.online.snapshot()==current,"spectator previews never overwrite the active swing")
	guest.online.receive(wire(preview))
	var obs: Dictionary=Bridge.snapshot(guest)
	check(obs.club==11 and obs.spin==-1 and obs.shot_style==2 and is_equal_approx(obs.aim,0.3),"spectator sees the club, spin, shot style and aim")
	check(guest.ball_pos==host.ball_pos and guest.planned_power==0 and guest_messages.is_empty(),"preview leaves the ball, power and score alone")
	preview.prep.club=99
	guest.online.receive(wire(preview))
	preview.prep.club=0; preview.revision=revision-1
	guest.online.receive(wire(preview))
	check(guest.club==11,"invalid and stale setup updates are ignored")
	revision+=1
	host.online.receive(wire({"type":"apply","seat":0,"revision":revision,"coverSeat":1,"canAct":false,"snapshot":current}))
	guest.online.receive(wire({"type":"apply","seat":1,"revision":revision,"coverSeat":1,"canAct":true,"snapshot":current}))
	check(not host.can_control_turn() and guest.can_control_turn() and guest.player_index==0 and guest.active_golfer()==Data.BENGAL,"a covering player controls the original golfer")
	guest.online.receive(wire({"type":"ack","revision":revision,"coverSeat":1,"canAct":true}))
	guest.select_club(13)
	check(guest.club==13 and Bridge.snapshot(guest).online_cover==1,"cover persists across acknowledgments")
	revision+=1
	host.online.receive(wire({"type":"apply","seat":0,"revision":revision,"coverSeat":-1,"canAct":true,"snapshot":current}))
	guest.online.receive(wire({"type":"apply","seat":1,"revision":revision,"coverSeat":-1,"canAct":false,"snapshot":current}))
	check(host.can_control_turn() and not guest.can_control_turn() and same_round(),"the original golfer can reclaim the turn")

func check_rematch() -> void:
	host.state="finished"; guest.state="finished"
	for game in [host,guest]:
		game.online.receive(wire({"type":"ack","revision":revision,"canAct":false}))
		game.hud._action("rematch")
	check(guest_messages.is_empty() and host_messages.size()==1 and host_messages.pop_front().action=="request_rematch","only the host can request another round")
	host.online.receive(wire({"type":"rematch","seat":0,"seats":[{"name":"ALPHA","golfer":Data.BENGAL},{"name":"BRAVO","golfer":7}],"config":{"mode":0,"holes":3,"nine":0,"tees":1}}))
	var event:=commit(host,guest,host_messages)
	check(event.action=="rematch" and same_round() and host.can_control_turn() and not guest.can_control_turn(),"rematch starts a fresh shared round")
	check(guest.active_golfer()==Data.BENGAL and guest.players[0].scores.is_empty() and guest.players[0].strokes==0,"rematch keeps Bengal and clears the previous round")

func check_short_strokes() -> void:
	# The round is shuffled. A fixed six metres short of the pin puts the
	# putter in the right bunker on Pink Dogwood. Compare both powers on turf.
	var pin: Vector3=host.course.pin
	var start: Vector3=host.course.ground_point(pin.x,pin.z+6.0,host.BALL_GROUND_CLEARANCE)
	if host.course.lie_at(start)!="GREEN":
		start=host.course.ground_point(pin.x,pin.z-6.0,host.BALL_GROUND_CLEARANCE)
	check(host.course.lie_at(start)=="GREEN","short strokes start on putting grass")
	for selected_club in [11,13]:
		var full_travel:=0.0
		for committed_power in [1.0,0.2]:
			host.players[0].pos=start
			host._prepare_turn(); host.select_club(selected_club)
			if selected_club==11: host.set_shot_style(2)
			var address: Vector3=host.swing_parts[7].global_position
			var lead_foot: Vector3=host.golfer.get_node("Shoe-1").global_position
			host.shoot(committed_power); commit(host,guest,host_messages)
			host._physics_process(0.0)
			check(lead_foot.distance_to(host.golfer.get_node("Shoe-1").global_position)<0.0001,"committing power preserves the setup stance")
			host._physics_process(0.55); guest._physics_process(0.55)
			var tip: Vector3=host.swing_parts[7].global_position
			var travel:=address.distance_to(tip)
			var extent: float=host.stroke_extent
			check(tip.distance_to(guest.swing_parts[7].global_position)<0.001 and is_equal_approx(extent,guest.stroke_extent),"sender and spectator match the committed backswing")
			if committed_power==1.0: full_travel=travel
			else: check(travel<full_travel*0.8,"20 percent chip and putt use a shorter backswing")
			for frame in range(58):
				host._physics_process(1.0/60); guest._physics_process(1.0/60)
			check(is_equal_approx(extent,host.stroke_extent) and is_equal_approx(extent,guest.stroke_extent),"stroke size stays fixed after impact as the ball slows")

func check_pin_targets() -> void:
	check(host.pin_target_feet()==0 and host.multiplayer_hint()=="","no mark before the opening shot")
	# 10.4 ft scores 89. Matching the distance wouldn't take the lead.
	host.players[0].done=true
	host.players[0].challenge_shot={"feet":10.4,"points":89,"valid":true,"holed":false}
	host.player_index=1
	var before: Dictionary=host.online.snapshot()
	guest.online.apply_snapshot(before)
	check(host.pin_target_feet()==10 and guest.pin_target_feet()==10,"shooter and watcher target the next scoring band")
	check("10 ft" in guest.multiplayer_hint() and guest.multiplayer_hint()==host.multiplayer_hint(),"both players see the same cue")
	var arcs: PackedVector3Array=host.hud.pin_arcs()
	check(arcs.size()>=2 and arcs.size()%2==0,"target on opening green has visible segments")
	for point in arcs:
		var offset: Vector3=point-host.course.pin
		if not is_equal_approx(Vector2(offset.x,offset.z).length(),10*host.YARD/3.0) or host.course.lie_at(point)!="GREEN":
			check(false,"target stays on the green at the scoring radius")
			break
	check(host.online.snapshot()==before,"reading the target leaves the room snapshot unchanged")
	host.players[0].challenge_shot={"feet":110.0,"points":0,"valid":false,"holed":false}
	check(host.pin_target_feet()==99 and "green" in host.multiplayer_hint(),"a missed green still requires a scoring shot")
	host.players[0].challenge_shot={"feet":0.8,"points":99,"valid":true,"holed":false}
	check(host.hud.pin_arcs().is_empty() and "Ace to lead" in host.multiplayer_hint(),"only an ace beats 99")
	host.players[0].challenge_shot={"feet":0.0,"points":100,"valid":true,"holed":true}
	check(host.pin_target_feet()==0 and "Ace to tie" in host.multiplayer_hint(),"an ace can only be matched")

func check_courses() -> void:
	host.select_course(5); host.amen_corner=true
	guest.select_course(2); guest.amen_corner=false
	var start: Dictionary={"type":"start","seat":0,"seats":[{"name":"ALPHA","golfer":1},{"name":"BRAVO","golfer":7}],
		"config":{"mode":2,"holes":3,"nine":0,"tees":0,"course_id":"st_andrews"}}
	host.online.receive(wire(start))
	var first:=commit(host,guest,host_messages)
	check(first.snapshot.course_id=="st_andrews" and host.course_index==1 and guest.course_index==1 and same_round(),"both clients load the room course independently of their local choices")
	check(guest.round_holes==[7,10,7] and not host.amen_corner,"Old Course challenge uses its two par threes")
	var opening: Vector3=host.course.pin
	check_pin_targets()
	# Reconnect directly to the final pin after missing the intervening hole.
	host.round_position=2; host.start_hole()
	guest.online.apply_snapshot(host.online.snapshot())
	check(host.multiplayer_hint()=="" and guest.pin_target_feet()==0,"new hole clears previous pin target")
	check(host.course.pin!=opening and guest.course.pin==host.course.pin and same_round(),"reconnecting on the same green rebuilds the alternate pin")
	var bad: Dictionary=first.snapshot.duplicate(true)
	bad.course_id="unknown"
	check(not Online.valid_snapshot(bad),"unknown course rejected")
	bad.course_id="st_andrews"; bad.round_holes[1]=7
	check(not Online.valid_snapshot(bad),"wrong challenge order rejected")
	host.online.leave(); guest.online.leave()
	check(host.course_index==5 and host.amen_corner and guest.course_index==2 and not guest.amen_corner,"leaving restores each player's course and route")
	start.config={"mode":1,"holes":3,"nine":0,"tees":1,"course_id":"sawgrass","trio":true}
	host.online.receive(wire(start))
	var featured:=commit(host,guest,host_messages)
	check(featured.snapshot.trio and guest.course_index==4 and guest.round_holes==[15,16,17] and guest.round_tees==1 and same_round(),"featured route and club tees survive a skins round handoff")
	host.players[1].strokes=3; host.players[0].strokes=2
	check(host.multiplayer_hint()=="","no skin claim while another golfer can play")
	host.players[1].done=true
	check("carryover" in host.multiplayer_hint(),"closing tie carries a skin")
	host.players.append(host.players[1].duplicate(true))
	check(host.multiplayer_hint()=="","no carryover prompt when a tie is already guaranteed")
	host.players.pop_back()
	host.round_position=2
	check("tie the hole" in host.multiplayer_hint(),"the final hole can't carry a skin")
	host.players[0].strokes=1; host.skin_pot=2
	check("2 skins" in host.multiplayer_hint(),"closing shot names the accumulated pot")
	host.mode=0; host.players[0].strokes=0
	host.players[0].scores=[4,5]; host.players[1].scores=[3,4]
	check(host.multiplayer_hint()=="2 back · Final hole","stroke play compares completed scores on the tee")
	host.online.leave(); guest.online.leave()

func run() -> void:
	host=build_game(); guest=build_game()
	host.online.outbound.connect(func(payload: String): host_messages.append(JSON.parse_string(payload)))
	guest.online.outbound.connect(func(payload: String): guest_messages.append(JSON.parse_string(payload)))
	# Offline behavior remains the same before a room is entered.
	host.player_count=1; host.start_round(); host.shoot(0.3)
	host.pause_play(true)
	var offline_ball: Vector3=host.ball_pos
	host._physics_process(1.0)
	check(host.state=="pause" and host.ball_pos==offline_ball and not host.online.active,"offline flight still pauses on focus loss")
	host.return_to_menu()
	host.online.receive(wire({"type":"start","seat":0,"seats":[{"name":"ALPHA","golfer":Data.BENGAL},{"name":"BRAVO","golfer":7}],"config":{"mode":0,"holes":3,"nine":0,"tees":1}}))
	check(host.online.active and host.online.pending and host.players.size()==2 and not host.records_enabled,"room starts with records disabled and acceptance pending")
	check(host.players[0].golfer==Data.BENGAL and host.players[1].golfer==7,"online roster preserves secret and regular golfers")
	host.shoot(0.4)
	check(host.state=="aim" and host.players[0].strokes==0,"host cannot shoot before start acknowledgment")
	var started: Dictionary=commit(host,guest,host_messages)
	check(started.action=="start" and same_round(),"start snapshot restores identical round and shuffled holes")
	check(guest.active_golfer()==Data.BENGAL,"spectator sees the host's secret golfer")
	check(host.can_control_turn() and not guest.can_control_turn(),"only current seat controls opening turn")
	check_online_setup()
	var before: Dictionary=guest.online.snapshot()
	guest.shoot(0.8); guest.select_club(13); guest.set_shot_style(2)
	guest.hud._action("spin"); guest.hud._action("selectclub:13")
	guest.hud._action("card"); guest.hud._action("menu"); guest.hud._action("practice")
	guest.start_practice(); guest.begin_name_entry(); guest.return_to_menu()
	key(guest,KEY_SPACE); guest._process(0.7); key(guest,KEY_SPACE,false)
	Input.action_press("ui_left"); guest._process(0.2); Input.action_release("ui_left")
	var click:=InputEventMouseButton.new(); click.button_index=MOUSE_BUTTON_LEFT
	click.position=Vector2(1100,630); click.pressed=true; guest._input(click)
	click.pressed=false; guest._input(click)
	check(guest.online.snapshot()==before and not guest.keyboard_charge and not guest.dragging,"spectator keyboard, mouse, HUD and direct methods cannot change shared state")
	guest.hud._action("help"); guest.hud._action("overview")
	check(guest.help_open and guest.overview and guest.state=="aim","spectator help and flyover stay local")
	guest.hud._action("closehelp")
	key(guest,KEY_V)
	check(guest.online.view==2 and not guest.overview and not host.overview,"green-side camera selection stays on the spectator")
	key(guest,KEY_V)
	check(guest.online.view==0 and guest.online.snapshot()==before,"cycling to golfer view changes no game data")
	host.select_club(0); host.spin=1; host.aim+=0.12
	host.shoot(0.47,0.2,-0.1)
	check(host.online.pending and host.state=="flight" and host.players[0].strokes==1,"local swing creates one pending flight")
	var flight_start: Dictionary=host.online.snapshot()
	host._physics_process(0.5)
	check(host.online.snapshot()==flight_start,"flight physics waits for room acceptance")
	var shot: Dictionary=commit(host,guest,host_messages)
	check(shot.action=="shot" and same_round(),"accepted flight roundtrips physics and presentation fields")
	host.pause_play(true); guest.pause_play(true)
	check(host.state=="flight" and guest.state=="flight" and not host.focus_paused,"online focus loss does not pause a committed shot")
	host._physics_process(1.0/60.0); guest._physics_process(1.0/60.0)
	check(host.ball_pos.distance_to(guest.ball_pos)<0.0001 and host.velocity.distance_to(guest.velocity)<0.0001,"spectator begins the same physical shot")
	simulate(host); simulate(guest)
	host.advance_turn()
	check(host.state=="result" and host.player_index==0 and host_messages.is_empty(),"owner cannot continue before deferred settlement is submitted")
	await process_frame
	check(host.state=="result" and guest.state=="result" and host_messages.size()==1 and guest_messages.is_empty(),"only owner publishes one deferred settlement")
	var settled: Dictionary=commit(host,guest,host_messages)
	check(settled.action=="settle" and same_round(),"settlement reconciles exact scores and final lie")
	host.online.update(8.0)
	check(host.state=="result" and host_messages.is_empty() and host.online.result_delay==0,"opening Breakfast Ball decision always waits")
	guest.advance_turn(); guest.take_breakfast_ball(); guest.next_hole()
	check(same_round() and guest_messages.is_empty(),"spectator cannot continue, mulligan or advance hole")
	host.take_breakfast_ball()
	var breakfast: Dictionary=commit(host,guest,host_messages)
	check(breakfast.action=="breakfast" and same_round() and host.players[0].breakfast_used and host.players[0].strokes==0,"breakfast ball synchronizes its one-use reset")
	host.shoot(0.1); commit(host,guest,host_messages); simulate(host)
	await process_frame
	host.online.update(6.0)
	check(host.state=="result" and host_messages.size()==1 and host.online.pending,"no advance before the settled result is acknowledged")
	commit(host,guest,host_messages)
	host.online.update(2.5); guest.online.update(8.0)
	check(host.online.result_delay>0 and guest_messages.is_empty() and host_messages.is_empty(),"only actor counts down the ordinary result")
	host.online.receive(wire({"type":"lock"})); host.online.update(4.0)
	check(host.state=="result","disconnection freezes the handoff timer")
	host.online.receive(wire({"type":"ack","revision":revision,"canAct":true}))
	host.online.update(0.6); host.online.update(4.0)
	check(host_messages.size()==1,"auto-advance publishes only once")
	var advanced: Dictionary=commit(host,guest,host_messages)
	check(advanced.action=="advance" and same_round() and guest.can_control_turn() and not host.can_control_turn(),"advance transfers control to the other computer")
	check(guest.online.turn_cue>0 and guest.online.recap.begins_with("ALPHA") and host.online.recap==guest.online.recap,"turn cue and recap survive the handoff")
	check(guest.parked_balls[0].visible and guest.parked_balls[0].position==guest.ball_visual_position(guest.players[0].pos) and not guest.parked_balls[1].visible,"previous shot's ball rests on the surface at the saved lie")
	check(guest.parked_balls[0].material_override.albedo_color!=guest.ball.material_override.albedo_color,"seat colors distinguish the other player's ball")
	var obs: Dictionary=Bridge.snapshot(guest)
	check(obs.online_active and obs.online_seat==1 and obs.online_can_act and obs.online_revision==revision,"inspection snapshot exposes room ownership and revision")
	check(obs.player_tags==["ALPHA","BRAVO"] and obs.player_scores==[[],[]],"inspection snapshot exposes detached names and scorecards")
	obs.player_scores[0].append(999)
	check(guest.players[0].scores.is_empty(),"inspection scores cannot mutate the game")
	# A stale response must not roll a reconnected player back to an earlier turn.
	var current: Dictionary=guest.online.snapshot()
	guest.online.receive(wire({"type":"apply","seat":1,"revision":1,"canAct":false,"snapshot":started.snapshot}))
	check(guest.online.snapshot()==current and guest.can_control_turn(),"stale room snapshot cannot roll back revision")
	guest.online.receive(wire({"type":"lock"}))
	guest.shoot(0.4)
	check(guest.online.pending and guest.state=="aim","network lock blocks stale gameplay")
	guest.online.receive(wire({"type":"apply","seat":1,"revision":revision,"canAct":true,"snapshot":current}))
	check(not guest.online.pending and guest.can_control_turn(),"canonical resync clears a rejected optimistic action")
	var malformed: Dictionary=current.duplicate(true); malformed.ball_pos=[1,2]
	check(not Online.valid_snapshot(malformed),"malformed vectors are rejected")
	malformed=current.duplicate(true); malformed.players[0].golfer=Data.GOLFERS.size()
	check(not Online.valid_snapshot(malformed),"unknown golfer rejected")
	# Shared scores are finalized exactly once by the current actor at hole end.
	for player in guest.players: player.done=true; player.strokes=4
	guest.state="result"; guest.advance_turn()
	commit(guest,host,guest_messages)
	check(same_round() and host.state=="scorecard" and host.players[0].scores==[4],"hole completion synchronizes scorecard")
	host.next_hole()
	check(host.state=="scorecard" and host_messages.is_empty(),"only current golfer can move a completed scorecard")
	guest.next_hole(); commit(guest,host,guest_messages)
	check(same_round() and host.state=="aim" and host.round_position==1 and host.can_control_turn(),"next tee resets hole and transfers control to first golfer")
	check(host.online.recap.is_empty(),"next hole clears the previous shot")
	host._begin_replay("TEST")
	check(host.state=="aim","online replay cannot mutate canonical ball position")
	check_rematch()
	check_short_strokes()
	host.online.receive(wire({"type":"leave"})); guest.online.receive(wire({"type":"leave"}))
	check(not host.online.active and host.records_enabled and host.state=="menu" and not guest.online.active,"leave restores local records and clubhouse")
	check(host.ball.material_override.albedo_color.is_equal_approx(host.BALL_COLOR) and not host.parked_balls.any(func(other): return other.visible),"leave restores the offline ball and hides online markers")
	check_courses()
	host.start_practice(); host.shoot(0.3)
	check(host.practice_active and host.state=="flight" and host_messages.is_empty(),"offline practice remains playable after leaving")
	host.free(); guest.free()
	print("ONLINE_GAME_TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
