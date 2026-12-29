class_name Officials
extends RefCounted
## Where the two referees and two linesmen skate and what they signal. They only watch: nothing here changes the game, draws
## from its random numbers or tells a player anything, so a game plays out the same with or without them.
##
## Each referee has an end. He waits deep in it when the puck is there and trails the play when it isn't. Each linesman has a
## blue line. They swap lines at faceoffs, so that whoever drops the puck can back out into the neutral zone afterwards.

const STEP := MatchDirector.STEP
## A fit official skates like an ordinary player, in no hurry most of the time.
const RATING := 66.0
const PACE := 8.0
const CALM := 4.6
## The most a hockey stop takes off, in m/s².
const HARDEST := 11.0
## Along the ice, from where the puck is to where he wants to be. Both count from centre ice towards his own end.
const REFEREE_PATH: Array[Vector2] = [Vector2(-27, -5.5), Vector2(-8, -1.5), Vector2(0, 6), Vector2(8, 15.5), Vector2(16, 26.6), Vector2(30, 27.2)]
const LINESMAN_PATH: Array[Vector2] = [Vector2(-27, -1.0), Vector2(-8, 2.5), Vector2(0, 8.8), Vector2(8, 7.5), Vector2(30, 7.2)]
## Where else he could stand when players or the puck come his way: along the ice towards his own end, and in from the boards.
const WAYS_OUT: Array[Vector2] = [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(5, 0), Vector2(-5, 0), Vector2(0, 2.2), Vector2(2.5, 2.5), Vector2(-2.5, 2.5), Vector2(-4.5, 4.5), Vector2(0, 5)]
## How far behind the dot he stands with the puck, and when before the drop he steps in and bends down.
const OVER_DOT := 0.80
const STEP_IN := 2.5
const BEND_DOWN := 1.6
## In front of the penalty boxes, where calls are reported.
const BOOTH := Vector2(0.0, 9.9)
## The signal for each foul.
const FOULS := {
	"tripping": "tripping", "hooking": "hooking", "holding": "holding", "slashing": "slashing", "interference": "interference",
	"high-sticking": "high_sticking", "roughing": "roughing", "cross-checking": "cross_checking",
}


## A referee or linesman. `mood` is the signal he's giving, for the view to act out.
class Official extends MatchDirector.Skater:
	var is_referee := false
	## The end or blue line that is his, and the side of the ice he keeps to: -1 or 1.
	var end := 1.0
	var across := 1.0
	var duties: Array[Duty] = []
	## Which of the WAYS_OUT he's taking, and when he thinks about it again.
	var way_out := 0
	var thinks := 0.0
	var is_backward := false
	## The velocity he's working towards.
	var wish := Vector2.ZERO


## Something to do while play is stopped, between two times after the whistle.
class Duty:
	var from := 0.0
	var until := 0.0
	var mood := ""
	## Where to go, or infinite to glide to a stop. Next to `beside` if that is set.
	var spot := Vector2.INF
	var beside: MatchDirector.Skater
	## What he turns to.
	var look := Vector2.INF


## The two referees and then the two linesmen.
var crew: Array[Official] = []
## Who drops the puck at the next faceoff, or null.
var dropper: Official

var _phase := MatchDirector.Phase.FINISHED
var _period := 0
## Seconds since the whistle.
var _time := 0.0
## The puck as they follow it, a little behind the real one and without its zigzags.
var _puck := Vector2.ZERO
var _arm_up: Official


func _init() -> void:
	for i in 4:
		var official := Official.new()
		official.is_referee = i < 2
		official.end = -1.0 if i % 2 == 0 else 1.0
		official.across = official.end if i < 2 else -official.end
		# Neither home nor away.
		official.side = 2
		official.role = "official"
		crew.append(official)


## Puts everyone in place at once, for the start of a period or after skipping ahead.
func place(sim: MatchDirector) -> void:
	_puck = sim.puck
	_phase = sim.phase
	_period = sim.period
	_time = 0.0
	_arm_up = null
	dropper = null
	for official in crew:
		official.duties.clear()
		official.mood = ""
		official.vel = Vector2.ZERO
		official.spin = 0.0
	if sim.phase == MatchDirector.Phase.LINE_UP:
		_choose_dropper(sim)
	for official in crew:
		official.way_out = 0
		official.place(_drop_place(sim, OVER_DOT) if official == dropper else _post(official))
		official.facing = official.pos.direction_to(_puck) if official.pos.distance_to(_puck) > 0.5 else Vector2.RIGHT


## Call after every step of the game.
func step(sim: MatchDirector) -> void:
	if sim.period != _period:
		place(sim)
	if sim.phase != _phase:
		_change_phase(sim)
	_time += STEP
	_puck = _puck.lerp(sim.puck + sim.puck_vel.limit_length(9.0) * 0.35, 1.0 - exp(-3.0 * STEP))
	var is_playing := sim.phase == MatchDirector.Phase.PLAY
	if is_playing:
		_watch_icing(sim)
	for official in crew:
		official.was = official.pos
		official.was_vel = official.vel
		if is_playing:
			_follow(official, sim)
		elif official == dropper and official.duties.is_empty():
			_conduct(official, sim)
		else:
			_attend(official, sim)


## What a view needs to show this step again later.
func record() -> Array:
	var all: Array = [crew.find(dropper)]
	for official in crew:
		all.append([official.pos, official.was, official.vel, official.was_vel, official.facing, official.spin, official.mood, official.gaze])
	return all


func restore(step_record: Array) -> void:
	dropper = null if step_record[0] < 0 else crew[step_record[0]]
	for i in crew.size():
		var official := crew[i]
		var kept: Array = step_record[i + 1]
		official.pos = kept[0]
		official.was = kept[1]
		official.vel = kept[2]
		official.was_vel = kept[3]
		official.facing = kept[4]
		official.spin = kept[5]
		official.mood = kept[6]
		official.gaze = kept[7]


# --- What to do ---

func _change_phase(sim: MatchDirector) -> void:
	_phase = sim.phase
	match sim.phase:
		MatchDirector.Phase.WHISTLE:
			_time = 0.0
			_plan(sim)
		MatchDirector.Phase.PLAY:
			dropper = null
			for official in crew:
				official.duties.clear()
				official.mood = ""
				official.thinks = 0.0
		MatchDirector.Phase.FINISHED:
			_gather(0.5)


## The back linesman's arm goes up as soon as the puck is on its way down the ice.
func _watch_icing(sim: MatchDirector) -> void:
	if sim._sent_early and _arm_up == null:
		var way := signf(sim.puck_vel.x)
		_arm_up = crew[2] if crew[2].pos.x * way < crew[3].pos.x * way else crew[3]
	elif not sim._sent_early:
		_arm_up = null
	for official in crew:
		official.mood = "arm_up" if official == _arm_up else ""


func _plan(sim: MatchDirector) -> void:
	var found := {}
	for play: Dictionary in sim._stop["plays"]:
		if not found.has(play["play"]):
			found[play["play"]] = play
	for official in crew:
		official.duties.clear()
		official.mood = ""
	var lead := _nearest(crew.slice(0, 2), sim.puck)
	if found.has("goal"):
		var net := Vector2(sim.attack_direction(found["goal"]["side"]) * MatchDirector.GOAL_LINE, 0)
		lead = _nearest(crew.slice(0, 2), net)
		_signal(lead, 0.15, 2.4, "point_net", net)
		_report(lead, 2.9, "")
	elif found.has("penalty") or found.has("fight"):
		_plan_penalty(sim, found["fight"] if found.has("fight") else found["penalty"], found.has("fight"))
	elif found.has("icing"):
		var back := _arm_up if _arm_up else _furthest(crew.slice(2), sim.puck)
		var front := crew[2] if back == crew[3] else crew[3]
		_signal(front, 0.1, 1.3, "blow", sim.puck)
		_signal(back, 0.0, 1.9, "arm_up", sim.puck)
	elif found.has("offside"):
		var line := Vector2(signf(sim.puck.x) * MatchDirector.BLUE_LINE, 0)
		var judge := _nearest(crew.slice(2), line)
		_signal(judge, 0.05, 1.1, "blow", sim.puck)
		# Along the blue line, to the other side of the ice.
		_signal(judge, 1.2, 2.6, "point", Vector2(line.x, -signf(judge.pos.y) * MatchDirector.HALF_WIDTH))
	else:
		_signal(lead, 0.1, 1.2, "blow", sim.puck)
	_arm_up = null
	if (sim._stop["faceoff"] as Dictionary).is_empty():
		_gather(2.0)
	else:
		_choose_dropper(sim)


func _plan_penalty(sim: MatchDirector, play: Dictionary, is_fight: bool) -> void:
	var guilty := sim.skater_for(play["player"])
	var spot := guilty.pos if guilty else sim.puck
	var caller := _nearest(crew.slice(0, 2), spot)
	var shown: String = "roughing" if is_fight else FOULS.get(play.get("foul", ""), "hooking")
	_signal(caller, 0.05, 1.5, "call", spot)
	if not is_fight:
		_signal(caller, 1.6, 3.2, shown, spot)
	_report(caller, 3.3, shown)
	if guilty:
		# A linesman sees him to the box.
		var escort := _nearest(crew.slice(2), spot)
		var walk := _signal(escort, 0.8, 7.0, "", Vector2.INF)
		walk.beside = guilty


func _signal(official: Official, from: float, until: float, mood: String, look: Vector2) -> Duty:
	var duty := Duty.new()
	duty.from = from
	duty.until = until
	duty.mood = mood
	duty.look = look
	official.duties.append(duty)
	return duty


## Over to the penalty boxes, to tell the scorekeeper. The signal is given there once more.
func _report(official: Official, from: float, mood: String) -> void:
	var there := from + official.pos.distance_to(BOOTH) / CALM + 0.9
	_signal(official, from, there, "", BOOTH + Vector2(0, 4)).spot = BOOTH
	_signal(official, there, there + (1.9 if mood != "" else 1.4), mood if mood != "" else "hips", BOOTH + Vector2(0, 4)).spot = BOOTH


## The period is over: they meet in front of the boxes.
func _gather(from: float) -> void:
	for i in crew.size():
		var spot := BOOTH + Vector2([-0.8, 0.8, -2.1, 2.1][i], [0.0, 0.0, -0.9, -0.9][i])
		_signal(crew[i], from + 0.35 * i, INF, "hips" if i % 3 == 0 else "", BOOTH + Vector2(0, -3)).spot = spot


func _choose_dropper(sim: MatchDirector) -> void:
	var spot := sim.faceoff_spot
	var end := signf(spot.x) if spot.x != 0.0 else (1.0 if (sim.period + sim.goals[0] + sim.goals[1]) % 2 else -1.0)
	# In from the boards, or from the benches' side at centre ice.
	var from := signf(spot.y) if spot.y != 0.0 else -1.0
	var free := crew.slice(2).filter(func(official: Official) -> bool: return official.duties.is_empty() or official.duties[-1].beside == null)
	# Whoever can be there first.
	free.sort_custom(func(a: Official, b: Official) -> bool: return _time_to(a, spot) < _time_to(b, spot))
	dropper = free[0]
	for official in crew:
		if official.is_referee:
			official.across = -from * official.end * end
		else:
			official.end = -end if official == dropper else end
			official.across = from if official == dropper else -from
		official.way_out = 0


func _time_to(official: Official, spot: Vector2) -> float:
	return official.pos.distance_to(spot) / CALM + (0.0 if official.duties.is_empty() else official.duties[-1].until)


func _nearest(group: Array, spot: Vector2) -> Official:
	var best: Official = group[0]
	for official: Official in group:
		if official.pos.distance_squared_to(spot) < best.pos.distance_squared_to(spot):
			best = official
	return best


func _furthest(group: Array, spot: Vector2) -> Official:
	return group[0] if _nearest(group, spot) == group[1] else group[1]


# --- Where to be ---

## Where he belongs with the puck where it is now, near the boards.
func _post(official: Official) -> Vector2:
	var along := _along(REFEREE_PATH if official.is_referee else LINESMAN_PATH, _puck.x * official.end)
	var out := 11.7
	if official.is_referee:
		out = lerpf(10.6, 8.6, smoothstep(14.0, 26.0, along))
	return MatchDirector.inside_rink(Vector2(along * official.end, out * official.across), 0.9)


func _along(path: Array[Vector2], puck: float) -> float:
	for i in range(1, path.size()):
		if puck < path[i].x:
			return remap(maxf(puck, path[i - 1].x), path[i - 1].x, path[i].x, path[i - 1].y, path[i].y)
	return path[-1].y


func _way_out(official: Official, post: Vector2, number: int) -> Vector2:
	var way := WAYS_OUT[number]
	return MatchDirector.outside_nets(MatchDirector.inside_rink(post + Vector2(way.x * official.end, -way.y * official.across), 0.8), 2.0)


## Moves to the best place nearby that's clear of players, the puck and the other officials.
func _follow(official: Official, sim: MatchDirector) -> void:
	var post := _post(official)
	official.thinks -= STEP
	if official.thinks <= 0.0:
		official.thinks = 0.25
		var best := INF
		var choice := 0
		for i in WAYS_OUT.size():
			var cost := _crowding(official, _way_out(official, post, i), sim) + WAYS_OUT[i].length() * 0.35 - (0.7 if i == official.way_out else 0.0)
			if cost < best:
				best = cost
				choice = i
		official.way_out = choice
	_skate(official, _way_out(official, post, official.way_out), PACE, sim)
	_look_at(official, sim.puck)


func _crowding(official: Official, spot: Vector2, sim: MatchDirector) -> float:
	var crowd := maxf(3.4 - Geometry2D.get_closest_point_to_segment(spot, sim.puck, sim.puck + sim.puck_vel * 0.6).distance_to(spot), 0.0) * 2.0
	for skater in sim.skaters:
		crowd += maxf(2.8 - spot.distance_to(skater.pos + skater.vel * 0.6), 0.0) * 1.4
	for other in crew:
		if other != official:
			crowd += maxf(3.0 - spot.distance_to(other.pos), 0.0)
	return crowd


## Does his duties one after the other, and then takes his place for the faceoff.
func _attend(official: Official, sim: MatchDirector) -> void:
	while not official.duties.is_empty() and _time >= official.duties[0].until:
		official.duties.pop_front()
	var is_due := official == dropper and _until_drop(sim) < official.pos.distance_to(sim.faceoff_spot) / 5.0 + STEP_IN + 1.0
	if is_due and not official.duties.is_empty():
		# Time to go. An arm that's up can stay up on the way.
		official.mood = "arm_up" if official.duties[0].mood == "arm_up" else ""
		_skate(official, _drop_place(sim, 1.9), 6.5, sim)
		_look_at(official, sim.faceoff_spot)
		return
	official.mood = ""
	official.gaze = Vector3(sim.puck.x, 0.5, sim.puck.y)
	if official.duties.is_empty() or _time < official.duties[0].from:
		if official.duties.is_empty():
			_skate(official, _post(official), CALM, sim)
		else:
			_skate(official, Vector2.INF, 0.0, sim)
		_look_at(official, sim.faceoff_spot if official.duties.is_empty() else sim.puck)
		return
	var duty := official.duties[0]
	if duty.beside:
		if not duty.beside in sim.skaters or _until_drop(sim) < 3.0:
			official.duties.pop_front()
			return
		# On the inside of him, a step behind.
		var way := duty.beside.vel.normalized()
		var side := Vector2(0, -1.45) if absf(way.x) > 0.5 else Vector2(-signf(duty.beside.pos.x) * 1.45, 0)
		var target := duty.beside.pos + side - way * 0.4
		target.y = minf(target.y, 11.0)
		_skate(official, target + duty.beside.vel * 0.5, 6.0, sim, duty.beside)
		_look_at(official, duty.beside.pos)
		return
	var is_there := duty.spot == Vector2.INF or official.pos.distance_to(duty.spot) < 1.0
	_skate(official, duty.spot, CALM, sim)
	if is_there:
		official.mood = duty.mood
		if duty.mood in ["blow", "call"]:
			# The whistle is at his lips.
			official.gaze = Vector3.INF
	_look_at(official, duty.look, is_there)


## Brings the puck to the dot, waits a step away while everyone lines up, then bends down and drops it.
func _conduct(official: Official, sim: MatchDirector) -> void:
	var left := _until_drop(sim)
	var spot := _drop_place(sim, OVER_DOT if left < STEP_IN else 1.9)
	var distance := official.pos.distance_to(spot)
	# There before the players close the way in.
	var pace := clampf(distance / maxf(left - STEP_IN - 1.5, 0.6), 5.2, PACE)
	official.mood = "over_dot" if left < BEND_DOWN and distance < 0.35 else ""
	official.wish = Vector2.ZERO
	official.gaze = Vector3(sim.faceoff_spot.x, 0.6 if official.mood != "" else 1.4, sim.faceoff_spot.y)
	if distance < 3.6:
		# The last steps, straight to it.
		official.vel = official.vel.move_toward(((spot - official.pos) * 2.4).limit_length(3.0), 7.0 * STEP)
		official.pos += official.vel * STEP
	else:
		_skate(official, spot, pace, sim)
	_look_at(official, sim.faceoff_spot, distance < 1.6)


func _until_drop(sim: MatchDirector) -> float:
	return sim.time_to_faceoff() if sim.phase == MatchDirector.Phase.LINE_UP else maxf(sim.stoppage.pause - _time, 0.0) + sim.stoppage.line_up


func _drop_place(sim: MatchDirector, back: float) -> Vector2:
	return sim.faceoff_spot + Vector2(0, (signf(sim.faceoff_spot.y) if sim.faceoff_spot.y != 0.0 else -1.0) * back)


# --- Skating ---

## Skates to a place and stops there, round anyone in between. An infinite target means gliding to a stop.
func _skate(official: Official, target: Vector2, pace: float, sim: MatchDirector, partner: MatchDirector.Skater = null) -> void:
	var wanted := Vector2.ZERO
	if target.is_finite():
		var offset := Skating.round_net(official.pos, target, 2.0) - official.pos
		var distance := official.pos.distance_to(target)
		# Small corrections aren't worth a step, once he has stopped.
		if distance > (0.9 if official.vel.length() < 0.4 else 0.3):
			pace = minf(pace, distance * 1.15 + 0.2)
			# A wide curve looks best in play. While play is stopped he goes straight there.
			var is_curving := distance > 1.5 and sim.phase == MatchDirector.Phase.PLAY
			wanted = Skating.curve(official.vel, offset, pace, 0.75) if is_curving else offset.limit_length(1.0) * pace
	else:
		wanted = official.vel.move_toward(Vector2.ZERO, 3.2 * STEP)
	wanted = _avoid(official, wanted, sim, partner)
	official.wish = wanted
	# Setting off, he turns that way first instead of stepping sideways.
	if official.vel.length() < 1.5 and absf(official.facing.dot(wanted.normalized())) < 0.6:
		wanted = wanted.limit_length(0.8)
	var changed := _slowed(official.pos, Skating.change(official.vel, wanted, official.facing, RATING))
	official.vel += (changed - official.vel).limit_length(HARDEST * STEP)
	official.pos = _open_ice(official.pos + official.vel * STEP)


func _open_ice(spot: Vector2) -> Vector2:
	return MatchDirector.outside_nets(MatchDirector.inside_rink(spot, 0.5), 1.4)


## Takes off the speed towards the boards or the net that he couldn't lose any more before he gets there.
func _slowed(from: Vector2, vel: Vector2) -> Vector2:
	var way := vel.normalized()
	var probe := from + way * 2.5
	var clear := _open_ice(probe)
	if clear.is_equal_approx(probe):
		return vel
	var wall := clear.direction_to(probe)
	var room := maxf(2.5 * way.dot(wall) - clear.distance_to(probe) - 0.05, 0.0)
	return vel - wall * maxf(vel.dot(wall) - sqrt(2.0 * 5.0 * room), 0.0)


## Turns away from anyone he would bump into within a second, and from the puck.
func _avoid(official: Official, wanted: Vector2, sim: MatchDirector, partner: MatchDirector.Skater) -> Vector2:
	var push := Vector2.ZERO
	for skater in sim.skaters:
		if skater != partner:
			# With the puck in his hand he goes right in between the centres.
			push += _dodge(official, skater.pos, skater.vel, 0.7 if official == dropper else 1.9)
	for other in crew:
		if other != official:
			push += _dodge(official, other.pos, other.vel, 1.6)
	if sim.phase == MatchDirector.Phase.PLAY:
		push += _dodge(official, sim.puck, sim.puck_vel, 1.7)
	if official == dropper:
		# Everyone is on his way to the same dot. He gives way, but never lets them turn him back.
		push = push.limit_length(maxf(wanted.length(), 1.0) * (0.4 if _until_drop(sim) > 5.0 else 0.2))
	if push != Vector2.ZERO:
		wanted = (wanted + push).limit_length(maxf(wanted.length(), 4.5 if sim.phase == MatchDirector.Phase.PLAY else 2.0))
	# Off the boards and round the nets before he gets there.
	var soon := official.pos + (wanted + official.vel) * 0.25
	var clear := MatchDirector.outside_nets(MatchDirector.inside_rink(soon, 0.75), 1.8)
	return wanted if clear.is_equal_approx(soon) else (clear - official.pos) / 0.5


func _dodge(official: Official, spot: Vector2, vel: Vector2, room: float) -> Vector2:
	var apart := official.pos - spot
	if absf(apart.x) > 9.0 or absf(apart.y) > 9.0:
		return Vector2.ZERO
	var closing := official.vel - vel
	var soon := clampf(-apart.dot(closing) / maxf(closing.length_squared(), 0.01), 0.0, 1.0)
	var pass_by := apart + closing * soon
	var gap := pass_by.length()
	if gap >= room:
		return Vector2.ZERO
	var away := pass_by / gap if gap > 0.1 else apart.normalized().orthogonal()
	return away * (room - gap) * (4.5 - 2.5 * soon)


## Faces the way he skates, or skates backwards when what he watches is behind him, and turns to it once he's slow.
func _look_at(official: Official, spot: Vector2, is_there := false) -> void:
	var going := official.vel if official.vel.length() > 1.5 else official.wish
	var speed := going.length()
	var to := official.pos.direction_to(spot) if spot.is_finite() and official.pos.distance_to(spot) > 0.3 else official.facing
	var look := to
	if speed > (1.3 if is_there else 0.9):
		var way := going / speed
		var ahead := way.dot(to)
		# Backwards takes a clear reason, and no more speed than he can have that way.
		official.is_backward = speed < (6.0 if official.is_backward else 4.5) and ahead < (0.3 if official.is_backward else -0.5)
		look = -way if official.is_backward else way
	else:
		official.is_backward = false
	var turned := Skating.turn(official.facing, official.spin, look, 0.9)
	official.facing = turned[0]
	official.spin = turned[1]
