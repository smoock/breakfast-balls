extends SceneTree

const Main=preload("res://game/main.gd")
var checks: int=0
var failures: int=0

func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok: failures+=1; printerr("FAIL: "+label)

func run() -> void:
	var game=Main.new(); game.sound_enabled=false; root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	game.records_enabled=false; game.mode=0
	game.round_length=18; game.player_count=1; game.start_round()
	var max_jump: float=0.0
	for hole in range(18):
		game.hole_index=hole; game.round_position=hole; game.start_hole()
		var course: Node3D=game.course
		check(course.terrain_mesh.mesh.get_surface_count()==1,"hole %d uses a continuous surface"%[hole+1])
		check(course.bunkers.size()<=8 and course.ponds.size()<=24,"all hazards fit material uniforms")
		for i in range(1,course.creek_points.size()):
			for sample in range(11):
				var p: Vector2=course.creek_points[i-1].lerp(course.creek_points[i],sample/10.0)
				check(course.terrain_lie_at(Vector3(p.x,0,p.y))=="WATER","creek remains water between authored control points")
		if hole==15:
			var bunker: Vector4=course.bunkers[1]
			for sample in range(64):
				var a: float=TAU*sample/64.0
				var rim: Vector2 = course.bunker_point(bunker,Vector2.from_angle(a))
				var p:=Vector3(rim.x,0,rim.y)
				check(course.lie_at(p)!="WATER","hole 16 greenside bunker stays inland of lake")
		for e in course.bunkers+course.ponds:
			for sample in range(64):
				var a: float=TAU*sample/64.0
				var p:=Vector2(e.x+cos(a)*e.z,e.y+sin(a)*e.w)
				if e in course.bunkers:
					p=course.bunker_point(e,Vector2.from_angle(a))
					check(absf(course.bunker_radius(p,e)-1.0)<0.001,"sculpted sand rim matches physics")
				var n:=Vector2(cos(a),sin(a))*0.01
				var jump: float=absf(course.terrain_height_at(p.x+n.x,p.y+n.y)-course.terrain_height_at(p.x-n.x,p.y-n.y))
				max_jump=maxf(max_jump,jump)
				check(jump<0.08,"hole %d hazard boundary has no height discontinuity"%[hole+1])
		game.overview=true
		var address: Vector3 = game.camera.position
		for frame in 100:
			game._update_camera(0.1)
			var eye: Vector3 = game.camera.position
			check(eye.is_finite() and eye.y>course.height_at(eye.x,eye.z)+1.0,"flyover clears terrain")
		check(game.camera.position.distance_to(course.pin)<100.0 and not game.camera.is_position_behind(course.pin),"flyover ends looking at the approach")
		game.overview=false
		game._update_camera(0.1,true)
		check(game.camera.position.distance_to(address)<0.01 and game.flyover_time==0.0,"return to the same address")
		game.wind=Vector2.ZERO; game.shoot(0.9)
		for frame in range(2400):
			if game.state!="flight": break
			game._physics_process(1.0/60.0)
		check(game.state in ["result","replay"],"hole %d actual tee shot settles"%[hole+1])
		check(game.ball_pos.is_finite(),"hole %d ball remains finite"%[hole+1])
	game.hole_index=0; game.start_hole()
	for heading in [0.0,0.7,-1.2,2.6]:
		game.aim=heading; game._align_golfer()
		for sample in range(91):
			var angle: float=lerpf(-2.25,2.25,float(sample)/90.0)
			game._pose_swing(angle)
			var skeleton: Skeleton3D=game.golfer.skeleton
			var shoe_pose:=skeleton.get_bone_global_pose(skeleton.find_bone("Shoe-1"))
			var contact: Vector3=skeleton.to_global(shoe_pose*Vector3(0,-0.075,0.10))
			check(absf(contact.y-game.course.height_at(contact.x,contact.z))<0.025,"lead foot stays planted through swing")
			for limb in game.swing_parts:
				check(limb.global_transform.is_finite(),"swing transform remains finite")
			check(absf(game.swing_parts[6].mesh.height-1.16)<0.001,"shaft length preserved")
			for side in [-1,1]:
				var shoulder:=skeleton.get_bone_global_pose(skeleton.find_bone("Upper%d"%side)).origin
				var elbow:=skeleton.get_bone_global_pose(skeleton.find_bone("Fore%d"%side)).origin
				var wrist:=skeleton.get_bone_global_pose(skeleton.find_bone("Hand%d"%side)).origin
				var upper:=shoulder.distance_to(elbow)
				var forearm:=elbow.distance_to(wrist)
				check(upper>0.40 and upper<0.45 and forearm>0.37 and forearm<0.43,"skinned arm stays within its anatomical reach")
		game._pose_swing(0)
		check(game.swing_parts[7].global_position.distance_to(game.ball.global_position)<0.001,"impact stays on ball for every heading")
	for club in [0,7,13]:
		game.select_club(club)
		var clubhead: MeshInstance3D=game.golfer.clubheads[game.golfer.club_family(club)]
		var face_position: Vector3=clubhead.to_global(Vector3(clubhead.get_aabb().position.x,0,0))
		check(clubhead.visible and absf(face_position.distance_to(game.ball.global_position)-game.ball.mesh.radius)<0.001,"selected clubface meets the back of the ball")
	var peg: MeshInstance3D=game.course.get_node("TeePeg")
	var peg_top: float=peg.global_position.y+peg.mesh.height*0.5
	check(absf(game.ball.position.y-game.ball.mesh.radius-peg_top)<0.001,"opening ball sits on the tee peg")
	var green: Vector3=game.course.ground_point(game.course.pin.x,game.course.pin.z+5,game.BALL_GROUND_CLEARANCE)
	game.players[0].pos=green; game._prepare_turn()
	check(game.ball_pos==green and absf(game.ball.position.y-game.ball.mesh.radius-game.course.height_at(green.x,green.z))<0.001,"putting ball sits on the grass and retains its simulation position")
	var at_address: Vector3=game.swing_parts[7].global_position
	game._animate_stroke(0.55)
	var putt_travel: float=at_address.distance_to(game.swing_parts[7].global_position)
	check(putt_travel>0.12 and putt_travel<0.45 and absf(game.golfer.get_node("Pelvis").rotation.y)<0.001,"putter travels in a short shoulder stroke over quiet hips")
	game.select_club(11); game.set_shot_style(2)
	game._animate_stroke(0.55)
	var chip_travel: float=at_address.distance_to(game.swing_parts[7].global_position)
	game.select_club(0); game._animate_stroke(0.55)
	check(chip_travel>putt_travel and chip_travel<at_address.distance_to(game.swing_parts[7].global_position),"chip is a partial wedge swing, shorter than the driver")
	game._animate_stroke(0.76)
	check(game.golfer.get_node("Pelvis").rotation.y>0 and game.golfer.torso.rotation.y<0,"hips lead the shoulders in transition")
	game._animate_stroke(game.IMPACT_TIME)
	check(game.swing_parts[7].global_position.distance_to(game.ball.global_position)<0.001 and game.golfer.get_node("Pelvis").rotation.y>0.35,"delivered clubface meets the ball with an open pelvis")
	for identity in [0,4,7]:
		game.players[0].golfer=identity; game._build_golfer(); game._align_golfer()
		for tick in range(54,91):
			game._animate_stroke(tick/60.0)
			var center: Vector3=game.golfer.to_local(game.golfer.torso.get_node("HeadPivot").global_position)
			for side in [0,1]:
				var elbow: Vector3=game.golfer.to_local(game.swing_parts[side*3+1].global_position)
				var hand: Vector3=game.golfer.to_local(game.swing_parts[side*3+2].global_position)
				check(center.distance_to(Geometry3D.get_closest_point_to_segment(center,elbow,hand))>0.195,"follow-through forearms clear the head")
	print("COURSE_SURFACE_TESTS: %d checks, %d failures; max boundary jump %.5f m"%[checks,failures,max_jump])
	game.free(); quit(1 if failures else 0)
