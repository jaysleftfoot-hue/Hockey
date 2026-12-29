class_name Sponsors
## The companies that advertise in a league. Each is a set of named values:
##   name    what the ad says in big letters
##   kind    what they sell, such as "electronics"
##   lines   slogans; every game shows one of them
##   jabs    slogans that make fun of their rival, only used when the rival advertises too
##   rival   the name of the company they can't stand
##   color, ink, accent   the background, the name and the slogan
## Only the name is needed. A plain text is a company with just a name.

const COLORS: Array[String] = ["0b3d6e", "f4f4f4", "a3161f", "16181d", "f2b01e", "0f6b4f", "f4f4f4", "4a2a7a"]
const COLOR_KEYS: Array[String] = ["color", "ink", "accent"]
const LIST_KEYS: Array[String] = ["lines", "jabs"]
## The two spots either side of centre ice that the TV camera sees most. Rivals get these.
const RIVAL_SPOTS: Array[int] = [2, 3]


## What is wrong with a list from a league file, or "" if nothing is.
static func problem(list: Variant) -> String:
	if not list is Array:
		return "\"sponsors\" must be a list."
	for i in (list as Array).size():
		var entry: Variant = list[i]
		var where := "Sponsor %d" % (i + 1)
		if entry is String:
			continue
		if not entry is Dictionary:
			return "%s must be a name or a set of named values." % where
		if str((entry as Dictionary).get("name", "")).strip_edges() == "":
			return "%s needs a \"name\"." % where
		for key in LIST_KEYS:
			if not (entry as Dictionary).get(key, []) is Array:
				return "%s: \"%s\" must be a list of texts." % [where, key]
		for key in COLOR_KEYS:
			if entry.has(key) and not Color.html_is_valid(str(entry[key])):
				return "%s: \"%s\" must be a color like \"#0b3d6e\"." % [where, key]
	return ""


## Fills in whatever a list from a league file or a save leaves out.
static func complete(list: Array) -> Array[Dictionary]:
	var done: Array[Dictionary] = []
	for i in list.size():
		var sponsor: Dictionary = (list[i] as Dictionary).duplicate(true) if list[i] is Dictionary else {"name": str(list[i])}
		if not sponsor.has("color"):
			sponsor["color"] = COLORS[i % COLORS.size()]
		if not sponsor.has("ink"):
			sponsor["ink"] = "14305c" if Color(str(sponsor["color"])).get_luminance() > 0.5 else "ffffff"
		if not sponsor.has("accent"):
			sponsor["accent"] = sponsor["ink"]
		done.append(sponsor)
	return done


static func find(sponsors: Array[Dictionary], name: String) -> Dictionary:
	for sponsor in sponsors:
		if str(sponsor["name"]).to_lower() == name.to_lower():
			return sponsor
	return {}


## The company's rival if both advertise in this league, or else an empty set.
static func rival_of(sponsors: Array[Dictionary], sponsor: Dictionary) -> Dictionary:
	return find(sponsors, str(sponsor.get("rival", "")))


## One game's ads in the order they go around the rink, each with a "line" to show.
## The ones with something to say come first, where the TV camera looks, and two rivals face off
## beside centre ice. The rest move around from game to game.
static func for_game(sponsors: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Dictionary]:
	var ads: Array[Dictionary] = []
	for sponsor in sponsors:
		var ad := sponsor.duplicate(true)
		var lines: Array = sponsor.get("lines", []).duplicate()
		if not rival_of(sponsors, sponsor).is_empty():
			lines.append_array(sponsor.get("jabs", []))
		ad["line"] = str(lines[rng.randi() % lines.size()]) if lines else ""
		ads.append(ad)
	for i in range(ads.size() - 1, 0, -1):
		var other := rng.randi_range(0, i)
		var moved := ads[i]
		ads[i] = ads[other]
		ads[other] = moved
	var talkers := ads.filter(func(ad: Dictionary) -> bool: return ad["line"] != "")
	var others := ads.filter(func(ad: Dictionary) -> bool: return ad["line"] == "")
	ads.assign(talkers + others)
	if ads.size() <= RIVAL_SPOTS[1]:
		return ads
	for ad in ads:
		var rival := rival_of(ads, ad)
		if not rival.is_empty() and rival != ad:
			ads.erase(ad)
			ads.erase(rival)
			ads.insert(RIVAL_SPOTS[0], ad)
			ads.insert(RIVAL_SPOTS[1], rival)
			break
	return ads


## Splits a slogan into two lines: after a sentence if it has two, or else near the middle.
static func two_lines(text: String) -> PackedStringArray:
	var best := -1
	for i in text.length():
		if text[i] != " ":
			continue
		if i > 0 and text[i - 1] in [".", "?", "!"]:
			best = i
			break
		if best < 0 or absi(i * 2 - text.length()) < absi(best * 2 - text.length()):
			best = i
	return PackedStringArray([text]) if best < 0 else PackedStringArray([text.left(best), text.substr(best + 1)])
