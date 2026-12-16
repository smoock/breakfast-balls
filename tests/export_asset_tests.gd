extends SceneTree

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game=load("res://game/main.gd").new(); root.add_child(game)
	game.set_process(false); game.set_physics_process(false); game.records_enabled=false
	var failures: int=0
	var skin: MeshInstance3D=game.golfer.skeleton.get_node("PlayerKit")
	var face: MeshInstance3D=game.golfer.torso.get_node("HeadPivot/Face")
	if skin.skin==null or skin.skin.get_bind_count()!=game.golfer.skeleton.get_bone_count():
		printerr("MISSING GOLFER SKIN"); failures+=1
	var has_complexion:=false
	for surface in face.mesh.get_surface_count():
		var material := face.get_active_material(surface) as ShaderMaterial
		if material and material.resource_name == "Complexion" and material.get_shader_parameter("roster_art") == game.Data.ROSTER_ART:
			has_complexion=true
	if not has_complexion:
		printerr("MISSING GOLFER COMPLEXIONS"); failures+=1
	var wind := Vector2(-2.25, 5.5)
	game.wind = wind
	for name in ["tree_pine_a", "tree_mature_pine", "tree_broadleaf_a", "tree_birch"]:
		var mesh: Mesh = game.course._mesh_from_scene("res://game/assets/models/%s.glb" % name)
		var textured_bark := false
		var windblown_leaves := false
		if mesh != null:
			for i in range(mesh.get_surface_count()):
				var mat := mesh.surface_get_material(i)
				if mat is StandardMaterial3D:
					textured_bark = mat.albedo_texture is Texture2D
				elif mat is ShaderMaterial:
					windblown_leaves = (mat.get_shader_parameter("leaf_spray") is Texture2D
						and mat.get_shader_parameter("course_wind") == wind)
		if not textured_bark or not windblown_leaves:
			printerr("MISSING WOODLAND MATERIAL: " + name)
			failures += 1
	for name in ["rough_sedge", "woodland_fern", "azalea_bank", "azalea_bank_white", "azalea_bank_crimson"]:
		var mesh: Mesh = game.course._mesh_from_scene("res://game/assets/models/%s.glb" % name)
		var paint := mesh.surface_get_material(0) as StandardMaterial3D if mesh else null
		if paint == null or not paint.vertex_color_use_as_albedo:
			printerr("MISSING PAINTED UNDERSTORY: " + name)
			failures += 1
	var belt := game.course.get_node_or_null("DistantWoodland") as MultiMeshInstance3D
	if belt == null or not (belt.material_override.get_shader_parameter("elevations") is Texture2D):
		printerr("MISSING DISTANT WOODLAND ATLAS")
		failures += 1
	for model_name in ["tee_sign", "tee_marker", "magnolia_clubhouse", "augusta_board"]:
		if game.course._mesh_from_scene("res://game/assets/models/%s.glb" % model_name) == null:
			printerr("MISSING COURSE MODEL: " + model_name)
			failures += 1
	var turf: ShaderMaterial = game.course.terrain_mesh.material_override
	if not (turf.get_shader_parameter("turf_grain") is Texture2D and turf.get_shader_parameter("canopy_map") is Texture2D and turf.get_shader_parameter("pine_straw") is Texture2D):
		printerr("MISSING TURF DETAIL")
		failures += 1
	for i in game.Data.GOLFERS.size():
		var portrait: AtlasTexture = game.Data.portrait(i)
		if not Rect2(Vector2.ZERO, portrait.atlas.get_size()).encloses(portrait.region):
			printerr("MISSING PORTRAIT: %d"%i); failures+=1
	# Inspect the loop that _ready started. A second _start_music here
	# used to replace the first stream while its playback was still live.
	await process_frame
	if game.music.stream==null or not game.music.playing:
		printerr("MUSIC NOT PLAYING"); failures+=1
	else:
		if game.music.stream.get_length()<20 or game.music.stream.loop_end<=0:
			printerr("INVALID MUSIC LOOP"); failures+=1
		print("MUSIC: %.2f seconds, loop end %d, playing %s"%[game.music.stream.get_length(),game.music.stream.loop_end,game.music.playing])
	print("EXPORT_ASSET_TESTS: %d failures"%failures)
	game.music.stop()
	game.audio.stop()
	game.queue_free()
	# Let the audio mixer release the final playbacks before the SceneTree shuts down.
	await create_timer(0.35).timeout
	quit(1 if failures else 0)
