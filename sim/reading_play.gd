class_name ReadingPlay
extends RefCounted
## How hockey sense shows on the ice: who sees first that the puck has got away, who finds open ice and who drifts, and
## whether a goalie is set, square and on the right post. MatchDirector asks it on the way. The engine has already decided
## the game, so nothing here changes a result, and whoever has a part in the next play is only late when he can afford it.
##
## It has luck of its own, so that MatchDirector plays out the rest of the game as it would without it.

const STEP := MatchDirector.STEP
const GOAL := MatchDirector.GOAL_LINE

## Seconds before a usual player sees that something has changed, and how much quicker he is for each twenty points of
## anticipation (as a power of e).
const REACTION := 0.22
const QUICKER := 1.0
## How much of the time that is left for a loose puck someone with twenty points more anticipation saves by going at once.
const HURRY := 0.35
## How far someone with poor sense drifts from his place, in metres, and how hard he is drawn to the puck.
const DRIFT := 2.2
const DRAWN := 0.10
## Clever players look for open ice within this many metres.
const OPEN_ICE := 5.0

## How long a usual goalie takes to follow the puck with his eyes and feet, in seconds, and how long before the shot he is set.
const TRACKING := 0.13
const SET_TIME := 0.28
## How much of the way he goes to where the shot will come from, instead of to where the puck is now.
const EXPECTS := 0.4
## How far in front of the middle of the net he stands, and the least and most of it.
const DEPTH := 1.1
const DEPTHS := Vector2(0.75, 1.75)
## How often a goalie is caught out by a shot that goes in and by one he stops, and what sense takes off that.
const CAUGHT := {"goal": 0.62, "save": 0.14}
const LESS_CAUGHT := {"goal": 0.16, "save": 0.09}
## Where he stands at a post: in front of the goal line, and from the middle of the net. PostHug and tools/players/posts.py
## are made for this place.
const POST_SPOT := Vector2(0.06, 0.254)
const POST := 0.914
## The angle between the goal line and the puck, seen from the near post, under which the short side is all there is, and
## how far from it a puck still matters.
const SHARP := 0.36
const POST_RANGE := 9.0
## He goes down against the post when they have the puck this close to it.
const LOW_RANGE := 3.6
## He goes to the post for where the puck will be in this many seconds.
const LOOK_AHEAD := 0.3
## How often a usual goalie misreads a puck in the corner.
const MISREAD := 0.10
## Someone who is on time is at his post this many seconds after the puck got to a sharp angle.
const SOON := 0.6
## What it looks like when he is caught: how far off his angle he is, in radians, and how long before the shot he notices.
const OFF_ANGLE := 0.32
const LATE_BY := 0.22
enum Fault {NONE, LATE, ANGLE, DEEP}
enum PostFault {NONE, GAP, EARLY}


## What one skater has in mind.
class Mind:
	var skater: MatchDirector.Skater
	var anticipation := 0.0
	var support := 0.0
	## Where he means to go, and when he sees that things have changed.
	var target := Vector2.INF
	var sees_at := 0.0
	## When he was last without a part in the play.
	var asked_at := -1.0
	var step := 0


## What a goalie sees and has planned.
class NetMind:
	var reads := 0.0
	var posts := 0.0
	var judgment := 0.0
	## Where he thinks the puck is.
	var seen := Vector2.INF
	## The next shot, by its place in the recording, and what is wrong with how he waits for it.
	var shot := -1
	var fault := Fault.NONE
	var beaten := false
	var way := 1.0
	## The side of a puck at a sharp angle, or 0, and what he gets wrong about it.
	var corner := 0
	var post_fault := PostFault.NONE
	## How long the puck has been at a sharp angle, in seconds.
	var sharp_for := 0.0


## For the tests and for tuning: how ready the goalie was for every shot, and for each goalie the steps with the puck at a
## sharp angle for long enough to get to the post (SOON), those he spent at the right one, and those at a post for no reason.
var shots: Array[Dictionary] = []
var nets := {}

var _sim: MatchDirector
var _time := 0.0
var _minds := {}
var _net_minds := {}
var _luck := RandomNumberGenerator.new()
var _side := -1
var _was_loose := false


## Looks at the play once per step, before anyone moves.
func update(sim: MatchDirector) -> void:
	_sim = sim
	_time += STEP
	var is_loose := sim.carrier == null and sim._puck_state == MatchDirector.Puck.LOOSE
	if sim._possession != _side or (is_loose and not _was_loose):
		for mind: Mind in _minds.values():
			mind.sees_at = _time + reaction(mind.anticipation)
	_side = sim._possession
	_was_loose = is_loose


## Seconds before someone with this much anticipation (Sense.edge) reacts.
static func reaction(anticipation: float) -> float:
	return REACTION * exp(-QUICKER * anticipation)


# --- Skaters ---

func _mind(skater: MatchDirector.Skater) -> Mind:
	var mind: Mind = _minds.get(skater.player.id)
	if mind == null or mind.skater != skater:
		mind = Mind.new()
		mind.skater = skater
		mind.anticipation = Sense.edge(skater.player, "anticipation")
		mind.support = Sense.edge(skater.player, "support")
		mind.step = skater.player.id
		_minds[skater.player.id] = mind
	return mind


## Where someone without a part in the play goes instead of exactly `place`, the spot his coach wants him in. Until he
## sees that things have changed he carries on.
func place(skater: MatchDirector.Skater, spot: Vector2) -> Vector2:
	var mind := _mind(skater)
	mind.step += 1
	if _time - mind.asked_at > STEP * 1.5:
		# He had a part in the play until now, or has just come on.
		mind.target = spot
	mind.asked_at = _time
	if _time < mind.sees_at:
		return mind.target
	if mind.support < 0.0:
		var wander := Vector2(sin(_time * 0.37 + skater.player.id), cos(_time * 0.29 + skater.player.id * 1.7))
		mind.target = spot.lerp(_sim.puck, -DRAWN * mind.support) + wander * DRIFT * -mind.support
	elif mind.step % 4 == 0:
		mind.target = _better(skater, spot, mind)
	return mind.target


## A clever player shades his place: into open ice with the puck, and between his man and the net without it.
func _better(skater: MatchDirector.Skater, spot: Vector2, mind: Mind) -> Vector2:
	if mind.support == 0.0 and mind.anticipation <= 0.0:
		return spot
	var man: MatchDirector.Skater = null
	var nearest := OPEN_ICE
	for other in _sim.skaters:
		if other.side != skater.side and other.role != "G" and not other.leaving and other != _sim.carrier:
			var gap := other.pos.distance_to(spot)
			if gap < nearest:
				nearest = gap
				man = other
	if man == null:
		return spot
	if skater.side == _sim._possession:
		return spot + man.pos.direction_to(spot) * (OPEN_ICE - nearest) * 0.35 * mind.support
	# Goal side of him, with the stick in the passing lane.
	var net := Vector2(-_sim.attack_direction(skater.side) * GOAL, 0)
	var guard := man.pos + man.pos.direction_to(net) * 1.3 + man.pos.direction_to(_sim.puck) * (0.5 + 0.5 * maxf(mind.anticipation, 0.0))
	return spot.lerp(guard, 0.4 * maxf(mind.support, 0.0))


## How hard he goes there compared with the others. When the play has gone past him it takes sense to come straight back.
func pace(skater: MatchDirector.Skater) -> float:
	if skater.side == _sim._possession or (skater.pos.x - _sim.puck.x) * _sim.attack_direction(skater.side) < 1.0:
		return 1.0
	return clampf(1.0 + 0.16 * _mind(skater).support, 0.75, 1.2)


## Where to go to bother the man with the puck: ahead of him and between him and the net, or straight at where he just was.
func angle(skater: MatchDirector.Skater) -> Vector2:
	var mind := _mind(skater)
	var net := Vector2(-_sim.attack_direction(skater.side) * GOAL, 0)
	var there := _sim.puck + _sim.puck_vel.limit_length(9.0) * clampf(0.28 * mind.anticipation, -0.35, 0.45)
	return there + there.direction_to(net) * clampf(1.6 + 0.7 * minf(mind.support, 0.0) + 0.3 * maxf(mind.support, 0.0), 0.6, 2.1)


## Whether the one who gets the loose puck next is slower to see it than a usual player. He is only late when he still gets
## there in time, and never when the next play is his too.
func is_late(skater: MatchDirector.Skater) -> bool:
	if _sim._puck_state != MatchDirector.Puck.LOOSE or skater == _sim._actor or _time >= _mind(skater).sees_at - REACTION:
		return false
	return _spare(skater) > 0.0


## How soon to be where the puck will be. Those who read it well go at once, and the others arrive just in time.
func soon(skater: MatchDirector.Skater, left: float) -> float:
	var mind := _mind(skater)
	if _sim._puck_state != MatchDirector.Puck.LOOSE or mind.anticipation <= 0.0:
		return left
	return maxf(left * maxf(1.0 - HURRY * mind.anticipation, 0.3), minf(left, 0.3))


## Seconds he can waste and still have the puck when he has to.
func _spare(skater: MatchDirector.Skater) -> float:
	if not _sim._meet_at.is_finite() or _sim._left <= 0.0 or _sim._left == INF:
		return -1.0
	var gap := maxf(skater.pos.distance_to(_sim._meet_at) - MatchDirector.STICK, 0.0)
	var speed := Skating.top_speed(skater.player.rating("skating")) * 0.55
	return _sim._left - gap / speed - 0.7


# --- Goalies ---

func _net_mind(goalie: MatchDirector.Skater) -> NetMind:
	var mind: NetMind = _net_minds.get(goalie.player.id)
	if mind == null:
		mind = NetMind.new()
		mind.reads = Sense.edge(goalie.player, "reads")
		mind.posts = Sense.edge(goalie.player, "posts")
		mind.judgment = Sense.edge(goalie.player, "judgment")
		_net_minds[goalie.player.id] = mind
		nets[goalie.player.id] = {"sharp": 0, "at_post": 0, "wide": 0, "fooled": 0, "low": 0}
	return mind


## Where a goalie wants to be: { spot, look (which way he faces), hold (whether he is set and waits) }.
func mind_net(goalie: MatchDirector.Skater) -> Dictionary:
	var mind := _net_mind(goalie)
	var net := Vector2(-_sim.attack_direction(goalie.side) * GOAL, 0)
	var out := -signf(net.x)
	_foresee(goalie, mind)
	_follow(goalie, mind)
	var left := _sim._time_left() if mind.shot == _sim._next else INF
	var is_coming := left < 1.0
	if not _sim._shot.is_empty():
		# It's on its way. If he was moving, he still is.
		if goalie.post != 0 and _sim._shot.get("goalie") == goalie:
			goalie.is_low = true
		return {"spot": goalie.pos + goalie.vel * 0.1, "look": _facing(goalie, mind, out), "hold": true}
	_choose_post(goalie, mind, net, out, is_coming)
	var spot := _angle(goalie, mind, net, out, is_coming)
	if mind.corner != 0 and mind.post_fault != PostFault.GAP:
		var at_post := net + Vector2(out * POST_SPOT.x, mind.corner * POST_SPOT.y)
		# He is against it once he's close enough to touch it.
		var side := int(mind.corner * signf(net.x))
		goalie.post = side if goalie.pos.distance_to(at_post) < 0.5 else 0
		_count(goalie, mind, net, out)
		return {"spot": at_post, "look": Vector2(out, 0) if goalie.pos.distance_to(at_post) < 0.7 else mind.seen - goalie.pos, "hold": false, "post": true}
	goalie.post = 0
	goalie.is_low = false
	_count(goalie, mind, net, out)
	var is_set := is_coming and mind.fault == Fault.NONE and left < SET_TIME * exp(0.6 * mind.reads) and goalie.pos.distance_to(spot) < 0.45
	return {"spot": goalie.pos if is_set else spot, "look": _facing(goalie, mind, out), "hold": is_set}


func _facing(goalie: MatchDirector.Skater, mind: NetMind, out: float) -> Vector2:
	return Vector2(out, 0) if goalie.post != 0 else mind.seen - goalie.pos


## Looks at the next shot against him and decides, once, whether he is ready for it. A goal is more often one he wasn't.
func _foresee(goalie: MatchDirector.Skater, mind: NetMind) -> void:
	if mind.shot == _sim._next:
		return
	var main: Dictionary = _sim._moments[_sim._next]["main"]
	if main.get("play", "") != "shot" or main["side"] == goalie.side:
		mind.fault = Fault.NONE
		mind.beaten = false
		return
	mind.shot = _sim._next
	_luck.seed = hash([goalie.player.id, _sim._next, "shot"])
	mind.beaten = main["result"] == "goal"
	var how := "goal" if mind.beaten else "save"
	mind.fault = Fault.NONE
	mind.way = -1.0 if _luck.randf() < 0.5 else 1.0
	if _luck.randf() < float(CAUGHT[how]) - float(LESS_CAUGHT[how]) * mind.reads:
		mind.fault = Fault.LATE if _luck.randf() < 0.5 else (Fault.ANGLE if _luck.randf() < 0.65 else Fault.DEEP)
	if mind.corner != 0 and mind.beaten and _luck.randf() < 0.55 - 0.2 * mind.posts:
		mind.post_fault = PostFault.GAP


## His eyes follow the puck, and passes and traffic make that harder.
func _follow(goalie: MatchDirector.Skater, mind: NetMind) -> void:
	var puck := _sim.puck
	if not mind.seen.is_finite() or mind.seen.distance_to(puck) > 25.0:
		mind.seen = puck
	var slow := TRACKING * exp(-0.8 * mind.reads)
	if mind.fault == Fault.LATE:
		slow *= 2.4
	if _is_screened(goalie):
		slow *= 1.0 + 0.6 * exp(-mind.reads)
	var spot := puck
	if _sim._puck_state == MatchDirector.Puck.PASSED and mind.reads > 0.0:
		# He knows where a pass goes before it gets there.
		spot = puck.lerp(_sim._target, minf(0.35 * mind.reads, 0.5))
	mind.seen = mind.seen.lerp(spot, 1.0 - exp(-STEP / slow))
	goalie.sees = mind.seen


func _is_screened(goalie: MatchDirector.Skater) -> bool:
	if goalie.pos.distance_squared_to(_sim.puck) > 400.0:
		return false
	for skater in _sim.skaters:
		if skater.role == "G" or skater == _sim.carrier or skater.pos.distance_squared_to(goalie.pos) > 49.0:
			continue
		if Geometry2D.get_closest_point_to_segment(skater.pos, _sim.puck, goalie.pos).distance_squared_to(skater.pos) < 0.2:
			return true
	return false


## His place between the puck and the net, and what he gets wrong about it.
func _angle(goalie: MatchDirector.Skater, mind: NetMind, net: Vector2, out: float, is_coming: bool) -> Vector2:
	var from := mind.seen
	if is_coming and mind.fault == Fault.NONE:
		# He sees who is going to shoot, and moves to where that will be from.
		from = from.lerp(_sim._place, clampf(EXPECTS + 0.5 * mind.reads, 0.0, 0.9))
	var to_puck := from - net
	var far := to_puck.length()
	# Further out for a shot from far, and back for one who could go round him.
	var depth := DEPTH + clampf((far - 7.0) * 0.045, -0.25, 0.45) + 0.12 * goalie.player.tendency("challenge")
	if mind.judgment < 0.0:
		depth += (0.4 if goalie.player.id % 2 else -0.35) * -mind.judgment
	var way := to_puck / maxf(far, 0.1)
	if is_coming:
		match mind.fault:
			Fault.DEEP: depth -= 0.45
			Fault.ANGLE: way = way.rotated(OFF_ANGLE * mind.way)
			Fault.LATE:
				# He is still on the other side when the play turns, and comes across as the shot leaves.
				if _sim._time_left() > LATE_BY:
					way = way.rotated(OFF_ANGLE * 1.6 * mind.way)
	var spot := way * clampf(depth, DEPTHS.x - (0.2 if mind.fault == Fault.DEEP else 0.0), DEPTHS.y)
	# Stay in front of the goal line even when the puck is behind the net.
	if spot.x * out < 0.3:
		spot.x = out * 0.3
	if mind.corner != 0:
		# Between the post and where he should be: the gap that a goalie leaves who can't make up his mind.
		spot = Vector2(out * 0.45, mind.corner * 0.12)
	return net + spot


## How sharp the angle of a puck at `spot` is: the metres to the near post, and the angle from the goal line (0 behind it).
static func _corner(spot: Vector2, net: Vector2, out: float) -> Vector2:
	var along := (spot.x - net.x) * out
	var wide := absf(spot.y) - POST
	return Vector2(Vector2(along, wide).length(), 0.0 if along < 0.0 else atan2(along, maxf(wide, 0.0)))


static func _is_sharp(corner: Vector2, limit := SHARP) -> bool:
	return corner.x < POST_RANGE and corner.y < limit


## Whether the near post is the place to be, and whether to go down there.
func _choose_post(goalie: MatchDirector.Skater, mind: NetMind, net: Vector2, out: float, is_coming: bool) -> void:
	# They look ahead to where it is going, and clever ones further.
	var soon := mind.seen + (_sim.puck_vel * LOOK_AHEAD * maxf(1.0 + 0.8 * mind.posts, 0.0)).limit_length(3.5)
	var now := _corner(mind.seen, net, out)
	var then := _corner(soon, net, out)
	var is_sharp := _is_sharp(now, SHARP + (0.10 if mind.corner != 0 else 0.0)) or _is_sharp(then)
	if mind.corner != 0 and mind.posts > 0.0 and _sim._puck_state == MatchDirector.Puck.PASSED and then.y > SHARP + 0.2:
		# A pass out in front: he's off the post before it arrives.
		is_sharp = false
	if not is_sharp:
		mind.corner = 0
		# What he makes of the next one that comes round there.
		_luck.seed = hash([goalie.player.id, _sim._next, "post"])
		var roll := _luck.randf()
		var wrong := clampf(MISREAD * exp(-1.6 * mind.posts), 0.0, 0.5)
		mind.post_fault = PostFault.NONE if roll > wrong else (PostFault.GAP if roll < wrong * 0.55 else PostFault.EARLY)
		if mind.post_fault != PostFault.EARLY or not _is_sharp(now, SHARP + 0.5):
			return
	# From one side to the other he goes when the puck passes behind the middle of the net.
	if mind.corner == 0:
		mind.corner = 1 if soon.y >= 0.0 else -1
	elif mind.seen.y * mind.corner < -0.35 or (absf(mind.seen.y) < POST and soon.y * mind.corner < -0.35):
		mind.corner = -mind.corner
	var is_theirs := _sim._possession != goalie.side
	# Down only when they can jam it in or bank it off him. Standing he sees more and gets across sooner.
	goalie.is_low = is_theirs and (now.x < LOW_RANGE + (0.5 if goalie.is_low else 0.0) or (is_coming and now.x < POST_RANGE) or mind.post_fault == PostFault.EARLY)


## Keeps count of where he is when the puck is at a sharp angle, for the tests.
func _count(goalie: MatchDirector.Skater, mind: NetMind, net: Vector2, out: float) -> void:
	var seen: Dictionary = nets[goalie.player.id]
	var corner := _corner(_sim.puck, net, out)
	if _is_sharp(corner):
		mind.sharp_for += STEP
		if mind.sharp_for >= SOON:
			seen["sharp"] += 1
			seen["at_post"] += 1 if goalie.post != 0 and signf(_sim.puck.y) * signf(net.x) == goalie.post else 0
			seen["low"] += 1 if goalie.post != 0 and goalie.is_low else 0
		return
	mind.sharp_for = 0.0
	if corner.x > POST_RANGE + 1.0 or corner.y > SHARP + 0.2:
		seen["wide"] += 1
		seen["fooled"] += 1 if goalie.post != 0 else 0


## A shot is on its way: remembers how ready he was for it.
func note_shot(goalie: MatchDirector.Skater, result: String) -> void:
	var mind := _net_mind(goalie)
	var net := Vector2(-_sim.attack_direction(goalie.side) * GOAL, 0)
	var line := (_sim.puck - net).normalized()
	shots.append({"goalie": goalie.player.id, "result": result, "speed": goalie.vel.length(), "off": absf(line.cross(goalie.pos - net)), "depth": goalie.pos.distance_to(net),
		"sharp": mind.corner != 0, "post": goalie.post, "low": goalie.is_low, "fault": mind.fault, "square": absf(goalie.facing.angle_to(_sim.puck - goalie.pos))})


## Play has stopped, so nobody stays at his post.
func rest() -> void:
	for skater in _sim.skaters:
		skater.post = 0
		skater.is_low = false
		skater.sees = Vector2.INF
