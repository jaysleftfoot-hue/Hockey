class_name PuckHandling
extends RefCounted
## How the puck is drawn while somebody has it. It is a free body on the ice: it slides with the ice's own friction and only
## changes speed when the blade or his skates really hit it. The player only decides where his blade goes.
## It changes nothing about the game: who has the puck, and when he gets and loses it, comes from MatchDirector.

## On its way to the blade, (unused), played between touches, or lying ready to be passed or shot.
enum Mode {CATCH, SOFTEN, DRIBBLE, SET}
## What the blade is doing: waiting where the puck will come, getting behind it, or pushing it.
enum Act {RECEIVE, WIND, HIT}

## How far a blade can stretch from where the animation has it, in metres, and how fast, in m/s.
const STRETCH := 0.8
const STRETCH_SPEED := 9.0
## The puck on the ice slows down this much, in m/s².
const ICE := PuckMotion.FRICTION
## The blade: half as thick and half as long as this, in metres, and how much of the pressure it can pass on sideways.
const THICK := 0.02
const HALF := 0.13
const GRIP := 0.5
## His skates, as a circle around him, and how much of its speed a puck keeps off them.
const SKATES := 0.2
const SKATES_KEEP := 0.15
## Slower hits than this don't bounce.
const BOUNCE_FROM := 0.6
## Turning faster than this, in radians a second, or with his blade swung around faster than this, in m/s, he cups the puck.
const CUP_SPIN := 3.5
const CUP_SWING := 5.0
## Only when the blade can't get to it at all his skates and body stop the puck and he pulls it in: how hard, in m/s²,
## and how fast, in m/s.
const HELP := 45.0
const PULL := 5.0
## A hard pass that gets by the blade hits his skates and is stopped within this many metres.
const BLOCK := 0.35
## The same for a puck that got away from him while he had it.
const FETCH := 30.0
const FETCH_SPEED := 3.5
## In a hard turn he touches it more often, so that it never slides further than this off his way.
const DRIFT := 0.22
## In m/s, past his own speed.
const HARDEST_TOUCH := 3.5
## Once it's further than this from where his blade is by itself, he has to go after it.
const ESCAPED := 1.25
## Further than this from where it was meant to go is worth another touch.
const ASTRAY := 0.62
## From one side of the blade to the other, for the middle of the puck.
const ACROSS := 2.0 * (SkaterFigure.PUCK_RADIUS + THICK)
## The puck is made ready this long before it's shot. Before a pass he plays with it until he draws the blade back.
const READY_TIME := 0.38
## From this speed of play on, touches would only flicker, so the puck simply stays on the blade.
const PLAIN_SPEED := 4.0
## Before a pass the blade is drawn back this far from where the pass will go, and then sweeps through this far past, in metres.
const DRAW_BACK := 0.38
const SWEEP := 0.5
## How long before a pass he starts, and how long the blade goes on after it, in seconds.
const DRAW_TIME := 0.23
const FOLLOW_TIME := 0.16
## A sweep lasts this long before the puck is seen to go, which is a step after it went.
const SWEEP_TIME := MatchDirector.PASS_MOVE + MatchDirector.STEP

var mode := Mode.SET
## Where the puck is and how fast it goes, on the ice: (x, z).
var pos := Vector2.ZERO
var vel := Vector2.ZERO
## Where the blade should be, from where the animation has it, and how far it's lifted.
var stretch := Vector2.ZERO
var lift := 0.0
## For tests and tuning: seconds of help, touches and pucks that bobbled.
var tally := {"helped": 0.0, "touches": 0, "bobbles": 0, "catches": 0, "lost": 0, "gaps": [], "hits": 0, "cupped": 0.0}

var _luck := RandomNumberGenerator.new()
var _act := Act.RECEIVE
var _since := 0.0
var _until := 0.0
var _waited := 0.0
## The blade from its own place, the way it lies, and the speed he wants the puck to have.
var _c := Vector2.ZERO
## The middle of the blade in the world. His hands hold it there whatever his body and arms are doing.
var _w := Vector2.INF
var _axis := Vector2.RIGHT
var _want := Vector2.ZERO
var _way := Vector2.ZERO
var _touched := false
var _hands := 0.5
var _side := -1.0
var _offset := Vector2.ZERO
## It has only just been made ready, and is drawn in on the blade from where it was.
var _is_new := false
var _bobbled := false
var _first := true
var _is_away := false
## Which way the pass goes, and how long the blade has been swept that way.
var _aim := Vector2.ZERO
var _swept := 0.0
## Where his blade was by itself a frame ago, and how fast that moves: his skating, his turning and the swing of his arms.
var _rest_was := Vector2.INF
var _carried := Vector2.ZERO
## The same, evened out: where his stick is really going, which isn't quite where the game has him going.
var _drift := Vector2.ZERO
var _fresh := true
static var telling := false


## Someone gets the puck. It keeps the speed it had.
func start(at: Vector2, velocity: Vector2, seed_from: int) -> void:
	pos = at
	vel = velocity.limit_length(30.0)
	mode = Mode.CATCH
	_act = Act.RECEIVE
	stretch = Vector2.ZERO
	lift = 0.0
	_since = 0.0
	_until = 0.0
	_bobbled = false
	_first = true
	_is_new = false
	_is_away = false
	_aim = Vector2.ZERO
	_swept = 0.0
	_luck.seed = seed_from
	_drift = velocity * 0.0
	_fresh = true
	_w = Vector2.INF
	_rest_was = Vector2.INF
	tally["catches"] += 1


## One frame. `rest` is where the blade would hold the puck and `out` points from the blade to its forehand side, both in the
## world. `reached` is how far the blade has stretched so far.
func advance(skater: MatchDirector.Skater, sim: MatchDirector, rest: Vector2, out: Vector2, reached: Vector2, body: Vector2, spin: float, time: float, rate: float) -> void:
	if time <= 0.0:
		return
	if rate >= PLAIN_SPEED or skater.role == "G":
		_is_new = _is_new or mode != Mode.SET
		mode = Mode.SET
	elif mode in [Mode.DRIBBLE, Mode.SOFTEN] and sim.lets_go_in() < (READY_TIME if sim.pass_way() == Vector2.ZERO else DRAW_TIME):
		mode = Mode.SET
		_is_new = true
	_hands = clampf((skater.player.rating("puck_handling") - 50.0) / 49.0, 0.0, 1.0)
	_carried = (rest - _rest_was) / time if _rest_was.is_finite() and rest.distance_to(_rest_was) < 1.0 else body
	if _fresh:
		_drift = body
		_fresh = false
	_drift = _drift.lerp(_carried, 1.0 - exp(-time / 0.1)) if _rest_was.is_finite() and (_carried - body).length() < 6.0 else _drift.lerp(body, 1.0 - exp(-time / 0.1))
	_rest_was = rest
	if mode == Mode.SET:
		_w = Vector2.INF
	elif not _w.is_finite():
		_w = rest - _carried * time - out * (SkaterFigure.PUCK_RADIUS + THICK) + reached
	var left := time
	while left > 0.0:
		if mode == Mode.SET:
			var part := minf(left, 0.02)
			left -= part
			_since += part
			_offset *= exp(-part / 0.07)
			lift = 0.0
			if rate < PLAIN_SPEED and skater.role != "G":
				_sweep(sim, part)
			else:
				_aim = Vector2.ZERO
			if _aim == Vector2.ZERO:
				stretch = stretch.move_toward(Vector2.ZERO, 2.5 * part)
		else:
			# Short enough that a hard pass can't get through the blade between two looks.
			var part := minf(left, clampf(0.05 / maxf((vel - body).length(), 1.0), 0.0015, 0.005))
			left -= part
			_since += part
			# `rest` is where he is at the end of this frame.
			_play(skater, sim, rest - _carried * left, out, body, spin, part)
			stretch = _c


## Draws the blade back and sweeps it at whoever gets the pass, whichever side he's on. His body turns along by itself.
func _sweep(sim: MatchDirector, time: float) -> void:
	var way := sim.pass_way()
	var left := sim.lets_go_in()
	if _swept > 0.0 and _swept < SWEEP_TIME + 0.1 and _aim != Vector2.ZERO:
		# Once it has begun it's finished, also when the pass has already gone and there's nobody left to ask.
		way = _aim if way == Vector2.ZERO else way
	elif way == Vector2.ZERO or left > DRAW_TIME:
		_aim = Vector2.ZERO
		return
	if _aim == Vector2.ZERO:
		_aim = way
		_swept = 0.0
	_aim = _aim.slerp(way, 1.0 - exp(-time / 0.05)).normalized() if _aim.dot(way) > -0.9 else way
	if left > MatchDirector.PASS_MOVE and _swept == 0.0:
		stretch = stretch.move_toward(-_aim * DRAW_BACK, 4.0 * time)
		return
	_swept += time
	stretch = stretch.move_toward(_aim * SWEEP, (1.0 + 75.0 * minf(_swept, SWEEP_TIME)) * time)


## The puck has just been passed: the blade goes on after it for a moment. Zero once that's over, or if it wasn't a pass.
func follow(time: float) -> Vector2:
	if _aim == Vector2.ZERO:
		return Vector2.ZERO
	_swept += time
	if _swept > SWEEP_TIME + FOLLOW_TIME:
		_aim = Vector2.ZERO
		return Vector2.ZERO
	return _aim * (SWEEP + 0.25)


## A short moment of the puck and the blade. The blade moves the way he wants, the puck the way the ice and the hits make it.
func _play(skater: MatchDirector.Skater, sim: MatchDirector, rest: Vector2, out: Vector2, body: Vector2, spin: float, part: float) -> void:
	var reach := SkaterFigure.PUCK_RADIUS + THICK
	# Where the middle of the blade is with nothing asked of it.
	var face := rest - out * reach
	var was := _w
	var fastest := lerpf(6.0, 8.0, _hands)
	var over := vel - body
	var is_over := false
	var is_giving := false
	if not _first and (absf(spin) > CUP_SPIN or (_carried - body).length() > CUP_SWING):
		# Spinning around this fast no loose puck would stay with him: he cups it against the blade and takes it along.
		tally["cupped"] += part
		_c = _c.move_toward(Vector2.ZERO, part)
		_w = face + _c
		var hold := _w + out * reach
		pos = hold + (pos - hold) * exp(-part / 0.05)
		vel = body + (_carried - body).limit_length(STRETCH_SPEED)
		lift = 0.0
		_wait(0.1)
		return
	match _act:
		Act.RECEIVE:
			var left := maxf(_until - _since, 0.0)
			if _first:
				left = clampf((rest - pos).dot(over) / maxf(over.length_squared(), 0.01), 0.0, 0.6)
			# He waits on the far side of where it's going, the blade across its way.
			var from_puck := _w - pos
			if over.length() > 0.25:
				_way = over.normalized()
			elif from_puck.length() > 0.01:
				_way = from_puck.normalized()
			else:
				_way = -out
			_axis = _way.orthogonal()
			var slid := minf(ICE * left * left * 0.5, vel.length() * left * 0.5)
			var soon := pos + vel * left - vel.normalized() * slid
			var goal := face + (soon - _blade_soon(skater, rest, body, spin, left) + out * reach + _way * (reach + 0.004)).limit_length(STRETCH)
			var room := from_puck.dot(_way) - reach
			var closing := over.dot(_way)
			if room < 0.15 and room > -0.03 and closing > 1.2 and absf(from_puck.dot(_axis)) < HALF:
				# It's about to hit: his hands give with it, softer hands more.
				is_giving = true
				_w += (body + _way * minf(closing * lerpf(0.25, 0.55, _hands), fastest)) * part
			else:
				is_over = _crosses(_w, goal, reach)
				_w = (_w + body * part).move_toward(goal, fastest * part)
		Act.WIND:
			var push := _want - vel
			_waited += part
			if push.length() < 0.1 or _waited > 0.3:
				_wait(_until)
			else:
				var way := push.normalized()
				_axis = way.orthogonal()
				var spot := pos - way * (reach + 0.012)
				is_over = _crosses(_w, spot, reach - 0.005)
				# The puck goes on meanwhile, and the spot behind it with it.
				_w = (_w + vel * part).move_toward(spot, fastest * part)
				if _w.distance_to(spot) < 0.008:
					_act = Act.HIT
					_way = way
					_waited = 0.0
					_touched = false
		Act.HIT:
			_waited += part
			# Up to the puck, and then with it at the speed it should have.
			var speed := _want if _touched else vel + _way * clampf((_want - vel).length(), 0.4, 2.0)
			_w += (body + (speed - body).limit_length(fastest)) * part
			if (_touched and ((vel - _want).length() < 0.25 or _waited > 0.07)) or _waited > 0.16:
				_wait(_until)
	_c = (_w - face).limit_length(STRETCH)
	_w = face + _c
	lift = move_toward(lift, 0.045 if is_over else 0.0, 1.5 * part)

	var speed_now := vel.length()
	if speed_now > 0.0:
		vel *= maxf(speed_now - ICE * part, 0.0) / speed_now
	pos += vel * part
	# No faster than arms can swing a stick, however his body is thrown around.
	# While he only moves it to where he wants it, he doesn't swing it into the puck.
	var blade_speed := body + ((_w - was) / part - body).limit_length(STRETCH_SPEED if is_giving else ((_want - body).length() + 1.0 if _act == Act.HIT else 2.0))
	if not is_over and _act != Act.WIND and _strike(_w, blade_speed):
		tally["hits"] += 1
		if _act == Act.HIT:
			_touched = true
		elif _act == Act.RECEIVE:
			if _first:
				if tally["gaps"].size() < 400:
					tally["gaps"].append((rest + _c - pos).length())
				_first = false
				mode = Mode.DRIBBLE
			_plan(skater, sim, rest, out, body, spin)
	# His skates.
	var feet := skater.pos - pos
	if feet.length() < SKATES + SkaterFigure.PUCK_RADIUS and feet.length() > 0.001:
		var off := -feet.normalized()
		pos = skater.pos + off * (SKATES + SkaterFigure.PUCK_RADIUS)
		var into := (vel - body).dot(off)
		if into < 0.0:
			vel -= off * into * (1.0 + (SKATES_KEEP if -into > BOUNCE_FROM else 0.0))
	pos = MatchDirector.inside_rink(pos, 0.08)

	var away := rest - pos
	if away.length() > ESCAPED or (_first and over.length() > 3.0 and (_w - pos).dot(over) <= 0.0):
		# Out of the blade's reach. His skates and body stop it and he pulls it back in.
		tally["helped"] += part
		if not _is_away and not _first:
			tally["lost"] += 1
		if telling and not _is_away:
			print("AWAY first %s act %d since %.2f until %.2f dist %.2f over %.1f accel %.1f spin %.1f carried-body %.1f want-body %s c %s" % [_first, _act, _since, _until, away.length(), over.length(), skater.accel.length(), spin, (_carried - body).length(), (_want - body), _c])
		_is_away = true
		var wanted := away.normalized() * clampf(away.length() * FETCH_SPEED, 0.8, 3.5)
		vel = vel.move_toward(body + wanted, (maxf(HELP, over.length_squared() / (2.0 * BLOCK)) if _first else FETCH) * part)
	elif away.length() < STRETCH:
		_is_away = false

	if _act == Act.RECEIVE and not _first:
		var left := _until - _since
		var is_late := left < -0.12
		var is_astray := left > 0.0 and _since > 0.08 and (pos + vel * left).distance_to(_blade_soon(skater, rest, body, spin, left)) > ASTRAY
		# It's sliding out of his reach: he doesn't wait for that.
		var is_leaving := _since > 0.05 and away.length() > 0.45 and away.dot(vel - _carried) < -0.5 * away.length()
		if is_late or is_astray or is_leaving:
			# It didn't come to him, or he has turned or slowed down since. He goes and plays it again.
			_plan(skater, sim, rest, out, body, spin)
	elif _act == Act.RECEIVE and over.length() < 1.5 and (_since > 0.45 or away.length() < STRETCH):
		# A puck that was already lying by him when he got it.
		_first = false
		mode = Mode.DRIBBLE
		_plan(skater, sim, rest, out, body, spin)


## Lets the puck go and waits for it where it will be.
func _wait(time: float) -> void:
	_act = Act.RECEIVE
	_since = 0.0
	_until = time


## Whether the blade would knock the puck on its way from here to there, so that it has to go over it.
func _crosses(from: Vector2, to: Vector2, reach: float) -> bool:
	if from.distance_to(to) < 0.05:
		return false
	return Geometry2D.get_closest_point_to_segment(pos, from, to).distance_to(pos) < reach


## The puck against the blade, which lies along `_axis` around `middle` and moves at `speed`. True if they touch.
func _strike(middle: Vector2, speed: Vector2) -> bool:
	var reach := SkaterFigure.PUCK_RADIUS + THICK
	var near := middle + _axis * clampf((pos - middle).dot(_axis), -HALF, HALF)
	var off := pos - near
	var gap := off.length()
	if gap >= reach:
		return false
	var away := off / gap if gap > 0.001 else _axis.orthogonal()
	pos = near + away * reach
	var over := vel - speed
	var into := over.dot(away)
	if into < 0.0:
		var keep := 0.0
		if -into > BOUNCE_FROM:
			# Soft hands take the speed out of it. A bobbled one jumps off.
			keep = 0.55 if _bobbled else lerpf(0.35, 0.12, _hands)
		var hit := -(1.0 + keep) * into
		var along := away.orthogonal()
		vel += away * hit + along * clampf(-over.dot(along), -GRIP * hit, GRIP * hit)
		if _bobbled and -into > BOUNCE_FROM:
			_bobbled = false
			tally["bobbles"] += 1
			vel += along * _luck.randf_range(-1.0, 1.0)
	return true


## He decides where he wants the puck next and how fast it has to leave his blade to get there on this ice.
func _plan(skater: MatchDirector.Skater, sim: MatchDirector, rest: Vector2, out: Vector2, body: Vector2, spin: float) -> void:
	tally["touches"] += 1
	var flair := skater.player.tendency("risk")
	var speed := body.length()
	var ahead := body / speed if speed > 0.5 else skater.facing
	var nearest := 99.0
	for other in sim.skaters:
		if other.side != skater.side and other.role != "G":
			nearest = minf(nearest, other.pos.distance_to(skater.pos))
	var is_steady := skater.accel.length() < 3.0 and absf(spin) < 1.0
	var wide := 0.0
	var front := 0.0
	var gap := 0.0
	_side = -_side
	var room := clampf((nearest - 1.8) / 2.5, 0.0, 1.0) * clampf((speed - 2.5) / 3.0, 0.0, 1.0)
	if room > 0.15 and is_steady and _luck.randf() < 0.35 + 0.6 * room:
		# Room in front: he pushes it out ahead and skates up to it, further the more room and speed he has.
		wide = _luck.randf_range(0.0, 0.08)
		gap = _luck.randf_range(0.2, 0.45) * (1.1 - 0.3 * _hands) * lerpf(0.5, 1.0, room)
	elif nearest > 3.5 and is_steady and _luck.randf() < 0.6:
		# Gliding with time to look around: he only rolls it a little from side to side.
		_until = _luck.randf_range(0.42, 0.7)
		wide = _luck.randf_range(0.10, 0.17)
	else:
		_until = _luck.randf_range(0.30, 0.44) * (1.12 - 0.2 * _hands)
		wide = _luck.randf_range(0.17, 0.29) + 0.05 * flair
		front = _luck.randf_range(-0.08, 0.14)
	# Weaker hands put it less exactly where they want it.
	var miss := Vector2.from_angle(_luck.randf() * TAU) * _luck.randf_range(0.0, 0.09) * (1.0 - _hands)
	if gap > 0.0:
		# On ice it comes back to him by itself: it's ahead by `gap` when it's as slow as he is, and he's up to it as long after.
		var lead := sqrt(2.0 * ICE * gap)
		_until = 2.0 * lead / ICE
		var across := out.rotated(_turned(spin, 0.2)) * wide * _side + miss
		_want = body + ahead * lead + (rest + across - pos - ahead * (rest - pos).dot(ahead)) / maxf(_until * 0.5, 0.3)
	else:
		_until = minf(_until, maxf(sqrt(2.0 * DRIFT / maxf(skater.accel.length(), 0.1)), 0.2))
		if absf(spin) > 1.5:
			# In a tight turn the puck would go straight on, so he keeps it short.
			_until = minf(_until, 0.16 if absf(spin) < 3.0 else 0.1)
		var target := _blade_soon(skater, rest, body, spin, _until) + out.rotated(_turned(spin, _until)) * wide * _side + ahead * front + miss
		target = MatchDirector.inside_rink(target, 0.08)
		var way := target - pos
		# Fast enough to still get there after what the ice takes.
		_want = way.normalized() * (way.length() / _until + ICE * _until * 0.5)
	var is_far := (rest - pos).length() > 0.45
	if is_far and gap == 0.0:
		# Nearly out of reach: straight back to the blade, and quickly.
		var back := _blade_soon(skater, rest, body, spin, 0.14) - pos
		_until = 0.14
		_want = back / 0.14
	_want = body + (_want - body).limit_length(HARDEST_TOUCH * (1.8 if is_far else 1.0))
	_act = Act.WIND
	_waited = 0.0


## Where the animation will have the blade in a moment, if he goes on turning and speeding up like this.
func _blade_soon(skater: MatchDirector.Skater, rest: Vector2, body: Vector2, spin: float, time: float) -> Vector2:
	return skater.pos + _drift * time + skater.accel.limit_length(9.0) * time * minf(time, 0.4) * 0.45 + (rest - skater.pos).rotated(_turned(spin, time))


func _turned(spin: float, time: float) -> float:
	return clampf(-spin * minf(time, 0.2), -0.4, 0.4)


## Where to draw it once the players are posed. While it lies ready it stays right on the blade.
func seen(blade: Vector2) -> Vector2:
	if mode == Mode.SET:
		if _is_new:
			_offset = pos - blade
			_is_new = false
		pos = blade + _offset
	return pos
