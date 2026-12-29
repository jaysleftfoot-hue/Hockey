class_name PuckMotion
extends RefCounted
## How a loose puck moves: it slides, flies, bounces off boards, glass and goals, and slows down. The functions at the
## top work backwards from where it has to be and when. Pure maths, so it's the same every time and needs no scene.
##
## Places are (x, height above the ice, z) in metres. Friction is the usual textbook 0.1 for rubber on ice, and drag fits
## a puck flying flat. How much speed bounces keep are estimates, tuned by eye.

const PARTS := 6
const PART := 0.05 / PARTS
const LOOK_AHEAD := 0.025
const GRAVITY := 9.81
## Slowing on the ice in m/s², and in the air for each (m/s)².
const FRICTION := 1.0
const DRAG := 0.004
const RADIUS := 0.04
## Nobody shoots harder than this.
const FASTEST := 45.0

const BOARD_HEIGHT := 1.07
const GLASS_HEIGHT := 2.6
const GOAL_LINE := 27.127
const GOAL_HALF_WIDTH := 0.914
const GOAL_HEIGHT := 1.219
const GOAL_DEPTH := 1.04
const POST_RADIUS := 0.04

## Share of the speed into something that comes back out of it.
const BOARDS_KEEP := 0.55
const GLASS_KEEP := 0.4
const POST_KEEP := 0.55
const MESH_KEEP := 0.12
const ICE_KEEP := 0.3
## Rubbing along the boards.
const WALL_FRICTION := 0.15

var pos := Vector3.ZERO
var vel := Vector3.ZERO
## Where it was at each part of the last step, for the view. The first one is where the step began.
var trail := PackedVector3Array()
## What it hit during the last step: { what ("boards", "glass", "post", "ice" or "net"), at, speed }
var strikes: Array[Dictionary] = []
## Whether it may cross the goal line. Otherwise a pad or the frame keeps it out.
var may_score := false
var in_net := false
## Whether it may fly over the glass. Otherwise a net above it keeps the puck in. And whether it has done so.
var may_leave := false
var is_out := false


# --- Working backwards ---

## How hard to slide the puck to cover a distance in this time. Infinite if it can't be done.
static func slide_speed(distance: float, time: float) -> float:
	var wave := sqrt(FRICTION * DRAG) * time
	var speed := sqrt(FRICTION / DRAG) * (exp(DRAG * distance) - cos(wave)) / sin(wave)
	# Any softer and it would stop on the way.
	return speed if speed >= FRICTION * time else INF


## How long a slide takes, or infinity if it stops first.
static func slide_time(distance: float, speed: float) -> float:
	var end := (speed * speed + FRICTION / DRAG) * exp(-2.0 * DRAG * distance) - FRICTION / DRAG
	if end < 0.0:
		return INF
	var pace := sqrt(DRAG / FRICTION)
	return (atan(speed * pace) - atan(sqrt(end) * pace)) / sqrt(FRICTION * DRAG)


static func slide_end_speed(distance: float, speed: float) -> float:
	return sqrt(maxf((speed * speed + FRICTION / DRAG) * exp(-2.0 * DRAG * distance) - FRICTION / DRAG, 0.0))


## How long a shot takes through the air.
static func flight_time(distance: float, speed: float) -> float:
	return (exp(DRAG * distance) - 1.0) / (DRAG * speed)


## The velocity that takes a puck along the ice from one place to another, or a very soft one if there's too much time.
static func slide(from: Vector2, to: Vector2, time: float) -> Vector3:
	var distance := from.distance_to(to)
	var speed := slide_speed(distance, time)
	if not is_finite(speed):
		speed = sqrt((exp(2.0 * DRAG * distance) - 1.0) * FRICTION / DRAG)
	var way := from.direction_to(to) * minf(speed, FASTEST)
	return Vector3(way.x, 0, way.y)


## The velocity that takes a puck through the air to a place in exactly this time.
static func lift(from: Vector3, to: Vector3, time: float) -> Vector3:
	var flat := Vector2(to.x - from.x, to.z - from.z)
	var speed := minf((exp(DRAG * flat.length()) - 1.0) / (DRAG * time), FASTEST)
	# Flying up and down is slowed by the same air. The height at the end grows evenly with the upward speed.
	var ends := Vector2.ZERO
	for i in 2:
		var height := from.y
		var rise := float(i)
		var pace := speed
		var steps := maxi(ceili(time / PART), 1)
		var part := time / steps
		for step in steps:
			var slowed := rise - (GRAVITY + DRAG * pace * rise) * part
			height += (rise + slowed) / 2.0 * part
			rise = slowed
			pace -= DRAG * pace * pace * part
		ends[i] = height
	var way := flat.normalized() * speed
	# With hardly any time left, going up counts towards the hardest anyone can shoot as well.
	return Vector3(way.x, (to.y - ends[0]) / (ends[1] - ends[0]), way.y).limit_length(FASTEST)


## The velocity for a pass off a straight part of the boards, or zero if there is none. `wall` points towards the boards:
## up or down for a long side and left or right for an end.
static func bank(from: Vector2, to: Vector2, wall: Vector2, time: float) -> Vector3:
	var along := Vector2(absf(wall.y), absf(wall.x))
	var edge := (MatchDirector.HALF_WIDTH if wall.y != 0.0 else MatchDirector.HALF_LENGTH) - RADIUS
	var first := edge - from.dot(wall)
	var second := edge - to.dot(wall)
	if first < 0.3 or second < 0.1:
		return Vector3.ZERO
	var across := (to - from).dot(along)
	var way := signf(across) if across != 0.0 else 1.0
	var rub := WALL_FRICTION * (1.0 + BOARDS_KEEP)
	# Sideways speed for each m/s towards the boards.
	var slant := (absf(across) + second * rub / BOARDS_KEEP) / (first + second / BOARDS_KEEP)
	if slant < rub:
		return Vector3.ZERO
	var hit := from.dot(along) + way * slant * first
	if absf(hit) > (MatchDirector.HALF_LENGTH if wall.y != 0.0 else MatchDirector.HALF_WIDTH) - MatchDirector.CORNER_RADIUS:
		return Vector3.ZERO
	var out := (slant - rub) / BOARDS_KEEP
	var one := first * sqrt(1.0 + slant * slant)
	var two := second * sqrt(1.0 + out * out)
	var kept := BOARDS_KEEP * sqrt(1.0 + out * out) / sqrt(1.0 + slant * slant)
	var low := 1.0
	var high := FASTEST
	for i in 18:
		var middle := (low + high) / 2.0
		if slide_time(one, middle) + slide_time(two, slide_end_speed(one, middle) * kept) > time:
			low = middle
		else:
			high = middle
	if high > 32.0:
		return Vector3.ZERO
	var aim := (wall + along * way * slant).normalized() * high
	return Vector3(aim.x, 0, aim.y)


## Where a puck would be after each LOOK_AHEAD of the coming seconds. Close enough to choose between shots.
static func foresee(from: Vector3, velocity: Vector3, seconds: float) -> PackedVector3Array:
	var copy := PuckMotion.new()
	copy.pos = from
	copy.vel = velocity
	var path := PackedVector3Array()
	for i in ceili(seconds / LOOK_AHEAD):
		copy._move(LOOK_AHEAD)
		path.append(copy.pos)
	return path


## The nearest place outside the goal for a puck on a stick that reaches into it, or the place itself.
static func out_of_net(spot: Vector2) -> Vector2:
	var side := signf(spot.x)
	var deep := spot.x * side - GOAL_LINE
	var width := GOAL_HALF_WIDTH + RADIUS
	if deep <= -RADIUS or deep >= GOAL_DEPTH + RADIUS or absf(spot.y) >= width:
		return spot
	var front := deep + RADIUS
	var back := GOAL_DEPTH + RADIUS - deep
	var aside := width - absf(spot.y)
	if aside < minf(front, back):
		return Vector2(spot.x, (width + 0.01) * (signf(spot.y) if spot.y != 0.0 else 1.0))
	return Vector2(side * (GOAL_LINE - RADIUS - 0.01 if front < back else GOAL_LINE + GOAL_DEPTH + RADIUS + 0.01), spot.y)


# --- Moving ---

## Starts a new step.
func begin() -> void:
	trail.clear()
	trail.append(pos)
	strikes.clear()


func run(parts: int) -> void:
	for i in parts:
		_move(PART)
		trail.append(pos)


func launch(from: Vector3, velocity: Vector3) -> void:
	pos = from
	vel = velocity
	may_score = false
	in_net = false
	may_leave = false
	is_out = false


func _move(part: float) -> void:
	var from := pos
	var speed := vel.length()
	var slowed := vel
	var on_ice := pos.y <= 0.0 and vel.y <= 0.0
	if speed > 0.0:
		slowed = vel * maxf(1.0 - (DRAG * speed + (FRICTION / speed if on_ice else 0.0)) * part, 0.0)
	if on_ice:
		slowed.y = 0.0
	else:
		slowed.y -= GRAVITY * part
	pos += (vel + slowed) / 2.0 * part
	vel = slowed
	if pos.y < 0.0:
		pos.y = 0.0
		if vel.y < -0.9:
			_note("ice", -vel.y)
			vel = Vector3(vel.x * 0.97, -vel.y * ICE_KEEP, vel.z * 0.97)
		else:
			vel.y = 0.0
	if absf(pos.x) > GOAL_LINE - 1.0 and absf(pos.z) < 2.5 and pos.y < GOAL_HEIGHT + 0.6:
		_meet_goal(from)
	_meet_boards()


func _meet_boards() -> void:
	var spot := Vector2(pos.x, pos.z)
	var allowed := MatchDirector.inside_rink(spot, RADIUS)
	if allowed.is_equal_approx(spot):
		return
	is_out = is_out or (may_leave and pos.y > GLASS_HEIGHT)
	if is_out:
		return
	var way := spot.direction_to(allowed)
	var into := -(vel.x * way.x + vel.z * way.y)
	pos = Vector3(allowed.x, pos.y, allowed.y)
	if into <= 0.0:
		return
	var is_glass := pos.y > BOARD_HEIGHT
	if into > 2.0:
		_note("glass" if is_glass else "boards", into)
	# A puck that hardly touches them runs along the boards.
	_bounce(Vector3(way.x, 0, way.y), into, (GLASS_KEEP if is_glass else BOARDS_KEEP) * smoothstep(0.5, 2.5, into), WALL_FRICTION)


## Turns the puck around at a surface facing `way`, with some rubbing along it.
func _bounce(way: Vector3, into: float, keep: float, rubbing: float) -> void:
	vel += way * into * (1.0 + keep)
	var along := vel - way * vel.dot(way)
	var speed := along.length()
	if speed > 0.0:
		vel -= along * minf(rubbing * into * (1.0 + keep) / speed, 1.0)


func _meet_goal(from: Vector3) -> void:
	var side := signf(pos.x)
	# Measured from the goal line, away from the ice.
	var before := from.x * side - GOAL_LINE
	var now := pos.x * side - GOAL_LINE
	for post: float in [-GOAL_HALF_WIDTH, GOAL_HALF_WIDTH]:
		var middle := Vector2(side * GOAL_LINE, post)
		var near := Geometry2D.get_closest_point_to_segment(middle, Vector2(from.x, from.z), Vector2(pos.x, pos.z))
		var gap := near - middle
		if gap.length() < POST_RADIUS + RADIUS and pos.y < GOAL_HEIGHT and not in_net:
			var way := Vector3(gap.x, 0, gap.y).normalized() if gap.length() > 0.001 else Vector3(-side, 0, 0)
			var into := -vel.dot(way)
			if into > 0.0:
				_note("post", into)
				_bounce(way, into, POST_KEEP, 0.1)
			var out := middle + Vector2(way.x, way.z) * (POST_RADIUS + RADIUS + 0.002)
			# Off the back of a post it stays outside the net.
			if out.x * side > GOAL_LINE:
				out = out_of_net(out)
			pos = Vector3(out.x, pos.y, out.y)
			return
	var width := GOAL_HALF_WIDTH - RADIUS
	if before < 0.0 and now >= 0.0 and not in_net:
		var share := before / (before - now)
		var across := lerpf(from.z, pos.z, share)
		var height := lerpf(from.y, pos.y, share)
		if absf(across) > GOAL_HALF_WIDTH or height > GOAL_HEIGHT + POST_RADIUS:
			return
		if may_score and height < GOAL_HEIGHT - POST_RADIUS:
			in_net = true
		else:
			_note("post" if may_score else "pads", absf(vel.x))
			pos.x = side * (GOAL_LINE - RADIUS - 0.01)
			vel = Vector3(-vel.x * 0.3, vel.y, vel.z * 0.8)
			return
	if in_net:
		# The mesh gives way and swallows the puck.
		if now > GOAL_DEPTH - RADIUS:
			if vel.x * side > 1.0:
				_note("net", vel.x * side)
			pos.x = side * (GOAL_LINE + GOAL_DEPTH - RADIUS)
			vel = Vector3(-vel.x * MESH_KEEP, vel.y * 0.4, vel.z * 0.4)
		if absf(pos.z) > width:
			pos.z = signf(pos.z) * width
			vel = Vector3(vel.x * 0.5, vel.y * 0.5, -vel.z * MESH_KEEP)
		if pos.y > GOAL_HEIGHT - 0.05:
			pos.y = GOAL_HEIGHT - 0.05
			vel.y = -absf(vel.y) * MESH_KEEP
		if pos.x * side < GOAL_LINE + 0.05:
			pos.x = side * (GOAL_LINE + 0.05)
			vel.x = 0.0
	elif now > 0.0 and now < GOAL_DEPTH + RADIUS and absf(pos.z) < GOAL_HALF_WIDTH + RADIUS and pos.y < GOAL_HEIGHT and before > -RADIUS:
		# From outside, off the side, the back or the top of the net.
		var ways: Array[Vector3] = [Vector3(side, 0, 0), Vector3(0, 0, signf(pos.z)), Vector3.UP]
		var depths: Array[float] = [GOAL_DEPTH + RADIUS - now, GOAL_HALF_WIDTH + RADIUS - absf(pos.z), GOAL_HEIGHT - pos.y]
		var nearest := depths.find(minf(depths[0], minf(depths[1], depths[2])))
		pos += ways[nearest] * depths[nearest]
		var into := -vel.dot(ways[nearest])
		if into > 0.0:
			_bounce(ways[nearest], into, 0.2, 0.3)


func _note(what: String, speed: float) -> void:
	strikes.append({"what": what, "at": pos, "speed": speed})
