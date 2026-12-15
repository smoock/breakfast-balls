extends RefCounted
# Tee looking toward -Z, right is +X. Angles are degrees in the XZ plan.
# The previous Today's Golfer diagram interpretations provide the starting
# corridors and bunker groups. Grades, tiers and pin offsets are estimates.
# x, w and h are centerline, half width and height at eighths of the route.
# g = green radii, angle, bow, taper. cup/grade are offset and slope in XZ.
# tiers = uphill direction, location, half transition width, rise (metres).
# s/water = green-relative ellipse centers and radii. f = fraction of route,
# offset from fairway center and radii. Mounds use center, radii and height.
const HOLES = [
	{ # 1 Tea Olive. Shallow hollow, then a climb past the right driving trap.
		"x":[0,0,0,0,1,4,12,23,34], "w":[11,16,20,22,22,19,19,16,13],
		"h":[0,-1,-1,1,3.6,6.2,8.6,9.5,11], "bank":-0.016,
		"g":[14,13,-18,0.11,-0.12], "cup":[0,0], "grade":[0.016,-0.021],
		"tiers":[[145,4,5,0.43]], "s":[[-16,1,5.5,10]], "f":[[0.652,20,7.8,14]],
		"mounds":[[14,-9,8,8,1.4],[13,10,8,9,0.9]]
	},
	{ # 2 Pink Dogwood. Drive over the brow, then down the sweeping left turn.
		"x":[0,0,0,-2,-13,-36,-62,-86,-108], "w":[12,17,20,20,21,24,27,24,17],
		"h":[0,1.8,2.6,1.4,-2,-8.5,-14,-17,-18], "bank":0.036,
		"g":[22,12,-12,0.35,-0.10], "cup":[10,0], "grade":[-0.008,-0.022],
		"tiers":[[15,-5,6,0.56],[156,-6,6,0.47]],
		"s":[[-18,10,7,7],[13,10,8.5,8.4]], "f":[[0.49,21,6.2,13.5]]
	},
	{ # 3 Flowering Peach. Four traps on the left, a raised shallow shelf.
		"x":[0,0,0,0,-2,-7,-11,-13,-15], "w":[11,17,21,23,24,23,18,14,12],
		"h":[0,-1,-2,-3,-3,-2,-1,1,4], "bank":0.012,
		"g":[15,8,-12,0.18,-0.18], "cup":[-6,0], "grade":[0.022,-0.032],
		"tiers":[[0,0,5,0.42]], "s":[[-14,6,5.8,6.8]],
		"f":[[0.565,-18,5,7],[0.608,-23,5,6],[0.656,-17,4.6,6],[0.614,-10,4.4,5]]
	},
	{ # 4 Flowering Crab Apple. Long downhill carry between two front traps.
		"x":[0,0,0,0,0,0,0,0,0], "w":[10,12,14,15,16,17,19,17,14],
		"h":[0,-1,-3,-5.5,-7,-8,-8,-7.5,-6.5], "bank":-0.012,
		"g":[16,13,21,-0.2,-0.12], "cup":[5,-3], "grade":[-0.019,-0.024],
		"tiers":[[-59,2,5,0.59]], "s":[[-12,11,6.8,8.5],[13,6.5,6.2,8.8]], "f":[]
	},
	{ # 5 Magnolia. Two deep driving bunkers protect the inside of the uphill turn.
		"x":[0,0,0,0,-3,-13,-28,-40,-48], "w":[10,15,19,19,20,20,20,17,14],
		"h":[0,-0.7,0.8,3.5,6.8,10.2,13.5,15.5,17], "bank":0.026,
		"g":[13,16,-8,0.1,0.14], "cup":[2,-3], "grade":[0.009,-0.022],
		"tiers":[[-80,-3,4,0.58],[23,5,5,0.38]], "s":[[4,-18,7.5,5.2]],
		"f":[[0.591,-17,7.3,11.9],[0.646,-21,6.4,10.9]], "depth":1.55
	},
	{ # 6 Juniper. Raised tee. Small high back-right shelf beyond the big trap.
		"x":[0,0,0,0,0,0,0,0,0], "w":[10,12,15,18,20,23,24,21,17],
		"h":[0,-2,-5.6,-9,-11,-12,-12,-11.5,-10.5], "bank":0.024,
		"g":[19.5,14,-17,0.19,-0.08], "cup":[7,-4], "grade":[0.014,-0.012],
		"tiers":[[-36,3.4,5.2,0.87],[-90,-7,4,0.29]], "s":[[-10,12.6,11.4,7.2]], "f":[]
	},
	{ # 7 Pampas. Narrow avenue and a raised target with five bunkers.
		"x":[0,0,0,1,2,4,5,4,2], "w":[10,13,15,14.5,14,14,15,14,12],
		"h":[0,-1,-2.6,-3,-2.5,-0.5,2.2,5.7,9], "bank":-0.01,
		"g":[14,10,-9,-0.15,0.05], "cup":[4,2], "grade":[-0.011,-0.03],
		"tiers":[[-92,0,4.5,0.48]],
		"s":[[-13,8,5.7,6],[0,13,6.6,5],[13,7,5.2,6.2],[-9,-11,6,4.6],[7,-12,6.4,4.7]], "f":[]
	},
	{ # 8 Yellow Jasmine. Blind crest, then a green surrounded by grass mounds.
		"x":[0,0,0,1,2,-4,-20,-38,-45], "w":[11,16,19,23,22,19,20,17,14],
		"h":[0,3,9,14,16.5,16,18,22,25], "bank":0.018,
		"g":[13,20,-13,0.12,0.19], "cup":[-1,-6], "grade":[-0.009,-0.014],
		"tiers":[[-68,2,5,0.62]], "s":[], "f":[[0.5,21,8,15]],
		"mounds":[[-16,9,8,10,2.9],[-16,-5,8.5,11,2.2],[-11,-20,10,9,1.9],[5,-24,12,8,2.2],[14,-10,9,11,2.5],[16,5,8,9,2.1],[13,17,8,9,1.7]]
	},
	{ # 9 Carolina Cherry. Drive down into a valley, then climb a false front.
		"x":[0,0,0,0,-1,-6,-16,-29,-39], "w":[11,17,21,24,26,26,22,19,13],
		"h":[0,-3,-8,-14,-19,-21,-17,-10,-3], "bank":0.034,
		"g":[14.5,15,19,0.12,0.11], "cup":[-1,-1], "grade":[0.018,-0.024],
		"tiers":[[-90,-7,4.6,0.73],[-90,4,4.2,0.62],[-90,-15,4,1.18]],
		"s":[[-15,6,6.4,7.6],[-15,-7,5.5,6]], "f":[]
	},
	{ # 10 Camellia. More than thirty metres down, with the long central sand.
		"x":[0,-1,-4,-12,-28,-49,-70,-86,-100], "w":[11,18,23,25,26,24,21,18,14],
		"h":[0,-3,-9,-16,-23,-29,-33,-34,-32], "bank":0.054,
		"g":[14,16,-24,-0.14,0.11], "cup":[-4,2], "grade":[0.031,-0.015],
		"tiers":[[-12,3,6,0.45]], "s":[[15,2,5.5,10.8]], "f":[[0.829,-2,8.6,27]]
	},
	{ # 11 White Dogwood. Water tight on the left, room for a bail-out right.
		"x":[0,0,0,0,2,9,17,25,34], "w":[10,14,17,18,21,23,26,27,21],
		"h":[0,1,0,-3,-8,-13,-17,-20,-21], "bank":0.025,
		"g":[14,14,12,0.13,-0.16], "cup":[-4,1], "grade":[0.029,-0.012],
		"tiers":[[38,5,5,0.39]], "s":[[16,-7,6.4,7.8]], "f":[],
		"water":[[-37,4,23,30],[-31,19,19,17]], "levels":[-1.55,-1.55],
		"mounds":[[22,10,9,10,0.98],[27,-4,9,10,0.87]]
	},
	{ # 12 Golden Bell. The right end is farther across Rae's Creek.
		"x":[0,0,0,0,0,0,0,0,0], "w":[10,13,16,18,20,22,21,18,14],
		"h":[0,-0.6,-2,-3.9,-5.1,-6.3,-6.6,-6,-4.8], "bank":0.01,
		"g":[22.5,7.8,-15,0.11,0.02], "cup":[6,-1], "grade":[0.006,-0.026],
		"tiers":[[8,0,5,0.28]], "s":[[-6,9.6,9,5],[ -15,-8.4,6,4.9],[10,-12.5,7.2,4.6]], "f":[],
		"creek":[[-88,17],[-62,21],[-43,24],[-29,26],[-15,26],[0,23],[14,20],[32,17],[55,16],[82,18]],
		"radius":6.1, "bridges":[[-29,26,1,10.8]],
		"mounds":[[-24,-19,22,18,3.4],[10,-27,29,21,4.0],[34,-16,19,22,2.7]]
	},
	{ # 13 Azalea. The tributary wraps the inside elbow, then crosses the apron.
		"x":[0,0,-2,-8,-22,-51,-81,-101,-112], "w":[12,16,19,21,23,25,26,21,17],
		"h":[0,-0.8,-2.2,-4.5,-6.1,-7.1,-7.6,-7.1,-5.9], "bank":0.067,
		"g":[18.5,12.5,-17,0.23,-0.1], "cup":[5,-2], "grade":[0.018,-0.023],
		"tiers":[[-34,3,5.6,0.59]],
		"s":[[-18,-9,5,6],[-8,-15,5.6,5.2],[6,-16,6.5,5.8],[18,-10,5,6]], "f":[],
		"inside_stream":true, "radius":3.65, "bridges":[[-24,25,4.8,8]],
		"creek":[[-36,48],[-32,35],[-24,25],[-11,21],[1,20],[13,18.6],[25,16],[42,10],[64,8]],
		"mounds":[[-29,-12,12,16,2.4],[0,-28,40,16,3.6],[27,-20,15,12,2.8]]
	},
	{ # 14 Chinese Fir. Bunkerless, with strong breaking shoulders and a central shelf.
		"x":[0,0,0,-1,-3,-7,-13,-18,-20], "w":[11,17,21,24,25,25,24,20,17],
		"h":[0,-1,-0.6,0,2,4,6.2,7,8], "bank":-0.028,
		"g":[15.5,18.5,-11,-0.1,0.16], "cup":[0,0], "grade":[0.026,0.018],
		"tiers":[[15,7,4.8,0.72],[203,8,5.2,-0.6],[-90,7,4,0.57]], "s":[], "f":[]
	},
	{ # 15 Firethorn. Over the ridge, down to the pond. More water beyond.
		"x":[0,0,0,1,2,4,5,6,5], "w":[12,17,21,23,22,24,27,24,17],
		"h":[0,1,3.6,5,4,0,-6,-11,-11.5], "bank":0.015,
		"g":[21,10.5,-7,0.18,0.05], "cup":[-6,1], "grade":[0.011,-0.025],
		"tiers":[[12,1,5.7,0.42]], "s":[[21,1,6.5,10.5]], "f":[],
		"water":[[-7,31,40,18],[23,25,19,9],[-20,-49,41,18]],
		"levels":[-1.75,-1.75,-2.1], "bridges":[[37,25,0,10.5]]
	},
	{ # 16 Redbud. The tee shot must carry water. A spine feeds the left basin.
		"x":[0,0,0,0,0,0,0,0,0], "w":[12,13,15,17,19,20,22,19,13],
		"h":[0,-0.9,-2.3,-3.6,-4,-4,-4,-3.3,-2], "bank":0.008,
		"g":[12.5,21,-23,-0.08,-0.08], "cup":[-5,-8], "grade":[0.024,-0.006],
		"tiers":[[-19,2.8,6.8,1.12],[66,7.5,6.3,0.38]],
		"s":[[14,0,6,12],[9,21,5,4.2],[-12,-22,6.4,5.5]], "f":[],
		"water":[[-21,71,39,57],[-38,28,26,43],[-25,104,34,27]],
		"levels":[-1.8,-1.8,-1.8]
	},
	{ # 17 Nandina. Climb into a crowned green with sand either side of the entry.
		"x":[0,0,-1,-1,0,1,1,0,0], "w":[11,17,19,20,19,18,17,16,14],
		"h":[0,1,2,2.9,3.1,3.7,6.2,9.3,12.4], "bank":-0.017,
		"g":[16.5,12,6,0.2,-0.12], "cup":[6,-2], "grade":[-0.008,-0.015],
		"tiers":[[0,-7,5,0.49],[180,-7,5,0.43],[-95,1,4,0.44]],
		"s":[[-14,10,7,6.7],[13,10,6.6,6.4]], "f":[]
	},
	{ # 18 Holly. Straight out of a pine chute, turn right and climb to two tiers.
		"x":[0,0,0,0,3,14,34,54,73], "w":[9,13,15,17,18,19,18,17,14],
		"h":[0,-1.4,-2,-1,2.8,7.6,12,17,21], "bank":0.019,
		"g":[13.8,15,18,0.08,-0.09], "cup":[-3,4], "grade":[-0.01,-0.025],
		"tiers":[[-86,0,5.2,0.84]], "s":[[-14,8,5.7,9],[12,-12,6.4,5.8]],
		"f":[[0.61,-19,7,10.7],[0.666,-22,7,10.6]]
	}
]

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
