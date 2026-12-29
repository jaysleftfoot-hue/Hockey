class_name ReplayAngles
extends RefCounted
## Decides which cameras show a replay, and how slowly. Everything is known beforehand, so the cameras pan evenly instead of
## chasing the puck, and every place is tried out first: a camera with a player in front of the lens isn't used.
##
## A goal starts with the whole play from high up, goes on with the angle that shows this kind of goal best, and ends with a
## close-up. A penalty gets one look at the two players.

const STEP := 0.05
const GOAL_LINE := MatchDirector.GOAL_LINE
## How tall the picture is at what it shows, in metres, for each kind of view.
const HIGH_VIEW := Vector2(5.4, 9.6)
const NET_VIEW := Vector2(3.0, 6.4)
const CLOSE_VIEW := 2.7
const FOUL_VIEW := Vector2(3.0, 5.2)
## Playing speeds, as a share of life: all along, and while the puck is on its way in or the foul lands.
const HIGH_PACE := Vector2(0.8, 0.42)
const NET_PACE := Vector2(0.45, 0.2)
const CLOSE_PACE := Vector2(0.5, 0.3)
const FOUL_PACE := Vector2(0.65, 0.26)
## Seconds a replay may take before it is played a little faster.
const LONGEST := 17.5
## Half the picture is this much wider than it is tall. Narrow windows still show everything that matters.
const WIDE := 1.55


## One camera and its part of the replay.
class Shot:
	var title := ""
	var starts := 0.0
	var ends := 0.0
	## The usual speed and the slow one, and between which times it's slow.
	var pace := Vector2.ONE
	var slow_from := 0.0
	var slow_to := 0.0
	## Whether what is far behind goes out of focus.
	var is_close := false
	var places := PackedVector3Array()
	var aims := PackedVector3Array()
	var heights := PackedFloat32Array()

	## How fast it plays at a moment. It eases in and out.
	func pace_at(time: float) -> float:
		var slow := smoothstep(slow_from - 0.35, slow_from, time) * (1.0 - smoothstep(slow_to, slow_to + 0.4, time))
		return lerpf(pace.x, pace.y, slow)

	## How long it takes to watch, in seconds.
	func length() -> float:
		var total := 0.0
		var time := starts
		while time < ends:
			total += minf(STEP, ends - time) / pace_at(time + STEP * 0.5)
			time += STEP
		return total

	func place_at(time: float) -> Vector3:
		return _mixed(places, time)

	func aim_at(time: float) -> Vector3:
		return _mixed(aims, time)

	func fov_at(time: float) -> float:
		var at := clampf((time - starts) / STEP, 0.0, heights.size() - 1.0)
		var height := lerpf(heights[int(at)], heights[mini(int(at) + 1, heights.size() - 1)], at - int(at))
		return clampf(rad_to_deg(2.0 * atan(height / 2.0 / place_at(time).distance_to(aim_at(time)))), 4.0, 75.0)

	func _mixed(points: PackedVector3Array, time: float) -> Vector3:
		var at := clampf((time - starts) / STEP, 0.0, points.size() - 1.0)
		return points[int(at)].lerp(points[mini(int(at) + 1, points.size() - 1)], at - int(at))


var _clip: ReplayClip
## Where the broadcast's main camera stands.
var _stand := Vector3.ZERO
## Where everyone on the ice is, by moment, so that it's worked out only once.
var _crowds := {}


func _init(clip: ReplayClip, stand: Vector3) -> void:
	_clip = clip
	_stand = stand


# --- Goals ---

## `story` says what happened: { scorer, goalie (ids), way (1 or -1: which end), pass_at, shot_at, in_at (times), kind }. The kinds: breakaway, one-timer, rebound,
## point (a long shot), shot and empty net.
func goal(story: Dictionary) -> Array[Shot]:
	var way: float = story["way"]
	var scorer: int = story["scorer"]
	var goalie: int = story["goalie"]
	var shot_at: float = story["shot_at"]
	var in_at: float = story["in_at"]
	var kind: String = story["kind"]
	var net := Vector3(way * (GOAL_LINE - 0.2), 0.5, 0.0)
	# A long shot is only slow at its end.
	var slow_at := maxf(shot_at, in_at - 0.6)
	var shots: Array[Shot] = []

	# The play from the stands, with the pass or the rush that led to it.
	var begin := maxf(clampf(float(story["pass_at"]) - 1.1, in_at - 5.5, shot_at - 1.8), _clip.start())
	var high_place := Vector3(clampf(way * 9.0, -11.0, 11.0), _stand.y, _stand.z)
	var watch_puck := func(time: float) -> Vector3:
		var puck := _clip.puck_at(minf(time, in_at + 0.1))
		return Vector3(puck.x, 0.5, puck.z * 0.7).lerp(net, 0.25 + 0.45 * smoothstep(shot_at - 0.8, in_at, time))
	var high := _film("high", begin, in_at + 0.9, func(_time: float) -> Vector3: return high_place, watch_puck, 0.45,
		func(time: float) -> Array: return [_clip.puck_at(time), _clip.spot_of(scorer, time) + Vector3.UP, net] if time > shot_at - 1.4 else [_clip.puck_at(time)], HIGH_VIEW)
	_set_pace(high, HIGH_PACE, slow_at, in_at)
	shots.append(high)

	# Then the one that fits this goal, unless something is in the way.
	var watch_net := func(time: float) -> Vector3:
		var puck := _clip.puck_at(minf(time, in_at + 0.1))
		return Vector3(puck.x, maxf(puck.y, 0.55), puck.z).lerp(_clip.spot_of(scorer, time) + Vector3.UP * 0.9, 0.35).lerp(net, smoothstep(shot_at - 0.7, in_at, time))
	var in_view := func(time: float) -> Array:
		var seen := [_clip.puck_at(time), net + Vector3(0, 0.5, 0.9), net - Vector3(0, 0.4, 0.9)]
		if time < shot_at + 0.2:
			seen.append(_clip.spot_of(scorer, time) + Vector3.UP * 1.7)
		return seen
	var from := maxf(maxf(shot_at - 1.1, in_at - 2.4), _clip.start())
	if kind == "one-timer":
		from = maxf(minf(float(story["pass_at"]) - 0.25, shot_at - 0.7), shot_at - 1.6)
	var best: Shot
	var highest := -INF
	for option: Array in _net_places(kind, way, scorer, shot_at):
		var place: Callable = option[1]
		var made := _film(option[0], from, in_at + 0.8, place, watch_net, 0.4, in_view, NET_VIEW)
		var score := _rate(made, func(time: float) -> Vector3: return _clip.puck_at(minf(time, in_at + 0.05)), shot_at - 0.4, in_at + 0.1) * 3.0
		score += _rate(made, func(time: float) -> Vector3: return _clip.spot_of(scorer, time) + Vector3.UP * 1.1, from, in_at) + float(option[2])
		if score > highest:
			highest = score
			best = made
	_set_pace(best, NET_PACE, slow_at, in_at)
	shots.append(best)

	# And a close-up: the scorer from the shot to his celebration, or the goalie when he had most to do with it.
	var who := goalie if goalie != 0 and kind in ["rebound", "breakaway"] and _clip.is_on_ice(goalie, in_at) else scorer
	var close := _close_up(who, maxf(maxf(shot_at - 0.6, in_at - 1.3), _clip.start()), minf(in_at + (1.2 if who == goalie else 2.0), _clip.end()), who == goalie)
	if close:
		_set_pace(close, CLOSE_PACE, slow_at, in_at)
		shots.append(close)
	_hurry(shots)
	return shots


## Cameras near the net that suit a kind of goal: [name, where it is at a time, how much it's liked].
func _net_places(kind: String, way: float, scorer: int, shot_at: float) -> Array:
	var shooter := _clip.spot_of(scorer, shot_at)
	var likes: Dictionary = {
		"breakaway": {"chase": 1.4, "behind": 0.9, "overhead": 0.2, "side": 0.3},
		"one-timer": {"side": 1.0, "behind": 0.9, "overhead": 0.5},
		"rebound": {"overhead": 1.1, "side": 0.7, "behind": 0.6},
		"point": {"behind": 1.2, "side": 0.4, "overhead": 0.2},
		"empty net": {"behind": 1.3, "side": 0.3},
	}.get(kind, {"behind": 1.0, "side": 0.8, "overhead": 0.4})
	var found := []
	var fixed := func(name: String, place: Vector3) -> void:
		found.append([name, func(_time: float) -> Vector3: return place, likes.get(name, 0.0)])
	for across: float in [-1.3, 0.0, 1.3]:
		fixed.call("behind", Vector3(way * (GOAL_LINE + 2.3), 3.3, across))
	fixed.call("overhead", Vector3(way * 22.6, 8.0, 0.0))
	for side: float in [-1.0, 1.0]:
		for x: float in [18.0, 22.0, 25.0]:
			var spot := MatchDirector.inside_rink(Vector2(way * x, side * 13.0), 0.7)
			fixed.call("side", Vector3(spot.x, 1.7, spot.y))
	if likes.has("chase"):
		# Follows him in, over everyone's heads.
		var goes := func(time: float) -> Vector3:
			var spot := _clip.spot_of(scorer, minf(time, shot_at))
			var back := Vector3(shooter.x - way * 6.0, 0, shooter.z * 1.5) - Vector3(way * GOAL_LINE, 0, 0)
			back = back.normalized() * 5.0
			var there := MatchDirector.inside_rink(Vector2(spot.x + back.x, spot.z + back.z), 0.7)
			return Vector3(there.x, 2.6, there.y)
		found.append(["chase", goes, likes["chase"]])
	return found


# --- Penalties ---

## `story` says what happened: { guilty, victim (ids), from, to, hit_at (times), is_mutual }. Returns null if it can't be seen from anywhere.
func foul(story: Dictionary) -> Shot:
	var guilty: int = story["guilty"]
	var victim: int = story["victim"]
	var hit_at: float = story["hit_at"]
	var from: float = story["from"]
	var to: float = story["to"]
	var middle := func(time: float) -> Vector3: return (_clip.spot_of(guilty, time) + _clip.spot_of(victim, time)) / 2.0 + Vector3.UP * 0.95
	var both := func(time: float) -> Array:
		var seen := []
		for id: int in [guilty, victim]:
			var spot := _clip.spot_of(id, time)
			seen.append(spot + Vector3.UP * 2.0)
			seen.append(spot)
		return seen
	var best: Shot
	var highest := -INF
	for place in _places_around():
		var at := func(_time: float) -> Vector3: return place
		var made := _film("foul", from, to, at, middle, 0.35, both, FOUL_VIEW)
		var spot: Vector3 = middle.call(hit_at)
		var distance := place.distance_to(spot)
		var score := -absf(distance - 10.0) * 0.06 - (2.0 if distance < 3.5 else 0.0)
		for id: int in [guilty, victim]:
			score += _rate(made, func(time: float) -> Vector3: return _clip.spot_of(id, time) + Vector3.UP * 1.1, hit_at - 0.7, hit_at + 0.8) * 2.0
		# Beside them rather than behind one of them.
		var line := _clip.spot_of(victim, hit_at) - _clip.spot_of(guilty, hit_at)
		line.y = 0.0
		var view := spot - place
		view.y = 0.0
		if line.length() > 0.2:
			score += 1.0 - absf(line.normalized().dot(view.normalized()))
		if score > highest:
			highest = score
			best = made
	if best == null or highest < 1.6:
		return null
	_set_pace(best, FOUL_PACE if not story["is_mutual"] else Vector2(0.7, 0.55), hit_at - 0.12, hit_at + 0.3)
	return best


# --- Close-ups ---

func _close_up(who: int, from: float, to: float, is_goalie: bool) -> Shot:
	var best: Shot
	var highest := -INF
	for place in _places_around():
		var at := func(_time: float) -> Vector3: return place
		var aim := func(time: float) -> Vector3: return _clip.spot_of(who, time) + Vector3.UP * (0.85 if is_goalie else 1.15)
		var made := _film("goalie" if is_goalie else "scorer", from, to, at, aim, 0.3, func(_time: float) -> Array: return [], Vector2(CLOSE_VIEW, CLOSE_VIEW))
		var score := _rate(made, aim, from, to) * 3.0
		var time := from
		var count := 0
		var facing := 0.0
		var nearest := INF
		var far := 0.0
		while time <= to:
			var spot := _clip.place_of(who, time)
			var gap := place - Vector3(spot.x, 0, spot.z)
			gap.y = 0.0
			facing += Vector3(-sin(spot.w), 0, -cos(spot.w)).dot(gap.normalized())
			nearest = minf(nearest, gap.length())
			far += gap.length()
			count += 1
			time += 0.2
		score += facing / count * 1.3 - absf(far / count - 9.0) * 0.06 - (4.0 if nearest < 3.0 else 0.0)
		if score > highest:
			highest = score
			best = made
	if best == null or highest < 1.0:
		return null
	best.is_close = true
	return best


## Just inside the glass all around, except by the benches, and a few rows up on the near side.
func _places_around() -> Array[Vector3]:
	var all: Array[Vector3] = []
	for x: float in [-24.0, -19.0, -13.0, -7.0, 0.0, 7.0, 13.0, 19.0, 24.0]:
		for side: float in [1.0, -1.0]:
			if side < 0.0 and absf(x) < 12.5:
				continue
			var spot := MatchDirector.inside_rink(Vector2(x, side * 13.0), 0.6)
			all.append(Vector3(spot.x, 1.75, spot.y))
			all.append(Vector3(spot.x, 3.4, spot.y))
	for z: float in [-5.0, 5.0]:
		for end: float in [-29.7, 29.7]:
			all.append(Vector3(end, 1.75, z))
			all.append(Vector3(end, 3.4, z))
	return all


# --- Filming ---

func _set_pace(shot: Shot, pace: Vector2, slow_from: float, slow_to: float) -> void:
	shot.pace = pace
	shot.slow_from = slow_from
	shot.slow_to = slow_to


func _hurry(shots: Array[Shot]) -> void:
	var total := 0.0
	for shot in shots:
		total += shot.length()
	for shot in shots:
		# Never faster than life.
		shot.pace = (shot.pace * maxf(total / LONGEST, 1.0)).min(Vector2(0.95, 0.95))


## Works out where a camera is, where it looks and how far it zooms, for every moment, and evens it all out.
## `in_view` are the points that should stay in the picture, as far as `view`, the smallest and largest one, allows.
func _film(title: String, from: float, to: float, place: Callable, aim: Callable, calm: float, in_view: Callable, view: Vector2) -> Shot:
	var shot := Shot.new()
	shot.title = title
	shot.starts = from
	shot.ends = maxf(minf(to, _clip.end()), from + 0.2)
	var around := ceili(calm / STEP)
	var count := ceili((shot.ends - from) / STEP) + 1
	var places := PackedVector3Array()
	var aims := PackedVector3Array()
	for i in range(-around, count + around):
		places.append(place.call(from + i * STEP))
		aims.append(aim.call(from + i * STEP))
	shot.places = _even(places, around)
	shot.aims = _even(aims, around)
	var heights := PackedFloat32Array()
	for i in count:
		var time := from + i * STEP
		var eye := shot.places[i]
		var look := (shot.aims[i] - eye)
		var distance := look.length()
		look /= distance
		var right := look.cross(Vector3.UP).normalized()
		var up := right.cross(look)
		var tall := 0.0
		for point: Vector3 in in_view.call(time):
			var gap := point - eye
			var scale := distance / maxf(gap.dot(look), 0.5)
			# The score box takes the top of the picture.
			var high := gap.dot(up)
			high *= 1.3 if high > 0.0 else -1.0
			tall = maxf(tall, maxf(high, absf(gap.dot(right)) / WIDE) * scale * 2.0)
		heights.append(clampf(tall * 1.18, view.x, view.y))
	# Zooms out in time rather than on average.
	var eased := PackedFloat32Array()
	for i in count:
		var total := 0.0
		var most := 0.0
		for j in range(i - around * 2, i + around * 2 + 1):
			var height := heights[clampi(j, 0, count - 1)]
			total += height
			most = maxf(most, height)
		eased.append((total / (around * 4 + 1) + most) / 2.0)
	for i in count:
		var total := 0.0
		for j in range(i - around, i + around + 1):
			total += eased[clampi(j, 0, count - 1)]
		shot.heights.append(total / (around * 2 + 1))
	return shot


## A moving average, with more weight in the middle.
func _even(points: PackedVector3Array, around: int) -> PackedVector3Array:
	var found := PackedVector3Array()
	for i in range(around, points.size() - around):
		var total := Vector3.ZERO
		var weights := 0.0
		for j in range(-around, around + 1):
			var weight := around + 1.0 - absi(j)
			total += points[i + j] * weight
			weights += weight
		found.append(total / weights)
	return found


# --- What a camera sees ---

## The share of the time that a point is in the picture with nobody in front of it, less when the camera is somewhere it
## can't be.
func _rate(shot: Shot, point: Callable, from: float, to: float) -> float:
	var seen := 0.0
	var count := 0
	var time := maxf(from, shot.starts)
	while time <= minf(to, shot.ends) + 0.001:
		count += 1
		if not is_safe(shot.place_at(time), time):
			seen -= 2.0
		elif sees(shot, point.call(time), time):
			seen += 1.0
		time += 0.1
	return seen / maxi(count, 1)


## Whether a point is in the picture and nobody hides it.
func sees(shot: Shot, point: Vector3, time: float) -> bool:
	var eye := shot.place_at(time)
	var look := (shot.aim_at(time) - eye).normalized()
	var gap := point - eye
	var depth := gap.dot(look)
	if depth < 0.3:
		return false
	var right := look.cross(Vector3.UP).normalized()
	var half := tan(deg_to_rad(shot.fov_at(time) / 2.0)) * depth
	if absf(gap.dot(right.cross(look))) > half or absf(gap.dot(right)) > half * 1.7:
		return false
	return not _is_hidden(eye, point, time)


## Someone stands between the camera and a point.
func _is_hidden(eye: Vector3, point: Vector3, time: float) -> bool:
	var flat := Vector2(point.x - eye.x, point.z - eye.z)
	var length := maxf(flat.length(), 0.01)
	var way := flat / length
	for spot in _on_ice(time):
		var gap := Vector2(spot.x - eye.x, spot.z - eye.z)
		var along := gap.dot(way)
		if along < 0.2 or along > length - 0.45:
			continue
		if absf(gap.cross(way)) < 0.32 and lerpf(eye.y, point.y, along / length) < 1.75:
			return true
	return false


## Whether a camera can be here: inside the glass or up in the stands, and not in a net or in somebody's way.
func is_safe(eye: Vector3, time: float) -> bool:
	if eye.z < MatchDirector.HALF_WIDTH + 1.0:
		var spot := Vector2(eye.x, eye.z)
		if not MatchDirector.inside_rink(spot, 0.45).is_equal_approx(spot):
			return false
	if eye.y < 1.6 and absf(absf(eye.x) - GOAL_LINE - 0.5) < 0.9 and absf(eye.z) < 1.3:
		return false
	if eye.y < 2.3:
		for spot in _on_ice(time):
			if Vector2(spot.x - eye.x, spot.z - eye.z).length() < 1.3:
				return false
	return true


func _on_ice(time: float) -> PackedVector3Array:
	var moment := roundi(time * 10.0)
	if not _crowds.has(moment):
		var crowd := PackedVector3Array()
		for id: int in _clip.players():
			if _clip.is_on_ice(id, time):
				crowd.append(_clip.spot_of(id, time))
		_crowds[moment] = crowd
	return _crowds[moment]
