class_name RosterFile
extends RefCounted
## Reads rosters from a .csv or .json file and writes them to .csv. Only ever reads text: nothing in
## the file is run or loaded as a resource. Mistakes in single rows are listed and skipped or replaced
## with defaults, so that one bad row does not spoil the rest.

const MAX_BYTES := 3_000_000
const MAX_PLAYERS := 5000
const MAX_NAME_LENGTH := 30
const COLUMNS: Array[String] = [
	"team", "squad", "first_name", "last_name", "position", "shoots_catches", "age", "number", "potential", "salary", "contract_years",
]
## Other names people use for the columns. Compared in lower case without spaces or punctuation.
const COLUMN_NAMES := {
	"team": ["team", "teamid", "teamname", "club"],
	"squad": ["squad", "roster", "status", "level"],
	"first_name": ["firstname", "first", "givenname", "forename"],
	"last_name": ["lastname", "last", "surname", "familyname"],
	"name": ["name", "player", "playername", "fullname"],
	"position": ["position", "pos"],
	"shoots": ["shoots", "shot", "shootinghand"], "catches": ["catches", "glove"],
	"shoots_catches": ["shootscatches", "sc", "hand", "handedness"],
	"age": ["age"],
	"number": ["number", "no", "num", "jersey", "jerseynumber", "shirtnumber"],
	"potential": ["potential", "pot"],
	"salary": ["salary", "caphit", "aav", "pay", "wage"],
	"contract_years": ["contractyears", "years", "yearsleft", "contract", "contractlength", "term"],
	"overall": ["overall", "ovr", "rating"],
	"skating": ["skating", "speed"], "shooting": ["shooting"], "passing": ["passing", "pass"],
	"puck_handling": ["puckhandling", "stickhandling", "puckskills", "hands"], "checking": ["checking", "hitting", "physical"],
	"defense": ["defense", "defence", "defending"], "faceoffs": ["faceoffs", "faceoff"],
	"reflexes": ["reflexes", "reflex"], "positioning": ["positioning"], "rebounds": ["rebounds", "rebound", "reboundcontrol"],
}
const POSITION_NAMES := {
	"C": ["c", "center", "centre", "f", "forward"],
	"LW": ["lw", "l", "w", "leftwing", "leftwinger", "wing", "winger"],
	"RW": ["rw", "r", "rightwing", "rightwinger"],
	"D": ["d", "ld", "rd", "lhd", "rhd", "defense", "defence", "defenseman", "defenceman", "defender", "leftdefense", "rightdefense"],
	"G": ["g", "gk", "goalie", "goaltender", "goalkeeper"],
}
## Put before the names of tendencies, so that "style_physical" is not taken for a rating.
const STYLE := "style_"
## And before the parts of hockey sense. What goes in front of the names in each section of PlayerRandomizer.
const SENSE := "sense_"
const BEFORE := {"looks": "", "gear": "", "tendencies": STYLE, "sense": SENSE}

## Team as written in the file -> { "players": [...], "reserves": [...] } in the league.json format.
var squads := {}
## What went wrong, one line each, with the row number.
var problems: Array[String] = []
## Set when nothing could be read at all.
var error := ""

var _seen := {}
var _numbers := {}
var _count := 0


static func read(path: String) -> RosterFile:
	var file := RosterFile.new()
	var extension := path.get_extension().to_lower()
	if not extension in ["csv", "json"]:
		file.error = "Choose a .csv or .json file. From a spreadsheet, use Save As and pick CSV."
		return file
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		file.error = "The file could not be opened: %s." % error_string(FileAccess.get_open_error())
		return file
	if handle.get_length() > MAX_BYTES:
		file.error = "The file is too big (%.1f MB). Rosters can be up to %d MB." % [handle.get_length() / 1_000_000.0, MAX_BYTES / 1_000_000]
		return file
	var text := _decode(handle.get_buffer(handle.get_length()))
	if text.strip_edges() == "":
		file.error = "The file is empty."
	elif extension == "csv":
		file._read_csv(text)
	else:
		file._read_json(text)
	if file.error == "" and file._count == 0:
		file.error = "No players could be read from the file."
	return file


func player_count() -> int:
	return _count


# --- Reading ---

## Spreadsheets save as UTF-8, UTF-16 or the computer's old code page.
static func _decode(bytes: PackedByteArray) -> String:
	if bytes.size() >= 2 and ((bytes[0] == 0xFF and bytes[1] == 0xFE) or (bytes[0] == 0xFE and bytes[1] == 0xFF)):
		return bytes.get_string_from_utf16().trim_prefix("\uFEFF")
	if _is_utf8(bytes):
		return bytes.get_string_from_utf8().trim_prefix("\uFEFF")
	return bytes.get_string_from_multibyte_char()


static func _is_utf8(bytes: PackedByteArray) -> bool:
	var following := 0
	for byte in bytes:
		if following > 0:
			if byte & 0xC0 != 0x80:
				return false
			following -= 1
		elif byte >= 0x80:
			if byte & 0xE0 == 0xC0:
				following = 1
			elif byte & 0xF0 == 0xE0:
				following = 2
			elif byte & 0xF8 == 0xF0:
				following = 3
			else:
				return false
	return following == 0


func _read_csv(text: String) -> void:
	var rows := _split_csv(text)
	var header_row := 0
	while header_row < rows.size() and "".join(rows[header_row]).strip_edges() == "":
		header_row += 1
	var keys: Array[String] = []
	var unknown: Array[String] = []
	for title: String in rows[header_row]:
		var key := _column_key(title)
		if key == "" and title.strip_edges() != "":
			unknown.append(title.strip_edges().left(MAX_NAME_LENGTH))
		keys.append("" if key in keys else key)
	for needed: String in ["team", "position"]:
		if not needed in keys:
			error = "There is no \"%s\" column. The first row has to hold the column names." % needed
			return
	if not "name" in keys and not "last_name" in keys:
		error = "There is no \"name\" column. Use \"name\", or \"first_name\" and \"last_name\"."
		return
	if not unknown.is_empty():
		problems.append("These columns are not used: %s." % ", ".join(unknown))
	for i in range(header_row + 1, rows.size()):
		var row: Array = rows[i]
		if "".join(row).strip_edges() == "":
			continue
		var values := {}
		for column in mini(row.size(), keys.size()):
			if keys[column] != "":
				values[keys[column]] = row[column]
		if not _add_player(values, "Row %d" % (i + 1)):
			return


static func _column_key(title: String) -> String:
	var plain := simplify(title)
	if title.strip_edges() == "#":
		return "number"
	for key: String in COLUMN_NAMES:
		if plain in COLUMN_NAMES[key]:
			return key
	for key in _detail_columns():
		if plain == simplify(key):
			return key
	return ""


## The columns for looks, gear, tendencies and hockey sense.
static func _detail_columns() -> Array[String]:
	var columns: Array[String] = []
	columns.assign(PlayerRandomizer.LOOKS.keys() + PlayerRandomizer.GEAR.keys())
	for key: String in Tendencies.ALL:
		columns.append(STYLE + key)
	for key: String in Sense.ALL:
		columns.append(SENSE + key)
	return columns


## Lower case letters and digits only, so that "First Name" and "first_name" are the same.
static func simplify(text: String) -> String:
	var plain := ""
	for character in text.to_lower():
		if character.is_valid_int() or character.to_upper() != character:
			plain += character
	return plain


## Splits a file into rows of cells. Cells in quotes can hold separators, line breaks and "" for a quote.
static func _split_csv(text: String) -> Array:
	var lines := text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var separator := ""
	if lines[0].strip_edges().to_lower().begins_with("sep=") and lines[0].length() > 4:
		separator = lines[0][4]
		lines[0] = ""
	else:
		var most := -1
		var titles := lines[0]
		for line in lines:
			if line.strip_edges() != "":
				titles = line
				break
		for option: String in [",", ";", "\t"]:
			if titles.count(option) > most:
				most = titles.count(option)
				separator = option
	var rows: Array = []
	var i := 0
	while i < lines.size():
		var line := lines[i]
		i += 1
		if not "\"" in line:
			rows.append(Array(line.split(separator)))
			continue
		# An odd number of quotes means the cell goes on in the next line.
		while line.count("\"") % 2 == 1 and i < lines.size():
			line += "\n" + lines[i]
			i += 1
		rows.append(_split_quoted(line, separator))
	return rows


static func _split_quoted(line: String, separator: String) -> Array:
	var cells: Array = []
	var cell := ""
	var quoted := false
	var i := 0
	while i < line.length():
		var character := line[i]
		if quoted:
			if character != "\"":
				cell += character
			elif i + 1 < line.length() and line[i + 1] == "\"":
				cell += "\""
				i += 1
			else:
				quoted = false
		elif character == "\"":
			quoted = true
		elif character == separator:
			cells.append(cell)
			cell = ""
		else:
			cell += character
		i += 1
	cells.append(cell)
	return cells


## Accepts a whole league.json, a set of teams, or a list of players that each name their team.
func _read_json(text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK:
		error = "The file is not valid JSON. Line %d: %s." % [json.get_error_line() + 1, json.get_error_message()]
		return
	var data: Variant = json.data
	if data is Dictionary and (data as Dictionary).get("teams") is Array:
		for team: Variant in data["teams"]:
			if team is Dictionary:
				var team_name := str((team as Dictionary).get("id", (team as Dictionary).get("name", "")))
				if not _read_json_team(team_name, team):
					return
	elif data is Dictionary and (data as Dictionary).get("players") is Array:
		_read_json_list("", "", data["players"])
	elif data is Dictionary:
		for team_name: String in data:
			var team: Variant = data[team_name]
			if team is Array:
				team = {"players": team}
			if not team is Dictionary:
				problems.append("%s should be a list of players." % team_name)
			elif not _read_json_team(team_name, team):
				return
	elif data is Array:
		_read_json_list("", "", data)
	else:
		error = "The file should list players by team, like league.json does."


func _read_json_team(team_name: String, team: Dictionary) -> bool:
	for list: String in ["players", "reserves"]:
		if team.get(list, []) is Array:
			if not _read_json_list(team_name, "reserves" if list == "reserves" else "", team.get(list, [])):
				return false
		else:
			problems.append("%s: \"%s\" should be a list." % [team_name, list])
	return true


func _read_json_list(team_name: String, squad: String, players: Array) -> bool:
	for i in players.size():
		var place := "%splayer %d" % [team_name + ", " if team_name != "" else "", i + 1]
		if not players[i] is Dictionary:
			problems.append("%s: should be a set of named values." % place)
			continue
		var values := {}
		var entry: Dictionary = players[i]
		var ratings: Dictionary = entry["ratings"] if entry.get("ratings") is Dictionary else {}
		for source: Dictionary in [entry, ratings]:
			for title: String in source:
				var key := _column_key(title)
				if key != "" and not source[title] is Dictionary and not source[title] is Array and source[title] != null:
					values[key] = str(source[title])
		for section in PlayerRandomizer.SECTIONS:
			if entry.get(section) is Dictionary:
				for key: String in entry[section]:
					values[BEFORE[section] + key] = str(entry[section][key])
		if team_name != "":
			values["team"] = team_name
		if squad != "":
			values["squad"] = squad
		if not _add_player(values, place.left(1).to_upper() + place.substr(1)):
			return false
	return true


## Turns one row of text into a player in the league.json format. False when the file has too many.
func _add_player(values: Dictionary, place: String) -> bool:
	var player := {}
	_read_name(values, player)
	var full_name := (str(player["first_name"]) + " " + str(player["last_name"])).strip_edges()
	if full_name == "":
		problems.append("%s: skipped, because there is no name." % place)
		return true
	var team := str(values.get("team", "")).strip_edges().left(MAX_NAME_LENGTH * 2)
	if team == "":
		problems.append("%s: %s was skipped, because there is no team." % [place, full_name])
		return true
	var written := str(values.get("position", ""))
	for position: String in POSITION_NAMES:
		if simplify(written.replace("/", ",").get_slice(",", 0)) in POSITION_NAMES[position]:
			player["position"] = position
	if not player.has("position"):
		problems.append("%s: %s was skipped, because the position \"%s\" isn't one of C, LW, RW, D or G." % [place, full_name, written.strip_edges().left(20)])
		return true
	_read_hand(values, player, "%s (%s)" % [place, full_name])
	for key: String in LeagueLoader.PLAYER_LIMITS:
		_read_number(values, key, LeagueLoader.PLAYER_LIMITS[key], player, "%s (%s)" % [place, full_name])
	var ratings := {}
	var given := {}
	_read_number(values, "overall", [1, 99], given, "%s (%s)" % [place, full_name])
	for key: String in Player.GOALIE_RATINGS if player["position"] == "G" else Player.SKATER_RATINGS:
		if given.has("overall"):
			ratings[key] = given["overall"]
		_read_number(values, key, [1, 99], ratings, "%s (%s)" % [place, full_name])
	player["ratings"] = ratings
	_read_details(values, player, "%s (%s)" % [place, full_name])

	var without_number := player.duplicate()
	without_number.erase("number")
	var same := JSON.stringify(without_number)
	if _seen.has(same):
		problems.append("%s: %s was skipped, because he is already in %s." % [place, full_name, str(_seen[same]).to_lower()])
		return true
	_seen[same] = place
	if player.has("number"):
		var number_key := "%s/%d" % [simplify(team), player["number"]]
		if _numbers.has(number_key):
			problems.append("%s: number %d is already used by %s, so %s gets another one." % [place, player["number"], _numbers[number_key], full_name])
			player.erase("number")
		else:
			_numbers[number_key] = full_name
	if _count >= MAX_PLAYERS:
		error = "The file has more than %d players." % MAX_PLAYERS
		return false
	if not squads.has(team):
		squads[team] = {"players": [], "reserves": []}
	var squad := simplify(str(values.get("squad", "")))
	(squads[team]["reserves" if squad in ["reserves", "reserve", "prospect", "prospects", "minors", "minor"] else "players"] as Array).append(player)
	_count += 1
	return true


## Reads his looks, gear, tendencies and hockey sense. What is missing or wrong is made up for him later.
func _read_details(values: Dictionary, player: Dictionary, place: String) -> void:
	for section in PlayerRandomizer.SECTIONS:
		var given := {}
		for key in PlayerRandomizer.fields_at(section, player["position"]):
			var column: String = BEFORE[section] + key
			var text := str(values.get(column, "")).strip_edges().to_lower()
			if text == "":
				continue
			var number := _parse_number(text)
			var value: Variant = text if is_nan(number) else roundi(number)
			var problem := PlayerRandomizer.value_problem(section, key, value)
			if problem == "":
				given[key] = value
			else:
				problems.append("%s: %s One is chosen for him instead." % [place, problem])
		if not given.is_empty():
			player[section] = given


## "shoots" is the stick side, "catches" the glove hand, and "shoots_catches" whichever listings show.
func _read_hand(values: Dictionary, player: Dictionary, place: String) -> void:
	for key: String in ["shoots", "catches", "shoots_catches"]:
		var text := str(values.get(key, "")).strip_edges()
		if text == "":
			continue
		var hand := {"l": "L", "left": "L", "r": "R", "right": "R"}.get(text.to_lower(), "") as String
		if hand == "":
			problems.append("%s: \"%s\" isn't a hand. Use L or R. One is chosen for him instead." % [place, text.left(20)])
			continue
		if key == "catches" or (key == "shoots_catches" and player["position"] == "G"):
			hand = "L" if hand == "R" else "R"
		player["shoots"] = hand


static func _read_name(values: Dictionary, player: Dictionary) -> void:
	var first := _clean_name(str(values.get("first_name", "")))
	var last := _clean_name(str(values.get("last_name", "")))
	if values.has("name") and last == "":
		var whole := str(values["name"])
		if "," in whole:
			last = _clean_name(whole.get_slice(",", 0))
			first = _clean_name(whole.get_slice(",", 1))
		else:
			whole = _clean_name(whole)
			var space := whole.find(" ")
			first = whole.left(space) if space > 0 else ""
			last = whole.substr(space + 1)
	player["first_name"] = first
	player["last_name"] = last


## Keeps names to one short line. The symbols that start a spreadsheet formula are dropped from the front.
static func _clean_name(text: String) -> String:
	return text.strip_escapes().strip_edges().lstrip("=+-@").strip_edges().left(MAX_NAME_LENGTH)


func _read_number(values: Dictionary, key: String, limits: Array, target: Dictionary, place: String) -> void:
	var text := str(values.get(key, "")).strip_edges()
	if text == "":
		return
	var number := _parse_number(text)
	var problem := "\"%s\" isn't a number" % text.left(20) if is_nan(number) else LeagueLoader.number_problem({key: number}, key, limits).trim_suffix(".")
	if problem != "":
		problems.append("%s: %s, so the default is used instead." % [place, problem if not is_nan(number) else "%s %s" % [key.replace("_", " "), problem]])
		return
	target[key] = roundi(number)


## Understands "1250000", "$1,250,000", "1.250.000", "1.25M", "950k" and "24,0". NAN if it is not a number.
static func _parse_number(text: String) -> float:
	var plain := text.to_lower().replace("$", "").replace("€", "").replace("£", "").replace(" ", "").replace("\u00A0", "").replace("'", "")
	var scale := 1.0
	if plain.ends_with("m"):
		scale = 1_000_000.0
	elif plain.ends_with("k"):
		scale = 1000.0
	if scale > 1.0:
		plain = plain.left(-1)
	var comma := plain.rfind(",")
	var dot := plain.rfind(".")
	if comma >= 0 and dot >= 0:
		# Whichever comes last is the decimal point.
		plain = plain.replace("." if comma > dot else ",", "").replace(",", ".")
	elif comma >= 0:
		plain = plain.replace(",", "") if _is_grouped(plain, ",") else plain.replace(",", ".")
	elif plain.count(".") > 1 and _is_grouped(plain, "."):
		plain = plain.replace(".", "")
	return plain.to_float() * scale if plain.is_valid_float() else NAN


static func _is_grouped(text: String, separator: String) -> bool:
	var groups := text.split(separator)
	for i in range(1, groups.size()):
		if groups[i].length() != 3:
			return false
	return true


# --- Writing ---

## Writes every team's players. Reading the file back gives the same rosters.
static func write_league(path: String, league: League) -> Error:
	var rows: Array = [_header()]
	for team in league.teams:
		for player in team.everyone():
			rows.append(_player_row(player, team.id, "active" if player in team.roster else "reserves"))
	return _write_csv(path, rows)


## A small example to fill in, with made-up players.
static func write_template(path: String, league: League) -> Error:
	var generator := PlayerGenerator.new(league.names, RandomNumberGenerator.new(), league.odds)
	var rows: Array = [_header()]
	for position in Player.POSITIONS:
		var player := generator.create(position, 1)
		player.salary = int(league.rules["minimum_salary"]) * 2
		rows.append(_player_row(player, league.teams[0].id, "active"))
	return _write_csv(path, rows)


static func _header() -> Array:
	return COLUMNS + Player.SKATER_RATINGS + Player.GOALIE_RATINGS + _detail_columns()


static func _player_row(player: Player, team_id: String, squad: String) -> Array:
	# The scouts' view of his potential, so that the file doesn't give away what the GM can't know.
	var row: Array = [
		team_id, squad, player.first_name, player.last_name, player.position, player.hand(), player.age, player.number,
		player.seen_potential(), player.salary, player.contract_years,
	]
	for key: String in Player.SKATER_RATINGS + Player.GOALIE_RATINGS:
		row.append(int(player.ratings[key]) if player.ratings.has(key) else "")
	for key: String in PlayerRandomizer.LOOKS.keys() + PlayerRandomizer.GEAR.keys():
		row.append(player.looks.get(key, player.gear.get(key, "")))
	for key: String in Tendencies.ALL:
		row.append(player.tendencies.get(key, ""))
	for key: String in Sense.ALL:
		row.append(player.sense.get(key, ""))
	return row


static func _write_csv(path: String, rows: Array) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	# The mark at the start tells spreadsheets that accents are UTF-8.
	var text := "\uFEFF"
	for row: Array in rows:
		var cells: Array[String] = []
		for cell: Variant in row:
			var value := str(cell)
			if "," in value or "\"" in value or ";" in value or "\n" in value:
				value = "\"%s\"" % value.replace("\"", "\"\"")
			cells.append(value)
		text += ",".join(cells) + "\r\n"
	file.store_string(text)
	return file.get_error()
