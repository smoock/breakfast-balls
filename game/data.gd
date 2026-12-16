extends RefCounted

# A seat keeps its color even if friends picked the same golfer.
const SEAT_COLORS=[Color("ffc76b"),Color("84cbff"),Color("ff9c91"),Color("c7b2ff")]

# Shared carry scale, flight time, landing retention and animation amplitude.
const SHOT_STYLES = [
	{"name":"Full", "range":1.0, "hang":0.0, "landing":0.18, "swing":1.0},
	{"name":"Pitch", "range":0.60, "hang":3.1, "landing":0.14, "swing":0.65},
	{"name":"Chip", "range":0.24, "hang":1.55, "landing":0.26, "swing":0.32}
]
# Shared with the online lobby and server. Godot decodes JSON numbers as floats.
# Keep score arithmetic and hole IDs integral, including after online reconnects.
static func _load_courses() -> Array:
	var courses: Array = JSON.parse_string(FileAccess.get_file_as_string("res://game/courses.json"))
	for course in courses:
		for hole in course.holes:
			for field in range(1, 5):
				hole[field] = int(hole[field])
		for route in [course.trio, course.challenge]:
			for i in route.size():
				route[i] = int(route[i])
	return courses

static var COURSES := _load_courses()
# The first course keeps its historical identifier for saved and online rounds.
static var HOLES: Array = COURSES[0].holes
static var HOLE_HANDICAPS: Array = HOLES.map(func(h): return h[4])

static func holes(course_index: int = 0) -> Array:
	return COURSES[course_index].holes

static func hole_yards(index: int, tees: int = 0, course_index: int = 0) -> int:
	return holes(course_index)[index][3 if tees == 1 else 2]

static func map_preview(course_index: int) -> Texture2D:
	var path := "res://game/courses/%s.png" % COURSES[course_index].id
	return load(path) if ResourceLoader.exists(path) else null

# Carry yards. Trackman 2023 tour averages (published May 2024) for woods/irons/PW.
# 4H and specialty wedges are explicit gameplay estimates, not measured tour means.
const CLUBS = [
	["Driver", "DR", 282.0, 13.0, false], ["3 Wood", "3W", 249.0, 16.0, false],
	["5 Wood", "5W", 236.0, 19.0, false], ["4 Hybrid", "4H", 231.0, 22.0, true],
	["5 Iron", "5i", 199.0, 25.0, false], ["6 Iron", "6i", 188.0, 28.0, false],
	["7 Iron", "7i", 176.0, 32.0, false], ["8 Iron", "8i", 164.0, 36.0, false],
	["9 Iron", "9i", 152.0, 40.0, false], ["Pitching Wedge", "PW", 142.0, 43.0, false],
	["Gap Wedge", "GW", 120.0, 47.0, true], ["Sand Wedge", "SW", 105.0, 51.0, true],
	["Lob Wedge", "LW", 85.0, 57.0, true], ["Putter", "PT", 35.0, 0.0, true]
]
const BENGAL := 8 # Secret golfer, after the eight starting picks.
const GOLFERS = [
	["Ernie Eggs", "Fairway DJ", "#e6b95c"],
	["Thotty Scheffler", "Certified pin seeker", "#e8998d"],
	["Rory Whacklroy", "Grip it. Rip it. Brunch.", "#9bbddb"],
	["Ballin Morikowa", "Fresh irons, fresh fit", "#b5c98b"],
	["Jon Rahmlette", "Scrambling specialist", "#c7a2d5"],
	["Bready Couples", "Smooth like butter", "#e3c9a0"],
	["Justin Thyme", "Never late to the tee", "#87c6b7"],
	["Bubba Waffles", "Extra syrup. Extra draw.", "#e1a376"],
	["Bengal Benedict", "Stripes it on Sundays", "#ce2332"]
]
# One shared source for native gameplay, the clubhouse and the online selector.
# The same eight cells drive the menu, mobile portrait, HUD and 3D skin.
const BENGAL_ART := preload("res://game/assets/portraits/bengal.png")
const ROSTER_ART := preload("res://game/assets/portraits/tour-roster.png")
static var _portraits := {}

static func portrait(identity: int) -> AtlasTexture:
	if _portraits.has(identity):
		return _portraits[identity]
	var tile := AtlasTexture.new()
	if identity == BENGAL:
		tile.atlas = BENGAL_ART
		tile.region = Rect2(Vector2.ZERO, BENGAL_ART.get_size())
	else:
		tile.atlas = ROSTER_ART
		var size := ROSTER_ART.get_size() / Vector2(4, 2)
		var cell := Vector2(identity % 4, identity >> 2)
		tile.region = Rect2(cell * size, size).grow(-3)
	tile.filter_clip = true
	_portraits[identity] = tile
	return tile

# The eight starters each have 30 points. The secret golfer has all five ratings maxed.
static var GOLFER_PROFILES: Array = JSON.parse_string(FileAccess.get_file_as_string("res://game/golfer_profiles.json"))
const STAT_NAMES = ["Power", "Accuracy", "Touch", "Putting", "Composure"]
const STAT_HINTS = ["Full-shot carry", "Full-swing forgiveness", "Chip & pitch forgiveness", "Putt forgiveness", "Steadier pressure timing"]
enum GolferStat { POWER, ACCURACY, TOUCH, PUTTING, COMPOSURE }

static func golfer_rating(golfer: int, stat: int) -> int:
	return int(GOLFER_PROFILES[clampi(golfer,0,GOLFERS.size()-1)].ratings[stat])

static func golfer_carry(golfer: int, club: int, style: int=0) -> float:
	# One power rating; woods gain more than irons, wedges less. Touch shots and
	# putter power scales stay familiar so distance control does not move around.
	var step: float=0.025 if club<=3 else 0.0125 if club<=8 else 0.00625
	var factor: float=1.0+(golfer_rating(golfer,GolferStat.POWER)-6)*step if style==0 and club!=13 else 1.0
	return CLUBS[club][2]*SHOT_STYLES[style].range*factor

static func face_error_scale(golfer: int, club: int, style: int=0) -> float:
	var stat: int=GolferStat.PUTTING if club==13 else GolferStat.TOUCH if style>0 else GolferStat.ACCURACY
	return 1.0-(golfer_rating(golfer,stat)-6)*0.08

static func pressure_speed(golfer: int) -> float:
	return 1.0+(10-golfer_rating(golfer,GolferStat.COMPOSURE))*0.025

static func score_name(strokes: int, par: int) -> String:
	if strokes == 1: return "HOLE IN ONE!"
	match strokes - par:
		-3: return "ALBATROSS!"
		-2: return "EAGLE!"
		-1: return "BIRDIE!"
		0: return "PAR. ORDER UP."
		1: return "BOGEY"
		2: return "DOUBLE BOGEY"
	return "+%d · NEXT HOLE, FRESH START" % (strokes - par)

static func skin_winner(scores: Array) -> int:
	var best: int = 1000
	var winner: int = -1
	for i in range(scores.size()):
		if scores[i] < best:
			best = scores[i]
			winner = i
		elif scores[i] == best:
			winner = -1
	return winner
