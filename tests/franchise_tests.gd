extends "res://tests/test_base.gd"
## Plays leagues of several sizes for ten seasons and checks that nothing breaks or drifts.
## Also checks trades, playoffs and saves. Run from the project folder with:
##   godot --headless --path . --script res://tests/franchise_tests.gd
## Add "-- 32" to play only the 32-team league.

const SEASONS := 10


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	if only.is_empty() or "year" in only:
		_test_brackets()
		_test_playoff_overtime()
		_test_old_saves()
		_test_saves_all_year()
		_test_trades()
		_test_trade_exploits()
		_test_trade_offers()
		_test_free_agent_offers()
		_test_bad_rules()
		_test_odd_leagues()
	for size: int in [2, 5, 16, 32]:
		if only.is_empty() or str(size) in only:
			_test_decade(size)
	_finish()


## Knockout brackets for every number of teams, with and without byes.
func _test_brackets() -> void:
	var fair := true
	for wanted in range(2, 17):
		var league := _league_of(16, wanted, {"games_per_team": 4, "playoff_teams": wanted, "playoff_best_of": [1, 3, 5], "draft_rounds": 0})
		_play_until(league, league.year, League.PLAYOFFS)
		while not league.playoffs.is_over():
			league.sim_day()
		var reached := {}
		for team in league.teams:
			var rounds := league.playoffs.rounds_reached(team)
			reached[rounds] = int(reached.get(rounds, 0)) + 1
		var last: int = reached.keys().max()
		fair = fair and int(reached.get(0, 0)) == 16 - wanted and int(reached[last]) == 1 and int(reached[last - 1]) == 1
	_check(fair, "playoffs work for any number of teams from 2 to 16")
	var league := _new_league()
	_play_until(league, league.year, League.PLAYOFFS)
	var first: Array = league.playoffs.rounds[0]
	var same_side := first.all(func(series: Playoffs.Series) -> bool: return series.high.conference == series.low.conference)
	_check(first.size() == 8 and same_side and league.playoffs.by_conference, "two conferences each play their own side of the bracket")
	_check(_wild_cards_are_right(league), "three teams from each division and two wild cards from each conference get in")
	while not league.playoffs.is_over():
		league.sim_day()
	var last: Playoffs.Series = league.playoffs.rounds[-1][0]
	_check(league.playoffs.rounds.size() == 4 and last.high.conference != last.low.conference, "sixteen teams play four rounds and the conferences meet in the final")


func _wild_cards_are_right(league: League) -> bool:
	var table := league.standings()
	var right := league.playoffs.wild_cards
	for conference: Array in Playoffs.divisions_of(table):
		for division: Array in conference:
			right = right and division.slice(0, 3).all(func(team: Team) -> bool: return league.playoffs.rounds_reached(team) == 1)
		var race := Playoffs.wild_card_race(conference, table)
		for i in race.size():
			right = right and league.playoffs.rounds_reached(race[i]) == (1 if i < 2 else 0)
	return right


func _test_playoff_overtime() -> void:
	var league := _league_of(2, 1, {"games_per_team": 2, "playoff_best_of": 15})
	var overtime := 0
	var decided := true
	for i in 12:
		_play_until(league, league.year + 1, League.PLAYOFFS)
		while not league.playoffs.is_over():
			league.sim_day()
		for fixture in league.fixtures:
			if fixture.is_playoff():
				decided = decided and fixture.result.winner() != -1 and fixture.result.decided_in != "SO"
				overtime += 1 if fixture.result.decided_in == "OT" else 0
	_check(decided and overtime > 0, "playoff overtime is played until someone scores (%d games)" % overtime)


## Turns a save into what the first version of the game wrote.
func _as_version_1(league: League) -> Dictionary:
	var data: Dictionary = JSON.parse_string(JSON.stringify(league.to_dict(), "", true, true))
	for key: String in data.keys():
		if not key in ["version", "name", "start_date", "rules", "sponsors", "day", "user_team", "next_player_id", "rng_seed", "rng_state", "teams", "fixtures"]:
			data.erase(key)
	data["version"] = 1
	for key: String in data["rules"].keys():
		if not key in ["games_per_team", "days_between_games", "periods", "period_minutes", "overtime_minutes", "overtime_skaters", "shootout",
				"points_win", "points_overtime_loss", "points_tie", "salary_cap", "minimum_salary", "roster"]:
			data["rules"].erase(key)
	for team: Dictionary in data["teams"]:
		for key: String in ["reserves", "dead_cap", "lines", "direction", "rank", "backup_chance"]:
			team.erase(key)
		for player: Dictionary in team["players"]:
			for key: String in player.keys():
				if not key in ["id", "first_name", "last_name", "age", "position", "number", "potential", "salary", "contract_years", "ratings", "stats"]:
					player.erase(key)
	return data


func _test_old_saves() -> void:
	var league := _new_league()
	league.user_team = league.teams[3]
	SeasonCycle.advance(league)
	league.sim_until(40)
	var path := "user://test_old_save_%d.json" % OS.get_process_id()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(_as_version_1(league)))
	file.close()
	var loaded := League.load_save(path)
	var again := League.load_save(path)
	DirAccess.remove_absolute(path)
	# A loaded game gets new luck on purpose, so give both the same.
	again.luck.seed = loaded.luck.seed
	again.luck.state = loaded.luck.state
	_check(loaded != null and loaded.day == 40 and loaded.user_team.id == league.user_team.id, "saves from version 1 load")
	_check(loaded.teams[0].record_text() == league.teams[0].record_text() and _broken_rules(loaded).is_empty(), "with their results, and everything new filled in")
	loaded.luck.seed = 1
	again.luck.seed = 1
	_play_until(loaded, loaded.year + 1, League.SEASON)
	_play_until(again, again.year + 1, League.SEASON)
	_check(_state(loaded) == _state(again) and _broken_rules(loaded).is_empty(), "and play on into the next season")


## Saves in the middle of every part of the year and checks that the copy plays out the same.
func _test_saves_all_year() -> void:
	var league := _league_of(16, 7, {"games_per_team": 30})
	league.user_team = league.teams[5]
	for phase: String in [League.SEASON, League.PLAYOFFS, League.DRAFT, League.RESIGNING, League.FREE_AGENCY, League.PRESEASON]:
		_play_until(league, league.year + (1 if phase == League.PRESEASON else 0), phase)
		match phase:
			League.SEASON:
				league.sim_until(20)
				# Lines and extensions have to survive as well.
				var team := league.user_team
				team.lines = {"forwards": [[team.depth("LW")[1].id, team.depth("C")[2].id, team.depth("RW")[0].id]], "defense": [], "goalie": 0}
				for player in team.roster:
					Contracts.extend(league, team, player, 2)
			League.PLAYOFFS:
				league.sim_until(league.day + 9)
			League.DRAFT:
				league.draft.run(league, true, 21)
			League.FREE_AGENCY:
				SeasonCycle.advance(league)
				for player in league.free_agents.slice(0, 5):
					Contracts.make_bid(league, player, Contracts.asking_price(league, player, league.user_team, 2), 2)
		var copy := _copy(league)
		var target := league.year + 1
		var other_league_rng := league.rng.state == copy.rng.state
		var original := _copy(league)
		for step_league: League in [copy, original]:
			_play_until(step_league, target, League.SEASON)
			step_league.sim_until(10)
		# `original` came from a file as well, so compare with a league that never left memory once.
		if phase == League.DRAFT or phase == League.PLAYOFFS or phase == League.FREE_AGENCY:
			_play_until(league, target, League.SEASON)
			league.sim_until(10)
			_check(other_league_rng and _state(league) == _state(copy), "a save from the middle of %s plays out the same" % phase.replace("_", " "))
		else:
			_check(other_league_rng and _state(original) == _state(copy), "a save from %s plays out the same" % phase)


func _find_player(league: League, team: Team, low: float, high: float) -> Player:
	for player in team.everyone():
		var worth := Trades.player_value(league, player)
		if worth >= low and worth <= high and player.contract_years > 1 and player.age > 22:
			return player
	return null


func _test_trades() -> void:
	var league := _new_league(11)
	league.user_team = league.teams[0]
	var other := league.teams[1]
	for team in league.teams:
		team.direction = "steady"
	var star: Player = other.everyone()[0]
	for player in other.everyone():
		if Trades.player_value(league, player) > Trades.player_value(league, star):
			star = player
	var offer := TradeOffer.new(league.user_team, other)
	offer.assets[1].append(star)
	var reply := Trades.answer(league, offer, other)
	_check(not reply["accepted"] and "What are you offering" in reply["reason"], "asking for something for nothing is refused")
	offer.assets[0].append(league.user_team.depth("LW")[3])
	reply = Trades.answer(league, offer, other)
	_check(not reply["accepted"], "a fourth-liner for a star is refused: %s" % reply["reason"])
	var bad := league.user_team.depth("D")[6]
	bad.salary = 9_000_000
	bad.contract_years = 6
	offer = TradeOffer.new(league.user_team, other)
	offer.assets[0].append(bad)
	offer.assets[1].append(other.depth("D")[5])
	reply = Trades.answer(league, offer, other)
	_check(not reply["accepted"] and "contract" in reply["reason"], "a terrible contract is refused: %s" % reply["reason"])
	bad.salary = league.cap_space(other) + 5_000_000
	_check("salary cap" in Trades.rule_problem(league, offer), "the cap is checked: %s" % Trades.rule_problem(league, offer))
	bad.salary = 800_000

	# A fair deal, made with the help of the other team.
	var target := _find_player(league, other, 3.0, 25.0)
	offer = TradeOffer.new(league.user_team, other)
	offer.assets[1].append(target)
	_check(target != null, "there is someone to trade for")
	var asset: Variant = Trades.what_would_it_take(league, offer, other)
	_check(asset != null, "a team can say what it would take")
	offer.assets[0].append(asset)
	_check(Trades.answer(league, offer, other)["accepted"] and Trades.rule_problem(league, offer) == "", "and then accepts it")
	Trades.complete(league, offer)
	_check(target in league.user_team.everyone() and _broken_rules(league).is_empty(), "the trade goes through")

	SeasonCycle.let_assistant_handle(league)
	SeasonCycle.advance(league)
	league.sim_until(Trades.deadline_day(league) + 1)
	_check("deadline" in Trades.closed_reason(league), "trading stops at the deadline")
	_play_until(league, league.year, League.DRAFT)
	_check(Trades.closed_reason(league) == "", "and opens again after the playoffs")


func _test_trade_offers() -> void:
	var offers := 0
	for league_seed in 4:
		var league := _new_league(league_seed + 1)
		Owner.hire(league, league.teams[0])
		_play_until(league, league.year, League.PLAYOFFS)
		for entry in league.news:
			offers += 1 if "offered you a trade" in entry["text"] else 0
	_check(offers >= 4 and offers <= 40, "computer teams make the user offers (%d in 4 seasons)" % offers)


## A greedy GM only makes deals that look good for him, and must still not come out ahead.
func _test_trade_exploits() -> void:
	var league := _new_league(21)
	league.user_team = league.teams[6]
	var star: Player = null
	for team in league.teams:
		for player in team.everyone():
			if team != league.user_team and (star == null or Trades.player_value(league, player) > Trades.player_value(league, star)):
				star = player
	var seller := league.team_of(star)
	var offer := TradeOffer.new(league.user_team, seller)
	offer.assets[1].append(star)
	var cheap: Array = Trades.tradeable_assets(league, league.user_team).filter(func(asset: Variant) -> bool:
		return Trades.value(league, asset) < Trades.value(league, star) * 0.3)
	offer.assets[0].assign(cheap)
	var total := 0.0
	for asset: Variant in cheap:
		total += maxf(Trades.value(league, asset), 0.0)
	var reply := Trades.answer(league, offer, seller)
	_check(not reply["accepted"], "%d small pieces worth %d don't buy a star worth %d: %s" % [cheap.size(), total, Trades.value(league, star), reply["reason"]])

	var worth := func(team: Team) -> float:
		var sum := 0.0
		for asset: Variant in Trades.tradeable_assets(league, team):
			sum += maxf(Trades.value(league, asset), 0.0)
		return sum
	var before: float = worth.call(league.user_team)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var deals := 0
	var best_gain := -INF
	for attempt in 40_000:
		var other := league.teams[dice.randi() % 16]
		if other == league.user_team:
			continue
		offer = TradeOffer.new(league.user_team, other)
		var ours := Trades.tradeable_assets(league, league.user_team)
		var theirs := Trades.tradeable_assets(league, other)
		var gain := 0.0
		for i in dice.randi_range(1, 3):
			offer.assets[0].append(ours.pop_at(dice.randi() % ours.size()))
			gain -= maxf(Trades.value(league, offer.assets[0][-1]), 0.0)
		for i in dice.randi_range(1, 3):
			offer.assets[1].append(theirs.pop_at(dice.randi() % theirs.size()))
			gain += maxf(Trades.value(league, offer.assets[1][-1]), 0.0)
		# Only bother with deals that are good, or nearly even.
		if gain < -3.0 or not Trades.answer(league, offer, other)["accepted"] or Trades.rule_problem(league, offer) != "":
			continue
		Trades.complete(league, offer)
		best_gain = maxf(best_gain, gain)
		deals += 1
	var after: float = worth.call(league.user_team)
	_check(deals > 20 and best_gain <= 0.0 and after <= before, "a greedy GM gains nothing from %d accepted deals (%d before, %d after, best deal %+.2f)" % [deals, before, after, best_gain])
	_check(_broken_rules(league).is_empty(), "and leave every roster and pick in order")


func _test_free_agent_offers() -> void:
	var league := _new_league(31)
	league.user_team = league.teams[0]
	_play_until(league, league.year, League.FREE_AGENCY)
	# The team with the most room, so that there is someone to sign.
	for option in league.teams:
		if league.cap_space(option) > league.cap_space(league.user_team):
			league.user_team = option
	var team := league.user_team
	var best: Player = null
	for player in league.free_agents:
		if Contracts.asking_price(league, player, team, 3) < league.cap_space(team) and (best == null or player.overall() > best.overall()):
			best = player
	var price := Contracts.asking_price(league, best, team, 3)
	var made := Contracts.make_bid(league, best, price, 3)
	var raised := Contracts.round_salary(league, price * 1.05)
	var changed := Contracts.make_bid(league, best, raised, 3)
	_check(made == "" and changed == "" and int(Contracts.bid_for(league, best).get("salary", 0)) == raised, "offers can be made and changed %s %s" % [made, changed])
	_check(league.bids.size() == 1, "one offer per player")
	Contracts.withdraw_bid(league, best)
	if Contracts.make_bid(league, best, int(price * 1.2), 3) != "":
		Contracts.make_bid(league, best, price, 3)
	SeasonCycle.advance(league)
	_check(league.bids.is_empty() and not best in league.free_agents, "a good offer is answered the same day")
	_check(league.payroll(team) <= league.salary_cap(), "offers can't break the cap")


func _test_bad_rules() -> void:
	var words := {
		"playoff_teams": 33, "playoff_best_of": 4, "roster": {"C": 2}, "roster_max": 20, "salary_cap": 1_000_000, "injuries": "lots", "playoffs": 1,
	}
	for key: String in words:
		var loader := LeagueLoader.new()
		var data := loader.read_pack(LeagueLoader.DEFAULT_PACK)
		data["rules"][key] = words[key]
		_check(loader.build(data, LeagueLoader.DEFAULT_PACK, 1) == null and key in loader.error, "a bad rule is explained: %s" % loader.error)


## Unusual rules have to work as well.
func _test_odd_leagues() -> void:
	for rules: Dictionary in [
		{"playoffs": false, "draft_rounds": 0, "salary_cap": 0, "games_per_team": 10},
		{"draft_lottery_teams": 0, "future_pick_years": 0, "free_agency_days": 1, "trade_activity": 0, "injuries": 0, "games_per_team": 10, "reserve_max": 5},
		{"salary_cap": 5_000, "minimum_salary": 100, "salary_cap_growth": 10, "games_per_team": 10, "roster_max": 40, "roster": {"C": 6, "G": 1}, "overtime_minutes": 0, "injuries": 5},
	]:
		var league := _league_of(7, 3, rules)
		league.user_team = league.teams[0]
		var broken: Array[String] = []
		for year in 4:
			_play_until(league, league.year + 1, League.SEASON)
			broken.append_array(_broken_rules(league))
		_check(broken.is_empty(), "a league with %s works %s" % [rules, broken.slice(0, 3)])


func _test_decade(size: int) -> void:
	var league := _league_of(size, 12)
	league.user_team = league.teams[1]
	# The user's team is run by the assistant.
	var broken: Array[String] = []
	var slowest := 0
	var goals: Array[float] = []
	var ages: Array[float] = []
	var talent: Array[float] = []
	var champions := {}
	var overall_start := Time.get_ticks_msec()
	var started := Time.get_ticks_msec()
	var phase := ""
	while league.history.size() < SEASONS or league.phase != League.PRESEASON:
		if league.phase != phase:
			phase = league.phase
			broken.append_array(_broken_rules(league))
			if phase == League.PLAYOFFS:
				_measure(league, goals, ages, talent)
			if phase == League.PRESEASON:
				slowest = maxi(slowest, Time.get_ticks_msec() - started)
				started = Time.get_ticks_msec()
		_step(league)
	for season in league.history:
		champions[season["champion"]] = true
	_check(broken.is_empty(), "%d teams: ten seasons without a broken roster, cap, player or pick %s" % [size, broken.slice(0, 5)])
	# Scoring averages about 3.0. Small leagues play few games, so luck moves their average more.
	var most: float = {2: 3.8, 5: 3.5}.get(size, 3.3)
	_check(goals.min() > 2.3 and goals.max() < most, "%d teams: scoring stays realistic (%.2f to %.2f goals per team)" % [size, goals.min(), goals.max()])
	_check(ages.min() > 24.0 and ages.max() < 29.0, "%d teams: ages stay normal (%.1f to %.1f)" % [size, ages.min(), ages.max()])
	_check(absf(talent[-1] - talent[1]) < 2.0 and talent.max() - talent.min() < 4.0, "%d teams: talent stays stable (%.1f to %.1f, now %.1f)" % [size, talent.min(), talent.max(), talent[-1]])
	_check(champions.size() > 1, "%d teams: %d different champions" % [size, champions.size()])
	print("      %d teams: %d ms for ten seasons, slowest %d ms; %d retired; save is %.1f MB" % [
		size, Time.get_ticks_msec() - overall_start, slowest, league.retired.size(), JSON.stringify(league.to_dict(), "", true, true).length() / 1_000_000.0])


func _measure(league: League, goals: Array[float], ages: Array[float], talent: Array[float]) -> void:
	var goal_total := 0
	var games := 0
	for fixture in league.fixtures:
		if fixture.result:
			goal_total += fixture.result.goals[0] + fixture.result.goals[1]
			games += 1
	goals.append(goal_total / 2.0 / games)
	var age_total := 0.0
	var players := 0
	for team in league.teams:
		for player in team.roster:
			age_total += player.age
			players += 1
	ages.append(age_total / players)
	var average := Development.average_talent(league)
	talent.append((float(average["F"]) * 12.0 + float(average["D"]) * 6.0 + float(average["G"]) * 2.0) / 20.0)
