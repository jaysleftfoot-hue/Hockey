class_name GameSim
extends RefCounted
## The engine that decides every game, watched or not. It follows the puck from one possession to the
## next: faceoffs, breakouts, zone entries, shots and stoppages, with line changes, penalties and
## tired legs. The 3D match only shows what happened here.
##
## All luck comes from the generator passed to play(), so the same seed gives the same game. Details
## that are only there to be seen, such as where a pass went, use a second generator, so recording
## a game's plays never changes it.

## Zones as the team with the puck sees them.
enum {OWN, NEUTRAL, ATTACK}
## What a skater can be picked for. See Skater.weights.
enum {CARRY, OUTSIDE, SLOT, CREASE, POINT, CHECK, BLOCK, STEAL, FOUL, HIT_BY, FIGHT}

const FACEOFF_EDGE := 0.018
const SKILL_EDGE := 0.0132
const HOME_EDGE := 0.0072
const BREAKOUT := 0.76
const ENTRY := 0.66
const ENTRY_WITH_CONTROL := 0.52
const DUMP_WON := 0.42
const ATTEMPT := 0.402
const LOSE_IN_ATTACK := 0.27
const FREEZE := 0.34
## How much harder a team shoots, and how much better its chances get, when it is well behind.
const PUSH := 0.30
const PUSH_QUALITY := 0.35
## What stops play, tuned to 60 real games from 2022 to 2026: 5.3 offsides, 8.2 icings and 9.7 pucks out of play in each.
## Offsides are a share of the entries that fail, and icings of the breakouts.
const OFFSIDE := 0.063
const ICING := 0.20
## How often the puck leaves the rink: of the entries that fail, of the blocked shots and of the missed ones. Most of it
## is off a blocked shot.
const CHIPPED_OUT := 0.026
const BLOCKED_OUT := 0.16
const MISSED_OUT := 0.12
const REBOUND := 0.128
## The coach has no line in mind, see Lines.pulls().
const NO_PULLS: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Minor penalties per second of play, for both teams together.
const FOUL_RATE := 0.00216
const FIGHT_SHARE := 0.03
const HIT_CHANCE := 0.175
const INJURY_PER_HIT := 0.0034
## Kinds of shots: { share of attempts, blocked, missed, chance to score when not blocked,
## how far from the net in metres, how wide }.
const SHOTS := {
	"point": {"share": 0.32, "blocked": 0.38, "missed": 0.35, "danger": 0.0155, "near": 15.0, "far": 18.5, "wide": 8.0},
	"outside": {"share": 0.35, "blocked": 0.22, "missed": 0.39, "danger": 0.0283, "near": 7.5, "far": 13.5, "wide": 8.5},
	"slot": {"share": 0.23, "blocked": 0.18, "missed": 0.37, "danger": 0.0762, "near": 4.0, "far": 9.0, "wide": 3.2},
	"crease": {"share": 0.10, "blocked": 0.09, "missed": 0.39, "danger": 0.109, "near": 1.2, "far": 3.4, "wide": 1.8},
}
const SHOT_KINDS: Array[String] = ["point", "outside", "slot", "crease"]
## What a skater is picked for when that kind of shot is taken.
const SHOT_JOBS := {"point": POINT, "outside": OUTSIDE, "slot": SLOT, "crease": CREASE}
## How far a player's night can be from his usual level, in rating points. Part of it is form, which carries over from
## game to game and fades: after each game this much of it is left.
const NIGHT := 2.2
const FORM_LEFT := 0.88
const FORM_CHANGE := 1.35
## A goalie has better and worse nights than a skater, and his hot and cold spells last for weeks.
const GOALIE_NIGHT := 4.5
const GOALIE_FORM_LEFT := 0.965
const GOALIE_FORM_CHANGE := 0.75
## About how good a starting goalie is. The rule "goalie_impact" stretches or shrinks the distance from here.
const USUAL_GOALIE := 80.0
## Rating points a goalie loses when he also played yesterday, for each start in a row after the first few, and at most for those.
const TIRED_YESTERDAY := 3.0
const FRESH_STARTS := 6
const TIRED_PER_START := 0.4
const TIRED_MOST := 3.0
## How good the chance is after a goalie loses the puck behind his net.
const MISPLAY_CHANCE := 3.0

const FOULS: Array[String] = ["tripping", "hooking", "holding", "slashing", "interference", "high-sticking", "roughing", "cross-checking"]
const GOAL_LINE := 27.127


class Skater:
	var player: Player
	var is_defender := false
	var move := 0.0
	var create := 0.0
	var guard := 0.0
	var press := 0.0
	var shot := 0.0
	var faceoffs := 0.0
	var power := 0.0
	var weights := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	## How he leans. See StyleEffects.
	var habits := Vector4.ZERO
	var grit := Vector3.ZERO
	## How much the coach likes him on the power play, as its quarterback and on the penalty kill.
	var for_power := 0.0
	var for_point := 0.0
	var for_kill := 0.0
	## See HockeySense.
	var sense := Vector4.ZERO
	var energy := 1.0
	var on_since := 0.0
	## The stat for his time on this shift: "pptoi", "shtoi" or "" for even strength.
	var on_for := ""
	var off_since := 0.0
	var is_on := false
	var box_until := -1.0
	var hurt := false
	var time := 0.0
	var plus_minus := 0
	var attempts_for := 0
	var attempts_against := 0

	## `night` is how much better or worse than usual he is tonight, in rating points.
	func _init(p_player: Player, slot: String, rules: Dictionary, night: float) -> void:
		player = p_player
		is_defender = slot in ["LD", "RD"]
		night += Generational.touch(player)
		var hand := Handedness.multipliers(player, slot, rules)
		var skating := player.rating("skating") + night * 0.5
		var passing: float = player.rating("passing") * hand["passing"] + night
		var handling := player.rating("puck_handling") + night
		var checking := player.rating("checking")
		shot = player.rating("shooting") * hand["shooting"] + night
		guard = player.defend() * hand["defending"] + night * 0.5
		move = skating * 0.35 + passing * 0.35 + handling * 0.3
		create = passing * 0.35 + handling * 0.3 + skating * 0.15 + shot * 0.2
		press = checking * 0.4 + skating * 0.35 + guard * 0.25
		faceoffs = player.rating("faceoffs")
		# Raising it to a power lets good players do clearly more of the work.
		weights[CARRY] = pow((passing + handling) / 140.0, 3.6) * (0.66 if is_defender else 1.0)
		weights[OUTSIDE] = pow(shot / 70.0, 0.2) * (0.145 if is_defender else 1.0)
		weights[SLOT] = weights[OUTSIDE]
		weights[CREASE] = weights[OUTSIDE]
		weights[POINT] = pow(shot / 70.0, 0.8) * (1.0 if is_defender else 0.09)
		weights[CHECK] = pow(checking / 70.0, 2.5)
		weights[BLOCK] = pow(guard / 70.0, 1.5) * (1.0 if is_defender else 0.42)
		weights[FOUL] = pow(checking / 70.0, 1.2) * pow(70.0 / skating, 1.2)
		weights[STEAL] = weights[BLOCK]
		weights[HIT_BY] = 1.0
		StyleEffects.apply(self)
		sense = HockeySense.apply(player, weights)

	func available(now: float) -> bool:
		return not hurt and box_until <= now


class Bench:
	var team: Team
	var forwards: Array[Skater] = []
	var defenders: Array[Skater] = []
	var lines: Array = []
	var pairs: Array = []
	## Power play units of five, and penalty kill units of two forwards and two defenders.
	var power: Array = []
	var kill: Array = []
	## Units of three for overtime.
	var threes: Array = []
	var goalie: Player
	var goalie_out := false
	var goalie_since := 0.0
	## Reflexes, positioning and rebound control of the goalie in net tonight, and how he likes to play.
	var reflexes := 0.0
	var position := 0.0
	var rebounds := 0.0
	var challenge := 0.0
	var smother := 0.0
	var play_puck := 0.0
	var choices := {}
	## What the coach adds to every player tonight. See Coach.
	var lift := 0.0
	## What the plans of both teams come to. See Tactics.
	var book: Tactics.Book
	## What each line and pair gets from its chemistry and its job. See Lines.
	var line_units: Array[Lines.Unit] = []
	var pair_units: Array[Lines.Unit] = []
	var line_share: Array = []
	var pair_share: Array = []
	var line_time: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var pair_time: Array[float] = [0.0, 0.0, 0.0]
	var line := 0
	var pair := 0
	var special := 0
	var checking_line := 0
	## Who is on the ice, and what they add up to.
	var ice: Array[Skater] = []
	var mode := ""
	var move := 0.0
	var create := 0.0
	var guard := 0.0
	var press := 0.0
	## The average leanings of everyone on the ice. See StyleEffects.
	var habits := Vector4.ZERO
	var grit := Vector3.ZERO
	## The average hockey sense of everyone on the ice, that of the goalie, and when he last let one in. See HockeySense.
	var sense := Vector4.ZERO
	var goalie_sense := Vector4.ZERO
	var beaten_at := -INF
	## What the sense of those on the ice does in the attacking zone, with and without the puck. See HockeySense.think_together.
	var patience := 1.0
	var care := 1.0
	var denial := 1.0
	var bother := 1.0
	var forwards_since := 0.0
	var defenders_since := 0.0
	var forward_shift := 45.0
	var defender_shift := 50.0
	## Penalties that leave the team short: { skater, until, major }
	var box: Array[Dictionary] = []
	var tired := 0.0
	var totals := {"attempts": 0, "xg": 0.0, "hits": 0, "blocks": 0, "faceoffs": 0, "pim": 0, "pp": 0, "ppg": 0, "rushes": 0}


var result := GameResult.new()

var _rules: Dictionary
var _rng: RandomNumberGenerator
var _look := RandomNumberGenerator.new()
var _recording := false
var _sides: Array[Bench] = []
var _now := 0.0
var _period := 1
var _regulation := 3
var _period_start := 0.0
var _period_end := 0.0
var _skaters := 5
var _overtime := false
var _over := false
## Set when the number of skaters may have changed.
var _count_again := true
var _with := 0
var _zone := NEUTRAL
## How good a chance the current attack is: a rush or a turnover beats a set defense.
var _chance := 1.0
## Whoever had the puck this possession, latest last.
var _touches: Array[Skater] = []
var _foul_scale := 1.0
## Some games are far more physical than others.
var _rough := 1.0
var _fight_scale := 1.0
var _injury_scale := 1.0
var _lineups: Array[Dictionary] = []
## The side whose attacking zone the next faceoff is in, or -1 for the middle.
var _drop_near := -1


## Plays a whole game. `rest` is how many days off each team had; one played yesterday is a bit slower.
## With `record`, the result also gets a list of everything that happened. See GameResult.plays.
static func play(home: Team, away: Team, rules: Dictionary, rng: RandomNumberGenerator, record := false, rest: Array[int] = [2, 2]) -> GameResult:
	var sim := GameSim.new()
	sim._run(home, away, rules, rng, record, rest)
	return sim.result


func _run(home: Team, away: Team, rules: Dictionary, rng: RandomNumberGenerator, record: bool, rest: Array[int]) -> void:
	_rules = rules
	_rng = rng
	_recording = record
	_look.seed = rng.seed + 1
	_rough = exp(rng.randfn(-0.04, 0.28))
	_foul_scale = float(rules.get("penalties", 1.0))
	_fight_scale = float(rules.get("fighting", 1.0))
	_injury_scale = float(rules.get("injuries", 1.0))
	for team: Team in [home, away]:
		var days_off := rest[_sides.size()]
		_lineups.append(team.lineup(rng, days_off))
		_sides.append(_prepare(team, _lineups[-1], days_off))
	Tactics.get_ready(_sides, _lineups)
	for i in 2:
		_sides[i].line_share = Tactics.LINE_SHARE[_sides[i].choices["ice_time"]]
		_sides[i].pair_share = Tactics.PAIR_SHARE[_sides[i].choices["ice_time"]]
		_note("tactics", i, {"choices": _sides[i].book.now})
	_regulation = int(rules["periods"])
	for number in range(1, _regulation + 1):
		_play_period(number, float(rules["period_minutes"]) * 60.0, 5, false)
	var extra := 0
	while result.winner() == -1 and float(rules["overtime_minutes"]) > 0.0 and (extra == 0 or bool(rules.get("endless_overtime", false))):
		extra += 1
		_play_period(_regulation + extra, float(rules["overtime_minutes"]) * 60.0, int(rules["overtime_skaters"]), true)
		if result.winner() != -1:
			result.decided_in = "OT"
	if result.winner() == -1 and bool(rules["shootout"]):
		SimMath.settle_shootout(result, _lineups, rng)
		_note("shootout", result.winner())
	_finish()


# --- Getting ready ---

func _prepare(team: Team, lineup: Dictionary, rest: int) -> Bench:
	var side := Bench.new()
	side.team = team
	side.tired = 1.5 if rest <= 1 else 0.0
	side.lift = team.coach.lift() if team.coach else 0.0
	for unit: Array in lineup["forwards"]:
		side.lines.append(_unit(unit, Team.FORWARD_SLOTS, side.forwards, side.lift))
	for unit: Array in lineup["defense"]:
		side.pairs.append(_unit(unit, Team.DEFENSE_SLOTS, side.defenders, side.lift))
	var starter: Player = lineup["goalie"]
	_set_goalie(side, starter, _goalie_tired(starter, rest))
	for goalie in team.everyone():
		if goalie.is_goalie():
			result.starts[goalie.id] = goalie.starts_in_row + 1 if goalie == starter else 0

	Lines.get_ready(side, lineup)
	side.checking_line = Lines.checking_line(side)
	var skaters := {}
	for skater in side.forwards + side.defenders:
		skaters[skater.player] = skater
	var units := Lines.special_units(team, lineup)
	for kind: Array in [[side.power, "power"], [side.kill, "kill"], [side.threes, "threes"]]:
		for unit: Array in units[kind[1]]:
			kind[0].append(unit.map(func(player: Player) -> Skater: return skaters[player]))
	return side


func _unit(players: Array, slots: Array[String], everyone: Array[Skater], lift: float) -> Array:
	var unit: Array = []
	for i in players.size():
		if players[i] == null:
			continue
		var skater := Skater.new(players[i], slots[i], _rules, _night(players[i]) + lift)
		unit.append(skater)
		everyone.append(skater)
	return unit


## How much better or worse than usual a player is in this game. Updates his form for the next one.
func _night(player: Player) -> float:
	var swing := StyleEffects.swing(player)
	var news := _rng.randfn(0.0, 1.0) * swing
	var goalie := player.is_goalie()
	result.form[player.id] = snappedf(player.form * (GOALIE_FORM_LEFT if goalie else FORM_LEFT) + news * (GOALIE_FORM_CHANGE if goalie else FORM_CHANGE), 1.0 / 1024.0)
	return player.form + (news * 0.6 + _rng.randfn(0.0, 0.8) * swing) * (GOALIE_NIGHT if goalie else NIGHT)


## How many rating points a goalie loses because he played yesterday, or has not had a night off for a while.
func _goalie_tired(goalie: Player, days_off: int) -> float:
	var tired := clampf((goalie.starts_in_row - FRESH_STARTS) * TIRED_PER_START, 0.0, TIRED_MOST)
	if days_off <= 1 and goalie.starts_in_row > 0:
		tired += TIRED_YESTERDAY
	return tired * float(_rules.get("goalie_fatigue", 1.0))


func _set_goalie(side: Bench, goalie: Player, tired := 0.0) -> void:
	var impact := float(_rules.get("goalie_impact", 1.0))
	var night := _night(goalie) + side.lift - tired + USUAL_GOALIE * (1.0 - impact)
	side.goalie = goalie
	side.goalie_since = _now
	side.challenge = goalie.tendency("challenge")
	side.smother = goalie.tendency("smother")
	side.play_puck = goalie.tendency("play_puck")
	side.goalie_sense = HockeySense.of_goalie(goalie)
	side.beaten_at = -INF
	side.reflexes = goalie.rating("reflexes") * impact + night
	side.position = goalie.rating("positioning") * impact + night
	side.rebounds = goalie.rating("rebounds") * impact + USUAL_GOALIE * (1.0 - impact)
	result.line(goalie)


# --- Playing ---

func _play_period(number: int, seconds: float, skaters: int, overtime: bool) -> void:
	_period = number
	_period_start = _now
	_period_end = _now + seconds
	_skaters = skaters
	_overtime = overtime
	_over = false
	for side in _sides:
		for skater in side.forwards + side.defenders:
			skater.energy = 1.0
		if _injury_scale > 0.0 and _rng.randf() < 0.0010 * _injury_scale:
			_hurt_goalie(side)
	_note("period", -1, {"overtime": overtime, "skaters": skaters})
	_faceoff(-1, NEUTRAL)
	while _now < _period_end and not _over:
		_step()
	_now = _period_end if not _over else _now
	_count_again = true
	for side in _sides:
		_put_on(side, [])
		side.mode = ""
	_note("period_end")


## One possession in one zone: a few seconds of play and how it ended.
func _step() -> void:
	var us := _sides[_with]
	var them := _sides[1 - _with]
	var seconds := 0.0
	match _zone:
		OWN: seconds = 3.0 + 6.0 * _rng.randf()
		NEUTRAL: seconds = 2.0 + 3.6 * _rng.randf()
		_: seconds = 2.0 + 6.0 * _rng.randf()
	_now += seconds
	if _now >= _period_end:
		return
	if _update_strength():
		us = _sides[_with]
	if _rng.randf() < seconds * FOUL_RATE * _foul_scale:
		_foul()
		return
	_change_on_the_fly()
	_think_about_goalies()
	_think_about_tactics()
	match _zone:
		OWN: _break_out(us, them)
		NEUTRAL: _enter(us, them)
		_: _attack(us, them)


func _break_out(us: Bench, them: Bench) -> void:
	var carrier := _touch(us)
	if them.goalie_out and _try_empty_net(us, them, carrier, 0.09):
		return
	var short := us.mode.ends_with("kill")
	var chance: float = BREAKOUT * _edge(us.move, them.press) * us.book.edge.breakout * StyleEffects.breakout(us, them) * HockeySense.breakout(us, them)
	if _rng.randf() < chance:
		if _recording:
			_note("breakout", _with, {"player": carrier.player.id})
		_zone = NEUTRAL
		_chance = 1.0
		return
	var roll := _rng.randf()
	var mistakes := HockeySense.mistakes(us)
	if short and not _overtime and roll < 0.6:
		# A penalty killer may shoot it down the ice.
		if _recording:
			_note("clear", _with, {"player": carrier.player.id})
		_turn_over(OWN)
	elif roll < ICING * mistakes and not _overtime:
		_note("icing", _with, {"player": carrier.player.id})
		_faceoff(1 - _with, ATTACK, _with)
	elif roll < (ICING + 0.41 * us.book.edge.gift) * mistakes:
		_lose_puck(us, them, carrier)
		_turn_over(ATTACK)
		_chance = 1.22
	else:
		if _recording:
			_note("loose", _with, {"player": carrier.player.id})
		_turn_over(NEUTRAL)


func _enter(us: Bench, them: Bench) -> void:
	var carrier := _touch(us)
	if them.goalie_out and _try_empty_net(us, them, carrier, 0.15):
		return
	var chance: float = ENTRY * _edge(us.move, them.guard * 0.6 + them.press * 0.4 ) * us.book.edge.entry * StyleEffects.entry(us, them) * HockeySense.entry(us, them)
	if us.ice.size() > them.ice.size():
		chance *= 1.12
	if _overtime and _skaters < 5:
		chance *= 1.15
	if _rng.randf() < chance:
		if _rng.randf() < ENTRY_WITH_CONTROL * _edge(us.create, them.guard) * us.book.edge.control * StyleEffects.control(us) or (_overtime and _skaters < 5):
			var is_rush := _rng.randf() < 0.45 * us.book.edge.rush * HockeySense.rush(us, them)
			if _recording:
				_note("entry", _with, {"player": carrier.player.id, "control": true, "rush": is_rush})
			_zone = ATTACK
			_chance = 1.30 if is_rush else 1.05
			us.totals["rushes"] += 1 if is_rush else 0
			return
		if _recording:
			_note("entry", _with, {"player": carrier.player.id, "control": false})
		_maybe_hit(them, us)
		if _rng.randf() < DUMP_WON * _edge(us.press, them.move) * us.book.edge.dump * StyleEffects.dump_in(us, them):
			_zone = ATTACK
			_chance = 0.95
			_touches.clear()
		elif not them.goalie_out and _rng.randf() < StyleEffects.misplay(them):
			_misplay(us, them)
		else:
			_turn_over(OWN)
		return
	var roll := _rng.randf()
	var offside := OFFSIDE * HockeySense.mistakes(us)
	if roll < offside:
		# Someone gets there too early because the one with the puck takes his time.
		_now = minf(_now + 1.5, _period_end - 0.01)
		_note("offside", _with, {"player": carrier.player.id})
		_faceoff(-1, NEUTRAL)
	elif roll < offside + CHIPPED_OUT:
		_note("out_of_play", _with, {"player": carrier.player.id})
		_faceoff(-1, NEUTRAL)
	elif roll < 0.21:
		# Nobody's fault: it bounces off a skate, and they have it.
		if _recording:
			_note("loose", _with, {"player": carrier.player.id})
		_turn_over(NEUTRAL)
	else:
		_lose_puck(us, them, carrier)
		_turn_over(NEUTRAL)


## The goalie comes out to play a dumped puck and loses it, with his net wide open.
func _misplay(us: Bench, them: Bench) -> void:
	_note("misplay", 1 - _with, {"player": them.goalie.id})
	_now = minf(_now + 2.5 + 1.5 * _rng.randf(), _period_end - 0.01)
	_zone = ATTACK
	_chance = MISPLAY_CHANCE
	_touches.clear()
	_shoot(us, them, true)


func _attack(us: Bench, them: Bench) -> void:
	var extra := us.ice.size() - them.ice.size()
	var chance: float = ATTEMPT * _edge(us.create, them.guard) * us.book.edge.attempts * us.patience * them.denial
	var losing: float = LOSE_IN_ATTACK / _edge(us.create, them.press) * us.book.edge.losses * StyleEffects.losses(us, them) * us.care * them.bother
	var tension := _tension()
	if tension > 0.0:
		losing *= HockeySense.nerves(us, tension)
	if extra > 0:
		chance *= 1.0 + 0.16 * extra
		losing *= 0.55
	elif extra < 0:
		chance *= 0.29
		losing *= 1.6
	if _overtime and _skaters < 5:
		losing *= 0.8
	chance *= 1.0 + PUSH * _push()
	if _is_tight():
		chance *= 0.88
	var roll := _rng.randf()
	if roll < chance:
		_shoot(us, them, false)
	elif roll < chance + losing:
		var carrier := _touch(us)
		_lose_puck(us, them, carrier)
		_turn_over(OWN)
	else:
		var carrier := _touch(us)
		if _recording:
			_note("cycle", _with, {"player": carrier.player.id})
		_chance = maxf(_chance - 0.12, 0.92)


## How hard the team with the puck is pushing, from -1 to 1. Whoever is behind takes more chances,
## and whoever is ahead sits back, more and more as time runs out.
func _push() -> float:
	if _overtime:
		return 0.0
	var behind := clampf((result.goals[1 - _with] - result.goals[_with]) / 2.6, -1.0, 1.0)
	return behind * absf(behind) * (0.35 + 0.65 * _progress())


## Late in a tied game nobody wants to make the mistake.
func _is_tight() -> bool:
	return not _overtime and result.goals[0] == result.goals[1] and _period == _regulation and _period_end - _now < 600.0


## How tense a close game is by now, see HockeySense.
func _tension() -> float:
	if not _overtime and _period_end - _now >= HockeySense.LATE:
		return 0.0
	return HockeySense.pressure(_period_end - _now, result.goals[0] - result.goals[1], _period == int(_rules["periods"]), _overtime)


func _shoot(us: Bench, them: Bench, is_rebound: bool) -> void:
	var extra := us.ice.size() - them.ice.size()
	var kind := "crease"
	if not is_rebound:
		var roll := _rng.randf()
		for i in 4:
			kind = SHOT_KINDS[i]
			roll -= us.book.edge.shares[i]
			if roll < 0.0:
				break
	var shot: Dictionary = SHOTS[kind]
	var shooter := _pick(us.ice, SHOT_JOBS[kind])
	# Most shots come off a pass or two.
	while _touches.size() < 4 and _rng.randf() < 0.985:
		_touches.append(_pick(us.ice, CARRY))
	while shooter in _touches:
		_touches.erase(shooter)
	us.totals["attempts"] += 1
	result.add(shooter.player, "att", 1)
	if extra == 0:
		for skater in us.ice:
			skater.attempts_for += 1
		for skater in them.ice:
			skater.attempts_against += 1
	var play := {}
	if _recording:
		play = {"player": shooter.player.id, "kind": kind, "rebound": is_rebound}
		play["x"] = GOAL_LINE - _look.randf_range(shot["near"], shot["far"])
		play["y"] = _look.randf_range(-shot["wide"], shot["wide"])

	# A big shot from someone who winds up, or a quick one.
	var power := shooter.power
	var blocked: float = shot["blocked"] * us.book.edge.blocked * SimMath.edge(them.guard, us.create, 0.006) * (1.0 + StyleEffects.POWER["blocked"] * power) * StyleEffects.blocks(them)
	if extra > 0:
		blocked *= 0.85
	if not is_rebound and _rng.randf() < blocked:
		var blocker := _pick(them.ice, BLOCK)
		result.add(blocker.player, "blk", 1)
		them.totals["blocks"] += 1
		play["result"] = "block"
		play["other"] = blocker.player.id
		_note("shot", _with, play)
		if _rng.randf() < BLOCKED_OUT:
			_note("out_of_play", _with)
			_faceoff(_with, ATTACK)
		else:
			_puck_loose(0.44)
		return

	# The chance an average shooter scores on an average goalie from here.
	var danger: float = shot["danger"] * _chance * us.book.edge.quality * (us.book.edge.point if kind == "point" else 1.0) * (0.6 + 0.8 * _rng.randf())
	danger *= _edge(us.create, them.guard, 0.0065) * (1.0 + PUSH_QUALITY * _push())
	danger *= StyleEffects.danger(us, them, kind, is_rebound) * (1.0 + StyleEffects.POWER["danger"] * power)
	danger *= HockeySense.danger(us, them, kind, is_rebound, _tension(), _now)
	if us.goalie_out:
		danger *= 1.05
	elif extra > 0:
		danger *= 1.70 + 0.22 * extra
	elif extra < 0:
		danger *= 1.10
	if _overtime and _skaters < 5:
		danger *= 1.62
	if is_rebound:
		danger *= 1.10
	if them.goalie_out:
		danger = 0.75
	danger = minf(danger, 0.85)
	us.totals["xg"] += danger
	result.add(shooter.player, "xg", danger)
	play["xg"] = danger
	if not them.goalie_out:
		result.add(them.goalie, "xga", danger)

	# Reflexes matter most in close and positioning from further out.
	var skill := them.position * 0.7 + them.reflexes * 0.3 if kind in ["point", "outside"] else them.position * 0.42 + them.reflexes * 0.58
	var scoring := danger if them.goalie_out else minf(danger * SimMath.edge(_legs(shooter, shooter.shot), 71.0, 0.0100) * SimMath.edge(73.6, skill, 0.0165), 0.9)
	var roll_goal := _rng.randf()
	if roll_goal < scoring:
		play["result"] = "goal"
		_note("shot", _with, play)
		_score(us, them, shooter)
		return
	if them.goalie_out or roll_goal < scoring + (1.0 - scoring) * float(shot["missed"]) * (1.0 + StyleEffects.POWER["missed"] * power) * SimMath.edge(70.0, shooter.shot, 0.006):
		play["result"] = "miss"
		_note("shot", _with, play)
		# From right in front of the net nobody shoots over the glass.
		if kind != "crease" and _rng.randf() < MISSED_OUT:
			_note("out_of_play", _with)
			_faceoff(_with, ATTACK)
		else:
			_puck_loose(0.43)
		return
	result.add_shot(_with, shooter.player, them.goalie, false)
	play["result"] = "save"
	play["other"] = them.goalie.id
	_note("shot", _with, play)
	var roll_after := _rng.randf()
	var second := REBOUND * SimMath.edge(75.0, them.rebounds, 0.034) * (1.0 + StyleEffects.POWER["rebound"] * power) * us.book.edge.rebound * StyleEffects.second_chance(them) * HockeySense.second_chance(them)
	if is_rebound:
		second *= 0.6
	if roll_after < second:
		_now = minf(_now + 0.8 + _rng.randf(), _period_end - 0.01)
		_touches.append(shooter)
		_chance = 1.0
		_shoot(us, them, true)
	elif roll_after < second + FREEZE * StyleEffects.freeze(them) * HockeySense.freeze(them):
		_note("freeze", 1 - _with, {"player": them.goalie.id})
		_faceoff(_with, ATTACK)
	else:
		_puck_loose(0.36)


## A lead with an empty net at the other end.
func _try_empty_net(us: Bench, them: Bench, carrier: Skater, eagerness: float) -> bool:
	if _rng.randf() >= eagerness:
		return false
	_touches.erase(carrier)
	us.totals["attempts"] += 1
	result.add(carrier.player, "att", 1)
	var scores := _rng.randf() < (0.36 if _zone == OWN else 0.52)
	var play := {"player": carrier.player.id, "kind": "empty_net", "rebound": false, "result": "goal" if scores else "miss", "xg": 0.45}
	if _recording:
		play["x"] = _look.randf_range(-20.0, -9.0) if _zone == OWN else _look.randf_range(-6.0, 6.0)
		play["y"] = _look.randf_range(-7.0, 7.0)
	us.totals["xg"] += 0.45
	result.add(carrier.player, "xg", 0.45)
	_note("shot", _with, play)
	if scores:
		_score(us, them, carrier)
	elif _zone == OWN and us.ice.size() >= them.ice.size() - 1 and _rng.randf() < 0.5:
		_note("icing", _with, {"player": carrier.player.id})
		_faceoff(1 - _with, ATTACK, _with)
	else:
		_turn_over(OWN)
	return true


func _score(us: Bench, them: Bench, scorer: Skater) -> void:
	var strength := "EV"
	var extra := (us.ice.size() - (1 if us.goalie_out else 0)) - (them.ice.size() - (1 if them.goalie_out else 0))
	if extra > 0:
		strength = "PP"
	elif extra < 0:
		strength = "SH"
	var helpers: Array[Player] = []
	# The last two who touched it, though a goalie's rebound or a scramble can wipe one out.
	for i in range(_touches.size() - 1, -1, -1):
		if helpers.size() == 2 or _rng.randf() < (0.03 if helpers.is_empty() else 0.06):
			break
		if not _touches[i].player in helpers and _touches[i] != scorer:
			helpers.append(_touches[i].player)
	if them.goalie_out:
		result.shots[_with] += 1
		result.add(scorer.player, "s", 1)
	else:
		result.add_shot(_with, scorer.player, them.goalie, true)
	them.beaten_at = _now
	result.add_goal(_with, _period, _now - _period_start, scorer.player, helpers, strength, them.goalie_out)
	if strength == "PP":
		us.totals["ppg"] += 1
		for player: Player in [scorer.player] + helpers:
			result.add(player, "ppp", 1)
		result.add(scorer.player, "ppg", 1)
	else:
		if strength == "SH":
			result.add(scorer.player, "shg", 1)
		for skater in us.ice:
			skater.plus_minus += 1
		for skater in them.ice:
			skater.plus_minus -= 1
	var ids: Array[int] = []
	for player in helpers:
		ids.append(player.id)
	_note("goal", _with, {"player": scorer.player.id, "assists": ids, "strength": strength, "empty_net": them.goalie_out})
	if strength == "PP":
		_end_minor(them)
	if _overtime:
		_over = true
		return
	_think_about_goalies()
	_faceoff(-1, NEUTRAL)


# --- The puck ---

## Drops the puck. `attacking` is the side whose attacking zone it's in, or -1 for the middle.
## `kept` is a side that isn't allowed to change after an icing.
func _faceoff(attacking: int, zone: int, kept := -1) -> void:
	_now = minf(_now, _period_end)
	_update_strength()
	_drop_near = attacking
	# The home team changes last.
	for i: int in [1, 0]:
		if i != kept:
			_change_at_whistle(_sides[i], i)
	var centers: Array[Skater] = [_best_at_faceoffs(_sides[0]), _best_at_faceoffs(_sides[1])]
	var better := SimMath.edge(centers[0].faceoffs, centers[1].faceoffs, FACEOFF_EDGE) * 1.02
	var winner := 0 if _rng.randf() < better / (better + 1.0) else 1
	result.add(centers[winner].player, "fow", 1)
	result.add(centers[1 - winner].player, "fol", 1)
	_sides[winner].totals["faceoffs"] += 1
	_with = winner
	if attacking == -1:
		_zone = zone
	else:
		_zone = ATTACK if winner == attacking else OWN
	_chance = 1.0
	_touches.clear()
	_touches.append(centers[winner])
	if _recording:
		_note("faceoff", winner, {"player": centers[winner].player.id, "other": centers[1 - winner].player.id, "attacking": attacking})


func _best_at_faceoffs(side: Bench) -> Skater:
	var best := side.ice[0]
	for skater in side.ice:
		if skater.faceoffs > best.faceoffs:
			best = skater
	return best


## The other team takes over, seeing the ice from its own end.
func _turn_over(zone_for_them: int) -> void:
	_with = 1 - _with
	_zone = zone_for_them
	_chance = 1.0
	_touches.clear()


## After a block or a wide shot, someone gets there first.
func _puck_loose(kept: float) -> void:
	if _rng.randf() < kept * _edge(_sides[_with].press, _sides[1 - _with].move) * HockeySense.loose_puck(_sides[_with], _sides[1 - _with]):
		_chance = 1.0
	else:
		_turn_over(OWN)


func _lose_puck(us: Bench, them: Bench, carrier: Skater) -> void:
	var roll := _rng.randf()
	var given := 0.105 * exp(StyleEffects.GIVEAWAYS * carrier.habits[StyleEffects.RISK]) * HockeySense.giveaways(carrier)
	if roll < given:
		result.add(carrier.player, "give", 1)
		if _recording:
			_note("giveaway", _with, {"player": carrier.player.id})
	elif roll < given + 0.085 * HockeySense.takeaways(them):
		var thief := _pick(them.ice, STEAL)
		result.add(thief.player, "take", 1)
		if _recording:
			_note("takeaway", 1 - _with, {"player": thief.player.id, "other": carrier.player.id})
	else:
		if _recording:
			_note("loose", _with, {"player": carrier.player.id})
	_maybe_hit(them, us, carrier)


func _maybe_hit(hitters: Bench, others: Bench, target: Skater = null) -> void:
	if _rng.randf() >= HIT_CHANCE * _rough * SimMath.edge(hitters.press, 70.0, 0.01) * StyleEffects.hits(hitters):
		return
	var hitter := _pick(hitters.ice, CHECK)
	var hit := target if target else _pick(others.ice, HIT_BY)
	result.add(hitter.player, "hit", 1)
	hitters.totals["hits"] += 1
	if _recording:
		_note("hit", _sides.find(hitters), {"player": hitter.player.id, "other": hit.player.id})
	if _rng.randf() < INJURY_PER_HIT * _injury_scale:
		_hurt(others, hit)


func _touch(us: Bench) -> Skater:
	var skater := _pick(us.ice, CARRY)
	if _touches.is_empty() or _touches[-1] != skater:
		_touches.append(skater)
	return skater


func _pick(skaters: Array[Skater], reason: int) -> Skater:
	var total := 0.0
	for skater in skaters:
		total += skater.weights[reason]
	var roll := _rng.randf() * total
	for skater in skaters:
		roll -= skater.weights[reason]
		if roll < 0.0:
			return skater
	return skaters[-1]


## How much better `ours` is than `theirs`, as a multiplier, with a little help from the home crowd.
func _edge(ours: float, theirs: float, strength := SKILL_EDGE) -> float:
	return exp((ours - theirs) * strength + (HOME_EDGE if _with == 0 else -HOME_EDGE))


## How far into regulation we are, from 0 to 1.
func _progress() -> float:
	return clampf(_now / maxf(float(_rules["periods"]) * float(_rules["period_minutes"]) * 60.0, 1.0), 0.0, 1.0)


# --- Penalties and injuries ---

func _foul() -> void:
	# The team without the puck commits most of them, more so when it's under pressure.
	var guilty := 1 - _with if _rng.randf() < StyleEffects.blame(0.80 if _zone == ATTACK else 0.62, _sides[1 - _with], _sides[_with]) else _with
	if _rng.randf() * Tactics.MOST_FOULS > _sides[guilty].book.fouls * HockeySense.fouls(_sides[guilty]):
		return
	var side := _sides[guilty]
	var other := _sides[1 - guilty]
	var skater := _pick(side.ice, FOUL)
	if _rng.randf() < FIGHT_SHARE * _fight_scale * StyleEffects.fights(side, other) and not _overtime:
		skater = _pick(side.ice, FIGHT)
		var rival := _pick(other.ice, FIGHT)
		for entry: Array in [[side, skater], [other, rival]]:
			_send_off(entry[0], entry[1], 5)
		_note("fight", guilty, {"player": skater.player.id, "other": rival.player.id})
	elif _rng.randf() < 0.09:
		# Both get two minutes, and the teams stay even.
		var rival := _pick(other.ice, FOUL)
		for entry: Array in [[side, skater], [other, rival]]:
			_send_off(entry[0], entry[1], 2)
		_note("penalty", guilty, {"player": skater.player.id, "other": rival.player.id, "minutes": 2, "foul": "roughing"})
	else:
		var minutes := 4 if _rng.randf() < 0.03 else 2
		_send_off(side, skater, minutes)
		for i in minutes / 2:
			var start: float = side.box[-1]["until"] if i > 0 else _now
			side.box.append({"skater": skater, "until": start + 120.0})
		side.box.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["until"] < b["until"])
		if side.box.size() > other.box.size():
			other.totals["pp"] += minutes / 2
		var foul := "high-sticking" if minutes == 4 else FOULS[_rng.randi() % FOULS.size()]
		_note("penalty", guilty, {"player": skater.player.id, "minutes": minutes, "foul": foul})
	_faceoff(1 - guilty, ATTACK)


func _send_off(side: Bench, skater: Skater, minutes: int) -> void:
	skater.box_until = _now + minutes * 60.0
	# He has to leave the ice even if the teams stay even.
	side.mode = ""
	side.totals["pim"] += minutes
	_count_again = true
	result.add(skater.player, "pim", minutes)


## A power play goal lets the first minor out early.
func _end_minor(side: Bench) -> void:
	if side.box.is_empty():
		return
	var entry: Dictionary = side.box.pop_front()
	_count_again = true
	var saved: float = entry["until"] - _now
	var skater: Skater = entry["skater"]
	var more := side.box.filter(func(other: Dictionary) -> bool: return other["skater"] == skater)
	for other: Dictionary in more:
		other["until"] -= saved
	skater.box_until = more[-1]["until"] if not more.is_empty() else _now


func _hurt(side: Bench, skater: Skater) -> void:
	skater.hurt = true
	result.injuries.append(Injuries.roll(skater.player, _rng))
	_note("injury", _sides.find(side), {"player": skater.player.id})
	side.mode = ""
	_set_units(side)


func _hurt_goalie(side: Bench) -> void:
	for player in side.team.depth("G"):
		if player != side.goalie and player.is_healthy():
			result.injuries.append(Injuries.roll(side.goalie, _rng))
			_note("injury", _sides.find(side), {"player": side.goalie.id})
			result.add(side.goalie, "toi", _now - side.goalie_since)
			_set_goalie(side, player)
			return


# --- Who is on the ice ---

## Lets players out of the box. Returns true if the number of skaters changed.
func _update_strength() -> bool:
	var changed := false
	for side in _sides:
		while not side.box.is_empty() and float(side.box[0]["until"]) <= _now:
			side.box.pop_front()
			changed = true
	if not changed and not _count_again:
		return false
	_count_again = false
	for i in 2:
		if _mode_for(i) != _sides[i].mode:
			_set_units(_sides[i])
			changed = true
	if changed:
		Tactics.meet(_sides)
	return changed


func _short(side: Bench) -> int:
	var short := 0
	var seen: Array = []
	for entry in side.box:
		if not entry["skater"] in seen:
			seen.append(entry["skater"])
			short += 1
	return mini(short, 2)


## How many skaters a side has, and why: "even", "power", "kill" or "pulled".
func _mode_for(i: int) -> String:
	# Most of the time.
	if _skaters == 5 and _sides[0].box.is_empty() and _sides[1].box.is_empty() and not _sides[i].goalie_out:
		return "5 even"
	var ours := _short(_sides[i])
	var theirs := _short(_sides[1 - i])
	var count := _skaters - ours
	if _skaters < 5:
		# With few skaters the other team gets an extra one instead.
		count = mini(_skaters + maxi(theirs - ours, 0), 5)
	var kind := "even"
	if theirs > ours:
		kind = "power"
	elif ours > theirs:
		kind = "kill"
	if _sides[i].goalie_out:
		return "%d pulled" % (count + 1)
	return "%d %s" % [count, kind]


func _set_units(side: Bench) -> void:
	var index := _sides.find(side)
	var mode := _mode_for(index)
	var started := side.mode != mode
	side.mode = mode
	var count := mode.to_int()
	var wanted: Array = []
	if mode.ends_with("power") and _skaters == 5:
		side.special = 0 if started else side.special
		wanted = side.power[side.special].slice(0, 5)
	elif mode.ends_with("pulled"):
		wanted = (side.power[0] as Array).duplicate()
		wanted.append_array((side.power[1] as Array).slice(0, 2))
	elif count >= 5:
		wanted = side.lines[side.line] + side.pairs[side.pair]
	elif count == 3 and _skaters < 5:
		wanted = side.threes[side.special % 3]
	elif mode.ends_with("power"):
		wanted = side.power[side.special % 2].slice(0, 3) + side.power[side.special % 2].slice(-1)
	else:
		wanted = side.kill[side.special % 2].duplicate()
		if count == 3:
			wanted.remove_at(1)
	_put_on(side, _fill(side, wanted, count))


## The wanted skaters who can play, with others in place of those who can't.
func _fill(side: Bench, wanted: Array, count: int) -> Array[Skater]:
	var chosen: Array[Skater] = []
	var missing: Array[Skater] = []
	for skater: Skater in wanted:
		if chosen.size() + missing.size() >= count:
			break
		if skater.available(_now):
			if not skater in chosen:
				chosen.append(skater)
		else:
			missing.append(skater)
	while chosen.size() < count:
		var from: Array[Skater] = side.forwards
		if not missing.is_empty() and missing.pop_back().is_defender:
			from = side.defenders
		var best: Skater = null
		for pool: Array[Skater] in [from, side.forwards, side.defenders]:
			for skater in pool:
				if skater.available(_now) and not skater in chosen and (best == null or skater.energy > best.energy + 0.05):
					best = skater
			if best:
				break
		if best == null:
			break
		chosen.append(best)
	return chosen


func _put_on(side: Bench, next: Array[Skater]) -> void:
	var fewer := false
	var tire: float = side.book.tire
	if side.mode.ends_with("even"):
		tire *= side.line_units[side.line].tire
	for skater in side.ice:
		if skater in next:
			continue
		fewer = true
		var shift := _now - skater.on_since
		if skater.on_for != "":
			result.add(skater.player, skater.on_for, shift)
		skater.is_on = false
		skater.time += shift
		skater.energy = maxf(skater.energy - shift / 210.0 * tire * (1.0 + StyleEffects.TIRING * skater.habits[StyleEffects.CHASE]), 0.0)
		skater.off_since = _now
	var on_for := "pptoi" if side.mode.ends_with("power") else ("shtoi" if side.mode.ends_with("kill") else "")
	var forwards_changed := false
	var defenders_changed := false
	for skater in next:
		if skater.is_on:
			continue
		if skater.is_defender:
			defenders_changed = true
		else:
			forwards_changed = true
		skater.is_on = true
		skater.on_since = _now
		skater.on_for = on_for
		skater.energy = minf(skater.energy + (_now - skater.off_since) / 330.0, 1.0)
	if forwards_changed:
		side.forwards_since = _now
		side.forward_shift = 36.0 + 16.0 * _rng.randf()
	if defenders_changed:
		side.defenders_since = _now
	if forwards_changed or defenders_changed:
		side.defender_shift = 40.0 + 18.0 * _rng.randf()
	side.ice = next
	if next.is_empty():
		return
	side.move = 0.0
	side.create = 0.0
	side.guard = 0.0
	side.press = 0.0
	var habits := Vector4.ZERO
	var grit := Vector3.ZERO
	var sense := Vector4.ZERO
	for skater in next:
		var heavy := (1.0 - skater.energy) * 14.0 + side.tired
		side.move += skater.move - heavy
		side.create += skater.create - heavy
		side.guard += skater.guard - heavy
		side.press += skater.press - heavy
		habits += skater.habits
		grit += skater.grit
		sense += skater.sense
	var count := float(next.size())
	side.move /= count
	side.create /= count
	side.guard /= count
	side.press /= count
	side.habits = habits / count
	side.grit = grit / count
	HockeySense.think_together(side, sense / count)
	if side.mode.ends_with("even"):
		Lines.add_bonus(side)
	if _recording and (fewer or forwards_changed or defenders_changed):
		var ids: Array[int] = []
		for skater in next:
			ids.append(skater.player.id)
		_note("change", _sides.find(side), {"players": ids, "goalie": 0 if side.goalie_out else side.goalie.id})


func _legs(skater: Skater, skill: float) -> float:
	return skill - (1.0 - skater.energy) * 10.0 - clampf((_now - skater.on_since - 40.0) / 10.0, 0.0, 5.0)


func _change_on_the_fly() -> void:
	for i in 2:
		var side := _sides[i]
		# Nobody goes off while his own net is under attack.
		if (_with == i and _zone == OWN) or (_with != i and _zone == ATTACK and _now - side.forwards_since < 95.0):
			continue
		_change(side, i, _now - side.forwards_since > side.forward_shift, _now - side.defenders_since > side.defender_shift, false)


func _change_at_whistle(side: Bench, i: int) -> void:
	if side.ice.is_empty():
		_change(side, i, true, true, true)
	else:
		_change(side, i, _now - side.forwards_since > 22.0, _now - side.defenders_since > 26.0, true)


func _change(side: Bench, i: int, new_forwards: bool, new_defenders: bool, stopped: bool) -> void:
	if side.mode == "":
		side.mode = _mode_for(i)
	elif not new_forwards and not new_defenders:
		return
	if side.mode.ends_with("even") and _skaters == 5:
		if new_forwards or side.ice.is_empty():
			side.line_time[side.line] += _now - side.forwards_since if not side.ice.is_empty() else 0.0
			var pulls := Lines.pulls(side, _sides[1 - i], _drop_near == 1 - i, _drop_near == i, i == 0) if stopped else NO_PULLS
			side.line = _next_unit(side.line_time, side.line_share, side.line if not side.ice.is_empty() else -1, pulls)
		if new_defenders or side.ice.is_empty():
			side.pair_time[side.pair] += _now - side.defenders_since if not side.ice.is_empty() else 0.0
			side.pair = _next_unit(side.pair_time, side.pair_share, side.pair if not side.ice.is_empty() else -1)
	elif side.mode.ends_with("pulled"):
		return
	elif new_forwards:
		side.special = (side.special + 1) % (3 if _skaters < 5 else 2)
	_set_units(side)


## Whoever is furthest behind his share of the ice time goes next, unless the coach would rather have another. See Lines.pulls().
static func _next_unit(times: Array[float], shares: Array, current: int, pulls := NO_PULLS) -> int:
	var best := 0
	var lowest := INF
	for i in times.size():
		if i == current:
			continue
		var score := (times[i] + 20.0) / float(shares[i]) * pulls[i]
		if score < lowest:
			lowest = score
			best = i
	return best


## Swaps the goalie for a sixth skater when time is running out, and back again.
func _think_about_goalies() -> void:
	if _period < _regulation or _overtime:
		return
	var left := _period_end - _now
	for i in 2:
		var side := _sides[i]
		var behind := result.goals[1 - i] - result.goals[i]
		if behind <= 0 and not side.goalie_out:
			continue
		var start := 0.0
		if behind == 1:
			start = 105.0
		elif behind == 2:
			start = 165.0
		elif behind == 3:
			start = 120.0
		if start > 0.0:
			start += {"normal": 0.0, "early": 60.0, "late": -55.0}[side.choices["pull_goalie"]]
		var out := left < start and (side.goalie_out or (_with == i and _zone != OWN))
		if out == side.goalie_out:
			continue
		side.goalie_out = out
		_count_again = true
		if out:
			result.add(side.goalie, "toi", _now - side.goalie_since)
		else:
			side.goalie_since = _now
		_note("goalie_pulled" if out else "goalie_back", i, {"player": side.goalie.id})
		_set_units(side)


## Coaches change their plans late in the game.
func _think_about_tactics() -> void:
	if _period != int(_rules["periods"]) or _overtime or not Tactics.react(_sides, result.goals, _period_end - _now):
		return
	Tactics.meet(_sides)
	for i in 2:
		_note("tactics", i, {"choices": _sides[i].book.now})


# --- Finishing ---

func _finish() -> void:
	for i in 2:
		var side := _sides[i]
		if not side.goalie_out:
			result.add(side.goalie, "toi", _now - side.goalie_since)
		for skater in side.forwards + side.defenders:
			if skater.time <= 0.0:
				continue
			result.add(skater.player, "toi", skater.time)
			result.add(skater.player, "pm", skater.plus_minus)
			result.add(skater.player, "cf", skater.attempts_for)
			result.add(skater.player, "ca", skater.attempts_against)
		if result.goals[1 - i] == 0:
			result.add(side.goalie, "so", 1)
		side.totals["xg"] = snappedf(side.totals["xg"], 1.0 / 1024.0)
		result.together.append(Lines.time_together(side))
		result.team_stats.append(side.totals)
	result.finish([_sides[0].goalie, _sides[1].goalie])
	# Whole seconds and exact fractions add up the same after saving and loading.
	for id: int in result.box:
		var line: Dictionary = result.box[id]
		for key: String in ["xg", "xga"]:
			if line.has(key):
				line[key] = snappedf(line[key], 1.0 / 1024.0)
		for key: String in ["toi", "pptoi", "shtoi"]:
			if line.has(key):
				line[key] = roundf(line[key])
	_note("final", result.winner())


func _note(what: String, side := -1, details := {}) -> void:
	if not _recording:
		return
	var play := {"play": what, "period": _period, "time": minf(_now, _period_end) - _period_start, "side": side, "with": _with, "zone": _zone}
	play.merge(details)
	result.plays.append(play)