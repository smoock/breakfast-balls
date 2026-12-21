extends RefCounted

# Position is the ball centre in the cup's frame. Y is height above the
# local green plane, including its grade. XZ is measured from the pin.
const Course = preload("res://game/course.gd")
const BALL_RADIUS := 0.075
const RADIUS := Course.CUP_RADIUS
const FLOOR_HEIGHT := BALL_RADIUS - Course.CUP_DEPTH
# The game enlarges the opening for visibility. Scale distance and time
# together at the lip so a regulation 108 mm cup's entry speeds still apply.
const LIP_GRAVITY := 9.81 * 0.054 / RADIUS
const RESTITUTION := 0.28
enum Outcome { MOVING, OUT, HOLED }

var center: Vector3
var velocity: Vector3

func _init(entry: Vector2, incoming: Vector3) -> void:
	center = Vector3(entry.x, BALL_RADIUS, entry.y)
	velocity = incoming

# Only an unsupported ball can fall. Sweeping the centre also catches
# grazing chords shorter than one tick, without pulling in nearby misses.
static func entry_fraction(start: Vector2, finish: Vector2) -> float:
	if start.length_squared() < RADIUS * RADIUS: return 0.0
	return Geometry2D.segment_intersects_circle(start, finish, Vector2.ZERO, RADIUS)

func advance(dt: float) -> Outcome:
	# Slow the presentation of a hard incoming chip over the opening. Scale
	# the entire timestep, preserving the angle of descent and impact energy.
	dt *= minf(1.0, 3.0 / maxf(velocity.length(), 0.01))
	# Bound travel before projecting the sphere out of the circular lip.
	var steps := maxi(1, ceili(velocity.length() * dt / (BALL_RADIUS * 0.05)))
	var step := dt / steps
	for i in steps:
		var at_lip := center.y >= 0.0 and center.y <= BALL_RADIUS + 0.00001
		velocity.y -= (LIP_GRAVITY if at_lip else 9.81) * step
		center += velocity * step
		var radial := Vector3(center.x, 0, center.z)
		var distance := radial.length()
		# Return airborne rebounds to the usual flight model as soon as
		# they clear the lip. They may still land back in the opening.
		if distance >= RADIUS or center.y > BALL_RADIUS + 0.00001:
			if center.y <= BALL_RADIUS + 0.00001:
				# A steep approach can clip the last millimetre of the far
				# edge and reach turf within this same step.
				center.y = BALL_RADIUS
				_contact(Vector3.UP, step)
			return Outcome.OUT

		# Above the green, the nearest solid point is on the circular rim.
		# Below it, the vertical liner limits the centre to R - ball radius.
		if distance > RADIUS - BALL_RADIUS and center.y < BALL_RADIUS:
			var separation := radial * ((distance - RADIUS) / distance)
			separation.y = maxf(center.y, 0.0)
			var gap := separation.length()
			if gap < BALL_RADIUS:
				var normal := separation / gap
				center += normal * (BALL_RADIUS - gap)
				_contact(normal, step)
		if center.y <= FLOOR_HEIGHT:
			center.y = FLOOR_HEIGHT
			return Outcome.HOLED
	return Outcome.MOVING

func _contact(normal: Vector3, dt: float) -> void:
	# The normal turns as the ball rides the lip. Preserve tangential
	# momentum so a glancing putt can wrap around in either direction.
	var closing := -velocity.dot(normal)
	if closing <= 0.0: return
	velocity += normal * closing
	if closing < 0.15:
		velocity *= 1.0 - 0.32 * dt
	else:
		# Hard impacts lose more energy to the cut turf than a rolling putt.
		velocity = velocity.move_toward(Vector3.ZERO, 0.075 * closing)
		if closing > 3.0:
			velocity *= 3.0 / closing
		velocity += normal * minf(2.0, RESTITUTION * closing)
		velocity.y = minf(velocity.y, 2.0)
