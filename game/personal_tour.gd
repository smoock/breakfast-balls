extends RefCounted

# The tour borrows the local round while it is open. Only settled lies and
# best scores belong to the season. Nothing here enters a live room snapshot.
const Stops = preload("res://game/personal_tour_stops.gd")
const Save = preload("res://game/personal_tour_save.gd")
const FIRST_TEE := {"scores":[], "strokes":0, "pos":[]}
const SETUP := [
	"roster", "active_slot", "player_count", "mode", "tees", "course_index",
	"round_length", "nine_side", "amen_corner", "remote_timing_enabled",
	"records_enabled", "players", "round_tees", "round_holes", "round_position",
	"hole_index", "hole_done", "skin_pot",
]

var game: Node
var path := "user://personal_tour.json"
var progress: Save
var active := false
var index := 0
var stop: Dictionary:
	get: return Stops.STOPS[index]
var score := -1
var medal := 0
var improved := false
var feedback := ""
var next_goal := ""
var _setup := {}
var _attempt := 0
var _step := 0

func attach(owner: Node) -> void:
	game = owner
	progress = Save.new(Stops.STOPS, path)

func open() -> void:
	if active or game.state != "menu" or game.practice_active or game.online.active: return
	for key in SETUP:
		_setup[key] = game.get(key)
	active = true
	game.records_enabled = false
	game.remote_timing_enabled = false
	# Keep club selection and shot targets identical on every visit.
	game.roster = [0]
	game.players = []
	game.active_slot = 0
	game.player_count = 1
	game.mode = 0
	game.tees = 0
	game.amen_corner = false
	game.nine_side = 0
	overview()

func leave() -> void:
	if not active: return
	active = false
	for key in _setup:
		game.set(key, _setup[key])
	_setup.clear()
	_clear_turn()

func _clear_turn() -> void:
	game.cancel_swing_input()
	game.hud.reading_book = false
	game.help_open = false
	game.focus_paused = false
	game.overview = false
	game.impact_pending = false
	game.velocity = Vector3.ZERO
	game.breakfast_offer = false
	game.pending_shot_records.clear()
	game.replay_path.clear()
	game.result_title = ""
	game.result_detail = ""

func overview() -> void:
	if not active: return
	if game.state in ["menu", "tour_recap"]:
		var suggested := progress.next_id()
		for i in Stops.STOPS.size():
			if Stops.STOPS[i].id == suggested:
				index = i
				break
	_clear_turn()
	game.state = "tour"
	game.play_clubhouse_music()

func select(value: int) -> void:
	if game.state != "tour" or value < 0 or value >= Stops.STOPS.size(): return
	index = value

func play() -> void:
	if game.state != "tour" or not active or not progress.unlocked(stop.id): return
	_start(progress.checkpoint.get("id") == stop.id)

func retry() -> void:
	if not active or game.help_open or game.state not in ["tour_result", "pause", "result", "aim", "flight"]: return
	# Reset the setup on the opening lie without creating another attempt.
	if game.state == "aim" and _step == 0:
		game.overview = false
		game._prepare_turn()
		return
	_start(false, stop.kind != "strokes")

func _start(resuming: bool, repeat_shot := false) -> void:
	if resuming:
		_attempt = progress.checkpoint.attempt
		_step = progress.checkpoint.step
	else:
		_attempt = progress.begin(stop.id, FIRST_TEE)
		_step = 0
	if _attempt < 0: return
	_clear_turn()
	game.course_index = stop.course
	game.round_length = stop.holes.size()
	score = -1
	medal = 0
	improved = false
	feedback = ""
	next_goal = ""
	if repeat_shot:
		# Retry keeps the last power mark, line, spin and club, just as in practice.
		game.reset_station(Stops.origin(stop, game.course), stop.wind, true)
	else:
		game.start_round()

func starting_position() -> int:
	return progress.checkpoint.state.scores.size()

func prepare_hole() -> void:
	var checkpoint: Dictionary = progress.checkpoint.state
	var player: Dictionary = game.players[0]
	game.wind = stop.wind
	player.scores = checkpoint.scores
	player.strokes = checkpoint.strokes
	player.pos = Stops.origin(stop, game.course)
	if checkpoint.pos.is_empty(): return
	var xyz: Array = checkpoint.pos
	var lie := Vector3(xyz[0], xyz[1], xyz[2])
	# The save reader checks bounds. Only a built hole can verify the surface.
	var ground: float = game.course.height_at(lie.x, lie.z) + game.BALL_GROUND_CLEARANCE
	if absf(ground - lie.y) < 0.05 and game.course.lie_at(lie) not in ["WATER", "OUT OF BOUNDS"]:
		player.pos = lie

func settled() -> void:
	if not active or game.state != "result": return
	var player: Dictionary = game.players[0]
	if stop.kind != "strokes":
		_finish(player.strokes > 1)
		return
	# Save the *next* playable turn before showing Continue. The normal round
	# will append this hole to the card on Continue. Reloading skips that UI.
	var scores: Array = player.scores.duplicate()
	var pos: Vector3 = game.ball_pos
	var state := {"scores":scores, "strokes":player.strokes, "pos":[pos.x, pos.y, pos.z]}
	if player.done:
		if game.round_position + 1 == game.round_length:
			player.scores.append(player.strokes)
			_finish(false)
			return
		scores.append(player.strokes)
		state.strokes = 0
		state.pos = []
	if progress.settle(_attempt, _step + 1, state):
		_step += 1

func _finish(penalty: bool) -> void:
	score = Stops.score(stop, game, penalty)
	var best := progress.best(stop.id)
	if not progress.finish(_attempt, score): return
	improved = score >= 0 and (best < 0 or score < best)
	medal = Stops.medal(stop, score)
	feedback = Stops.feedback(stop, game, score)
	next_goal = Stops.next_goal(stop, score)
	game.state = "tour_result"
	if medal > 0 and game.sound_enabled: game.audio.chime()

func can_watch() -> bool:
	return active and game.state == "tour_result" and score >= 0 and game.trail.size() >= 5

func watch() -> void:
	if not can_watch(): return
	# Reuse the highlight camera without adding its final sample to the
	# original trajectory on every viewing. No swing is simulated again.
	var samples: Array = game.trail
	game._begin_replay(stop.title)
	game.trail = samples
	if game.state == "replay": game.replay_return_state = "tour_result"

func advance() -> void:
	if game.state != "tour_result": return
	if medal == 0:
		retry()
	elif index + 1 == Stops.STOPS.size():
		recap()
	else:
		overview()
		select(index + 1)

func recap() -> void:
	if not active or game.state not in ["tour", "tour_result"]: return
	var final_id: String = Stops.STOPS.back().id
	if progress.unlocked(final_id) and progress.medal(final_id) > 0:
		game.state = "tour_recap"
		game.play_clubhouse_music()

func handle_key(key: Key) -> bool:
	if game.state in ["tour", "tour_result", "tour_recap"]:
		if key == KEY_ESCAPE:
			if game.state == "tour": game.return_to_menu()
			else: overview()
		elif game.state == "tour":
			if key == KEY_ENTER: play()
			elif key == KEY_LEFT: select(index - 1)
			elif key == KEY_RIGHT: select(index + 1)
		elif game.state == "tour_result":
			if key == KEY_R: retry()
			elif key == KEY_ENTER: advance()
		elif key == KEY_ENTER: overview()
		return true
	if key == KEY_R and not game.help_open:
		retry()
		return true
	return key == KEY_TAB and stop.kind != "strokes"

func snapshot() -> Dictionary:
	var bests := []
	var medals := []
	var unlocked := 0
	for entry in Stops.STOPS:
		bests.append(progress.best(entry.id))
		medals.append(progress.medal(entry.id))
		if progress.unlocked(entry.id): unlocked += 1
	return {
		"active":active, "index":index, "id":stop.id, "score":score, "medal":medal,
		"improved":improved, "feedback":feedback, "next_goal":next_goal,
		"next_id":progress.next_id(), "checkpoint":progress.checkpoint,
		"bests":bests, "medals":medals, "saved":progress.saved,
		"unlocked":unlocked, "attempt":_attempt,
	}
