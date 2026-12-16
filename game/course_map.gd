extends RefCounted
## A single hole from a surveyed course. One mask supplies the ball, turf and
## yardage book. Only the current hole needs a texture or unpacked elevation grid.
const Layouts = preload("res://game/layouts.gd")
const ORIGIN := Vector2(-175,65)
const STEP := 2.5
const COLS := 141
const SCALE := 4 # quarter-metre classification, bilinear edges on screen
const CUT := Color(0.4,0,0,0)
const FAIR := Color(1,0,0,0)
const GREEN := Color(0,1,0,0)
const SAND := Color(0,0,1,0)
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
	mask = Image.create_empty(350*SCALE,ceili((length_m+160)*SCALE),false,Image.FORMAT_RGBA8)
	extent = Vector2(mask.get_size()) / SCALE
	green_bounds = Rect2(center,Vector2.ZERO)
	if not native_sand: _paint("cut",center,CUT)
	_paint("fairway",center,FAIR)
	_paint("green",center,GREEN)
	_paint("bunker",center,SAND)
	_paint("road",center,Color(0,1,1,0))
	_paint("water",center,WATER)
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
	var u := clampi(floori((p.x-ORIGIN.x)*SCALE),0,mask.get_width()-1)
	var v := clampi(floori((ORIGIN.y-p.y)*SCALE),0,mask.get_height()-1)
	var pixel := mask.get_pixel(u,v)
	if pixel.a > 0.5: return "WATER"
	if pixel.b > 0.5 and pixel.g > 0.5: return "ROAD"
	if pixel.b > 0.5: return "BUNKER"
	if pixel.g > 0.5: return "GREEN"
	if pixel.r > 0.5: return "FAIRWAY"
	if pixel.r > 0.0: return "FIRST CUT"
	return "NATIVE SAND" if native_sand else "SECOND CUT"

func _paint(key: String, center: Vector2, color: Color) -> void:
	# Even-odd scan conversion handles interior rings (e.g. an island with
	# its own apron, bunker and putting green). Fill spans in native code.
	var rings: Array = plan.get(key,[]) + plan.get(key+"_holes",[])
	if rings.is_empty(): return
	var scans := {}
	for ring in rings:
		var a := (center + Vector2(ring[-2],ring[-1])*0.1 - ORIGIN)*Vector2(SCALE,-SCALE)
		for i in range(0,ring.size(),2):
			var point := center + Vector2(ring[i],ring[i+1])*0.1
			if key == "green": green_bounds = green_bounds.expand(point)
			var b := (point-ORIGIN)*Vector2(SCALE,-SCALE)
			var lo := maxi(0,ceili(minf(a.y,b.y)-0.5))
			var hi := mini(mask.get_height(),ceili(maxf(a.y,b.y)-0.5))
			if hi > lo:
				var slope := (b.x-a.x)/(b.y-a.y)
				for y in range(lo,hi):
					if not scans.has(y): scans[y] = []
					scans[y].append(clampi(ceili(a.x+(y+0.5-a.y)*slope-0.5),0,mask.get_width()))
			a = b
	for y: int in scans:
		var ends: Array = scans[y]
		ends.sort()
		for j in range(0,ends.size()-1,2):
			if ends[j+1] > ends[j]:
				mask.fill_rect(Rect2i(ends[j],y,ends[j+1]-ends[j],1),color)
