extends RefCounted

# The room service authorizes each transition. Ball physics stays in the acting
# browser; spectators replay accepted flight state and reconcile its final lie.
signal outbound(payload: String)

const VERSION: int=1
const RESULT_SECONDS: float=3.0
const Data=preload("res://game/data.gd")
const PHASES: Array=["aim","flight","result","scorecard","finished"]
const SCALARS: Array=[
	"state","player_count","player_index","mode","round_length","nine_side",
	"round_position","hole_index","round_tees","skin_pot","hole_done","hole_message",
	"club","spin","shot_style","aim","breakfast_offer","result_title","result_detail",
	"last_shot","shot_range","shot_distance","shot_carry","shot_roll","shot_landed",
	"shot_face","shot_start_angle","shot_quality","shot_shape","in_air","bounced",
	"shot_time","swing_elapsed","impact_pending","curve_rate","flight_gravity"
]
const VECTORS: Array=["ball_pos","last_safe","shot_origin","velocity"]

var game: Node
var active: bool=false
var seat: int=-1
var cover_seat: int=-1
var revision: int=-1
var can_act: bool=false
var pending: bool=false
var applying: bool=false
var settle_queued: bool=false
var saved_records_enabled: bool=true
var saved_setup: Dictionary={}
var view: int=0
var turn_cue: float=0.0
var result_delay: float=0.0
var recap: String=""

func owns_turn() -> bool:
	return can_act and seat==(cover_seat if cover_seat>=0 else game.player_index)

func can_control() -> bool:
	return not active or (owns_turn() and not pending and not settle_queued)

func cycle_view() -> void:
	if not active or pending or not game.state in ["aim","flight"]: return
	if can_control():
		if game.state=="aim": game.overview=not game.overview
		return
	view=(view+1)%3
	game.overview=view==1

func update(delta: float) -> void:
	turn_cue=maxf(0,turn_cue-delta)
	# Start the handoff after the server accepts the result. A retry or an
	# opening mulligan must never pass the turn.
	if game.state!="result" or game.breakfast_offer:
		result_delay=0
	elif can_control() and not game.help_open:
		if result_delay<=0: result_delay=RESULT_SECONDS
		result_delay=maxf(0,result_delay-delta)
		if result_delay<=0: game.advance_turn()

func request_rematch() -> void:
	if active and seat==0 and game.state=="finished" and not pending:
		outbound.emit(JSON.stringify({"action":"request_rematch"}))

func _enter(local_seat: int) -> void:
	if not active:
		if game.practice_active or game.tour.active: game.return_to_menu()
		saved_records_enabled=game.records_enabled
		saved_setup={"player_tags":game.player_tags.duplicate(),"roster":game.roster.duplicate(),
			"player_count":game.player_count,"mode":game.mode,"round_length":game.round_length,
			"nine_side":game.nine_side,"tees":game.tees,"course_index":game.course_index,"amen_corner":game.amen_corner}
	active=true; seat=local_seat
	game.records_enabled=false; game.practice_active=false; game.practice_settings.clear()
	game.remote_timing_enabled=false; game.focus_paused=false
	game.settings_open=false; game.parsec_setup_open=false

func receive(payload: String) -> void:
	var message=JSON.parse_string(payload)
	if not message is Dictionary: return
	match str(message.get("type","")):
		"start": _start(message)
		"rematch":
			if active and seat==0 and game.state=="finished" and not pending:
				_start(message)
		"preview":
			if active and not can_control() and not pending and game.state=="aim" and int(message.get("revision",-1))==revision:
				_preview(message.get("prep"))
		"apply":
			var data=message.get("snapshot")
			if not data is Dictionary or not valid_snapshot(data): return
			var incoming_revision: int=int(message.get("revision",0))
			if active and incoming_revision<revision: return
			_enter(clampi(int(message.get("seat",-1)),-1,3))
			if bool(message.get("canAct",false)): view=0
			apply_snapshot(data)
			_accept_control(message,incoming_revision)
		"ack":
			if not active: return
			var incoming_revision: int=int(message.get("revision",0))
			if incoming_revision<revision: return
			_accept_control(message,incoming_revision)
		"lock":
			if active:
				pending=true
				game.cancel_swing_input()
		"leave": leave()

func _accept_control(message: Dictionary,incoming_revision: int) -> void:
	var previously_acting: bool=can_act
	revision=incoming_revision
	cover_seat=clampi(int(message.get("coverSeat",-1)),-1,3)
	can_act=bool(message.get("canAct",false))
	pending=false
	if game.state=="aim" and can_control() and not previously_acting:
		view=0
		game.overview=false
		turn_cue=2.0
		if game.sound_enabled: game.audio.chime()
	if game.state!="aim" or not can_control(): turn_cue=0.0
	if game.state!="result" or game.breakfast_offer: result_delay=0.0
	elif can_control() and result_delay<=0: result_delay=RESULT_SECONDS

func _preview(prep) -> void:
	# Spectators follow the setup without changing the ball or the owner's power mark.
	if not prep is Dictionary: return
	for key in ["aim","club","spin","shot_style"]:
		if not _finite_number(prep.get(key)): return
	if prep.club<0 or prep.club>=Data.CLUBS.size() or absf(prep.spin)>1 or prep.shot_style<0 or prep.shot_style>=Data.SHOT_STYLES.size(): return
	if game.aim==prep.aim and game.club==prep.club and game.spin==prep.spin and game.shot_style==prep.shot_style: return
	game.aim=float(prep.aim)
	game.club=int(prep.club)
	game.spin=int(prep.spin)
	game.shot_style=int(prep.shot_style)
	game._update_marker()

static func _course_index(source: Dictionary) -> int:
	# Rooms saved before course selection always used Magnolia Pines.
	var id=source.get("course_id","magnolia")
	if not id is String: return -1
	for index in Data.COURSES.size():
		if id==Data.COURSES[index].id: return index
	return -1

func _start(message: Dictionary) -> void:
	var seats=message.get("seats",[])
	var config=message.get("config",{})
	if not seats is Array or seats.size()<2 or seats.size()>4 or not config is Dictionary: return
	var course_index:=_course_index(config)
	if course_index<0: return
	for entry in seats:
		if not entry is Dictionary: return
	_enter(clampi(int(message.get("seat",0)),0,seats.size()-1))
	view=0; cover_seat=-1; turn_cue=0; result_delay=0
	applying=true
	game.player_count=seats.size()
	game.mode=clampi(int(config.get("mode",0)),0,2)
	game.round_length=int(config.get("holes",3))
	if not game.round_length in [3,9,18]: game.round_length=3
	game.nine_side=clampi(int(config.get("nine",0)),0,1)
	game.tees=clampi(int(config.get("tees",0)),0,1)
	game.course_index=course_index
	game.amen_corner=bool(config.get("trio",false))
	for index in range(seats.size()):
		game.player_tags[index]=str(seats[index].get("name","GOLFER")).strip_edges().to_upper().left(5)
		game.roster[index]=clampi(int(seats[index].get("golfer",index)),0,Data.GOLFERS.size()-1)
	game.help_open=false
	game.start_round()
	applying=false; can_act=true; pending=false
	publish(message.type)

func leave() -> void:
	if not active: return
	active=false; can_act=false; pending=false; seat=-1; cover_seat=-1; revision=-1; settle_queued=false
	view=0; turn_cue=0; result_delay=0; recap=""
	game.sync_group_balls()
	game.records_enabled=saved_records_enabled
	for field in saved_setup: game.set(field,saved_setup[field])
	saved_setup.clear()
	game.return_to_menu()

func publish(action: String) -> void:
	if not active or applying or pending: return
	# Start belongs to the lobby host; all subsequent actions belong to the
	# currently active golfer (advance may already have selected the next one).
	if action!="start" and not can_act: return
	pending=true
	turn_cue=0; result_delay=0
	game.cancel_swing_input()
	outbound.emit(JSON.stringify({"action":action,"snapshot":snapshot()},"",false,true))

func queue_settle() -> void:
	if not active or not can_control() or settle_queued: return
	settle_queued=true
	_publish_settle.call_deferred()

func _publish_settle() -> void:
	settle_queued=false
	if active and can_control() and game.state=="result": publish("settle")

func snapshot() -> Dictionary:
	var result: Dictionary={"schema_version":VERSION,"round_holes":game.round_holes.duplicate(),"players":[],"ball_visible":game.ball.visible,"wind":[game.wind.x,game.wind.y],"tree_hits":[]}
	result.course_id=Data.COURSES[game.course_index].id
	result.trio=game.amen_corner
	result["record_lie"]=game.course.lie_at(game.ball_pos)
	result.recap=recap
	for field in SCALARS: result[field]=game.get(field)
	for field in VECTORS: result[field]=_vector_array(game.get(field))
	for player in game.players:
		var entry: Dictionary=player.duplicate(true)
		entry.pos=_vector_array(player.pos)
		result.players.append(entry)
	for index in game.tree_hits:
		if result.tree_hits.size()>=256: break
		result.tree_hits.append(int(index))
	return result

static func _vector_array(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

static func _finite_number(value) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _valid_vector(value,dimensions: int=3) -> bool:
	if not value is Array or value.size()!=dimensions: return false
	for component in value:
		if not _finite_number(component) or absf(float(component))>100000: return false
	return true

static func valid_snapshot(data: Dictionary) -> bool:
	if int(data.get("schema_version",0))!=VERSION or not data.get("state","") in PHASES: return false
	var course_index:=_course_index(data)
	if course_index<0 or not data.get("trio",false) is bool: return false
	var count: int=int(data.get("player_count",0))
	var index: int=int(data.get("player_index",-1))
	var players=data.get("players")
	var holes=data.get("round_holes")
	if count<2 or count>4 or index<0 or index>=count: return false
	if not players is Array or players.size()!=count: return false
	if not holes is Array or not holes.size() in [3,9,18]: return false
	for hole in holes:
		if not _finite_number(hole) or int(hole)<0 or int(hole)>17: return false
	var position: int=int(data.get("round_position",-1))
	if position<0 or position>=holes.size() or int(data.get("hole_index",-1))!=int(holes[position]): return false
	if int(data.get("round_length",0))!=holes.size(): return false
	for field in VECTORS:
		if not _valid_vector(data.get(field)): return false
	if not _valid_vector(data.get("wind"),2): return false
	if int(data.get("club",-1))<0 or int(data.get("club",-1))>13: return false
	if int(data.get("mode",-1))<0 or int(data.get("mode",-1))>2: return false
	if int(data.mode)==2 or data.get("trio",false):
		var course: Dictionary=Data.COURSES[course_index]
		var route: Array=course.challenge if int(data.mode)==2 else course.trio
		if route.size()!=holes.size(): return false
		for i in route.size():
			if int(holes[i])!=int(route[i]): return false
	if int(data.get("round_tees",-1))<0 or int(data.get("round_tees",-1))>1: return false
	for player in players:
		if not player is Dictionary or not _valid_vector(player.get("pos")): return false
		if not player.get("scores") is Array or player.scores.size()>18: return false
		if int(player.get("golfer",-1))<0 or int(player.get("golfer",-1))>=Data.GOLFERS.size(): return false
		if not player.get("tag") is String or player.tag.length()>5: return false
		if not player.get("challenge_results") is Array or player.challenge_results.size()>3: return false
		if not player.get("challenge_shot") is Dictionary: return false
		for score in player.scores:
			if not _finite_number(score): return false
	return true

func apply_snapshot(data: Dictionary) -> void:
	if not valid_snapshot(data): return
	game.cup_motion=null
	game.lip_bounce=false
	applying=true
	var course_index:=_course_index(data)
	var rebuild: bool=(game.course_index!=course_index or game.hole_index!=int(data.hole_index)
		or game.round_tees!=int(data.round_tees) or game.round_position!=int(data.round_position)
		or game.players.is_empty() or game.state=="menu")
	game.course_index=course_index
	game.amen_corner=data.get("trio",false)
	game.tees=int(data.round_tees)
	for field in SCALARS:
		if not data.has(field): continue
		var current=game.get(field)
		var value=data[field]
		if current is int and _finite_number(value): game.set(field,int(value))
		elif current is float and _finite_number(value): game.set(field,float(value))
		elif current is bool and value is bool: game.set(field,value)
		elif current is String and value is String: game.set(field,value.left(512))
	game.round_holes=[]
	for value in data.round_holes: game.round_holes.append(int(value))
	game.players=[]
	for entry in data.players:
		var player: Dictionary=entry.duplicate(true)
		player.pos=Vector3(float(entry.pos[0]),float(entry.pos[1]),float(entry.pos[2]))
		for field in ["golfer","strokes","skins"]: player[field]=int(player.get(field,0))
		for index in range(player.scores.size()): player.scores[index]=int(player.scores[index])
		for result in player.challenge_results:
			if result is Dictionary and result.has("points"): result.points=int(result.points)
		if player.challenge_shot.has("points"): player.challenge_shot.points=int(player.challenge_shot.points)
		player.done=bool(player.get("done",false)); player.breakfast_used=bool(player.get("breakfast_used",false))
		game.players.append(player)
	if rebuild: game.build_current_hole()
	for field in VECTORS:
		var value: Array=data[field]
		game.set(field,Vector3(float(value[0]),float(value[1]),float(value[2])))
	game.wind=Vector2(float(data.wind[0]),float(data.wind[1]))
	game.tree_hits.clear()
	var hits=data.get("tree_hits",[])
	if hits is Array:
		for index in hits.slice(0,256):
			if _finite_number(index) and int(index)>=0 and int(index)<game.course.trees.size(): game.tree_hits[int(index)]=true
	game._sync_ball_visual(); game.ball.visible=bool(data.get("ball_visible",true))
	game.sync_group_balls()
	recap=str(data.get("recap","")).left(64)
	game.cancel_swing_input(); game.focus_paused=false; game.overview=view==1
	game.planned_power=0.0; game.fast_flight=false
	game.pending_shot_records.clear(); game.record_notice=""; game.replay_path.clear()
	game.trail.clear(); game.trail_tick=0.0; game.result_time=0.0
	if game.state=="flight": game.trail.append(game.shot_origin)
	game._draw_trail(); game._build_golfer(); game._align_golfer(); game._update_marker(); game._update_camera(1.0,true)
	game.hud.queue_redraw()
	applying=false
