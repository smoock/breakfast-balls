extends RefCounted
# Profiles use nine stations, from the back tee to the green.
static func profile(values: Array, t: float) -> float:
	var at := clampf(t, 0, 1) * 8.0
	var i := mini(7, int(at))
	return cubic_interpolate(values[i], values[i+1], values[maxi(0,i-1)], values[mini(8,i+2)], at-i)

# Find the longitudinal projection whose curved route measures the scorecard
# distance. This keeps long doglegs from adding twenty unlisted yards.
static func projected_length(route: Array, metres: float) -> float:
	var low := metres * 0.75
	var high := metres
	for iteration in 18:
		var span := (low+high) * 0.5
		var length := 0.0
		var x := 0.0
		for i in range(1,129):
			var next := profile(route, i/128.0)
			length += Vector2(next-x, span/128.0).length()
			x = next
		if length < metres: low = span
		else: high = span
	return (low+high) * 0.5
