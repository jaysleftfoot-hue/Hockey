class_name Lines
extends RefCounted
## Who plays with whom. Chemistry says how well linemates and defense partners fit together, and gives its reasons in
## plain words. A line can have a job, which decides whom it meets, where its shifts start and how it plays. The
## special teams units are chosen here too.
##
## Everything a GM sets is kept in Team.lines: "jobs" (one per line), "power" (two units of five) and "kill" (two units
## of four). Anything missing is picked automatically.

## What a line can be asked to do.
const JOBS := {
	"balanced": "Plays both ways, against anyone.",
	"scoring": "Starts in their end and stays away from their checkers. More chances, less care at the back.",
	"checking": "Starts in our end, against their best line. Hard to score on, but scores less.",
	"energy": "Chases, hits and wears them down. Wins pucks, but tires and takes more penalties.",
}
## Rating points for each man on the line: { move, create, guard, press }, how fast it tires and how often it's penalized.
const JOB_EFFECTS := {
	"balanced": [0.0, 0.0, 0.0, 0.0, 1.0],
	"scoring": [0.4, 2.0, -2.4, -0.4, 1.0],
	"checking": [-0.2, -2.0, 2.4, 0.4, 1.0],
	"energy": [-0.4, -1.4, 0.0, 3.2, 1.12],
}
## Rating points for each man on a line or pair with perfect chemistry: move, create, guard, press.
const LINE_CHEMISTRY: Array[float] = [4.0, 5.0, 3.0, 2.0]
const PAIR_CHEMISTRY: Array[float] = [4.0, 2.0, 5.0, 2.0]

## Minutes together after which two players are about two thirds of the way to knowing each other as well as they can.
const LEARNING := 400.0
const NEVER := -0.14
const ALWAYS := 0.34
## What is left of it after a summer.
const SUMMER := 0.5
## Linemates are only swapped automatically when they are about as good as each other.
const CLOSE_IN_ABILITY := 3
const POWER_SIZE := 5
const KILL_SIZE := 4

## Below these numbers chemistry is called "Bad", "Poor", "Fair", "Good" and otherwise "Great".
const WORDS := {"Bad": 0.24, "Poor": 0.41, "Fair": 0.57, "Good": 0.74}


## What matters about a player for the people next to him, from 0 to 1 each.
class Kind:
	var player: Player
	var sets := 0.0
	var shoots := 0.0
	var net := 0.0
	var wins_pucks := 0.0
	var gambles := 0.0
	## For defensemen: joins the attack, or stays home.
	var goes := 0.0
	var stays := 0.0
	var speed := 0.0

	func _init(p_player: Player) -> void:
		player = p_player
		var ratings := player.ratings
		var leans := player.tendencies
		var shooting := float(ratings.get("shooting", 60))
		var passing := float(ratings.get("passing", 60))
		var shot_first := (float(leans.get("shoot", 50)) - 50.0) / 45.0 + (shooting - passing) / 26.0
		speed = float(ratings.get("skating", 60))
		gambles = clampf((float(leans.get("risk", 50)) - 50.0) / 35.0, 0.0, 1.0)
		if player.position == "D":
			var forward := (float(leans.get("join", 50)) - 50.0) / 38.0 + (passing - float(ratings.get("defense", 60)) + 5.0) / 32.0
			goes = clampf(forward, 0.0, 1.0)
			stays = clampf(-forward, 0.0, 1.0)
			return
		shoots = clampf(shot_first, 0.0, 1.0)
		sets = clampf(-shot_first, 0.0, 1.0)
		net = clampf((float(leans.get("net", 50)) - 50.0) / 35.0, 0.0, 1.0)
		wins_pucks = clampf((float(leans.get("forecheck", 50)) + float(leans.get("physical", 50)) - 100.0) / 80.0 \
			+ (float(ratings.get("checking", 60)) + 4.0 - (shooting + passing) / 2.0) / 40.0, 0.0, 1.0)


## How a line or pair will do in a game: rating points for each of its men, in the order of LINE_CHEMISTRY.
class Unit:
	var bonus := PackedFloat32Array([0, 0, 0, 0])
	var tire := 1.0
	var job := "balanced"
	var skaters: Array = []

	## Only works when they are all out there together.
	func is_together() -> bool:
		for skater: GameSim.Skater in skaters:
			if not skater.is_on:
				return false
		return not skaters.is_empty()


# --- Chemistry ---

## { value (from 0 to 1, with 0.5 for the usual), word, reasons }. Each reason is { text, value }, the most important first.
## `together` holds minutes, see Team.together.
static func chemistry(players: Array, together: Dictionary) -> Dictionary:
	var reasons: Array[Dictionary] = []
	var value := _chemistry(kinds_of(players), together, reasons)
	reasons.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absf(a["value"]) > absf(b["value"]))
	var shown := clampf(0.5 + value * 0.5, 0.0, 1.0)
	var word := "Great"
	for limit: String in WORDS:
		if shown < WORDS[limit]:
			word = limit
			break
	return {"value": shown, "word": word, "reasons": reasons}


static func kinds_of(players: Array) -> Array[Kind]:
	var kinds: Array[Kind] = []
	for player: Player in players:
		if player:
			kinds.append(Kind.new(player))
	return kinds


## From -1 to 1, with 0 for the usual. Fills in the reasons when there is a list for them.
static func _chemistry(kinds: Array[Kind], together: Dictionary, reasons: Variant = null) -> float:
	if kinds.size() < 2:
		return 0.0
	var total := _fit_pair(kinds, reasons) if kinds[0].player.position == "D" and kinds.size() == 2 else _fit_line(kinds, reasons)
	# Different shots open up more passes.
	var is_mixed := false
	for kind in kinds:
		is_mixed = is_mixed or kind.player.shoots != kinds[0].player.shoots
	total += 0.05 if is_mixed else -0.08
	if reasons != null:
		_give(reasons, 0.05 if is_mixed else -0.08, "A left and a right shot" if is_mixed else ("They all shoot %s" % ("left" if kinds[0].player.shoots == "L" else "right")))
	return clampf(total + _familiarity(kinds, together, reasons), -1.0, 1.0)


static func _fit_line(kinds: Array[Kind], reasons: Variant) -> float:
	var passer := kinds[0]
	var target := kinds[1]
	var best := -1.0
	# The second best at each thing says whether they get in each other's way.
	var greedy := 0.0
	var shy := 0.0
	var crowd := 0.0
	var reckless := 0.0
	var screen := 0.0
	var digging := 0.0
	var slowest := kinds[0]
	var fastest := kinds[0]
	for i in kinds.size():
		var one := kinds[i]
		screen = maxf(screen, one.net)
		digging = maxf(digging, one.wins_pucks)
		if one.speed < slowest.speed:
			slowest = one
		if one.speed > fastest.speed:
			fastest = one
		for j in range(i + 1, kinds.size()):
			var other := kinds[j]
			greedy = maxf(greedy, minf(one.shoots, other.shoots))
			shy = maxf(shy, minf(one.sets, other.sets))
			crowd = maxf(crowd, minf(one.net, other.net))
			reckless = maxf(reckless, minf(one.gambles, other.gambles))
			if minf(one.sets, other.shoots) > best:
				best = minf(one.sets, other.shoots)
				passer = one
				target = other
			if minf(other.sets, one.shoots) > best:
				best = minf(other.sets, one.shoots)
				passer = other
				target = one
	var setup := best * 0.75
	greedy = -0.55 * maxf(greedy - 0.2, 0.0)
	shy *= -0.32
	crowd *= -0.36
	reckless *= -0.26
	screen *= 0.26
	digging *= 0.22
	var gap := -clampf((fastest.speed - slowest.speed - 12.0) / 60.0, 0.0, 0.25)
	if reasons != null:
		var shooters := _top_two(kinds, func(kind: Kind) -> float: return kind.shoots)
		var passers := _top_two(kinds, func(kind: Kind) -> float: return kind.sets)
		var nets := _top_two(kinds, func(kind: Kind) -> float: return kind.net)
		var workers := _top_two(kinds, func(kind: Kind) -> float: return kind.wins_pucks)
		var gamblers := _top_two(kinds, func(kind: Kind) -> float: return kind.gambles)
		_give(reasons, setup, "%s sets up %s" % [_name(passer), _name(target)])
		_give(reasons, greedy, "%s and %s both want the puck" % [_name(shooters[0]), _name(shooters[1])])
		_give(reasons, shy, "%s and %s would both rather pass" % [_name(passers[0]), _name(passers[1])])
		_give(reasons, screen, "%s stands in front of the net" % _name(nets[0]))
		_give(reasons, crowd, "%s and %s want the same place in front" % [_name(nets[0]), _name(nets[1])])
		_give(reasons, digging, "%s wins pucks for the others" % _name(workers[0]))
		_give(reasons, reckless, "%s and %s both gamble with the puck" % [_name(gamblers[0]), _name(gamblers[1])])
		_give(reasons, gap, "%s can't keep up with %s" % [_name(slowest), _name(fastest)])
	return setup + greedy + shy + screen + crowd + digging + reckless + gap - 0.09

static func _fit_pair(kinds: Array[Kind], reasons: Variant) -> float:
	var goer := kinds[0] if kinds[0].goes - kinds[0].stays >= kinds[1].goes - kinds[1].stays else kinds[1]
	var stayer := kinds[1] if goer == kinds[0] else kinds[0]
	var match_up := 0.85 * minf(goer.goes, stayer.stays) + 0.12 * absf(goer.goes - stayer.goes)
	var open := -0.65 * minf(goer.goes, stayer.goes)
	var stuck := -0.42 * minf(goer.stays, stayer.stays)
	var reckless := -0.28 * minf(goer.gambles, stayer.gambles)
	if reasons != null:
		_give(reasons, match_up, "%s joins the attack while %s stays back" % [_name(goer), _name(stayer)])
		_give(reasons, open, "Both go forward and nobody stays back")
		_give(reasons, stuck, "Neither of them moves the puck")
		_give(reasons, reckless, "Both gamble with the puck")
	return match_up + open + stuck + reckless + 0.02


## How well they know each other by now.
static func _familiarity(kinds: Array[Kind], together: Dictionary, reasons: Variant) -> float:
	var known := 0.0
	var least := INF
	var pairs := 0
	for i in kinds.size():
		for j in range(i + 1, kinds.size()):
			var minutes := float(together.get(_key(kinds[i].player.id, kinds[j].player.id), 0.0)) if not together.is_empty() else 0.0
			known += 1.0 - exp(-minutes / LEARNING)
			least = minf(least, minutes)
			pairs += 1
	var value := lerpf(NEVER, ALWAYS, known / pairs)
	if reasons != null:
		var text := "Know each other well"
		if least < 5.0:
			text = "Never played together" if known / pairs < 0.05 else "One of them is new"
		elif least < 60.0:
			text = "Have hardly played together"
		elif least < 400.0:
			text = "Getting to know each other"
		_give(reasons, value if absf(value) > 0.05 else 0.05 * (1.0 if value >= 0.0 else -1.0), text)
	return value


## Small effects aren't worth a mention.
static func _give(reasons: Array, value: float, text: String) -> void:
	if absf(value) >= 0.05:
		reasons.append({"text": text, "value": value})


static func _name(kind: Kind) -> String:
	return kind.player.last_name


static func _top_two(kinds: Array[Kind], how: Callable) -> Array[Kind]:
	var first: Kind = null
	var second: Kind = null
	var most := -1.0
	var next := -1.0
	for kind in kinds:
		var value: float = how.call(kind)
		if value > most:
			second = first
			next = most
			first = kind
			most = value
		elif value > next:
			second = kind
			next = value
	return [first, second]


# --- Time together ---

static func _key(one: int, other: int) -> String:
	return "%d/%d" % [mini(one, other), maxi(one, other)]


## Minutes at even strength for every two players who shared a line or a pair in a game.
static func time_together(side: GameSim.Bench) -> Dictionary:
	var found := {}
	for kind: Array in [[side.lines, side.line_time], [side.pairs, side.pair_time]]:
		for i: int in (kind[0] as Array).size():
			var minutes := snappedf(float(kind[1][i]) / 60.0, 1.0 / 16.0)
			var unit: Array = kind[0][i]
			for j in unit.size():
				for k in range(j + 1, unit.size()):
					found[_key(unit[j].player.id, unit[k].player.id)] = minutes
	return found


## Adds a game's time together to what a team already had.
static func remember(team: Team, minutes: Dictionary) -> void:
	for key: String in minutes:
		if minutes[key] > 0.0:
			team.together[key] = float(team.together.get(key, 0.0)) + float(minutes[key])


## After a summer players have to find each other again, and those who left are forgotten.
static func start_year(team: Team) -> void:
	var here := {}
	for player in team.everyone():
		here[str(player.id)] = true
	var kept := {}
	for key: String in team.together:
		var minutes := snappedf(float(team.together[key]) * SUMMER, 1.0 / 16.0)
		if minutes >= 5.0 and here.has(key.get_slice("/", 0)) and here.has(key.get_slice("/", 1)):
			kept[key] = minutes
	team.together = kept


# --- Picking lines ---

## Swaps players of about the same ability between lines when they fit better there. Only for lines nobody set by hand.
static func arrange(units: Array, together: Dictionary) -> void:
	var kinds: Array = []
	var values: Array[float] = []
	for unit: Array in units:
		if null in unit:
			return
		kinds.append(kinds_of(unit))
		values.append(_chemistry(kinds[-1], together))
	for i in units.size() - 1:
		for slot in (units[i] as Array).size():
			var one: Player = units[i][slot]
			var two: Player = units[i + 1][slot]
			var worse := one.overall() - two.overall()
			if absi(worse) > CLOSE_IN_ABILITY or one.position != two.position or (one.position == "D" and one.shoots != two.shoots):
				continue
			_swap(units, kinds, i, slot)
			var first := _chemistry(kinds[i], together)
			var second := _chemistry(kinds[i + 1], together)
			if first + second > values[i] + values[i + 1] + 0.06 + 0.05 * worse:
				values[i] = first
				values[i + 1] = second
			else:
				_swap(units, kinds, i, slot)


static func _swap(units: Array, kinds: Array, i: int, slot: int) -> void:
	for group: Array in [units, kinds]:
		var kept: Variant = group[i][slot]
		group[i][slot] = group[i + 1][slot]
		group[i + 1][slot] = kept


## The job of every line: the GM's choice, or else what suits the players.
static func jobs(team: Team, forwards: Array) -> Array[String]:
	var saved: Array = team.lines.get("jobs", []) if team.lines.get("jobs", []) is Array else []
	var suited := _suited_jobs(forwards)
	var chosen: Array[String] = []
	for i in forwards.size():
		var job := str(saved[i]) if i < saved.size() else ""
		chosen.append(job if JOBS.has(job) else suited[i])
	return chosen


static func _suited_jobs(forwards: Array) -> Array[String]:
	var suited: Array[String] = []
	var checker := -1
	var most := 1.0
	for i in forwards.size():
		suited.append("scoring" if i == 0 else "balanced")
		var lean := _lean(forwards[i])
		if i > 0 and lean.x > most:
			checker = i
			most = lean.x
	if checker > 0:
		suited[checker] = "checking"
	var last := forwards.size() - 1
	if last > 1 and checker != last and _lean(forwards[last]).y > 0.0:
		suited[last] = "energy"
	return suited


## How much a line leans towards defending (x) and towards hard work (y), compared with its skill with the puck.
static func _lean(unit: Array) -> Vector2:
	var total := Vector2.ZERO
	for player: Player in unit:
		if player:
			var skill := (player.rating("shooting") + player.rating("passing") + player.rating("puck_handling")) / 3.0
			total += Vector2(player.rating("defense") + 5.0 - skill, (player.rating("checking") + 4.0 + player.rating("skating")) / 2.0 - skill + 8.0 * player.tendency("forecheck"))
	return total / 3.0


## Whether a job suits a line, from -1 to 1.
static func suits(unit: Array, job: String) -> float:
	var lean := _lean(unit)
	match job:
		"scoring":
			return clampf(-lean.x / 9.0, -1.0, 1.0)
		"checking":
			return clampf(lean.x / 9.0, -1.0, 1.0)
		"energy":
			return clampf(lean.y / 9.0, -1.0, 1.0)
	return 0.0


# --- Special teams ---

## { power: 2 x 5 players, kill: 2 x 4 players, threes: 3 x 3 players for overtime }. The GM's own units, with gaps and
## players who aren't in the lineup replaced by the best one left. The last one on a power play unit runs it from the blue line.
static func special_units(team: Team, lineup: Dictionary) -> Dictionary:
	var forwards: Array[Player] = []
	var defenders: Array[Player] = []
	for unit: Array in lineup["forwards"]:
		for player: Player in unit:
			if player:
				forwards.append(player)
	var pairs: Array = []
	for unit: Array in lineup["defense"]:
		var pair := unit.filter(func(player: Player) -> bool: return player != null)
		pairs.append(pair)
		defenders.append_array(pair)
	var scorers := _ranked(forwards, _power_play_value)
	var quarterbacks := _ranked(defenders, _quarterback_value)
	var killers := _ranked(forwards, _killer_value)
	var power: Array = []
	var kill: Array = []
	var threes: Array = []
	for i in 2:
		power.append(scorers.slice(i * 4, i * 4 + 4) + quarterbacks.slice(i, i + 1))
		kill.append(killers.slice(i * 2, i * 2 + 2) + (pairs[i] if i < pairs.size() else []))
	for i in 3:
		threes.append(scorers.slice(i * 2, i * 2 + 2) + quarterbacks.slice(i, i + 1))
	return {
		"power": _with_saved(team.lines.get("power"), power, scorers + quarterbacks, POWER_SIZE),
		"kill": _with_saved(team.lines.get("kill"), kill, killers + defenders, KILL_SIZE), "threes": threes,
	}


## Puts the GM's choices in and fills the rest with whoever was picked automatically and is still free.
static func _with_saved(saved: Variant, automatic: Array, everyone: Array, size: int) -> Array:
	if not saved is Array or (saved as Array).is_empty():
		return automatic
	var by_id := {}
	for player: Player in everyone:
		by_id[player.id] = player
	var used := {}
	var units: Array = []
	for i in 2:
		var unit: Array = []
		for place in size:
			var id := int(saved[i][place]) if i < (saved as Array).size() and saved[i] is Array and place < (saved[i] as Array).size() else 0
			var player: Player = by_id.get(id) if not used.has(id) else null
			unit.append(player)
			if player:
				used[id] = true
		units.append(unit)
	for i in 2:
		for place in size:
			if units[i][place] != null:
				continue
			for player: Player in [automatic[i][place] if place < (automatic[i] as Array).size() else null] + everyone:
				if player and not used.has(player.id):
					units[i][place] = player
					used[player.id] = true
					break
		units[i] = units[i].filter(func(player: Player) -> bool: return player != null)
	return units


static func _ranked(players: Array[Player], value: Callable) -> Array[Player]:
	var values := {}
	for player in players:
		values[player.id] = value.call(player)
	var sorted: Array[Player] = players.duplicate()
	sorted.sort_custom(func(a: Player, b: Player) -> bool: return values[a.id] > values[b.id])
	return sorted


## Who the coach likes in each job. Style only decides between players who are about as good.
static func _power_play_value(player: Player) -> float:
	return player.rating("passing") * 0.35 + player.rating("puck_handling") * 0.3 + player.rating("skating") * 0.15 + player.rating("shooting") * 1.2 \
		+ 3.0 * absf(player.tendency("shoot")) + 4.0 * maxf(player.tendency("net"), 0.0)


static func _quarterback_value(player: Player) -> float:
	return player.rating("passing") * 0.35 + player.rating("puck_handling") * 0.3 + player.rating("skating") * 0.15 + player.rating("shooting") * 0.7 + 7.0 * player.tendency("join")


static func _killer_value(player: Player) -> float:
	return player.defend() + 5.0 * player.tendency("block") + 3.0 * player.tendency("discipline") \
		+ 2.0 * (Sense.edge(player, "support") + Sense.edge(player, "anticipation"))


# --- In a game (GameSim) ---

## Works out what every line and pair gets from its chemistry and its job, before a game.
static func get_ready(side: GameSim.Bench, lineup: Dictionary) -> void:
	var chosen := jobs(side.team, lineup["forwards"])
	for i in side.lines.size():
		var unit := _unit(side.lines[i], side.team.together, LINE_CHEMISTRY, 3)
		unit.job = chosen[i]
		var effect: Array = JOB_EFFECTS[unit.job]
		# A job that suits them is done better, and one that doesn't costs as much for less.
		var fit := 0.45 * suits(lineup["forwards"][i], unit.job)
		for j in 4:
			unit.bonus[j] += float(effect[j]) * (1.0 + (fit if effect[j] > 0.0 else 0.0))
		unit.tire = effect[4]
		side.line_units.append(unit)
	for pair: Array in side.pairs:
		side.pair_units.append(_unit(pair, side.team.together, PAIR_CHEMISTRY, 2))


static func _unit(skaters: Array, together: Dictionary, worth: Array[float], full: int) -> Unit:
	var unit := Unit.new()
	unit.skaters = skaters
	if skaters.size() < full:
		return unit
	var value := _chemistry(kinds_of(skaters.map(func(skater: GameSim.Skater) -> Player: return skater.player)), together)
	for i in 4:
		unit.bonus[i] = worth[i] * value
	return unit


## Adds up what the line and the pair on the ice get, as an average over everyone out there.
static func add_bonus(side: GameSim.Bench) -> void:
	_add_unit(side, side.line_units[side.line])
	_add_unit(side, side.pair_units[side.pair])


static func _add_unit(side: GameSim.Bench, unit: Unit) -> void:
	if not unit.is_together():
		return
	var share := float(unit.skaters.size()) / side.ice.size()
	var bonus := unit.bonus
	side.move += bonus[0] * share
	side.create += bonus[1] * share
	side.guard += bonus[2] * share
	side.press += bonus[3] * share


## How much a coach wants each line for the next shift, as a multiplier on its turn: below 1 means sooner.
## `ours` is true for a faceoff in our end, `theirs` for one in theirs. The home team also sees who the others send.
static func pulls(side: GameSim.Bench, other: GameSim.Bench, ours: bool, theirs: bool, sees: bool) -> Array[float]:
	var wanted: Array[float] = [1.0, 1.0, 1.0, 1.0]
	var against: String = other.line_units[other.line].job if sees and side.choices["match_lines"] == "yes" else ""
	var is_top := against != "" and other.line == 0
	for i in side.line_units.size():
		var job: String = side.line_units[i].job
		if job == "scoring":
			wanted[i] *= 0.84 if theirs else (1.16 if ours else 1.0)
			if against == "checking":
				wanted[i] *= 1.2
		elif job == "checking":
			wanted[i] *= 0.84 if ours else (1.12 if theirs else 1.0)
		if is_top and i == side.checking_line:
			wanted[i] *= 0.72
	return wanted


## The line that goes out against their best: the first one with the job, or else the best at defending.
static func checking_line(side: GameSim.Bench) -> int:
	var best := 0
	var most := -INF
	for i in side.line_units.size():
		var total := 1000.0 if side.line_units[i].job == "checking" else 0.0
		for skater: GameSim.Skater in side.lines[i]:
			total += skater.guard
		if total > most:
			most = total
			best = i
	return best
