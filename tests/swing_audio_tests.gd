extends SceneTree

const Main = preload("res://game/main.gd")
var game: Main
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		printerr("FAIL: " + message)
		failures += 1

func cues() -> Array:
	var names := []
	for voice in game.audio.voices:
		if voice.stream != null:
			names.append(voice.stream.resource_name)
	return names

func simulate(frames: int = 1800) -> void:
	for frame in range(frames):
		if game.state != "flight": return
		game._physics_process(1.0 / 60.0)

func run() -> void:
	game = Main.new()
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var copy := Main.SwingAudio.new()
	var start := Time.get_ticks_usec()
	root.add_child(copy)
	print("Sound bank generation on this host: %.2f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	var size := 0
	for cue in game.audio.samples:
		var pcm: PackedByteArray = game.audio.samples[cue].data
		check(copy.samples[cue].data == pcm, "%s repeats without variation" % cue)
		size += pcm.size()
		var peak := 0
		for i in range(0, pcm.size(), 2):
			peak = maxi(peak, absi(pcm.decode_s16(i)))
		check(peak > 1000 and peak < 32767 and pcm.decode_s16(pcm.size()-2) == 0, "%s audible, unclipped and fades to silence" % cue)
	copy.free()
	print("Cached PCM: %d bytes" % size)
	check(size < 200000, "small sound bank")

	# Play a drive, retry and hole a putt through the real physics loop.
	game.round_length = 18
	game.start_round()
	game.shoot(1.0)
	simulate(45)
	check(game.impact_pending and cues() == ["swish"], "downswing begins before impact")
	simulate(8)
	check(not game.impact_pending and cues() == ["swish", "wood"], "one strike exactly at launch")
	simulate()
	if game.state == "replay": game.end_replay()
	check(game.state == "result" and "turf" in cues(), "landing on grass")
	game.take_breakfast_ball()
	check("egg" in cues(), "mulligan keeps its egg crack")
	game.audio.stop()
	game.players[0].pos = game.course.ground_point(game.course.pin.x, game.course.pin.z + 2.0, game.BALL_GROUND_CLEARANCE)
	game._prepare_turn()
	game.shoot(2.0 / (game.club_range() * game.YARD))
	simulate()
	check(game.players[0].done and "putt" in cues() and not "swish" in cues(), "short putt taps without a swish")
	check("cup" in cues() and "chime" in cues(), "cup and success overlap")

	game.start_practice()
	game.set_practice_station(1)
	game.audio.stop()
	game.shoot(0.55)
	simulate()
	check("iron" in cues(), "wedge strike")
	game.audio.land("BUNKER", 12.0)
	check("sand" in cues(), "soft sand impact")
	game.retry_practice()
	game._penalty("WATER")
	check("splash" in cues(), "water penalty")
	game.toggle_sound()
	check(cues().is_empty() and not game.music.playing, "muting stops every voice")
	game.retry_practice()
	game.shoot(0.55)
	simulate()
	check(cues().is_empty(), "muted swing stays quiet")
	game.free()
	# The mixer runs on wall time even during accelerated simulation.
	var drain_until := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	print("SWING_AUDIO_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
