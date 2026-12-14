extends SceneTree
const SharedRecords=preload("res://game/shared_records.gd")
class TestGame extends Node:
	var qa_mode: bool=false
	var records_enabled: bool=true
	var state: String="menu"
	func _default_leaderboard() -> Dictionary: return {}
class TestRecords extends SharedRecords:
	func available() -> bool: return true
var failures: int=0
var game: TestGame
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
	if not ok: failures+=1; printerr("FAIL: "+label)
func settled(records: Node) -> void:
	for i in range(180):
		await create_timer(0.1).timeout
		if not records.busy: return
	check(false,"request completed within timeout")
func run() -> void:
	game=TestGame.new(); root.add_child(game)
	var records:=TestRecords.new(); records.game=game
	var path: String=OS.get_cache_dir()+"/breakfast-record-queue-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	records.storage_path=path; records.endpoint="http://127.0.0.1:8062/api/leaderboard"
	root.add_child(records); records.set_process(false)
	records.submit("back_nine",29,"JO",1)
	await settled(records)
	check(records.pending.is_empty(),"successful HTTP submission acknowledges local queue")
	check(records.book(1).back_nine.name=="JO" and records.book(1).back_nine.value==29,"server response updates shared book")
	var before: int=int(records.book(0).hole_in_ones.value)
	records.endpoint="http://127.0.0.1:1/api/leaderboard"
	records.submit("hole_in_ones",1,"A",0)
	await settled(records)
	check(records.pending.size()==1 and records.status.begins_with("Offline"),"network failure retains pending ace")
	var id: String=records.pending[0].id
	records.free()
	var restored:=TestRecords.new(); restored.game=game; restored.storage_path=path
	restored.endpoint="http://127.0.0.1:8062/api/leaderboard"
	root.add_child(restored); restored.set_process(false)
	check(restored.pending.size()==1 and restored.pending[0].id==id,"restart restores the same event ID")
	restored.refresh(); await settled(restored)
	check(restored.pending.is_empty() and restored.book(0).hole_in_ones.value==before+1,"retry records the ace and clears queue")
	# Simulate the server committing while the response/ack was lost.
	restored.pending.append({"id":id,"kind":"hole_in_ones","value":1,"name":"A","tees":0})
	restored.refresh(); await settled(restored)
	check(restored.book(0).hole_in_ones.value==before+1,"retry of committed ace does not double count")
	restored.free(); game.free(); DirAccess.remove_absolute(path)
	print("SHARED_RECORDS_TESTS: %d failures"%failures); quit(1 if failures else 0)
