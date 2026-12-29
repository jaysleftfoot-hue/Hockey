class_name Team
extends RefCounted
## A club: identity, colours, roster and season record.

const FORWARD_LINES := 4
const DEFENSE_PAIRS := 3
const JERSEYS: Array[String] = ["band", "stripes", "shoulders"]
const BACKUP_GOALIE_CHANCE := 0.3
## How much of a team's strength is its goalie. Five points in goal win about a sixth of what five points for every skater do.
const GOALIE_SHARE := 0.16
const FORWARD_SLOTS: Array[String] = ["LW", "C", "RW"]
const DEFENSE_SLOTS: Array[String] = ["LD", "RD"]

var id := ""
var city := ""
var name := ""
var conference := ""
var division := ""
var primary := Color.WHITE
var secondary := Color.BLACK
## "band", "stripes" or "shoulders"
var jersey := "band"
## The name of a file in rink/arenas, which the league fills in for teams that do not choose.
var arena := ""
## What makes the arena this team's own, laid over the arena's description. See "Arenas" in README.md.
var interior := {}
## The years the team won the championship, oldest first. Each hangs from the roof of its arena.
var titles: Array[int] = []
## The active roster: the players who can be put in the lines.
var roster: Array[Player] = []
## Everyone else under contract: prospects and spare players.
var reserves: Array[Player] = []
## The head coach. Teams of the lower leagues have none.
var coach: Coach
## Money still owed to released players: { name, amount, years }
var dead_cap: Array[Dictionary] = []
## The GM's own lines as player ids: { forwards, defense, goalie, power, kill }, and "jobs" for the lines, see Lines.
## Whatever is missing is picked automatically.
var lines := {}
## How the user wants the team to play. See Tactics. The coach decides about anything that is missing.
var tactics := {}
## Minutes that two players have shared a line or a pair, by both their ids, such as "12/34". See Lines.
var together := {}
## About how often the backup goalie starts. The league sets this from the rule "backup_starts", and to 0 for the playoffs.
var backup_chance := BACKUP_GOALIE_CHANCE
## "contending", "steady" or "rebuilding"
var direction := "steady"
## How good the team was made to be when the league started, or "". Only for choosing a team. See TeamLevels.
var level := ""
## Place in the league by strength, 0 being the best. Decides what its draft picks are worth.
var rank := 0
## What overall goes with what strength in this league. The league shares one with all its teams. See TeamLevels.
var overall_scale: Array = []
## Folders to look in for this team's own pictures, first choice first.
var graphics: Array[String] = []
## The team's own "climate" and "scenery" from league.json, for the opening shot. See README.md.
var place := {}
## w, l, otl, t, gf, ga
var record := {}


func full_name() -> String:
	return city + " " + name


func count(key: String) -> int:
	return int(record.get(key, 0))


func add_record(key: String, amount: int) -> void:
	record[key] = count(key) + amount


func games_played() -> int:
	return count("w") + count("l") + count("otl") + count("t")


func record_text() -> String:
	var ties := "-%d" % count("t") if count("t") > 0 else ""
	return "%d-%d-%d%s" % [count("w"), count("l"), count("otl"), ties]


func points(rules: Dictionary) -> int:
	return count("w") * int(rules["points_win"]) \
		+ count("otl") * int(rules["points_overtime_loss"]) \
		+ count("t") * int(rules["points_tie"])


## What counts against the salary cap: active players, whatever part of a reserve's
## salary is above the relief limit, and what is still owed to released players.
## Expired contracts count for nothing.
func payroll(reserve_relief := 0) -> int:
	var total := 0
	for player in roster:
		if player.contract_years > 0:
			total += player.salary
	for player in reserves:
		if player.contract_years > 0:
			total += maxi(player.salary - reserve_relief, 0)
	for entry in dead_cap:
		total += int(entry["amount"])
	return total


## How good the team is next to the others in its league. Only shown, never used to decide anything.
## Teams of the lower leagues get the average of their players.
func overall() -> int:
	if not overall_scale.is_empty():
		return TeamLevels.overall_for(strength(), overall_scale)
	var total := 0
	for player in roster:
		total += player.overall()
	return roundi(total / maxf(roster.size(), 1.0))


## How good the team is on the ice: its best lineup, goalie included.
func strength() -> float:
	var skaters := 0.0
	for position: String in ["C", "LW", "RW", "D"]:
		var best := _best_at(position)
		var spots := DEFENSE_PAIRS * 2 if position == "D" else FORWARD_LINES
		for i in spots:
			skaters += best[i].overall() if i < best.size() else 40
	var goalies := _best_at("G")
	return skaters / 18.0 * (1.0 - GOALIE_SHARE) + (goalies[0].overall() if not goalies.is_empty() else 40) * GOALIE_SHARE


## Active players and reserves.
func everyone() -> Array[Player]:
	return roster + reserves


func has_player(player: Player) -> bool:
	return player in roster or player in reserves


## Active players at a position, best first.
func depth(position: String) -> Array[Player]:
	return sorted_at(roster, position)


func _best_at(position: String) -> Array[Player]:
	return sorted_at(everyone(), position)


static func sorted_at(players: Array[Player], position: String) -> Array[Player]:
	var found: Array[Player] = []
	for player in players:
		if player.position == position:
			found.append(player)
	found.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
	return found


## The lines for the next game: { forwards: 4 x [LW, C, RW], defense: 3 x [LD, RD], goalie: Player }
## Uses the GM's own lines when there are any. Gaps are filled with the best healthy player left:
## first from the active roster, then the reserves, then someone out of position, and as a last
## resort someone who is hurt, so a game can always be played.
## Without rng the first goalie always starts. `days_off` is how long ago the team last played, see GameSim.play().
func lineup(rng: RandomNumberGenerator = null, days_off := 2) -> Dictionary:
	var by_id := {}
	for player in everyone():
		by_id[player.id] = player
	var used := {}
	var forwards := _saved_unit("forwards", FORWARD_LINES, 3, by_id, used)
	var pairs := _saved_unit("defense", DEFENSE_PAIRS, 2, by_id, used)
	var pools := {}
	for position in Player.POSITIONS:
		pools[position] = _healthy_at(position)
	pools["hurt"] = everyone().filter(func(player: Player) -> bool: return not player.is_goalie() and not player.is_healthy())
	for line: Array in forwards:
		for slot in 3:
			if line[slot] == null:
				line[slot] = _next_free(pools, FORWARD_SLOTS[slot], used)
	_fill_pairs(pairs, pools, used)
	if not lines.has("forwards"):
		Lines.arrange(forwards, together)
	if not lines.has("defense"):
		Lines.arrange(pairs, together)

	var goalies: Array[Player] = pools["G"]
	if goalies.is_empty():
		goalies = _best_at("G")
	var goalie := goalies[0]
	var chosen: Player = by_id.get(int(lines.get("goalie", 0)))
	if chosen and chosen in goalies:
		goalies.erase(chosen)
		goalies.push_front(chosen)
		goalie = chosen
	if goalies.size() > 1 and rng and rng.randf() < _backup_odds(goalies[0], goalies[1], days_off):
		goalie = goalies[1]
	return {"forwards": forwards, "defense": pairs, "goalie": goalie}


## How likely the coach is to give the starter tonight off: seldom right after a rest, often after a long run of games and
## nearly always when he played yesterday. A good backup gets more games than a poor one.
func _backup_odds(starter: Player, backup: Player, days_off: int) -> float:
	var gap := starter.overall() - backup.overall()
	var odds := backup_chance * clampf(1.4 - gap * 0.04, 0.6, 1.4)
	if starter.starts_in_row == 0:
		return odds * 0.3
	if days_off <= 1:
		return minf(odds * 3.2, 0.95)
	return minf(odds * (0.8 + 0.12 * starter.starts_in_row), 0.95)


## Fills the empty places on defense with the best players left. Among players of about the same
## ability, those whose shot suits the side go first. Nobody loses his place in the lineup over it.
static func _fill_pairs(pairs: Array, pools: Dictionary, used: Dictionary) -> void:
	var chosen: Array[Player] = []
	for pair: Array in pairs:
		for slot in 2:
			if pair[slot] == null:
				var player := _next_free(pools, "D", used)
				if player:
					chosen.append(player)
	for pair: Array in pairs:
		for slot in 2:
			if pair[slot] != null or chosen.is_empty():
				continue
			var pick := chosen[0]
			for player in chosen:
				if player.overall() >= chosen[0].overall() - Handedness.CLOSE_IN_ABILITY and not Handedness.is_off_side(player, DEFENSE_SLOTS[slot]):
					pick = player
					break
			pair[slot] = pick
			chosen.erase(pick)
		if pair[0] and pair[1] and Handedness.is_off_side(pair[0], "LD") and Handedness.is_off_side(pair[1], "RD"):
			pair.reverse()


## True when a defenseman would fill a side the team has too few natural players for.
func is_short_of_hand(player: Player) -> bool:
	if player.position != "D":
		return false
	var count := 0
	for other in roster:
		if other != player and other.position == "D" and other.shoots == player.shoots:
			count += 1
	return count < DEFENSE_PAIRS


func _healthy_at(position: String) -> Array[Player]:
	var found: Array[Player] = []
	for player in depth(position) + sorted_at(reserves, position):
		if player.is_healthy():
			found.append(player)
	return found


## The GM's own lines, with null where the player is hurt or gone.
func _saved_unit(kind: String, count: int, width: int, by_id: Dictionary, used: Dictionary) -> Array:
	var saved: Array = lines.get(kind, [])
	var unit: Array = []
	for i in count:
		var row: Array = []
		for slot in width:
			var player: Player = by_id.get(int(saved[i][slot])) if i < saved.size() else null
			if player and player.is_healthy() and player in roster and not used.has(player.id):
				used[player.id] = true
				row.append(player)
			else:
				row.append(null)
		unit.append(row)
	return unit


static func _next_free(pools: Dictionary, position: String, used: Dictionary) -> Player:
	var order: Array[String] = [position]
	order.append_array(["C", "LW", "RW", "D"])
	for option in order:
		for player: Player in pools[option]:
			if not used.has(player.id):
				used[player.id] = true
				return player
	for player: Player in pools["hurt"]:
		if not used.has(player.id):
			used[player.id] = true
			return player
	return null


func to_dict() -> Dictionary:
	var players: Array = []
	for player in roster:
		players.append(player.to_dict())
	var reserve_players: Array = []
	for player in reserves:
		reserve_players.append(player.to_dict())
	return {
		"id": id, "city": city, "name": name, "conference": conference, "division": division,
		"primary": primary.to_html(false), "secondary": secondary.to_html(false), "jersey": jersey, "arena": arena, "interior": interior, "titles": titles,
		"climate": place.get("climate"), "scenery": place.get("scenery"),
		"record": record.duplicate(), "players": players, "reserves": reserve_players,
		"dead_cap": dead_cap, "lines": lines, "tactics": tactics, "together": together, "direction": direction, "rank": rank, "backup_chance": backup_chance,
		"coach": coach.to_dict() if coach else null,
	}


## Reads everything except the players, which are added by whoever is loading them.
static func from_dict(data: Dictionary) -> Team:
	var team := Team.new()
	team.id = str(data.get("id", ""))
	team.city = str(data.get("city", ""))
	team.name = str(data.get("name", ""))
	team.conference = str(data.get("conference", ""))
	team.division = str(data.get("division", ""))
	team.primary = Color.from_string(str(data.get("primary", "")), Color.STEEL_BLUE)
	team.secondary = Color.from_string(str(data.get("secondary", "")), Color.WHITE)
	# Teams that do not choose a jersey style still get a consistent one.
	team.jersey = str(data.get("jersey", JERSEYS[hash(team.id) % JERSEYS.size()]))
	if not team.jersey in JERSEYS:
		team.jersey = JERSEYS[0]
	team.arena = str(data.get("arena", ""))
	team.interior = data.get("interior", {}) if data.get("interior", {}) is Dictionary else {}
	for year: Variant in (data.get("titles", []) if data.get("titles", []) is Array else []):
		if year is float or year is int:
			team.titles.append(int(year))
	team.place = {"climate": data.get("climate"), "scenery": data.get("scenery")}
	team.record = (data.get("record", {}) as Dictionary).duplicate()
	team.dead_cap.assign(data.get("dead_cap", []))
	team.coach = Coach.from_dict(data.get("coach"))
	team.lines = data.get("lines", {})
	team.tactics = data.get("tactics", {}) if data.get("tactics", {}) is Dictionary else {}
	team.together = (data.get("together", {}) as Dictionary).duplicate()
	team.direction = str(data.get("direction", "steady"))
	team.rank = int(data.get("rank", 0))
	team.backup_chance = float(data.get("backup_chance", BACKUP_GOALIE_CHANCE))
	return team
