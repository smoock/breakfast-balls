extends RefCounted

# The playing ball and the planning line share the launch, wind and green model.
# Only the guide assumes square contact and ignores trees and the cup. An iron's
# target is its *first* landing, before any bounce or roll.
const Data = preload("res://game/data.gd")
const SUBSTEPS := 4
const STOP_SPEED := 0.13

static func contact_power(power: float) -> float:
	return minf(power, 1.0) * (1.0 - clampf(power - 1.0, 0.0, 0.6) * 0.65)

static func launch_velocity(game: Node, direction: Vector3, power: float) -> Vector3:
	power = clampf(power, 0.015, 1.08)
	var distance: float = game.club_range() * game.YARD * power
	if game.club == 13:
		return direction * game.putt_launch_speed(distance, direction)

	var lie: float = game.lie_factor()
	var style: int = game.style_index()
	var hang: float = lerpf(6.0, 4.4, float(game.club) / 12.0) if style == 0 else Data.SHOT_STYLES[style].hang
	hang *= sqrt(power) * sqrt(lie) * (1.0 + game.spin * 0.06)
	return direction * (distance * lie / hang) + Vector3.UP * (game.flight_gravity * hang * 0.5)

static func flight_acceleration(wind: Vector2, gravity: float) -> Vector3:
	return Vector3(wind.x * 0.045, -gravity, wind.y * 0.045)

static func roll_velocity(course: Node, pos: Vector3, velocity: Vector3, friction: float, dt: float) -> Vector3:
	var gradient := Vector3(
		(course.height_at(pos.x + 0.3, pos.z) - course.height_at(pos.x - 0.3, pos.z)) / 0.6,
		0,
		(course.height_at(pos.x, pos.z + 0.3) - course.height_at(pos.x, pos.z - 0.3)) / 0.6
	)
	velocity -= gradient * 9.81 * dt * 0.7
	return velocity.move_toward(Vector3.ZERO, friction * dt)

static func predict(game: Node, power: float = 1.0) -> Dictionary:
	if game.state != "aim":
		return {}
	var points := PackedVector3Array([game.ball_pos])
	var initial := launch_velocity(game, game.aim_direction(), contact_power(power))
	var dt := 1.0 / (Engine.physics_ticks_per_second * SUBSTEPS)
	if game.club == 13:
		_putt(game, initial, dt, points)
	else:
		_flight(game, initial, dt, points)
	var target := points[-1]
	return {"points": points, "target": target, "lie": game.course.lie_at(target)}

static func _flight(game: Node, initial: Vector3, dt: float, points: PackedVector3Array) -> void:
	var acceleration := flight_acceleration(game.wind, game.flight_gravity)
	var origin := points[0]
	# Sample about 48 points per arc, then refine touchdown to one physics tick.
	var stride := maxi(3, roundi(2.0 * initial.y / (game.flight_gravity * dt * 48.0)))
	var tick := 1
	var last := 0
	for sample in range(128):
		var t := tick * dt
		# Sum of the real velocity-first substeps under constant acceleration.
		var pos := origin + initial * t + acceleration * (t * (t + dt) * 0.5)
		var ground: float = game.course.height_at(pos.x, pos.z) + game.BALL_GROUND_CLEARANCE
		if pos.y <= ground:
			# Resolve contact to one physics substep without walking the full arc.
			if tick - last > 1:
				stride = maxi(1, (tick - last) >> 1)
				tick = last + stride
				continue
			pos.y = ground
			points.append(pos)
			return
		points.append(pos)
		last = tick
		tick += stride

static func _putt(game: Node, velocity: Vector3, dt: float, points: PackedVector3Array) -> void:
	var pos := points[0]
	var lie: String = game.course.lie_at(pos)
	# Use larger steps on continuous turf. The half-step correction preserves
	# the main integrator's travel distance at constant acceleration.
	for sample in range(180):
		# Greens have a long, gentle break. Re-evaluate the changing slopes
		# of bunker lips more frequently when putting through sand.
		var stride := 24 if lie == "GREEN" else 4 if lie == "BUNKER" else 12
		var step := stride * dt
		var next := roll_velocity(game.course, pos, velocity, game.roll_resistance(lie), step)
		var end := pos + next * step + (velocity - next) * (0.5 * (step - dt))
		var surface: String = game.course.lie_at(end)
		if surface != lie:
			# A full coarse step of fringe or sand friction on the green can
			# shift a putt by feet. Split only the crossing step.
			for sub in range(stride):
				velocity = roll_velocity(game.course, pos, velocity, game.roll_resistance(lie), dt)
				pos += velocity * dt
				lie = game.course.lie_at(pos)
				if lie in ["WATER", "OUT OF BOUNDS"] or velocity.length() < STOP_SPEED:
					break
		else:
			velocity = next
			pos = end
		pos.y = game.course.height_at(pos.x, pos.z) + game.BALL_GROUND_CLEARANCE
		points.append(pos)
		if lie in ["WATER", "OUT OF BOUNDS"] or velocity.length() < STOP_SPEED:
			return
