class_name Stoppage
extends RefCounted
## What everyone gets up to between the whistle and the next faceoff: coasting, hugging the scorer, shoving in front of
## the net, catching their breath and drifting into place. It changes nothing about the game, and the same game
## always plays out the same way. MatchDirector makes one at every whistle and tells it to move the players.

const STEP := MatchDirector.STEP
## The most a player's speed changes while play is stopped, in m/s². It's more than in play, because he steps out of the way.
const NIMBLE := 12.0
## Moods for which players come close enough to touch.
const CLOSE: Array[String] = ["hug", "shove", "pat"]
## When the hug for a goal breaks up, in seconds after the shot.
const HUG_ENDS := 5.4
## How far out from the boards players skate past their own bench.
const BENCH_LANE := 11.8


## One thing to do. A player does his in order, and drifts towards the faceoff once they're done.
class Act:
	## How he carries himself once he's there, or all along with `on_the_way`.
	var mood := ""
	var on_the_way := false
	## Where to go: a place on the ice, or next to `beside`. Without either he just coasts.
	var spot := Vector2.INF
	var beside: MatchDirector.Skater
	var pace := 2.5
	## Over at this time, or after being there for `hold` seconds.
	var until := 0.0
	var hold := INF
	## Whom he faces when there, or else which way.
	var look: MatchDirector.Skater
	var heading := Vector2.ZERO


## Seconds since the whistle.
var time := 0.0
## How long to wait before everyone lines up.
var pause := 2.2
## The least time for lining up after that.
var line_up := 3.4
## The most interesting place on the ice, for the camera.
var interest := Vector2.ZERO
## Close-ups worth showing: { who (player id), from, until, wide (whether to show the players around him), facing (which way he'll look, or zero) }
var shots: Array[Dictionary] = []
## The side whose bench is waiting for the scorers to skate past, or -1.
var saluting := -1

## What players still have to do, by player id.
var _acts := {}
## Players who will be replaced before the next faceoff.
var _going := {}
var _tired := {}
var _star: MatchDirector.Skater
## Makes every stoppage different.
var _number := 0
## False when nobody lines up afterwards, at the end of a period or the game.
var _lines_up := true


func _init(number: int, lines_up: bool) -> void:
	_number = number
	_lines_up = lines_up


## Decides who does what, from the plays that stopped the game.
func plan(director: MatchDirector, moment: Dictionary) -> void:
	interest = MatchDirector.inside_rink(director.puck, 2.0)
	var found := {}
	for play: Dictionary in moment["plays"]:
		if not found.has(play["play"]):
			found[play["play"]] = play
	for change: Dictionary in moment["after"]:
		for skater in director.skaters:
			if skater.side == change["side"] and skater.role != "G":
				if skater.player.id in change["players"]:
					_going.erase(skater.player.id)
				else:
					_going[skater.player.id] = true
	for skater in director.skaters:
		if skater.role == "G":
			continue
		# Nobody reacts at the same moment.
		_add(skater, "", 0.4 + 0.9 * _pick(skater, "react")).pace = 3.0
		if _pick(skater, "tired") < 0.4:
			_tired[skater.player.id] = true
	if found.has("goal"):
		_plan_goal(director, found["goal"])
	elif found.has("penalty") or found.has("fight"):
		_plan_penalty(director, found["fight"] if found.has("fight") else found["penalty"])
	elif found.has("freeze"):
		_plan_freeze(director, found)
	elif _lines_up:
		_plan_break(director, found)
	if not _lines_up:
		for skater in director.skaters:
			if skater.role != "G":
				_go(skater, director.exit_for(skater), 3.5 + _pick(skater, "pace"), 60.0)


## The game is over: the winners gather round their goalie and the others leave.
func plan_end(director: MatchDirector, winner: int) -> void:
	_lines_up = false
	saluting = -1
	var middle: MatchDirector.Skater
	for skater in director.skaters:
		if skater.side == winner and not skater.leaving and (middle == null or skater.role == "G"):
			middle = skater
	var number := 0
	for skater in director.skaters:
		_acts.erase(skater.player.id)
		if skater.leaving:
			continue
		if skater.side != winner:
			if skater.role == "G":
				_add(skater, "slump", 6.0)
			_go(skater, director.exit_for(skater), 2.2 + _pick(skater, "pace"), INF, "slump").on_the_way = true
		elif skater != middle:
			var act := _add(skater, "hug" if number % 2 == 0 else "pat", INF)
			act.beside = middle
			act.spot = _slot(number, -signf(middle.pos.x if middle.pos.x else 1.0) * Vector2.RIGHT, 0.95)
			act.look = middle
			act.pace = 5.0 + 1.5 * _pick(skater, "pace")
			number += 1
	if middle:
		interest = middle.pos
		if middle.role == "G":
			_go(middle, middle.pos, 1.0, 5.0, "raise").on_the_way = true
		_go(middle, middle.pos, 1.0, INF, "relax" if middle.role == "G" else "hug").on_the_way = true


## Moves everyone for one step. `left` is how long until the puck drops.
func move(director: MatchDirector, left: float) -> void:
	time += STEP
	for skater in director.skaters:
		skater.is_close = false
		if skater.role == "G" and not skater.leaving:
			_mind_net(skater, director, left)
		else:
			_guide(skater, director, left)
	if _star:
		interest = interest.lerp(_star.pos, 0.1)
	if saluting >= 0 and time > HUG_ENDS + 0.5 and not _acts.values().any(func(acts: Array) -> bool: return acts.any(func(act: Act) -> bool: return act.mood.begins_with("tap"))):
		saluting = -1
		_star = null



# --- Deciding who does what ---

func _plan_goal(director: MatchDirector, goal: Dictionary) -> void:
	pause = HUG_ENDS
	# Time to skate past the bench.
	line_up = 8.5
	var side: int = goal["side"]
	var scorer := director.skater_for(goal["player"])
	var beaten: MatchDirector.Skater
	for skater in director.skaters:
		if skater.role == "G" and not skater.leaving:
			if skater.side == side:
				_add(skater, "", 0.7)
				_add(skater, "raise", 3.4)
			else:
				beaten = skater
				_add(skater, "", 1.1)
				_add(skater, "slump", 8.2 + _pick(skater, "slump"))
	var friends: Array[MatchDirector.Skater] = []
	var others: Array[MatchDirector.Skater] = []
	for skater in director.skaters:
		if skater.role == "G" or skater.leaving or skater == scorer:
			continue
		if skater.side == side:
			friends.append(skater)
		else:
			others.append(skater)
	if scorer:
		_star = scorer
		# He curls away from the net towards the boards with an arm up, and the others come to him.
		var way := director.attack_direction(side)
		var across := signf(scorer.pos.y) if absf(scorer.pos.y) > 0.5 else (1.0 if _pick(scorer, "corner") < 0.5 else -1.0)
		var meet := MatchDirector.inside_rink(Vector2(way * (18.5 + 3.5 * _pick(scorer, "meet")), across * 8.6), 2.0)
		meet = scorer.pos + (meet - scorer.pos).limit_length(6.0)
		friends.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return a.pos.distance_squared_to(meet) < b.pos.distance_squared_to(meet))
		var open := meet.direction_to(Vector2(meet.x * 0.6, 0.0))
		var own := _go(scorer, meet, 3.6, HUG_ENDS, "hug")
		own.look = friends[0] if not friends.is_empty() else null
		_salute(director, scorer, meet, 0)
		for i in friends.size():
			var act := _add(friends[i], "hug", HUG_ENDS + 0.15 + 0.25 * i)
			act.beside = scorer
			act.spot = _slot(i, open, 0.78)
			act.look = scorer
			act.pace = 6.0 + 1.5 * _pick(friends[i], "pace")
			_salute(director, friends[i], meet, i + 1)
		saluting = side
		_shoot(scorer, 0.9, 3.1, false, scorer.pos.direction_to(meet))
		_shoot(scorer, 3.1, HUG_ENDS + 0.1, true, open)
	others.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return a.pos.distance_squared_to(interest) < b.pos.distance_squared_to(interest))
	for i in others.size():
		var skater := others[i]
		_going_quietly(skater)
		if i == 0 and beaten and _pick(skater, "comfort") < 0.7:
			# "Never mind."
			_visit(skater, beaten, director, 1.0, "pat", 4.8)
		else:
			var act := _go(skater, skater.pos.lerp(Vector2.ZERO, 0.25 + 0.2 * _pick(skater, "drift")), 1.4 + _pick(skater, "pace"), 4.0 + 2.0 * _pick(skater, "slump"), "slump")
			act.on_the_way = true
	if beaten:
		# From up in the stands, because the scorers are about to skate by.
		_shoot(beaten, HUG_ENDS + 0.1, HUG_ENDS + 2.1)
		shots[-1]["high"] = true


func _going_quietly(skater: MatchDirector.Skater) -> void:
	for act: Act in _acts.get(skater.player.id, []):
		act.mood = "slump"
		act.on_the_way = true


## Past the bench, near to far, with a glove out for everybody.
func _salute(director: MatchDirector, skater: MatchDirector.Skater, from: Vector2, number: int) -> void:
	var half := Benches.half(skater.side)
	var ends: Array[float] = [half * 1.0, half * 10.4]
	if absf(from.x - ends[0]) > absf(from.x - ends[1]):
		ends.reverse()
	var start := _go(skater, Vector2(ends[0], -BENCH_LANE), 8.0 - 0.15 * number, 13.0)
	start.hold = 0.0
	var run := _go(skater, Vector2(ends[1], -BENCH_LANE), 4.8, 13.5, "tap" if ends[1] > ends[0] else "tap_right")
	run.on_the_way = true
	run.hold = 0.0


func _plan_penalty(director: MatchDirector, play: Dictionary) -> void:
	pause = 3.2
	# Time to see him sit down.
	line_up = 7.0
	var guilty := director.skater_for(play["player"])
	var other := director.skater_for(play["other"]) if play.has("other") else null
	if guilty == null:
		return
	interest = guilty.pos
	if other and guilty.pos.distance_to(other.pos) < 9.0:
		_scuffle(guilty, other, (guilty.pos + other.pos) / 2.0, 0.3, 2.6)
		_shoot(guilty, pause - 2.4, pause - 0.2, true)
		return
	# He can't believe it.
	var act := _add(guilty, "shake", 1.6 + 0.5 * _pick(guilty, "argue"))
	act.pace = 1.6
	act.on_the_way = true
	_shoot(guilty, 0.8, 3.0)
	_plan_chats(director)


func _plan_freeze(director: MatchDirector, found: Dictionary) -> void:
	pause = 2.8
	var goalie := director.skater_for(found["freeze"]["player"])
	if goalie == null:
		return
	interest = goalie.pos
	var covered := 1.5 + 0.6 * _pick(goalie, "cover")
	# The shot has to get there first.
	_add(goalie, "", 0.55)
	_add(goalie, "cover", covered)
	_add(goalie, "relax", covered + 2.5)
	var friends: Array[MatchDirector.Skater] = []
	var rivals: Array[MatchDirector.Skater] = []
	for skater in director.skaters:
		if skater.role == "G" or skater.leaving or skater.pos.distance_to(goalie.pos) > 13.0:
			continue
		if skater.side == goalie.side:
			friends.append(skater)
		else:
			rivals.append(skater)
	for group: Array[MatchDirector.Skater] in [friends, rivals]:
		group.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return a.pos.distance_squared_to(goalie.pos) < b.pos.distance_squared_to(goalie.pos))
	var out := -signf(goalie.pos.x)
	var starts_something := not rivals.is_empty() and friends.size() > 1 and rivals[0].pos.distance_to(goalie.pos) < 9.0 and _pick(rivals[0], "scuffle") < 0.55
	if starts_something:
		pause = 3.6
		var spot := goalie.pos + Vector2(out * 2.4, (1.0 if rivals[0].pos.y > goalie.pos.y else -1.0) * 0.9)
		_scuffle(rivals[0], friends[0], spot, 0.35, 3.0)
		# Somebody comes between them, and the rival is sent on his way.
		var peace := _go(friends[1], spot + Vector2(out * 0.9, 0.5), 5.0, 4.4, "shove")
		peace.look = rivals[0]
		_go(rivals[0], spot + Vector2(out * 4.5, signf(spot.y + 0.01) * 3.0), 1.8, 5.4).look = friends[0]
		friends.remove_at(1)
		friends.remove_at(0)
		_shoot(rivals[0], 1.0, 3.5, true)
	for i in mini(friends.size(), 2):
		_visit(friends[i], goalie, director, 1.0 if i == 0 else -1.0, "pat", 4.4 + i * 0.4)
	if not starts_something:
		_shoot(goalie, 1.0, 3.2)
	var shot: Dictionary = found.get("shot", {})
	if not shot.is_empty() and not starts_something and _pick(goalie, "shooter") < 0.5:
		var shooter := director.skater_for(shot["player"])
		if shooter:
			_go(shooter, shooter.pos.lerp(goalie.pos, 0.15), 1.5, 3.5, "slump").look = goalie


## Offside, icing or a puck in the stands: nothing much happens.
func _plan_break(director: MatchDirector, found: Dictionary) -> void:
	_plan_chats(director)
	for what: String in ["offside", "icing", "shot"]:
		if found.has(what):
			var skater := director.skater_for(found[what]["player"])
			if skater and _pick(skater, "shown") < 0.6:
				_shoot(skater, 1.0, 2.9)
			return


## On each team two players who are close to each other meet for a glove tap and a word.
func _plan_chats(director: MatchDirector) -> void:
	for side in 2:
		var best: Array[MatchDirector.Skater] = []
		var shortest := 12.0
		for one in director.skaters:
			for two in director.skaters:
				if one.side != side or two.side != side or one.player.id >= two.player.id or one.role == "G" or two.role == "G" or one.leaving or two.leaving:
					continue
				var distance := one.pos.distance_to(two.pos)
				if distance < shortest and (_acts[one.player.id] as Array).size() < 2 and (_acts[two.player.id] as Array).size() < 2:
					shortest = distance
					best = [one, two]
		if best.is_empty():
			continue
		var gap := best[0].pos.direction_to(best[1].pos) if shortest > 0.1 else Vector2.RIGHT
		var middle := MatchDirector.inside_rink((best[0].pos + best[1].pos) / 2.0 + (best[0].vel + best[1].vel) * 0.5, 2.0)
		for i in 2:
			var way := gap if i == 0 else -gap
			var act := _go(best[i], middle - way * 0.66, 3.4, 5.0, "tap")
			# The glove goes out to the front left.
			act.heading = way.rotated(0.98)
			act.look = best[1 - i]
			act.hold = 1.0


## Two players nose to nose.
func _scuffle(one: MatchDirector.Skater, two: MatchDirector.Skater, middle: Vector2, from: float, until: float) -> void:
	var way := one.pos.direction_to(two.pos) if one.pos.distance_to(two.pos) > 0.1 else Vector2.RIGHT
	# They need the time to get to each other first.
	until = clampf(from + 0.9 + maxf(one.pos.distance_to(middle), two.pos.distance_to(middle)) / 4.5 + 1.5, until, 3.8)
	pause = maxf(pause, until + 0.2)
	for skater: MatchDirector.Skater in [one, two]:
		_acts.erase(skater.player.id)
		_add(skater, "", from)
		var act := _go(skater, middle + way * (-0.37 if skater == one else 0.37), 5.5, until, "shove")
		act.look = two if skater == one else one


## Goes to the goalie, one side or the other of the crease.
func _visit(skater: MatchDirector.Skater, goalie: MatchDirector.Skater, director: MatchDirector, across: float, mood: String, until: float) -> void:
	var out := director.attack_direction(goalie.side)
	var act := _go(skater, goalie.pos + Vector2(out * 1.05, across * 0.85), 3.0 + _pick(skater, "pace"), until, mood)
	act.look = goalie
	act.hold = 1.4


## Places around a player, the first one straight in front of him.
func _slot(number: int, front: Vector2, distance: float) -> Vector2:
	var turns: Array[float] = [0.0, 0.95, -0.95, 1.9, -1.9, 2.8]
	return front.rotated(turns[number % turns.size()]) * distance


func _add(skater: MatchDirector.Skater, mood: String, until: float) -> Act:
	var act := Act.new()
	act.mood = mood
	act.until = until
	if not _acts.has(skater.player.id):
		_acts[skater.player.id] = []
	(_acts[skater.player.id] as Array).append(act)
	return act


func _go(skater: MatchDirector.Skater, spot: Vector2, pace: float, until: float, mood := "") -> Act:
	var act := _add(skater, mood, until)
	act.spot = MatchDirector.inside_rink(spot, 0.5)
	act.pace = pace
	return act


func _shoot(skater: MatchDirector.Skater, from: float, until: float, wide := false, facing := Vector2.ZERO) -> void:
	shots.append({"who": skater.player.id, "from": from, "until": until, "wide": wide, "facing": facing})


## A number from 0 to 1 that is always the same for this player in this stoppage.
func _pick(skater: MatchDirector.Skater, what: String) -> float:
	return (hash([skater.player.id, _number, what]) % 1000) / 1000.0


# --- Doing it ---

func _current(skater: MatchDirector.Skater) -> Act:
	var acts: Array = _acts.get(skater.player.id, [])
	while not acts.is_empty() and time >= (acts[0] as Act).until:
		acts.pop_front()
	return acts[0] if not acts.is_empty() else null


func _guide(skater: MatchDirector.Skater, director: MatchDirector, left: float) -> void:
	var id := skater.player.id
	var act := _current(skater)
	if skater.leaving or (_going.has(id) and act == null):
		if act and left > 1.0:
			_perform(skater, act, director)
		else:
			_leave(skater, director, left)
		return
	var home := director.faceoff_position(skater)
	var distance := skater.pos.distance_to(home)
	# Centres come last. Wingers settle in a little before them.
	var early := 0.95 if skater.role == "C" else (1.2 if skater.role in ["LW", "RW"] else 1.0) + 0.7 * _pick(skater, "early")
	# Someone on his way elsewhere has to turn round first, from where that takes him.
	var way_back := maxf(distance, (skater.pos + skater.vel * 0.6).distance_to(home))
	if act and (not _lines_up or left > way_back / 4.0 + early + 1.0):
		_perform(skater, act, director)
		return
	if not _lines_up:
		_coast(skater, 1.5, director)
		_show(skater, _carry(skater), director)
		return
	if distance < 1.2 or left < distance / 6.0 + early + 0.8:
		# No more curves when there's no time for them.
		# From far away, fresh off the bench, he hurries a little more so as not to be late.
		_settle(skater, home, clampf(distance / maxf(left - 0.8, 0.3) * (1.3 if distance < 15.0 else 1.5), 2.6, 8.5), director if distance > 1.0 and left > 1.2 else null)
		_face(skater, director.faceoff_spot - skater.pos)
		_show(skater, _waiting(skater, left), director)
		if left < 1.4:
			skater.gaze = Vector3(director.faceoff_spot.x, 0.1, director.faceoff_spot.y)
	elif left <= distance / 3.2 + early + 1.4:
		_steer(skater, home, clampf(distance / maxf(left - early - 0.3, 0.4) * 1.15, 1.8, 9.0), director, null, false, 1.8)
		_face(skater, skater.vel)
		_show(skater, _carry(skater), director)
	else:
		# Plenty of time: he wanders around near where he has to be.
		var around := Vector2.from_angle(TAU * _pick(skater, "around") + time * 0.25) * (2.0 + 3.0 * _pick(skater, "far"))
		_steer(skater, MatchDirector.inside_rink(home + around, 1.5), 1.6 + 1.8 * _pick(skater, "pace"), director)
		_face(skater, skater.vel if skater.vel.length() > 0.8 else interest - skater.pos)
		_show(skater, _carry(skater), director)


func _perform(skater: MatchDirector.Skater, act: Act, director: MatchDirector) -> void:
	var there := true
	skater.is_close = act.mood in CLOSE
	if act.spot == Vector2.INF:
		_coast(skater, act.pace, director)
	else:
		# Ahead of someone who is moving, or he would never catch up.
		var target := act.spot + (act.beside.pos + act.beside.vel * 0.7 if act.beside else Vector2.ZERO)
		var distance := skater.pos.distance_to(target)
		skater.is_close = skater.is_close and (skater == _star or distance < 1.6)
		if distance < 0.9 and act.hold > 0.0:
			_settle(skater, target)
		else:
			_steer(skater, target, act.pace, director, act.beside if act.beside else act.look)
		there = distance < (1.3 if act.hold == 0.0 else 0.6)
		if act.mood == "hug" and act.beside == null:
			# The scorer raises his arms round the first one to reach him.
			there = director.skaters.any(func(other: MatchDirector.Skater) -> bool: return other != skater and other.mood == "hug" and other.pos.distance_to(skater.pos) < 1.4)
	if there and act.spot != Vector2.INF:
		if act.hold <= 0.0:
			act.until = time
		act.hold -= STEP
	var is_still := skater.vel.length() < 1.0 or (there and not act.on_the_way)
	if act.heading != Vector2.ZERO and is_still:
		_face(skater, act.heading)
	elif act.look and is_still:
		_face(skater, act.look.pos - skater.pos)
	else:
		_face(skater, skater.vel)
	var shown := act.mood if act.on_the_way or (there and act.spot != Vector2.INF) else ""
	_show(skater, shown if shown != "" else _carry(skater), director)
	if act.look:
		skater.gaze = Vector3(act.look.pos.x, 1.6, act.look.pos.y)


## Off to the bench or the box, in good time but no faster than he needs to.
func _leave(skater: MatchDirector.Skater, director: MatchDirector, left: float) -> void:
	var gate := director.exit_for(skater)
	var distance := skater.pos.distance_to(gate)
	var is_hurt := director.is_hurt(skater.player.id)
	var is_boxed := director.is_boxed(skater.player.id)
	# The camera wants to see a penalised player sit down.
	var pace := clampf(distance / maxf(left - (5.8 if is_boxed else 0.8), 0.6), 3.6 if is_boxed else 3.0 + _pick(skater, "pace"), 8.5)
	if is_hurt:
		pace = clampf(distance / maxf(left, 0.6), 2.0, 6.0)
	if skater.leaving:
		_steer(skater, gate, maxf(pace, 2.0), director, null, distance < 3.0)
	elif distance > 3.5:
		_steer(skater, gate, pace, director)
	else:
		_coast(skater, 0.8, director)
	_face(skater, skater.vel)
	_show(skater, "hurt" if is_hurt else ("slump" if is_boxed else _carry(skater)), director)


func _mind_net(goalie: MatchDirector.Skater, director: MatchDirector, left: float) -> void:
	var act := _current(goalie)
	var far := goalie.pos.distance_to(director.goalie_target(goalie))
	if act == null and far > 6.0:
		# Back from the bench, where he made room for an extra skater.
		_steer(goalie, director.goalie_target(goalie), clampf(far / maxf(left - 1.5, 0.5) * 1.1, 4.0, 8.0), director, null, false, 1.8)
		_face(goalie, goalie.vel)
		_show(goalie, "", director)
	elif act and left > 1.6 and (act.mood != "" or not _lines_up):
		if act.spot == Vector2.INF:
			_settle(goalie, goalie.pos)
			_face(goalie, director.puck - goalie.pos if act.mood == "cover" else Vector2(-goalie.pos.x, 0.0) + interest * 0.5)
		else:
			_perform(goalie, act, director)
		_show(goalie, act.mood, director)
	elif act or left < 1.6:
		# Back in his stance, or still busy with the shot.
		_settle(goalie, director.goalie_target(goalie), 5.0)
		_face(goalie, director.goalie_look(goalie))
		_show(goalie, "", director)
	else:
		# Stretches his legs in front of the net.
		var out := director.attack_direction(goalie.side)
		var home := Vector2(-out * (MatchDirector.GOAL_LINE - 2.0 - _pick(goalie, "far")), sin(time * 0.5 + TAU * _pick(goalie, "phase")) * 1.8)
		_steer(goalie, home, 1.2, director)
		_face(goalie, Vector2(out, 0.0) * 6.0 + interest * 0.3)
		_show(goalie, "relax", director)


func _show(skater: MatchDirector.Skater, mood: String, director: MatchDirector) -> void:
	skater.mood = mood
	# Everyone looks around in his own time: at what's going on, a teammate, the scoreboard or the next faceoff.
	var glance := hash([skater.player.id, _number, int(time / 1.6 + _pick(skater, "blink"))]) % 10
	if glance < 4:
		skater.gaze = Vector3(interest.x, 1.0, interest.y)
	elif glance < 6:
		skater.gaze = Vector3(0.0, 13.0, 0.0)
	elif glance < 8:
		skater.gaze = Vector3(director.faceoff_spot.x, 0.5, director.faceoff_spot.y)
	else:
		skater.gaze = Vector3.INF


## How he holds his stick when there's nothing to do.
func _carry(skater: MatchDirector.Skater) -> String:
	var habit := hash([skater.player.id, _number / 3]) % 10
	return "thighs" if habit < 4 else ("trail" if habit < 8 else "easy")


## In his place, with some time before the puck drops.
func _waiting(skater: MatchDirector.Skater, left: float) -> String:
	if skater.role in ["LD", "RD", "X"]:
		return "" if left < 0.5 + 0.4 * _pick(skater, "lean") else _carry(skater)
	if left < (0.75 if skater.role == "C" else 0.7 + 0.7 * _pick(skater, "lean")):
		return "draw" if skater.role == "C" else "lined_up"
	return "tired" if _tired.has(skater.player.id) and left > 1.6 else _carry(skater)


## Skates towards a place in a curve, the way a gliding player has to, and goes round anyone in the way.
func _steer(skater: MatchDirector.Skater, target: Vector2, pace: float, director: MatchDirector, partner: MatchDirector.Skater = null, at_gate := false, haste := 1.3) -> void:
	var gap := target - skater.pos
	var distance := gap.length()
	var speed := skater.vel.length()
	var way := skater.vel / speed if speed > 0.4 else (gap / distance if distance > 0.01 else skater.facing)
	# Nobody follows a perfect line.
	var sway := sin(time * 0.9 + TAU * _pick(skater, "sway")) * 0.35 * clampf((distance - 3.0) / 6.0, 0.0, 1.0)
	var off := angle_difference(way.angle(), gap.angle() + sway)
	var rate := 1.9 + 2.4 / maxf(speed, 0.6)
	way = way.rotated(clampf(off, -rate * STEP, rate * STEP))
	var wanted := minf(pace, distance * haste) * lerpf(0.4, 1.0, maxf(cos(off), 0.0))
	var velocity := way * move_toward(speed, wanted, (6.5 if pace > 5.0 else 3.6) * STEP)
	if not at_gate:
		velocity = _avoid(skater, velocity, director, partner)
	_move(skater, velocity, 0.0 if skater.leaving else 0.5)


## Turns away from anyone he is about to run into.
func _avoid(skater: MatchDirector.Skater, velocity: Vector2, director: MatchDirector, partner: MatchDirector.Skater = null) -> Vector2:
	var speed := velocity.length()
	for other in director.skaters:
		var apart := skater.pos - other.pos
		if other == skater or other == partner or (skater.is_close and other.is_close) or absf(apart.x) > 7.0 or absf(apart.y) > 7.0:
			continue
		# Where they'll be when they are closest to each other.
		var closing := skater.vel - other.vel
		var soon := clampf(-apart.dot(closing) / maxf(closing.length_squared(), 0.01), 0.0, 0.9)
		var pass_by := apart + closing * soon
		var room := pass_by.length()
		if room < 1.7:
			var away := pass_by / room if room > 0.1 else apart.normalized().orthogonal()
			velocity += away * (1.7 - room) * (14.0 - 8.0 * soon) * STEP
	return velocity.limit_length(maxf(speed, 1.5))


## Lets himself glide on, gently curving and staying off the boards.
func _coast(skater: MatchDirector.Skater, pace: float, director: MatchDirector) -> void:
	var speed := skater.vel.length()
	if speed < 0.2:
		_move(skater, skater.vel * 0.9, 0.5)
		return
	var ahead := skater.pos + skater.vel * 0.9
	var inside := MatchDirector.outside_nets(MatchDirector.inside_rink(ahead, 1.6), 2.4)
	var turn := clampf(angle_difference(skater.vel.angle(), (inside - skater.pos).angle()), -2.4 * STEP, 2.4 * STEP) if not inside.is_equal_approx(ahead) else (_pick(skater, "curve") - 0.5) * STEP
	_move(skater, _avoid(skater, skater.vel.rotated(turn).limit_length(move_toward(speed, pace, 2.4 * STEP)), director), 0.5)


## The last little way, straight to the exact place.
func _settle(skater: MatchDirector.Skater, target: Vector2, quickness := 2.6, director: MatchDirector = null) -> void:
	# Never faster than he can still stop from.
	var wanted := ((target - skater.pos) * 2.6).limit_length(minf(quickness, sqrt(13.0 * skater.pos.distance_to(target))))
	if director:
		# Round whoever stands in between.
		for other in director.skaters:
			var gap := other.pos - skater.pos
			var ahead := gap.dot(wanted.normalized())
			var aside := wanted.normalized().cross(gap)
			if other != skater and ahead > 0.0 and ahead < minf(1.8, skater.pos.distance_to(target) - 0.5) and absf(aside) < 0.95:
				wanted = wanted.rotated((0.95 - absf(aside)) * (-0.8 if aside >= 0.0 else 0.8))
				break
	_move(skater, skater.vel.move_toward(wanted, 8.0 * STEP), 0.4)


func _move(skater: MatchDirector.Skater, velocity: Vector2, margin: float) -> void:
	if MatchDirector.slide_along(skater):
		return
	skater.vel = skater.vel.move_toward(velocity, NIMBLE * STEP)
	skater.accel = (skater.vel - skater.was_vel) / STEP
	skater.pos = MatchDirector.inside_rink(skater.pos + (skater.was_vel + skater.vel) * 0.5 * STEP, margin)
	if skater.role != "G":
		skater.pos = MatchDirector.outside_nets(skater.pos, 1.5)


func _face(skater: MatchDirector.Skater, way: Vector2) -> void:
	if way.length() > 0.3 and skater.down <= 0.0:
		skater.facing = Vector2.from_angle(rotate_toward(skater.facing.angle(), way.angle(), 4.0 * STEP))
