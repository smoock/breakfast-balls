extends RefCounted
## Matches the panel dimensions and score rails in tools/build_augusta_board.py.
const Data = preload("res://game/data.gd")
const FONT = preload("res://game/assets/fonts/NotoSans-Bold-Latin.ttf")
const PITCH := 0.34
const INK := Color("25332e")
const UNDER := Color("bf1a1e")
const OVER := Color("13663f")

static func build(course: Node3D) -> void:
	if not course.layout.has("boards"): return
	var mesh: Mesh = course._understory_mesh("res://game/assets/models/augusta_board.glb")
	var enamel := mesh.surface_get_material(0) as StandardMaterial3D
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	enamel.albedo_color = Color("e9eeeb")
	for board in course.layout.boards:
		var center: Vector2 = course.green_center + Vector2(board[0],board[1])
		var base: Vector3 = course.ground_point(center.x,center.y)
		var axis := Vector2.RIGHT.rotated(-board[2])
		for face in int(board[3]):
			var sign: MeshInstance3D = course.mesh_node(mesh,null,base)
			sign.name = "LeaderBoard"
			sign.rotation.y = board[2] + face * PI
			if board[3] > 1: sign.translate_object_local(Vector3.BACK * 0.39)
			course.boards.append(sign)
		# Central post, main panel and lower wings, in world coordinates.
		for rail in [[-0.36,0.36,-2,3.25],[-4.15,4.15,3.21,8.39],[-6.4,-4.15,3.21,5.93],[4.15,6.4,3.21,5.93]]:
			course.walls.append([center + axis*rail[0], center + axis*rail[1], base.y+rail[2], base.y+rail[3]])

# Lay out names and cumulative scores once per hole. All the boards on that
# hole share one mesh. Leave any unplayed columns empty, including on a trio.
static func post_scores(boards: Array, players: Array, holes: Array) -> void:
	var rows := []
	for player in players:
		var total := 0
		var marks := []
		for i in mini(holes.size(),player.scores.size()):
			var column: int = holes[i]
			total += int(player.scores[i]) - int(Data.HOLES[column][1])
			marks.append(Vector2i(column,total))
		rows.append({"tag":player.tag, "marks":marks, "total":total})
	if rows.is_empty(): return
	rows.sort_custom(func(a,b): return a.total < b.total)
	var type := SurfaceTool.new()
	type.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glyphs := {}
	for i in rows.size():
		var row: Dictionary = rows[i]
		var y := 7.13-i*PITCH
		_print(type,glyphs,row.tag,-2.89,y,INK)
		for mark: Vector2i in row.marks:
			var color := UNDER if mark.y < 0 else (OVER if mark.y > 0 else INK)
			_print(type,glyphs,str(absi(mark.y)),4.04-(17.5-mark.x)*PITCH,y,color)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	type.set_material(paint)
	var letters := type.commit()
	for sign in boards:
		var scores := MeshInstance3D.new()
		scores.mesh = letters
		scores.name = "Scores"
		scores.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.add_child(scores)

static func _print(st: SurfaceTool, glyphs: Dictionary, value: String, x: float, y: float, color: Color) -> void:
	for index in value.length():
		var ch := value[index]
		if ch == " ": continue
		if not glyphs.has(ch):
			var glyph := TextMesh.new()
			glyph.font = FONT
			glyph.text = ch
			glyph.font_size = 26
			glyph.pixel_size = 0.01
			glyph.depth = 0.0
			var center := glyph.get_aabb().get_center()
			var faces := glyph.get_faces()
			for j in faces.size(): faces[j] -= center
			glyphs[ch] = faces
		var dx := (index - (value.length()-1)*0.5)*0.162
		st.set_color(color)
		for v: Vector3 in glyphs[ch]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(x+dx,y,0.365)+v)
