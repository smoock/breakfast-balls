extends RefCounted

# The order is the season route. IDs are permanent save keys. Hole indices are
# zero based, as in Data.COURSES. Offsets are yards east and south of the flag.
# Lower wins. Store whole strokes or tenths of a yard (carry) or foot (pin)
# so the same number drives the award, the best and the displayed result.
const STOPS := [
	{
		"id":"first_pour", "title":"First Pour", "kind":"carry",
		"brief":"Carry 100 yd", "objective":"Carry 100 yd. Only the first landing counts.",
		"tip":"Take a little off a full sand wedge. Ignore the roll.",
		"course":0, "holes":[13], "wind":Vector2.ZERO, "offset":Vector2(0,100),
		"club":11, "style":0, "target":100, "goals":[150,60,20],
	},
	{
		"id":"sea_breeze", "title":"Sea Breeze", "kind":"pin",
		"brief":"Beat the crosswind", "objective":"Finish close to the pin on this windy downhill par 3.",
		"tip":"Aim into the wind. The drop to the green adds carry.",
		"course":2, "holes":[6], "wind":Vector2(10,0),
		"club":11, "style":0, "goals":[450,210,90],
	},
	{
		"id":"running_start", "title":"Running Start", "kind":"pin",
		"brief":"Roll close to the cup", "objective":"Land short and let the ball run up to the cup.",
		"tip":"The marker shows first bounce. Leave about 9 yd for the 9 iron to run.",
		"course":1, "holes":[17], "wind":Vector2.ZERO, "offset":Vector2(-16,120),
		"club":8, "style":0, "goals":[360,180,75],
	},
	{
		"id":"side_order", "title":"Side Order", "kind":"pin",
		"brief":"Chip from the rough", "objective":"Chip out of the rough and finish close to the pin.",
		"tip":"The rough cuts your carry. Let the ball roll the last few yards.",
		"course":3, "holes":[0], "wind":Vector2.ZERO, "offset":Vector2(20,0),
		"club":9, "style":2, "goals":[180,90,30],
	},
	{
		"id":"creek_crossing", "title":"Creek Crossing", "kind":"pin",
		"brief":"Pitch over the creek", "objective":"Clear the creek with a pitch and stop near the flag.",
		"tip":"Carry the bank first. A little backspin helps the ball stop on the green.",
		"course":4, "holes":[3], "wind":Vector2(-4,0), "offset":Vector2(-6,55),
		"club":10, "style":1, "goals":[240,120,50],
	},
	{
		"id":"sand_save", "title":"Sand Save", "kind":"pin",
		"brief":"Escape the bunker", "objective":"Lift the ball out of the sand and leave a short putt.",
		"tip":"Use the loft of a pitch. Wait for the face to square up in the sand.",
		"course":5, "holes":[8], "wind":Vector2.ZERO, "offset":Vector2(0,22),
		"club":11, "style":1, "goals":[150,75,30],
	},
	{
		"id":"read_the_break", "title":"Read the Break", "kind":"pin",
		"brief":"Read a 15 ft putt", "objective":"Get this 15 ft putt close. Sink it for gold.",
		"tip":"Set the pace first. Watch the line bend, then aim uphill.",
		"course":5, "holes":[17], "wind":Vector2.ZERO, "offset":Vector2(5,0),
		"club":13, "style":0, "goals":[50,20,0],
	},
	{
		"id":"double_green", "title":"Double Green", "kind":"strokes",
		"brief":"Finish in 3 or fewer", "objective":"Hole out from 54 ft on a double green. Every stroke counts.",
		"tip":"A safe lag leaves a tap-in. To hole it in one, read the rightward break.",
		"course":1, "holes":[7], "wind":Vector2.ZERO, "offset":Vector2(-18,0),
		"club":13, "style":0, "goals":[3,2,1],
		"advice":["Aim left of the cup and let the slope bring the ball back."],
	},
	{
		"id":"up_and_down", "title":"Up and Down", "kind":"strokes",
		"brief":"Finish in 4 or fewer", "objective":"Hole out from the fairway. Set up a one-putt finish for gold.",
		"tip":"Choose a low chip with room to run or fly a pitch almost to the cup.",
		"course":0, "holes":[13], "wind":Vector2(3,0), "offset":Vector2(0,32),
		"club":9, "style":2, "goals":[4,3,2],
		"advice":["Land the chip about 9 yd short and let it run."],
	},
	{
		"id":"links_pair", "title":"Links Pair", "kind":"strokes",
		"brief":"2 holes · 10 or fewer", "objective":"Play two windy par 3s at the Old Course. Both holes count.",
		"tip":"Keep the ball below the hole. The shared greens give you room to miss.",
		"course":1, "holes":[7,10], "wind":Vector2(-6,3), "goals":[10,8,6],
		"advice":["Aim right of the pin to allow for the crosswind.", "Let the iron bounce onto the green."],
	},
	{
		"id":"island_time", "title":"Island Time", "kind":"strokes",
		"brief":"2 holes · 12 or fewer", "objective":"Play the par 5 and the island green at Sawgrass.",
		"tip":"Lay up on 16 to leave a short wedge. On 17, a soft landing keeps you dry.",
		"course":4, "holes":[15,16], "wind":Vector2(3,2), "goals":[12,10,8],
		"advice":["Lay up before the water if the green is a stretch.", "Aim for the middle and leave room for roll."],
	},
	{
		"id":"sunday_special", "title":"Sunday Special", "kind":"strokes",
		"brief":"3 holes · 18 or fewer", "objective":"Finish the season at Amen Corner. Play holes 11, 12 and 13.",
		"tip":"Miss right on 11. Take the center of 12, then decide whether to go for 13 in two.",
		"course":0, "holes":[10,11,12], "wind":Vector2(-3,2), "goals":[18,15,12],
		"advice":["Stay right of the pond.", "Allow for the downhill carry.", "Lay up if you can't clear the creek."],
	},
]
const MEDALS := ["Bronze", "Silver", "Gold"]

static func origin(stop: Dictionary, course: Node) -> Vector3:
	if not stop.has("offset"):
		return course.tee
	var offset: Vector2 = stop.offset * 0.9144
	return course.ground_point(course.pin.x + offset.x, course.pin.z + offset.y, course.BALL_GROUND_CLEARANCE)

static func score(stop: Dictionary, game: Node, penalty: bool = false) -> int:
	if stop.kind == "strokes":
		return game.total_score(0)
	if penalty:
		return -1
	if stop.kind == "carry":
		return absi(roundi(game.shot_carry * 10.0) - stop.target * 10)
	return maxi(1, roundi(game.distance_to_pin() * 30.0)) if game.ball.visible else 0

static func medal(stop: Dictionary, value: int) -> int:
	if value < 0:
		return 0
	for level in [3, 2, 1]:
		if value <= stop.goals[level - 1]:
			return level
	return 0

static func format_score(stop: Dictionary, value: int) -> String:
	if value < 0:
		return "—"
	match stop.kind:
		"carry": return "%.1f yd off" % (value / 10.0)
		"pin": return "Holed" if value == 0 else "%.1f ft" % (value / 10.0)
		_: return "1 stroke" if value == 1 else "%d strokes" % value

static func next_goal(stop: Dictionary, value: int) -> String:
	var level := medal(stop, value)
	if level == 3:
		return "Gold secured"
	var goal: int = stop.goals[level]
	var award: String = MEDALS[level].to_lower()
	if value < 0:
		return "Aim for %s to earn bronze" % format_score(stop, goal)
	if stop.kind == "strokes":
		return "%d fewer %s for %s" % [value - goal, "stroke" if value - goal == 1 else "strokes", award]
	if goal == 0:
		return "Sink the putt for gold"
	var unit := "yd" if stop.kind == "carry" else "ft"
	return "%.1f %s closer for %s" % [(value - goal) / 10.0, unit, award]

static func feedback(stop: Dictionary, game: Node, value: int) -> String:
	if value < 0:
		return "Water penalty. Check the landing spot before you swing." if "WATER" in game.result_title else "Out of bounds. Keep the ball in play to score."
	if stop.kind == "carry":
		var adjustment := "Right on target."
		if value > stop.goals[1]:
			var stock: float = game.Data.golfer_carry(game.active_golfer(), stop.club, stop.style)
			adjustment = "Try the %s at %d%% power." % [game.Data.CLUBS[stop.club][0].to_lower(), roundi(100.0 * stop.target / stock)]
		elif value > 0:
			adjustment = "A touch more power." if game.shot_carry < stop.target else "Ease off a little."
		return "Carried %.1f yd. %s" % [game.shot_carry, adjustment]
	if stop.kind == "strokes":
		return _card_feedback(stop, game, value)
	if value == 0:
		return "In the cup!  ·  " + game.shot_measurements()
	# Measure along and across the original flag line, even if the player
	# deliberately aimed into the wind or allowed for a breaking putt.
	var pin: Vector3 = game.course.pin
	var line := Vector2(pin.x - game.shot_origin.x, pin.z - game.shot_origin.z).normalized()
	var miss := Vector2(game.ball_pos.x - pin.x, game.ball_pos.z - pin.z)
	var advice: String
	if absf(line.cross(miss)) > absf(line.dot(miss)):
		advice = "Right of the cup. Aim farther left." if line.cross(miss) > 0 else "Left of the cup. Aim farther right."
	else:
		advice = "Long. Take a little power off." if line.dot(miss) > 0 else "Short. Add a little power."
	return "%s\n%s" % [game.shot_measurements(), advice]

static func _card_feedback(stop: Dictionary, game: Node, value: int) -> String:
	if stop.holes.size() == 1:
		if value == 1: return "In one!  ·  " + game.shot_measurements()
		if value <= stop.goals[2]: return "Up and down in two. A clean finish."
		return stop.advice[0]
	var scores: Array = game.players[0].scores
	var hardest := 0
	var worst := -99
	var card := PackedStringArray()
	for i in scores.size():
		var hole: int = stop.holes[i]
		var relative: int = scores[i] - game.Data.holes(stop.course)[hole][1]
		card.append("#%d   %d" % [hole + 1, scores[i]])
		if relative > worst:
			hardest = i
			worst = relative
	var advice := "At par or better on every hole." if worst <= 0 else "On %d, %s" % [stop.holes[hardest] + 1, stop.advice[hardest].to_lower()]
	return "%s\n%s" % ["    ·    ".join(card), advice]
