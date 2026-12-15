extends "res://tests/woodland_visual_qa.gd"
## Inspect the real imported models on the opening tee, without changing the game camera.
## --script res://tests/golfer_visual_qa.gd -- --output=/absolute/directory [--quick]

func matrix(t: Transform3D) -> Array:
	return [[t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x],
			[t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y],
			[t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z],
			[0,0,0,1]]

# Use the actual address pose to stage an editable Blender fitting room.
# The same mesh data is shared between the studio and the portable GLB.
func studio_pose(identity: int) -> Dictionary:
	var player: Node3D = game.golfer
	# The opening tee slopes across the line of play. Resolve only the ankles
	# on the studio's level floor, then restore the live terrain samples.
	for side in [-1, 1]:
		var shoe: Node3D = player.get_node("Shoe%d" % side)
		var shin: Node3D = player.get_node("Shin%d" % side)
		shoe.position.y = 0.075 - 0.04
		shin.pose(shin.position, shoe.transform * Vector3(0,0.04,0.10))
	player.update_skin(game.club, player.strike_offset(game.club, game.BALL_RADIUS / game.Character.PLAYER_SCALE))
	var skeleton: Skeleton3D = player.skeleton
	var bones := {}
	for index in skeleton.get_bone_count():
		var rest := skeleton.get_bone_global_rest(index)
		bones[skeleton.get_bone_name(index)] = matrix(skeleton.get_bone_global_pose(index)*rest.affine_inverse())
	var pose := {"bones": bones, "shirt": game.Data.GOLFERS[identity][2], "pieces": {}}
	for part in [player.torso.get_node("HeadPivot/Face"),player.torso.get_node("HeadPivot/TourCap"),
			game.swing_parts[6],game.swing_parts[6].get_node("Handle"),player.clubheads[game.club]]:
		var label: String = "Shaft" if part == game.swing_parts[6] else part.name
		pose.pieces[label] = matrix(player.global_transform.affine_inverse()*part.global_transform)
	game._pose_swing(0)
	return pose

func view(label: String, anchor: Node3D, center: Vector3, camera_offset: Vector3, fov: float) -> void:
	game.camera.fov = fov
	game.camera.global_position = anchor.to_global(center + camera_offset)
	game.camera.look_at(anchor.to_global(center), anchor.global_basis.y.normalized())
	await capture(label)

func run() -> void:
	var quick := "--quick" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Provide a writable --output=/absolute/path")
		quit(1)
		return
	game = Main.new()
	game.sound_enabled = false
	game.records_enabled = false
	game.leaderboard_path = output.path_join("qa-scores.json")
	root.add_child(game)
	game.music.stop()
	game.set_process(false)
	game.set_physics_process(false)
	game.round_length = 18
	game.player_count = 1
	game.player_tags[0] = "TOUR"
	game.start_round()
	game._process(0)
	game.hud.hide()
	var ids := [0, 4, 7] if quick else range(8)
	var studio := []
	var studio_only := "--studio" in OS.get_cmdline_user_args()
	var original_fov: float = game.camera.fov
	for i in ids:
		game.players[0].golfer = i
		game._build_golfer()
		game._align_golfer()
		studio.append(studio_pose(i))
		if studio_only:
			continue
		var player: Node3D = game.golfer
		game.camera.fov = original_fov
		game._update_camera(0,true)
		game.hud.show()
		game.hud.queue_redraw()
		await capture("tee-%d" % i)
		game.hud.hide()
		var head := player.get_node("SwingTorso/HeadPivot")
		await view("face-%d" % i, head, Vector3(0, -0.045, -0.04), Vector3(0.43, 0.04, -1.32), 21)
		await view("side-%d" % i, head, Vector3(0, -0.04, -0.02), Vector3(1.35, 0.07, -0.32), 21)
		if not quick:
			await view("back-%d" % i, head, Vector3(0, -0.07, 0), Vector3(-0.49, 0.3, 1.3), 22)
			await view("address-%d" % i, player, Vector3(0, 1.04, -0.35), Vector3(2.7, 0.23, -4.5), 28)
		if i in [0, 7]:
			for slot in [0, 4, 6, 12]:
				game.select_club(slot)
				var mesh: MeshInstance3D = player.clubheads[slot]
				await view("badge-%d-%02d" % [i,slot], mesh, mesh.get_aabb().get_center(), Vector3(.55,.10,-.09), 21)
			game.select_club(0)
		if i == 0:
			await view("hands", player, game.ADDRESS_GRIP, Vector3(0.48, 0.17, -0.69), 25)
			await view("glove", player, game.ADDRESS_GRIP, Vector3(-0.51, 0.21, -0.68), 25)
			await view("shirt", player, Vector3(0, 1.48, -0.27), Vector3(0.56, -0.25, -1.75), 30)
			await view("shoes", player, Vector3(0.19, 0.1, -0.03), Vector3(0.74, 0.33, -0.59), 29)
			for tick in [0, 18, 33, 46, 51, 62, 89]:
				game._animate_stroke(tick / 60.0)
				if tick in [18,33,51,62,89]:
					var grip: Vector3 = player.to_local(game.swing_parts[6].to_global(Vector3.DOWN * game.Character.SHAFT_LENGTH * 0.5))
					await view("wrist-%02d" % tick, player, grip, Vector3(0.47, 0.21, -0.8), 28)
				await view("pose-%02d" % tick, player, Vector3(0, 1.27, -0.20), Vector3(1.4, 0.4, -5), 32)
			game._pose_swing(0)
	var output_file := FileAccess.open(output.path_join("fittings.json"), FileAccess.WRITE)
	output_file.store_string(JSON.stringify(studio))
	output_file.close()
	if studio_only:
		game.free()
		quit(0)
		return
	game.players[0].golfer = 0
	game._build_golfer()
	game._align_golfer()
	var clubs := [0, 6, 13] if quick else range(game.Data.CLUBS.size())
	for club in clubs:
		game.select_club(club)
		var contact: Node3D = game.swing_parts[7]
		await view("club-%02d" % club, contact, Vector3(0.09, 0.025, 0), Vector3(0.57, 0.34, -0.52), 26)
		game.ball.hide()
		await view("strike-%02d" % club, contact, Vector3(0.09, 0.023, 0), Vector3(-0.67, 0.26, -0.34), 25)
		game.ball.show()
	print("GOLFER_VISUAL_QA ", samples.size(), " views, ", failures.size(), " failures")
	game.free()
	quit(0 if failures.is_empty() else 1)
