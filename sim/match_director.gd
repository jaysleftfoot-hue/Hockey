class_name MatchDirector
extends RefCounted
## Acts out a game that GameSim has already played. It never decides anything: it reads the recorded
## plays and moves the players and the puck so that each one happens at the right time, by the right
## player, in the right place. Match3D draws it.
##
## It has no nodes, so it can run with or without a view. Positions are Vector2(x, z) in metres and
## match the rink scene. Side 0 is home, 1 is away.

signal announced(text: String)

enum Phase {LINE_UP, PLAY, WHISTLE, FINISHED}
## What the puck is doing: on a stick, on its way to one, sent to a place, or sliding free.
enum Puck {HELD, PASSED, SENT, LOOSE}

const STEP := 0.05

const HALF_LENGTH := 30.48
const HALF_WIDTH := 12.954
const CORNER_RADIUS := 8.534
const GOAL_LINE := 27.127
const BLUE_LINE := 7.77
const END_DOT := Vector2(21.03, 6.7)
const NEUTRAL_DOT := Vector2(6.1, 6.7)

const REACH := 1.2
## From the middle of a player to the blade of his stick.
const STICK := 0.9
## And to a puck on his forehand: this far to his left, and this far in front. In the 3D view everyone shoots left for now.
const BLADE := Vector2(0.32, 1.02)
## A long puck is aimed again when it costs its getter more than this, about in seconds.
const GOOD_ENOUGH := 4.0
## The share of checks that are finished along the boards, as most of them are in real games.
const HITS_AT_BOARDS := 0.75
## How close two players can get.
const BODY := 1.0
## The puck isn't dropped before everyone had the time to get there, but it never takes longer than this many seconds.
const LONGEST_LINE_UP := 7.5
## From further away than this a defender skates to where he can cut the puck carrier off, and from here on he takes the man.
const ANGLE_FROM := 4.0
## How hard each kind of shot is for an average shooter, in m/s, and how much that varies.
const SHOT_SPEEDS := {"point": Vector2(33, 4), "outside": Vector2(27, 4), "slot": Vector2(25, 3), "crease": Vector2(14, 3), "empty_net": Vector2(24, 2)}
## The softest and hardest a puck gets away, for each way it can happen.
const LOOSE_SPEEDS := {"loose": Vector2(2, 10), "block": Vector2(4, 15), "rebound": Vector2(4, 14)}
## Where a goalie stops pucks in each save animation: how far to his right (the glove is on his left), how high, and how
## far in front of him.
## The share of missed shots that ring off a post.
const OFF_THE_POST := 0.1
const SAVES := {
	"save": [Vector3(0.0, 0.12, 0.42), Vector3(0.42, 0.14, 0.32), Vector3(-0.42, 0.14, 0.32), Vector3(0.05, 0.62, 0.36)],
	"glove": [Vector3(-0.80, 1.08, 0.45)], "blocker": [Vector3(0.62, 0.75, 0.55)],
}
## How long before the puck gets there a goalie makes his move, and how long before letting go a passer does.
const SAVE_TIME := 0.15
## How far inside the blue line the attackers stay while they keep the puck in, in metres.
const HOLD_LINE := 1.7
## In m/s.
const HARDEST_PASS := 32.0
## How long before the shoulder lands the hitter's move begins.
const CHECK_TIME := 0.28
## How far a goalie lets the play move away from where he's standing before he pushes across: usually, and with a shot coming.
const GOALIE_PATIENCE := 0.24
const GOALIE_READY := 0.07
## How far from the middle of the net he goes when he stands right in front of the line, and further out, so that he never
## stands in a post. And how far he turns away from the ice in front of him, in radians.
const GOALIE_WIDE := Vector2(0.42, 0.95)
const GOALIE_TURN := 1.05
const PASS_MOVE := 0.1
## The top speed of a goalie sliding across, and how quickly he pushes off, in m/s and m/s².
const GOALIE_SPEED := 4.2
const GOALIE_PUSH := 11.0
## Time from starting a shot to the puck leaving. Matches the shoot animation.
const WINDUP_TIME := 0.35
## How long each pass in a planned move needs, and how long the last player keeps the puck.
const PASS_TIME := 0.8
const HOLD_TIME := 0.5
## How fast someone goes on skating with the puck while he waits to pass it, in m/s.
const CARRY_PACE := 5.0
## Fresh players come over the boards this long before the engine counts them as on the ice.
const CHANGE_LEAD := 4.5
## The same right after a faceoff, so that whoever took it is still on the ice for it.
const FACEOFF_LEAD := 3.0
## How quickly someone gets up to speed before he comes over the blue line, in m/s².
const RUN_UP := 4.2
## Players look this far ahead for something they have to do.
const AHEAD := 9.0
## How long icing pucks are on their way.
const ICING_TIME := 1.7

## The plays that belong to whoever has the puck.
const PUCK_PLAYS: Array[String] = ["breakout", "entry", "cycle", "shot", "loose", "giveaway", "takeaway", "clear", "icing", "offside", "out_of_play"]
## The places a team fills, by how many skaters it has.
const PLACES := {
	3: ["C", "LW", "LD"], 4: ["C", "LW", "LD", "RD"], 5: ["C", "LW", "RW", "LD", "RD"], 6: ["C", "LW", "RW", "LD", "RD", "X"],
}
## Who each role covers when defending.
const MARKS := {"C": "C", "LW": "RD", "RW": "LD", "LD": "RW", "RD": "LW", "X": "X"}
const LANE := {"C": 0.0, "LW": -7.0, "RW": 7.0, "LD": -5.0, "RD": 5.0, "X": 2.5, "G": 0.0}


class Skater:
	var player: Player
	var side := 0
	var role := ""
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var facing := Vector2.RIGHT
	## On the way off the ice.
	var leaving := false
	## Someone has already come on for him, but he still finishes what he's doing.
	var is_extra := false
	## For goalies: whether he's on his way across.
	var slides := false
	## The last big move ("shoot", "pass" or "save") and how many there have been, for the view to animate.
	var move := ""
	var move_count := 0
	## Where he was and how fast he went before this step, for the view to draw what is in between.
	var was := Vector2.ZERO
	var was_vel := Vector2.ZERO
	## How his speed is changing, in m/s².
	var accel := Vector2.ZERO
	## Whether he is skating backwards, facing the play.
	var backs_up := false
	## Where he's heading. It follows where he should be with a little delay.
	var aim := Vector2.INF
	## How fast his body is turning, in radians a second.
	var spin := 0.0
	## What bumps and checks have done to his speed since the view last looked. The view clears it.
	var knock := Vector2.ZERO
	## Seconds left off balance, and seconds left on the ice after a fall.
	var stagger := 0.0
	var down := 0.0
	var falls := 0
	## How long this fall keeps him down altogether, and the last part of it, spent getting up.
	var down_for := 0.0
	var up_for := 0.0
	## How he carries himself while play is stopped, such as "hug" or "tired", for the view to act out. See Stoppage.
	var mood := ""
	## What he's looking at while play is stopped, or infinite for nothing in particular.
	var gaze := Vector3.INF
	## Whether he means to touch someone: a hug, a shove or a pat on the pads.
	var is_close := false
	## The post a goalie is hugging: 1 for the one on his left, -1 for the right and 0 for neither, and whether he is down on
	## the ice there. See ReadingPlay.
	var post := 0
	var is_low := false
	## Where a goalie thinks the puck is, or infinite when he just looks at it.
	var sees := Vector2.INF

	func start_move(name: String) -> void:
		move = name
		move_count += 1

	func place(spot: Vector2) -> void:
		pos = spot
		was = spot
		was_vel = vel
		accel = Vector2.ZERO

	## Where to draw him, `ahead` seconds into the step that was just made.
	func seen(ahead: float) -> Vector2:
		return was.cubic_interpolate(pos, pos - was_vel * STEP * 2.0, was + vel * STEP * 2.0, clampf(ahead / STEP, 0.0, 1.0))


## The finished game. Until the end, only `goals` and `shots` are safe to show.
var result: GameResult
var goals: Array[int] = [0, 0]
var shots: Array[int] = [0, 0]
var phase := Phase.LINE_UP
var period := 1
## Seconds left in the period.
var clock := 0.0
## Everyone who can be seen, including players coming on and going off.
var skaters: Array[Skater] = []
var puck := Vector2.ZERO
var puck_vel := Vector2.ZERO
var puck_height := 0.0
var carrier: Skater
## The side that just scored, or -1. Lasts until the next faceoff.
var celebrating := -1
## Everyone in uniform, by side.
var dressed: Array[Array] = [[], []]
## The player who just got a penalty, until the next faceoff.
var sent_off: Player
## Who scored the latest goal.
var scorer: Player
## What everyone is up to while play is stopped, or null.
var stoppage: Stoppage
## Whether the puck is on its way over the glass. It's announced once it's there.
var _goes_out := false
var _line_wait := 0.0
var faceoff_spot := Vector2.ZERO
## For the tests: how far the puck had to be moved by force, how far shots were from the recorded
## place, and how many plays were acted out.
var jumps: Array[float] = []
## The same for plays that went on although the puck was still this far from whoever made them.
var lates: Array[float] = []
var shot_errors: Array[float] = []
var acted := {}
## How often things happened to the puck and the players along the way, also for the tests.
var tally := {}
## What was hit hard during the last step, for the view: { what ("body", "boards", "glass", "post" or "net"), at (x, height, z), speed }
var thuds: Array[Dictionary] = []

var _rules: Dictionary
var _teams: Array[Team]
var _players := {}
## Only for how things look. It has nothing to do with the result.
var _look := RandomNumberGenerator.new()
## Plays that happen at the same moment: { period, time, plays, before (changes on the fly),
## after (changes during a stoppage), main (the play with the puck), stops, faceoff }
var _moments: Array[Dictionary] = []
var _next := 0
var _now := 0.0
var _length := 0.0
var _wait := 0.0
var _overtime := false
## Seconds played in earlier periods.
var _played := 0.0
## Who is in the penalty box: player id -> { side, seat, until, ends }. Times count from the start of the game, and
## `ends` holds when each minor that leaves the team short is over.
var _box := {}
## The strength() to show until a power play goal is in the net, so that the graphic doesn't tell it early.
var _strength_held := {}
## Who sits where on each bench, by player id. 0 is an empty seat.
var _seats: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
## Hurt players, who don't come back to the bench.
var _gone := {}
## When the players who come on next do so.
var _due := {}
var _changes_started := false

var _puck_state := Puck.LOOSE
var _left := 0.0
var _target := Vector2.ZERO
var _target_height := 0.0
var _speed_after := Vector2.ZERO
var _loose_for := 0.0
## The puck while nobody has it, and where it was during the last step.
var _body := PuckMotion.new()
var _trail := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
## How the puck has just got away: "loose", "rebound", "block", "dump", "clear", "miss" or nothing. Once it's clear who
## gets it next, _aim_release() sends it where he can. And the side it got away from.
var _release := ""
var _released_by := 0
## Where the next player means to get the puck, or infinite if he just goes after it.
var _meet_at := Vector2.INF
## Time until the players look again who gets to a loose puck first.
var _look_again := 0.0
## How far the puck still is from the blade of whoever just got it.
var _gather := Vector2.ZERO
## Time until a pass leaves the stick, or infinite, and how long the passer has waited for an opening.
var _passing := INF
var _waited := 0.0
var _shot_speed := 25.0
## The goalie's next move: { goalie, name, in (seconds) }
var _save := {}
## How often the puck was sent on its way, so that the view notices each time.
var launches := 0
## Who just let go of the puck. For one more step the view shows it on his stick.
var _last_stick: Skater
## The goalie who has frozen the puck, until the next faceoff.
var _covering: Skater
## A body check that is about to land: { hitter, target, tried (seconds) }
var _check := {}
## What to do when a shot gets there. Empty when none is on its way.
var _shot := {}
## Who should have the puck, in order. The last one makes the next play.
var _chain: Array[Skater] = []
var _pass_at := 0.0
var _possession := 0
var _place := Vector2.ZERO
## How fast, and which way, he is still going when he gets there with the puck to skate on.
var _onwards := Vector2.ZERO
var _actor: Skater
var _sent_early := false
var _wound_up := false
## Skaters with somewhere to be for the next play besides the puck: { skater, spot, from (time) }
var _errands: Array[Dictionary] = []
## Who is over the blue line before the puck in the offside that comes next.
var _early: Skater
var _stop := {}
## Who has something to do soon, and where: player id -> { spot, at (time) }
var _jobs := {}
## Where plays that are still to come happen, by their place in _moments.
var _spots := {}
## Where everyone without a part in the next play stands.
var _systems := Systems.new()
## How well everyone reads the play.
var reading := ReadingPlay.new()
## Acts out what penalties are called for.
var foul_play := FoulPlay.new()


func _init(home: Team, away: Team, rules: Dictionary, played: GameResult) -> void:
	assert(not played.plays.is_empty(), "The game has to be recorded to be watched.")
	_rules = rules
	_teams = [home, away]
	result = played
	_look.seed = hash([home.id, away.id, played.plays.size(), played.shots])
	for team in _teams:
		for player in team.everyone():
			_players[player.id] = player
	_read_plays()
	_find_dressed()
	for side in 2:
		_seats[side].resize(Benches.SEATS)
	_start_period()


func is_finished() -> bool:
	return phase == Phase.FINISHED


func is_overtime() -> bool:
	return _overtime


func period_text() -> String:
	if not _overtime:
		return "P%d" % period
	var extra := period - int(_rules["periods"])
	return "OT" if extra == 1 else "%dOT" % extra


## Which way a side is shooting: 1 towards +x, -1 towards -x. Teams swap ends each period.
func attack_direction(side: int) -> float:
	return 1.0 if (side == 0) == (period % 2 == 1) else -1.0


func time_to_faceoff() -> float:
	return _wait if phase == Phase.LINE_UP else 0.0


func is_hurt(id: int) -> bool:
	return _gone.has(id)


func is_boxed(id: int) -> bool:
	return _box.has(id)


## Such as "HFX power play" or "IND empty net", or nothing.
func situation() -> String:
	var counts: Array[int] = [0, 0]
	var nets: Array[int] = [0, 0]
	for skater in skaters:
		if skater.leaving or skater.is_extra:
			continue
		if skater.role == "G":
			nets[skater.side] += 1
		else:
			counts[skater.side] += 1
	var texts: Array[String] = []
	for side in 2:
		if nets[side] == 0:
			counts[side] -= 1
	if counts[0] != counts[1]:
		texts.append("%s power play" % _teams[0 if counts[0] > counts[1] else 1].id)
	for side in 2:
		if nets[side] == 0:
			texts.append("%s empty net" % _teams[side].id)
	return ", ".join(texts)


## For the score graphic: { skaters (per side, without the extra one for a goalie), left (seconds until that changes,
## or 0 when nobody is short), empty (per side, whether the goalie is off) }.
func strength() -> Dictionary:
	if not _strength_held.is_empty():
		return _strength_held
	var out: Array[Array] = [[], []]
	for entry: Dictionary in _box.values():
		var ends: Array = (entry["ends"] as Array).filter(func(end: float) -> bool: return end > _played + _now)
		if not ends.is_empty():
			out[entry["side"]].append(float(ends[-1]) - _played - _now)
	var base := int(_rules["overtime_skaters"]) if _overtime else 5
	var counts: Array[int] = [0, 0]
	var left := INF
	for side in 2:
		out[side].sort()
		var short := mini(out[side].size(), 2)
		var more := maxi(mini(out[1 - side].size(), 2) - short, 0)
		# As in GameSim: with few skaters the other team gets an extra one instead.
		counts[side] = 5 - short if base == 5 else mini(base + more, 5)
		if short > 0:
			left = minf(left, out[side][out[side].size() - short])
	var empty: Array[bool] = [true, true]
	for skater in skaters_on_ice():
		if skater.role == "G":
			empty[skater.side] = false
	return {"skaters": counts, "left": 0.0 if left == INF else left, "empty": empty}


func skaters_on_ice() -> Array[Skater]:
	return skaters.filter(func(skater: Skater) -> bool: return not skater.leaving)


## Whether play has stopped and nobody lines up again: the end of a period or the game.
func is_period_over() -> bool:
	return phase == Phase.WHISTLE and (_stop["faceoff"] as Dictionary).is_empty()


## How much of the period is left, from 0 to 1.
func clock_share() -> float:
	return clampf(clock / _length, 0.0, 1.0) if _length > 0.0 else 0.0


## Whether a goalie has the puck in his glove or under him, where nobody sees it.
func is_covered() -> bool:
	if _covering == null:
		return false
	return _covering.move == "glove" or _covering.mood == "cover"


## Where to draw the puck, `ahead` seconds into the step that was just made: (x, height, z).
func puck_seen(ahead: float) -> Vector3:
	var at := clampf(ahead / STEP, 0.0, 1.0) * (_trail.size() - 1)
	var from := mini(int(at), _trail.size() - 2)
	return _trail[from].lerp(_trail[from + 1], at - from)


func step() -> void:
	for skater in skaters:
		skater.was = skater.pos
		skater.was_vel = skater.vel
	thuds.clear()
	var from := Vector3(puck.x, puck_height, puck.y)
	_trail.clear()
	_step()
	foul_play.update(self)
	if _trail.size() < 2:
		_trail = PackedVector3Array([from, Vector3(puck.x, puck_height, puck.y)])


func _step() -> void:
	match phase:
		Phase.LINE_UP:
			_wait -= STEP
			stoppage.move(self, _wait)
			_keep_apart()
			_clear_bench()
			if _wait <= 0.0:
				_drop_puck()
		Phase.PLAY:
			var moment := _moments[_next]
			_now = minf(_now + STEP, moment["time"])
			clock = _length - _now
			if not _changes_started and _now >= float(moment["time"]) - _change_lead():
				_changes_started = true
				for change: Dictionary in moment["before"]:
					_change(change)
				if _actor == null and not (moment["main"] as Dictionary).is_empty():
					# The player who makes the next play has just come on.
					_plan()
				elif not (moment["before"] as Array).is_empty():
					# Whoever has just come on may have something to do as well.
					_errands.clear()
					_plan_errands(moment, moment["main"], _possession)
			_change_early()
			_move_skaters()
			_move_puck()
			_try_check()
			_clear_bench()
			_let_out()
			if _now >= float(moment["time"]) and not _awaits_line(moment["main"]):
				_act(moment)
		Phase.WHISTLE:
			_wait -= STEP
			_move_puck()
			_try_check()
			stoppage.move(self, _wait + stoppage.line_up)
			_keep_apart()
			_clear_bench()
			if _wait <= 0.0:
				_after_whistle()
		Phase.FINISHED:
			# The winners celebrate for as long as anyone watches.
			stoppage.move(self, INF)
			_keep_apart()
			_clear_bench()


## An offside isn't called until the puck is over the blue line too. Never waits long.
func _awaits_line(main: Dictionary) -> bool:
	if main.get("play", "") != "offside" or puck.x * attack_direction(main["with"]) > BLUE_LINE:
		_line_wait = 0.0
		return false
	_line_wait += STEP
	return _line_wait < 1.5


func run_to_end() -> void:
	while not is_finished():
		step()


## Shows the final score straight away.
func skip_to_end() -> void:
	if not is_finished():
		_finish()


# --- Reading the game ---

func _read_plays() -> void:
	var moment := {}
	for play in result.plays:
		if moment.is_empty() or moment["period"] != play["period"] or moment["time"] != play["time"]:
			moment = {"period": play["period"], "time": play["time"], "plays": [], "before": [], "after": [], "main": {}, "stops": false, "faceoff": {}}
			_moments.append(moment)
		(moment["plays"] as Array).append(play)
		match play["play"]:
			"faceoff":
				moment["faceoff"] = play
				moment["stops"] = true
			"period_end":
				moment["stops"] = true
			"change":
				# Changes come before the play they are noted with, unless that play stopped the game.
				var is_after: bool = not (moment["main"] as Dictionary).is_empty() or moment.has("called")
				(moment["after" if is_after else "before"] as Array).append(play)
			"penalty", "fight", "period", "out_of_play", "freeze":
				moment["called"] = true
		if play["play"] in PUCK_PLAYS and (moment["main"] as Dictionary).is_empty():
			moment["main"] = play


func _find_play(moment: Dictionary, what: String) -> Dictionary:
	for play: Dictionary in moment["plays"]:
		if play["play"] == what:
			return play
	return {}


# --- Periods and stoppages ---

func _start_period() -> void:
	var moment := _moments[_next]
	period = moment["period"]
	_overtime = period > int(_rules["periods"])
	_length = float(_rules["overtime_minutes" if _overtime else "period_minutes"]) * 60.0
	_now = 0.0
	clock = _length
	skaters.clear()
	_stop = moment
	for play: Dictionary in moment["plays"]:
		_systems.hear(play)
		if play["play"] == "injury":
			_tell_injury(play)
	for id: int in _box.keys():
		if float(_box[id]["until"]) <= _played:
			_box.erase(id)
	for change: Dictionary in moment["before"] + moment["after"]:
		_change(change)
	for side in 2:
		for player: Player in dressed[side]:
			if skater_for(player.id) == null and not _box.has(player.id):
				_take_seat(player.id, side, 0.0 if player.position == "G" else Benches.half(side) * 99.0)
	stoppage = Stoppage.new(_next, true)
	_choose_faceoff_spot()
	_set_faceoff(2.6, 2.6)
	for skater in skaters:
		skater.place(faceoff_position(skater))
		skater.facing = Vector2(attack_direction(skater.side), 0)


func _choose_faceoff_spot() -> void:
	var attacking: int = _stop["faceoff"]["attacking"]
	var across := 1.0 if puck.y > 0.0 or (puck.y == 0.0 and _look.randf() < 0.5) else -1.0
	if attacking >= 0:
		faceoff_spot = Vector2(attack_direction(attacking) * END_DOT.x, END_DOT.y * across)
	elif not _find_play(_stop, "period").is_empty() or not _find_play(_stop, "goal").is_empty():
		faceoff_spot = Vector2.ZERO
	else:
		faceoff_spot = Vector2(NEUTRAL_DOT.x * (1.0 if puck.x > 0.0 else -1.0), NEUTRAL_DOT.y * across)


func _set_faceoff(shortest: float, longest: float) -> void:
	phase = Phase.LINE_UP
	var drop: Dictionary = _stop["faceoff"]
	# Whoever takes the faceoff stands in the middle.
	for key: String in ["player", "other"]:
		var taker := skater_for(drop[key])
		var middle := _find(taker.side, "C") if taker else null
		if middle and middle != taker:
			middle.role = taker.role
			taker.role = "C"
	var furthest := 0.0
	for skater in skaters:
		if not skater.leaving:
			furthest = maxf(furthest, skater.pos.distance_to(faceoff_position(skater)))
	_wait = clampf(furthest / 5.0 + 2.6, shortest, longest)
	carrier = null
	celebrating = -1
	_shot = {}
	_errands.clear()
	_chain.clear()
	_puck_state = Puck.LOOSE
	_check = {}
	_save = {}
	_release = ""
	_covering = null
	puck = faceoff_spot
	_launch(Vector3.ZERO, Puck.LOOSE, INF)


func _drop_puck() -> void:
	phase = Phase.PLAY
	sent_off = null
	stoppage = null
	for skater in skaters:
		skater.mood = ""
		skater.gaze = Vector3.INF
		skater.is_close = false
	_count("faceoff")
	_give(skater_for(_stop["faceoff"]["player"]))
	_stop = {}
	_next += 1
	_plan()


func faceoff_position(skater: Skater) -> Vector2:
	var direction := attack_direction(skater.side)
	if skater.role == "G":
		return Vector2(-direction * (GOAL_LINE - 1.0), 0)
	var back: float = {"C": 0.9, "LW": 1.0, "RW": 1.0, "LD": 6.0, "RD": 6.0, "X": 4.0}[skater.role]
	# In front of their own net rather than behind it.
	back = minf(back, 25.0 + direction * faceoff_spot.x)
	return inside_rink(faceoff_spot + Vector2(-direction * back, direction * float(LANE[skater.role]) * 0.75), 0.5)


## The play has been dead for a moment. Lines up again, or ends the period or the game.
func _after_whistle() -> void:
	_goes_out = false
	if not (_stop["faceoff"] as Dictionary).is_empty():
		for change: Dictionary in _stop["after"]:
			_change(change)
		_set_faceoff(stoppage.line_up, maxf(stoppage.line_up, LONGEST_LINE_UP))
	elif not _find_play(_stop, "final").is_empty():
		_finish()
	else:
		_next += 1
		_played += _length
		puck = Vector2.ZERO
		_start_period()


func _finish() -> void:
	phase = Phase.FINISHED
	goals = result.goals.duplicate()
	shots = result.shots.duplicate()
	carrier = null
	celebrating = result.winner()
	_launch(Vector3.ZERO, Puck.LOOSE, INF)
	sent_off = null
	_shot = {}
	stoppage = Stoppage.new(_moments.size(), false)
	stoppage.plan_end(self, result.winner())
	if result.decided_in == "SO":
		announced.emit("%s win the shootout" % _teams[result.winner()].name)
	else:
		announced.emit("Final")


# --- Acting out the plays ---

func _act(moment: Dictionary) -> void:
	var main: Dictionary = moment["main"]
	_errands.clear()
	if not _shot.is_empty():
		_finish_shot()
	if not main.is_empty() and _actor and carrier != _actor and not _sent_early:
		var gap := puck.distance_to(_stick_of(_actor))
		if gap > REACH and main["play"] != "shot":
			# It gets to him a moment late, or goes on from where it is. Nobody can tell, and a puck that jumps everyone can see.
			lates.append(gap)
		else:
			if gap > REACH:
				jumps.append(gap)
			_give(_actor)
	var stops: bool = moment["stops"]
	for play: Dictionary in moment["plays"]:
		if play["play"] != "faceoff":
			_count(play["play"])
		_systems.hear(play)
		match play["play"]:
			"breakout", "cycle":
				pass
			"entry":
				if not play["control"]:
					_let_go("dump")
			"shot":
				_shoot(play, moment)
			"loose", "giveaway":
				_let_go("loose")
			"takeaway":
				_steal(skater_for(play["player"]))
			"clear":
				_let_go("clear")
			"icing":
				announced.emit("Icing, %s" % _teams[play["side"]].name)
			"offside":
				announced.emit("Offside, %s" % _teams[play["side"]].name)
			"out_of_play":
				if _find_play(moment, "shot").is_empty():
					# Chipped up the boards, and it takes off.
					var side := signf(puck.y) if puck.y != 0.0 else 1.0
					_send_out(Vector2(attack_direction(play["with"]) * _look.randf_range(0.7, 1.6), side), _look.randf_range(15.0, 19.0))
				_goes_out = true
			"hit":
				_hit(play)
			"penalty", "fight":
				_call_penalty(play)
			"injury":
				_tell_injury(play)
			"misplay":
				announced.emit("%s loses the puck behind his net" % (_players[play["player"]] as Player).last_name)
			"goalie_pulled":
				announced.emit("%s pull their goalie" % _teams[play["side"]].name)
			"goal":
				if play["strength"] == "PP":
					_strength_held = strength() if not _shot.is_empty() else {}
					_end_minor(1 - int(play["side"]))
			"period_end":
				if _find_play(moment, "goal").is_empty():
					announced.emit("End of overtime" if _overtime else "End of period %d" % period)
	if stops:
		reading.rest()
		_stop = moment
		_actor = null
		_chain.clear()
		_release = ""
		phase = Phase.WHISTLE
		var lines_up := not (moment["faceoff"] as Dictionary).is_empty()
		if lines_up:
			_choose_faceoff_spot()
		stoppage = Stoppage.new(_next, lines_up)
		stoppage.plan(self, moment)
		_wait = stoppage.pause
		return
	for change: Dictionary in moment["after"]:
		_change(change)
	_next += 1
	_plan()


## Lifts the puck over the glass in this direction.
func _send_out(way: Vector2, speed: float) -> void:
	way = way.normalized()
	var distance := _way_out(puck, way) + 0.5
	var to := puck + way * distance
	_send(Vector3(to.x, _look.randf_range(3.1, 3.7), to.y), PuckMotion.flight_time(distance, speed))
	_body.may_leave = true


## How far it is to the boards in this direction.
func _way_out(from: Vector2, way: Vector2) -> float:
	var distance := 0.0
	while distance < 60.0 and inside_rink(from + way * distance, 0.0).is_equal_approx(from + way * distance):
		distance += 0.25
	return distance


func _count(what: String) -> void:
	acted[what] = int(acted.get(what, 0)) + 1


func _either() -> float:
	return 1.0 if _look.randf() < 0.5 else -1.0


func _call_penalty(play: Dictionary) -> void:
	var player: Player = _players[play["player"]]
	sent_off = player
	var minutes: int = play.get("minutes", 5)
	_send_to_box(player, play["side"], minutes, not play.has("other"))
	if play.has("other"):
		var other: Player = _players[play["other"]]
		_send_to_box(other, 1 - int(play["side"]), minutes, false)
		announced.emit("%s: %s and %s" % ["Fight" if play["play"] == "fight" else "Roughing", player.last_name, other.last_name])
	else:
		announced.emit("%s: #%d %s, %d minutes for %s" % [_teams[play["side"]].name, player.number, player.last_name, play["minutes"], play["foul"]])


## He goes at once, while everyone else waits for the faceoff.
func _send_to_box(player: Player, side: int, minutes: int, short: bool) -> void:
	var taken: Array = []
	for other: Dictionary in _box.values():
		if other["side"] == side:
			taken.append(other["seat"])
	var seat := 0
	while seat in taken:
		seat += 1
	var now := _played + _now
	var ends: Array[float] = []
	if short:
		for i in minutes / 2:
			ends.append(now + (i + 1) * 120.0)
	var skater := skater_for(player.id)
	if skater:
		skater.leaving = true
	_box[player.id] = {"side": side, "seat": seat, "until": now + minutes * 60.0, "ends": ends}


## A power play goal lets the first minor out early, as in GameSim.
func _end_minor(side: int) -> void:
	var now := _played + _now
	var first := {}
	for entry: Dictionary in _box.values():
		entry["ends"] = (entry["ends"] as Array).filter(func(end: float) -> bool: return end > now)
		if entry["side"] == side and not entry["ends"].is_empty() and (first.is_empty() or entry["ends"][0] < first["ends"][0]):
			first = entry
	if first.is_empty():
		return
	var saved: float = first["ends"].pop_front() - now
	for i in first["ends"].size():
		first["ends"][i] -= saved
	first["until"] = first["ends"][-1] if not first["ends"].is_empty() else now


## Players who have served their time and aren't needed on the ice skate across to their bench.
func _let_out() -> void:
	for id: int in _box.keys():
		var entry: Dictionary = _box[id]
		if float(entry["until"]) > _played + _now or skater_for(id):
			continue
		var skater := _add(id, entry["side"], "")
		skater.leaving = true


func _tell_injury(play: Dictionary) -> void:
	_gone[play["player"]] = true
	announced.emit("%s: %s is hurt and leaves the game" % [_teams[play["side"]].name, (_players[play["player"]] as Player).full_name()])


# --- Body checks ---

## The hitter lands his check now, or as soon as he gets there.
func _hit(play: Dictionary) -> void:
	var hitter := skater_for(play["player"])
	var target := skater_for(play["other"])
	if hitter and target:
		_check = {"hitter": hitter, "target": target, "tried": 0.0}
		_try_check()


func _try_check() -> void:
	if _check.is_empty():
		return
	var hitter: Skater = _check["hitter"]
	var target: Skater = _check["target"]
	var room := hitter.pos.distance_to(target.pos) - BODY - 0.4
	var closing := (hitter.vel - target.vel).dot(hitter.pos.direction_to(target.pos))
	if room < maxf(closing, 0.5) * CHECK_TIME and not _check.has("begun"):
		# He stops skating and gets low just before the shoulder lands.
		_check["begun"] = true
		hitter.start_move("check")
	if room > 0.0:
		_check["tried"] += STEP
		if _check["tried"] > 2.6:
			_count_up("missed_hits")
			_check = {}
		return
	_check = {}
	var way := hitter.pos.direction_to(target.pos) if hitter.pos != target.pos else hitter.facing
	var chance := (hash([_next, target.player.id, result.plays.size()]) % 1000) / 1000.0
	# On top of his speed he drives through with his legs and shoulder. Few checks are at full force.
	var force := lerpf(1.8, 6.5, chance * chance) * (0.65 + hitter.player.rating("checking") * 0.005)
	var drive := way * maxf(force - maxf((hitter.vel - target.vel).dot(way), 0.0) * 0.5, 0.6)
	var after := Contact.collide(hitter.vel + drive, target.vel, Contact.weight(hitter.player), Contact.weight(target.player), way)
	var change := after[1] - target.vel
	var balance := (target.player.rating("skating") + target.player.rating("checking")) / 2.0
	var may_fall := target != carrier and target.role != "G" and not target in _chain and not _is_needed(target, Contact.DOWN_TIME + 1.5)
	var ahead := target.pos + way * Contact.NEAR_BOARDS
	var skates := target.vel.normalized() if target.vel.length() > 0.8 else target.facing
	var tips := Contact.tipping(change, skates, target.facing, (hitter.pos - target.pos).dot(target.facing) > 0.0)
	var is_on_boards := not inside_rink(ahead, 0.3).is_equal_approx(ahead)
	if is_on_boards:
		# Pinned: the boards stop what the check gave him, and that is a second hit, square into his chest.
		var wall := ahead.direction_to(inside_rink(ahead, 0.3))
		var into := maxf(-(after[1]).dot(wall), 0.0)
		tips = Vector2(tips, into * (1.0 + Contact.BOARDS_BOUNCE) * 0.45).length()
		change += wall * into * (1.0 + Contact.BOARDS_BOUNCE)
	# How hard it was is the whole change of speed. Whether he stays up is how much of it tipped him over.
	var how := Contact.result(tips, balance, may_fall)
	how["kind"] = Contact.result(change.length(), balance, false)["kind"]
	_count_up("hit_" + str(how["kind"]))
	if is_on_boards:
		_count_up("hit_on_boards")
		thuds.append({"what": "body", "at": Vector3(target.pos.x, 1.2, target.pos.y), "speed": change.length()})
	_bump(target, change)
	_bump(hitter, after[0] - drive - hitter.vel)
	target.stagger = maxf(target.stagger, how["stagger"])
	if how["falls"]:
		_count_up("falls")
		target.falls += 1
		var fall := Contact.fall_time(target.vel.length(), tips, balance)
		target.down = fall["total"]
		target.down_for = fall["total"]
		target.up_for = fall["up"]


func _bump(skater: Skater, change: Vector2) -> void:
	skater.vel += change
	skater.knock += change


## Whether a player has something to do in the coming seconds, so that he can't be lying on the ice.
func _is_needed(skater: Skater, seconds: float) -> bool:
	for i in range(_next + 1, _moments.size()):
		var moment := _moments[i]
		if moment["period"] != period or moment["stops"]:
			return true
		for play: Dictionary in moment["plays"]:
			if play.get("player", 0) == skater.player.id or play.get("other", 0) == skater.player.id:
				return true
		if float(moment["time"]) > _now + seconds:
			return false
	return true


func _count_up(what: String) -> void:
	tally[what] = int(tally.get(what, 0)) + 1


# --- Letting go of the puck ---

## The puck comes off one stick and onto another.
func _steal(thief: Skater) -> void:
	if thief == null:
		return
	var gap := puck.distance_to(thief.pos)
	if gap < 1.6:
		_give(thief)
		return
	var time := _whole(gap / 13.0)
	_target = thief.pos + thief.vel * time
	_launch(PuckMotion.slide(puck, _target, time), Puck.PASSED, time)
	_meet_at = _target
	_chain = [thief]


## The puck leaves the carrier. _aim_release() decides where to, once it's clear who gets it next.
func _let_go(how: String) -> void:
	_released_by = _possession
	_launch(Vector3(puck_vel.x, 0, puck_vel.y) * 0.6, Puck.LOOSE, INF)
	_release = how


## Sends a puck that just got away where the next player can reach it in time.
func _aim_release() -> void:
	var how := _release
	_release = ""
	if how == "" or _puck_state == Puck.HELD:
		return
	if _chain.is_empty():
		var way := Vector2.from_angle(_look.randf() * TAU) * 4.0
		_launch(Vector3(way.x, 0, way.y), Puck.LOOSE, INF)
		return
	var most := _time_left() - HOLD_TIME - (_chain.size() - 1) * PASS_TIME if _actor else _time_to_next_play() - HOLD_TIME
	if how in ["dump", "clear", "miss"]:
		_aim_far(how, maxf(most, 0.3))
	else:
		_aim_near(how, maxf(most, 0.3))


## A puck that comes free close by. It goes to a place between where it is and whoever gets it.
func _aim_near(how: String, most: float) -> void:
	var limits: Vector2 = LOOSE_SPEEDS[how]
	var able: Array[Skater] = [_chain[0]]
	var is_shot: bool = _moments[_next]["main"].get("play", "") == "shot"
	var holds := _holds_zone(_chain[-1].side)
	for skater in skaters:
		if skater.side == _chain[-1].side and skater != _chain[0] and skater.role != "G" and skater.down <= 0.0 and not skater.leaving and skater.pos.distance_to(puck) < 9.0:
			able.append(skater)
	var best := Vector3.ZERO
	var getter := _chain[0]
	var spot := puck
	var after := INF
	var lowest := INF
	for first in able:
		var way := first.pos.direction_to(puck)
		var gap := first.pos.distance_to(puck)
		for time: float in [0.3, 0.45, 0.6, 0.8, 1.0, 1.3, 1.6, 2.0]:
			if time > most and lowest < INF:
				break
			var steps := clampf(Skating.reach(first.vel, way, time, first.player.rating("skating")) * 0.85, 0.0, maxf(gap - 2.4, 0.0))
			for turn: float in [0.0, 0.7, -0.7]:
				var meet := first.pos + way * steps + way.rotated(turn) * STICK * (1.0 if turn == 0.0 else 1.6)
				if gap < 2.6:
					# He's right there, so it gets away a little first.
					meet = puck + way.rotated(turn * 2.0) * (1.2 + 0.3 * gap)
				meet = outside_nets(inside_rink(meet, 0.4), 1.4)
				var launch := PuckMotion.slide(puck, meet, time)
				var speed := launch.length()
				var cost := maxf(limits.x - speed, 0.0) + maxf(speed - limits.y, 0.0) * 1.5 + time * 0.6 + absf(turn) + _delivery(first, meet, time, most + HOLD_TIME) * 1.5
				cost += maxf(Skating.short_of(first.pos, first.vel, meet, time, first.player.rating("skating")) - STICK, 0.0) * 3.0
				if first == _actor and is_shot:
					# He shoots it from there.
					cost += meet.distance_to(_place) * 0.3
				if _crosses_net(puck, meet):
					cost += 30.0
				if holds and meet.x * attack_direction(first.side) < BLUE_LINE + 0.8:
					cost += 6.0
				if cost < lowest:
					cost += _in_the_way(puck, meet, time, first) * 4.0
				if cost < lowest:
					lowest = cost
					best = launch
					getter = first
					spot = meet
					after = time
	_let_fetch(getter)
	_launch(best, Puck.LOOSE, after)
	_meet_at = spot


## A puck shot deep, out of the zone or past the net. Of a few ways it picks the one that a teammate gets to soonest.
func _aim_far(how: String, most: float) -> void:
	var from := Vector3(puck.x, puck_height, puck.y)
	var last := _chain[-1]
	var able: Array[Skater] = []
	for skater in skaters:
		if skater.side == last.side and skater.role != "G" and skater.down <= 0.0 and (not skater.leaving or skater == last):
			able.append(skater)
	var best := Vector3.ZERO
	var getter := last
	var spot := Vector2.INF
	var after := INF
	var lowest := INF
	for tries in 3:
		for launch: Vector3 in _wide_shots(from) if how == "miss" else _long_shots():
			var path := PuckMotion.foresee(from, launch, clampf(most + 0.4, 1.0, 3.0))
			var hurdle := _in_the_way(puck, puck + Vector2(launch.x, launch.z) * 0.4, 0.4, last) + _look.randf() * 0.4
			for skater in able:
				var rating := skater.player.rating("skating")
				for i in range(15, path.size(), 4):
					var there := Vector2(path[i].x, path[i].z)
					var time := (i + 1) * PuckMotion.LOOK_AHEAD
					var gap := skater.pos.distance_to(there) - STICK
					if i < path.size() - 4 and (path[i].y > 0.4 or gap > time * 8.0):
						continue
					gap = maxf(Skating.short_of(skater.pos, skater.vel, there, time, rating) - STICK, 0.0)
					if gap > 0.0 and i < path.size() - 4:
						continue
					# Everyone else still has to get it to the one who makes the next play.
					var cost := time + gap + hurdle + (_delivery(skater, there, time, most + HOLD_TIME) if _actor else 0.0)
					if cost < lowest:
						lowest = cost
						best = launch
						getter = skater
						after = time
						spot = there
					break
		if lowest < GOOD_ENOUGH:
			break
	_let_fetch(getter)
	_launch(best, Puck.LOOSE, after)
	_meet_at = spot


## Puts someone else first in line for the puck.
func _let_fetch(getter: Skater) -> void:
	if getter == _chain[0]:
		return
	if _chain.size() > 1 and _chain[1] != getter:
		_chain.remove_at(0)
	if _chain[0] != getter:
		_chain.push_front(getter)


## Picks who goes after a puck that slides free, and where he cuts it off: whoever gets it to the one who makes the next
## play soonest. That one goes himself if it leaves him the time to get to his place.
func _cut_off() -> void:
	var path := PuckMotion.foresee(_body.pos, _body.vel, 2.5)
	var last := _chain[-1]
	var left := _time_left()
	var getter := _chain[0]
	var lowest := INF
	_meet_at = puck
	_left = 0.3
	for skater in skaters:
		if skater.side != last.side or skater.role == "G" or skater.down > 0.0 or (skater.leaving and skater != last):
			continue
		if not _check.is_empty() and skater != last and (skater == _check["hitter"] or skater == _check["target"]):
			continue
		var rating := skater.player.rating("skating")
		for i in range(5, path.size(), 4):
			var there := Vector2(path[i].x, path[i].z)
			var time := (i + 1) * PuckMotion.LOOK_AHEAD
			var gap := skater.pos.distance_to(there) - STICK
			if i < path.size() - 4 and (path[i].y > 0.4 or gap > time * 9.0):
				continue
			gap = maxf(Skating.short_of(skater.pos, skater.vel, there, time, rating) - STICK, 0.0)
			if gap > 0.0 and i < path.size() - 4:
				continue
			var cost := time + gap * 0.4 - (0.4 if skater == _chain[0] else 0.0) + _delivery(skater, there, time, left)
			if cost < lowest:
				lowest = cost
				getter = skater
				_meet_at = there
				_left = time
			break
	_let_fetch(getter)


## What it costs, in seconds, to get the puck from someone who gets it `there` to whoever makes the next play.
func _delivery(getter: Skater, there: Vector2, time: float, left: float) -> float:
	var job: Dictionary = _jobs.get(getter.player.id, {})
	var lost := maxf(there.distance_to(job["spot"]) - maxf(float(job["at"]) - _now - time - 0.5, 0.0) * 5.5, 0.0) * 0.6 if job else 0.0
	if _actor == null:
		return lost
	if getter == _actor:
		return _too_far(there, time) * 0.6 + maxf(time + 0.2 - left, 0.0) * 8.0
	var gap := there.distance_to(_actor.pos.lerp(_place, clampf(time / maxf(left, 0.1), 0.0, 1.0)))
	var flight := clampf(gap / clampf(8.0 + 0.6 * gap, 9.0, 20.0), 0.15, 1.6)
	return lost + 0.3 + flight * 0.5 + maxf(time + 0.2 + flight + 0.3 - left, 0.0) * 8.0


## How far from his place the next play would happen if he got the puck here, in `time`.
func _too_far(spot: Vector2, time: float) -> float:
	var vel := ((spot - _actor.pos) / maxf(time, 0.3)).limit_length(7.0)
	return Skating.short_of(spot, vel, _place, maxf(_time_left() - time, 0.0), _actor.player.rating("skating")) * 1.5


## Along the side boards and round the corner, or straight into it, on either side.
func _long_shots() -> Array[Vector3]:
	var found: Array[Vector3] = []
	var direction := attack_direction(_released_by)
	for side: float in [-1.0, 1.0]:
		for straight: bool in [false, true]:
			var aim := Vector2(direction * (HALF_LENGTH - (1.0 if straight else CORNER_RADIUS)), side * (HALF_WIDTH - (4.0 if straight else 0.0)))
			var way := puck.direction_to(aim) * _look.randf_range(17.0, 26.0)
			found.append(Vector3(way.x, _look.randf_range(1.0, 2.5) if _look.randf() < 0.4 else 0.0, way.y))
	if _actor and _actor.side == _released_by:
		# Or chipped ahead to where the next player is going.
		var distance := puck.distance_to(_place)
		found.append(PuckMotion.slide(puck, _place, clampf(_time_left() - HOLD_TIME - 0.3, distance / 22.0 + 0.1, distance / 9.0 + 0.2)))
		for share: float in [0.4, 0.75]:
			found.append(PuckMotion.slide(puck, puck.lerp(_place, share), distance * share / 9.0 + 0.4))
	return found


## Past either post, or over the bar.
func _wide_shots(from: Vector3) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var line := attack_direction(_released_by) * GOAL_LINE
	var hits_post := _look.randf() < OFF_THE_POST
	for side: float in [-1.0, 1.0]:
		for is_over: bool in [false, true]:
			var spot := Vector3(line, _look.randf_range(0.0, 1.3), side * _look.randf_range(1.15, 2.2))
			if hits_post:
				spot = Vector3(line, _look.randf_range(0.05, 1.05), side * _look.randf_range(0.915, 0.965))
				is_over = false
			if is_over:
				spot = Vector3(line, _look.randf_range(1.4, 1.75), side * _look.randf_range(0.1, 1.0))
			# From right in front it still needs a moment to rise, or it would go straight up.
			var time := maxf(PuckMotion.flight_time(puck.distance_to(Vector2(spot.x, spot.z)), _shot_speed), 0.12)
			found.append(PuckMotion.lift(from, spot, time) if spot.y > 0.15 else PuckMotion.slide(puck, Vector2(spot.x, spot.z), time))
	return found


func _shoot(play: Dictionary, moment: Dictionary) -> void:
	var side: int = play["side"]
	var shooter := skater_for(play["player"])
	var net := Vector2(attack_direction(side) * GOAL_LINE, 0)
	var goalie := _find(1 - side, "G")
	if play.has("x") and shooter:
		shot_errors.append(shooter.pos.distance_to(_spot(play, side)))
	var hardness: Vector2 = SHOT_SPEEDS.get(play.get("kind", ""), SHOT_SPEEDS["outside"])
	_shot_speed = hardness.x + hardness.y * _look.randf_range(-1.0, 1.0) + ((shooter.player.rating("shooting") - 70.0) * 0.08 if shooter else 0.0)
	var shot := {"result": play["result"], "side": side, "goal": _find_play(moment, "goal"), "frozen": not _find_play(moment, "freeze").is_empty(), "goalie": goalie}
	var save := "save"
	var spot := Vector3.ZERO
	match play["result"]:
		"goal":
			spot = _goal_spot(net, goalie)
			if goalie and spot.y > 0.35:
				save = "blocker" if (Vector2(spot.x, spot.z) - goalie.pos).dot(-goalie.facing.orthogonal()) > 0.0 else "glove"
		"save":
			spot = Vector3(net.x, 0.1, 0)
			if goalie:
				var found := _save_spot(goalie)
				save = found[0]
				spot = found[1]
		"block":
			var blocker := skater_for(play["other"])
			var near := puck.lerp(net, 0.4)
			if blocker:
				near = blocker.pos + blocker.vel * 0.1 + blocker.pos.direction_to(puck) * 0.3
			shot["blocker"] = blocker
			shot["out"] = not _find_play(moment, "out_of_play").is_empty()
			spot = Vector3(near.x, _look.randf_range(0.05, 0.5), near.y)
			goalie = null
		_:
			if _find_play(moment, "out_of_play").is_empty():
				_let_go("miss")
				_left = puck.distance_to(net) / _shot_speed
			else:
				# Over the net, in line with it.
				_send_out(puck.direction_to(net + Vector2(0, _look.randf_range(-1.8, 1.8))), _shot_speed)
			shot = {}
	if not shot.is_empty():
		_send(spot)
		_body.may_score = play["result"] == "goal"
	_shot = shot
	if goalie:
		reading.note_shot(goalie, play["result"])
		_save = {"goalie": goalie, "name": save, "in": _left - SAVE_TIME}


## A corner, or low past the pads: whichever the puck has a clear way to.
func _goal_spot(net: Vector2, goalie: Skater) -> Vector3:
	var best := Vector3.ZERO
	var highest := -INF
	for i in 7:
		var spot := Vector3(net.x + signf(net.x) * 0.06, _look.randf_range(0.02, 1.05), _look.randf_range(0.45, 0.78) * (1.0 if i % 2 == 0 else -1.0))
		var there := Vector2(spot.x, spot.z)
		var clear := -_in_the_way(puck, there, 0.3, goalie) * 0.4
		if goalie:
			clear += minf(Geometry2D.get_closest_point_to_segment(goalie.pos, puck, there).distance_to(goalie.pos), 0.6) + (0.25 if spot.y > 0.8 else 0.0)
		if clear > highest:
			highest = clear
			best = spot
	return best


## How the goalie stops it: [name of the save, where the puck meets him].
func _save_spot(goalie: Skater) -> Array:
	var facing := goalie.pos.direction_to(puck)
	var right := -facing.orthogonal()
	var best := []
	var lowest := INF
	for save: String in SAVES:
		for spot: Vector3 in SAVES[save]:
			var there := goalie.pos + goalie.vel * 0.1 + right * spot.x + facing * spot.z
			# From close in most shots hit the pads.
			var cost := _look.randf() + _in_the_way(puck, there, 0.3, goalie) * 2.0 + (spot.y if puck.distance_to(goalie.pos) < 3.0 else 0.0)
			if cost < lowest:
				lowest = cost
				best = [save, Vector3(there.x, spot.y, there.y)]
	return best


## The shot gets to where it was going.
func _finish_shot() -> void:
	var shot := _shot
	_shot = {}
	var side: int = shot["side"]
	var goalie: Skater = shot["goalie"]
	_puck_state = Puck.LOOSE
	_loose_for = 0.0
	match shot["result"]:
		"goal":
			shots[side] += 1
			goals[side] += 1
			_strength_held = {}
			_tell_goal(side, shot["goal"])
		"save":
			shots[side] += 1
			if goalie:
				goalie.knock += puck_vel * 0.02
			_body.vel = Vector3.ZERO
			if not shot["frozen"]:
				_release = "rebound"
			else:
				_covering = goalie
		"block":
			if shot["blocker"]:
				(shot["blocker"] as Skater).knock += puck_vel * 0.03
			if shot["out"]:
				# Off his stick or his shin pads, up and over the glass.
				var way := puck_vel.normalized()
				var best := way
				for i in 5:
					var other := way.rotated(_look.randf_range(-1.0, 1.0))
					if absf(_way_out(puck, other) - 11.0) < absf(_way_out(puck, best) - 11.0):
						best = other
				_send_out(best, clampf(puck_vel.length() * 0.55, 12.0, 19.0))
			else:
				_body.vel *= -0.1
				_release = "block"
	if phase == Phase.PLAY:
		_aim_release()
	_release = ""


func _tell_goal(side: int, goal: Dictionary) -> void:
	scorer = _players[goal["player"]]
	var text := "GOAL %s! #%d %s" % [_teams[side].name, scorer.number, scorer.full_name()]
	var names: Array[String] = []
	for id: int in goal["assists"]:
		names.append((_players[id] as Player).last_name)
	if not names.is_empty():
		text += " (%s)" % ", ".join(names)
	if goal["empty_net"]:
		text += ", empty net"
	elif goal["strength"] != "EV":
		text += ", power play" if goal["strength"] == "PP" else ", short-handed"
	announced.emit(text)
	celebrating = side


# --- Planning the next play ---

func _change_lead() -> float:
	if _next > 0 and _moments[_next - 1]["stops"]:
		# Never as the puck is dropped.
		return minf(FACEOFF_LEAD, float(_moments[_next]["time"]) - float(_moments[_next - 1]["time"]) - 0.3)
	return CHANGE_LEAD


## Works out who has to touch the puck, and where everyone has to be, before the next play.
func _plan() -> void:
	var moment := _moments[_next]
	var main: Dictionary = moment["main"]
	_changes_started = false
	_sent_early = false
	_early = null
	_wound_up = false
	_errands.clear()
	_actor = null
	_look_again = 0.3
	_due.clear()
	for i in range(_next, mini(_next + 12, _moments.size())):
		var later := _moments[i]
		if later["period"] != period or (i > _next and float(later["time"]) > float(moment["time"]) + 8.0):
			break
		for change: Dictionary in later["before"]:
			for id: int in change["players"]:
				if not _due.has(id):
					_due[id] = float(later["time"])
	var with: int = moment["plays"][-1]["with"]
	var coming := {}
	for change: Dictionary in moment["before"]:
		coming[change["side"]] = change["players"]
	var time := _time_left()
	if not main.is_empty():
		with = main["with"]
		_actor = skater_for(main["other"] if main["play"] == "takeaway" else main["player"])
		if _actor == null and time <= _change_lead() + STEP * 2.0:
			_changes_started = true
			for change: Dictionary in moment["before"]:
				_change(change)
			_actor = skater_for(main["other"] if main["play"] == "takeaway" else main["player"])
	else:
		for play: Dictionary in moment["plays"]:
			if play.has("with"):
				with = play["with"]
				main = play
				break
	_possession = with
	_place = _spot_of(_next)
	if not main.has("x") and _actor:
		_place = _handy_place(moment, main, time)
	if _actor and not main["play"] in ["entry", "breakout", "offside"]:
		# Nobody can get further than his legs take him.
		_place = _actor.pos + (_place - _actor.pos).limit_length(maxf(Skating.reach(_actor.vel, _actor.pos.direction_to(_place), time, _actor.player.rating("skating")), 0.0) + 1.5)

	if main.get("play", "") == "entry" and puck.x * attack_direction(with) > BLUE_LINE + 0.3:
		# It got there early, so he doesn't come back out to bring it in.
		_place.x = attack_direction(with) * maxf(puck.x * attack_direction(with), BLUE_LINE + HOLD_LINE)

	_look_ahead()
	_onwards = Vector2(attack_direction(with) * 5.5, 0)
	if _actor and main["play"] in ["entry", "breakout"]:
		var then := _next_job(_next, _actor.player.id)
		if not then.is_empty():
			_onwards = _speed_on(_place, then["spot"], float(then["time"]) - float(moment["time"]) - 0.4)

	var staying: Array[Skater] = []
	for skater in skaters:
		if skater.side == with and skater.role != "G" and not skater.leaving and (not coming.has(with) or skater.player.id in coming[with]):
			staying.append(skater)
	if staying.is_empty():
		# A whole new unit is coming on.
		for skater in skaters:
			if skater.side == with and skater.role != "G" and not skater.leaving:
				staying.append(skater)
	var receiver := _chain[0] if _puck_state == Puck.PASSED and not _chain.is_empty() else null
	_chain.clear()
	if carrier and carrier.side == with:
		_chain.append(carrier)
	elif receiver and receiver.side == with and not receiver.leaving:
		_chain.append(receiver)
	else:
		if carrier:
			_let_go("loose")
		_chain.append(_closest(staying, _puck_goes_to(), _actor if _puck_goes_to().distance_to(_place) < 8.0 else null))
	var goal := _find_play(moment, "goal")
	if not goal.is_empty() and not main.get("rebound", false):
		# The last passes before a goal are the assists.
		var helpers: Array = (goal["assists"] as Array).duplicate()
		helpers.reverse()
		for id: int in helpers:
			_add_to_chain(skater_for(id))
	elif goal.is_empty() and not main.get("rebound", false) and not staying.is_empty():
		var most := clampi(int((time - 1.8) / 1.7), 0, 3)
		for i in _look.randi_range(mini(most, 1), most):
			var helper := staying[_look.randi() % staying.size()]
			if _holds_zone(with) and helper.pos.x * attack_direction(with) < BLUE_LINE + 0.5:
				continue
			if _delivery(helper, puck, 0.5, time) < 3.0:
				_add_to_chain(helper)
	if _actor:
		_add_to_chain(_actor)
	_trim_chain()
	if _puck_state == Puck.PASSED and _chain[0] != receiver:
		# He is going off, so someone else picks it up.
		_puck_state = Puck.LOOSE
		_meet_at = Vector2.INF
	_aim_release()
	_set_pass_time()
	_plan_errands(moment, main, with)


func _add_to_chain(skater: Skater) -> void:
	if skater and skater.role != "G" and (_chain.is_empty() or _chain[-1] != skater):
		_chain.append(skater)


## Leaves passes out if there is no time for them, the earliest ones first.
func _trim_chain() -> void:
	var spare := _time_left() - HOLD_TIME - (0.0 if _puck_state == Puck.HELD else 0.7)
	while _chain.size() > 2 and spare < (_chain.size() - 1) * PASS_TIME:
		_chain.remove_at(1)
		for i in range(_chain.size() - 1, 0, -1):
			if _chain[i] == _chain[i - 1]:
				_chain.remove_at(i)


func _plan_errands(moment: Dictionary, main: Dictionary, with: int) -> void:
	var at: float = moment["time"]
	var net := Vector2(attack_direction(with) * GOAL_LINE, 0)
	if main.get("result", "") == "block":
		_send_on_errand(skater_for(main["other"]), _place.lerp(net, 0.35), at - 2.0)
	if main.get("play", "") == "takeaway":
		_send_on_errand(skater_for(main["player"]), _place, at - 2.6, true)
	var hit := _find_play(moment, "hit")
	if not hit.is_empty():
		_send_on_errand(skater_for(hit["player"]), _place, at - 5.0, true)
		var target := skater_for(hit["other"])
		if target and not _errands.is_empty() and _errands[-1]["skater"] == skater_for(hit["player"]):
			_errands[-1]["body"] = target
			_errands[-1]["at"] = at - 0.15
			if target != _actor:
				_send_on_errand(target, _place, at - 4.0)
				_errands[-1]["at"] = at
	if main.get("play", "") == "offside":
		_send_too_early(at, with, _actor)
	_plan_ahead(with)
	# Someone who will knock in a rebound is already in front of the net.
	if _next + 1 < _moments.size() and main.get("play", "") == "shot" and not moment["stops"]:
		var after: Dictionary = _moments[_next + 1]["main"]
		if after.get("rebound", false) and skater_for(after["player"]) != _actor:
			_send_on_errand(skater_for(after["player"]), _spot(after, after["with"]), at - 3.0)


## For an offside a teammate has to be over the line before the puck: whoever gets there best, on the other side from it.
func _send_too_early(at: float, side: int, enters: Skater) -> void:
	var direction := attack_direction(side)
	var across := enters.pos.y if enters else 0.0
	var spot := Vector2.ZERO
	var lowest := INF
	for skater in skaters:
		if skater.side != side or skater.role == "G" or skater == _actor or skater == enters or skater.leaving or skater.down > 0.0:
			continue
		var there := Vector2(direction * (BLUE_LINE + 1.1), clampf(skater.pos.y, -9.0, 9.0))
		if absf(there.y - across) < 3.0:
			there.y = across - 3.5 * (signf(across) if across != 0.0 else 1.0)
		var cost := skater.pos.distance_to(there) + (6.0 if skater.role in ["LD", "RD"] else 0.0)
		if cost < lowest:
			lowest = cost
			_early = skater
			spot = there
	if _early == null:
		return
	_send_on_errand(_early, spot, _now)
	# The puck crosses the line up to a second before the call.
	_errands[-1]["at"] = at - 0.9
	_errands[-1]["through"] = Vector2(direction * 3.0, 0.0)


## Whether a team keeps the puck in the attacking zone until its next play there.
func _holds_zone(side: int) -> bool:
	if side != _possession or _next >= _moments.size() or puck.x * attack_direction(side) < BLUE_LINE - 0.4:
		return false
	var main: Dictionary = _moments[_next]["main"]
	return main.get("with", -1) == side and main["play"] in ["entry", "shot", "cycle", "loose", "giveaway", "takeaway"] and _place.x * attack_direction(side) > BLUE_LINE


## The nearest place that keeps the puck in the zone, if that's what this team means to do.
func _kept_in(spot: Vector2, side: int) -> Vector2:
	var direction := attack_direction(side)
	return Vector2(direction * maxf(spot.x * direction, BLUE_LINE + 0.6), spot.y) if _holds_zone(side) else spot


## Keeps a skater on the right side of the blue line: he waits for the puck before he goes in, comes back out when it does,
## and doesn't take it out himself while his team is attacking.
func _mind_line(skater: Skater, wanted: Vector2) -> Vector2:
	if phase != Phase.PLAY or skater == _early or skater.leaving:
		return wanted
	var direction := attack_direction(skater.side)
	var ahead := skater.pos.x * direction
	var speed := wanted.x * direction
	if ahead < BLUE_LINE - 9.0:
		return wanted
	var puck_ahead := puck.x * direction
	if puck_ahead > BLUE_LINE:
		if ahead > BLUE_LINE - 0.5 and speed < 0.0 and _holds_zone(skater.side):
			speed = maxf(speed, minf((BLUE_LINE + HOLD_LINE - ahead) * 2.5, 2.0))
			return Vector2(speed * direction, wanted.y)
		return wanted
	if skater == carrier:
		return wanted
	if ahead > BLUE_LINE + 0.1:
		# Out again, the shortest way.
		return Vector2(-direction * 6.5, wanted.y * 0.4)
	# He may go as fast as gets him there just after the puck.
	var room := BLUE_LINE - 0.25 - ahead
	var coming := puck_vel.x * direction
	var after := (BLUE_LINE - puck_ahead) / coming if coming > 1.0 else INF
	speed = minf(speed, maxf(room * 2.5, room / maxf(after, STEP)))
	return Vector2(speed * direction, wanted.y)


## Finds out who shoots or gets the puck in the coming plays, so that nobody sends him somewhere else before that.
func _look_ahead() -> void:
	_jobs.clear()
	for i in range(_next + 1, mini(_next + 12, _moments.size())):
		var moment := _moments[i]
		var main: Dictionary = moment["main"]
		if moment["period"] != period or float(moment["time"]) > _now + AHEAD:
			break
		if main.has("x") and not _jobs.has(main["player"]):
			_jobs[main["player"]] = {"spot": _spot_of(i), "at": float(moment["time"]) - 0.8}
		if moment["stops"]:
			break


## Everyone who has a part in one of the next plays gets to his place in time, but nobody leaves sooner than he has to.
func _plan_ahead(with: int) -> void:
	var busy := {_actor: true}
	for errand in _errands:
		busy[errand["skater"]] = true
	# When each side comes over the blue line. Nobody can be there before the puck.
	var entries: Array[float] = [-1.0, -1.0]
	if (_moments[_next]["main"] as Dictionary).get("play", "") == "entry":
		entries[with] = float(_moments[_next]["time"])
	for i in range(_next + 1, mini(_next + 12, _moments.size())):
		var moment := _moments[i]
		var main: Dictionary = moment["main"]
		var at: float = moment["time"]
		if moment["period"] != period or at > _now + AHEAD or (moment["stops"] and main.is_empty()):
			break
		var hit := _find_play(moment, "hit")
		if main.is_empty() and hit.is_empty():
			continue
		if main.get("play", "") == "offside" and _early == null:
			_send_too_early(at, main["with"], skater_for(main["player"]))
			busy[_early] = true
		var there := _spot_of(i)
		if not main.is_empty():
			if main["play"] == "entry" and entries[main["with"]] < 0.0:
				entries[main["with"]] = at
			_plan_to_be(skater_for(main["player"]), there, at - (0.8 if main["play"] == "shot" else 0.4), entries, busy)
			if main["play"] == "takeaway":
				_plan_to_be(skater_for(main["other"]), there, at - 0.4, entries, busy)
		if not hit.is_empty():
			var inwards := inside_rink(there, 3.0) - there
			_plan_to_be(skater_for(hit["other"]), there, at - 0.2, entries, busy)
			_plan_to_be(skater_for(hit["player"]), there + inwards.limit_length(1.2), at - 0.2, entries, busy)
		if moment["stops"]:
			break


func _plan_to_be(skater: Skater, spot: Vector2, at: float, entries: Array[float], busy: Dictionary) -> void:
	if skater == null or skater.leaving or skater.role == "G" or busy.has(skater):
		return
	busy[skater] = true
	var direction := attack_direction(skater.side)
	var is_early := entries[skater.side] >= 0.0 and spot.x * direction > BLUE_LINE - 0.6
	var there := spot
	var by := at
	if is_early:
		spot = Vector2(direction * (BLUE_LINE - 0.6), clampf(lerpf(skater.pos.y, spot.y, 0.5), -10.0, 10.0))
		at = entries[skater.side]
	_jobs[skater.player.id] = {"spot": spot, "at": at}
	_send_on_errand(skater, spot, _now)
	_errands[-1]["at"] = at
	if is_early:
		# He comes over the line with the puck at full speed, on his way to where he has to be.
		_errands[-1]["through"] = _speed_on(spot, there, by - at)
		_errands[-1]["from"] = at - 3.5
	else:
		_errands[-1]["waits"] = true


## How fast to come through one place to be at the next in time.
func _speed_on(from: Vector2, to: Vector2, time: float) -> Vector2:
	return from.direction_to(to) * clampf(from.distance_to(to) / maxf(time, 0.6), 4.5, 7.8)


## Where whoever just made play `i` has to be next, and when: { spot, time }, or nothing if that's not soon.
func _next_job(i: int, id: int) -> Dictionary:
	for k in range(i + 1, mini(i + 8, _moments.size())):
		var moment := _moments[k]
		var main: Dictionary = moment["main"]
		if moment["period"] != _moments[i]["period"] or float(moment["time"]) > float(_moments[i]["time"]) + 5.0:
			break
		if main.has("x") and main["player"] == id:
			return {"spot": _spot_of(k), "time": moment["time"]}
		if moment["stops"]:
			break
	return {}


## A place for a play that may happen anywhere in its zone: along the boards for most hits, and where whoever else has a
## part in it can be in time.
func _handy_place(moment: Dictionary, main: Dictionary, time: float) -> Vector2:
	var hit := _find_play(moment, "hit")
	var others: Array[Skater] = []
	for id: int in [hit.get("player", 0), hit.get("other", 0), main["player"] if main["play"] == "takeaway" else 0]:
		var skater := skater_for(id) if id else null
		if skater and skater != _actor:
			others.append(skater)
	others.append(_actor)
	var best := _place
	var lowest := INF
	for i in 8:
		var spot := _place if i == 0 else _pick_spot(_next)
		if not hit.is_empty() and i % 4 < HITS_AT_BOARDS * 4.0:
			spot = inside_rink(Vector2(spot.x, signf(spot.y + 0.01) * HALF_WIDTH), 1.1)
		var cost := i * 0.05
		for skater in others:
			cost += maxf(skater.pos.distance_to(spot) - maxf(Skating.reach(skater.vel, skater.pos.direction_to(spot), time, skater.player.rating("skating")), 0.0) * 0.8, 0.0)
		if cost < lowest:
			lowest = cost
			best = spot
	return best


## `follow` means going for the puck, wherever it is.
func _send_on_errand(skater: Skater, spot: Vector2, from: float, follow := false) -> void:
	if skater:
		_errands.append({"skater": skater, "spot": spot, "from": from, "follow": follow})


## The same, chosen once for each play, so that players can be on their way before it's next.
func _spot_of(i: int) -> Vector2:
	if not _spots.has(i):
		_spots[i] = _pick_spot(i)
	return _spots[i]


## Of a few places where it could happen, one from which the same player gets to his next shot in time.
func _pick_spot(i: int) -> Vector2:
	var play: Dictionary = _moments[i]["main"]
	if play.is_empty():
		for other: Dictionary in _moments[i]["plays"]:
			if other.has("with"):
				play = other
				break
	var best := _spot(play, play["with"])
	if play.has("x") or not play.has("player"):
		return best
	var then := _next_job(i, play["player"])
	if then.is_empty():
		return best
	var far := (float(then["time"]) - float(_moments[i]["time"])) * 5.0
	for tries in 5:
		if best.distance_to(then["spot"]) <= far:
			break
		var spot := _spot(play, play["with"])
		if spot.distance_to(then["spot"]) < best.distance_to(then["spot"]):
			best = spot
	return best


## Where on the ice a play happens. The engine says exactly where for shots, and which zone for the rest.
func _spot(play: Dictionary, with: int) -> Vector2:
	var spot := Vector2.ZERO
	if play.has("x"):
		spot = Vector2(play["x"], play["y"])
	else:
		match play["play"]:
			"breakout":
				spot = Vector2(-BLUE_LINE, _look.randf_range(-10.0, 10.0))
			"entry":
				spot = Vector2(BLUE_LINE if play["control"] else _look.randf_range(1.0, 6.0), _look.randf_range(-10.0, 10.0))
			"offside":
				spot = Vector2(BLUE_LINE + 0.8, _look.randf_range(-10.0, 10.0))
			"clear", "icing":
				spot = Vector2(_look.randf_range(-18.0, -11.0), _look.randf_range(-9.0, 9.0))
			"out_of_play":
				spot = Vector2(_look.randf_range(-7.0, 5.0), _look.randf_range(6.0, 10.5) * _either())
			_:
				match int(play["zone"]):
					GameSim.OWN:
						spot = Vector2(_look.randf_range(-25.0, -11.0), _look.randf_range(4.0, 10.5) * _either())
					GameSim.NEUTRAL:
						spot = Vector2(_look.randf_range(-5.0, 6.0), _look.randf_range(-10.0, 10.0))
					_:
						spot = Vector2(_look.randf_range(11.0, 26.0), _look.randf_range(4.0, 10.5) * _either())
	return inside_rink(spot * attack_direction(with), 0.8)


## Seconds until the puck has to be ready for the next play.
func _time_left() -> float:
	var left := float(_moments[_next]["time"]) - _now
	if (_moments[_next]["main"] as Dictionary).get("play", "") == "icing":
		left -= ICING_TIME
	return left


## Some moments are only a change of players, so the next play with the puck can be a few moments away.
func _time_to_next_play() -> float:
	for i in range(_next, _moments.size()):
		if not (_moments[i]["main"] as Dictionary).is_empty() or _moments[i]["stops"]:
			return maxf(float(_moments[i]["time"]) - _now, STEP)
	return STEP


func _puck_goes_to() -> Vector2:
	if _release in ["dump", "clear", "miss"]:
		return Vector2(attack_direction(_released_by) * GOAL_LINE, puck.y * 0.7)
	return _target if not _shot.is_empty() or _puck_state == Puck.PASSED else puck + puck_vel * 0.6


## Whoever can get to a spot first. The favourite wins if he's about as close.
func _closest(from: Array[Skater], spot: Vector2, favourite: Skater) -> Skater:
	var best: Skater = null
	var shortest := INF
	for skater in from:
		var distance := skater.pos.distance_to(spot) - (3.0 if skater == favourite else 0.0)
		if distance < shortest:
			best = skater
			shortest = distance
	return best


# --- The puck ---

func _move_puck() -> void:
	if not _save.is_empty():
		_save["in"] -= STEP
		if _save["in"] <= 0.0:
			(_save["goalie"] as Skater).start_move(_save["name"])
			_save = {}
	if _puck_state == Puck.HELD:
		_carry_puck()
		return
	_body.begin()
	_loose_for += STEP
	var parts := PuckMotion.PARTS
	if _left < STEP * 1.01 and (_puck_state == Puck.PASSED or not _shot.is_empty()):
		# It gets there during this step.
		parts = clampi(roundi(_left / PuckMotion.PART), 0, PuckMotion.PARTS)
		_body.run(parts)
		_follow_body()
		if not _shot.is_empty():
			_finish_shot()
		else:
			_arrive()
		parts = PuckMotion.PARTS - parts
	_left -= STEP
	if _puck_state != Puck.HELD:
		_body.run(parts)
		_follow_body()
	if _goes_out and _body.is_out:
		_goes_out = false
		announced.emit("Puck out of play")
	_trail = _body.trail.duplicate()
	for strike in _body.strikes:
		if strike["what"] != "ice":
			thuds.append(strike)
	if _puck_state == Puck.LOOSE and phase == Phase.PLAY and not _chain.is_empty():
		_chase_puck()


func _follow_body() -> void:
	puck = Vector2(_body.pos.x, _body.pos.z)
	puck_vel = Vector2(_body.vel.x, _body.vel.z)
	puck_height = _body.pos.y


## Whose stick the puck is drawn on, or null.
func puck_holder() -> Skater:
	if carrier:
		return carrier
	return _last_stick if _puck_state != Puck.HELD and _loose_for == 0.0 else null


## Seconds until whoever has the puck passes or shoots it, or INF when nothing like that is coming.
func lets_go_in() -> float:
	if carrier == null or phase != Phase.PLAY:
		return INF
	if _passing < INF:
		return _passing
	if _chain.size() > 1:
		var flight := _flight_to(_chain[1])
		return maxf(minf(_pass_at - _now - flight, _time_left() - HOLD_TIME - flight - (_chain.size() - 2) * PASS_TIME), PASS_MOVE)
	if carrier == _actor and _moments[_next]["main"]["play"] in ["shot", "icing", "out_of_play"]:
		return maxf(_time_left(), 0.0)
	return INF


## Which way the puck carrier is about to pass, or zero when he has nobody to pass to. For the view.
func pass_way() -> Vector2:
	if carrier == null or phase != Phase.PLAY or _chain.size() < 2:
		return Vector2.ZERO
	var getter := _chain[1]
	return puck.direction_to(getter.pos + getter.vel * _flight_to(getter) * 0.9)


## Where the free puck is going, or INF when nobody knows yet.
func puck_end() -> Vector2:
	return _target if _puck_state in [Puck.PASSED, Puck.SENT] else _meet_at


## Whoever a free puck is going to, once it's close enough for him to reach out, or null.
func puck_getter() -> Skater:
	return _chain_first() if _puck_state in [Puck.PASSED, Puck.LOOSE] and phase == Phase.PLAY else null


## Roughly where the puck will be in a moment, for a camera operator who sees a pass or a shot coming.
func puck_soon(ahead: float, seconds: float) -> Vector2:
	var now := puck_seen(ahead)
	var here := Vector2(now.x, now.z)
	var left := _left - ahead
	var end := _target if _puck_state in [Puck.PASSED, Puck.SENT] else (_meet_at if _puck_state == Puck.LOOSE else Vector2.INF)
	if end.is_finite() and left > 0.0 and left < 4.0:
		return here.lerp(end, minf(seconds / left, 1.0))
	return inside_rink(here + puck_vel * seconds, 0.3)


## Puts the puck in motion from where it is. `after` is how long until something happens to it.
func _launch(velocity: Vector3, state: Puck, after: float) -> void:
	_last_stick = carrier
	carrier = null
	launches += 1
	_passing = INF
	_puck_state = state
	_left = after
	_loose_for = 0.0
	_meet_at = Vector2.INF
	_body.launch(Vector3(puck.x, puck_height, puck.y), velocity)
	puck_vel = Vector2(velocity.x, velocity.z)


## Rounds a time so that the puck can be there exactly then. Nobody passes harder than HARDEST_PASS over a distance.
func _whole(time: float, distance := 0.0) -> float:
	return maxf(roundf(maxf(time, distance / HARDEST_PASS) / PuckMotion.PART), 2.0) * PuckMotion.PART


## Shoots the puck at a place instead of a player: (x, height, z). Without a time it goes as hard as this shot is.
func _send(to: Vector3, time := 0.0) -> void:
	_target = Vector2(to.x, to.z)
	var distance := puck.distance_to(_target)
	time = _whole(time if time > 0.0 else PuckMotion.flight_time(distance, _shot_speed))
	var slides := to.y < 0.16 and (distance > 12.0 or to.y < 0.05)
	_launch(PuckMotion.slide(puck, _target, time) if slides else PuckMotion.lift(Vector3(puck.x, puck_height, puck.y), to, time), Puck.SENT, time)


## The pass gets to where he should be by now.
func _arrive() -> void:
	var receiver := _chain[0] if not _chain.is_empty() else null
	if receiver and puck.distance_to(receiver.pos) < STICK + REACH * 0.8:
		_give(receiver)
		_set_pass_time()
	else:
		_puck_state = Puck.LOOSE
		_meet_at = Vector2.INF


func _stick_of(skater: Skater) -> Vector2:
	return inside_rink(skater.pos + _blade_from(skater.facing), 0.1)


## Where the blade is from the middle of a player who faces this way.
static func _blade_from(facing: Vector2) -> Vector2:
	return facing * BLADE.y + facing.orthogonal() * BLADE.x


func _carry_puck() -> void:
	puck_height = 0.0
	if carrier == null:
		_puck_state = Puck.LOOSE
		return
	_gather *= 0.72
	puck = PuckMotion.out_of_net(inside_rink(_stick_of(carrier) + _gather, 0.1))
	var kept := _kept_in(puck, carrier.side)
	if kept.distance_to(puck) < 1.4:
		# On the blue line he keeps his stick inside.
		puck.x = kept.x - 0.55 * attack_direction(carrier.side) if kept.x != puck.x else puck.x
	puck_vel = carrier.vel
	if phase != Phase.PLAY:
		return
	var left := _time_left()
	if _chain.size() > 1:
		if _passing < INF:
			_passing -= STEP
			if _passing <= 0.01:
				_pass(_chain[1], left)
			return
		var flight := _flight_to(_chain[1])
		if carrier.leaving or _now + PASS_MOVE >= _pass_at - flight or left - HOLD_TIME - PASS_MOVE <= flight + (_chain.size() - 2) * PASS_TIME:
			_passing = PASS_MOVE
			carrier.start_move("pass")
		return
	if carrier != _actor:
		return
	var what: String = _moments[_next]["main"]["play"]
	if what == "shot":
		_wind_up(left)
	elif what == "out_of_play" and not _wound_up and left <= PASS_MOVE + STEP:
		_wound_up = true
		carrier.start_move("pass")
	elif what == "icing" and left <= 0.0 and not _sent_early:
		_sent_early = true
		carrier.start_move("pass")
		_send(Vector3(attack_direction(_possession) * GOAL_LINE, 0, _look.randf_range(5.0, 7.5) * _either()), maxf(float(_moments[_next]["time"]) - _now, absf(attack_direction(_possession) * GOAL_LINE - puck.x) / 40.0))


func _wind_up(left: float) -> void:
	# A step early, because the view is a step behind.
	if not _wound_up and left <= WINDUP_TIME - STEP:
		_wound_up = true
		_actor.start_move("shoot")


## Passes to where the receiver will be: along the ice, off the boards or with a hop, whichever has the clearest way.
func _pass(receiver: Skater, left: float) -> void:
	var flight := _flight_to(receiver)
	var latest := maxf(left - 0.1, 0.15)
	var best := Vector3.ZERO
	var lowest := INF
	var kind := ""
	var after := flight
	for pace: float in [1.0, 0.8, 1.2, 1.5]:
		var time := _whole(minf(flight * pace, latest), puck.distance_to(receiver.pos))
		var stand := _ahead_of(receiver, time)
		# He turns towards it, as far as there's time for, and it should come to his blade.
		var off := receiver.facing.angle_to(puck - stand)
		var faces := receiver.facing.rotated(clampf(off, -2.5 * time, 2.5 * time))
		var blade := stand + _blade_from(faces)
		for aside: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
			var meet := _kept_in(outside_nets(inside_rink(blade + stand.direction_to(puck).orthogonal() * aside, 0.3), 1.3), receiver.side)
			var cost := absf(pace - 1.0) + absf(aside) * 0.3 + _in_the_way(puck, meet, time, receiver) * 2.0 + (6.0 if _crosses_net(puck, meet) else 0.0)
			# Not through his own skates.
			cost += 0.5 if Geometry2D.get_closest_point_to_segment(stand, puck, meet).distance_to(stand) < 0.4 else 0.0
			if cost < lowest:
				lowest = cost
				best = PuckMotion.slide(puck, meet, time)
				_target = meet
				after = time
				kind = "passes"
	var is_far := puck.distance_to(_target) > 5.0
	if is_far and (lowest > 0.9 or _look.randf() < 0.08):
		# Off the boards if one of them is close.
		for wall: Vector2 in [Vector2(0, signf(puck.y)), Vector2(signf(puck.x), 0)]:
			var time := _whole(minf(flight * 1.35, latest))
			var way := PuckMotion.bank(puck, _target, wall, time)
			if way != Vector3.ZERO and lowest > 0.0 and way.length() < 26.0 and not _crosses_net(puck, _target):
				var hit := puck + Vector2(way.x, way.z) * ((HALF_WIDTH if wall.y != 0.0 else HALF_LENGTH) - puck.dot(wall)) / Vector2(way.x, way.z).dot(wall)
				if (_in_the_way(puck, hit, time * 0.5, receiver) + _in_the_way(hit, _target, time, receiver)) * 2.0 + 0.3 < maxf(lowest, 0.4):
					best = way
					lowest = 0.0
					after = time
					kind = "banks"
	if lowest > 1.0 and _waited < 0.8 and left - after > HOLD_TIME + (_chain.size() - 2) * PASS_TIME + 0.2:
		# Nobody passes into someone's skates if he can wait a moment.
		_waited += STEP
		return
	_waited = 0.0
	if kind == "passes" and is_far and _look.randf() < 0.12:
		# A saucer pass: it flies most of the way and lands flat.
		var landing := puck.lerp(_target, 0.72)
		best = PuckMotion.lift(Vector3(puck.x, 0, puck.y), Vector3(landing.x, 0, landing.y), after * 0.7)
		kind = "saucers"
	_count_up(kind)
	if lowest > 1.9:
		_count_up("passes_through_someone")
	_chain.remove_at(0)
	_launch(best, Puck.PASSED, after)
	_meet_at = _target


## Where someone will be a moment from now if he goes on doing what he's doing.
func _ahead_of(skater: Skater, time: float) -> Vector2:
	var spot := skater.pos + skater.vel * time
	var wanted := skater.pos + skater.vel * time * 0.85
	if skater == _actor:
		wanted = skater.pos.lerp(_place, minf(time / maxf(_time_left(), time), 1.0))
	# In a short time he can't change much about where he is going.
	spot += (wanted - spot).limit_length((3.0 if skater == _actor else 2.2) * time * time)
	return outside_nets(inside_rink(spot, 0.5), 1.5)


## How badly players block a way for the puck: 0 when it's clear and 1 for each body right in it.
func _in_the_way(from: Vector2, to: Vector2, time: float, receiver: Skater) -> float:
	var total := 0.0
	var length := maxf(from.distance_to(to), 0.1)
	for skater in skaters:
		if skater == receiver or skater == carrier:
			continue
		var gap := skater.pos - from
		var share := clampf(gap.dot(to - from) / length / length, 0.0, 1.0)
		var there := skater.pos + skater.vel * time * share
		var near := Geometry2D.get_closest_point_to_segment(there, from, to)
		if near.distance_to(from) > 0.4:
			total += 1.0 - smoothstep(0.35, 0.75, near.distance_to(there))
	return total


static func _crosses_net(from: Vector2, to: Vector2) -> bool:
	if maxf(absf(from.x), absf(to.x)) < GOAL_LINE - 0.1:
		return false
	var net := Rect2(GOAL_LINE - 0.1, -1.05, 1.3, 2.1)
	var a := Vector2(absf(from.x), from.y)
	var b := Vector2(to.x * signf(from.x), to.y)
	for i in 4:
		var corner := net.position + net.size * Vector2(i == 1 or i == 2, i > 1)
		var next := net.position + net.size * Vector2(i == 0 or i == 1, i == 1 or i == 2)
		if Geometry2D.segment_intersects_segment(a, b, corner, next) != null:
			return true
	return false


## Whether the puck is at his blade or as close as it's going to come, so that he doesn't take it with his skates before that.
func _can_take(skater: Skater, left: float) -> bool:
	var gap := puck - _stick_of(skater)
	return left < 0.9 or _left < -0.35 or gap.length() < 0.5 or gap.dot(puck_vel - skater.vel) > 0.0


## The next player goes after a loose puck and picks it up once he's close.
func _chase_puck() -> void:
	if _chain[0].leaving and _chain.size() > 1:
		_chain.remove_at(0)
	var first := _chain[0]
	var left := _time_left()
	if first == _actor and _moments[_next]["main"]["play"] == "shot":
		_wind_up(left)
	# He reaches further for a puck he was waiting for.
	var reach := STICK + REACH * (0.95 if _meet_at.is_finite() and absf(_left) < 0.16 else 0.5)
	if _actor and first != _actor and not _actor.leaving and _actor.pos.distance_to(puck) < STICK + REACH * 0.4 and puck.distance_to(_place) < maxf(left, 0.6) * 5.0:
		# It comes right past the one who needs it.
		_chain = [_actor]
		first = _actor
	if _loose_for > (0.1 if left < 1.0 else 0.2) and puck_height < 0.5 and first.pos.distance_to(puck) < reach and _can_take(first, left):
		_give(first)
		_trim_chain()
		_set_pass_time()
		return
	_trim_chain()
	_look_again -= STEP
	if _look_again <= 0.0 or _left < -0.1 or _left == INF or _chain[0].leaving or _chain[0].down > 0.0:
		_look_again = 0.25
		_cut_off()
	first = _chain[0]
	if left - HOLD_TIME * 0.6 > (_chain.size() - 1) * PASS_TIME + first.pos.distance_to(puck) / 16.0:
		return
	# He won't get there in time. Whoever is closest pokes it to him, and at the last moment it comes by itself.
	if _actor and left < 1.2:
		_chain = [_actor]
		first = _actor
	var is_near := skaters.any(func(skater: Skater) -> bool: return not skater.leaving and skater.pos.distance_to(puck) < 1.7)
	if not is_near and left > first.pos.distance_to(puck) / 22.0 + 0.1:
		return
	var time := _whole(clampf(puck.distance_to(first.pos) / 16.0, 0.1, maxf(left - 0.05, 0.1)), puck.distance_to(first.pos))
	_target = _ahead_of(first, time)
	_target += _target.direction_to(puck) * STICK * 0.8
	if _crosses_net(puck, _target):
		# Past the near post first, and to him from there.
		_target = Vector2(signf(puck.x) * (GOAL_LINE + 0.4), (1.0 if puck.y >= 0.0 else -1.0) * 1.7)
		time = _whole(clampf(puck.distance_to(_target) / 16.0, 0.1, time))
	_count_up("pokes" if is_near else "forced")
	_launch(PuckMotion.slide(puck, _target, time), Puck.PASSED, time)
	_meet_at = _target


func _give(skater: Skater) -> void:
	_passing = INF
	_waited = 0.0
	carrier = skater
	_puck_state = Puck.HELD if skater else Puck.LOOSE
	puck_height = 0.0
	if skater:
		_possession = skater.side
		_gather = (puck - _stick_of(skater)).limit_length(REACH * 1.6)
		puck = PuckMotion.out_of_net(inside_rink(_stick_of(skater) + _gather, 0.1))
		puck_vel = skater.vel


## How long a pass to him takes. Longer passes are harder.
func _flight_to(skater: Skater) -> float:
	var distance := puck.distance_to(skater.pos)
	return clampf(distance / clampf(8.0 + 0.6 * distance, 9.0, 20.0), 0.15, 1.6)


## Shares the time left evenly between the passes still to come.
func _set_pass_time() -> void:
	if _chain.size() > 1:
		_pass_at = _now + maxf((_time_left() - HOLD_TIME) / (_chain.size() - 1), 0.2)


# --- Who is on the ice ---

func _change(change: Dictionary, needed := {}) -> void:
	var side: int = change["side"]
	var ids: Array = change["players"]
	var goalie_id: int = change["goalie"]
	var here: Array[Skater] = []
	for skater in skaters:
		if skater.side != side:
			continue
		if skater.player.id == goalie_id if skater.role == "G" else skater.player.id in ids:
			skater.leaving = false
			skater.is_extra = false
			if skater.role != "G":
				here.append(skater)
		elif needed.has(skater.player.id):
			skater.is_extra = true
		else:
			skater.leaving = true
	if goalie_id != 0 and skater_for(goalie_id) == null:
		_add(goalie_id, side, "G")
	for id: int in ids:
		if skater_for(id) == null:
			here.append(_add(id, side, ""))
	_share_places(here)


func _add(id: int, side: int, role: String) -> Skater:
	var skater := Skater.new()
	skater.player = _players[id]
	skater.side = side
	skater.role = role
	var seat := _seats[side].find(id)
	if _box.has(id):
		skater.pos = Benches.box_gate(side)
	elif seat >= 0:
		# Straight over the boards from where he was sitting.
		skater.pos = Vector2(Benches.bench_seat(side, seat).x, -HALF_WIDTH)
		_seats[side][seat] = 0
	else:
		skater.pos = Benches.bench_gate(side, 0.0)
	skater.place(skater.pos)
	skater.facing = Vector2(0, -signf(skater.pos.y))
	_box.erase(id)
	skaters.append(skater)
	return skater


## When the plays follow each other quickly, the next line comes on before the last one is done. Whoever still has a part in
## a play before the change stays on until then.
func _change_early() -> void:
	var needed := {}
	for i in range(_next, mini(_next + 5, _moments.size() - 1)):
		var after := _moments[i + 1]
		if _moments[i]["stops"] or after["period"] != period or float(after["time"]) > _now + CHANGE_LEAD:
			return
		for play: Dictionary in _moments[i]["plays"]:
			for key: String in ["player", "other"]:
				needed[play.get(key, 0)] = true
			for id: int in play.get("assists", []):
				needed[id] = true
		if i == _next and not _changes_started and not (_moments[i]["before"] as Array).is_empty():
			return
		if after.has("early") or not (_moments[i]["after"] as Array).is_empty():
			continue
		after["early"] = true
		for change: Dictionary in after["before"]:
			var here := skaters.filter(func(skater: Skater) -> bool: return skater.side == change["side"] and skater.role != "G" and not skater.leaving and not skater.is_extra)
			var goalie := _find(change["side"], "G")
			if here.size() == (change["players"] as Array).size() and (goalie.player.id if goalie else 0) == int(change["goalie"]):
				_change(change, needed)
		if not (after["before"] as Array).is_empty():
			return


## Gives a player the free seat on his bench closest to x.
func _take_seat(id: int, side: int, x: float) -> void:
	if _gone.has(id) or id in _seats[side]:
		return
	var best := -1
	for seat in _seats[side].size():
		if _seats[side][seat] == 0 and (best < 0 or absf(Benches.bench_seat(side, seat).x - x) < absf(Benches.bench_seat(side, best).x - x)):
			best = seat
	if best >= 0:
		_seats[side][best] = id


## Everyone who plays, and the backup goalies.
func _find_dressed() -> void:
	for play in result.plays:
		if play["play"] == "change":
			for id: int in (play["players"] as Array) + ([play["goalie"]] if play["goalie"] else []):
				if not _players[id] in dressed[play["side"]]:
					dressed[play["side"]].append(_players[id])
	for side in 2:
		var goalies: Array = dressed[side].filter(func(player: Player) -> bool: return player.position == "G")
		for goalie in _teams[side].depth("G"):
			if goalies.size() < 2 and not goalie in goalies and goalie.is_healthy() and _players.has(goalie.id):
				goalies.append(goalie)
				dressed[side].append(goalie)


## Where a player who isn't on the ice is: { spot, standing, in_box }, or nothing if he has left the game.
func resting_place(player: Player, side: int) -> Dictionary:
	if _box.has(player.id):
		var entry: Dictionary = _box[player.id]
		if float(entry["until"]) - _played - _now < 6.0:
			# Waiting at the gate.
			return {"spot": Vector3(Benches.box_gate(side).x, Benches.FLOOR, HALF_WIDTH + Benches.AISLE), "standing": true, "in_box": true}
		return {"spot": Benches.box_seat(side, entry["seat"]), "standing": false, "in_box": true}
	var seat := _seats[side].find(player.id)
	if seat < 0:
		return {}
	var up_next: bool = phase == Phase.PLAY and float(_due.get(player.id, INF)) - _now < CHANGE_LEAD + 2.5
	return {"spot": Benches.bench_seat(side, seat), "standing": up_next, "in_box": false}


## Everyone keeps his place if it still exists. The others fill the gaps, defenders at the back first.
func _share_places(group: Array[Skater]) -> void:
	var free: Array = (PLACES[clampi(group.size(), 3, 6)] as Array).duplicate()
	var without: Array[Skater] = []
	for skater in group:
		if skater.role in free:
			free.erase(skater.role)
		else:
			without.append(skater)
	without.sort_custom(func(a: Skater, b: Skater) -> bool: return a.player.position == "D" and b.player.position != "D")
	for skater in without:
		var wanted: Array = ["LD", "RD"] if skater.player.position == "D" else [skater.player.position, "C", "LW", "RW", "X"]
		skater.role = free[0]
		for place: String in wanted:
			if place in free:
				skater.role = place
				break
		free.erase(skater.role)


## The gate to the penalty box for someone who has to go there, or else the nearest one to his team's bench.
func exit_for(skater: Skater) -> Vector2:
	if _box.has(skater.player.id):
		return Benches.box_gate(skater.side)
	return Benches.bench_gate(skater.side, skater.pos.x)


## Players who have reached their gate are off the ice.
func _clear_bench() -> void:
	for i in range(skaters.size() - 1, -1, -1):
		var skater := skaters[i]
		if skater.leaving and skater.pos.distance_to(exit_for(skater)) < 0.8:
			skaters.remove_at(i)
			if not _box.has(skater.player.id):
				_take_seat(skater.player.id, skater.side, skater.pos.x)


# --- Skating ---

func _move_skaters() -> void:
	_systems.update(self, _possession)
	reading.update(self)
	var chaser := _systems.chaser()
	var now_or_never := _time_left()
	for skater in skaters:
		if skater.leaving:
			var hurts := is_hurt(skater.player.id)
			skater.mood = "hurt" if hurts else ""
			_skate(skater, exit_for(skater), 3.2 if hurts else 8.5)
			continue
		if skater.role == "G":
			_mind_net(skater)
			continue
		var top := 5.5 + skater.player.rating("skating") * 0.035
		var errand := _errand_for(skater)
		if not _check.is_empty() and _check["hitter"] == skater and (skater != _actor or now_or_never > 2.5):
			_close_in(skater, _check["target"], 0.3)
		elif skater == _actor and _puck_state == Puck.SENT and _chain_first() == skater:
			# He waits for the rebound where he will shoot from.
			_skate(skater, _place, top)
		elif not _chain.is_empty() and skater == _chain[0] and carrier != skater:
			_fetch_puck(skater)
		elif skater == _actor and (skater == carrier or _puck_state == Puck.PASSED or _chain.size() > 1 or _chain.is_empty()):
			if _moments[_next]["main"]["play"] in ["entry", "breakout"]:
				_run_through(skater, _place, now_or_never, _onwards)
			else:
				# A shooter goes on towards the right place, even when he won't quite get there.
				_skate_by(skater, _spot_of(_next) if _moments[_next]["main"].has("x") else _place, maxf(now_or_never - 0.3, STEP), true)
		elif not errand.is_empty():
			var time := maxf(float(errand.get("at", _moments[_next]["time"])) - _now, STEP) if errand.has("spot") else 0.3
			if errand.has("body") and time < 1.0 and skater.pos.distance_to((errand["body"] as Skater).pos) < 7.0:
				_close_in(skater, errand["body"], time)
			elif errand.has("through"):
				_run_through(skater, errand["spot"], time, errand["through"])
			else:
				_skate_by(skater, _errand_spot(errand), time, not errand.has("body"))
		elif skater == carrier:
			_carry_on(skater, top * 0.85)
		elif skater == chaser:
			_pressure(skater, top)
		elif _is_in_his_way(skater):
			# Whoever finds himself right in front of the puck carrier doesn't wait for him: he takes the body.
			_pressure(skater, top)
		else:
			_skate(skater, reading.place(skater, _systems.target(skater)), top * _systems.pace(skater) * reading.pace(skater))
	_keep_apart()


## Goes to where the pass or the loose puck will be, stick first.
func _fetch_puck(skater: Skater) -> void:
	if reading.is_late(skater):
		_push(skater, skater.vel * 0.96)
		return
	if _meet_at.is_finite() and _left > 0.0:
		_skate_by(skater, inside_rink(_meet_at - _blade_from(_reaching(skater, _meet_at)), 0.4), maxf(reading.soon(skater, _left), STEP))
		return
	# As fast as the puck, and some more to catch it.
	var soon := clampf(skater.pos.distance_to(puck) / 9.0, 0.1, 0.8)
	var there := puck + puck_vel * soon
	var offset := Skating.round_net(skater.pos, inside_rink(there - _blade_from(_reaching(skater, there)) * 0.8, 0.5), 1.5) - skater.pos
	var pace := clampf(offset.length() * 2.5, 2.0, 7.0) + maxf(puck_vel.dot(offset.normalized()), 0.0)
	_push(skater, Skating.curve(skater.vel, offset, minf(pace, Skating.top_speed(skater.player.rating("skating")))))


## Which way he'll face to play a puck over there. From close by there's no time to turn all the way.
func _reaching(skater: Skater, there: Vector2) -> Vector2:
	var gap := there - skater.pos
	return skater.facing.rotated(clampf(skater.facing.angle_to(gap), -1.2 - gap.length(), 1.2 + gap.length())) if gap.length() > 0.3 else skater.facing


## Where someone on an errand goes: the puck, a player he is going to hit, or a place.
func _errand_spot(errand: Dictionary) -> Vector2:
	if errand.has("body"):
		# Someone with the puck is met where he will be. From close by he just goes for him.
		var target: Skater = errand["body"]
		if target == _actor and _time_left() > 0.7:
			return _place + (target.pos - _place).limit_length(_time_left() * 2.0)
		var far: float = 2.5 if _check.is_empty() and _find_play(_moments[_next], "hit").is_empty() else 0.0
		# He comes from the middle of the ice, so that the boards are behind whoever he hits.
		var inwards := inside_rink(target.pos, 3.5) - target.pos
		return target.pos + target.vel * clampf(float(errand.get("at", _now)) - _now, 0.2, 0.7) + target.pos.direction_to(_net_ahead_of(target)) * far + (inwards.limit_length(1.2) if errand["skater"].pos.distance_to(target.pos) > 1.8 else Vector2.ZERO)
	return puck + puck_vel * 0.2 if errand["follow"] else errand["spot"]


## The last metres before a check: straight for where the other one is going, to be there in time.
func _close_in(skater: Skater, target: Skater, time: float) -> void:
	var inwards := inside_rink(target.pos, 3.5) - target.pos
	var gap := target.pos + inwards.limit_length(1.0) * minf(time, 1.0) - skater.pos
	_push(skater, (target.vel + gap / maxf(time, 0.35)).limit_length(Skating.top_speed(skater.player.rating("skating"))))


## The one nearest the puck takes the man. In front of a rush he skates backwards and closes the gap as the other slows;
## anyone slower he meets body on body, from the middle of the ice so the boards are behind him, beside the puck and not on it.
func _pressure(skater: Skater, top: float) -> void:
	var net := Vector2(-attack_direction(skater.side) * GOAL_LINE, 0)
	var man := carrier
	if man == null or man.side == skater.side or man.down > 0.0 or skater.pos.distance_to(man.pos) > ANGLE_FROM:
		# On the way there it depends on how well he reads it. Once he is there it is body against body.
		_skate(skater, reading.angle(skater), top)
		return
	var home := man.pos.direction_to(net)
	var rush := maxf(man.vel.dot(home), 0.0)
	# Hard men take the body sooner and lean on harder.
	var bite := 0.45 + skater.player.rating("checking") * 0.0055
	var inwards := inside_rink(man.pos, 3.5) - man.pos
	var across := home.orthogonal()
	if (puck - man.pos).dot(across) > 0.0:
		across = -across
	var lateral := inwards.normalized() if inwards.length() > 0.3 else across
	var side_on := (home * 0.7 + lateral * 0.7).normalized()
	# Contact is a little closer than two bodies, so that he keeps leaning on him.
	# He only gives ground in the middle of the ice. In his own end and along the boards he steps up.
	var gives := clampf((rush - 3.0 * bite) / 2.0, 0.0, 1.0) * clampf((man.pos.distance_to(net) - 20.0) / 4.0, 0.0, 1.0) * (0.0 if inwards.length() > 0.3 else 1.0)
	var want := lerpf(BODY * 0.85, clampf(rush * 0.3, 1.2, 2.4), gives)
	var spot := inside_rink(man.pos + side_on * want, 0.4)
	_push(skater, (man.vel + (spot - skater.pos) / lerpf(0.6, 0.3, bite)).limit_length(minf(top, Skating.top_speed(skater.player.rating("skating")))))


func _is_in_his_way(skater: Skater) -> bool:
	if carrier == null or carrier.side == skater.side or skater.role == "G" or carrier.down > 0.0:
		return false
	var net := Vector2(-attack_direction(skater.side) * GOAL_LINE, 0)
	return skater.pos.distance_to(carrier.pos) < 2.4 and carrier.pos.direction_to(skater.pos).dot(carrier.pos.direction_to(net)) > 0.4


## The net he shoots at.
func _net_ahead_of(skater: Skater) -> Vector2:
	return Vector2(attack_direction(skater.side) * GOAL_LINE, 0)


## Nobody skates through anybody else. They bump and slow each other down. Whoever has a job to do keeps his line and
## the other gives way.
func _keep_apart() -> void:
	for i in skaters.size():
		var one := skaters[i]
		if _is_at_gate(one):
			continue
		for j in range(i + 1, skaters.size()):
			var two := skaters[j]
			var gap := two.pos - one.pos
			if absf(gap.x) > BODY or absf(gap.y) > BODY or _is_at_gate(two):
				continue
			var distance := gap.length()
			var room := 0.68 if one.is_close and two.is_close else BODY
			if distance >= room:
				continue
			var way := gap / distance if distance > 0.01 else Vector2.RIGHT
			var one_stays := one == _actor or one.role == "G"
			var two_stays := two == _actor or two.role == "G"
			if phase == Phase.PLAY:
				var after := Contact.collide(one.vel, two.vel, Contact.weight(one.player) * (4.0 if one_stays else 1.0), Contact.weight(two.player) * (4.0 if two_stays else 1.0), way, 0.0)
				_bump(one, after[0] - one.vel)
				_bump(two, after[1] - two.vel)
			# Then they move apart over a few steps.
			var push := way * minf(room - distance, 0.06 if phase == Phase.PLAY else 0.12)
			if one_stays == two_stays:
				one.pos -= push * 0.5
				two.pos += push * 0.5
			elif one_stays:
				two.pos += push
			else:
				one.pos -= push
	for skater in skaters:
		skater.pos = inside_rink(skater.pos, 0.0 if skater.leaving else 0.4)


## Players on their way off get out of everybody's way during play. While it's stopped only the gates are free for all.
func _is_at_gate(skater: Skater) -> bool:
	return skater.leaving and (phase == Phase.PLAY or skater.pos.distance_to(exit_for(skater)) < 2.0)


func _errand_for(skater: Skater) -> Dictionary:
	if not _check.is_empty() and _check["hitter"] == skater:
		return {"skater": skater, "body": _check["target"]}
	for errand in _errands:
		if errand["skater"] == skater and _now >= float(errand["from"]):
			if errand.has("waits"):
				var spot: Vector2 = errand["spot"]
				var time := maxf(float(errand["at"]) - _now, 0.0)
				if skater.pos.distance_to(spot) < Skating.reach(skater.vel, skater.pos.direction_to(spot), time, skater.player.rating("skating")) * 0.75 - 1.0:
					continue
				errand.erase("waits")
			return errand
	return {}


## Gets to a place at the right moment and at full speed: he takes a run-up, so he waits a few metres before it if he's early.
func _run_through(skater: Skater, spot: Vector2, time: float, through: Vector2) -> void:
	var way := through.normalized()
	var pace := through.length()
	var rating := skater.player.rating("skating")
	var run := 0.0
	var aim := spot
	# The longest run-up he still has time for.
	for share: float in [1.0, 0.75, 0.5, 0.3]:
		pace = through.length() * share
		# Seconds before the end at which he sets off.
		run = minf(time, pace / RUN_UP)
		aim = inside_rink(spot - way * (pace * run - RUN_UP * run * run * 0.5), 1.0)
		if skater.pos.distance_to(aim) < maxf(Skating.reach(skater.vel, skater.pos.direction_to(aim), time - run, rating), 0.0) * 0.85 + 1.2:
			break
	var wanted := way * (pace - RUN_UP * run) * (1.0 if time < pace / RUN_UP + 0.3 else 0.0) + (aim - skater.pos) * maxf(1.5, 1.0 / maxf(time, 0.15))
	if skater.pos.distance_to(aim) > 5.0:
		_skate_by(skater, aim, maxf(time - pace / RUN_UP * 0.5, 0.2))
		return
	wanted = wanted.limit_length(Skating.top_speed(skater.player.rating("skating")))
	_push(skater, Skating.curve(skater.vel, wanted, wanted.length()) if wanted.length() > 1.0 else wanted)


## Skates so as to arrive just in time, still moving. `stays` is for someone who has to be there and not just pass by.
func _skate_by(skater: Skater, target: Vector2, time: float, stays := false) -> void:
	var first := Skating.round_net(skater.pos, target, 1.5)
	var offset := first - skater.pos
	var way := offset.normalized()
	# All the way, also when he has to go round the net first.
	var distance := offset.length() + first.distance_to(target)
	var speed := Skating.pace_for(distance, time, skater.vel.dot(way))
	if stays:
		speed = minf(speed, distance * 2.2 + 2.5)
	_push(skater, Skating.curve(skater.vel, offset, minf(speed, Skating.top_speed(skater.player.rating("skating")))))


## Skates to a place and stops there.
func _skate(skater: Skater, target: Vector2, top_speed: float) -> void:
	# Away from the puck there is no hurry: he sees a moment later that he has to be somewhere else, and glides there in
	# wide curves.
	var is_easy := phase == Phase.PLAY and not skater.leaving and skater != _chain_first() and skater.pos.distance_to(puck) > 5.0 and skater.pos.distance_to(target) < 9.0
	if not skater.aim.is_finite() or skater.aim.distance_to(target) > 14.0:
		skater.aim = target
	skater.aim = skater.aim.lerp(target, 0.12 if is_easy else 0.3)
	target = Skating.round_net(skater.pos, skater.aim, 1.5)
	var offset := target - skater.pos
	var distance := offset.length()
	_push(skater, Skating.curve(skater.vel, offset, minf(minf(distance * 1.6, sqrt(9.0 * distance)), top_speed), 0.5 if is_easy else 1.0))


## Lets a player go as he wants, as far as his skates and his balance allow.
func _push(skater: Skater, wanted: Vector2) -> void:
	if slide_along(skater):
		return
	var rating := skater.player.rating("skating")
	var control := 1.0 - 0.75 * minf(skater.stagger * 2.5, 1.0)
	if not _check.is_empty() and _check["target"] == skater and skater.pos.distance_to((_check["hitter"] as Skater).pos) < 6.0:
		# He sees it coming and braces himself.
		wanted *= 0.4
	wanted = _mind_line(skater, wanted)
	# He looks where he's going, and slows down before he runs into the boards or a net.
	var ahead := skater.pos + skater.vel * 0.55
	if not skater.leaving:
		wanted = _make_way(skater, wanted) + (outside_nets(inside_rink(ahead, 0.7), 1.6) - ahead) * 2.2
	skater.accel = Skating.build_up(skater.accel, Skating.change(skater.vel, wanted, skater.facing, rating, control) - skater.vel, wanted - skater.vel)
	skater.vel += skater.accel * STEP
	_glide(skater)
	var look := puck - skater.pos
	var speed := skater.vel.length()
	# A defender backs up in front of the play, facing it, for as long as he can keep up that way.
	# Once he does, it takes more to make him turn round, so that he doesn't spin back and forth.
	var most := 6.2 if skater.backs_up else 4.8
	var least := -0.1 if skater.backs_up else -0.5
	skater.backs_up = skater.side != _possession and speed < most and speed > 0.4 and skater.vel.dot(look) < least * speed * look.length() and look.length() > 2.0
	# So does someone who is about to get the puck.
	var receives := skater == _chain_first() and carrier != skater and (_left < 0.7 or look.length() < 4.0)
	if skater == carrier or skater.leaving or (speed > (2.4 if skater.was_vel.length() > speed else 3.2) and not skater.backs_up and not receives):
		look = skater.vel
	if skater == _actor and _wound_up:
		look = Vector2(attack_direction(skater.side) * GOAL_LINE, 0) - skater.pos
	if look.length() > 0.2:
		var turned := Skating.turn(skater.facing, skater.spin, look, control)
		skater.facing = turned[0]
		skater.spin = turned[1]


## Moves him along at the speed he has. The boards and the nets stop him.
func _glide(skater: Skater) -> void:
	var spot := skater.pos + (skater.was_vel + skater.vel) * 0.5 * STEP
	var allowed := inside_rink(spot, 0.0 if skater.leaving else 0.4)
	if skater.role != "G":
		allowed = outside_nets(allowed, 1.5)
	if not allowed.is_equal_approx(spot):
		var way := spot.direction_to(allowed)
		# The boards give a little and push back. The net goes nowhere either.
		_bump(skater, way * maxf(-skater.vel.dot(way), 0.0) * (1.0 + (Contact.BOARDS_BOUNCE if skater.vel.dot(-way) > 1.5 else 0.0)))
		skater.accel += way * maxf(-skater.accel.dot(way), 0.0)
	skater.pos = allowed


## Someone who is down slides on across the ice until he's up again. Returns whether he is.
static func slide_along(skater: Skater) -> bool:
	skater.stagger = maxf(skater.stagger - STEP, 0.0)
	if skater.down <= 0.0:
		return false
	skater.down = maxf(skater.down - STEP, 0.0)
	# A body on the ice slows down by its own friction. Getting up, he digs his skates in and stops.
	skater.vel = skater.vel.move_toward(Vector2.ZERO, (Contact.SLIDE_SLOWING if skater.down > skater.up_for else Skating.BRAKE * 0.5) * STEP)
	var spot := skater.pos + skater.vel * STEP
	# A body on the ice needs more room than one on its skates, so the boards push it back a little.
	skater.pos = outside_nets(inside_rink(spot, 0.5), 1.5).move_toward(inside_rink(spot, 1.3), 1.5 * STEP)
	if skater.pos.distance_to(spot) > 0.01:
		skater.vel *= 0.6
	return true


## Steers round players he would run into, and out of the way of a shot or a pass.
func _make_way(skater: Skater, wanted: Vector2) -> Vector2:
	if skater == _actor or skater == _chain_first():
		return wanted
	var hits: Skater = _check["target"] if not _check.is_empty() and _check["hitter"] == skater else null
	var aside := Vector2.ZERO
	for other in skaters:
		var apart := skater.pos - other.pos
		if other == skater or other == hits or other.leaving or absf(apart.x) > 4.0 or absf(apart.y) > 4.0:
			continue
		if other == carrier and skater.side != other.side:
			# Whoever goes after the puck means to get close.
			continue
		var closing := skater.vel - other.vel
		var soon := clampf(-apart.dot(closing) / maxf(closing.length_squared(), 0.01), 0.0, 0.7)
		var pass_by := apart + closing * soon
		var room := pass_by.length()
		if room < 1.4:
			aside += (pass_by / room if room > 0.1 else apart.normalized().orthogonal()) * (1.4 - room) * (3.0 - 2.0 * soon)
	var shoots_soon: bool = _actor != null and carrier == _actor and _moments[_next]["main"]["play"] == "shot" and _time_left() < 0.9
	if shoots_soon or _puck_state == Puck.PASSED or not _shot.is_empty():
		var to := Vector2(attack_direction(_possession) * GOAL_LINE, 0) if shoots_soon else _target
		var near := Geometry2D.get_closest_point_to_segment(skater.pos, puck, to)
		var gap := skater.pos - near
		var is_blocker: bool = shoots_soon and _moments[_next]["main"].get("other", 0) == skater.player.id
		if gap.length() < 0.8 and near.distance_to(puck) > 0.5 and not is_blocker:
			aside += (gap.normalized() if gap.length() > 0.05 else puck.direction_to(to).orthogonal()) * (0.8 - gap.length()) * 7.0
	return wanted + aside.limit_length(3.0)


func _chain_first() -> Skater:
	return _chain[0] if not _chain.is_empty() else null


## A goalie follows the puck from side to side, holds still for a shot, and slides across when he has to.
func _mind_net(goalie: Skater) -> void:
	var plan := reading.mind_net(goalie)
	var target: Vector2 = plan["spot"]
	var is_at_post: bool = plan.get("post", false)
	if not is_at_post and _shot.is_empty() and not plan["hold"]:
		target = _clear_of_post(goalie, target)
	var gap := target - goalie.pos
	var shot_soon: bool = _next < _moments.size() and (_moments[_next]["main"] as Dictionary).get("play", "") == "shot" and _time_left() < 1.2
	# One push and a glide, then he's set again, rather than creeping along with every move of the puck.
	if gap.length() > (0.05 if is_at_post else (GOALIE_READY if shot_soon else GOALIE_PATIENCE)):
		goalie.slides = true
	elif gap.length() < 0.04:
		goalie.slides = false
	var wanted := gap.normalized() * minf(minf(gap.length() * 6.0, sqrt(2.0 * GOALIE_PUSH * 0.5 * gap.length())), GOALIE_SPEED) if goalie.slides else Vector2.ZERO
	goalie.accel = goalie.accel.move_toward(((wanted - goalie.vel) / 0.1).limit_length(GOALIE_PUSH), GOALIE_PUSH * 10.0 * STEP)
	goalie.vel += goalie.accel * STEP
	_glide(goalie)
	var turned := Skating.turn(goalie.facing, goalie.spin, _no_further_round(goalie, plan["look"]))
	goalie.facing = turned[0]
	goalie.spin = turned[1]


func goalie_target(goalie: Skater) -> Vector2:
	var net := Vector2(-attack_direction(goalie.side) * GOAL_LINE, 0)
	var out := (puck - net).normalized() * 1.1
	# Stay in front of the goal line even when the puck is behind the net.
	if out.x * -signf(net.x) < 0.3:
		out.x = -signf(net.x) * 0.3
	# Beside the puck he's against the post, not in it.
	out.x = -signf(net.x) * maxf(absf(out.x), 0.5)
	var wide := lerpf(GOALIE_WIDE.x, GOALIE_WIDE.y, smoothstep(0.5, 1.1, absf(out.x)))
	return net + Vector2(out.x, clampf(out.y, -wide, wide))


## Beside the puck he's against the post, not in it.
func _clear_of_post(goalie: Skater, spot: Vector2) -> Vector2:
	var net := Vector2(-attack_direction(goalie.side) * GOAL_LINE, 0)
	var out := spot - net
	out.x = -signf(net.x) * maxf(absf(out.x), 0.5)
	var wide := lerpf(GOALIE_WIDE.x, GOALIE_WIDE.y, smoothstep(0.5, 1.1, absf(out.x)))
	return net + Vector2(out.x, clampf(out.y, -wide, wide))


## Which way he faces: the puck, but with his back to his own net, only looking over his shoulder when it's behind it.
func goalie_look(goalie: Skater) -> Vector2:
	return _no_further_round(goalie, puck - goalie.pos)


func _no_further_round(goalie: Skater, way: Vector2) -> Vector2:
	var out := Vector2(attack_direction(goalie.side), 0)
	var turn := out.angle_to(way)
	return out.rotated(clampf(turn, -GOALIE_TURN, GOALIE_TURN))


## Brings the puck up to where he will pass from. If he gets there early he doesn't stop and wait: he keeps his feet moving
## and curls across the ice, back towards his own end when he runs out of room.
func _carry_on(skater: Skater, most: float) -> void:
	var there := _carry_target(skater)
	var speed := skater.vel.length()
	var distance := skater.pos.distance_to(there)
	if distance > 3.0 + speed * 0.35:
		_skate_by(skater, there, maxf(distance / most, STEP))
		return
	var forward := attack_direction(skater.side)
	var side := signf(skater.vel.y) if absf(skater.vel.y) > 0.8 else (-signf(skater.pos.y) if skater.pos.y != 0.0 else 1.0)
	# Past the place he comes back a little, short of it he drifts up.
	var along := clampf((there.x - skater.pos.x) * forward * 0.35, -1.0, 0.6)
	var way := Vector2(forward * along, side)
	if skater.pos.y * side > HALF_WIDTH - 5.0:
		way = Vector2(-forward, 0) if skater.vel.y * side > 1.0 else Vector2(-forward * 0.4, -side)
	var target := Skating.round_net(skater.pos, inside_rink(skater.pos + way.normalized() * 6.0, 1.5), 1.8)
	_push(skater, Skating.curve(skater.vel, target - skater.pos, minf(CARRY_PACE, most)))


## Someone who is going to pass moves up with the play, but leaves crossing the line to whoever does it next.
func _carry_target(skater: Skater) -> Vector2:
	var direction := attack_direction(skater.side)
	var x := _place.x * direction - 3.0
	if _holds_zone(skater.side):
		x = maxf(x, BLUE_LINE + HOLD_LINE)
	return inside_rink(Vector2(direction * x, lerpf(skater.pos.y, direction * float(LANE[skater.role]), 0.5)), 1.0)


# --- Helpers ---

func skater_for(id: int) -> Skater:
	for skater in skaters:
		if skater.player.id == id:
			return skater
	return null


func _find(side: int, role: String) -> Skater:
	for skater in skaters:
		if skater.side == side and skater.role == role and not skater.leaving:
			return skater
	return null


## The closest point inside the boards.
static func inside_rink(point: Vector2, margin: float) -> Vector2:
	var inset := Vector2(HALF_LENGTH - CORNER_RADIUS, HALF_WIDTH - CORNER_RADIUS)
	var corner := point.abs() - inset
	var radius := CORNER_RADIUS - margin
	if corner.x > 0.0 and corner.y > 0.0:
		if corner.length() <= radius:
			return point
		return (inset + corner.normalized() * radius) * point.sign()
	return point.clamp(-inset - Vector2.ONE * radius, inset + Vector2.ONE * radius)


## Pushes a point out of a circle around each net.
static func outside_nets(point: Vector2, radius: float) -> Vector2:
	var net := Vector2(signf(point.x) * (GOAL_LINE + 0.7), 0)
	var offset := point - net
	if offset.length_squared() >= radius * radius or offset.is_zero_approx():
		return point
	return net + offset.normalized() * radius
