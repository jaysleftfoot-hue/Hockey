extends RefCounted
## A simulated GM who runs one team through the real game code for some years, to measure what decisions are worth.
## Used by upset_tests.gd. He can be:
##   "passive"        lets the coach and the assistant do everything
##   "beginner"       buys the best names, and looks at neither age, price, contract length nor who fits together
##   "average"        fills holes with sensible free agents and otherwise listens to his assistant
##   "knowledgeable"  thinks in value for money and years ahead, makes a few good trades, rebuilds when his team is weak and leaves tactics to the coach
##   "exploiter"      hunts for lopsided trades all year and always plays the plan that tests best
## His own team's games are played by GameSim. Games between two computer teams are drawn from a model fitted to it, which
## saves nearly all of the time.

## The model: win chance (as log odds) for each point of strength, for playing at home and for not having played yesterday.
const PER_POINT := 0.25
const HOME := 0.15
const REST := 0.32

var rng := RandomNumberGenerator.new()
var league: League
var team: Team
var type := ""
var level := Difficulty.NORMAL
var trades := 0
var signings := 0
## One entry for each season played.
var rows: Array[Dictionary] = []

## Takes over the team that is number `start` in strength and runs it for some years.
func run(kind: String, league_seed: int, start: int, years: int) -> void:
	type = kind
	# Work: values to try, such as GM_SET="cap_buys=80,youth=0.3".
	for pair in OS.get_environment("GM_SET").split(",", false):
		set(pair.get_slice("=", 0), pair.get_slice("=", 1).to_float())
	rng.seed = hash([league_seed, start])
	league = LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, league_seed)
	league.luck.seed = hash([league_seed, start, 1])
	league.rules["owner_can_fire"] = true
	Difficulty.set_level(league, level)
	var order: Array[Team] = league.teams.duplicate()
	order.sort_custom(func(x: Team, y: Team) -> bool: return x.strength() > y.strength())
	team = order[start - 1]
	Owner.hire(league, team)
	for y in years:
		_trades_before = trades
		_window("preseason")
		_ready_for_season()
		var strengths := league.teams.map(func(t: Team) -> float: return t.strength())
		strengths.sort()
		strengths.reverse()
		var strength := team.strength()
		var avg := 0.0
		for s: float in strengths:
			avg += s / strengths.size()
		var value := 0.0
		for p in team.everyone():
			value += Trades.player_value(league, p)
		var row := {"type": type, "seed": league_seed, "start": start, "year": y, "place_strength": strengths.find(strength) + 1, "over": strength - avg, "value": value, "pay": league.payroll(team) / float(league.salary_cap()),
			"best_g": Team.sorted_at(team.everyone(), "G")[0].overall(), "age": _mean(team.roster.map(func(p: Player) -> float: return p.age)), "goal": league.owner["goal"]}
		SeasonCycle.advance(league)
		while not league.is_season_over():
			if league.day % 28 == 14:
				_window("season")
			_day()
		row["over_end"] = team.strength() - league.teams.reduce(func(sum: float, other: Team) -> float: return sum + other.strength(), 0.0) / league.teams.size()
		row["best_g_end"] = Team.sorted_at(team.everyone(), "G")[0].overall()
		var table := league.standings()
		row["pts"] = team.points(league.rules) * 82.0 / int(league.rules["games_per_team"])
		row["gd"] = team.count("gf") - team.count("ga")
		row["place"] = table.find(team) + 1
		SeasonCycle.advance(league)
		while not league.playoffs.is_over():
			_day()
		row["rounds"] = league.playoffs.rounds_reached(team)
		SeasonCycle.advance(league)
		row["title"] = 1 if league.history[-1]["champion_id"] == team.id else 0
		row["trust"] = league.owner["trust"]
		row["fired"] = league.owner["fired"]
		_window("draft")
		_draft()
		SeasonCycle.advance(league)
		_resign()
		SeasonCycle.advance(league)
		while league.phase == League.FREE_AGENCY:
			_free_agency()
			SeasonCycle.advance(league)
		row["trades"] = trades
		row["signings"] = signings
		rows.append(row)

func _mean(values: Array) -> float:
	var t := 0.0
	for v: float in values:
		t += v
	return t / maxf(values.size(), 1)

# --- Days ---

func _day() -> void:
	if league.phase == League.SEASON and league.day % Scouting.WEEK == 0:
		_scout()
	for f in league.fixtures:
		if f.day == league.day and f.result == null and not f.involves(team):
			league._watched[f] = _quick(f)
	league.sim_day()

## Plans the week's scouting. The careless ones leave it to the scouts, the average one looks at the biggest names within
## reach, and the others first look at many a little and then at the most promising ones closely.
func _scout() -> void:
	if type in ["passive", "beginner"] or not league.draft:
		return
	var list: Array[Player] = league.draft.prospects.duplicate()
	Draft.sort_by_scouts(league, list)
	var turn := league.teams.size() - 1 - league.standings().find(team)
	var order: Array[Player] = []
	if type == "average":
		order.assign(list.slice(maxi(turn - 4, 0), turn + 44))
	else:
		order.assign(list.slice(maxi(turn - 4, 0), turn + 84))
		var week := league.day / Scouting.WEEK
		var keen := {}
		for p in order:
			keen[p] = float(-p.scouted) if week < 13 else Draft.own_score(league, p) + (p.seen_potential() - p.scouted_potential()) * 1.5 + p.scouted / 40.0
		order.sort_custom(func(a: Player, b: Player) -> bool: return keen[a] > keen[b] if keen[a] != keen[b] else a.id < b.id)
	league.scouting_board.clear()
	var left := Scouting.points(league)
	for p in order:
		if left > 0 and p.scouted < Scouting.FULL:
			var amount := mini(left, Scouting.MOST_A_WEEK)
			if Scouting.plan(league, p, amount) == "":
				left -= amount

func _quick(f: Fixture) -> GameResult:
	var r := GameResult.new()
	var x := PER_POINT * (_level(f.home) - _level(f.away)) + HOME
	if not f.is_playoff():
		x += REST * ((1 if league._days_off(f.away, f.day) == 1 else 0) - (1 if league._days_off(f.home, f.day) == 1 else 0))
	var side := 0 if rng.randf() < 1.0 / (1.0 + exp(-x)) else 1
	var margin := 1
	if rng.randf() < 0.22:
		r.decided_in = "OT"
	else:
		margin = 1 + [0, 0, 0, 0, 1, 1, 2, 2, 3, 4][rng.randi() % 10]
	var low := rng.randi_range(0, 4)
	r.goals = [low, low] as Array[int]
	r.goals[side] += margin
	for t: Team in [f.home, f.away]:
		r.together.append(_together(t))
		var goalies := t.sorted_at(t.roster, "G").filter(func(p: Player) -> bool: return p.is_healthy())
		if goalies.size() > 1:
			var second: bool = rng.randf() < t._backup_odds(goalies[0], goalies[1], league._days_off(t, f.day)) if t.backup_chance > 0.0 else false
			r.starts[goalies[0].id] = 0 if second else goalies[0].starts_in_row + 1
			r.starts[goalies[1].id] = goalies[1].starts_in_row + 1 if second else 0
		for p in t.roster:
			var swing := StyleEffects.swing(p)
			if p.is_goalie():
				r.form[p.id] = p.form * GameSim.GOALIE_FORM_LEFT + rng.randfn(0.0, 1.0) * swing * GameSim.GOALIE_FORM_CHANGE
			else:
				r.form[p.id] = p.form * GameSim.FORM_LEFT + rng.randfn(0.0, 1.0) * swing * GameSim.FORM_CHANGE
			if p.is_healthy() and rng.randf() < 0.0037:
				r.injuries.append(Injuries.roll(p, rng))
	return r

var _levels := {}
func _level(t: Team) -> float:
	var key := "%s/%d/%d/%s" % [t.id, league.year, league.day / 7, league.phase]
	if not _levels.has(key):
		if _levels.size() > 400:
			_levels.clear()
		# Those who are hurt don't play.
		var total := 0.0
		for position: String in ["C", "LW", "RW", "D"]:
			var spots := 6 if position == "D" else 4
			var best := t.sorted_at(t.everyone(), position).filter(func(p: Player) -> bool: return p.is_healthy())
			for i in spots:
				total += best[i].overall() if i < best.size() else 50
		var goalies := t.sorted_at(t.everyone(), "G").filter(func(p: Player) -> bool: return p.is_healthy())
		_levels[key] = total / 18.0 * 0.84 + (goalies[0].overall() if not goalies.is_empty() else 50) * 0.16
	return _levels[key]

var _pairs := {}
func _together(t: Team) -> Dictionary:
	var key := "%s/%d/%d/%s" % [t.id, league.year, league.day / 14, league.phase]
	if not _pairs.has(key):
		if _pairs.size() > 400:
			_pairs.clear()
		var found := {}
		var l := t.lineup()
		for entry: Array in [["forwards", [13.0, 12.0, 11.0, 10.0]], ["defense", [16.0, 15.0, 14.0]]]:
			for i: int in (l[entry[0]] as Array).size():
				var unit: Array = l[entry[0]][i]
				for x in unit.size():
					for z in range(x + 1, unit.size()):
						if unit[x] and unit[z]:
							found[Lines._key(unit[x].id, unit[z].id)] = entry[1][i]
		_pairs[key] = found
	return _pairs[key]

# --- What a player will be ---

func _future(p: Player, years: int) -> float:
	var level := float(p.overall())
	for i in years:
		var age := p.age + i + 1
		var y := age - (3 if p.is_goalie() else 0)
		if y <= 27:
			level += maxf(p.seen_potential() - level, 0.0) * clampf(0.12 + (y - 17) * 0.045, 0.12, 0.5)
		elif y >= 31:
			level -= 0.6 + (y - 31) * 0.4
	return level

## What a point of overall is worth in each line and pair, against the average one. Measured over 10,000 games for each.
const LINE_WORTH: Array[float] = [1.49, 1.16, 0.68, 0.46]
const PAIR_WORTH: Array[float] = [1.28, 1.28, 1.17, 1.17, 0.87, 0.87]
var stars := 1.0
var bid := 1.1
const SPOTS := {"C": 4, "LW": 4, "RW": 4, "D": 6, "G": 1}
## How much each of the next four seasons counts. Someone who knows what he is doing thinks further ahead while his team is weak.
const WEIGHTS: Array[float] = [1.0, 0.7, 0.5, 0.35]
const REBUILD_WEIGHTS: Array[float] = [0.35, 0.65, 0.9, 0.9]
const WEAK := -0.6
var _rebuilding := false
var _paths := {}

func _path(p: Player) -> Array:
	var key := "%d/%d/%d" % [p.id, p.age, p.overall()]
	if not _paths.has(key):
		if _paths.size() > 9000:
			_paths.clear()
		_paths[key] = [float(p.overall()), _future(p, 1), _future(p, 2), _future(p, 3), _future(p, 4),
			Trades.player_value(league, p) if p.age <= YOUNG and p.overall() < float(league.market[p.group()]) else 0.0]
	return _paths[key]

## How many lineup points a year the whole cap buys at the going rate for good players.
var cap_buys := 45.0
## Until what age a player who is not good enough yet is kept for what he may become after those four seasons, and how much that counts.
const YOUNG := 21
var youth := 0.35

## How good a set of players is over the next four seasons, in lineup points, as long as each is under contract, less what the
## same money would have bought.
func _worth(players: Array) -> float:
	var later := 1 if league.phase in [League.DRAFT, League.RESIGNING, League.FREE_AGENCY] else 0
	var budget := float(Contracts.budget(league))
	var relief := league.reserve_relief()
	var total := 0.0
	for t in 4:
		var by := {"C": [], "LW": [], "RW": [], "D": [], "G": []}
		var pay := 0.0
		for p: Player in players:
			var years := p.contract_years
			var salary := p.salary
			if t >= years and not p.extension.is_empty():
				years += int(p.extension["years"])
				salary = int(p.extension["salary"])
			if t >= years:
				continue
			(by[p.position] as Array).append(_path(p)[t + later])
			pay += maxi(salary - (relief if p.overall() < float(league.market[p.group()]) - 2.0 else 0), 0)
		var points := 0.0
		for position: String in by:
			var levels: Array = by[position]
			levels.sort()
			levels.reverse()
			var repl := float(league.market["G" if position == "G" else ("D" if position == "D" else "F")])
			for i in int(SPOTS[position]):
				points += (maxf(levels[i], repl) - repl if i < levels.size() else 0.0) * (3.4 if position == "G" else lerpf(1.0, PAIR_WORTH[i] if position == "D" else LINE_WORTH[i], stars))
		# Cap space that nobody uses this year is worth little once the summer market is open.
		var cost := 0.25 if t == 0 and league.phase in [League.FREE_AGENCY, League.PRESEASON, League.SEASON] else 1.0
		total += (REBUILD_WEIGHTS if _rebuilding else WEIGHTS)[t] * (points - pay / budget * cap_buys * cost)
	for p: Player in players:
		total += _path(p)[5] * youth * (2.0 if _rebuilding else 1.0)
	return total

## The best number of years to offer someone, and what the team gains from it: [gain, years, price].
func _best_deal(p: Player, others: Array, base: float, extending := false) -> Array:
	var best := [-INF, 1, 0]
	var copy := Player.from_dict(p.to_dict())
	for years in range(1, int(league.rules["max_contract_years"]) + 1):
		var price := Contracts.asking_price(league, p, team, years)
		if extending:
			copy.extension = {"salary": price, "years": years}
		else:
			copy.salary = price
			copy.contract_years = years
		var gain := _worth(others + [copy]) - base
		# Years after the fourth are not counted: good for someone young, bad for someone old.
		if years > 4:
			gain += (years - 4) * (0.6 if p.age <= 24 and p.scouted_potential() > p.overall() + 3 else -1.5)
		if gain > best[0]:
			best = [gain, years, price]
	return best
# --- Trades ---

func _window(when: String) -> void:
	_rebuilding = type == "knowledgeable" and team.strength() - league.teams.reduce(func(sum: float, other: Team) -> float: return sum + other.strength(), 0.0) / league.teams.size() < WEAK
	match type:
		"passive":
			return
		"beginner":
			_beginner_trades(when)
		"average":
			_take_offers()
			if when == "season":
				_extend(false)
			if when != "draft":
				_sign_cheap(1, 3.0)
		_:
			_take_offers()
			if when == "season":
				_extend(true)
			if when != "draft":
				_sign_cheap(3, 1.0)
			_smart_trades(2 if type == "knowledgeable" else 10, 6.0 if type == "knowledgeable" else 2.0)

func _take_offers() -> void:
	for entry in league.trade_offers.duplicate():
		var offer: TradeOffer = entry["offer"]
		if not entry in league.trade_offers or Trades.rule_problem(league, offer) != "":
			continue
		var side := offer.side_of(team)
		if _gain(offer.assets[side], offer.assets[1 - side]) > (4.0 if type != "average" else 0.0):
			Trades.complete(league, offer)
			trades += 1
			continue
		league.trade_offers.erase(entry)

func _gain(gives: Array, gets: Array) -> float:
	var before: Array = team.everyone()
	var after := before.filter(func(p: Player) -> bool: return not p in gives)
	var extra := 0.0
	for asset: Variant in gets:
		if asset is Player:
			after.append(asset)
		else:
			extra += Trades.pick_value(league, asset) * (0.7 if _rebuilding else 0.35)
	for asset: Variant in gives:
		if asset is DraftPick:
			extra -= Trades.pick_value(league, asset) * (0.7 if _rebuilding else 0.35)
	return _worth(after) - _worth(before) + extra

## Someone who sees only overall: gives youth and picks for the best names, whatever they cost.
func _beginner_trades(when: String) -> void:
	for entry in league.trade_offers.duplicate():
		if not entry in league.trade_offers:
			continue
		var offer: TradeOffer = entry["offer"]
		var side := offer.side_of(team)
		var best := [0, 0]
		for s in 2:
			for p in offer.players(s):
				best[s] = maxi(best[s], p.overall())
		if best[1 - side] > best[side] and Trades.rule_problem(league, offer) == "":
			Trades.complete(league, offer)
			trades += 1
	if when == "draft":
		return
	if when == "season":
		_extend(false)
		_sign_cheap(1, 2.0)
	if trades - _trades_before >= 3:
		return
	for attempt in 2 if when == "preseason" else 1:
		var other := league.teams[rng.randi() % league.teams.size()]
		if other == team:
			continue
		var wanted: Player = null
		for p in other.roster:
			if Trades.untradeable_reason(league, p) == "" and (wanted == null or p.overall() > wanted.overall()):
				wanted = p
		if wanted == null:
			continue
		var offer := TradeOffer.new(team, other)
		offer.assets[1].append(wanted)
		# His own worse players and prospects first, but even he keeps his starting goalie.
		var first_goalie: Player = Team.sorted_at(team.everyone(), "G")[0]
		for i in 3:
			var add: Variant = Trades.what_would_it_take(league, offer, other)
			if add != null and add != first_goalie:
				offer.assets[0].append(add)
				break
			var best: Player = null
			for p in team.everyone():
				if not p in offer.assets[0] and p != first_goalie and p.overall() < wanted.overall() and Trades.untradeable_reason(league, p) == "" and (best == null or Trades.player_value(league, p) > Trades.player_value(league, best)):
					best = p
			if best == null:
				break
			offer.assets[0].append(best)
		if Trades.answer(league, offer, other)["accepted"] and Trades.rule_problem(league, offer) == "":
			Trades.complete(league, offer)
			trades += 1

func _smart_trades(most: int, least: float) -> void:
	if Trades.closed_reason(league) != "":
		return
	var done := 0
	var misses := 0
	for round_number in most * 2:
		if done >= most:
			return
		var best_offer: TradeOffer = null
		var best_gain := least
		var others := league.teams.filter(func(t: Team) -> bool: return t != team)
		for pick in 5 if type == "knowledgeable" else 8:
			var other: Team = others[rng.randi() % others.size()]
			var ours := Trades.tradeable_assets(league, team)
			var theirs := Trades.tradeable_assets(league, other)
			var cost := {}
			for asset: Variant in theirs:
				cost[asset] = Trades._value_to(league, other, asset, true)
			var worth := {}
			for asset: Variant in ours:
				worth[asset] = Trades._value_to(league, other, asset, false)
			var margin := Trades.MARGIN * float(league.rules["trade_difficulty"]) * Difficulty.trades(league)
			var ideas: Array = []
			for give: Variant in ours:
				if worth[give] < 1.0:
					continue
				for i in theirs.size():
					var first: Variant = theirs[i]
					if not first is Player or cost[first] < 0.3:
						continue
					var need: float = cost[first] * margin + 0.3
					if worth[give] >= need and worth[give] < need * 1.5 + 2.0:
						ideas.append([[give], [first]])
					# One for two.
					for tries in 3:
						var second: Variant = theirs[rng.randi() % theirs.size()]
						if second != first and cost[second] > 0.3:
							var both: float = (cost[first] + cost[second]) * margin + 0.3
							if worth[give] >= both and worth[give] < both * 1.35:
								ideas.append([[give], [first, second]])
					# Two for one.
					if worth[give] < need and worth[give] > need * 0.5:
						var other_give: Variant = ours[rng.randi() % ours.size()]
						if other_give != give and worth[give] + worth[other_give] * 0.8 >= need and worth[other_give] <= worth[give] and worth[other_give] > 0.0:
							ideas.append([[give, other_give], [first]])
			for tries in mini(ideas.size(), 40 if type == "knowledgeable" else 80):
				var idea: Array = ideas[rng.randi() % ideas.size()]
				var gain := _gain(idea[0], idea[1])
				if gain <= best_gain:
					continue
				var offer := TradeOffer.new(team, other)
				offer.assets[0].append_array(idea[0])
				offer.assets[1].append_array(idea[1])
				if Trades.rule_problem(league, offer) == "" and Trades.answer(league, offer, other)["accepted"]:
					best_offer = offer
					best_gain = gain
		if best_offer:
			Trades.complete(league, best_offer)
			trades += 1
			done += 1
			misses = 0
		else:
			misses += 1
			if misses >= 2:
				return

# --- Contracts ---

var _refused := {}
var _trades_before := 0
func _extend(smart: bool) -> void:
	for p in team.everyone():
		if not Contracts.can_extend(league, p):
			continue
		if smart:
			var others := team.everyone().filter(func(o: Player) -> bool: return o != p)
			var deal := _best_deal(p, others, _worth(team.everyone()), true)
			if deal[0] > 0.0:
				Contracts.extend(league, team, p, deal[1])
		elif p.overall() >= Contracts.replacement(league, p) + 1.0:
			Contracts.extend(league, team, p, Contracts.preferred_years(league, p))

func _resign() -> void:
	match type:
		"passive", "average":
			SeasonCycle.let_assistant_handle(league)
		"beginner":
			var list := team.everyone().filter(func(p: Player) -> bool: return p.contract_years == 0)
			list.sort_custom(func(x: Player, y: Player) -> bool: return x.overall() > y.overall())
			for p: Player in list:
				if p.overall() >= Contracts.replacement(league, p):
					Contracts.extend(league, team, p, mini(Contracts.preferred_years(league, p) + 2, int(league.rules["max_contract_years"])))
		_:
			_refused.clear()
			for round_number in 30:
				var mine := team.everyone().filter(func(o: Player) -> bool: return o.contract_years > 0)
				var base := _worth(mine)
				var best: Player = null
				var best_deal := [0.0, 1, 0]
				for p in team.everyone():
					if p.contract_years == 0 and not _refused.has(p.id):
						var deal := _best_deal(p, mine, base)
						if deal[0] > best_deal[0] and deal[2] <= league.cap_space(team):
							best = p
							best_deal = deal
				if best == null:
					break
				if Contracts.extend(league, team, best, best_deal[1]) != "":
					_refused[best.id] = true
			_smart_trades(2 if type == "knowledgeable" else 10, 4.0)
func _free_agency() -> void:
	if type == "passive":
		SeasonCycle.let_assistant_handle(league)
		return
	_clear_out(2 if type == "average" else 4)
	var pool := league.free_agents.duplicate()
	if type == "beginner":
		pool.sort_custom(func(x: Player, y: Player) -> bool: return x.overall() > y.overall())
		for p: Player in pool.slice(0, 40):
			var years := mini(Contracts.preferred_years(league, p) + 1, int(league.rules["max_contract_years"]))
			if Contracts.make_bid(league, p, int(Contracts.asking_price(league, p, team, years) * 1.08), years) == "":
				signings += 1
			if league.bids.size() >= 3:
				return
		return
	# Keep room to fill the empty places.
	var room := Contracts.spending_room(league, team)
	var scored: Array = []
	var mine: Array = team.everyone().filter(func(o: Player) -> bool: return o.contract_years > 0)
	var base := _worth(mine)
	for p: Player in pool:
		var repl := Contracts.replacement(league, p)
		if p.overall() < repl + 1.0:
			continue
		var years := Contracts.preferred_years(league, p)
		var price := Contracts.asking_price(league, p, team, years)
		var gain := 0.0
		if type == "average":
			var depth := Team.sorted_at(team.everyone().filter(func(o: Player) -> bool: return o.contract_years > 0), p.position)
			var spot := int(SPOTS[p.position]) - 1
			gain = p.overall() - (depth[spot].overall() if spot < depth.size() else repl - 3.0)
			if p.age > 33:
				gain -= 3.0
		else:
			var deal := _best_deal(p, mine, base)
			gain = deal[0]
			years = deal[1]
			price = deal[2]
		if gain > 1.0:
			scored.append([gain, p, price, years])
	scored.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for entry: Array in scored.slice(0, 2 if type == "average" else 4):
		var salary := int(entry[2] * bid)
		if salary <= room and Contracts.make_bid(league, entry[1], salary, entry[3]) == "":
			room -= salary
			signings += 1
	if type == "average":
		# His assistant looks after the places he has not thought of.
		SeasonCycle.let_assistant_handle(league)

## Lets the least useful reserves go, as long as that is free, so that there is room for new players.
func _clear_out(places: int) -> void:
	while Rosters.space_problem(league, team, places - 1) != "":
		var worst: Player = null
		for p in team.reserves:
			if p.contract_years > 0 and Rosters.release_cost(league, p) == 0 and (worst == null or Trades.quality(league, p) < Trades.quality(league, worst)):
				worst = p
		if worst == null or Rosters.release(league, team, worst) != "":
			return


## Free agents still waiting when the season is near or under way cost less.
func _sign_cheap(most: int, least: float) -> void:
	if league.phase not in [League.PRESEASON, League.SEASON]:
		return
	_clear_out(1)
	for i in most:
		var best: Player = null
		var best_gain := least
		for p in league.free_agents:
			var depth := Team.sorted_at(team.everyone(), p.position)
			var spot := int(SPOTS[p.position]) - 1
			var gain := p.overall() - (depth[spot].overall() if spot < depth.size() else 50)
			if p.position == "G":
				gain *= 2
			if gain > best_gain and Contracts.asking_price(league, p, team, 1) <= league.cap_space(team):
				best = p
				best_gain = gain
		if best == null or Contracts.sign_free_agent(league, team, best, Contracts.asking_price(league, best, team, 1), 1) != "":
			return
		signings += 1

# --- Draft, lines and tactics ---

func _draft() -> void:
	while not league.draft.is_done():
		league.draft.run(league)
		if league.draft.is_done():
			return
		var pick: Player = null
		if type in ["passive", "average"]:
			pick = league.draft.suggestion(league)
		elif type == "beginner":
			for p in league.draft.prospects:
				if pick == null or p.overall() > pick.overall():
					pick = p
		else:
			for p in league.draft.prospects:
				if pick == null or Draft.own_score(league, p) > Draft.own_score(league, pick):
					pick = p
		league.draft.choose(league, pick)

func _ready_for_season() -> void:
	if type == "beginner":
		# Spend whatever is left on the best name there is.
		for i in 2:
			var best: Player = null
			for p in league.free_agents:
				if (best == null or p.overall() > best.overall()) and Contracts.asking_price(league, p, team, 1) <= league.cap_space(team):
					best = p
			if best and Contracts.sign_free_agent(league, team, best, Contracts.asking_price(league, best, team, 1), 1) == "":
				signings += 1
		team.tactics = {"forecheck": "aggressive", "attack": "rush", "offense": "shoot"}
	Rosters.prepare(league, team, type in ["passive", "average", "beginner"])
	if type == "beginner":
		var forwards: Array = []
		for i in 4:
			forwards.append(["LW", "C", "RW"].map(func(position: String) -> int:
				var depth := team.depth(position)
				return depth[i].id if i < depth.size() else 0))
		team.lines = {"forwards": forwards}
	elif type == "exploiter":
		team.tactics = {"defense": "collapse", "breakout": "safe", "attack": "cycle", "power_play": "spread", "penalty_kill": "pressure", "ice_time": "stars"}
	elif type == "knowledgeable":
		team.tactics = {"adjust": "yes"}
