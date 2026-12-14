extends SceneTree
const Main=preload("res://game/main.gd")
var checks: int=0
var failures: int=0
func check(value: bool,label: String) -> void:
	checks+=1
	if not value: failures+=1; printerr("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var game:=Main.new()
	game.records_enabled=false
	game.preferences_path=OS.get_cache_dir()+"/bb-player-feedback-preferences.cfg"
	game.leaderboard_path=OS.get_cache_dir()+"/bb-player-feedback-records.json"
	root.add_child(game)
	game.qa_mode=true
	var form=game.player_feedback
	form.storage_path=OS.get_cache_dir()+"/bb-player-feedback-test.json"
	form.pending.clear(); form.receipts.clear()
	check(not form.visible,"feedback starts closed")
	form.open_form()
	check(form.visible and game.state=="menu","feedback opens without starting a round")
	check(not form.snapshot.has("roomToken") and not form.snapshot.has("player_tags"),"diagnostics omit room tokens and player identities")
	form.title_input.text="a"; form.description.text="short"; form.submit()
	check(form.pending.is_empty(),"short feedback is rejected before submission")
	form.title_input.text="Putting sensitivity"; form.description.text="The putter moves too far when I drag slightly."; form.submit()
	check(form.pending.size()==1,"valid feedback is retained in the offline queue")
	check(form.pending[0].id.length()==32 and form.pending[0].receipt.length()==43,"each submission has an unpredictable ID and receipt")
	check(FileAccess.file_exists(form.storage_path),"offline report is persisted")
	check(form.title_input.text=="" and form.description.text=="","successful queueing clears the draft")
	form.close_form()
	game.start_practice(); form.open_form()
	check(game.state=="pause","feedback pauses a local practice shot")
	var key:=InputEventKey.new(); key.keycode=KEY_SPACE; key.pressed=true
	game._input(key)
	check(not game.keyboard_charge,"typing in feedback cannot charge a swing")
	form.close_form()
	check(game.state=="aim","closing feedback resumes the local practice state")
	game.pause_play(); form.open_form(); form.close_form()
	check(game.state=="pause","opening from pause preserves the pause menu")
	form.pending.clear();form._save()
	game.queue_free();await process_frame
	print("PLAYER_FEEDBACK_TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
