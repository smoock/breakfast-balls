extends SceneTree

const Main=preload("res://game/main.gd")
const Donations=preload("res://game/donations.gd")
var checks: int=0
var failures: int=0
var game: Node3D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: "+label)

func visible_after_frame() -> bool:
	await process_frame
	await process_frame
	return game.hud.donate_button.visible

func run() -> void:
	game=Main.new()
	game.sound_enabled=false; game.records_enabled=false
	root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	check(await visible_after_frame(),"donation available in clubhouse")
	check(not game.hud.donate_button.has_focus(),"home donation does not take focus")
	for overlay in ["settings_open","help_open","parsec_setup_open"]:
		game.set(overlay,true)
		check(not await visible_after_frame(),"home donation hidden behind "+overlay)
		check(Donations.open_checkout(game)=="","overlay prevents checkout activation")
		game.set(overlay,false)
	game.state="name_entry"
	check(not await visible_after_frame(),"donation hidden during name entry")
	game.state="menu"
	game.start_practice()
	check(not await visible_after_frame(),"no donation in practice")
	game.return_to_menu()
	# Exercise real scoring/advance transitions with injected hole outcomes.
	for mode in [0,1,2]:
		game.mode=mode; game.player_count=4; game.round_length=3; game.start_round()
		check(not await visible_after_frame(),"no donation at tee in mode %d"%mode)
		for hole in range(3):
			for player in game.players:
				player.done=true; player.strokes=4
				player.challenge_shot={"points":0,"feet":99.0,"valid":false,"holed":false}
			game.state="result"; game.advance_turn()
			check(game.state=="scorecard","hole reaches scorecard")
			check(not await visible_after_frame(),"no donation on intermediate scorecard")
			game.next_hole()
		check(game.state=="finished" and await visible_after_frame(),"donation after completed mode %d"%mode)
		check(not game.hud.donate_button.has_focus(),"donation never takes focus automatically")
		if "--visual" in OS.get_cmdline_user_args():
			game.hud.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/tmp/breakfast-donation-mode-%d.png"%mode)
		game.online.active=true; game.online.seat=1
		check(await visible_after_frame(),"online guest can donate independently")
		game.help_open=true
		check(not await visible_after_frame(),"help overlay hides donation")
		game.help_open=false; game.online.active=false
		game.return_to_menu()
		check(await visible_after_frame(),"leaving results restores home donation")
		check(game.hud.donate_button.get_rect()==game.hud.Clubhouse.Home.DONATE,"button returns to home footer")
	check(Donations.valid_url(Donations.CHECKOUT_URL),"configured checkout uses Stripe HTTPS")
	for invalid in ["http://donate.stripe.com/x","https://donate.stripe.com.evil.test/x","javascript:alert(1)","https://example.com"]:
		check(not Donations.valid_url(invalid),"reject untrusted checkout URL")
	print("DONATION_TESTS: %d checks, %d failures"%[checks,failures])
	game.free(); quit(1 if failures else 0)
