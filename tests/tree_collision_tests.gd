extends SceneTree

const Main=preload("res://game/main.gd")
var checks: int=0
var failures: int=0

class FlatGrove extends Node3D:
	var trees: Array=[]
	var samples: int=0

	func height_at(_x: float,_z: float) -> float:
		samples+=1
		return 0.0

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: "+label)

func _initialize() -> void:
	if "--benchmark" in OS.get_cmdline_user_args():
		call_deferred("benchmark")
		return
	var game=Main.new()
	var grove:=FlatGrove.new()
	game.course=grove
	for i in range(200):
		grove.trees.append(Vector3(30+i,10,30-i))
	game.ball_pos=Vector3(1,2,0)
	game.velocity=Vector3.RIGHT*12
	game._resolve_trees(Vector3(0,2,0))
	check(grove.samples==0,"a clear path avoids all 200 terrain lookups")

	grove.trees.append(Vector3(0,10,0))
	var center:=Vector3(0,2,0)
	for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK,Vector3(1,0,-1).normalized()]:
		grove.samples=0
		game.ball_pos=center+direction*8
		game.velocity=direction*40
		game._resolve_trees(center-direction*8)
		check(grove.samples==1,"only the tree inside the sweep needs a height sample")
		check(game.velocity.dot(direction)<0 and game.ball_pos.is_equal_approx(center-direction*0.545),"swept trunk rebounds even with both endpoints beyond the canopy")

	# At the crown's edge a stationary shot can still clip a branch.
	for side in [-1,1]:
		game.tree_hits.clear()
		game.ball_pos=Vector3(side*3.49,12,0)
		game.velocity=Vector3.FORWARD*10
		game._resolve_trees(game.ball_pos)
		game._resolve_trees(game.ball_pos)
		check(game.tree_hits.has(200) and is_equal_approx(game.velocity.length(),7.2),"near-edge foliage keeps its original index and slows once")

	# A trunk pushes this overlapping ball into a shorter neighbour's crown.
	grove.trees=[Vector3(0,10,0),Vector3(3.8,1.5,0)]
	game.ball_pos=center
	game.velocity=Vector3.RIGHT
	game._resolve_trees(center)
	check(game.tree_hits.has(1),"subsequent trees see the corrected endpoint")
	game.free()
	grove.free()
	print("TREE_COLLISION_TESTS: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)

# Run with --headless --script res://tests/tree_collision_tests.gd -- --benchmark
# Time a full physical shot without rendering, course construction or input.
func benchmark() -> void:
	var game=Main.new()
	game.sound_enabled=false
	game.records_enabled=false
	root.add_child(game)
	game.round_length=18
	game.start_round()
	for hole in [0,12]:
		game.round_position=hole
		game.hole_index=hole
		game.start_hole()
		game.wind=Vector2.ZERO
		var times: Array[float]=[]
		for attempt in range(4):
			game.players[0].strokes=0
			game.players[0].pos=game.course.tee
			game._prepare_turn()
			game.club=0
			game.shoot(1.0)
			var start:=Time.get_ticks_usec()
			for frame in range(2000):
				if game.state!="flight": break
				game._physics_process(1.0/60.0)
			var elapsed: float=(Time.get_ticks_usec()-start)/1000.0
			if attempt>0: times.append(elapsed)
			check(game.state in ["result","replay"],"benchmark drive settled")
		times.sort()
		print("Hole %d, %d trees, median %.2f ms, carry %.5f yd, roll %.5f yd, end %s"%[hole+1,game.course.trees.size(),times[1],game.shot_carry,game.shot_roll,game.ball_pos])
	game.free()
	quit(1 if failures else 0)
