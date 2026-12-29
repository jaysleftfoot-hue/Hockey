class_name Systems
extends RefCounted
## Where everyone stands in the 3D match, following what the coaches chose in Tactics: a wall in the neutral zone for a
## trap, two men deep on a hard forecheck, a box or a diamond on the penalty kill. It changes nothing about the game.
## MatchDirector asks it about everyone who has no part in the next play.
##
## Places are worked out as each team sees the ice: x runs towards the net it attacks, from -30 to 30, and y across,
## with its left wing on the negative side. Out of these come places on the rink.

const BLUE := MatchDirector.BLUE_LINE
const GOAL := MatchDirector.GOAL_LINE
## A zone only counts as left when the puck is this far out of it, so nobody turns back and forth on the line.
const SLACK := 1.2
## Someone else has to be this much closer to the puck before he takes over from the one who is chasing it.
const HANDOVER := 3.0
## Teammates without the puck stay at least this far from each other.
const ROOM := 4.0

enum {THEIR_END, MIDDLE, OUR_END}

## The five places of each power play: the blue line, left, right, low or in the slot, and in front of the net.
## "strong" ones are drawn for a puck on the right side and flip with it.
const POWER_SPOTS := {
	"umbrella": [Vector2(10.4, 0), Vector2(14.6, -8.6), Vector2(14.6, 8.6), Vector2(22.6, -3.2), Vector2(24.6, 2.4)],
	"overload": [Vector2(10.4, 1.0), Vector2(17.0, 10.2), Vector2(26.4, 7.4), Vector2(19.6, 3.4), Vector2(24.8, -0.6)],
	"spread": [Vector2(10.0, 0), Vector2(17.8, -9.6), Vector2(17.8, 9.6), Vector2(18.2, 0), Vector2(25.0, 0.6)],
}
## The places of each penalty kill in its own end, forwards first.
const KILL_SPOTS := {
	"box": [Vector2(-15.6, -4.2), Vector2(-15.6, 4.2), Vector2(-23.4, -3.2), Vector2(-23.4, 3.2)],
	"diamond": [Vector2(-13.4, 0), Vector2(-18.8, 5.4), Vector2(-19.4, -5.4), Vector2(-24.2, 0)],
	"pressure": [Vector2(-15.0, -4.4), Vector2(-15.0, 4.4), Vector2(-23.0, -3.4), Vector2(-23.0, 3.4)],
}
const TRIANGLE: Array[Vector2] = [Vector2(-15.0, 0), Vector2(-22.8, -3.0), Vector2(-22.8, 3.0)]

## What each side has been told, see Tactics.OPTIONS.
var plans: Array[Dictionary] = [Tactics.complete({}), Tactics.complete({})]

## Everything below is worked out once per step.
var _sim: MatchDirector
## For both sides: skaters who aren't goalies or on their way off.
var _groups: Array = [[], []]
## The puck as each side sees it.
var _pucks: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _zones: Array[int] = [MIDDLE, MIDDLE]
## The side of the ice each team plays towards, 1 or -1. It only flips once the puck is clearly on the other side.
var _strong: Array[float] = [1.0, 1.0]
## The forwards of the team without the puck, the first being the one who goes to it.
var _order: Array[MatchDirector.Skater] = []
var _chaser: MatchDirector.Skater
## Player id -> place in a power play, while the same players are out there.
var _posts: Array[Dictionary] = [{}, {}]
## The team that is coming in with more men than the other has back, or -1.
var _rush := -1
var _targets := {}
var _paces := {}


## Keeps up with what the coaches change. `play` is one of GameResult.plays.
func hear(play: Dictionary) -> void:
	if play["play"] == "tactics":
		plans[play["side"]] = play["choices"]
	else:
		_rush = play["side"] if play.get("rush", false) else -1


## Works out all the places for one step.
func update(sim: MatchDirector, attacking: int) -> void:
	_sim = sim
	for side in 2:
		var group: Array = _groups[side]
		group.clear()
		for skater in sim.skaters:
			if skater.side == side and skater.role != "G" and not skater.leaving and not skater.is_extra:
				group.append(skater)
		_see_puck(side)
	_targets.clear()
	_paces.clear()
	_chaser = null
	_attack(attacking)
	_defend(1 - attacking)
	for side in 2:
		_spread_out(_groups[side])


## Where to go for someone without anything else to do.
func target(skater: MatchDirector.Skater) -> Vector2:
	return _targets.get(skater, skater.pos)


## How hard he skates there, as a share of his top speed.
func pace(skater: MatchDirector.Skater) -> float:
	return _paces.get(skater, 0.85)


## The defender who goes for the puck, or null when everyone holds his place.
func chaser() -> MatchDirector.Skater:
	return _chaser


## Moves places of teammates apart when they are too close, and away from the one who has the puck.
func _spread_out(group: Array) -> void:
	for i in group.size():
		var one: MatchDirector.Skater = group[i]
		if one == _chaser or one == _sim.carrier:
			continue
		for j in group.size():
			var other: MatchDirector.Skater = group[j]
			if i == j or other == _chaser:
				continue
			var spot: Vector2 = _targets[one]
			var away := spot - (other.pos if other == _sim.carrier else _targets[other] as Vector2)
			var distance := away.length()
			if distance < ROOM:
				away = away / distance if distance > 0.1 else Vector2(0, 1.0 if i > j else -1.0)
				_targets[one] = MatchDirector.inside_rink(spot + away * (ROOM - distance) * 0.6, 1.0)


func _see_puck(side: int) -> void:
	var puck := _sim.puck * _sim.attack_direction(side)
	_pucks[side] = puck
	var edge := BLUE - SLACK if _zones[side] == THEIR_END else BLUE
	var other := BLUE - SLACK if _zones[side] == OUR_END else BLUE
	_zones[side] = THEIR_END if puck.x > edge else (OUR_END if puck.x < -other else MIDDLE)
	if puck.y * _strong[side] < -2.5:
		_strong[side] = -_strong[side]


func _send(skater: MatchDirector.Skater, spot: Vector2, speed := 0.85) -> void:
	_targets[skater] = MatchDirector.inside_rink(spot * _sim.attack_direction(skater.side), 1.0)
	_paces[skater] = speed


func _seen(skater: MatchDirector.Skater) -> Vector2:
	return skater.pos * _sim.attack_direction(skater.side)


# --- With the puck ---

func _attack(side: int) -> void:
	var group: Array = _groups[side]
	var plan := plans[side]
	var extra: int = group.size() - (_groups[1 - side] as Array).size()
	if _zones[side] == THEIR_END:
		if extra > 0 and group.size() in [4, 5]:
			_set_power_play(side, plan["power_play"])
		else:
			for skater: MatchDirector.Skater in group:
				_send(skater, _attacking_spot(skater, side, plan["attack"]))
		return
	for skater: MatchDirector.Skater in group:
		var spot := _breakout_spot(skater, side, plan) if _zones[side] == OUR_END else _rush_spot(skater, side, plan["attack"])
		# Wait at the blue line instead of going offside.
		spot.x = minf(spot.x, BLUE - 0.5)
		_send(skater, spot, 0.95 if plan["attack"] == "rush" and _zones[side] == MIDDLE else 0.85)


func _lane(skater: MatchDirector.Skater) -> float:
	return MatchDirector.LANE[skater.role]


## Coming out of our own end.
func _breakout_spot(skater: MatchDirector.Skater, side: int, plan: Dictionary) -> Vector2:
	var puck := _pucks[side]
	var strong := _strong[side]
	var lane := _lane(skater)
	var is_strong := lane * strong > 0.0
	var is_back := skater.role in ["LD", "RD"]
	if is_back:
		# One with the puck or beside the net, the other in front of it.
		return Vector2(clampf(puck.x - 1.0, -25.5, -12.0), strong * 7.0) if is_strong else Vector2(clampf(puck.x - 3.0, -24.0, -13.0), -strong * 3.5)
	match plan["breakout"]:
		"stretch":
			# Someone waits at the far blue line, and another at the red line.
			match skater.role:
				"C": return Vector2(minf(puck.x + 9.0, -9.0), strong * 1.5)
				"LW", "RW": return Vector2(-3.5, strong * 10.0) if is_strong else Vector2(BLUE - 1.0, -strong * 5.0)
		"safe":
			# Outlets high on the boards, ready to win it when it comes off the glass.
			match skater.role:
				"C": return Vector2(-11.5, strong * 4.5)
				"LW", "RW": return Vector2(-7.5, strong * 11.0) if is_strong else Vector2(-7.0, -strong * 3.0)
	match skater.role:
		"C": return Vector2(clampf(puck.x + 4.0, -20.0, -12.0), strong * 1.0)
		"LW", "RW": return Vector2(clampf(puck.x + 8.0, -17.0, -9.0), lane * 1.45)
	return Vector2(-12.0, lane)


## Through the neutral zone.
func _rush_spot(skater: MatchDirector.Skater, side: int, attack: String) -> Vector2:
	var puck := _pucks[side]
	var lane := _lane(skater)
	var is_strong := lane * _strong[side] > 0.0
	match attack:
		"rush":
			# Wide and flying, with a defenseman joining in.
			match skater.role:
				"C": return Vector2(puck.x + 3.0, -_strong[side] * 1.5)
				"LW", "RW": return Vector2(puck.x + 8.0, lane * 1.35)
				"LD", "RD": return Vector2(puck.x - (8.0 if is_strong else 2.5), lane * (0.5 if is_strong else 1.1))
		"cycle":
			# Lined up along the blue line, ready to chase the puck when it goes in.
			match skater.role:
				"C": return Vector2(puck.x + 5.0, 0.0)
				"LW", "RW": return Vector2(puck.x + 10.0, lane * 1.3)
				"LD", "RD": return Vector2(puck.x - 6.0, lane)
	match skater.role:
		"C": return Vector2(puck.x + 4.0, 0.0)
		"LW", "RW": return Vector2(puck.x + 8.0, lane)
		"LD", "RD": return Vector2(puck.x - 4.5, lane)
	return Vector2(puck.x + 6.0, lane)


## Set up in their end, with as many skaters as they have.
func _attacking_spot(skater: MatchDirector.Skater, side: int, attack: String) -> Vector2:
	var strong := _strong[side]
	var lane := _lane(skater)
	var is_strong := lane * strong > 0.0
	match attack:
		"cycle":
			# Three men go round in one corner, one of them coming out in front.
			var turn: int = {"LW": 0, "C": 1, "RW": 2, "X": 1}.get(skater.role, -1)
			if turn >= 0:
				var angle: float = _sim.clock * 0.45 + turn * TAU / 3.0
				return Vector2(21.0 + 5.2 * cos(angle), strong * (6.0 + 4.9 * sin(angle)))
			return Vector2(11.5, strong * 8.0) if is_strong else Vector2(10.5, -strong * 1.0)
		"points":
			# Defensemen wide on the blue line, and bodies in front of the goalie.
			match skater.role:
				"C": return Vector2(24.4, strong * 0.9)
				"LW", "RW": return Vector2(22.6, strong * 6.8) if is_strong else Vector2(22.8, -strong * 1.9)
				"LD", "RD": return Vector2(10.0, lane * 1.35)
		"rush":
			# Spread out, with a defenseman up in the play.
			match skater.role:
				"C": return Vector2(23.0, -strong * 1.0)
				"LW", "RW": return Vector2(20.0, lane * 1.1)
				"LD", "RD": return Vector2(10.0, lane * 0.6) if is_strong else Vector2(14.8, lane)
	match skater.role:
		"C": return Vector2(19.5, -strong * 1.2)
		"LW", "RW": return Vector2(23.4, strong * 7.4) if is_strong else Vector2(23.2, -strong * 2.6)
		"LD", "RD": return Vector2(10.2, lane * 1.1)
	return Vector2(24.0, lane)


func _set_power_play(side: int, shape: String) -> void:
	var group: Array = _groups[side]
	var posts := _posts[side]
	for skater: MatchDirector.Skater in group:
		if not posts.has(skater.player.id) or posts.size() != group.size():
			posts = _share_posts(group)
			_posts[side] = posts
			break
	_trade_posts(side, shape)
	var puck := _pucks[side]
	for skater: MatchDirector.Skater in group:
		var spot := _post(posts[skater.player.id], side, shape)
		# Everyone slides a little with the puck, except the one in front of the goalie.
		if spot.x < 24.0:
			spot += Vector2(0.0, clampf(puck.y - spot.y, -6.0, 6.0) * 0.12)
		_send(skater, spot, 0.75)


func _post(number: int, side: int, shape: String) -> Vector2:
	var spot: Vector2 = POWER_SPOTS[shape][number]
	return spot * Vector2(1.0, _strong[side]) if shape == "overload" else spot


## When the one with the puck has moved into someone else's place, that man takes his, so the shape stays whole.
func _trade_posts(side: int, shape: String) -> void:
	var carrier := _sim.carrier
	var posts := _posts[side]
	if carrier == null or carrier.side != side or not posts.has(carrier.player.id):
		return
	var mine: int = posts[carrier.player.id]
	var spot := _seen(carrier)
	for id: int in posts:
		if _post(posts[id], side, shape).distance_to(spot) + 1.5 < _post(posts[carrier.player.id], side, shape).distance_to(spot):
			posts[carrier.player.id] = posts[id]
			posts[id] = mine
			return


## Who stands where: a defenseman at the blue line, the man who likes it there in front of the net, and the others on the
## side where they can shoot at once.
static func _share_posts(group: Array) -> Dictionary:
	var left := group.duplicate()
	var posts := {}
	var take := func(post: int, value: Callable) -> void:
		if left.is_empty():
			return
		var best: MatchDirector.Skater = left[0]
		for skater: MatchDirector.Skater in left:
			if value.call(skater.player) > value.call(best.player):
				best = skater
		posts[best.player.id] = post
		left.erase(best)
	take.call(0, func(player: Player) -> float: return (100.0 if player.position == "D" else 0.0) + player.rating("shooting") + player.rating("passing"))
	take.call(4, func(player: Player) -> float: return player.tendency("net") * 40.0 + player.rating("checking") * 0.4)
	take.call(1, func(player: Player) -> float: return player.rating("shooting") + (15.0 if player.shoots == "R" else 0.0))
	take.call(2, func(player: Player) -> float: return player.rating("passing") + (15.0 if player.shoots == "L" else 0.0))
	for skater: MatchDirector.Skater in left:
		posts[skater.player.id] = 3
	return posts


# --- Without the puck ---

func _defend(side: int) -> void:
	var group: Array = _groups[side]
	if group.is_empty():
		return
	var plan := plans[side]
	var puck := _pucks[side]
	_sort_forwards(group, puck, side)
	var backs: Array = []
	for skater: MatchDirector.Skater in group:
		if skater.role in ["LD", "RD"]:
			backs.append(skater)
	# The one on the side of the puck first.
	if backs.size() == 2 and _lane(backs[0]) * _strong[side] < 0.0:
		backs.reverse()
	var short: int = (_groups[1 - side] as Array).size() - group.size()
	if short > 0 and _order.size() + backs.size() <= 4:
		_kill(side, plan["penalty_kill"], puck, backs)
	elif group.size() < 5:
		_open_ice(side, puck, backs)
	else:
		match _zones[side]:
			THEIR_END: _forecheck(side, plan["forecheck"], puck, backs)
			MIDDLE: _hold_middle(side, plan, puck, backs)
			_: _guard_zone(side, plan, puck, backs)


## Forwards by how close they are to the puck. The one who is chasing it stays on it unless someone else is clearly closer.
func _sort_forwards(group: Array, puck: Vector2, side: int) -> void:
	var before := _order.duplicate()
	var distances := {}
	_order.clear()
	for skater: MatchDirector.Skater in group:
		if skater.role in ["LD", "RD"]:
			continue
		var place := before.find(skater)
		distances[skater] = _seen(skater).distance_to(puck) - (HANDOVER * (3 - mini(place, 3)) if place >= 0 and skater.side == side else 0.0)
		_order.append(skater)
	_order.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return distances[a] < distances[b])


## The puck is deep in their end.
func _forecheck(side: int, how: String, puck: Vector2, backs: Array) -> void:
	var strong := _strong[side]
	match how:
		"aggressive":
			# 2-1-2: one on the puck, one behind the net to take the pass away, one in the slot, and the defensemen up.
			_chaser = _order[0]
			for i in range(1, _order.size()):
				_send(_order[i], Vector2(24.6, -strong * 5.6) if i == 1 else Vector2(minf(puck.x - 4.0, 17.5), puck.y * 0.25), 1.0)
			_send_backs(backs, Vector2(9.4, strong * 8.2), Vector2(8.2, -strong * 4.0))
		"trap":
			# 1-3-1: nobody goes in after it. One in front to steer the puck to the side, three in a wall, one behind.
			_send(_order[0], Vector2(9.6, clampf(puck.y * 0.45, -4.0, 4.0)), 0.8)
			_wall(0.6, puck, backs)
		_:
			# 1-2-2: one on the puck, two behind him to take away the boards and the middle.
			_chaser = _order[0]
			for i in range(1, _order.size()):
				_send(_order[i], Vector2(clampf(puck.x - 8.5, 11.0, 16.5), (strong * 7.6) if _on_side(_order[i], strong, i) else -strong * 2.6))
			_send_backs(backs, Vector2(5.0, strong * 5.4), Vector2(4.0, -strong * 3.6))


## Of the last two forwards, the one who already is on the puck's side stays there.
func _on_side(skater: MatchDirector.Skater, strong: float, i: int) -> bool:
	if _order.size() < 3 or i > 2:
		return true
	var other := _order[3 - i]
	var mine := _seen(skater).y * strong + (1.5 if _lane(skater) * strong > 0.0 else 0.0)
	var his := _seen(other).y * strong + (1.5 if _lane(other) * strong > 0.0 else 0.0)
	return mine > his or (mine == his and i == 1)


func _send_backs(backs: Array, near: Vector2, far: Vector2, speed := 0.85) -> void:
	for i in backs.size():
		_send(backs[i], near if i == 0 else far, speed)


## Three across the ice, and the last man behind them.
func _wall(x: float, puck: Vector2, backs: Array) -> void:
	var slide := clampf(puck.y * 0.18, -1.6, 1.6)
	var wide: Array = _order.slice(1)
	wide.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return _lane(a) < _lane(b))
	for i in wide.size():
		_send(wide[i], Vector2(x, (-7.8 if i == 0 else 7.8) + slide), 0.95)
	if not backs.is_empty():
		_send(backs[0], Vector2(x - 0.8, slide), 0.95)
	if backs.size() > 1:
		_send(backs[1], Vector2(maxf(x - 9.5, -20.0), slide * 0.5), 0.95)


## They come through the neutral zone.
func _hold_middle(side: int, plan: Dictionary, puck: Vector2, backs: Array) -> void:
	var strong := _strong[side]
	if plan["forecheck"] == "trap":
		_chaser = _order[0]
		_wall(clampf(puck.x - 5.5, -BLUE - 1.5, 0.6), puck, backs)
		return
	# The nearest man goes to the puck from behind or the side, and the defensemen back up in front of it.
	var is_hard: bool = plan["backcheck"] == "hard"
	_chaser = _order[0]
	for i in range(1, _order.size()):
		var spot := Vector2(puck.x - 6.0, strong * 6.0 if _on_side(_order[i], strong, i) else -strong * 3.0)
		var speed := 0.85
		if is_hard:
			# Straight back through the middle of the ice.
			spot = Vector2(puck.x - 8.0, _seen(_order[i]).y * 0.35)
			speed = 1.0
		elif plan["backcheck"] == "high" and i == _order.size() - 1:
			spot = Vector2(5.0, -strong * 5.0)
			speed = 0.6
		elif plan["forecheck"] == "aggressive" and i == 1:
			spot = Vector2(puck.x - 1.0, -strong * 5.0)
		_send(_order[i], spot, speed)
	_send_backs(backs, Vector2(maxf(puck.x - 9.0, -20.0), strong * 4.6), Vector2(maxf(puck.x - 11.0, -21.0), -strong * 2.8), 0.95)


## They are in our end, five against five.
func _guard_zone(side: int, plan: Dictionary, puck: Vector2, backs: Array) -> void:
	var strong := _strong[side]
	var how: String = plan["defense"]
	var is_low := puck.x < -17.5
	if how == "pressure":
		# Man to man: whoever has the puck is chased, and the others stay within a stick of theirs.
		for skater: MatchDirector.Skater in _groups[side]:
			var mark := _sim._find(1 - side, MatchDirector.MARKS[skater.role])
			var man := mark.pos * _sim.attack_direction(side) if mark else puck
			if mark and mark == _sim.carrier:
				_chaser = skater
			_send(skater, man.lerp(Vector2(-GOAL, 0), 0.13), 0.95)
		if _chaser == null:
			_chaser = _nearest(_groups[side], puck)
	else:
		var center := _role(side, "C")
		var wings: Array = _order.filter(func(skater: MatchDirector.Skater) -> bool: return skater != center)
		wings.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return _lane(a) * strong > _lane(b) * strong)
		if how == "collapse":
			# Everyone between the puck and the net.
			var slide := clampf(puck.y * 0.16, -1.5, 1.5)
			_send_backs(backs, Vector2(-24.6, strong * 2.3 + slide), Vector2(-24.4, -strong * 1.9 + slide))
			if center:
				_send(center, Vector2(-21.2, slide * 1.4))
			for i in wings.size():
				_send(wings[i], Vector2(-18.2, (strong if i == 0 else -strong) * 3.4 + slide))
			var closest := _nearest(_groups[side], puck)
			if closest and _seen(closest).distance_to(puck) < 3.6 and puck.x < -17.0:
				_chaser = closest
		else:
			# Zones: pressure in the corner, help in the slot, a man in front, and the wings on the points.
			_send_backs(backs, Vector2(minf(puck.x, -20.0), strong * clampf(absf(puck.y) - 2.0, 3.0, 8.0)), Vector2(-24.6, strong * 0.6))
			if center:
				_send(center, Vector2(-21.0, strong * 3.0) if is_low else Vector2(-19.5, strong * 1.0))
			for i in wings.size():
				_send(wings[i], Vector2(-13.2 if not is_low else -15.0, strong * 6.4) if i == 0 else Vector2(-16.2, -strong * 2.4))
			if is_low:
				_chaser = backs[0] if not backs.is_empty() else null
			elif not wings.is_empty():
				_chaser = wings[0]
	if plan["backcheck"] == "high" and puck.x > -21.0 and not _order.is_empty():
		# One forward cheats, waiting for the puck to come out.
		var last: MatchDirector.Skater = _order[-1]
		if last != _chaser:
			_send(last, Vector2(-7.0, -strong * 4.0), 0.7)
	elif plan["backcheck"] == "hard":
		for skater in _order:
			if _seen(skater).x > puck.x + 1.0 and skater != _chaser:
				_paces[skater] = 1.0
	elif _rush == 1 - side:
		# Caught up the ice: the forwards are late.
		for skater in _order:
			_paces[skater] = 0.7



func _role(side: int, role: String) -> MatchDirector.Skater:
	for skater: MatchDirector.Skater in _groups[side]:
		if skater.role == role:
			return skater
	return null


func _nearest(from: Array, puck: Vector2) -> MatchDirector.Skater:
	var best: MatchDirector.Skater = null
	var shortest := INF
	for skater: MatchDirector.Skater in from:
		var distance := _seen(skater).distance_squared_to(puck)
		if distance < shortest:
			shortest = distance
			best = skater
	return best


## Short-handed.
func _kill(side: int, shape: String, puck: Vector2, backs: Array) -> void:
	var strong := _strong[side]
	if _zones[side] != OUR_END:
		# One man bothers them on the way, the others wait at our blue line.
		_chaser = _order[0] if not _order.is_empty() and _zones[side] == MIDDLE else null
		if _zones[side] == THEIR_END and not _order.is_empty():
			_send(_order[0], Vector2(12.0 if shape == "pressure" else 6.0, puck.y * 0.4))
		for i in range(1, _order.size()):
			_send(_order[i], Vector2(clampf(puck.x - 7.0, -10.0, 0.0), -strong * 3.5))
		_send_backs(backs, Vector2(clampf(puck.x - 9.0, -16.0, -6.5), strong * 5.0), Vector2(clampf(puck.x - 9.5, -17.0, -6.5), -strong * 2.8))
		return
	# Everyone keeps to the closest place of the shape, with the forwards at the top.
	var places: Array = (KILL_SPOTS[shape] as Array).duplicate() if _order.size() + backs.size() > 3 else TRIANGLE.duplicate()
	var slide := Vector2(0, clampf(puck.y * 0.2, -1.7, 1.7))
	var tops: Array = _order.duplicate()
	tops.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return a.player.id < b.player.id)
	backs.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return _lane(a) < _lane(b))
	var placed: Array = tops + backs
	var closest: MatchDirector.Skater = null
	var shortest := INF
	for i in mini(placed.size(), places.size()):
		var spot: Vector2 = places[i] + slide
		var distance := spot.distance_to(puck)
		if distance < shortest:
			shortest = distance
			closest = placed[i]
		# The nearest corner of the shape leans towards the puck.
		_send(placed[i], spot.lerp(puck, 0.0 if distance > 9.0 else 0.18), 0.8)
	if shape == "pressure":
		_chaser = closest
	elif shortest < 3.2:
		_chaser = closest


## Three or four a side: man to man, with lots of room.
func _open_ice(side: int, puck: Vector2, backs: Array) -> void:
	for skater: MatchDirector.Skater in _groups[side]:
		var mark := _sim._find(1 - side, MatchDirector.MARKS[skater.role])
		if mark == null:
			# With other roles out there, everyone just takes a man in turn.
			var others: Array = _groups[1 - side]
			mark = others[(_groups[side] as Array).find(skater) % others.size()] if not others.is_empty() else null
		var man := mark.pos * _sim.attack_direction(side) if mark else puck
		_send(skater, man.lerp(Vector2(-GOAL, 0), 0.25), 0.9 if skater in backs else 0.85)
	_chaser = _nearest(_groups[side], puck)
