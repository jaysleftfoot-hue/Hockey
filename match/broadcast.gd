class_name Broadcast
extends RefCounted
## The TV director. During play one camera high in the stands turns and zooms to follow the puck, like the main camera of
## a real broadcast. When play stops it cuts to close-ups from cameras around the boards, as suggested by Stoppage.

## How much of the ice the picture is tall at the puck, in metres, during play and between whistles.
const PLAY_HEIGHT := 11.8
const REST_HEIGHT := 10.4
const END_HEIGHT := 7.0
## The main camera never aims closer to the end boards than this.
const LIMIT := Vector2(22.5, 4.0)
const ICE_FOV := 42.0
## Cuts are skipped at faster speeds, where they would only flash by.
const MAX_SPEED := 2
## Shortest time to stay with a close-up, in seconds of real time, and the time to be back in the wide view before a faceoff.
const SHORTEST_CUT := 1.4
const BACK_BEFORE := 1.5
const FOLLOW_DELAY := 0.35
## The operator first makes out where the play is going, and then turns the camera there. Both take a moment, in seconds.
const READ_DELAY := 0.45
const PAN_DELAY := 0.35
## He sees a pass or a shot coming, so what he follows is this far ahead of the puck, in seconds.
const FORESIGHT := 0.5
## How much of what his own delay costs he makes up for.
const CATCH_UP := 0.3
## How far ahead the camera looks, in seconds of the way the play is moving, and at most in metres.
const LEAD_TIME := 0.25
const MOST_LEAD := 2.6
## How far the puck may be to the side of where he aims before he zooms out, in metres.
const ROOM_BESIDE := 5.0

var camera: Camera3D
## Where the main camera stands.
var place := Vector3(0, 12.0, 30.0)
var ice_level := false
## The player being shown close up, by id, or 0 in the wide view.
var showing := 0

var _aim := Vector2.ZERO
var _aim_speed := Vector2.ZERO
## Where the operator makes out the play to be, and how fast it moves.
var _play := Vector2.ZERO
var _play_speed := Vector2.ZERO
var _height := PLAY_HEIGHT
var _height_speed := 0.0
var _period := 0
var _was_close := false
var _shot := {}
var _stoppage: Stoppage
var _next_shot := 0
var _shot_began := 0.0
var _shot_from := Vector3.ZERO
var _shot_aim := Vector3.ZERO
var _shot_speed := Vector3.ZERO
var _focus := CameraAttributesPractical.new()


func _init(from: Camera3D, stands_at: Vector3) -> void:
	camera = from
	place = stands_at
	_focus.dof_blur_far_transition = 5.0
	_focus.dof_blur_amount = 0.09


func is_close() -> bool:
	return showing != 0


## Points the camera for this frame. `figures` are the SkaterFigures by player id, and `rate` is how much faster than life the match runs.
func update(sim: MatchDirector, figures: Dictionary, delta: float, rate: float, ahead := 0.0) -> void:
	_follow(sim, ahead, delta, maxf(rate, 1.0))
	_choose_shot(sim, figures, rate)
	if showing != 0:
		_show_player(figures, delta, rate)
	elif ice_level:
		camera.fov = ICE_FOV
		camera.look_at_from_position(Vector3(clampf(_aim.x, -24.0, 24.0) * 0.92, 3.1, 12.2), Vector3(_aim.x, 0.8, clampf(_aim.y, -9.0, 5.0)))
	else:
		var target := Vector3(_aim.x, 0.4, _aim.y * 0.4 - 0.8 + maxf(_aim.y - 5.0, 0.0) * 0.4)
		camera.fov = rad_to_deg(2.0 * atan(_height / 2.0 / place.distance_to(target)))
		camera.look_at_from_position(place, target)
	camera.attributes = _focus if showing != 0 else null
	_focus.dof_blur_far_enabled = showing != 0


## Keeps the play in the picture, with more ice ahead of it than behind.
func _follow(sim: MatchDirector, ahead: float, delta: float, rate: float) -> void:
	# Smooth in real time, but a little quicker and showing more of the ice when the match runs faster.
	var hurry := pow(rate, 0.25)
	var moved: Array = _ease(_play, _play_speed, sim.puck_soon(ahead, FORESIGHT), READ_DELAY / hurry, delta)
	_play = moved[0]
	_play_speed = moved[1]
	# Part of what his eyes and hands take is made up for, and the lead comes on top.
	var behind := (_play_speed * (READ_DELAY + PAN_DELAY) * CATCH_UP / hurry).limit_length(9.0)
	var lead := clampf(_play_speed.x / rate * LEAD_TIME, -MOST_LEAD, MOST_LEAD)
	var target := _play + Vector2(behind.x + lead, behind.y * 0.5)
	var delay := PAN_DELAY
	# When the play gets away from him he shows more of the ice.
	var height := PLAY_HEIGHT + clampf(absf(sim.puck.x - _aim.x) - ROOM_BESIDE, 0.0, 3.0) * 1.2
	if sim.stoppage:
		# No hurry: the picture drifts with what's going on and closes in a little.
		target = sim.stoppage.interest
		if sim.phase == MatchDirector.Phase.LINE_UP and (sim.stoppage.saluting < 0 or sim.time_to_faceoff() < 3.5):
			target = sim.faceoff_spot
		delay = 1.1
		height = REST_HEIGHT if not sim.is_finished() else END_HEIGHT
	# The near corners are closer to the camera, so it has to turn further for them.
	var limit := Vector2(LIMIT.x + clampf(target.y, 0.0, 10.0) * 0.4, LIMIT.y * 3.0)
	target = target.clamp(-limit, limit)
	if _period != sim.period:
		_period = sim.period
		_aim = target
		_aim_speed = Vector2.ZERO
		_play = target
		_play_speed = Vector2.ZERO
	delay /= hurry
	height *= pow(rate, 0.16)
	moved = _ease(_aim, _aim_speed, target, delay, delta)
	_aim = moved[0]
	_aim_speed = moved[1]
	moved = _ease(_height, _height_speed, height, (1.3 if sim.stoppage else 0.8) / hurry, delta)
	_height = moved[0]
	_height_speed = moved[1]


## Moves a value towards a target without ever jerking or overshooting. Returns the value and its speed.
static func _ease(from: Variant, speed: Variant, to: Variant, delay: float, delta: float) -> Array:
	var stiffness := 2.0 / delay
	var fade := exp(-stiffness * delta)
	var gap: Variant = from - to
	var step: Variant = (speed + gap * stiffness) * delta
	return [to + (gap + step) * fade, (speed - step * stiffness) * fade]


# --- Close-ups ---

## Cuts between the wide view and the close-ups. Each cut lasts long enough to take in, and there are none during play.
func _choose_shot(sim: MatchDirector, figures: Dictionary, rate: float) -> void:
	if _stoppage != sim.stoppage:
		_stoppage = sim.stoppage
		_next_shot = 0
		_end_shot()
	if _stoppage == null or sim.is_finished():
		return
	if rate > MAX_SPEED or (sim.phase == MatchDirector.Phase.LINE_UP and sim.time_to_faceoff() < BACK_BEFORE):
		_end_shot()
		return
	# Straight on to the next close-up if it's nearly time, rather than a flash of the wide view.
	var early := 0.0
	var before := _shot
	if not _shot.is_empty():
		early = SHORTEST_CUT * rate
		if _stoppage.time < float(_shot["until"]) and not _lost_him(figures, rate):
			return
		_end_shot()
	if rate <= 0.0:
		return
	while _next_shot < _stoppage.shots.size():
		var shot := _stoppage.shots[_next_shot]
		if _stoppage.time < float(shot["from"]) - early:
			break
		_next_shot += 1
		var until: float = shot["until"]
		if until - _stoppage.time < 0.5:
			continue
		# In a faster match he's shown for longer, or it would only flash by.
		until = maxf(until, _stoppage.time + SHORTEST_CUT * rate)
		if _fits(sim, until - _stoppage.time, rate) and not (figures[shot["who"]] as SkaterFigure).is_resting():
			_start_shot(shot.merged({"until": until}, true), figures, before)
			return
	# At the penalised player, once he has sat down.
	if sim.sent_off and sim.phase == MatchDirector.Phase.LINE_UP and _next_shot <= _stoppage.shots.size():
		var figure: SkaterFigure = figures[sim.sent_off.id]
		var left := sim.time_to_faceoff() - BACK_BEFORE
		if figure.is_resting() and figure.is_seated() and _fits(sim, minf(left, 3.0), rate):
			_next_shot = _stoppage.shots.size() + 1
			_start_shot({"who": sim.sent_off.id, "until": _stoppage.time + 3.0, "wide": false, "box": true}, figures)


func _fits(sim: MatchDirector, seconds: float, rate: float) -> bool:
	if sim.phase == MatchDirector.Phase.LINE_UP:
		seconds = minf(seconds, sim.time_to_faceoff() - BACK_BEFORE)
	return seconds / rate >= SHORTEST_CUT - 0.01


## He has gone off, is about to skate past the camera, or someone stands in front of it.
func _lost_him(figures: Dictionary, rate: float) -> bool:
	var figure: SkaterFigure = figures[showing]
	if not figure.visible:
		return true
	if _shot.has("box") or _stoppage.time - _shot_began < rate:
		return false
	var gap := figure.position - _shot_from
	gap.y = 0.0
	var distance := gap.length()
	if distance < 4.5:
		return true
	for other: SkaterFigure in figures.values():
		var along := (other.position - _shot_from).dot(gap / distance)
		if other != figure and not other.is_resting() and along > 0.0 and along < distance * 0.6 and _shot_from.y < 3.0:
			var aside := other.position - _shot_from - gap / distance * along
			if Vector2(aside.x, aside.z).length() < 0.5:
				return true
	return false


func _end_shot() -> void:
	_shot = {}
	showing = 0


## `before` is the close-up this one follows directly. If it would show the same player from the same camera, that shot
## simply goes on: changing only the zoom would look like a jerk.
func _start_shot(shot: Dictionary, figures: Dictionary, before := {}) -> void:
	var aim := _shot_aim
	var speed := _shot_speed
	var from := _shot_from
	_shot = shot
	showing = shot["who"]
	_shot_began = _stoppage.time
	var figure: SkaterFigure = figures[showing]
	_shot_aim = _aim_at(figure)
	_shot_speed = Vector3.ZERO
	if shot.has("box"):
		# Through the glass at the player who has just sat down.
		_shot_from = Vector3(figure.position.x * 0.75, 1.75, figure.position.z - 4.6)
	else:
		_shot_from = _best_place(figure, figures, shot)
		if not before.is_empty() and before["who"] == showing and _shot_from == from:
			_shot = before.merged({"until": shot["until"]}, true)
			_shot_aim = aim
			_shot_speed = speed


func _aim_at(figure: SkaterFigure) -> Vector3:
	return figure.position + Vector3.UP * (1.05 if _shot["wide"] or _shot.has("box") else figure.eye_height() - 0.38)


func _show_player(figures: Dictionary, delta: float, rate: float) -> void:
	var figure: SkaterFigure = figures[showing]
	# Leads him by as much as it lags behind, so he stays in the middle.
	var moved := _ease(_shot_aim, _shot_speed, _aim_at(figure) + figure.velocity() * rate * FOLLOW_DELAY, FOLLOW_DELAY, delta)
	_shot_aim = moved[0]
	_shot_speed = moved[1]
	var distance := _shot_from.distance_to(_shot_aim)
	var height := 2.5 if _shot.has("box") else (3.3 if _shot["wide"] else 1.75)
	camera.fov = clampf(rad_to_deg(2.0 * atan(height / 2.0 / distance)), 5.0, 45.0)
	camera.look_at_from_position(_shot_from, _shot_aim)
	_focus.dof_blur_far_distance = distance + 1.6


## The camera by the boards with the best view of a player: his face, nobody in the way, and not too far off.
func _best_place(figure: SkaterFigure, figures: Dictionary, shot: Dictionary) -> Vector3:
	var best := Vector3.ZERO
	var highest := -INF
	var wide: bool = shot["wide"]
	var facing: Vector2 = shot["facing"]
	var ahead := Vector3(facing.x, 0, facing.y) if facing != Vector2.ZERO else -figure.basis.z
	for spot in _places():
		if shot.has("high") and spot.y < 3.0:
			continue
		var flat := spot - figure.position
		flat.y = 0.0
		var distance := flat.length()
		var way := flat / maxf(distance, 0.1)
		var score := ahead.dot(way) * (0.8 if wide else 1.6) - absf(distance - 10.0) * 0.07 - (4.0 if distance < 4.0 else 0.0)
		for other: SkaterFigure in figures.values():
			if other == figure or other.is_resting():
				continue
			# Where he is, and where he'll be in a moment.
			for seconds: float in [0.0, 1.0]:
				var gap := other.position + other.velocity() * seconds - figure.position
				var along := gap.dot(way)
				if along > (1.6 if wide else 0.3) and along < distance + 1.0 and (gap - way * along).length() < 0.9 and (spot.y < 3.0 or along < distance * 0.5):
					score -= 1.0
				if spot.y < 3.0 and (gap - flat).length() < 2.5:
					score -= 1.0
		for net: float in [-27.8, 27.8]:
			var gap := Vector3(net, 0, 0) - figure.position
			var along := gap.dot(way)
			if along > 0.0 and along < distance and (gap - way * along).length() < 1.4:
				score -= 1.0
		if score > highest:
			highest = score
			best = spot
	return best


## Just inside the glass, all around except in front of the benches, and a few rows up on the near side.
func _places() -> Array[Vector3]:
	var all: Array[Vector3] = []
	for x: float in [-19.0, -13.0, -7.0, 0.0, 7.0, 13.0, 19.0]:
		all.append(Vector3(x, 1.75, 12.5))
		all.append(Vector3(x, 4.6, 15.0))
		if absf(x) > 12.0:
			all.append(Vector3(x, 1.75, -12.5))
	for z: float in [-5.0, 5.0]:
		all.append(Vector3(-29.8, 1.75, z))
		all.append(Vector3(29.8, 1.75, z))
	return all
