class_name SeasonCycle
extends RefCounted
## Moves the league through the year:
## preseason, season, playoffs, draft, re-signing, free agency, and the next preseason.


## Sets up a league's very first preseason.
static func open(league: League) -> void:
	league.phase = League.PRESEASON
	_set_up_season(league)
	Trades.update_directions(league)
	Owner.set_goal(league)


static func _set_up_season(league: League) -> void:
	league.day = 0
	league.playoffs = null
	league.trade_offers.clear()
	for team in league.teams:
		team.record = {}
		Lines.start_year(team)
		team.backup_chance = float(league.rules.get("backup_starts", Team.BACKUP_GOALIE_CHANCE))
		for player in team.everyone():
			player.starts_in_row = 0
	league.fixtures = ScheduleBuilder.build(
		league.teams, int(league.rules["games_per_team"]), float(league.rules["days_between_games"]), league.rng)
	Draft.prepare(league)


## What still has to happen before the league can move on, in plain words.
static func problems(league: League) -> Array[String]:
	match league.phase:
		League.PRESEASON:
			if league.user_team:
				return Rosters.season_problems(league, league.user_team)
		League.SEASON:
			if not league.is_season_over():
				return ["There are still games to play."]
		League.PLAYOFFS:
			if not league.playoffs.is_over():
				return ["The playoffs aren't finished."]
		League.DRAFT:
			if not league.draft.is_done():
				return ["The draft isn't finished."]
	return []


## Moves on to the next part of the year, or by one day during free agency. Check problems() first.
static func advance(league: League) -> void:
	assert(problems(league).is_empty(), "Something still has to happen first.")
	match league.phase:
		League.PRESEASON:
			start_season(league)
		League.SEASON:
			if bool(league.rules["playoffs"]):
				_start_playoffs(league)
			else:
				_finish_season(league)
		League.PLAYOFFS:
			_finish_season(league)
		League.DRAFT:
			_start_resigning(league)
		League.RESIGNING:
			_start_free_agency(league)
		League.FREE_AGENCY:
			if league.day < int(league.rules["free_agency_days"]):
				Contracts.free_agency_day(league)
				league.day += 1
				Trades.daily(league)
			else:
				_start_new_year(league)


## Handles the user's jobs for this part of the year the way a computer team would.
static func let_assistant_handle(league: League) -> void:
	if league.phase == League.DRAFT:
		league.draft.run(league, true)
	elif league.user_team and league.phase == League.PRESEASON:
		Rosters.prepare(league, league.user_team, true)
	elif league.user_team and league.phase == League.RESIGNING:
		Contracts.keep_own_players(league, league.user_team, true)
	elif league.user_team and league.phase == League.FREE_AGENCY:
		Contracts.bid_for_user(league)


static func start_season(league: League) -> void:
	for team in league.teams:
		if team != league.user_team or not Rosters.season_problems(league, team).is_empty():
			Rosters.prepare(league, team, team == league.user_team)
	league.phase = League.SEASON
	Trades.remove_stale_offers(league)


static func _start_playoffs(league: League) -> void:
	league.phase = League.PLAYOFFS
	league.trade_offers.clear()
	for team in league.teams:
		# The starting goalie plays every game from here on.
		team.backup_chance = 0.0
		for player in team.everyone():
			player.starts_in_row = 0
	league.playoffs = Playoffs.start(league)


static func _finish_season(league: League) -> void:
	Awards.give(league)
	Owner.judge(league)
	if league.world:
		league.world.finish_season(league)
	league.phase = League.DRAFT
	league.trade_offers.clear()
	for team in league.teams:
		for player in team.everyone():
			_end_season_for(league, player, team)
	for player in league.free_agents:
		_end_season_for(league, player, null)
	Development.retire_players(league)
	for team in league.teams:
		for player in team.everyone():
			_use_up_contract_year(player)
		for entry in team.dead_cap:
			entry["years"] = int(entry["years"]) - 1
		team.dead_cap.assign(team.dead_cap.filter(func(entry: Dictionary) -> bool: return entry["years"] > 0))
	Contracts.update_market(league)
	league.draft.start(league)


## Files the season's totals under the player's career.
static func _end_season_for(league: League, player: Player, team: Team) -> void:
	player.injury_days = 0
	player.injury = ""
	if player.stat("gp") > 0:
		player.career.append({
			"year": league.year, "team": team.id if team else "", "age": player.age, "overall": player.overall(),
			"stats": player.stats, "playoffs": player.playoff_stats,
		})
	player.stats = {}
	player.playoff_stats = {}


static func _use_up_contract_year(player: Player) -> void:
	player.contract_years -= 1
	if player.contract_years <= 0 and not player.extension.is_empty():
		player.salary = int(player.extension["salary"])
		player.contract_years = int(player.extension["years"])
		player.extension = {}


static func _start_resigning(league: League) -> void:
	league.phase = League.RESIGNING
	for team in league.teams:
		if team != league.user_team:
			Contracts.keep_own_players(league, team)


static func _start_free_agency(league: League) -> void:
	league.phase = League.FREE_AGENCY
	league.day = 0
	if league.world:
		league.world.offer_best(league)
	for player in league.free_agents:
		player.price_factor = 1.0
	for team in league.teams:
		for player in team.everyone():
			if player.contract_years <= 0:
				Rosters.leave(team, player)
				Rosters.to_free_agents(league, player)


static func _start_new_year(league: League) -> void:
	league.year += 1
	league.phase = League.PRESEASON
	league.rules["salary_cap"] = roundi(float(league.rules["salary_cap"]) * (1.0 + float(league.rules["salary_cap_growth"]) / 100.0))
	Development.new_year(league)
	Coach.new_year(league)
	Contracts.update_market(league)
	Development.clear_free_agents(league)
	for player in league.free_agents:
		player.price_factor = 0.7
	Trades.update_directions(league)
	if league.world:
		league.world.new_season(league)
	_set_up_season(league)
	for team in league.teams:
		if team != league.user_team:
			Rosters.prepare(league, team)
	Rosters.sign_leftovers(league)
	Owner.set_goal(league)
