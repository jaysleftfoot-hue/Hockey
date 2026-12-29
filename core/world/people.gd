class_name People
extends RefCounted
## Where players come from: nationality, hometown, and a name that fits. The countries are in world/countries.json
## and the names in names.json. Nothing here has to do with looks, ability or style of play.

const EARTH_RADIUS := 6371.0

## Countries by code, see world/countries.json.
var table := {}

var _names := {}
var _codes: Array[String] = []
var _shares := PackedFloat32Array()
var _distances := {}

static var _latest: People


## The people of a league. Kept between calls, because many players are made one by one.
static func of(names: Dictionary) -> People:
	if _latest == null or not is_same(_latest._names, names):
		_latest = People.new(names)
	return _latest


func _init(names: Dictionary) -> void:
	_names = names
	table = names.get("table", {})
	for code: String in table:
		_codes.append(code)
		_shares.append(float(table[code].get("share", 0.0)))


func country_name(code: String) -> String:
	return str(table[code].get("name", code)) if table.has(code) else code


## The part of his country a player is from, for countries that are split into regions. Otherwise "".
func region_of(player: Player) -> String:
	var regions: Dictionary = table.get(player.nationality, {}).get("regions", {})
	for region: String in regions:
		if player.hometown in regions[region]["cities"]:
			return region
	return ""


## Sets where a new player is from. The same key always gives the same answer. `code` picks the country beforehand.
func place(player: Player, key: String, code := "") -> void:
	if _codes.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from(key + "/home")
	player.nationality = code if table.has(code) else _codes[rng.rand_weighted(_shares)]
	_pick_hometown(player, rng)


func _pick_hometown(player: Player, rng: RandomNumberGenerator, region := "") -> void:
	var country: Dictionary = table[player.nationality]
	if country.has("regions"):
		var regions: Dictionary = country["regions"]
		if not regions.has(region):
			var shares := PackedFloat32Array()
			for option: String in regions:
				shares.append(float(regions[option].get("share", 1.0)))
			region = regions.keys()[rng.rand_weighted(shares)]
		country = regions[region]
	var cities: Array = country.get("cities", [])
	player.hometown = str(cities[rng.randi() % cities.size()]) if not cities.is_empty() else ""


## Moves a player's hometown to a region of his country, for leagues that only take locals.
func move_to_region(player: Player, region: String, key: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from(key + "/region")
	_pick_hometown(player, rng, region)


## The first and last names that are usual where a player is from: [first, last].
func names_for(player: Player) -> Array:
	var lists: Dictionary = _names.get("countries", {})
	var country: Dictionary = table.get(player.nationality, {})
	var regions: Dictionary = country.get("regions", {})
	var region: Dictionary = regions.get(region_of(player), {}) if not regions.is_empty() else {}
	for code: String in [str(region.get("names", "")), str(country.get("names", "")), player.nationality]:
		if lists.has(code):
			return [lists[code]["first"], lists[code]["last"]]
	return [_names["first"], _names["last"]]


## Finds a home for a player who has a name but no nationality, such as one from an older save. Countries where his name
## is common are far more likely, and the same player always gets the same answer.
func guess(player: Player) -> void:
	if _codes.is_empty():
		return
	var lists: Dictionary = _names.get("countries", {})
	var weights := PackedFloat32Array()
	for i in _codes.size():
		var weight := _shares[i]
		var best := 1.0
		var options: Array[String] = [str(table[_codes[i]].get("names", _codes[i]))]
		for region: Dictionary in table[_codes[i]].get("regions", {}).values():
			if region.has("names"):
				options.append(str(region["names"]))
		for code in options:
			var fit := 1.0
			if lists.has(code):
				fit *= 12.0 if player.last_name in lists[code]["last"] else 1.0
				fit *= 3.0 if player.first_name in lists[code]["first"] else 1.0
			best = maxf(best, fit)
		weights.append(weight * best)
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from("%s/%s/%d/home" % [player.full_name(), player.position, player.id])
	if not table.has(player.nationality):
		player.nationality = _codes[rng.rand_weighted(weights)]
	if player.hometown == "":
		var region := ""
		var regions: Dictionary = table[player.nationality].get("regions", {})
		for option: String in regions:
			var code := str(regions[option].get("names", ""))
			if lists.has(code) and player.last_name in lists[code]["last"]:
				region = option
		_pick_hometown(player, rng, region)


## A country for one of the best players of his age, by how many good players each produces.
func pick_country(rng: RandomNumberGenerator) -> String:
	return _codes[rng.rand_weighted(_shares)] if not _codes.is_empty() else ""


## Kilometres between two countries.
func distance(from: String, to: String) -> float:
	if from == to:
		return 0.0
	var key := from + "/" + to
	if not _distances.has(key):
		_distances[key] = _measure(from, to)
	return _distances[key]


func _measure(from: String, to: String) -> float:
	if not table.has(from) or not table.has(to):
		return 20000.0
	var a: Array = table[from].get("position", [0, 0])
	var b: Array = table[to].get("position", [0, 0])
	var lat := deg_to_rad(float(b[0]) - float(a[0]))
	var long := deg_to_rad(float(b[1]) - float(a[1]))
	var h := pow(sin(lat / 2.0), 2.0) + cos(deg_to_rad(float(a[0]))) * cos(deg_to_rad(float(b[0]))) * pow(sin(long / 2.0), 2.0)
	return 2.0 * EARTH_RADIUS * asin(minf(sqrt(h), 1.0))
