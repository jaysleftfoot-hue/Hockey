class_name League
extends RefCounted
## The whole game state: teams, schedule, current day and rules.
## SeasonCycle moves it from one part of the year to the next.

const SAVE_VERSION := 2
const NEWS_LIMIT := 250
## Made-up companies for the rink boards. League packs can list their own.
const DEFAULT_SPONSORS: Array[String] = [
	"GLACIER COLA", "HARBOUR BANK", "IRONWOOD TOOLS", "BIG PINE PIZZA", "TRUEGRIP TAPE", "NORTH LINE RAIL", "MAPLE STREET COFFEE", "ZIPLINE MOBILE",
]
## The parts of a year, in order.
const PRESEASON := "preseason"
const SEASON := "season"
const PLAYOFFS := "playoffs"
const DRAFT := "draft"
const RESIGNING := "resigning"
const FREE_AGENCY := "free_agency"

var name := ""
## The league pack this came from, which may hold team graphics.
var pack := "res://leagues/default"
var start_date := "2026-10-07"
var rules := {}
## First and last names for new players, from names.json.
var names := {}
## What new players look like, wear and do. See PlayerRandomizer.
var odds := PlayerRandomizer.usual()
## The companies on the rink boards. See Sponsors.
var sponsors := Sponsors.complete(DEFAULT_SPONSORS)
var teams: Array[Team] = []
var fixtures: Array[Fixture] = []
var day := 0
## The year the current season started in.
var year := 2026
var phase := PRESEASON
## Teams may be over the salary cap up to and including this season.
var cap_grace_year := 0
var user_team: Team
var rng := RandomNumberGenerator.new()
## Seeds each game. Not saved, so a game that is played again after loading can go differently. Tests set its seed.
var luck := RandomNumberGenerator.new()

var free_agents: Array[Player] = []
## Every draft pick that has not been used yet.
var picks: Array[DraftPick] = []
var draft: Draft
## The last year whose draft class had a generational talent. See Generational.
var last_generational := 0
## Null until the first playoffs.
var playoffs: Playoffs
## What players cost. See Contracts.update_market().
var market := {}
## What overall goes with what strength of a team, as [strength, overall]. See TeamLevels.
var overall_scale: Array = []
## The average overall per group ("F", "D", "G") that drafts and ageing aim for, so talent stays stable.
var talent := {}
## Offers on the table from the user to free agents: { player, salary, years }
var bids: Array[Dictionary] = []
## Trades other teams have proposed to the user: { offer, days }
var trade_offers: Array[Dictionary] = []
## One entry per finished season, newest last. See Awards.
var history: Array[Dictionary] = []
## Career totals of players who have retired.
var retired: Array[Dictionary] = []
## { year, phase, day, text, teams }, newest last.
var news: Array[Dictionary] = []
## The owner's goal and patience. See Owner.
var owner := {}
## The position the user's scouts concentrate on: "", "F", "D" or "G".
var scouting_focus := ""
## The prospects the user wants to know more about, by id, and the points to spend on each every week. See Scouting.
var scouting_board := {}
## The farm league, junior leagues and leagues abroad. Null for packs that turn them off.
var world: World

var _next_player_id := 1
## Games that were played but not recorded yet, because someone is watching them: Fixture -> GameResult.
var _watched := {}


func _init() -> void:
	luck.randomize()


func new_player_id() -> int:
	_next_player_id += 1
	return _next_player_id - 1


## An empty list keeps the default sponsors.
func set_sponsors(list: Array) -> void:
	if not list.is_empty():
		sponsors = Sponsors.complete(list)


func season_text(for_year := year) -> String:
	return "%d-%02d" % [for_year, (for_year + 1) % 100]


func add_news(text: String, about: Array[Team] = []) -> void:
	var ids: Array[String] = []
	for team in about:
		ids.append(team.id)
	news.append({"year": year, "phase": phase, "day": day, "text": text, "teams": ids})
	if news.size() > NEWS_LIMIT:
		news.pop_front()


## The most a team can pay its players. Without a cap this is simply out of reach.
func salary_cap() -> int:
	var cap := int(rules["salary_cap"])
	return cap if cap > 0 else 9_000_000_000_000


## Players below this salary are free to keep in the reserves.
func reserve_relief() -> int:
	return int(int(rules["minimum_salary"]) * 1.5)


func payroll(team: Team) -> int:
	return team.payroll(reserve_relief())


func cap_space(team: Team) -> int:
	return salary_cap() - payroll(team)


## How many players a full active roster has at a position.
func quota(position: String) -> int:
	return int((rules["roster"] as Dictionary)[position])


func roster_size() -> int:
	var total := 0
	for position in Player.POSITIONS:
		total += quota(position)
	return total


## Where people can add graphics for a pack. Built-in packs can't be written to in a finished game, so theirs live with the saves.
static func own_graphics_folder(for_pack: String) -> String:
	return for_pack.path_join("graphics") if for_pack.begins_with("user://") else "user://graphics".path_join(for_pack.get_file())


func find_graphics() -> void:
	for team in teams:
		team.graphics.clear()
		# An id used as a folder name must not lead anywhere else.
		if not team.id.is_valid_filename() or team.id.begins_with("."):
			continue
		for folder: String in [own_graphics_folder(pack), pack.path_join("graphics")]:
			if not folder.path_join(team.id) in team.graphics:
				team.graphics.append(folder.path_join(team.id))
	ArenaDesign.assign(teams)


func team_by_id(id: String) -> Team:
	for team in teams:
		if team.id == id:
			return team
	return null


func player_by_id(id: int) -> Player:
	for team in teams:
		for player in team.everyone():
			if player.id == id:
				return player
	for player in free_agents:
		if player.id == id:
			return player
	return world.player_by_id(id) if world else null


func team_of(player: Player) -> Team:
	for team in teams:
		if team.has_player(player):
			return team
	return null


## True once every regular season game has been played.
func is_season_over() -> bool:
	if phase == PRESEASON:
		return false
	return phase != SEASON or fixtures.is_empty() or day > fixtures[-1].day


## True while sim_day() has games to work through.
func has_games_left() -> bool:
	return not is_season_over() or (phase == PLAYOFFS and not playoffs.is_over())


func date_text(for_day: int) -> String:
	var unix := Time.get_unix_time_from_datetime_string(_opening_date()) + for_day * 86400
	return Time.get_date_string_from_unix_time(unix)


func _opening_date() -> String:
	var month_and_day := start_date.substr(4)
	if month_and_day == "-02-29":
		month_and_day = "-02-28"
	return str(year) + month_and_day


func next_fixture(team: Team) -> Fixture:
	for fixture in fixtures:
		if fixture.result == null and fixture.involves(team):
			return fixture
	return null


## The rules a game is played by. Playoff overtime is full periods at full strength until someone scores.
func game_rules(fixture: Fixture) -> Dictionary:
	if not fixture.is_playoff():
		return rules
	return rules.merged({
		"overtime_minutes": rules["period_minutes"], "overtime_skaters": 5, "shootout": false, "endless_overtime": true,
	}, true)


## Plays one game with fresh luck, usually to watch it. The league remembers it until its day is over, so the game that
## was watched is the one that counts. Watching uses the same engine and the same odds as sim_day().
func play(fixture: Fixture, record := true) -> GameResult:
	if not _watched.has(fixture):
		_watched[fixture] = play_with(fixture, luck.randi(), record)
	return _watched[fixture]


## Plays one game without remembering it. The same luck always gives the same game, recorded or not.
func play_with(fixture: Fixture, game_seed: int, record := false) -> GameResult:
	var game_luck := RandomNumberGenerator.new()
	game_luck.seed = game_seed
	var rest: Array[int] = [_days_off(fixture.home, fixture.day), _days_off(fixture.away, fixture.day)]
	return GameSim.play(fixture.home, fixture.away, game_rules(fixture), game_luck, record, rest)


## Days since the team last played, up to 2.
func _days_off(team: Team, before: int) -> int:
	for i in range(fixtures.size() - 1, -1, -1):
		if fixtures[i].day < before - 1:
			break
		if fixtures[i].day == before - 1 and fixtures[i].involves(team):
			return 1
	return 2


## Plays every remaining game today, then moves to the next day.
func sim_day() -> void:
	if phase == PRESEASON:
		SeasonCycle.start_season(self)
	var today: Array[Fixture] = []
	for fixture in fixtures:
		if fixture.day == day and fixture.result == null:
			today.append(fixture)
	# Games on the same day don't affect each other, so they can be played at the same time.
	# Their luck is drawn first, in order, so that it doesn't matter which thread is fastest.
	var results: Array[GameResult] = []
	var seeds: Array[int] = []
	for fixture in today:
		results.append(_watched.get(fixture))
		seeds.append(luck.randi())
	_watched.clear()
	var play_one := func(i: int) -> void:
		if results[i] == null:
			results[i] = play_with(today[i], seeds[i])
	if today.size() > 1:
		var work := WorkerThreadPool.add_group_task(play_one, today.size())
		WorkerThreadPool.wait_for_group_task_completion(work)
	elif today.size() == 1:
		play_one.call(0)
	for i in today.size():
		record_result(today[i], results[i])
	day += 1
	for team in teams:
		for player in team.everyone():
			if player.injury_days > 0:
				player.injury_days -= 1
	if phase == SEASON:
		Trades.daily(self)
		if day % 7 == 0:
			Rosters.sign_leftovers(self)
	elif phase == PLAYOFFS:
		playoffs.advance(self)
	Scouting.daily(self)
	if world:
		world.day(self)


## Sims up to, but not including, the given day. Stops when the season or the playoffs are done.
func sim_until(target_day: int) -> void:
	while day < target_day and has_games_left():
		sim_day()


## Adds a finished game to the standings or the playoff series, and to the players' stats.
func record_result(fixture: Fixture, result: GameResult) -> void:
	assert(fixture.result == null, "This game has already been played.")
	fixture.result = result
	var sides: Array[Team] = [fixture.home, fixture.away]
	for side in 2:
		var team := sides[side]
		Lines.remember(team, result.together[side])
		if not fixture.is_playoff():
			_add_to_record(team, result, side)
		for player in team.everyone():
			if result.form.has(player.id):
				player.form = result.form[player.id]
			if result.starts.has(player.id):
				player.starts_in_row = result.starts[player.id]
			if result.box.has(player.id):
				player.add_stats(result.box[player.id], fixture.is_playoff())
	for hurt in result.injuries:
		for team in sides:
			if team.has_player(hurt["player"]):
				Injuries.apply(self, team, hurt)
	if fixture.is_playoff():
		playoffs.record(self, fixture)


func _add_to_record(team: Team, result: GameResult, side: int) -> void:
	team.add_record("gf", result.goals[side])
	team.add_record("ga", result.goals[1 - side])
	if result.winner() == -1:
		team.add_record("t", 1)
	elif result.winner() == side:
		team.add_record("w", 1)
	else:
		team.add_record("l" if result.decided_in == "REG" else "otl", 1)


## Teams sorted by points, then wins, then goal difference.
func standings() -> Array[Team]:
	var sorted: Array[Team] = teams.duplicate()
	sorted.sort_custom(func(a: Team, b: Team) -> bool:
		if a.points(rules) != b.points(rules):
			return a.points(rules) > b.points(rules)
		if a.count("w") != b.count("w"):
			return a.count("w") > b.count("w")
		return a.count("gf") - a.count("ga") > b.count("gf") - b.count("ga"))
	return sorted


func save(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# Full precision and everything in the order it is in, so that a loaded league makes exactly the same decisions.
	file.store_string(JSON.stringify(to_dict(), "", false, true))
	return file.get_error()


## Returns null if the save is missing or unreadable.
static func load_save(path: String) -> League:
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return null
	var version := int((data as Dictionary).get("version", 0))
	if version < 1 or version > SAVE_VERSION:
		return null
	var league := from_dict(data)
	if version == 1:
		LeagueLoader.new().upgrade(league)
	if not (data as Dictionary).has("world"):
		World.add_to_old_league(league)
	return league


func to_dict() -> Dictionary:
	if world:
		world.count_games()
	var team_data: Array = []
	for team in teams:
		team_data.append(team.to_dict())
	var fixture_data: Array = []
	for fixture in fixtures:
		fixture_data.append({
			"day": fixture.day, "home": fixture.home.id, "away": fixture.away.id, "series": fixture.series,
			"result": fixture.result.to_dict() if fixture.result else null,
		})
	var free_agent_data: Array = []
	for player in free_agents:
		free_agent_data.append(player.to_dict())
	var pick_data: Array = []
	for pick in picks:
		pick_data.append(pick.to_dict())
	var bid_data: Array = []
	for bid in bids:
		bid_data.append({"player": (bid["player"] as Player).id, "salary": bid["salary"], "years": bid["years"]})
	var offer_data: Array = []
	for entry in trade_offers:
		offer_data.append({"offer": (entry["offer"] as TradeOffer).to_dict(), "days": entry["days"]})
	return {
		"version": SAVE_VERSION, "name": name, "pack": pack, "start_date": start_date, "rules": rules, "names": names, "odds": odds, "sponsors": sponsors,
		"day": day, "year": year, "phase": phase, "cap_grace_year": cap_grace_year, "user_team": user_team.id if user_team else "",
		"next_player_id": _next_player_id,
		# Stored as text because JSON numbers can't hold every 64-bit integer.
		"rng_seed": str(rng.seed), "rng_state": str(rng.state),
		"teams": team_data, "fixtures": fixture_data, "free_agents": free_agent_data, "picks": pick_data,
		"draft": draft.to_dict() if draft else null, "last_generational": last_generational, "playoffs": playoffs.to_dict() if playoffs else null,
		"market": market, "talent": talent, "overall_scale": overall_scale, "bids": bid_data, "trade_offers": offer_data,
		"history": history, "retired": retired, "news": news, "owner": owner, "scouting_focus": scouting_focus, "scouting_board": scouting_board,
		"world": world.to_dict(self) if world else null,
	}


static func from_dict(data: Dictionary) -> League:
	var league := League.new()
	league.name = str(data["name"])
	league.pack = str(data.get("pack", league.pack))
	league.start_date = str(data["start_date"])
	league.rules = data["rules"]
	league.names = data.get("names", {})
	league.odds = PlayerRandomizer.merged(data.get("odds", {}))
	league.set_sponsors(data.get("sponsors", []))
	league.day = int(data["day"])
	league.year = int(data.get("year", league.start_date.left(4).to_int()))
	league.phase = str(data.get("phase", SEASON))
	league.cap_grace_year = int(data.get("cap_grace_year", 0))
	league._next_player_id = int(data["next_player_id"])
	league.rng.seed = str(data["rng_seed"]).to_int()
	league.rng.state = str(data["rng_state"]).to_int()
	for entry: Dictionary in data["teams"]:
		var team := Team.from_dict(entry)
		for player: Dictionary in entry["players"]:
			team.roster.append(Player.from_dict(player))
		for player: Dictionary in entry.get("reserves", []):
			team.reserves.append(Player.from_dict(player))
		league.teams.append(team)
	for entry: Dictionary in data["fixtures"]:
		var fixture := Fixture.new(int(entry["day"]), league.team_by_id(entry["home"]), league.team_by_id(entry["away"]))
		fixture.series = int(entry.get("series", -1))
		if entry["result"] != null:
			fixture.result = GameResult.from_dict(entry["result"])
		league.fixtures.append(fixture)
	league.user_team = league.team_by_id(str(data["user_team"]))
	for entry: Dictionary in data.get("free_agents", []):
		league.free_agents.append(Player.from_dict(entry))
	for entry: Dictionary in data.get("picks", []):
		league.picks.append(DraftPick.from_dict(entry, league))
	if data.get("draft") != null:
		league.draft = Draft.from_dict(data["draft"], league)
	league.last_generational = int(data.get("last_generational", 0))
	if data.get("playoffs") != null:
		league.playoffs = Playoffs.from_dict(data["playoffs"], league)
	league.market = data.get("market", {})
	league.talent = data.get("talent", {})
	for entry: Dictionary in data.get("bids", []):
		league.bids.append({
			"player": league.player_by_id(int(entry["player"])), "salary": int(entry["salary"]), "years": int(entry["years"])})
	for entry: Dictionary in data.get("trade_offers", []):
		league.trade_offers.append({"offer": TradeOffer.from_dict(entry["offer"], league), "days": int(entry["days"])})
	league.history.assign(data.get("history", []))
	league.retired.assign(data.get("retired", []))
	league.news.assign(data.get("news", []))
	league.owner = data.get("owner", {})
	league.scouting_focus = str(data.get("scouting_focus", ""))
	for key: Variant in data.get("scouting_board", {}):
		league.scouting_board[int(key)] = int(data["scouting_board"][key])
	if data.get("world") != null:
		league.world = World.from_dict(data["world"], league)
	league.overall_scale = data.get("overall_scale", [])
	if league.overall_scale.is_empty():
		TeamLevels.set_scale(league)
	TeamLevels.share_scale(league)
	Coach.fill(league)
	league.find_graphics()
	return league
