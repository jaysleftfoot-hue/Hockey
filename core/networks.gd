class_name Networks
extends RefCounted
## The TV networks that show a league's games, and which of them shows which game.
## They come from networks.json in the league pack. Each is a set of named values:
##   id, name, short, slogan
##   role      "regional", "prime_time" or "playoffs"
##   design    the score graphic, one of DESIGNS. A playoff network can have a list, from the first round to the final
##   mark      the logo, one of MARKS, or nothing for the short name. A picture can replace it, see NetworkMark
##   colors    main (behind the mark), dark, accent and ink
##   lower_third   the graphic with names near the bottom, also one of DESIGNS or a list. Without it, the one of the score graphic
##   lower_third_colors   colors for it that differ from the others
##   teams     whose home games it shows, for regional networks. Teams nobody lists are shared out evenly
##   event, final   what a playoff network calls the playoffs and the last round
## Nothing here uses the league's luck or changes the league.

const FILE := "networks.json"
const HOME := "res://leagues/default"
const ROLES: Array[String] = ["regional", "prime_time", "playoffs"]
const DESIGNS: Array[String] = ["wedge", "pill", "tiles", "ribbon", "stack", "ring", "bsn_slate", "bsn_rail", "bsn_crest", "bsn_crown"]
const MARKS: Array[String] = ["faux", "xyz", "csb", "nbd", "yapn", "boom", "bsn"]
const COLORS := {"main": "#1c2a44", "dark": "#0d1420", "accent": "#ffc629", "ink": "#ffffff"}
const PRIME_TIME_PER_WEEK := 4
const WEEK := 7
## Only used if even the game's own file can't be read.
const SPARE := {"id": "tv", "name": "Hockey TV", "short": "TV", "role": "regional", "design": "pill"}

## The network showing the match on screen: name, short, slogan and colors (as Colors). For anything drawn over the
## match. NetworkMark.of(Networks.on_air, height) gives its logo.
static var on_air := complete(SPARE)


# --- Reading the file ---

## What is wrong with a pack's networks, or "". `teams` are the entries of league.json. No file is fine.
static func problem_in(pack: String, teams: Array) -> String:
	var path := pack.path_join(FILE)
	if not FileAccess.file_exists(path):
		return ""
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return "%s, line %d: %s" % [FILE, json.get_error_line() + 1, json.get_error_message()]
	var ids: Array[String] = []
	for team: Dictionary in teams:
		ids.append(str(team["id"]))
	return problem(json.data, ids)


## What is wrong with the contents of networks.json, or "". Without `teams`, any team id is accepted.
static func problem(data: Variant, teams: Array[String] = []) -> String:
	if not data is Dictionary or not (data as Dictionary).get("networks", []) is Array:
		return "networks.json needs a \"networks\" list."
	var weekly: Variant = data.get("prime_time_per_week", PRIME_TIME_PER_WEEK)
	if not (weekly is float or weekly is int) or weekly < 0 or weekly > 50:
		return "networks.json: \"prime_time_per_week\" must be a number from 0 to 50."
	var ids := {}
	var shown := {}
	var list: Array = data.get("networks", [])
	for i in list.size():
		if not list[i] is Dictionary:
			return "networks.json: network %d must be a set of named values." % (i + 1)
		var network: Dictionary = list[i]
		var id := str(network.get("id", ""))
		if not id.is_valid_filename():
			return "networks.json: network %d needs an \"id\" of plain letters." % (i + 1)
		var where := "networks.json, \"%s\": " % id
		if ids.has(id):
			return where + "two networks share this id."
		ids[id] = true
		var wrong := _entry_problem(network)
		if wrong != "":
			return where + wrong
		for team: Variant in network.get("teams", []):
			if not teams.is_empty() and not str(team) in teams:
				return where + "no team has the id \"%s\"." % team
			if shown.has(str(team)):
				return where + "%s is already on \"%s\"." % [team, shown[str(team)]]
			shown[str(team)] = id
	return ""


static func _entry_problem(network: Dictionary) -> String:
	if str(network.get("name", "")).strip_edges() == "":
		return "it needs a \"name\"."
	if not str(network.get("role", "")) in ROLES:
		return "\"role\" must be regional, prime_time or playoffs."
	var designs: Array = _designs(network)
	if designs.is_empty():
		return "\"design\" can't be an empty list."
	for design: Variant in designs:
		if not str(design) in DESIGNS:
			return "there is no design called \"%s\". Use one of: %s." % [design, ", ".join(DESIGNS)]
	if network.has("mark") and not str(network["mark"]) in MARKS:
		return "there is no mark called \"%s\". Use one of: %s, or leave it out." % [network["mark"], ", ".join(MARKS)]
	for design: Variant in _lower_thirds(network):
		if not str(design) in DESIGNS:
			return "there is no lower third called \"%s\". Use one of: %s." % [design, ", ".join(DESIGNS)]
	for colors: String in ["colors", "lower_third_colors"]:
		if not network.get(colors, {}) is Dictionary:
			return "\"%s\" must be a set of named colors." % colors
		for key: Variant in network.get(colors, {}):
			if not COLORS.has(key):
				return "\"%s\" can have main, dark, accent and ink, not \"%s\"." % [colors, key]
			if not network[colors][key] is String or not Color.html_is_valid(network[colors][key]):
				return "color \"%s\" must be like \"#0b3d6e\"." % key
	if not network.get("teams", []) is Array:
		return "\"teams\" must be a list of team ids."
	return ""


static func _designs(network: Dictionary) -> Array:
	var design: Variant = network.get("design", "pill")
	return design if design is Array else [design]


static func _lower_thirds(network: Dictionary) -> Array:
	var chosen: Variant = network.get("lower_third", [])
	return chosen if chosen is Array else [chosen]


## Fills in what a network leaves out, and turns its colors into Colors.
static func complete(network: Dictionary) -> Dictionary:
	var done := network.duplicate(true)
	done["short"] = str(network.get("short", str(network["name"]).left(5))).to_upper()
	done["slogan"] = str(network.get("slogan", ""))
	done["mark"] = str(network.get("mark", ""))
	done["design"] = _designs(network)
	done["teams"] = network.get("teams", [])
	done["event"] = str(network.get("event", "Playoffs"))
	done["final"] = str(network.get("final", "Final"))
	done["pictures"] = []
	var colors := {}
	for key: String in COLORS:
		colors[key] = Color(str((network.get("colors", {}) as Dictionary).get(key, COLORS[key])))
	done["colors"] = colors
	done["lower_third"] = _lower_thirds(network)
	done["lower_third_colors"] = {}
	for key: String in network.get("lower_third_colors", {}):
		done["lower_third_colors"][key] = Color(str(network["lower_third_colors"][key]))
	return done


## A pack's networks by role, with the number of prime time games: { regional, prime_time, playoffs, per_week }.
## A role that the pack leaves out keeps the game's own networks.
static func read(pack: String) -> Dictionary:
	var found := {"regional": [], "prime_time": [], "playoffs": [], "per_week": PRIME_TIME_PER_WEEK}
	var counted := false
	for folder: String in [pack, HOME]:
		var path := folder.path_join(FILE)
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var wrong := problem(data)
		if wrong != "":
			push_warning("%s The game's own networks are used." % wrong)
			continue
		if not counted:
			found["per_week"] = int(data.get("prime_time_per_week", PRIME_TIME_PER_WEEK))
			counted = true
		for role in ROLES:
			if (found[role] as Array).is_empty():
				for entry: Dictionary in data.get("networks", []):
					if entry["role"] == role:
						var network := complete(entry)
						network["pictures"] = [League.own_graphics_folder(pack).path_join("networks"), pack.path_join("graphics/networks")]
						found[role].append(network)
	return found


# --- Who shows what ---

## Everything the TV graphics need to know about a game: { network, design }, and in the playoffs also
## { round (its name), is_final, game (number), best_of, teams ([high, low]), wins }.
static func plan(league: League, fixture: Fixture) -> Dictionary:
	var networks := read(league.pack)
	if fixture.is_playoff() and league.playoffs:
		return _playoff_plan(league.playoffs, fixture, networks)
	var network: Dictionary = prime_time(league, fixture.day / WEEK, networks).get(fixture, {})
	if network.is_empty():
		network = regional(league.teams, networks["regional"]).get(fixture.home.id, complete(SPARE))
	return {"network": network, "design": network["design"][0]}


## For a match that belongs to no league: the first regional network of the game's own.
static func usual() -> Dictionary:
	var networks: Array = read(HOME)["regional"]
	var network: Dictionary = networks[0] if networks else complete(SPARE)
	return {"network": network, "design": network["design"][0]}


static func _playoff_plan(playoffs: Playoffs, fixture: Fixture, networks: Dictionary) -> Dictionary:
	var network: Dictionary = networks["playoffs"][0] if networks["playoffs"] else complete(SPARE)
	var index := playoffs.rounds.size() - 1
	var series: Playoffs.Series = playoffs.rounds[index][fixture.series]
	return {
		"network": network, "design": design_for_round(network["design"], index, playoffs.round_count()),
		"round": playoffs.round_name(index), "is_final": index == playoffs.round_count() - 1,
		"game": series.wins[0] + series.wins[1] + 1, "best_of": series.best_of, "teams": [series.high, series.low], "wins": series.wins.duplicate(),
	}


## The final always has the last design. A league with fewer rounds leaves out the first ones, and one with more
## repeats the first.
static func design_for_round(designs: Array, index: int, rounds: int) -> String:
	return designs[clampi(designs.size() - rounds + index, 0, designs.size() - 1)]


## The network of every team's home games, by team id. Teams that no network asks for go to the ones with the fewest, in
## the order of the league, so that every division sees all of them.
static func regional(teams: Array[Team], networks: Array) -> Dictionary:
	var shown := {}
	if networks.is_empty():
		return shown
	var counts: Array[int] = []
	for network: Dictionary in networks:
		counts.append(0)
		for id: Variant in network["teams"]:
			shown[str(id)] = network
	for team in teams:
		if shown.has(team.id):
			counts[networks.find(shown[team.id])] += 1
	for team in teams:
		if not shown.has(team.id):
			var least := counts.find(counts.min())
			shown[team.id] = networks[least]
			counts[least] += 1
	return shown


## The week's prime time games: Fixture -> network. Good teams, close in the standings, and division rivals come first, and
## no team is on twice. Only results from before the week count, so the choice stays the same all week and after loading.
static func prime_time(league: League, week: int, networks: Dictionary) -> Dictionary:
	var picked := {}
	var stations: Array = networks["prime_time"]
	if stations.is_empty() or int(networks["per_week"]) <= 0:
		return picked
	var records := {}
	for team in league.teams:
		# Starts everyone at even, so that the first few games don't decide everything.
		records[team] = [2.5, 5.0]
	var choices: Array[Array] = []
	for i in league.fixtures.size():
		var fixture := league.fixtures[i]
		if fixture.is_playoff():
			continue
		if fixture.day < week * WEEK and fixture.result:
			for side in 2:
				var record: Array = records[fixture.home if side == 0 else fixture.away]
				var winner := fixture.result.winner()
				record[0] += 1.0 if winner == side else (0.5 if winner == -1 or fixture.result.decided_in != "REG" else 0.0)
				record[1] += 1.0
		elif fixture.day / WEEK == week:
			choices.append([0.0, i, fixture])
	for choice in choices:
		choice[0] = _appeal(league, choice[2], records)
	choices.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var busy := {}
	var counts: Array[int] = []
	counts.resize(stations.size())
	for choice in choices:
		var fixture: Fixture = choice[2]
		var tonight: Array = busy.get_or_add(fixture.day, [])
		if busy.has(fixture.home) or busy.has(fixture.away) or tonight.size() == stations.size():
			continue
		var station := -1
		for i in stations.size():
			if not i in tonight and (station < 0 or counts[i] < counts[station]):
				station = i
		tonight.append(station)
		counts[station] += 1
		busy[fixture.home] = true
		busy[fixture.away] = true
		picked[fixture] = stations[station]
		if picked.size() == int(networks["per_week"]):
			break
	return picked


static func _appeal(league: League, fixture: Fixture, records: Dictionary) -> float:
	var home: float = records[fixture.home][0] / records[fixture.home][1]
	var away: float = records[fixture.away][0] / records[fixture.away][1]
	var rivals := fixture.home.division != "" and fixture.home.division == fixture.away.division and fixture.home.conference == fixture.away.conference
	var name := "%s/%d/%d/%s/%s" % [league.rng.seed, league.year, fixture.day, fixture.home.id, fixture.away.id]
	return home + away - absf(home - away) * 0.8 + (0.2 if rivals else 0.0) + (hash(name) & 0xffff) / 65535.0 * 0.2


# --- Words ---

## Such as "PHI leads 2-1", "Series tied 1-1" or "PHI wins 4-2". `winner` is who has just won this game, if it is over.
static func series_text(shown: Dictionary, winner: Team = null) -> String:
	if not shown.has("wins") or int(shown["best_of"]) < 2:
		return ""
	var wins: Array = (shown["wins"] as Array).duplicate()
	if winner:
		wins[(shown["teams"] as Array).find(winner)] += 1
	if wins[0] == wins[1]:
		return "Series tied %d-%d" % wins if wins[0] > 0 else "Best of %d" % shown["best_of"]
	var ahead: Team = shown["teams"][0 if wins[0] > wins[1] else 1]
	return "%s %s %d-%d" % [ahead.id, "wins" if wins.max() > int(shown["best_of"]) / 2 else "leads", wins.max(), wins.min()]


## What the round is called on TV, such as "BonCup Final" or "First round".
static func round_text(shown: Dictionary) -> String:
	if not shown.has("round"):
		return ""
	return shown["network"]["final"] if shown["is_final"] else shown["round"]


## The line under the logo before a game, such as "BonCup Playoffs, First round, Game 4".
static func show_name(shown: Dictionary) -> String:
	var network: Dictionary = shown["network"]
	if not shown.has("round"):
		return str(network["slogan"]) if network["slogan"] != "" else str(network["name"])
	var words := [network["final"]] if shown["is_final"] else [network["event"], shown["round"]]
	if int(shown["best_of"]) > 1:
		words.append("Game %d" % shown["game"])
	return "  •  ".join(words)
