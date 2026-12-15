extends Control
## Draw straight from the UV atlas so desktop and phone share one portrait crop.

const Data = preload("res://game/data.gd")
const SIDES = 56
var rim: Color

var identity: int

func _init(golfer: int, border: Color) -> void:
	rim = border
	identity = golfer
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	draw_on(self, size * .5, minf(size.x, size.y) * .5 - 1, identity, rim)

static func draw_on(canvas: CanvasItem, at: Vector2, radius: float, golfer: int, border: Color) -> void:
	var tile := Data.portrait(golfer)
	var region := tile.region
	var image_size := tile.atlas.get_size()
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SIDES:
		var p := Vector2.from_angle(i * TAU / SIDES)
		vertices.append(at + (radius - 1) * p)
		uv.append((region.get_center() + p * region.size * .5) / image_size)
	canvas.draw_polygon(vertices, PackedColorArray([Color.WHITE]), uv, tile.atlas)
	canvas.draw_arc(at, radius - 1, 0, TAU, SIDES+1, border, 2.0, true)
