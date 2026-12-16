extends CanvasLayer

# On a software WebGL device it can take longer to draw the course than the
# entire contact window. Keep the HUD at native resolution and reuse the last
# course frame while lining up a stationary shot. Both cameras share one world.
var game: Node
var scene := SubViewport.new()
var lens := Camera3D.new()
var frame := TextureRect.new()
var last_view: Array = []

func _ready() -> void:
	layer = -1
	process_priority = 10
	var window := get_viewport()
	scene.world_3d = window.find_world_3d()
	scene.world_2d = World2D.new()
	scene.gui_disable_input = true
	scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(scene)
	scene.add_child(lens)
	lens.fov = game.camera.fov
	lens.far = game.camera.far
	frame.texture = scene.get_texture()
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	window.disable_3d = true
	game.sun.directional_shadow_max_distance = 52.0
	RenderingServer.directional_shadow_atlas_set_size(512, true)
	_process(0)

func _process(_delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x < 2 or size.y < 2: return
	var view := [size, game.state, game.overview, game.club, game.player_index,
		game.course_index, game.hole_index, game.ball.position, game.aim, game.marker.position, game.marker.visible]
	var moving: bool = game.state in ["flight","replay"]
	if not moving and view == last_view:
		if game.state == "menu" or game.keyboard_charge or game.dragging: return
		if lens.position.distance_to(game.camera.position)<0.05: return
	last_view = view
	if size != frame.size:
		frame.size = size
		var scale_factor := minf(1.0, 700.0 / maxf(size.x,size.y))
		scene.size = Vector2i((size*scale_factor).round())
	lens.global_transform = game.camera.global_transform
	scene.render_target_update_mode = SubViewport.UPDATE_ONCE

func _exit_tree() -> void:
	get_viewport().disable_3d = false
