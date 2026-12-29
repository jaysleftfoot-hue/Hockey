class_name MatchWeather
extends RefCounted
## Works out where a team plays and what the weather is like there on a date.
## The figures are in places.json. The same league, team and date always give the same weather,
## and nothing here touches the random numbers that decide matches.

const PLACES := "res://outside/places.json"
const USUAL_CLIMATE := "temperate"
const USUAL_SCENERY := "city"
## When the opening shot is taken: people are arriving, a little before the game.
const HOUR := 17.75
const MONTH_LISTS: Array[String] = ["high", "low", "wet_days", "snow_days", "sun_hours", "fog_days"]
const DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
const TERRAINS: Array[String] = ["flat", "hills", "mountains"]
const WATERS: Array[String] = ["none", "harbour", "river", "lake", "inlet"]
const GROUNDS: Array[String] = ["grass", "dry", "desert"]
const TREES: Array[String] = ["broadleaf", "conifer", "birch", "palm", "scrub"]
const SCENERY_LIMITS := {"terrain_height": [0.0, 1500.0], "towers": [0.0, 200.0], "tower_height": [10.0, 300.0], "peak": [1.0, 3.0], "blocks": [0.0, 200.0], "tree_count": [0.0, 200.0], "forest": [0.0, 1.0]}
const CLIMATE_LIMITS := {"latitude": [-70.0, 70.0], "longitude": [-180.0, 180.0], "utc": [-12.0, 14.0], "wind": [0.0, 60.0],
	"high": [-50.0, 55.0], "low": [-60.0, 45.0], "wet_days": [0.0, 31.0], "snow_days": [0.0, 31.0], "sun_hours": [0.0, 744.0], "fog_days": [0.0, 31.0]}

static var _places := {}


## Everything the opening shot needs to know:
##   sky ("clear", "cloudy", "overcast", "rain", "snow" or "fog"), windy, wind (km/h), temperature (Celsius),
##   snow_cover, wet and cloud (all 0 to 1), sun_height (degrees), leaves ("green", "autumn" or "bare"), month and words.
static func on(date: String, climate: Dictionary, chance_seed: int) -> Dictionary:
	var parts := Time.get_datetime_dict_from_datetime_string(date, false)
	var month := clampi(int(parts.get("month", 1)), 1, 12)
	var day := clampi(int(parts.get("day", 15)), 1, 31)
	var rng := RandomNumberGenerator.new()
	rng.seed = chance_seed
	var now := func(key: String) -> float: return _between(climate[key], month, day)
	var high: float = now.call("high")
	var low: float = minf(now.call("low"), high)
	var wet_share: float = now.call("wet_days") / 30.4
	var snow_days: float = now.call("snow_days")
	var latitude: float = climate["latitude"]
	var day_length := _day_length(latitude, month, day)
	var sunny: float = clampf(now.call("sun_hours") / 30.4 / maxf(day_length, 1.0), 0.05, 0.98)

	var temperature := lerpf(low, high, 0.5) + rng.randfn(0.0, 0.24) * clampf(high - low, 5.0, 14.0)
	var wind: float = maxf(climate["wind"] * (0.5 + rng.randf() * 0.7 + pow(rng.randf(), 4.0) * 1.8), 1.0)
	var cover := _snow_cover(climate, month, day)
	var roll := rng.randf()
	var sky := ""
	# It rains or snows for part of a wet day, so not every wet day is wet at game time.
	var falling := wet_share * 0.6
	var fog: float = now.call("fog_days") / 30.4 * 0.8
	if roll < falling:
		# Snow only where and when it really falls.
		var snowy := snow_days > 0.15 and temperature < 3.0 and rng.randf() < clampf(snow_days / maxf(wet_share * 30.4, 0.1) + (0.5 if temperature < -2.0 else 0.0), 0.0, 1.0)
		sky = "snow" if snowy else "rain"
		temperature = minf(temperature, 0.5) if snowy else maxf(temperature, 1.5)
	elif roll < falling + fog:
		sky = "fog"
		wind = minf(wind, 9.0)
	else:
		var brightness := rng.randf()
		if brightness < sunny * 0.75:
			sky = "clear"
		elif brightness < sunny * 0.75 + (1.0 - sunny) * 0.45 + 0.12:
			sky = "cloudy"
		else:
			sky = "overcast"
	var snow_cover := cover if rng.randf() < cover else 0.0
	if temperature > 9.0:
		snow_cover = 0.0
	if sky == "snow":
		snow_cover = maxf(snow_cover, rng.randf_range(0.35, 0.75))
	var wet := 1.0 if sky == "rain" else (0.35 if sky == "fog" else (rng.randf_range(0.3, 0.7) if rng.randf() < wet_share * 0.6 else 0.0))
	if temperature < -3.0:
		wet = 0.0
	var windy := wind > 32.0
	var result := {
		"sky": sky, "windy": windy, "wind": wind, "temperature": temperature, "snow_cover": snow_cover, "wet": wet,
		"cloud": {"clear": 0.12, "cloudy": 0.55, "overcast": 1.0, "rain": 1.0, "snow": 1.0, "fog": 0.9}[sky],
		"sun_height": sun_height(climate, month, day, HOUR), "leaves": _leaves(climate, month, day), "month": month,
		"latitude": latitude, "seed": rng.randi(),
	}
	result["words"] = describe(result)
	return result


## A few plain words, such as "Light snow, -4°C (25°F)".
static func describe(weather: Dictionary) -> String:
	var night: bool = weather["sun_height"] < -6.0
	var words: String = {"clear": "Clear night" if night else "Clear skies", "cloudy": "Partly cloudy", "overcast": "Overcast", "rain": "Rain", "snow": "Snow", "fog": "Fog"}[weather["sky"]]
	if weather["windy"]:
		words += ", windy"
	var celsius := roundi(weather["temperature"])
	return "%s, %d°C (%d°F)" % [words, celsius, roundi(weather["temperature"] * 1.8 + 32.0)]


## The complete climate for a team: its own settings in league.json, or its city's, or a mild one with four seasons.
static func climate_for(team: Team) -> Dictionary:
	return _clean_climate(_choose("climates", team.place.get("climate"), team, 0, USUAL_CLIMATE))


## The complete scenery for a team, chosen the same way.
static func scenery_for(team: Team) -> Dictionary:
	return _clean_scenery(_choose("sceneries", team.place.get("scenery"), team, 1, USUAL_SCENERY))


## Height of the sun above the horizon in degrees, at a time on the clock.
static func sun_height(climate: Dictionary, month: int, day: int, hour: float) -> float:
	var summer: bool = climate["summer_time"] and climate["latitude"] > 0.0 and _is_summer_time(month, day)
	var solar: float = hour - (1.0 if summer else 0.0) - 12.0 + climate["longitude"] / 15.0 - climate["utc"]
	var tilt := _tilt(month, day)
	var latitude := deg_to_rad(climate["latitude"])
	return rad_to_deg(asin(clampf(sin(latitude) * sin(tilt) + cos(latitude) * cos(tilt) * cos(solar * PI / 12.0), -1.0, 1.0)))


static func _choose(group: String, wanted: Variant, team: Team, column: int, usual: String) -> Dictionary:
	if _places.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
		_places = data if data is Dictionary else {}
	var known: Dictionary = _places.get(group, {})
	var city: Variant = (_places.get("cities", {}) as Dictionary).get(team.city.strip_edges().to_lower())
	var base: String = city[column] if city is Array else usual
	if wanted is String and known.has((wanted as String).to_lower()):
		base = (wanted as String).to_lower()
	var chosen := _with_base(known, base)
	if wanted is Dictionary:
		var own: Dictionary = wanted
		if known.has(str(own.get("base", "")).to_lower()):
			chosen = _with_base(known, str(own["base"]).to_lower())
		chosen = chosen.merged(own, true)
		# "months" changes single months: {"months": {"1": {"high": -20}}}
		var months: Variant = own.get("months")
		if months is Dictionary:
			for number: Variant in months:
				var index := str(number).to_int() - 1
				if index < 0 or index > 11 or not months[number] is Dictionary:
					continue
				for key: String in MONTH_LISTS:
					if (months[number] as Dictionary).has(key) and chosen.get(key) is Array and (chosen[key] as Array).size() == 12:
						chosen[key] = (chosen[key] as Array).duplicate()
						chosen[key][index] = months[number][key]
	return chosen


static func _with_base(known: Dictionary, name: String, steps := 0) -> Dictionary:
	var data: Dictionary = known.get(name, {})
	var base := str(data.get("base", ""))
	return _with_base(known, base, steps + 1).merged(data, true) if known.has(base) and steps < 4 else data.duplicate()


static func _clean_climate(data: Dictionary) -> Dictionary:
	var usual := _with_base(_places.get("climates", {}), USUAL_CLIMATE)
	var clean := {"summer_time": data["summer_time"] if data.get("summer_time") is bool else true}
	for key: String in ["latitude", "longitude", "utc", "wind"]:
		clean[key] = _number(data.get(key), usual.get(key, 0.0), CLIMATE_LIMITS[key])
	for key in MONTH_LISTS:
		var given: Variant = data.get(key)
		var backup: Array = usual.get(key, [])
		var list: Array = []
		for i in 12:
			var fallback: float = backup[i] if backup.size() == 12 else 5.0
			list.append(_number(given[i] if given is Array and (given as Array).size() == 12 else null, fallback, CLIMATE_LIMITS[key]))
		clean[key] = list
	return clean


static func _clean_scenery(data: Dictionary) -> Dictionary:
	var usual := _with_base(_places.get("sceneries", {}), USUAL_SCENERY)
	var clean := {}
	for key: String in SCENERY_LIMITS:
		clean[key] = _number(data.get(key), usual.get(key, 0.0), SCENERY_LIMITS[key])
	for choice: Array in [["terrain", TERRAINS], ["water", WATERS], ["ground", GROUNDS]]:
		clean[choice[0]] = data[choice[0]] if data.get(choice[0]) in choice[1] else choice[1][0]
	for key: String in ["style", "low_style", "extra"]:
		clean[key] = str(data.get(key, usual.get(key, "")))
	var trees: Array[String] = []
	if data.get("trees") is Array:
		for tree: Variant in data["trees"]:
			if tree in TREES:
				trees.append(tree)
	clean["trees"] = trees if trees else ["broadleaf"]
	return clean


static func _number(value: Variant, usual: float, limits: Array) -> float:
	return clampf(value, limits[0], limits[1]) if value is float or value is int else usual


## Slides smoothly from the middle of one month to the middle of the next.
static func _between(list: Array, month: int, day: int) -> float:
	var at := (day - 15.5) / 30.4
	var other := posmod(month - 1 + (1 if at > 0.0 else -1), 12)
	return lerpf(list[month - 1], list[other], minf(absf(at), 0.5))


## The chance of lying snow, from how often it snows, how cold it is and what was left from last month.
static func _snow_cover(climate: Dictionary, month: int, day: int) -> float:
	var chances: Array = []
	for m in 12:
		var mean: float = (climate["high"][m] + climate["low"][m]) * 0.5
		chances.append(minf(climate["snow_days"][m], 8.0) / 10.0 * clampf(0.5 - mean * 0.1, 0.0, 1.6))
	for m in 12:
		var index := (m + 8) % 12
		var mean: float = (climate["high"][index] + climate["low"][index]) * 0.5
		chances[index] = minf(chances[index] + 0.5 * chances[(index + 11) % 12] * clampf(-mean / 4.0, 0.0, 1.0), 1.0)
	return _between(chances, month, day)


static func _leaves(climate: Dictionary, month: int, day: int) -> String:
	var mean := (_between(climate["high"], month, day) + _between(climate["low"], month, day)) * 0.5
	var coldest: float = INF
	for value: float in climate["low"]:
		coldest = minf(coldest, value)
	# Where winters stay mild, trees keep their leaves.
	if coldest > 2.0:
		return "green"
	var south: bool = climate["latitude"] < 0.0
	var season := posmod(month + (6 if south else 0) - 1, 12) + 1
	if season >= 8:
		return "green" if mean > 14.0 else ("autumn" if mean > 5.0 else "bare")
	return "green" if mean > 9.5 else "bare"


static func _tilt(month: int, day: int) -> float:
	var of_year := day
	for i in month - 1:
		of_year += DAYS[i]
	return deg_to_rad(-23.44) * cos(TAU * (of_year + 10) / 365.0)


static func _day_length(latitude: float, month: int, day: int) -> float:
	return acos(clampf(-tan(deg_to_rad(latitude)) * tan(_tilt(month, day)), -1.0, 1.0)) * 24.0 / PI


static func _is_summer_time(month: int, day: int) -> bool:
	return (month > 3 and month < 11) or (month == 3 and day >= 10)