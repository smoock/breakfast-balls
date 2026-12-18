extends RefCounted
## Scan-convert a hole once. Flat spans are filled in native code. Only a narrow
## strip at each mowing line needs distances to the actual curved boundary.
## R = rough / first cut / fairway, G = green, B = sand, A = road / land / water.
## The surface below a bunker or green survives right up to its edge.
const CUT := 1
const FAIR := 2
const GREEN := 4
const SAND := 8
const ROAD := 16
const WATER := 32
const EDGE_RADIUS := Vector3(0.35,1.25,0.625) # metres per side, R and A / G / B
const CHORD_ERROR := 0.04 # texel, or 1 cm at four texels per metre

var _width: int
var _height: int
var _rows: Array[Array] = []
var _paths := {}
var _pixels := PackedByteArray()

func rasterize(plan: Dictionary, size: Vector2i, origin: Vector2, scale: int, native_sand: bool) -> Image:
	_width = size.x
	_height = size.y
	_rows.clear()
	_rows.resize(_height)
	# Maximum corner movement in metres, smaller than the simplification used
	# by the survey importer. Preserve engineered roads and shorelines verbatim.
	if not native_sand: _collect(plan,"cut",CUT,origin,scale,0.45)
	_collect(plan,"fairway",FAIR,origin,scale,0.35)
	_collect(plan,"green",GREEN,origin,scale,0.12)
	_collect(plan,"bunker",SAND,origin,scale,0.14)
	_collect(plan,"road",ROAD,origin,scale,0.0)
	_collect(plan,"water",WATER,origin,scale,0.0)
	var mask := _fill()
	_pixels = mask.get_data()
	# Distances saturate beyond the filter footprint. The green channel spans
	# a wider band to describe the whole collar, including its outer edge.
	if not native_sand: _edge(CUT,0,0,128,EDGE_RADIUS.x*scale)
	_edge(FAIR,0,0 if native_sand else 128,255,EDGE_RADIUS.x*scale)
	_edge(GREEN,1,0,255,EDGE_RADIUS.y*scale)
	_edge(SAND,2,0,255,EDGE_RADIUS.z*scale)
	_edge(ROAD,3,0,128,EDGE_RADIUS.x*scale)
	_edge(WATER,3,128,255,EDGE_RADIUS.x*scale)
	mask.set_data(_width,_height,false,Image.FORMAT_RGBA8,_pixels)
	return mask

func _collect(plan: Dictionary, key: String, bit: int, origin: Vector2, scale: int, limit: float) -> void:
	var paths: Array[PackedVector2Array] = []
	for ring: Array in plan.get(key,[]) + plan.get(key+"_holes",[]):
		var points := PackedVector2Array()
		for i in range(0,ring.size(),2):
			# The GPU interpolates between texel centres.
			var p := Vector2(ring[i],ring[i+1])*0.1
			points.append((p-origin)*Vector2(scale,-scale)-Vector2(0.5,0.5))
		if limit > 0.0: points = _round_corners(points,limit*scale)
		paths.append(points)
		var a := points[-1]
		for b in points:
			var lo := maxi(0,ceili(minf(a.y,b.y)))
			var hi := mini(_height,ceili(maxf(a.y,b.y)))
			if hi > lo:
				var slope := (b.x-a.x)/(b.y-a.y)
				for y in range(lo,hi):
					var x := clampi(ceili(a.x+(y-a.y)*slope),0,_width)
					_rows[y].append((x << 6) | bit)
			a = b
	_paths[bit] = paths

func _round_corners(points: PackedVector2Array, limit: float) -> PackedVector2Array:
	# A quadratic arc tangent to both incident sides. Trimming less than half
	# of each side keeps adjacent arcs ordered, even on a tiny pot bunker.
	var curve := PackedVector2Array()
	for i in points.size():
		var b := points[i]
		var u := points[i-1]-b
		var v := points[(i+1)%points.size()]-b
		var trim := 0.49*minf(u.length(),v.length())
		u = u.normalized()
		v = v.normalized()
		var bend := (u+v).length()*0.25
		if trim*bend < CHORD_ERROR:
			curve.append(b)
			continue
		trim = minf(trim,limit/bend)
		var steps := ceili(sqrt(trim*bend/CHORD_ERROR))
		for j in steps+1:
			var t := float(j)/steps
			curve.append(b+trim*(u*(1.0-t)*(1.0-t)+v*t*t))
	return curve

func _fill() -> Image:
	var colors: Array[Color] = []
	for bits in 64:
		var grass := 255 if bits & FAIR else (128 if bits & CUT else 0)
		var land := 255 if bits & WATER else (0 if bits & ROAD else 128)
		colors.append(Color8(grass,255 if bits & GREEN else 0,255 if bits & SAND else 0,land))
	var mask := Image.create_empty(_width,_height,false,Image.FORMAT_RGBA8)
	mask.fill(colors[0])
	for y in _height:
		var row := _rows[y]
		if row.is_empty(): continue
		row.sort()
		var bits := 0
		var start := 0
		# Even-odd per layer retains islands, interior rings and overlapping cuts.
		for event: int in row:
			var x := event >> 6
			if bits and x > start:
				mask.fill_rect(Rect2i(start,y,x-start,1),colors[bits])
			bits ^= event & 63
			start = x
	return mask

func _edge(bit: int, channel: int, low: int, high: int, radius: float) -> void:
	# Walk each segment along its major axis. The sign comes from the span
	# fill, so winding doesn't matter and the nearest edge wins at joins.
	var mid := (low+high+1) >> 1
	var units := (high-low)*0.5/radius
	var pixels := _pixels
	for path: PackedVector2Array in _paths[bit]:
		var a := path[-1]
		for b in path:
			var swap := absf(b.y-a.y)>absf(b.x-a.x)
			var p := Vector2(a.y,a.x) if swap else a
			var q := Vector2(b.y,b.x) if swap else b
			a = b
			var direction := q-p
			if absf(direction.x)<0.0001: continue
			var step := _width if swap else 1
			var stride := 1 if swap else _width
			var inv_length_sq := 1.0/direction.length_squared()
			var slope := direction.y/direction.x
			var span := radius*sqrt(1.0+slope*slope)
			# Include the full disk at the start vertex only. The next segment
			# covers the end vertex, saving work on tightly rounded bunkers.
			var reach := radius*absf(direction.y)/direction.length()
			var start := maxi(0,ceili(minf(p.x-radius,q.x-reach)))
			var end := mini(_height if swap else _width,floori(maxf(p.x+radius,q.x+reach))+1)
			for x in range(start,end):
				var y0 := p.y+(x-p.x)*slope
				var bottom := mini(_width if swap else _height,floori(y0+span)+1)
				var top := maxi(0,ceili(y0-span))
				for y in range(top,bottom):
					var idx := (x*step+y*stride)*4+channel
					var old := pixels[idx]
					if old < low or old > high: continue
					var offset := Vector2(x,y)-p
					var t := clampf(offset.dot(direction)*inv_length_sq,0,1)
					var value := int((offset-t*direction).length()*units)
					pixels[idx] = mini(old,mid+value) if old >= mid else maxi(old,mid-1-value)
