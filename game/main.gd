extends Node3D

signal bengal_discovered
signal input_style_changed(style: int)

const Data = preload("res://game/data.gd")
const ShotGuide = preload("res://game/shot_guide.gd")
const Course = preload("res://game/course.gd")
const CupMotion = preload("res://game/cup_motion.gd")
const Hud = preload("res://game/hud.gd")
const Splash = preload("res://game/splash.gd")
const Character=preload("res://game/character.gd")
const SharedRecords=preload("res://game/shared_records.gd")
const PlayerFeedback=preload("res://game/player_feedback.gd")
const WebBridge=preload("res://game/web_bridge.gd")
const OnlineSession=preload("res://game/online_session.gd")
const SwingAudio=preload("res://game/swing_audio.gd")
const YARD: float = 0.9144
const ADDRESS_GRIP:=Vector3(0,1.00,-0.42)
const HAND_SPACING := 0.036
const ADDRESS_SHAFT:=Vector3(0.10,-0.90,-0.66)
const BALL_RADIUS := CupMotion.BALL_RADIUS
const BALL_COLOR := Color("f5f4ed")
const BALL_GROUND_CLEARANCE := Course.BALL_GROUND_CLEARANCE
var cup_motion: CupMotion
var lip_bounce := false
var course: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var hud: Control
var player_feedback: Control
var ball: MeshInstance3D
var parked_balls: Array[MeshInstance3D]=[]
var golfer: Node3D
var marker: Node3D
var trajectory: MeshInstance3D
var audio: SwingAudio
var music: AudioStreamPlayer
var state: String = "menu"
var previous_state: String = "aim"
var player_count: int = 1
var mode: int = 0
const CLOSEST_TO_PIN: int = 2
var course_index := 0
var breakfast_offer: bool = false
var pending_shot_records: Array = []
var breakfast_flash: float = 0.0
var round_length: int = 3
var nine_side: int = 0
var amen_corner := false
var round_holes: Array = []
var round_position: int = 0
var roster: Array = [0,1,2,3]
var active_slot: int = 0
var bengal_unlocked := false
var players: Array = []
var player_index: int = 0
var hole_index: int = 0
var club: int = 0
var spin: int = 0
var shot_style: int = 0
var input_style: int = 0 # 0: keyboard, 1: mouse / trackpad guidance
var tees: int = 0
var round_tees: int = 0
var record_tees: int = 0
var preferences_path: String = "user://preferences.cfg"
var drills = preload("res://game/practice_drills.gd").new()
var tour = preload("res://game/personal_tour.gd").new()
var practice_active: bool = false
var practice_station: int = 0
var practice_settings: Dictionary = {}
var practice_origin := Vector3.ZERO
var shot_carry: float = 0.0
var shot_roll: float = 0.0
var shot_landed: bool = false
var shot_face: float = 0.0
var shot_start_angle: float = 0.0
var shot_range: float = 0.0
var aim: float = 0.0
var wind := Vector2.ZERO:
	set(value):
		wind = value
		if is_instance_valid(course):
			course.set_flag_wind(value)
			course.set_tree_wind(value)
var velocity := Vector3.ZERO
var ball_pos := Vector3.ZERO
var shot_origin := Vector3.ZERO
var last_safe := Vector3.ZERO
var in_air: bool = false
var bounced: bool = false
var shot_time: float = 0.0
var total_time: float = 0.0
var result_time: float = 0.0
var result_title: String = ""
var result_detail: String = ""
var hole_message: String = ""
var last_shot: String = ""
var hole_done: bool = false
var skin_pot: int = 1
var help_open: bool = false
var flyover_time := 0.0
var overview: bool = false:
	set(value):
		if value != overview: flyover_time=0.0
		overview=value
var dragging: bool = false
var aiming_drag: bool = false
var drag_start := Vector2.ZERO
var drag_current := Vector2.ZERO
var pull: float = 0.0
var peak_y: float = 0.0
var keyboard_charge: bool = false
var charge: float = 0.0
var shot_quality: float = 1.0
var shot_distance: float = 0.0
var trail: Array = []
var trail_tick: float = 0.0
var score_return: String = "aim"
var sound_enabled: bool = true
var qa_mode: bool = false
var qa_elapsed: float = 0.0
var qa_step: int = 0
const IMPACT_TIME: float = 0.85
var swing_elapsed: float = 0.0
var stroke_extent: float = 1.0
var impact_pending: bool = false
var swing_parts: Array = []
var flight_gravity: float = 9.81
var swing_clock: float = 0.0
# Zero preserves continuous charging. A chosen power gives one beat for contact.
var planned_power := 0.0
var preview: Dictionary = {}
var fast_flight := false
const POWER_RATE := 0.55
const CONTACT_BEAT := 0.9
const PURE_CONTACT := 0.16
var path_offset: float = 0.0
var curve_rate: float = 0.0
var shot_shape: String = "STRAIGHT"
var phrase_counts: Dictionary = {}
var full_power_hold: float = 0.0
var tree_hits: Dictionary = {}
var player_tags: Array=["ERNIE","BIRDY","SLICE","BACON"]
var name_entry_index: int=0
var name_entry_value: String=""
var leaderboard: Dictionary={}
var shared_records: Node
var records_enabled: bool=true
var record_notice: String=""
var replay_path: Array=[]
var replay_time: float=0.0
var replay_duration: float=3.8
var replay_title: String=""
var replay_end_position:=Vector3.ZERO
var replay_return_state: String="result"
var remote_timing_enabled: bool=false
var timing_offsets: Array=[0.0,0.0,0.0,0.0]
var calibration_player: int=1
var calibration_samples: Array=[]
var calibration_clock: float=0.0
const CALIBRATION_CENTER: float=0.8
const CALIBRATION_DURATION: float=1.6
const MAX_TIMING_OFFSET: float=0.35
var settings_open: bool=false
var parsec_setup_open: bool=false
var parsec_status: String="FREE REMOTE PLAY · HOST SHARES FROM PARSEC"
var focus_paused: bool=false
var online=OnlineSession.new()

var leaderboard_path: String="user://leaderboard.json"

func is_web() -> bool:
	return OS.has_feature("web")

func can_control_turn() -> bool:
	return online.can_control()

func begin_charged_swing() -> void:
	if not can_control_turn() or state != "aim" or dragging or keyboard_charge: return
	keyboard_charge = true
	charge = 0.0
	swing_clock = 0.0
	path_offset = 0.0
	full_power_hold = 0.0

func release_charged_swing() -> void:
	if keyboard_charge and state == "aim" and not help_open:
		shoot(maxf(swing_power(),0.04),evaluated_face_meter(),path_offset)

func cancel_swing_input() -> void:
	if hud != null:
		hud.setting_power = false
		hud.home_press = ""
		if hud.mobile_play != null: hud.mobile_play.release_pointer()
	# A release after an overlay or focus change must never complete an old swing.
	dragging=false; keyboard_charge=false; aiming_drag=false
	charge=0.0; pull=0.0; swing_clock=0.0; full_power_hold=0.0; path_offset=0.0
	drag_start=Vector2.ZERO; drag_current=Vector2.ZERO; peak_y=0.0

func pause_play(from_focus_loss: bool=false) -> void:
	cancel_swing_input()
	# A room never pauses for one browser. In particular, a committed shot must
	# finish if its golfer changes tabs; the room service stores its outcome.
	if online.active:
		if from_focus_loss:
			Input.action_release("ui_left"); Input.action_release("ui_right")
		return
	if state in ["aim","flight","result","replay"]:
		previous_state=state
		state="pause"
		focus_paused=from_focus_loss
	elif state=="pause" and from_focus_loss:
		focus_paused=true
	if from_focus_loss:
		Input.action_release("ui_left")
		Input.action_release("ui_right")

func resume_play() -> void:
	if state!="pause": return
	cancel_swing_input()
	focus_paused=false
	state=previous_state

func _notification(what: int) -> void:
	if is_web() and what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		pause_play(true)

func swing_power() -> float:
	var raw := charge if keyboard_charge else minf(1.6,maxf(pull+full_power_hold*0.4,swing_clock*POWER_RATE))
	if planned_power == 0.0 or raw < planned_power:
		return raw
	# A mouse can pull ahead of the clock. All inputs resume charging after
	# the same deadline, so waiting forever still results in an overswing.
	return clampf((swing_clock-CONTACT_BEAT)*POWER_RATE,planned_power,1.6)

func power_ready() -> bool:
	return (keyboard_charge or dragging) and planned_power > 0.0 and is_equal_approx(swing_power(), planned_power)

func meter_half_width() -> float:
	return (PURE_CONTACT if power_ready() else 0.104) / contact_error_scale()

func preview_power() -> float:
	return planned_power if planned_power > 0.0 else 1.0

func preview_distance_text() -> String:
	if preview.is_empty(): return ""
	var offset: Vector3 = preview.target - ball_pos
	var yards := Vector2(offset.x,offset.z).length()/YARD
	return shot_distance_text(yards) if club == 13 or yards < 30.0 else "%d yd" % roundi(yards)

func can_plan() -> bool:
	return state == "aim" and can_control_turn() and not (dragging or keyboard_charge or help_open or player_feedback.visible)

func plan_power(value: float) -> void:
	if not can_plan(): return
	planned_power = 0.0 if value <= 0.0 else snappedf(clampf(value,0.04,1.0),0.01)
	_update_marker()

func plan_at(world_xz: Vector2) -> void:
	if not can_plan(): return
	var offset := world_xz - Vector2(ball_pos.x,ball_pos.z)
	if offset.length() < 0.1: return
	aim = atan2(offset.x,-offset.y)
	# Pick a level-ground distance. Players still read the wind, release,
	# rollout and green break, and decide when to club up.
	var full := club_range()*YARD*(1.0 if club==13 else lie_factor())
	plan_power(offset.length()/full)

func set_input_style(value: int) -> void:
	input_style=clampi(value,0,1)
	cancel_swing_input()
	_save_preferences()
	input_style_changed.emit(input_style)

func unlock_bengal() -> void:
	if bengal_unlocked: return
	bengal_unlocked=true
	_save_preferences()
	bengal_discovered.emit()
	if sound_enabled: audio.chime()

func _save_preferences() -> void:
	var config:=ConfigFile.new()
	config.set_value("controls","input_style",input_style)
	config.set_value("unlock","bengal",bengal_unlocked)
	config.save(preferences_path)

func _load_preferences() -> void:
	var config:=ConfigFile.new()
	if config.load(preferences_path)==OK:
		input_style=clampi(int(config.get_value("controls","input_style",0)),0,1)
		bengal_unlocked=config.get_value("unlock","bengal",false)==true

func style_index() -> int:
	return shot_style if club>=9 and club<=12 else 0

func select_club(value: int) -> void:
	if not can_control_turn() or state!="aim" or dragging or keyboard_charge: return
	planned_power=0.0
	club=clampi(value,0,13)
	if club<9 or club==13: shot_style=0
	_update_marker()

func set_shot_style(value: int) -> void:
	if not can_control_turn() or state!="aim" or dragging or keyboard_charge or club<9 or club==13: return
	planned_power=0.0
	shot_style=clampi(value,0,2)
	_update_marker()

func shot_distance_text(yards: float) -> String:
	return "%.1f ft"%(yards*3.0) if club==13 else "%.1f yd"%yards

func shot_progress_text() -> String:
	var motion := "In flight" if in_air else "Rolling"
	if cup_motion != null and cup_motion.center.y < 0.0: motion = "Dropping"
	var distance := shot_roll if club==13 else shot_distance
	return "%s  ·  %s" % [shot_distance_text(distance), motion]

func range_text() -> String:
	return "Full stroke: %s"%shot_distance_text(club_range()) if club==13 else "%s carry: %d yd"%[Data.SHOT_STYLES[style_index()].name,roundi(club_range()*lie_factor())]

func power_distance_text(power: float) -> String:
	var effective := ShotGuide.contact_power(power)
	return "Est. %s: %s"%["roll" if club==13 else "carry",shot_distance_text(club_range()*effective*(1.0 if club==13 else lie_factor()))]

func shot_feedback() -> String:
	var face: String="Face square" if absf(shot_face)<0.12 else "Face open" if shot_face>0 else "Face closed"
	var start: String="started on line" if absf(shot_start_angle)<0.012 else "started right" if shot_start_angle>0 else "started left"
	return "%s · %s"%[face,start]

func shot_measurements() -> String:
	if club==13: return "Roll %s"%shot_distance_text(shot_roll)
	return "Carry %.1f yd · Roll %.1f yd"%[shot_carry,shot_roll]

func _track_shot_segment(old: Vector3) -> void:
	shot_distance=Vector2(ball_pos.x-shot_origin.x,ball_pos.z-shot_origin.z).length()/YARD
	if shot_landed: shot_roll+=Vector2(ball_pos.x-old.x,ball_pos.z-old.z).length()/YARD
	else: shot_carry=shot_distance

func tee_name(value: int) -> String:
	return "Club tees" if value==1 else "Championship"

func select_course(index: int) -> void:
	if state != "menu" or online.active or index < 0 or index >= Data.COURSES.size(): return
	course_index = index

func challenge_holes() -> Array:
	return Data.COURSES[course_index].challenge

func record_book(value: int=-1) -> Dictionary:
	var selected: int=round_tees if value<0 else value
	# Existing saves keep both Magnolia books at their original paths.
	var book := leaderboard
	if course_index != 0:
		var key: String = Data.COURSES[course_index].id
		if not leaderboard.has("courses"): leaderboard.courses = {}
		if not leaderboard.courses.has(key): leaderboard.courses[key] = _default_leaderboard()
		book = leaderboard.courses[key]
	if selected == 0: return book
	if not book.has("club_tees"): book.club_tees = _default_leaderboard()
	return book.club_tees

func start_practice() -> void:
	if online.active or practice_active or tour.active: return
	practice_settings={"course":course_index,"mode":mode,"player_count":player_count,"round_length":round_length,"nine_side":nine_side,"remote":remote_timing_enabled}
	# The three practice stations are calibrated on Chinese Fir.
	course_index = 0
	drills.load_bests()
	drills.begin()
	practice_active=true; mode=0; player_count=1; round_length=1; remote_timing_enabled=false
	start_round()
	set_practice_station(0)

func set_practice_station(value: int) -> void:
	if not practice_active or help_open or state=="pause": return
	practice_station=clampi(value,0,2)
	var yards: float=[8.0,22.0,55.0][practice_station]
	practice_origin=course.ground_point(course.pin.x,course.pin.z+yards*YARD,0.22)
	retry_practice(false)

func retry_practice(keep_setup: bool=true) -> void:
	if not practice_active or help_open or state=="pause": return
	reset_station(practice_origin, Vector2.ZERO, keep_setup)

func reset_station(origin: Vector3, breeze: Vector2, keep_setup: bool) -> void:
	var saved: Array=[club,shot_style,spin,aim,planned_power]
	players[0].pos=origin; players[0].strokes=0; players[0].done=false
	wind=breeze; velocity=Vector3.ZERO; replay_path.clear()
	breakfast_offer=false; pending_shot_records.clear(); result_title=""; result_detail=""; last_shot=""
	_prepare_turn()
	if keep_setup:
		club=saved[0]; shot_style=saved[1]; spin=saved[2]; aim=saved[3]; planned_power=saved[4]
	else:
		club=[13,9,10][practice_station]; shot_style=[0,2,1][practice_station]
	_align_golfer(); _update_marker(); _update_camera(1,true)

func return_to_menu() -> void:
	if online.active: return
	if tour.active: tour.leave()
	if practice_active:
		course_index = practice_settings.course
		mode=practice_settings.mode; player_count=practice_settings.player_count
		round_length=practice_settings.round_length; nine_side=practice_settings.nine_side
		remote_timing_enabled=practice_settings.remote
	practice_active=false; practice_settings.clear()
	state="menu"; help_open=false; settings_open=false; parsec_setup_open=false; player_index=0; focus_paused=false
	hud.clubhouse.show_page("home")
	cancel_swing_input()

func _default_leaderboard() -> Dictionary:
	return {
		"hole_in_ones":{"value":0,"name":"-----","detail":"No aces recorded","by_name":{}},
		"longest_drive":{"value":0.0,"name":"-----","detail":"No drive recorded"},
		"front_nine":{"value":999,"name":"-----","detail":"No front nine recorded"},
		"back_nine":{"value":999,"name":"-----","detail":"No back nine recorded"},
		"course_total":{"value":999,"name":"-----","detail":"No full round recorded"},
		"last_tags":["ERNIE","BIRDY","SLICE","BACON"]
	}

func _load_leaderboard() -> void:
	leaderboard=_default_leaderboard()
	if FileAccess.file_exists(leaderboard_path):
		var file:=FileAccess.open(leaderboard_path,FileAccess.READ)
		if file:
			var parsed=JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				for key in parsed: leaderboard[key]=parsed[key]
	var saved: Array=leaderboard.get("last_tags",player_tags)
	for i in range(mini(saved.size(),player_tags.size())): player_tags[i]=str(saved[i]).to_upper().left(5)

func _save_leaderboard() -> void:
	leaderboard["last_tags"]=player_tags.duplicate()
	var file:=FileAccess.open(leaderboard_path,FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(leaderboard,"  "))

func begin_name_entry() -> void:
	if online.active: return
	hud.reset_golfer_picks()
	if is_web(): remote_timing_enabled=false
	timing_offsets=[0.0,0.0,0.0,0.0]
	name_entry_index=0
	name_entry_value=str(player_tags[0]).to_upper().left(5)
	state="name_entry"

func _accept_name_entry() -> void:
	if name_entry_value.is_empty() or name_entry_value.length()>5: return
	player_tags[name_entry_index]=name_entry_value
	name_entry_index+=1
	if name_entry_index>=player_count:
		_save_leaderboard()
		if remote_timing_enabled and player_count>1: begin_calibration()
		else: start_round()
	else:
		name_entry_value=str(player_tags[name_entry_index]).to_upper().left(5)

func begin_calibration() -> void:
	if is_web():
		remote_timing_enabled=false
		start_round()
		return
	calibration_player=1
	calibration_samples.clear()
	calibration_clock=0.0
	state="calibration"

func calibration_meter() -> float:
	var progress: float=clampf(calibration_clock/CALIBRATION_DURATION,0.0,1.0)
	return lerpf(-0.85,0.85,smoothstep(0.0,1.0,progress))

func record_calibration_sample() -> void:
	if state!="calibration" or calibration_clock<CALIBRATION_CENTER: return
	calibration_samples.append(clampf(calibration_clock-CALIBRATION_CENTER,0.0,MAX_TIMING_OFFSET))
	if calibration_samples.size()<3:
		calibration_clock=0.0
		return
	calibration_samples.sort()
	timing_offsets[calibration_player]=float(calibration_samples[1])
	calibration_player+=1
	calibration_samples.clear()
	calibration_clock=0.0
	if calibration_player>=player_count: start_round()

func player_timing_offset(index: int=player_index) -> float:
	if is_web() or not remote_timing_enabled or index<=0 or index>=timing_offsets.size(): return 0.0
	return float(timing_offsets[index])

func evaluated_face_meter() -> float:
	return sin((swing_clock-player_timing_offset())*5.6*contact_speed())*0.85

func open_parsec() -> void:
	if is_web(): return
	if OS.get_name()=="macOS" and DirAccess.dir_exists_absolute("/Applications/Parsec.app"):
		var process_id: int=OS.create_process("/usr/bin/open",["-a","Parsec"])
		parsec_status="PARSEC OPENED · SHARE THIS COMPUTER" if process_id>=0 else "Open Parsec from Applications"
	else:
		OS.shell_open("https://parsec.app/downloads")
		parsec_status="INSTALL OR OPEN PARSEC · THEN SHARE THIS COMPUTER"

func _record(key: String,value: float,lower_is_better: bool,tag: String,detail: String) -> bool:
	if not records_enabled or mode==CLOSEST_TO_PIN or practice_active: return false
	if key=="longest_drive" and not players.is_empty() and players[player_index].breakfast_used: return false
	var book: Dictionary=record_book()
	var old: float=float(book[key]["value"])
	if breakfast_offer and key=="longest_drive":
		pending_shot_records.append([key,value,lower_is_better,tag,detail])
		return value>old
	if shared_records!=null: shared_records.submit(key,value,tag,round_tees)
	if (lower_is_better and value>=old) or (not lower_is_better and value<=old): return false
	book[key]={"value":value,"name":tag,"detail":detail}
	record_notice="PERSONAL BEST · %s"%detail.to_upper()
	_save_leaderboard()
	return true

func _count_hole_in_one(tag: String) -> void:
	if not records_enabled or mode==CLOSEST_TO_PIN or practice_active: return
	if not players.is_empty() and players[player_index].breakfast_used: return
	if breakfast_offer:
		pending_shot_records.append(["ace",tag])
		return
	var book: Dictionary=record_book()
	if shared_records!=null: shared_records.submit("hole_in_ones",1,tag,round_tees)
	var record: Dictionary=book.get("hole_in_ones",_default_leaderboard()["hole_in_ones"])
	var by_name: Dictionary=record.get("by_name",{})
	by_name[tag]=int(by_name.get(tag,0))+1
	var total: int=int(record.get("value",0))+1
	book["hole_in_ones"]={"value":total,"name":tag,"detail":"%s · %d career ace%s"%[tag,by_name[tag],"" if by_name[tag]==1 else "s"],"by_name":by_name}
	record_notice="PERSONAL ACE #%d · %s"%[total,tag]
	_save_leaderboard()

func _start_music() -> void:
	# The retained cue is mono, 16-bit PCM at 22.05 kHz. Reading it directly keeps
	# development copies independent of editor-generated import caches.
	var file:=FileAccess.open("res://game/assets/audio/magnolia_morning.wav",FileAccess.READ)
	var stream: AudioStreamWAV
	if file:
		var bytes:=file.get_buffer(file.get_length())
		if bytes.size()<=44: return
		stream=AudioStreamWAV.new()
		stream.format=AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate=22050
		stream.stereo=false
		stream.data=bytes.slice(44)
	elif ResourceLoader.exists("res://game/assets/audio/magnolia_morning.wav"):
		# Exported games contain Godot's imported sample, not the original WAV.
		stream=load("res://game/assets/audio/magnolia_morning.wav").duplicate()
	if stream==null: return
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin=0
	stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
	music.stream=stream
	if sound_enabled: music.play()

func toggle_sound() -> void:
	sound_enabled=not sound_enabled
	if sound_enabled:
		if music.stream and not music.playing: music.play()
	else:
		music.stop(); audio.stop()

func set_mobile_shadows(phone: bool) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if phone else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

func _ready() -> void:
	online.game=self
	tour.attach(self)
	RenderingServer.set_default_clear_color(Color("b5d4cf"))
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = preload("res://game/assets/landscape/magnolia-sky.jpg")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c4d5e0")
	env.ambient_light_energy = 0.46
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("c3d3d7")
	env.fog_density = 0.00062
	env.fog_sky_affect = 0.0
	world.environment=env
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -34, 0)
	sun.light_color = Color("fff1d9")
	sun.light_energy = 0.81
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=280
	sun.shadow_bias=0.03
	set_mobile_shadows(false)
	add_child(sun)
	course=Course.new(); add_child(course); course.build(0)
	camera=Camera3D.new(); camera.far=1500; camera.fov=58; add_child(camera); camera.current=true
	ball = course.sphere(Vector3.ZERO, BALL_RADIUS, BALL_COLOR, self)
	var cover := ball.material_override as StandardMaterial3D
	cover.roughness = 0.44
	cover.normal_enabled = true
	cover.normal_scale = 0.8
	cover.normal_texture = preload("res://game/assets/landscape/ball-dimples.png")
	cover.emission_enabled = true
	cover.emission = Color("d4e4e6")
	cover.emission_energy_multiplier = 0.04
	marker=Node3D.new(); add_child(marker)
	for i in range(16):
		var a: float=TAU*i/16.0
		course.sphere(Vector3(cos(a)*2.5,0,sin(a)*2.5),0.24,Color("f5d376"),marker)
	trajectory=MeshInstance3D.new(); add_child(trajectory)
	var tm:=StandardMaterial3D.new(); tm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED; tm.albedo_color=Color("fff4c3"); trajectory.material_override=tm
	_build_golfer()
	var layer:=CanvasLayer.new(); add_child(layer)
	hud=Hud.new(); hud.game=self; layer.add_child(hud)
	player_feedback=PlayerFeedback.new(); player_feedback.game=self; layer.add_child(player_feedback)
	audio=SwingAudio.new(); add_child(audio)
	music=AudioStreamPlayer.new(); music.name="CourseMusic"; music.volume_db=-21.0; add_child(music)
	_load_leaderboard()
	shared_records=SharedRecords.new(); shared_records.game=self; add_child(shared_records)
	_load_preferences()
	_start_music()
	ball_pos=course.tee; _sync_ball_visual()
	_update_camera(1.0,true)
	if is_web():
		var bridge:=WebBridge.new()
		bridge.game=self
		add_child(bridge)
	elif get_tree().current_scene == self and Splash.should_animate():
		layer.add_child(Splash.new())
	qa_mode="--qa" in OS.get_cmdline_user_args()
	if "--qa-play" in OS.get_cmdline_user_args(): start_round()
	if "--qa-green" in OS.get_cmdline_user_args():
		start_round(); ball_pos=course.pin+Vector3(0,0,9); ball_pos.y=course.height_at(ball_pos.x,ball_pos.z)+0.2; players[0].pos=ball_pos; _prepare_turn()
	if "--qa-flight" in OS.get_cmdline_user_args() or "--qa-swing" in OS.get_cmdline_user_args() or "--qa-followthrough" in OS.get_cmdline_user_args():
		start_round(); shoot(1.0)
	if "--qa-water" in OS.get_cmdline_user_args():
		round_length=18; start_round(); round_position=12; hole_index=12; start_hole()
		players[0].pos=course.ground_point(course.pin.x,course.pin.z+60,0.22); _prepare_turn()
	if "--qa-name" in OS.get_cmdline_user_args(): begin_name_entry()
	if "--qa-board" in OS.get_cmdline_user_args(): state="leaderboard"
	if "--qa-parsec" in OS.get_cmdline_user_args(): parsec_setup_open=true
	if "--qa-calibration" in OS.get_cmdline_user_args():
		remote_timing_enabled=true; player_count=2; begin_calibration(); calibration_clock=CALIBRATION_CENTER
	if "--qa-replay" in OS.get_cmdline_user_args():
		start_round(); replay_path.clear()
		for i in range(80):
			var t: float=float(i)/79.0
			var p: Vector3=course.tee.lerp(course.pin,t)
			p.y=course.height_at(p.x,p.z)+0.25+sin(t*PI)*42.0
			replay_path.append(p)
		ball_pos=replay_path[-1]; trail=replay_path.duplicate(); _begin_replay("HOLE IN ONE")

func _build_golfer() -> void:
	# Applying a committed online shot restores its original launch vector before
	# rebuilding the golfer. Latch the same stroke length on the spectator.
	stroke_extent=_extent_from_launch() if state=="flight" and impact_pending else 1.0
	if is_instance_valid(golfer): golfer.queue_free()
	swing_parts.clear()
	golfer=Character.new()
	add_child(golfer)
	var identity: int=roster[player_index] if players.is_empty() else players[player_index].golfer
	golfer.configure(identity,Color(Data.GOLFERS[identity][2]),swing_parts)
	_pose_swing(0)

func _pose_swing(angle: float, downswing: bool=false, strength: float=1.0) -> void:
	if swing_parts.size()!=8: return
	var back:=clampf(-angle/2.25,0.0,1.0)
	var through:=clampf(angle/2.25,0.0,1.0)
	var delivery:=1.0-back if downswing or through>0.0 else 0.0
	var putting:=club==13
	var amplitude: float=Data.SHOT_STYLES[style_index()].swing*strength
	var turn:=0.0 if putting else pow(amplitude,1.25)
	var opening:=smoothstep(0.02,0.82,delivery)
	var hip_turn:=turn*(-0.59*back+0.54*opening+0.92*through)
	var chest_turn:=turn*(-1.38*back+0.22*delivery*delivery+1.36*through)
	var shift:=Vector3(turn*(0.062*back-0.106*opening-0.065*through),turn*(-0.034*back-0.047*sin(PI*delivery)+0.105*through),0)
	var pelvis: Node3D=golfer.get_node("Pelvis")
	pelvis.position=Vector3(0,1.08+golfer.rise*0.48,0.035)+shift
	pelvis.rotation.y=hip_turn
	var torso: Node3D=golfer.get_node("SwingTorso")
	torso.position=Vector3(0,1.12+golfer.rise,0)+shift
	var rock:=(0.14*back-0.18*through)*strength
	var side_bend:=rock if putting else turn*(0.17*back-0.13*delivery*(1.0-through)-0.065*through)
	var hinge: float=-0.41+0.34*turn*through
	# Turn about the inclined spine; rotating the hinge around world-up throws the
	# head and shoulders sideways during the transition.
	torso.basis=Basis(Vector3.RIGHT,hinge)*Basis(Vector3.BACK,side_bend)*Basis(Vector3.UP,chest_turn)
	if putting:
		var midpoint:=Vector3(0,0.60,-0.06)
		torso.basis=Basis(Vector3.BACK,rock)*Basis(Vector3.RIGHT,hinge)
		torso.position+=Basis(Vector3.RIGHT,hinge)*midpoint-torso.basis*midpoint
	var head: Node3D=torso.get_node("HeadPivot")
	var address_head:=Vector3(0,1.12+golfer.rise,0)+Basis(Vector3.RIGHT,-0.41)*Vector3(0,0.92,-0.16)
	var finish_head:=torso.transform*Vector3(0,0.92,-0.16)
	var track:=smoothstep(0.12,0.92,through)*turn
	var eyes:=address_head+Vector3(shift.x*0.27,shift.y*0.68,0)
	head.position=torso.transform.affine_inverse()*eyes.lerp(finish_head,track)
	head.basis=torso.basis.inverse()*Basis.from_euler(Vector3(-0.43+0.38*track,-0.12*turn*back+1.46*track,-0.035*turn*back))
	_pose_stance(pelvis,shift,back,through,opening,turn,putting)

	var grip:=ADDRESS_GRIP
	var club_dir:=ADDRESS_SHAFT.normalized()
	if putting:
		# Rock the shoulders, arms and shaft as a triangle; keep the wrists quiet.
		var pivot:=torso.transform*Vector3(0,0.60,-0.06)
		var pendulum:=Basis(Vector3.BACK,rock)
		grip=pivot+pendulum*(grip-pivot)
		club_dir=pendulum*club_dir
	else:
		# The hands trace one inclined arc around the chest. The separate shaft
		# angle keeps the trail wrist set on the way down, then releases through impact.
		var plane_up:=Vector3(0,0.90,0.66).normalized()
		var hand_angle:=amplitude*(2.14*back-2.43*through)
		var hand_plane:=Vector3(0,0.95,0.31).normalized()
		grip+=0.67*(Vector3.RIGHT*sin(hand_angle)+hand_plane*(1.0-cos(hand_angle)))
		grip.y+=amplitude*(0.075*back*back+0.11*through*through)
		var wrap:=smoothstep(0.54,0.97,through)*turn
		grip+=Vector3(-0.25,0.18,0.22)*wrap
		var set_wrist:=smoothstep(0.12,0.94,back)
		if downswing:
			set_wrist=1.0-pow(1.0-back,2.4)
		var release:=1.0-pow(1.0-through,1.55)
		var shaft_angle:=asin(club_dir.x)+hand_angle+pow(amplitude,1.65)*(2.12*set_wrist-1.62*release)
		# Unwind in the swing plane before tilting towards the finish.
		# A partial shot can be directly opposite the full finish vector,
		# where a shortest-path slerp flips the shaft from one side to the other.
		var finish := Vector3(0.96,-0.22,0.17).normalized()
		var plane_normal := Vector3.RIGHT.cross(plane_up)
		var finish_angle := atan2(finish.x, -finish.dot(plane_up)) - TAU
		shaft_angle = lerpf(shaft_angle, finish_angle * amplitude, wrap)
		var tilt := asin(finish.dot(plane_normal)) * wrap
		club_dir=Vector3.RIGHT*sin(shaft_angle)-plane_up*cos(shaft_angle)
		club_dir = club_dir*cos(tilt) + plane_normal*sin(tilt)
	_pose_grip(torso,grip,club_dir,back*turn,through*turn)

func _pose_stance(pelvis: Node3D,shift: Vector3,back: float,through: float,opening: float,turn: float,putting: bool) -> void:
	var setup_width: float=0.0 if putting else pow(Data.SHOT_STYLES[style_index()].swing,1.25)
	var stance_width:=0.22 if putting else lerpf(0.23,0.30,setup_width)
	for side in [-1,1]:
		var trail: bool=side==1
		var hip:=pelvis.transform*Vector3(side*0.158,0.07,0)
		var shoe: Node3D=golfer.get_node("Shoe%d"%side)
		var roll:=turn*(0.14*opening+0.87*through) if trail else 0.0
		var flare:=0.17 if not trail and not putting else 0.0
		shoe.rotation=Vector3(-roll,0.77*turn*through if trail else flare,0)
		# Pivot the trail foot on the toe. The lead heel remains on the sampled lie.
		var sole_point:=Vector3(0,-0.075,-0.143 if trail else 0.10)
		var support:=Vector3(side*stance_width,0,sole_point.z-0.08)
		var world_support:=golfer.to_global(support)
		support.y=golfer.to_local(course.ground_point(world_support.x,world_support.z)).y
		shoe.position=support-shoe.basis*sole_point
		var ankle:=shoe.transform*Vector3(0,0.04,0.10)
		var knee:=Vector3(side*lerpf(0.18,0.23,setup_width),0.64+golfer.rise*0.25+shift.y*0.58,-0.105)
		if trail:
			knee+=Vector3(-0.07*opening-0.22*through,0.02*back,-0.105*through)*turn
		else:
			knee+=Vector3(0.12*back-0.09*through,-0.042*back,0.075*through)*turn
		golfer.get_node("Thigh%d"%side).pose(hip,knee)
		golfer.get_node("Shin%d"%side).pose(knee,ankle)

func _pose_grip(torso: Node3D,grip: Vector3,club_dir: Vector3,back: float,through: float) -> void:
	var inv:=torso.transform.affine_inverse()
	# Both hands share the handle. Constrain its centre against the correct hand
	# separation so that even the widest golfer keeps both upper arms attached.
	if back+through>0.0001:
		for iteration in range(3):
			for side in [-1,1]:
				var shoulder: Vector3=torso.transform*Vector3(side*0.28*golfer.build,0.60,-0.06)
				var offset: Vector3=club_dir*side*HAND_SPACING
				var reach:=grip+offset-shoulder
				if reach.length()>0.815:
					grip=shoulder+reach.normalized()*0.815-offset
	for i in range(2):
		var side:=float(i*2-1)
		var shoulder:=Vector3(side*0.28*golfer.build,0.60,-0.06)
		var hand: Vector3=inv*(grip+club_dir*side*HAND_SPACING)
		var delta:=hand-shoulder
		var distance:=maxf(0.001,delta.length())
		var axis:=delta/distance
		# The trail elbow folds down near the ribs; the lead elbow bends around the
		# body after release so that the hands clear the lead shoulder at the finish.
		var pole:=Vector3(side*0.55,-0.51,0.61)
		pole.x+=side*0.24*(back if i==1 else through)
		var bend_dir: Vector3=(pole-axis*pole.dot(axis)).normalized()
		var extension := smoothstep(0.0, 0.42, back + through)
		var upper := lerpf(0.410, 0.43, extension)
		var forearm := lerpf(0.383, 0.40, extension)
		var along: float=(upper*upper-forearm*forearm+distance*distance)/(2.0*distance)
		# In the finish the trail forearm comes around the head. Resolve the elbow
		# on the outward side of its IK circle, leaving the face and cap clear.
		var head_local: Vector3=torso.get_node("HeadPivot").position
		var away:=shoulder+axis*along-head_local
		var outward: Vector3=away.slide(axis).normalized()
		bend_dir=bend_dir.slerp(outward,smoothstep(0.47,0.83,through))
		var elbow:=shoulder+axis*along+bend_dir*sqrt(maxf(0.0001,upper*upper-along*along))
		swing_parts[i*3].pose(shoulder,elbow)
		swing_parts[i*3+1].pose(elbow,hand)
		var palm: Node3D=swing_parts[i*3+2]
		palm.position=hand
	var tip:=grip+club_dir*Character.SHAFT_LENGTH
	var shaft: MeshInstance3D=swing_parts[6]
	shaft.position=inv*((grip+tip)*0.5)
	var offset: Vector3=golfer.strike_offset(club,ball.mesh.radius/Character.PLAYER_SCALE)
	# Rotate the head with the swing plane, avoiding a half-turn quaternion flip
	# when the shaft crosses the direction opposite its address orientation.
	var plane_normal:=Vector3.RIGHT.cross(Vector3(0,0.90,0.66).normalized())
	var base_direction:=ADDRESS_SHAFT.normalized()
	var rotation_axis:=Vector3.BACK if club==13 else plane_normal
	var club_rotation:=Basis(rotation_axis,base_direction.slide(rotation_axis).signed_angle_to(club_dir.slide(rotation_axis),rotation_axis))
	club_rotation=Basis(Quaternion((club_rotation*base_direction).normalized(),club_dir))*club_rotation
	# Keep the clubhead, winding and both palms in a single rotating frame.
	# Computing three shortest-arc quaternions can twist the grip at the top.
	var palm_basis := inv.basis * club_rotation * Basis(Quaternion(Vector3.DOWN,base_direction))
	shaft.basis = palm_basis * Basis(Vector3.RIGHT, PI)
	# The elbow line can point along the shaft. As its projection shrinks,
	# use the shoulder turn to guide the grip smoothly through the crossing.
	var across: Vector3 = swing_parts[4].position - swing_parts[1].position
	var wrist_axis := (palm_basis.inverse() * across).slide(Vector3.UP)
	var guide := Vector3.RIGHT.rotated(Vector3.UP, 2.3*(through-back))
	wrist_axis += guide * .25 * (1.0 - smoothstep(.0,.43,wrist_axis.length()))
	var roll := Vector3.RIGHT.signed_angle_to(wrist_axis, Vector3.UP)
	swing_parts[2].basis = palm_basis * Basis(Vector3.UP, roll - 0.43)
	swing_parts[5].basis = palm_basis * Basis(Vector3.UP, roll + 0.40)
	swing_parts[7].basis=inv.basis*club_rotation
	swing_parts[7].position=inv*tip+swing_parts[7].basis*offset
	golfer.update_skin(club,offset)

func _animate_stroke(elapsed: float) -> void:
	const TOP:=0.55
	const FINISH:=1.50
	var strength:=stroke_extent if state=="flight" else 1.0
	if elapsed<TOP:
		_pose_swing(-2.25*smoothstep(0.0,TOP,elapsed),false,strength)
	elif elapsed<IMPACT_TIME:
		var t: float=(elapsed-TOP)/(IMPACT_TIME-TOP)
		_pose_swing(-2.25*(1.0-t*t*(1.6-0.6*t)),true,strength)
	else:
		var t:=clampf((elapsed-IMPACT_TIME)/(FINISH-IMPACT_TIME),0.0,1.0)
		_pose_swing(2.25*(1.0-pow(1.0-t,3.0)),true,strength)

func _extent_from_launch() -> float:
	if club==13:
		# The impulse already includes slope and friction along this exact putt.
		return clampf(velocity.length()/5.5,0.18,1.24)
	# Horizontal speed times the initial ballistic flight time recovers the
	# committed carry, including partial wedges, from the values shared online.
	var flight_time:=2.0*velocity.y/flight_gravity
	var carry:=Vector2(velocity.x,velocity.z).length()*flight_time
	var stock:=maxf(0.01,shot_range*YARD*lie_factor())
	return lerpf(0.18,1.0,sqrt(clampf(carry/stock,0.0,1.0)))

func _sync_ball_visual(simulation_step:=false) -> void:
	ball.position=ball_visual_position(ball_pos,simulation_step)
	# The terrain doesn't cast shadows. Shade the cover as the lip cuts off
	# the light, including interpolated replay samples and online seat colours.
	var depth := 0.0
	if _cup_offset(ball_pos).length_squared() < Course.CUP_RADIUS * Course.CUP_RADIUS:
		depth=course.height_at(ball_pos.x,ball_pos.z)+BALL_RADIUS-ball.position.y
	var color: Color=Data.SEAT_COLORS[player_index] if online.active else BALL_COLOR
	ball.material_override.albedo_color=color.darkened(0.72*smoothstep(0.0,Course.CUP_DEPTH*0.8,depth))

func ball_visual_position(lie: Vector3, simulation_step:=false) -> Vector3:
	# The simulation stores rolling centres at a fixed clearance. Rest the
	# rendered cover on the same ground while keeping scores and snapshots stable.
	var center:=lie+Vector3.UP*(BALL_RADIUS-BALL_GROUND_CLEARANCE)
	if not simulation_step and _cup_offset(lie).length_squared() >= Course.CUP_RADIUS * Course.CUP_RADIUS:
		# Clamp interpolated and restored lies to grass, leaving the opening clear.
		center.y=maxf(center.y,course.height_at(center.x,center.z)+BALL_RADIUS)
	return center

func _align_golfer() -> void:
	# Feet run along the target line; the golfer faces across it toward the ball.
	golfer.align(aim)
	var offset: Vector3=golfer.strike_offset(club,ball.mesh.radius/Character.PLAYER_SCALE)
	var contact_local := ADDRESS_GRIP + ADDRESS_SHAFT.normalized() * Character.SHAFT_LENGTH + offset
	golfer.position = ball.position - golfer.basis * contact_local
	_pose_swing(0)

func start_round() -> void:
	if online.active and not online.applying: return
	hud.reset_golfer_picks()
	if is_web(): remote_timing_enabled=false
	focus_paused=false
	round_tees=0 if mode==CLOSEST_TO_PIN or practice_active else tees
	players.clear(); hole_index=0; player_index=0; skin_pot=1; last_shot=""; help_open=false; record_notice=""
	breakfast_offer=false; pending_shot_records.clear(); breakfast_flash=0.0
	if mode==CLOSEST_TO_PIN: round_length=3
	if tour.active: round_holes=tour.stop.holes.duplicate()
	elif practice_active: round_holes=[13]
	elif mode==CLOSEST_TO_PIN: round_holes=challenge_holes().duplicate()
	elif round_length==3 and amen_corner: round_holes=Data.COURSES[course_index].trio.duplicate()
	else: round_holes=select_round_holes(round_length,nine_side)
	round_position=tour.starting_position() if tour.active else 0
	hole_index=round_holes[round_position]
	if mode==1 and player_count<2: player_count=2
	for i in range(player_count):
		players.append({"golfer":roster[i],"tag":player_tags[i],"scores":[],"strokes":0,"pos":Vector3.ZERO,"done":false,"skins":0,"breakfast_used":false,"challenge_results":[],"challenge_shot":{}})
	start_hole()

func select_round_holes(count: int,side: int) -> Array:
	var holes: Array=[]
	if count==9:
		for i in range(9): holes.append(i+side*9)
	else:
		for i in range(18): holes.append(i)
		if count==3: holes.shuffle(); holes=holes.slice(0,3)
	return holes

func build_current_hole() -> void:
	# The Old Course has just two short holes. Its final challenge visits the
	# eighth again, playing to the other side of the shared putting surface.
	var alternate: bool = mode == CLOSEST_TO_PIN and round_position == 2 and round_holes[0] == hole_index
	# Practice uses its own central cup on Chinese Fir so all three fixed
	# stations retain the intended lies when the tournament flag moves.
	course.build(hole_index, round_tees, course_index, alternate or practice_active)
	if not course.boards.is_empty() and mode != CLOSEST_TO_PIN and not practice_active:
		preload("res://game/augusta_boards.gd").post_scores(course.boards, players, round_holes)

func start_hole() -> void:
	breakfast_offer=false; pending_shot_records.clear()
	online.recap=""
	build_current_hole()
	wind=Vector2(sin(hole_index*2.6+0.7),cos(hole_index*1.7))*float(3+hole_index%7)
	for p in players:
		p.strokes=0; p.pos=course.tee; p.done=false; p.challenge_shot={}
	if tour.active: tour.prepare_hole()
	player_index=0; hole_done=false; overview=false; last_shot=""
	_prepare_turn()

func _prepare_turn() -> void:
	# Resolve recommendations from this turn's golfer even when entering from
	# the menu with a different player slot selected.
	state="aim"
	cup_motion=null
	lip_bounce=false
	ball_pos=players[player_index].pos
	if online.active: sync_group_balls()
	last_safe=ball_pos
	_sync_ball_visual()
	ball.visible=true
	planned_power = 0.0
	shot_style=0
	club=_recommended_club()
	# Use the shortest useful wedge scale on approaches, retaining loft in sand.
	if club >= 9 and club <= 12:
		var stock := club_range()*lie_factor()
		if distance_to_pin() <= stock*Data.SHOT_STYLES[2].range and course.lie_at(ball_pos)!="BUNKER":
			shot_style=2
		elif distance_to_pin() <= stock*Data.SHOT_STYLES[1].range:
			shot_style=1
	spin=0; focus_paused=false
	if tour.active and players[0].strokes==0 and tour.stop.has("club"):
		club=tour.stop.club
		shot_style=tour.stop.get("style",0)
	_set_initial_aim()
	cancel_swing_input()
	trail.clear(); _draw_trail(); _build_golfer()
	impact_pending=false
	_align_golfer()
	_update_camera(1.0,true)
	_update_marker()

func _set_initial_aim() -> void:
	var pin: Vector3 = course.pin - ball_pos
	aim = atan2(pin.x, -pin.z)
	if practice_active or club != 0 or Data.holes(course_index)[hole_index][1] == 3 or not ball_pos.is_equal_approx(course.tee):
		return
	# Keep the flag in play on drivable par 4s, allowing 10% for rollout.
	var carry := club_range() * YARD
	if Vector2(pin.x, pin.z).length() <= carry * 1.1:
		return
	var carry_z := ball_pos.z - carry
	aim = atan2(course.center_x(carry_z) - ball_pos.x, ball_pos.z - carry_z)
	# Refine the landing row on uphill and downhill drives. Leave crosswind,
	# release and rollout to the golfer.
	var landing: Vector3 = ShotGuide.predict(self).target
	aim = atan2(course.center_x(landing.z) - ball_pos.x, ball_pos.z - landing.z)

func has_parked_ball(index: int) -> bool:
	if index==player_index or index>=players.size(): return false
	var p: Dictionary=players[index]
	if p.strokes==0: return false
	return not p.done or (p.challenge_shot.get("valid",false) and not p.challenge_shot.get("holed",false))

func sync_group_balls() -> void:
	# Reuse the live ball mesh. Other lies are visual only and never collide.
	var material: StandardMaterial3D=ball.material_override
	material.albedo_color=Data.SEAT_COLORS[player_index] if online.active else BALL_COLOR
	while online.active and parked_balls.size()<players.size():
		var other:=MeshInstance3D.new()
		other.mesh=ball.mesh
		var cover:=material.duplicate() as StandardMaterial3D
		cover.albedo_color=Data.SEAT_COLORS[parked_balls.size()]
		other.material_override=cover
		add_child(other)
		parked_balls.append(other)
	for i in range(parked_balls.size()):
		parked_balls[i].visible=online.active and has_parked_ball(i)
		if parked_balls[i].visible: parked_balls[i].position=ball_visual_position(players[i].pos)

func distance_to_pin() -> float:
	if cup_motion != null and cup_motion.center.y < 0.0: return 0.0
	return _cup_offset(ball_pos).length()/YARD

func _recommended_club() -> int:
	var dist: float=distance_to_pin()
	if course.lie_at(ball_pos)=="GREEN" or (dist<10 and course.lie_at(ball_pos)!="BUNKER"): return 13
	if course.lie_at(ball_pos)=="BUNKER" and dist<100: return 11
	for i in range(12,-1,-1):
		if Data.golfer_carry(active_golfer(),i)*lie_factor(i) >= dist*0.97: return i
	return 0

func lie_factor(for_club: int=-1) -> float:
	match course.lie_at(ball_pos):
		"FIRST CUT": return 0.92
		"NATIVE SAND": return 0.76
		"SECOND CUT": return 0.8
		"BUNKER": return 0.68 if (club if for_club<0 else for_club)>=9 else 0.42
	return 1.0

func club_range(for_club: int = -1) -> float:
	var selected := club if for_club < 0 else for_club
	if selected==13:
		if state in ["flight","result","replay"] or (state=="pause" and previous_state in ["flight","result","replay"]): return shot_range
		return clampf(distance_to_pin()*1.7,6.0,35.0)
	return Data.golfer_carry(active_golfer(),selected,shot_style if selected >= 9 and selected <= 12 else 0)

func active_golfer() -> int:
	if state in ["menu","name_entry","calibration","leaderboard"]: return int(roster[active_slot])
	return int(players[player_index].golfer) if not players.is_empty() else int(roster[active_slot])

func pressure_reason() -> String:
	if practice_active or players.is_empty() or state!="aim": return ""
	if mode==CLOSEST_TO_PIN:
		return "FINAL PIN" if round_position==round_holes.size()-1 else ""
	if mode==1 and skin_pot>=2: return "CARRYOVER SKIN"
	var strokes: int=players[player_index].strokes
	if club==13 and course.lie_at(ball_pos)=="GREEN" and strokes>0:
		var relative: int=strokes+1-Data.holes(course_index)[hole_index][1]
		if relative<0: return "BIRDIE PUTT" if relative==-1 else "EAGLE PUTT" if relative==-2 else "ALBATROSS PUTT"
	return ""

func contact_speed() -> float:
	return contact_difficulty()*(Data.pressure_speed(active_golfer()) if pressure_reason()!="" else 1.0)

func contact_error_scale() -> float:
	return Data.face_error_scale(active_golfer(),club,style_index())

func roll_resistance(lie: String) -> float:
	match lie:
		"GREEN": return 1.3
		"BRIDGE": return 1.6
		"ROAD": return 1.1
		"FIRST CUT": return 3.5
		"NATIVE SAND": return 5.8
		"SECOND CUT": return 5.0
		"BUNKER": return 9.0
	return 2.8

func putt_launch_speed(distance: float,direction: Vector3) -> float:
	# Power describes intended roll distance, not a starting-lie-only impulse.
	# Integrate the same resistance used by rolling physics along the aimed path.
	var steps: int=maxi(1,ceili(distance/0.20))
	var ds: float=distance/steps
	var energy: float=0.0
	var required: float=0.0
	var previous_height: float=course.height_at(ball_pos.x,ball_pos.z)
	for i in range(steps):
		var midpoint: Vector3=ball_pos+direction*((i+0.5)*ds)
		var endpoint: Vector3=ball_pos+direction*((i+1)*ds)
		var height: float=course.height_at(endpoint.x,endpoint.z)
		energy+=roll_resistance(course.lie_at(midpoint))*ds+9.81*0.7*(height-previous_height)
		required=maxf(required,energy)
		previous_height=height
	return sqrt(2.0*maxf(0.01,required))

func contact_difficulty() -> float:
	match course.lie_at(ball_pos):
		"FIRST CUT": return 1.25
		"NATIVE SAND": return 1.70
		"SECOND CUT": return 1.60
		"BUNKER": return 1.90
	return 1.0

func aim_direction() -> Vector3:
	return Vector3(sin(aim),0,-cos(aim))

func adjust_aim(angle: float) -> void:
	if not can_plan(): return
	# A single adjustment on a long green should move the line by inches.
	aim += angle * (0.25 if club == 13 else 1.0)
	_update_marker()

func _update_marker() -> void:
	if state != "aim": return
	_align_golfer()
	preview = ShotGuide.predict(self,preview_power())
	marker.position = preview.target
	marker.scale = Vector3.ONE*(0.3 if club == 13 else 1.0)

func change_spin() -> void:
	if not can_plan(): return
	spin=(spin+2)%3-1
	_update_marker()

func toggle_speed() -> void:
	if state == "flight" and not online.active and not help_open:
		fast_flight = not fast_flight

func change_club(delta: int) -> void:
	select_club(club+delta)

func shoot(power: float, error: float=0.0, path: float=0.0) -> void:
	if not can_control_turn() or state!="aim": return
	breakfast_offer=not tour.active and not practice_active and mode!=CLOSEST_TO_PIN and round_position==0 and players[player_index].strokes==0 and not players[player_index].breakfast_used and ball_pos.distance_to(course.tee)<0.5
	pending_shot_records.clear()
	record_notice=""
	shot_range=club_range()
	var requested_power: float=power
	var excess: float=clampf(power-1.0,0,0.6)
	power=ShotGuide.contact_power(power)
	# Forgiveness changes face deviation, never adds random spread or fixes aim.
	# Apply before overswing so specialists still pay the full overswing penalty.
	error*=contact_error_scale()
	# During the hold, the highlighted band guarantees a square face. Ease
	# just outside it so a near miss does not suddenly veer off the line.
	var pure := power_ready() and absf(error) <= PURE_CONTACT
	if power_ready():
		error *= smoothstep(PURE_CONTACT, PURE_CONTACT*2.0, absf(error))
	error=clampf(error+excess*(0.6+0.4*sin((swing_clock-player_timing_offset())*9.0)),-1,1)
	tree_hits.clear()
	players[player_index].strokes+=1
	shot_origin=ball_pos; last_safe=ball_pos; trail_tick=0.0; trail.clear(); trail.append(shot_origin); bounced=false; shot_time=0; shot_distance=0
	shot_carry=0; shot_roll=0; shot_landed=club==13; shot_face=error; shot_start_angle=error*0.14+path*0.045
	shot_quality=clampf(1.0-absf(error)*2,0,1)
	var shot_aim: float=aim+error*0.14+path*0.045
	curve_rate=(error-path)*0.065 if club!=13 else 0.0
	shot_shape=shape_name(error,path)
	var dir:=Vector3(sin(shot_aim),0,-cos(shot_aim))
	velocity=ShotGuide.launch_velocity(self,dir,power)
	in_air=club!=13
	fast_flight=false
	state="flight"; dragging=false; keyboard_charge=false; overview=false
	swing_elapsed=0; impact_pending=true
	stroke_extent=_extent_from_launch()
	last_shot="%d%% POWER  ·  %s" % [roundi(power*100),shot_shape]
	if pure: last_shot += "  ·  PURE"
	if excess>0: last_shot="OVERSWING %d%% · %d%% CONTACT · %s"%[roundi(requested_power*100),roundi(power*100),shot_shape]
	if online.active: online.publish("shot")

func _physics_process(delta: float) -> void:
	if state!="flight": return
	if online.active and online.pending: return
	# Extra fixed ticks preserve cup checks, bounces and hazard crossings.
	var ticks := 4 if fast_flight and not online.active and not impact_pending else 1
	var new_sample := false
	for i in range(ticks):
		_step_flight(delta)
		if state != "flight": break
		trail_tick+=delta
		if trail_tick>0.04:
			new_sample=true; trail_tick=0; trail.append(ball_pos)
			if trail.size()>240: trail.pop_front()
	if new_sample: _draw_trail()

func _step_flight(delta: float) -> void:
	const SWISH_TIME := IMPACT_TIME-SwingAudio.SWISH_LEAD
	if sound_enabled and impact_pending and club!=13 and swing_elapsed<SWISH_TIME and swing_elapsed+delta>=SWISH_TIME:
		audio.swish(velocity.length())
	swing_elapsed+=delta
	_animate_stroke(swing_elapsed)
	if impact_pending:
		if swing_elapsed<IMPACT_TIME: return
		impact_pending=false
		if sound_enabled: audio.strike(club,velocity.length(),shot_quality,course.lie_at(shot_origin))
	# Fixed substeps keep fast drives and cup crossings stable on slow frames.
	var dt: float=delta/ShotGuide.SUBSTEPS
	for sub in range(ShotGuide.SUBSTEPS):
		if state!="flight": break
		shot_time+=dt
		if cup_motion != null:
			_step_cup(ball_pos,dt)
		elif in_air:
			_step_air(dt)
		else:
			_step_roll(dt)
		if state=="flight" and shot_time>30: _finish_shot()
	_sync_ball_visual(state=="flight")

func _step_air(dt: float) -> void:
	var old := ball_pos
	var horizontal := Vector3(velocity.x,0,velocity.z).rotated(Vector3.UP,-curve_rate*dt)
	velocity.x=horizontal.x; velocity.z=horizontal.z
	velocity+=ShotGuide.flight_acceleration(Vector2.ZERO if lip_bounce else wind,flight_gravity)*dt
	ball_pos+=velocity*dt
	if not course.walls.is_empty(): _resolve_walls(old)
	_resolve_trees(old)
	var ground: float=course.height_at(ball_pos.x,ball_pos.z)+BALL_GROUND_CLEARANCE
	if ball_pos.y>ground:
		_track_shot_segment(old)
		return

	# Resolve touchdown on the sloped plane before applying turf bounce.
	# A fast approach can travel a cup radius in a single substep.
	if _near_cup_segment(old):
		var start_height: float=old.y-course.height_at(old.x,old.z)-BALL_GROUND_CLEARANCE
		var descent := start_height + (ground-ball_pos.y)
		var crossing := clampf(start_height/maxf(0.000001,descent),0,1)
		ball_pos=old.lerp(ball_pos,crossing)
		ground=course.height_at(ball_pos.x,ball_pos.z)+BALL_GROUND_CLEARANCE
		var entry := _cup_offset(ball_pos)
		if entry.length_squared()<Course.CUP_RADIUS*Course.CUP_RADIUS:
			_track_shot_segment(old)
			shot_landed=true
			velocity.y=-descent/dt
			cup_motion=CupMotion.new(entry,velocity)
			_step_cup(ball_pos,dt*(1.0-crossing))
			return

	_track_shot_segment(old)
	shot_landed=true
	ball_pos.y=ground
	var lie: String=course.lie_at(ball_pos)
	if lie in ["WATER","OUT OF BOUNDS"]: _penalty(lie); return
	if sound_enabled: audio.land(lie,absf(velocity.y))
	if lip_bounce:
		# The lip already absorbed the impact. Let the hop run out
		# without applying the original club's landing loss again.
		velocity.y=0.0
		velocity*=0.85
		in_air=false
		lip_bounce=false
	elif not bounced and club<9 and lie!="BUNKER" and absf(velocity.y)>5:
		velocity.y=absf(velocity.y)*0.16
		velocity.x*=0.32; velocity.z*=0.32; bounced=true
	else:
		velocity.y=0
		var retention: float=0.4 if bounced else Data.SHOT_STYLES[style_index()].landing
		velocity.x*=retention; velocity.z*=retention
		if club>=9: velocity*=0.5 if spin==1 else 1.0
		in_air=false

func _step_roll(dt: float) -> void:
	var old := ball_pos
	var lie: String=course.lie_at(ball_pos)
	if lie in ["WATER","OUT OF BOUNDS"]: _penalty(lie); return
	velocity=ShotGuide.roll_velocity(course,ball_pos,velocity,roll_resistance(lie),dt)
	ball_pos+=velocity*dt
	ball_pos.y=course.height_at(ball_pos.x,ball_pos.z)+BALL_GROUND_CLEARANCE
	if not course.walls.is_empty(): _resolve_walls(old)
	_resolve_trees(old)
	if _near_cup_segment(old):
		var start := _cup_offset(old)
		var finish := _cup_offset(ball_pos)
		var fraction := CupMotion.entry_fraction(start,finish)
		if fraction >= 0.0:
			cup_motion=CupMotion.new(start.lerp(finish,fraction),velocity)
			_step_cup(old,dt*(1.0-fraction))
			return
	_track_shot_segment(old)
	if velocity.length()<ShotGuide.STOP_SPEED: _finish_shot()

func _cup_offset(pos: Vector3) -> Vector2:
	return Vector2(pos.x-course.pin.x,pos.z-course.pin.z)

func _near_cup_segment(old: Vector3) -> bool:
	return absf(ball_pos.x-course.pin.x)<=Course.CUP_RADIUS+absf(old.x-ball_pos.x) \
		and absf(ball_pos.z-course.pin.z)<=Course.CUP_RADIUS+absf(old.z-ball_pos.z)

func _step_cup(old: Vector3, dt: float) -> void:
	var outcome := cup_motion.advance(dt)
	var center := cup_motion.center
	ball_pos=course.ground_point(course.pin.x+center.x,course.pin.z+center.z,
		BALL_GROUND_CLEARANCE+center.y-BALL_RADIUS)
	velocity=cup_motion.velocity
	in_air=velocity.y>0 and outcome==CupMotion.Outcome.OUT
	lip_bounce=in_air
	if lip_bounce:
		# Convert the lip-relative rebound back to world vertical speed.
		var grade: Vector2 = course.mapped.cup_grade if course.mapped != null else Vector2.ZERO
		velocity.y += grade.dot(Vector2(velocity.x,velocity.z))
	curve_rate=0.0
	_track_shot_segment(old)
	if outcome == CupMotion.Outcome.MOVING: return
	cup_motion=null
	if outcome == CupMotion.Outcome.HOLED:
		_sink()

func _resolve_walls(old: Vector3) -> void:
	var a:=Vector2(old.x,old.z)
	var b:=Vector2(ball_pos.x,ball_pos.z)
	# Stone coping follows the terrain. Raised panels and posts have
	# explicit heights so a low ball can roll under a scoring tower.
	for wall in course.walls:
		var point := Geometry2D.get_closest_point_to_segment(b,wall[0],wall[1])
		var crossing = Geometry2D.segment_intersects_segment(a,b,wall[0],wall[1])
		if crossing != null:
			point = crossing
		elif b.distance_squared_to(point)>0.36*0.36: continue
		if wall.size() == 4:
			if ball_pos.y < wall[2] or ball_pos.y > wall[3]: continue
		elif ball_pos.y>course.height_at(point.x,point.y)+1.55: continue
		var normal: Vector2 = (wall[1]-wall[0]).orthogonal().normalized()
		if normal.dot(a-point)<0: normal = -normal
		var horizontal := Vector2(velocity.x,velocity.z)
		if horizontal.dot(normal)<0:
			horizontal = horizontal.bounce(normal)*0.62
			velocity.x=horizontal.x; velocity.z=horizontal.y
			b = point + normal*0.37
			ball_pos.x=b.x; ball_pos.z=b.y

func _resolve_trees(old: Vector3) -> void:
	const CANOPY_RADIUS: float=3.5
	var a:=Vector2(old.x,old.z)
	var b:=Vector2(ball_pos.x,ball_pos.z)
	# Terrain height is expensive on the creek hole. Reject distant trees
	# before sampling it, keeping the entire swept path for fast shots.
	var bounds:=Rect2(a,Vector2.ZERO).expand(b).grow(CANOPY_RADIUS)
	for i in range(course.trees.size()):
		var tree: Vector3=course.trees[i]
		var center:=Vector2(tree.x,tree.z)
		if not bounds.has_point(center): continue
		var base: float=course.height_at(tree.x,tree.z)
		var height: float=(tree.y-base)*2.0
		if ball_pos.y>base+height or ball_pos.y<base: continue
		if ball_pos.y>base+height*0.48:
			if b.distance_to(center)<CANOPY_RADIUS and not tree_hits.has(i):
				velocity*=0.72; tree_hits[i]=true
			continue
		# Swept trunk collision, including an escape path from an overlapping lie.
		var radius: float=0.52
		var nearest: Vector2=Geometry2D.get_closest_point_to_segment(center,a,b)
		if nearest.distance_to(center)>=radius: continue
		var direction: Vector2=b-a
		var contact: Vector2=a
		if a.distance_to(center)>=radius and direction.length_squared()>0.000001:
			var offset: Vector2=a-center
			var qa: float=direction.length_squared(); var qb: float=2*offset.dot(direction)
			var qc: float=offset.length_squared()-radius*radius
			var t: float=(-qb-sqrt(maxf(0,qb*qb-4*qa*qc)))/(2*qa)
			contact=a+direction*clampf(t,0,1)
		var normal: Vector2=(contact-center).normalized()
		if normal.length_squared()<0.1: normal=direction.normalized() if direction.length_squared()>0 else Vector2.RIGHT
		var horizontal:=Vector2(velocity.x,velocity.z)
		if horizontal.dot(normal)<0: horizontal=horizontal.bounce(normal)*0.45
		velocity.x=horizontal.x; velocity.z=horizontal.y
		if b.distance_to(center)<radius or horizontal.dot(normal)>=0:
			var separated: Vector2=center+normal*(radius+0.025)
			# Keep already-outward travel instead of dragging it back into the trunk.
			if a.distance_to(center)<radius and (b-center).dot(normal)>radius: separated=b
			ball_pos.x=separated.x; ball_pos.z=separated.y
			b=separated
			bounds=Rect2(a,Vector2.ZERO).expand(b).grow(CANOPY_RADIUS)

func _water_drop() -> Vector3:
	# Walk back toward the shot's origin using the same pond/creek data as physics.
	# Stop at the first playable bank, with a metre of clearance from the water.
	var direction := Vector3(last_safe.x-ball_pos.x,0,last_safe.z-ball_pos.z)
	var distance := direction.length()
	if distance < 0.001: return last_safe
	direction /= distance
	for step in range(1, ceili(distance / 0.25) + 1):
		var probe := ball_pos + direction * minf(step * 0.25, distance)
		if course.lie_at(probe) in ["WATER", "OUT OF BOUNDS"]: continue
		var drop := probe + direction * minf(1.0, maxf(0.0, distance-step*0.25))
		if course.lie_at(drop) in ["WATER", "OUT OF BOUNDS"]: continue
		return course.ground_point(drop.x,drop.z,0.22)
	return last_safe

func _penalty(reason: String) -> void:
	if tour.active and state!="flight": return
	if sound_enabled and reason=="WATER": audio.splash()
	if mode==CLOSEST_TO_PIN:
		_finish_challenge_shot(false,reason)
		return
	players[player_index].strokes+=1
	ball_pos=_water_drop() if reason=="WATER" else last_safe
	_sync_ball_visual()
	var relief: String="Drop near the water." if reason=="WATER" else "Replay from your previous lie."
	_finish_shot(reason+" · +1 PENALTY", shot_comment("PENALTY")+" · "+relief)

func _sink() -> void:
	if tour.active and state!="flight": return
	if sound_enabled: audio.sink(practice_active or players[player_index].strokes<=Data.holes(course_index)[hole_index][1])
	# Keep the final sample below the rim when playing the shot back.
	ball_pos=course.ground_point(course.pin.x,course.pin.z,BALL_GROUND_CLEARANCE-Course.CUP_DEPTH)
	_sync_ball_visual(true)
	ball.visible=false
	velocity=Vector3.ZERO
	in_air=false
	if practice_active:
		_finish_shot("IN THE CUP!", shot_measurements()+" · Right in the cup."); return
	if mode==CLOSEST_TO_PIN:
		_finish_challenge_shot(true)
		_begin_replay("BULLSEYE · 100 POINTS")
		return
	players[player_index].done=true
	result_title=Data.score_name(players[player_index].strokes,Data.holes(course_index)[hole_index][1])
	result_detail="%d strokes · %s" % [players[player_index].strokes,shot_comment("HOLED")]
	state="result"; result_time=0; trail.append(ball_pos)
	if tour.active:
		tour.settled()
		return
	var par: int=Data.holes(course_index)[hole_index][1]
	var origin_yards: float=Vector2(shot_origin.x-course.pin.x,shot_origin.z-course.pin.z).length()/YARD
	var reason: String=""
	if players[player_index].strokes==1:
		_count_hole_in_one(players[player_index].tag)
		reason="HOLE IN ONE"
	elif players[player_index].strokes<=par-2: reason="EAGLE FROM %d YARDS"%roundi(origin_yards)
	elif origin_yards>=28: reason="HOLED FROM %d YARDS"%roundi(origin_yards)
	elif club==13 and origin_yards>=9: reason="DRAINED A %d-FOOT PUTT"%roundi(origin_yards*3.0)
	if reason!="": _begin_replay(reason)
	online.queue_settle()

func _finish_shot(title: String="", detail: String="") -> void:
	if tour.active and state!="flight": return
	if mode==CLOSEST_TO_PIN:
		_finish_challenge_shot()
		return
	velocity=Vector3.ZERO
	players[player_index].pos=ball_pos
	if practice_active:
		var feet := distance_to_pin()*3.0
		drills.record(practice_station,feet,not ball.visible,players[0].strokes>1,records_enabled)
		if title.is_empty():
			title=drills.finish_label(shot_origin, course.pin, ball_pos, feet)
			detail="%s · %s" % [shot_measurements(), drills.next_goal(practice_station,feet)]
	if not practice_active and players[player_index].strokes>=Data.holes(course_index)[hole_index][1]+5:
		players[player_index].done=true
		title="PICKUP · BREAKFAST IS WAITING"
		detail="Maximum score: par + 5. On to the next hole."
	result_title=title if title!="" else shot_comment()
	result_detail=detail if detail!="" else "%s · %s to the cup" % [shot_measurements(),distance_text()]
	state="result"; result_time=0
	if tour.active:
		tour.settled()
		return
	var great: String=""
	if title=="" and club==0 and players[player_index].strokes==1 and course.lie_at(ball_pos) in ["FAIRWAY","FIRST CUT"]:
		if _record("longest_drive",shot_distance,false,players[player_index].tag,"%d yd drive"%roundi(shot_distance)):
			great="PERSONAL BEST DRIVE · %d YARDS"%roundi(shot_distance)
		elif shot_distance>=285: great="ABSOLUTELY CRUSHED · %d YARDS"%roundi(shot_distance)
	var origin_yards: float=Vector2(shot_origin.x-course.pin.x,shot_origin.z-course.pin.z).length()/YARD
	if title=="" and great=="" and origin_yards>=80 and distance_to_pin()<=3.0: great="DART TO %.1f FEET"%(distance_to_pin()*3.0)
	if great!="": _begin_replay(great)
	online.queue_settle()

func _begin_replay(reason: String) -> void:
	if online.active or practice_active: return
	if trail.size()<5 or (qa_mode and not "--qa-replay" in OS.get_cmdline_user_args()): return
	replay_path=trail.duplicate()
	replay_path.append(ball_pos)
	replay_end_position=ball_pos
	replay_time=0.0
	replay_duration=clampf(replay_path.size()*0.022,2.8,5.5)
	replay_title=reason
	replay_return_state="result"
	ball.visible=true
	state="replay"
	trail=replay_path.duplicate()
	_draw_trail()

func _check_round_records() -> void:
	if mode==CLOSEST_TO_PIN or practice_active: return
	for i in range(players.size()):
		if players[i].breakfast_used: continue
		var scores: Array=players[i].scores
		var tag: String=players[i].tag
		if scores.size()==9 and ((round_length==9 and nine_side==0) or round_length==18):
			var total: int=0
			for score in scores: total+=score
			_record("front_nine",total,true,tag,"front nine · %d"%total)
		if scores.size()==9 and round_length==9 and nine_side==1:
			var total: int=0
			for score in scores: total+=score
			_record("back_nine",total,true,tag,"back nine · %d"%total)
		if scores.size()==18 and round_length==18:
			var front: int=0; var back: int=0
			for h in range(9): front+=scores[h]
			for h in range(9,18): back+=scores[h]
			_record("front_nine",front,true,tag,"front nine · %d"%front)
			_record("back_nine",back,true,tag,"back nine · %d"%back)
			_record("course_total",front+back,true,tag,"course total · %d"%(front+back))

func shape_name(face: float,path: float) -> String:
	var difference: float=face-path
	if club==13: return "PUSH" if face>0.25 else "PULL" if face< -0.25 else "ON LINE"
	if absf(difference)<0.12: return "PUSH" if face>0.3 else "PULL" if face< -0.3 else "STRAIGHT"
	if difference>0: return "SLICE" if difference>0.6 else "FADE"
	return "HOOK" if difference< -0.6 else "DRAW"

func face_meter() -> float:
	return sin(swing_clock*5.6*contact_speed())*0.85

func shot_comment(override_category: String="") -> String:
	var category: String=override_category if override_category!="" else course.lie_at(ball_pos)
	if override_category=="":
		if club==13: category="PUTT_NEAR" if distance_to_pin()<2 else "PUTT_LONG"
		elif category=="FAIRWAY" and club<=2: category="DRIVE"
	var lines: Dictionary={
		"HOLED":["BOTTOMS UP!","IN THE CUP. PASS THE COFFEE.","THAT'S HOW YOU FINISH.","CHECK, PLEASE!"],
		"PENALTY":["FRESH BALL, FRESH START","BREAKFAST BALL REQUIRED","TAKE A BREATH. RELOAD.","ONE TO FORGET"],
		"PUTT_NEAR":["JUST A LITTLE TAP LEFT","THE CUP IS CALLING","ONE MORE SIP","KNOCKING ON THE DOOR"],
		"PUTT_LONG":["A LITTLE WORK LEFT","READ IT. ROLL IT.","THE GREEN HAD OTHER PLANS","SAVE SOME TOUCH FOR THE NEXT ONE"],
		"GREEN":["PUTTER TIME","TABLE FOR ONE, ON THE GREEN","THAT APPROACH WILL DO","ORDER UP: A BIRDIE CHANCE"],
		"DRIVE":["CENTER CUT","THAT'S A BREAKFAST BALL","FAIRWAY DELIVERY","COFFEE AND A CLEAN DRIVE"],
		"FAIRWAY":["A GOOD LIE, NO EXCUSES","NICELY POSITIONED","PLENTY TO WORK WITH","KEEP IT COOKING"],
		"FIRST CUT":["JUST OFF THE SHORT STUFF","A FRIENDLY COLLAR","STILL PLENTY TO WORK WITH","A LITTLE FRINGE BENEFIT"],
		"SECOND CUT":["A LITTLE EXTRA FIBER","SCRAMBLE SPECIAL","FOUND THE LONG GRASS","TIME TO DIG IN"],
		"BUNKER":["BEACH BREAK","EXTRA GRIT WITH BREAKFAST","SAND WEDGE SPECIAL","TIME FOR A SPLASH OUT"]}
	var choices: Array=lines.get(category,["THAT'LL PLAY","ONWARD TO THE CUP","NEXT SHOT, FRESH START"])
	var count: int=phrase_counts.get(category,0)
	phrase_counts[category]=count+1
	return choices[count%choices.size()]

func distance_text() -> String:
	var d: float=distance_to_pin()
	return "%.1f ft" % (d*3.0) if club==13 else "%.1f yd" % d if d<30 else "%d yd" % roundi(d)

func can_take_breakfast_ball() -> bool:
	return can_control_turn() and state=="result" and breakfast_offer and mode!=CLOSEST_TO_PIN and not players[player_index].breakfast_used

func take_breakfast_ball() -> void:
	if not can_take_breakfast_ball() or help_open: return
	var p: Dictionary=players[player_index]
	p.breakfast_used=true; p.strokes=0; p.done=false; p.pos=course.tee
	breakfast_offer=false; pending_shot_records.clear(); record_notice=""
	velocity=Vector3.ZERO; replay_path.clear(); result_title=""; result_detail=""
	last_shot="FRESH EGG. FRESH START."
	if online.active: online.recap="%s took a Breakfast Ball"%p.tag
	_prepare_turn()
	breakfast_flash=2.8
	if sound_enabled: audio.crack()
	if online.active: online.publish("breakfast")

func _commit_shot_records() -> void:
	breakfast_offer=false
	for record in pending_shot_records:
		if record[0]=="ace": _count_hole_in_one(record[1])
		else: _record(record[0],record[1],record[2],record[3],record[4])
	pending_shot_records.clear()

func _finish_challenge_shot(holed: bool=false,miss_reason: String="") -> void:
	velocity=Vector3.ZERO
	var feet: float=snappedf(distance_to_pin()*3.0,0.1)
	var valid: bool=miss_reason=="" and (holed or course.lie_at(ball_pos)=="GREEN")
	var points: int=100 if holed else clampi(100-ceili(feet),0,99) if valid else 0
	var p: Dictionary=players[player_index]
	p.pos=ball_pos; p.done=true
	p.challenge_shot={"feet":feet,"points":points,"valid":valid,"holed":holed}
	result_title="BULLSEYE! · 100 POINTS" if holed else "%d POINTS · %.1f FT"%[points,feet] if valid else "MISSED GREEN · 0 POINTS"
	result_detail="One shot served. Next golfer, same pin." if valid else (miss_reason.capitalize()+" · " if miss_reason!="" else "")+"Finish on the green to score. Next tee, fresh start."
	state="result"; result_time=0; trail.append(ball_pos)
	if valid and not holed and feet<=10: _begin_replay("PIN SEEKER · %.1f FEET"%feet)
	online.queue_settle()

func advance_turn() -> void:
	if not can_control_turn() or state!="result": return
	if practice_active: retry_practice(); return
	if online.active:
		# Store the just-played shot in the next checkpoint. A spectator may
		# poll after the result has already been dismissed.
		var who: String=players[player_index].tag
		if mode==CLOSEST_TO_PIN or players[player_index].done or "PENALTY" in result_title:
			online.recap="%s · %s"%[who,result_title]
		else:
			online.recap="%s · %s · %s to pin"%[who,shot_distance_text(shot_distance),distance_text()]
	_commit_shot_records()
	var all_done: bool=true
	for p in players:
		if not p.done: all_done=false
	if all_done:
		var scores: Array=[]
		for p in players:
			var score: int=p.challenge_shot.points if mode==CLOSEST_TO_PIN else p.strokes
			p.scores.append(score); scores.append(score)
			if mode==CLOSEST_TO_PIN: p.challenge_results.append(p.challenge_shot.duplicate())
		_check_round_records()
		var winner: int=Data.skin_winner(scores)
		hole_message="Hole complete. Fresh tee, fresh start."
		if mode==CLOSEST_TO_PIN: hole_message="Shots served. Highest total wins · 300 points possible."
		if mode==1:
			if winner>=0:
				players[winner].skins+=skin_pot
				hole_message="%s wins %d %s!" % [players[winner].tag if online.active else Data.GOLFERS[players[winner].golfer][0],skin_pot,"skin" if skin_pot==1 else "skins"]
				skin_pot=1
			else:
				skin_pot+=1
				hole_message="Tied hole. %d skins carry to the next." % skin_pot
				if round_position==round_length-1: hole_message="Tied final hole. %d unclaimed skins expire; no playoff." % (skin_pot-1)
		hole_done=true; state="scorecard"
		if online.active: online.publish("advance")
		return
	# Everyone tees off, then the player farthest from the hole plays next.
	var farthest: float=-1.0
	for i in range(players.size()):
		if players[i].done: continue
		var d: float=players[i].pos.distance_to(course.pin)
		if players[i].strokes==0: d+=10000
		if d>farthest: farthest=d; player_index=i
	_prepare_turn()
	if online.active: online.publish("advance")

func next_hole() -> void:
	if not can_control_turn(): return
	if tour.active and state!="scorecard": return
	if online.active and (not hole_done or state!="scorecard"): return
	if not hole_done:
		state=score_return; return
	if round_position+1>=round_length:
		state="finished"
		if online.active: online.publish("next")
		return
	round_position+=1; hole_index=round_holes[round_position]; start_hole()
	if online.active: online.publish("next")

func total_score(i: int) -> int:
	var s: int=0
	for x in players[i].scores: s+=x
	return s

# Use only settled shots at this pin. The shared scores array covers earlier holes.
func _pin_best() -> int:
	if not online.active or state!="aim" or mode!=CLOSEST_TO_PIN: return -1
	var best := -1
	for player in players:
		if player.done: best=maxi(best,player.challenge_shot.get("points",-1))
	return best

func pin_target_feet() -> int:
	var best := _pin_best()
	# An on-green finish scores 100 - ceil(feet), capped at 99.
	# At 99 or 100 points, only a hole-in-one can improve or match the mark.
	return 99-best if best>=0 and best<99 else 0

func multiplayer_hint() -> String:
	if not online.active or state!="aim" or players.size()<2: return ""
	if mode==CLOSEST_TO_PIN:
		var best := _pin_best()
		if best<0: return ""
		if best==100: return "Ace to tie this pin"
		if best==99: return "Ace to lead this pin"
		return "Pin lead · On green within %d ft"%pin_target_feet()
	var player: Dictionary=players[player_index]
	if mode==1:
		# Only the last player can settle a skin with the next stroke.
		var low := 999
		var tied := false
		for i in players.size():
			if i==player_index: continue
			if not players[i].done: return ""
			if players[i].strokes<low:
				low=players[i].strokes
				tied=false
			elif players[i].strokes==low: tied=true
		if player.strokes+1<low:
			return "Sink it for %d %s"%[skin_pot,"skin" if skin_pot==1 else "skins"]
		if player.strokes+1==low and not tied:
			return "Sink it to tie the hole" if round_position+1==round_length else "Sink it for a carryover"
	elif round_position>0 and player.strokes==0:
		var lead := total_score(player_index)
		for i in players.size():
			lead=mini(lead,total_score(i))
		var back := total_score(player_index)-lead
		var left := round_length-round_position
		if back>0: return "%d back · %s"%[back,"Final hole" if left==1 else "%d holes left"%left]
	return ""

func relative_score(i: int) -> String:
	if mode==CLOSEST_TO_PIN: return "%d PTS"%total_score(i)
	var par: int=0
	for h in range(players[i].scores.size()): par+=Data.holes(course_index)[round_holes[h]][1]
	var d: int=total_score(i)-par
	return "E" if d==0 else "%+d" % d

func winners_text() -> String:
	if mode==CLOSEST_TO_PIN:
		var high: int=-1
		var leaders: Array=[]
		for i in range(players.size()):
			var points: int=total_score(i)
			if points>high: high=points; leaders=[players[i].tag]
			elif points==high: leaders.append(players[i].tag)
		if players.size()==1: return "%s · %d / 300 points. Another serving?"%[leaders[0],high]
		return " & ".join(leaders)+(" share the win" if leaders.size()>1 else " wins")+" · %d points!"%high
	var best: int=-999 if mode==1 else 999
	var names: Array=[]
	for i in range(players.size()):
		var score: int=players[i].skins if mode==1 else total_score(i)
		var label: String=players[i].tag if online.active else Data.GOLFERS[players[i].golfer][0]
		if (mode==1 and score>best) or (mode==0 and score<best): best=score; names=[label]
		elif score==best: names.append(label)
	return (" & ".join(names))+ (" share the honors." if names.size()>1 else " takes the clubhouse!")

func end_replay() -> void:
	if state!="replay": return
	ball_pos=replay_end_position; _sync_ball_visual()
	ball.visible=not players[player_index].challenge_shot.get("holed",false) if mode==CLOSEST_TO_PIN else not players[player_index].done
	state=replay_return_state; result_time=0

func _process(delta: float) -> void:
	total_time+=delta
	if online.active: online.update(delta)
	if state=="aim" and not help_open: breakfast_flash=maxf(0.0,breakfast_flash-delta)
	if state=="calibration": calibration_clock=fmod(calibration_clock+delta,CALIBRATION_DURATION)
	if state=="replay":
		replay_time+=delta
		var progress: float=clampf(replay_time/replay_duration,0,1)
		# Ease through launch and landing, with the middle of the flight moving fastest.
		var eased: float=smoothstep(0.0,1.0,progress)
		var at: float=eased*maxi(0,replay_path.size()-1)
		var index: int=mini(replay_path.size()-2,int(at))
		if replay_path.size()>1:
			ball_pos=replay_path[index].lerp(replay_path[index+1],at-index)
			_sync_ball_visual()
		if progress>=1.0: end_replay()
	if (dragging or keyboard_charge) and state=="aim" and not help_open: swing_clock+=delta
	if state=="result": result_time+=delta
	if keyboard_charge and state=="aim" and not help_open: charge=minf(charge+delta*POWER_RATE,1.6)
	if dragging and state=="aim" and not help_open and pull>=1.0: full_power_hold+=delta
	if state=="aim" and not help_open and can_control_turn() and not player_feedback.visible and not hud.reading_book and (hud.mobile_play == null or not hud.mobile_play.modal_open()):
		var axis: float=Input.get_axis("ui_left","ui_right")
		if axis!=0: adjust_aim(axis*minf(delta,0.05)*0.55)
	_update_camera(delta)
	# The projected target replaces the stock carry ring for planned shots.
	marker.visible=state=="aim" and not help_open and club!=13 and planned_power==0.0 and not overview and not (online.active and online.view==2)
	golfer.visible=state in ["aim","flight","result"] and not cup_closeup()
	hud.queue_redraw()
	if qa_mode:
		qa_elapsed+=delta
		var qa_delay: float=0.5 if "--qa-swing" in OS.get_cmdline_user_args() else 1.30 if "--qa-followthrough" in OS.get_cmdline_user_args() else 1.4 if "--qa-replay" in OS.get_cmdline_user_args() else 3.0
		if qa_elapsed>qa_delay and qa_step==0:
			qa_step=1
			get_viewport().get_texture().get_image().save_png("/tmp/breakfast-balls-qa.png")
			print("QA_SCREENSHOT_SAVED")
			print("QA_RENDER fps=%d draw_calls=%d objects=%d triangles=%d"%[Engine.get_frames_per_second(),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
			if "--qa-exit" in OS.get_cmdline_user_args(): get_tree().quit()

func _draw_trail() -> void:
	if trail.size()<2: trajectory.mesh=null; return
	var mesh:=ImmediateMesh.new(); mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in trail: mesh.surface_add_vertex(ball_visual_position(p,true))
	mesh.surface_end(); trajectory.mesh=mesh

func cup_closeup() -> bool:
	if overview or (online.active and online.view==2): return false
	if state not in ["flight","replay"]: return false
	# Clear tracking overlays on contact even if a fast approach gets
	# there a few frames before the camera finishes moving in.
	return cup_motion != null or lip_bounce or camera.position.distance_squared_to(course.pin)<25.0

func _update_camera(delta: float, instant: bool=false) -> void:
	var target: Vector3
	var pos: Vector3
	if state=="menu":
		target=course.ground_point(course.center_x(-course.length_m*0.7),-course.length_m*0.7,0)
		pos=target+Vector3(115+sin(total_time*0.035)*12,95,140)
	elif overview and (state=="aim" or (online.active and state=="flight")):
		# Rise to show the routing, follow the bends and settle above the last
		# carry. This is a local camera move, including for online spectators.
		var span: float = course.length_m + course.tee.z
		var duration := clampf(span/74.0,3.4,6.2)
		flyover_time = minf(flyover_time+delta,duration+1.0)
		var travel := smoothstep(0.85,duration+0.85,flyover_time)
		var portrait := get_viewport().get_visible_rect().size.aspect() < 0.9
		var setback := 83.0 if portrait else 49.0
		var z := lerpf(course.tee.z+span*0.16,-course.length_m+setback,travel)
		var lift := lerpf(span*0.54,16.5 if portrait else 10.5,travel)
		pos = course.ground_point(course.center_x(z),z,lift)
		var ahead := lerpf(course.tee.z-span*0.52,-course.length_m+6.0,travel)
		target = course.ground_point(course.center_x(ahead),ahead,0.6)
	elif state in ["scorecard","finished"]:
		target=course.ground_point(course.center_x(-course.length_m*0.5),-course.length_m*0.5,0)
		pos=target+Vector3(75,course.length_m*0.75,course.length_m*0.6)
	elif online.active and online.view==2:
		# Look back toward the incoming ball from just beyond the flag.
		# In portrait the pin needs to stay above the group board and centered
		# between the edges, even when the golfer is still on the tee.
		if get_viewport().get_visible_rect().size.aspect()<0.9:
			pos=course.pin+Vector3(11,11,-19)
			target=course.pin
		else:
			pos=course.pin+Vector3(9,7,-14)
			target=course.pin.lerp(ball_pos,minf(0.5,6.0/maxf(1.0,course.pin.distance_to(ball_pos))))
	elif state=="replay":
		var index: int=clampi(int((replay_time/replay_duration)*maxi(1,replay_path.size()-1)),1,replay_path.size()-1)
		var travel: Vector3=(replay_path[index]-replay_path[index-1]).normalized()
		if travel.length_squared()<0.1: travel=aim_direction()
		var side:=Vector3(-travel.z,0,travel.x)
		target=ball_pos+travel*4.0
		pos=ball_pos-travel*15.0+side*sin(replay_time*1.4)*6.0+Vector3.UP*(7.5+maxf(0,ball_pos.y-course.height_at(ball_pos.x,ball_pos.z))*0.16)
	elif state=="flight" and club==13:
		# Glide out of address into a close view of the roll. Keep the cup
		# in the frame on near misses without swinging around as we pass it.
		var follow := smoothstep(0.12,1.45,shot_time)
		var forward := aim_direction()
		var address := shot_origin+forward
		address.y=course.height_at(address.x,address.z)+0.4
		var roll: Vector3 = ball_pos+(course.pin-ball_pos).limit_length(2.0)*0.4
		target=address.lerp(roll,follow)
		pos=(shot_origin-forward*10.0+Vector3.UP*8.0).lerp(ball_pos-forward*4.1+Vector3.UP*3.4,follow)
	elif state=="flight" and swing_elapsed>1.65:
		target=ball_pos+aim_direction()*9
		pos=ball_pos-aim_direction()*28+Vector3(0,15,0)
	else:
		var putting: bool=club==13
		var focus: Vector3=shot_origin if state=="flight" else ball_pos
		target=focus+aim_direction()*(1 if putting else 3)
		target.y=course.height_at(target.x,target.z)+0.4
		if putting:
			pos = focus - aim_direction() * 10.0 + Vector3.UP * 8.0
		else:
			var forward := aim_direction()
			var across := Vector3(-forward.z, 0, forward.x)
			pos = focus - forward * 8.6 + across * 0.55 + Vector3.UP * 2.72
	# Hold the original heading through the turn and drop. A chase camera
	# following the instantaneous tangent would spin around with the ball.
	var close := 0.0
	var playing := state == "replay" or (state == "flight" and not impact_pending)
	if playing and not overview and not (online.active and online.view==2):
		var distance := ball_pos.distance_to(course.pin)
		close = 1.0-smoothstep(0.65,4.0 if club==13 else 10.0,distance)
		if state=="flight": close *= smoothstep(0.0,0.36,shot_time)
		if close > 0:
			var forward := aim_direction()
			var side := Vector3(-forward.z,0,forward.x)
			var focus: Vector3 = course.pin + (ball_pos-course.pin).limit_length(2.0)*0.5*smoothstep(0.4,1.8,distance)
			focus.y=course.height_at(focus.x,focus.z)
			target=target.lerp(focus,close)
			pos=pos.lerp(focus-forward*1.45+side*0.65+Vector3.UP*1.65,close)
	var k: float=1.0 if instant else 1.0-exp(-delta*lerpf(3.8,12.0,close))
	camera.position=camera.position.lerp(pos,k)
	if camera.position.distance_to(target)>0.1: camera.look_at(target,Vector3.UP)
	# Pull the stick for the final roll and keep the line clear of the trail.
	course.set_flag_visible(not playing or ball_pos.distance_squared_to(course.pin)>16.0)
	trajectory.visible=not cup_closeup()

func _input(event: InputEvent) -> void:
	if hud != null and hud.mobile_layout:
		if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag: return
		if state == "name_entry" and get_viewport().gui_get_focus_owner() is LineEdit: return
	if player_feedback!=null and player_feedback.visible: return
	if online.active:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode==KEY_H:
				help_open=not help_open; cancel_swing_input(); return
			if event.keycode==KEY_ESCAPE:
				help_open=false; cancel_swing_input(); return
			if event.keycode==KEY_V:
				online.cycle_view(); return
			if event.keycode==KEY_TAB: return
		if not can_control_turn(): return
	if settings_open and not parsec_setup_open:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE: settings_open=false
		return
	if parsec_setup_open:
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE: parsec_setup_open=false
		return
	if state=="calibration":
		if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			remote_timing_enabled=false; state="menu"; return
		if event is InputEventKey and not event.pressed and event.keycode==KEY_SPACE:
			record_calibration_sample(); return
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			record_calibration_sample(); return
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if tour.active and tour.handle_key(event.keycode): return
		if state=="name_entry":
			if event.keycode==KEY_ESCAPE: state="menu"
			elif event.keycode==KEY_BACKSPACE: name_entry_value=name_entry_value.left(maxi(0,name_entry_value.length()-1))
			elif event.keycode==KEY_ENTER: _accept_name_entry()
			elif event.unicode>=65 and event.unicode<=90 or event.unicode>=97 and event.unicode<=122:
				if name_entry_value.length()<5: name_entry_value+=char(event.unicode).to_upper()
			return
		if state=="leaderboard":
			if event.keycode in [KEY_ESCAPE,KEY_ENTER]: state="menu"
			return
		if state=="replay" and event.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_SPACE]:
			end_replay(); return
		if event.keycode==KEY_H:
			help_open=not help_open; cancel_swing_input(); return
		if help_open and event.keycode!=KEY_ESCAPE: return
		if practice_active and state in ["aim","flight","result"]:
			if event.keycode==KEY_R: retry_practice(); return
			if event.keycode in [KEY_1,KEY_2,KEY_3]: set_practice_station(event.keycode-KEY_1); return
		if event.keycode==KEY_F and state=="flight": toggle_speed(); return
		if event.keycode==KEY_B and state=="result": take_breakfast_ball(); return
		if event.keycode==KEY_ESCAPE:
			if help_open: help_open=false
			elif state=="pause": resume_play()
			elif state in ["aim","flight","result"]: pause_play()
			return
		if event.keycode==KEY_ENTER:
			if state=="menu": begin_name_entry()
			elif state=="result": advance_turn()
			elif state=="scorecard": next_hole()
			return
		if state=="aim" and not help_open:
			if event.keycode==KEY_Q: change_club(-1)
			if event.keycode==KEY_E: change_club(1)
			if event.keycode==KEY_V: overview=not overview
			if event.keycode==KEY_S: change_spin()
			if event.keycode==KEY_UP: plan_power(preview_power()+0.01)
			if event.keycode==KEY_DOWN: plan_power(maxf(0.04,preview_power()-0.01))
			if event.keycode==KEY_C: plan_power(0.0)
			if event.keycode==KEY_X: set_shot_style((style_index()+1)%3)
			if event.keycode==KEY_TAB and not practice_active:
				cancel_swing_input(); score_return=state; state="scorecard"
			if event.keycode==KEY_SPACE: begin_charged_swing()
			if event.keycode==KEY_A: path_offset=clampf(path_offset-0.15,-1,1)
			if event.keycode==KEY_D: path_offset=clampf(path_offset+0.15,-1,1)
	if event is InputEventKey and not event.pressed and event.keycode==KEY_SPACE:
		release_charged_swing()
	if help_open or state!="aim": return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP and event.pressed: change_club(-1)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN and event.pressed: change_club(1)
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed and not keyboard_charge and hud.swing_rect.has_point(event.position):
				dragging=true; drag_start=event.position; drag_current=event.position; peak_y=event.position.y; pull=0; swing_clock=0; path_offset=0; full_power_hold=0
			elif event.pressed and event.position.y>106 and event.position.y<560 and event.position.x<1020:
				aiming_drag=true; drag_current=event.position
			elif not event.pressed:
				if dragging:
					var error: float=clampf(evaluated_face_meter()+(event.position.x-drag_start.x)/150.0,-1,1)
					if pull>0.06: shoot(swing_power(),error,path_offset)
					dragging=false
				aiming_drag=false
	if event is InputEventMouseMotion:
		if dragging:
			if event.position.y>=peak_y: path_offset=clampf((event.position.x-drag_start.x)/70.0,-1,1)
			drag_current=event.position; peak_y=maxf(peak_y,event.position.y)
			pull=clampf((peak_y-drag_start.y)/92.0,0,1)
		elif aiming_drag:
			adjust_aim((event.position.x-drag_current.x)*0.004)
			drag_current=event.position

func _exit_tree() -> void:
	if is_instance_valid(music): music.stop(); music.stream=null
	if is_instance_valid(audio): audio.stop()
