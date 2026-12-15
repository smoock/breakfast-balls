extends Control
## Draw straight from the UV atlas so desktop and phone share one portrait crop.

const Data = preload("res://game/data.gd")
const SIDES = 56
const BRASS := Color("cbb37a")
const RIM := Color("759080")

var identity: int

func _init(golfer: int) -> void:
	identity = golfer
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	draw_on(self, size * .5, minf(size.x, size.y) * .5 - 1, identity, true)

static func draw_on(canvas: CanvasItem, at: Vector2, radius: float, golfer: int, selected: bool) -> void:
	var region := Data.portrait(golfer).region
	var image_size := Data.ROSTER_ART.get_size()
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SIDES:
		var p := Vector2.from_angle(i * TAU / SIDES)
		vertices.append(at + radius * p)
		uv.append((region.get_center() + p * region.size * .5) / image_size)
	canvas.draw_polygon(vertices, PackedColorArray([Color.WHITE]), uv, Data.ROSTER_ART)
	canvas.draw_arc(at, radius, 0, TAU, SIDES+1, BRASS if selected else RIM, 1.35, true)
