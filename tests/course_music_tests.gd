extends SceneTree

const Main = preload("res://game/main.gd")
const Music = preload("res://game/course_music.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL: ", label)
		failures += 1

func check_catalog() -> void:
	var music := Music.new()
	root.add_child(music)
	var seconds := 0.0
	var tracks := {}
	for course in Main.Data.COURSES:
		for hole in course.holes.size():
			var key := "%s-%02d" % [course.id, hole + 1]
			music.select(key, true)
			var cue := music.stream as AudioStreamOggVorbis
			check(cue != null and cue.resource_name == key and music.playing, "plays " + key)
			if cue == null: continue
			# Decode across the seam. Compare sound, independent of file names and tags.
			var decoder := cue.instantiate_playback()
			decoder.start(cue.get_length() - .1)
			var frames := decoder.mix_audio(1.0, roundi(AudioServer.get_mix_rate() * .5))
			check(cue.loop_offset == 0 and decoder.get_loop_count() == 1, "full loop for " + key)
			decoder.stop()
			var peak := 0.0
			for frame in frames:
				peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
			check(peak > .01 and peak < 1, "audible, unclipped join for " + key)
			var signature := hash(frames)
			check(not tracks.has(signature), "distinct music for " + key)
			tracks[signature] = key
			seconds += cue.get_length()
			music.stop()
		await process_frame
	print("Course music: %d cues, %.1f minutes" % [tracks.size(), seconds / 60])
	music.free()

func run() -> void:
	await check_catalog()
	var game := Main.new()
	game.records_enabled = false
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var music := game.music
	check(music.stream.resource_name == Music.CLUBHOUSE, "original clubhouse theme")
	game.select_course(4)
	game.player_count = 2
	game.amen_corner = true
	game.start_round()
	check(music.stream.resource_name == "sawgrass-16" and music.outgoing.playing, "fade into the featured route")
	await create_timer(Music.FADE + .15).timeout
	check(music.outgoing.stream == null and is_equal_approx(music.current.volume_db, Music.LEVEL), "old cue released")
	var playback := music.current.get_stream_playback()
	game._prepare_turn()
	game.build_current_hole()
	check(music.current.get_stream_playback() == playback, "same hole does not restart")
	game.hole_done = true
	game.next_hole()
	check(music.stream.resource_name == "sawgrass-17", "advance to Island Green")
	game.toggle_sound()
	check(not music.playing and music.outgoing.stream == null, "muting cancels both sides of a fade")
	game.hole_done = true
	game.next_hole()
	check(not music.playing, "advance while muted")
	game.toggle_sound()
	check(music.stream.resource_name == "sawgrass-18", "unmute on current green")
	game.return_to_menu()
	game.start_practice()
	check(music.stream.resource_name == "magnolia-14", "practice uses Chinese Fir")
	playback = music.current.get_stream_playback()
	game.set_practice_station(1)
	check(music.current.get_stream_playback() == playback, "practice retry continues")
	game.return_to_menu()
	check(music.stream.resource_name == Music.CLUBHOUSE, "restore clubhouse after rapid changes")
	game.free()
	await create_timer(.35).timeout
	print("COURSE_MUSIC_TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
