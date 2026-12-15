extends SceneTree

const Data = preload("res://game/data.gd")

# Use Godot's encoder so the web build needs no external image tools.
# Each group contains a PNG path, its WebP output and a square size (0 keeps the original).
func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() == 2 and paths[0] == "--lobby":
		# Use the same crop as the clubhouse, including the separate unlock portrait.
		for id in Data.GOLFERS.size():
			var image := Data.portrait(id).get_image()
			if image == null or image.is_empty():
				quit(1)
				return
			image.resize(200, 200, Image.INTERPOLATE_LANCZOS)
			var err := image.save_webp(paths[1].path_join("golfer-%d.webp" % id), true, 0.9)
			if err != OK:
				quit(err)
				return
		quit()
		return
	if paths.size() == 2: paths.append("0")
	if paths.is_empty() or paths.size() % 3 != 0:
		quit(1)
		return
	for i in range(0, paths.size(), 3):
		var image := Image.load_from_file(paths[i])
		if image == null or image.is_empty():
			quit(1)
			return
		var edge := paths[i + 2].to_int()
		if edge > 0:
			image.resize(edge, edge, Image.INTERPOLATE_LANCZOS)
		var result := image.save_webp(paths[i + 1], true, 0.9)
		if result != OK:
			quit(result)
			return
	quit()
