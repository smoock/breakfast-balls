extends SceneTree

const Main=preload("res://game/main.gd")
const Data=preload("res://game/data.gd")
const Flat=preload("res://tests/putt_test_course.gd")
var game: Node3D
var flat: Node3D
var checks: int=0
var failures: int=0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("FAIL: "+label)

func setup(golfer: int, club: int, style: int=0, lie: String="FAIRWAY") -> void:
	game.state="aim"; game.mode=0; game.practice_active=false; game.player_index=0
	game.players[0].golfer=golfer; game.players[0].strokes=0; game.players[0].done=false
	game.club=club; game.shot_style=style; game.spin=0; game.aim=0; game.wind=Vector2.ZERO
	game.ball_pos=Vector3(0,0.22,0); game.players[0].pos=game.ball_pos
	flat.test_lie=lie; flat.pin=Vector3(0,0,-1000); game.cancel_swing_input()

func settle() -> void:
	for frame in range(2400):
		if game.state!="flight": return
		game._physics_process(1.0/60)
	check(false,"physical shot settles")

func key(pressed: bool) -> void:
	var event:=InputEventKey.new(); event.keycode=KEY_SPACE; event.pressed=pressed
	game._input(event)

func run() -> void:
	check(Data.GOLFER_PROFILES.size()==Data.GOLFERS.size(),"every golfer has a profile")
	var seen: Dictionary={}
	for id in Data.GOLFER_PROFILES.size():
		var profile: Dictionary=Data.GOLFER_PROFILES[id]
		check(profile.ratings.size()==5,"five readable dimensions")
		var total: int=0
		for rating in profile.ratings:
			check(rating>=1 and rating<=10,"rating on shared 1–10 scale"); total+=int(rating)
		if id==Data.BENGAL:
			check(total==50,"all five secret golfer ratings are maxed")
		else:
			check(total==30,"equal stat budgets for starting golfers")
		check(not seen.has(str(profile.ratings)),"distinct strengths for every golfer")
		seen[str(profile.ratings)]=true
	game=Main.new(); game.sound_enabled=false; root.add_child(game)
	game.records_enabled=false; game.set_process(false); game.set_physics_process(false)
	game.roster=[2,5,3,6]; game.player_count=2; game.round_length=18; game.start_round()
	check(game.active_golfer()==2,"round uses selected first golfer")
	game.roster[0]=0
	check(game.active_golfer()==2,"menu edits do not change the active round golfer")
	game.player_index=1
	check(game.active_golfer()==5,"turn resolves second player's own profile")
	var real_course: Node3D=game.course
	flat=Flat.new(); game.add_child(flat); game.course=flat
	var carries: Array=[]
	for golfer in Data.GOLFERS.size():
		setup(golfer,0)
		var expected: float=game.club_range()
		game._update_marker()
		check(absf(game.marker.position.z+expected*game.YARD)<0.001,"marker matches selected golfer carry")
		check(str(roundi(expected)) in game.range_text(),"bag displays golfer's carry")
		game.shoot(1.0); settle(); carries.append(game.shot_carry)
		check(absf(game.shot_carry-expected)<0.8,"actual driver carry matches advertised baseline")
		print("GOLFER_CARRY %s %.1f yd"%[Data.GOLFERS[golfer][0],game.shot_carry])
	check(carries[2]>carries[0]+25 and carries[0]>carries[5]+12,"power separates physical driver distances")
	setup(2,6); var long_iron: float=game.club_range()
	setup(5,6); var short_iron: float=game.club_range()
	check(long_iron>short_iron and long_iron/short_iron<carries[2]/carries[5],"one power rating has a smaller effect on irons")
	setup(2,13); var putt_range: float=game.club_range()
	setup(5,13); check(game.club_range()==putt_range,"power never changes putter distance scale")
	setup(2,9,2); var chip_range: float=game.club_range()
	setup(5,9,2); check(game.club_range()==chip_range,"power does not distort touch-shot distance control")
	setup(2,0); flat.pin=Vector3(0,0,-185*game.YARD)
	var recommended_long: int=game._recommended_club()
	game.players[0].golfer=5
	check(game._recommended_club()<recommended_long,"club recommendation uses golfer-specific distance")
	game.players[0].golfer=2; game.roster[1]=5; game.active_slot=1; game.state="name_entry"
	game._prepare_turn()
	check(game.club==recommended_long,"entering round uses active golfer despite different selected menu slot")
	# Identical imperfect inputs produce different face errors in each shot family.
	for shot in [[0,0,3,7],[9,1,4,6],[9,2,4,6],[13,0,5,3]]:
		setup(shot[2],shot[0],shot[1]); game.shoot(0.45,0.5)
		var strong_error: float=absf(game.shot_start_angle)
		setup(shot[3],shot[0],shot[1]); game.shoot(0.45,0.5)
		check(absf(game.shot_start_angle)>strong_error*1.25,"specialist forgives the relevant shot type")
		setup(shot[2],shot[0],shot[1]); game.shoot(0.45,0.0)
		check(absf(game.shot_start_angle)<0.00001,"perfect input stays perfect")
	setup(3,0); game.shoot(1.6,0.0)
	check(game.shot_face>0.3 and game.last_shot.begins_with("OVERSWING"),"accuracy cannot erase overswing")
	setup(5,13,0,"GREEN"); flat.pin=Vector3(0,0,-10)
	game.shoot(0.5,0.5); settle(); var good_putt: Vector3=game.ball_pos
	setup(3,13,0,"GREEN"); flat.pin=Vector3(0,0,-10)
	game.shoot(0.5,0.5); settle()
	check(absf(good_putt.x)<absf(game.ball_pos.x)*0.8,"putting skill changes actual roll direction")
	check(game.curve_rate==0,"putting never introduces flight curve")
	# Pressure is based on the score before the stroke and is visible in advance.
	setup(6,13,0,"GREEN"); game.hole_index=0; game.players[0].strokes=2
	check(game.pressure_reason()=="BIRDIE PUTT","birdie opportunity activates pressure")
	var composed_speed: float=game.contact_speed()
	game.players[0].golfer=1
	check(game.contact_speed()>composed_speed and composed_speed==1.0,"composure limits extra pressure speed")
	game.players[0].strokes=3
	check(game.pressure_reason()=="" and game.contact_speed()==1.0,"ordinary par putt is calm")
	game.players[0].strokes=1; check(game.pressure_reason()=="EAGLE PUTT","eagle pressure")
	game.club=9; check(game.pressure_reason()=="","approach shot is not a birdie putt")
	game.mode=1; game.skin_pot=2; flat.test_lie="BUNKER"
	check(game.pressure_reason()=="CARRYOVER SKIN" and game.contact_speed()>1.9,"pressure combines with bunker lie")
	game.mode=2; game.round_holes=[5,11,15]; game.round_position=1
	check(game.pressure_reason()=="","early challenge shots calm")
	game.round_position=2; check(game.pressure_reason()=="FINAL PIN","final challenge shot has pressure")
	game.practice_active=true; check(game.pressure_reason()=="","practice is pressure-free")
	game.practice_active=false
	game.remote_timing_enabled=true; game.player_index=1; game.players[1].golfer=1
	game.timing_offsets[1]=0.12; game.swing_clock=0.43; var local_face: float=game.face_meter()
	game.swing_clock=0.55
	check(is_equal_approx(game.evaluated_face_meter(),local_face),"guest latency correction includes pressure speed")
	game.remote_timing_enabled=false
	# Both real input paths use the same profile; an exact retry is deterministic.
	setup(3,0); key(true); game._process(0.41); key(false)
	var keyboard_face: float=game.shot_face
	check(game.state=="flight" and game.players[0].strokes==1,"keyboard commits one rated shot")
	setup(3,0)
	var mouse:=InputEventMouseButton.new(); mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true; mouse.position=Vector2(1100,612); game._input(mouse)
	var motion:=InputEventMouseMotion.new(); motion.position=Vector2(1100,632); game._input(motion)
	game._process(0.41); mouse.pressed=false; mouse.position=Vector2(1100,612); game._input(mouse)
	check(game.state=="flight" and is_equal_approx(game.shot_face,keyboard_face),"mouse and keyboard apply identical forgiveness")
	setup(4,9,2); game.shoot(0.5,0.35); settle(); var first_finish: Vector3=game.ball_pos
	setup(4,9,2); game.shoot(0.5,0.35); settle()
	check(game.ball_pos.distance_to(first_finish)<0.0001,"ratings add no random misses")
	# Accepted online snapshots carry golfer identity and resolved flight physics.
	setup(2,0); game.player_count=2; game.round_holes=[0,1,2]; game.round_length=3; game.round_position=0; game.hole_index=0
	game.shoot(0.7,0.2); var snapshot: Dictionary=game.online.snapshot()
	check(game.online.valid_snapshot(snapshot),"rated shot remains a valid online snapshot")
	var launch: Vector3=game.velocity; game.players[0].golfer=0; game.velocity=Vector3.ZERO
	game.online.apply_snapshot(snapshot)
	check(game.active_golfer()==2 and game.velocity==launch,"online resume restores golfer and rated shot")
	game.course=real_course; flat.free()
	game.return_to_menu(); game.active_slot=0; game.roster[0]=5; game.start_practice()
	check(game.active_golfer()==5 and game.pressure_reason()=="","practice uses selected golfer without pressure")
	print("GOLFER_STATS_TESTS: %d checks, %d failures"%[checks,failures])
	game.free(); quit(1 if failures else 0)
