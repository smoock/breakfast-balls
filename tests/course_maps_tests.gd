extends SceneTree
## Drive full rounds through physics on both tee sets of all six courses.
## No browser, network, GPU, user profile or server required.
const Main = preload("res://game/main.gd")
const Data = preload("res://game/data.gd")
const YARD := 0.9144
const TOTALS := [[7565,6365],[6670,6044],[6801,6471],[7802,6635],[7352,6670],[6961,6307]]
var game: Node
var failures := 0
var checks := 0
var shots := 0
var worst_error := 0.0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ", game.course.course_id, " #", game.hole_index+1, " ", what)

func check_card(index: int) -> void:
	var card: Dictionary = Data.COURSES[index]
	var yards := [0,0]
	var par := 0
	var ranks := []
	check(card.holes.size()==18,"eighteen holes")
	for h in card.holes.size():
		par += card.holes[h][1]
		ranks.append(card.holes[h][4])
		for tee in 2: yards[tee] += Data.hole_yards(h,tee,index)
	ranks.sort()
	check(ranks==range(1,19),"handicap permutation")
	check(yards==TOTALS[index] and par==72,"published tee totals")
	for h in card.challenge:
		check(card.holes[h][1]==3,"challenge is a short hole")
	check(card.trio.size()==3 and card.challenge.size()==3,"three featured and challenge holes")

func check_books() -> void:
	# Simulate an existing two-tee save, then round-trip all twelve books.
	for tee in 2: game.record_book(tee).course_total.value=70+tee
	game._save_leaderboard()
	game._load_leaderboard()
	check(not game.leaderboard.has("courses"),"legacy save loads without a course key")
	for index in range(1,6):
		game.select_course(index)
		for tee in 2:
			check(game.record_book(tee).course_total.value==999,"new book is empty")
			game.record_book(tee).course_total.value=70+index*2+tee
	game._save_leaderboard()
	game._load_leaderboard()
	for index in 6:
		game.select_course(index)
		for tee in 2:
			check(game.record_book(tee).course_total.value==70+index*2+tee,"saved course and tee records")
	game.select_course(0)
	DirAccess.remove_absolute(game.leaderboard_path)

func check_tree(c: Node3D, offset: Vector2) -> void:
	for tree: Vector3 in c.trees:
		if (Vector2(tree.x,tree.z)-c.green_center).distance_to(offset)<1.6:
			check(true,"strategic tree")
			return
	check(false,"missing strategic tree at "+str(offset))

func check_road(c: Node3D) -> void:
	check(c.walls.size()==2 and c.buildings.size()>=6,"hotel, shed and stone wall")
	check(c.mapped.lie_at(c.green_center + Vector2(10,-15))=="ROAD","paved road behind the green")
	check(c.mapped.lie_at(c.green_center + Vector2(-1.8,13.2))=="BUNKER","Road Hole bunker")
	var a: Vector2 = c.walls[0][0]
	var b: Vector2 = c.walls[0][1]
	var point: Vector2 = (a+b)*0.5
	var normal := (b-a).orthogonal().normalized()
	var origin: Vector3 = c.ground_point(point.x,point.y,0.36)
	var direction := Vector3(normal.x,0,normal.y)
	var saved: Vector3 = game.ball_pos
	var velocity: Vector3 = game.velocity
	for loft in [0,4]:
		var center: Vector3 = origin+Vector3.UP*loft
		game.ball_pos = center+direction
		game.velocity = direction*22
		game._resolve_walls(center-direction)
		if loft==0:
			check(game.velocity.dot(direction)<0,"low shot banks off wall")
		else:
			check(game.velocity.dot(direction)>0,"loft clears wall")
	game.ball_pos = saved
	game.velocity = velocity

func check_tower(c: Node3D) -> void:
	check(c.boards.size()==1, "leader board beside the finishing green")
	if c.boards.is_empty(): return
	var board: MeshInstance3D = c.boards[0]
	var scores := board.get_node_or_null("Scores") as MeshInstance3D
	check(scores != null and scores.mesh.get_aabb().size.x > 6, "17 completed holes are posted")
	var saved: Vector3 = game.ball_pos
	var speed: Vector3 = game.velocity
	var normal := board.basis.z
	for sample in [Vector3(0,1,1),Vector3(2,2,0),Vector3(2,6,1),Vector3(5,5,1),Vector3(5,7,0),Vector3(0,9,0)]:
		var center := board.to_global(Vector3(sample.x,sample.y,0))
		game.ball_pos = center-normal
		game.velocity = -normal*20
		game._resolve_walls(center+normal)
		check((game.velocity.dot(normal)>0) == (sample.z==1), "post and panel collision, clear below and above")
	game.ball_pos = saved
	game.velocity = speed

func check_geometry(tees: int) -> void:
	var c: Node3D = game.course
	check(c.lie_at(c.tee)=="TEE" and c.lie_at(c.pin)=="GREEN","legal tee and pin")
	check(c.mapped.lie_at(Vector2(c.tee.x,c.tee.z)) not in ["WATER","BUNKER"],"dry tee")
	check(c.green_bounds.has_point(Vector2(c.pin.x,c.pin.z)), "green framing")
	check(c.terrain_mesh.material_override.get_shader_parameter("course_mask")==c.mapped.texture,"shared texture")
	check(c.terrain_mesh.material_override.get_shader_parameter("context_map")!=null,"context loaded")
	check(c.get_node_or_null("SurroundingTerrain")!=null,"terrain reaches beyond playing area")
	check(c.mapped.context_height(c.green_center) > -150,"finite surrounding ground")
	for side in [-5,5]:
		check(absf(c.height_at(c.tee.x+side,c.tee.z)-c.tee.y+c.TEE_CLEARANCE)<0.01,"level tee markers")
	var prev := Vector2(c.tee.x,c.tee.z)
	var length := 0.0
	for i in range(1,513):
		var z := lerpf(c.tee.z,-c.length_m,i/512.0)
		var next := Vector2(c.center_x(z),z)
		length += prev.distance_to(next)
		prev = next
	var yards := Data.hole_yards(c.hole_index,tees,game.course_index)
	var error := absf(length / YARD - yards)
	worst_error = maxf(worst_error,error)
	check(error<0.1,"route %0.2f vs %d yards" % [length/YARD, yards])
	check(c.mapped.elevation.size() > 10000 and c.pin.is_finite(),"elevation samples")
	var has_pair: bool = c.course_id=="st_andrews" and c.hole_index not in [0,8,16,17]
	check(is_instance_valid(c.other_flag)==has_pair,"correct number of flags")
	if has_pair:
		check(c.lie_at(c.other_flag.position)=="GREEN" and c.pin.distance_to(c.other_flag.position)>14,"partner on shared green")
		check(c.pin_flag.material_override.get_shader_parameter("flag_color")!=c.other_flag.material_override.get_shader_parameter("flag_color"),"outward and returning colours")
	if c.hole_index==17:
		check(not c.buildings.is_empty(),"finishing-hole buildings")
	if tees: return
	match [c.course_id,c.hole_index+1]:
		["magnolia",18]:
			check_tower(c)
			check_tree(c, Vector2(8.6,397.4))
			check_tree(c, Vector2(-16.6,396.1))
			check(c.has_node("ClubhouseOak") and c.has_node("AugustaClubhouse"),"clubhouse and live oak")
		["magnolia",15]:
			check(c.boards.size()==2 and c.boards[0].basis.z.dot(c.boards[1].basis.z) < -0.99,"two-sided tower")
		["sawgrass",16]:
			check_tree(c, Vector2(-22.4,50.7))
			check_tree(c, Vector2(-7.6,47.9))
		["sawgrass",17]:
			for offset in [Vector2(-25,0),Vector2(24,0),Vector2(0,34)]:
				check(c.mapped.lie_at(c.green_center+offset)=="WATER","lake around island")
			check_tree(c, Vector2(35.2,42.1))
			check(c.mapped.lie_at(c.green_center+Vector2(6.8,8.4))=="BUNKER","small island bunker")
		["st_andrews",17]:
			check_road(c)
		["st_andrews",18]:
			check(c.trees.is_empty() and c.bridges.size()==1,"open links and Swilcan Bridge")
		["pebble_beach",18]:
			for point in [Vector2(72.9,228.2),Vector2(74.8,213.4),Vector2(30.4,8.7)]: check_tree(c,point)
			check(c.mapped.lie_at(c.green_center+Vector2(-24,38))=="WATER","ocean beside 18")
		["torrey_south",18]:
			var pond: Vector2 = c.green_center+Vector2(-8.2,30)
			check(c.mapped.lie_at(pond)=="WATER" and absf(c.pin.y-c.height_at(pond.x,pond.y))<5,"pond below the green")
		["torrey_south",3],["pebble_beach",7]:
			check(c.pin.y-c.tee.y < -7,"downhill ocean par three")
		["pinehurst_2",1]:
			check(c.mapped.native_sand,"native sand outside mown turf")

func play_shot() -> void:
	var pin: Vector3 = game.course.pin
	if game.club==13 or game.distance_to_pin() <= game.club_range()*game.lie_factor()*1.05:
		game.plan_at(Vector2(pin.x,pin.z))
	check(game.preview.target.is_finite(),"shot preview")
	game.shoot(game.preview_power())
	shots += 1
	for frame in 2100:
		if game.state!="flight": break
		game._physics_process(1.0/60.0)
	if game.state=="replay": game.end_replay()
	check(game.state=="result" and game.ball_pos.is_finite(),"shot settles")
	if game.state=="result": game.advance_turn()

func run() -> void:
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	# A fresh headless profile may have no OS cache folder yet.
	var cache := OS.get_cache_dir()
	if DirAccess.make_dir_recursive_absolute(cache) != OK:
		printerr("Cannot create the test cache directory ", cache)
		quit(1)
		return
	game.leaderboard_path = cache.path_join("bb-map-check-%d.json" % OS.get_process_id())
	game.preferences_path = game.leaderboard_path+".cfg"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	check(Data.COURSES.size()==6,"all courses")
	check_books()
	var original: Dictionary = game.record_book()
	for index in Data.COURSES.size():
		game.return_to_menu()
		game.select_course(index)
		check_card(index)
		check(is_same(game.record_book(0),original)==(index==0),"only Augusta uses the original book")
		check(not is_same(game.record_book(0),game.record_book(1)),"separate tee records")
		for tee in 2:
			game.tees = tee
			game.start_round()
			check(game.round_tees==tee,"round locks selected tee")
			for hole in 18:
				check_geometry(tee)
				for attempt in 11:
					if game.state!="aim": break
					play_shot()
				check(game.state=="scorecard" and game.players[0].scores.size()==hole+1 and game.hole_index==hole,"scorecard advances")
				game.next_hole()
				await process_frame
			check(game.state=="finished","18-hole results")
			print("PLAYED ", game.course.course_id, " tees ", tee, " ", game.players[0].scores)
			game.return_to_menu()
		game.round_length=3
		game.amen_corner=true
		game.start_round()
		check(game.round_holes==Data.COURSES[index].trio,"featured holes")
		game.return_to_menu()
		game.mode=game.CLOSEST_TO_PIN
		game.start_round()
		check(game.round_tees==0 and game.round_holes==Data.COURSES[index].challenge,"challenge card and tee")
		var first_pin: Vector3 = game.course.pin
		for visit in 3:
			if index==1 and visit==2:
				check(game.course.pin.distance_to(first_pin)>5 and game.course.lie_at(game.course.pin)=="GREEN","alternate pin")
			play_shot()
			game.next_hole()
			await process_frame
		check(game.state=="finished","challenge results")
		game.mode=0
		game.round_length=18
		game.amen_corner=false
	game.return_to_menu()
	game.start_practice()
	check(game.course_index==0 and game.course.hole_index==13,"calibrated practice station")
	game.return_to_menu()
	check(game.course_index==5,"practice restores selection")
	game.select_course(0)
	game.start_round()
	check(game.course.mapped!=null and game.course.course_id=="magnolia" and game.course.lie_at(game.course.pin)=="GREEN","back to Augusta National")
	print("COURSE_MAPS_TESTS: %d checks, %d shots, %0.3f yd max route error, %d failures" % [checks,shots,worst_error,failures])
	game.free()
	quit(1 if failures else 0)
