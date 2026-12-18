extends RefCounted
## A single hole from a surveyed course. One mask supplies the ball, turf and
## yardage book. Only the current hole needs a texture or unpacked elevation grid.
const Layouts = preload("res://game/layouts.gd")
const CourseMask = preload("res://game/course_mask.gd")
const ORIGIN := Vector2(-175,65)
const STEP := 2.5
const COLS := 141
const SCALE := 4 # texels per metre, with sub-texel distances to the cuts
const WATER := Color(0,0,0,1)

static var _course_path := ""
static var _plans: Array
static var _context_texture: Texture2D
static var _context_heights := PackedFloat32Array()
var context_uv: Transform2D
var context_size: Vector2i
var plan: Dictionary
var mask: Image
var texture: ImageTexture
var extent: Vector2
var green_bounds: Rect2
var north: Vector2
var elevation := PackedFloat32Array()
var rows: int
var native_sand := false
var length_m: float
var cup := Vector2.ZERO
var cup_height: float
var cup_grade: Vector2

func _init(id: String, hole: int, yards: int, alternate: bool) -> void:
	var path := "res://game/courses/" + id
	var file := FileAccess.open(path + ".bin", FileAccess.READ)
	if path != _course_path:
		_plans = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
		var grid: Array = _plans[0].context
		_context_texture = load(path + "_context.png")
		_context_heights = _read_grid(file,grid[2],grid[0],grid[1])
		_course_path = path
	plan = _plans[hole]
	native_sand = id == "pinehurst_2"
	north = Vector2(plan.north[0],plan.north[1])
	length_m = Layouts.projected_length(plan.x, yards*0.9144)
	var center := Vector2(0,-length_m)
	var frame: Array = plan.context
	context_size = Vector2i(frame[0],frame[1])
	context_uv = Transform2D(Vector2(frame[5],frame[6]),Vector2(frame[7],frame[8]),Vector2(frame[3],frame[4]))
	context_uv.origin -= context_uv.basis_xform(center)
	var offset: Array = plan.alternate if alternate and plan.has("alternate") else plan.cup
	cup = center + Vector2(offset[0],offset[1])
	rows = int(plan.terrain[2])
	file.seek(int(plan.terrain[0]))
	elevation = _read_grid(file,plan.terrain[1],COLS,rows)
	cup_height = _sample(cup.x,cup.y)
	cup_grade = (Vector2(_sample(cup.x+1,cup.y)-_sample(cup.x-1,cup.y),
		_sample(cup.x,cup.y+1)-_sample(cup.x,cup.y-1))*0.5).limit_length(0.024)
	green_bounds = Rect2(center,Vector2.ZERO)
	for ring: Array in plan.green:
		for i in range(0,ring.size(),2):
			green_bounds = green_bounds.expand(center + Vector2(ring[i],ring[i+1])*0.1)
	var size := Vector2i(350*SCALE,ceili((length_m+160)*SCALE))
	extent = Vector2(size) / SCALE
	mask = CourseMask.new().rasterize(plan,size,ORIGIN-center,SCALE,native_sand)
	mask.generate_mipmaps()
	texture = ImageTexture.create_from_image(mask)

func _read_grid(file: FileAccess, length: int, width: int, height: int) -> PackedFloat32Array:
	var raw := file.get_buffer(length).decompress(height*width*2,FileAccess.COMPRESSION_DEFLATE)
	var result := PackedFloat32Array()
	result.resize(height*width)
	for row in height:
		var cm := 0
		for col in width:
			var i := row*width+col
			cm += raw.decode_s16(i*2)
			result[i] = cm * 0.01
	return result

func configure_context(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("context_map",_context_texture)
	mat.set_shader_parameter("context_origin",context_uv.origin)
	mat.set_shader_parameter("context_x",context_uv.x)
	mat.set_shader_parameter("context_z",context_uv.y)

func context_height(p: Vector2) -> float:
	# Landscape outside the playable boundary. Like the fine grid, use the
	# longer tee as the vertical datum, even when playing the forward tees.
	var uv := (context_uv*p)*Vector2(context_size) - Vector2(0.5,0.5)
	uv = uv.clamp(Vector2.ZERO,Vector2(context_size)-Vector2.ONE)
	var col := mini(int(uv.x),context_size.x-2)
	var row := mini(int(uv.y),context_size.y-2)
	var i := row*context_size.x+col
	var j := i+context_size.x
	return lerpf(lerpf(_context_heights[i],_context_heights[i+1],uv.x-col),
		lerpf(_context_heights[j],_context_heights[j+1],uv.x-col),uv.y-row)-plan.terrain[3]

func _sample(x: float, z: float) -> float:
	var u := clampf((x-ORIGIN.x)/STEP,0,COLS-1)
	var v := clampf((ORIGIN.y-z)/STEP,0,rows-1)
	var col := mini(int(u),COLS-2)
	var row := mini(int(v),rows-2)
	var i := row*COLS+col
	return lerpf(lerpf(elevation[i],elevation[i+1],u-col),
		lerpf(elevation[i+COLS],elevation[i+COLS+1],u-col),v-row)

func height_at(x: float, z: float) -> float:
	var height := _sample(x,z)
	var delta := Vector2(x,z)-cup
	if delta.length_squared() > 25: return height
	# Ease the gradient immediately beside the playable pin.
	return lerpf(cup_height+delta.dot(cup_grade),height,smoothstep(1.5,5,delta.length()))

func lie_at(p: Vector2) -> String:
	# Match the level-zero bilinear lookup in the course shader. Sampling a
	# single nearest texel would move the lie by up to 18 cm at diagonal cuts.
	var texel := (p-ORIGIN)*Vector2(SCALE,-SCALE)-Vector2(0.5,0.5)
	texel = texel.clamp(Vector2.ZERO,Vector2(mask.get_size())-Vector2.ONE)
	var x := mini(int(texel.x),mask.get_width()-2)
	var y := mini(int(texel.y),mask.get_height()-2)
	var pixel := mask.get_pixel(x,y).lerp(mask.get_pixel(x+1,y),texel.x-x).lerp(
		mask.get_pixel(x,y+1).lerp(mask.get_pixel(x+1,y+1),texel.x-x),texel.y-y)
	if pixel.a > 0.75: return "WATER"
	if pixel.a < 0.25: return "ROAD"
	if pixel.b > 0.5: return "BUNKER"
	if pixel.g > 0.5: return "GREEN"
	if native_sand: return "FAIRWAY" if pixel.r > 0.5 else "NATIVE SAND"
	if pixel.r > 0.75: return "FAIRWAY"
	if pixel.r > 0.25: return "FIRST CUT"
	return "SECOND CUT"
