class_name NetworkMark
extends RefCounted
## The logos of the TV networks, drawn for this game as vector pictures. A picture called <network id>.png in the
## "networks" folder next to the team graphics replaces one. See Networks.
## They are meant to stand on the network's main color.

static var _made := {}


## The logo of a network from Networks, at a height in pixels. It stays sharp when drawn larger.
static func of(network: Dictionary, height: int) -> Texture2D:
	for folder: String in network.get("pictures", []):
		for type: String in TeamArt.TYPES:
			var path := folder.path_join("%s.%s" % [network["id"], type])
			if FileAccess.file_exists(path) or ResourceLoader.exists(path):
				var own := TeamArt._load(path)
				if own:
					return own
	var colors: Dictionary = network["colors"]
	return _draw(str(network["mark"]), str(network["short"]), colors["ink"], colors["accent"], colors["main"], height)


## The same logo in other colors, for a graphic with its own background.
static func tinted(network: Dictionary, height: int, ink: Color, accent: Color, behind: Color) -> Texture2D:
	var usual := of(network, height)
	if not usual is DPITexture:
		return usual
	return _draw(str(network["mark"]), str(network["short"]), ink, accent, behind, height)


static func _draw(mark: String, short: String, ink: Color, accent: Color, behind: Color, height: int) -> Texture2D:
	var key := "%s/%s/%s/%s/%s/%d" % [mark, short, ink.to_html(), accent.to_html(), behind.to_html(), height]
	if _made.has(key):
		return _made[key]
	if UiKit.head_font == null:
		UiKit._make_fonts()
	var main := "#" + ink.to_html(false)
	var second := "#" + accent.to_html(false)
	var under := "#" + behind.to_html(false)
	var width := 0.0
	var inside := ""
	match mark:
		"faux":
			# Leaning letters. The last one has a tail that runs off to the right.
			width = 104.0
			inside = "<g transform='translate(9 0) skewX(-13)'>%s" % _word("FAU", 2, 20, 19, 3, 26, main)
			inside += "<path d='M57 3h7.500l5 8.600 5-8.600H106l-4 5.500H80.500L73.700 16.200 81 29h-7.600l-4.800-8.900L63.700 29h-7.600l8.800-13.200z' fill='%s'/>" % main
			inside += "<path d='M83 11.500h17.500l-4 5.500H80z' fill='%s'/></g>" % second
		"xyz":
			# Building blocks from the end of the alphabet.
			width = 86.0
			for i in 3:
				var top: float = [7.0, 1.0, 5.0][i]
				var tilt: float = [-7.0, 0.0, 8.0][i]
				var x := 2.0 + i * 28.0
				var plate := second if i == 1 else main
				inside += "<g transform='rotate(%s %s %s)'><rect x='%s' y='%s' width='25' height='25' rx='4.500' fill='%s'/>%s</g>" % [tilt, x + 12.5, top + 12.5, x, top, plate, _letter("XYZ"[i], x + 3, top + 4, 19, 17, under)]
		"csb":
			# A speech balloon.
			width = 64.0
			inside = "<path d='M7 1h50a6 6 0 0 1 6 6v14a6 6 0 0 1-6 6H25l-9 5v-5H7a6 6 0 0 1-6-6V7a6 6 0 0 1 6-6z' fill='%s'/>" % main
			inside += _word("CSB", 7, 17, 17, 5, 18, under)
		"nbd":
			# A pigeon that has seen it all.
			width = 104.0
			inside = "<path d='M2 25.500 13 17c2.500-4.500 6.300-6.700 11-7 .3-4.200 2.700-6.800 6.200-6.800 3 0 5 1.900 5.500 4.500l3.600 1.700-3.700 1.200c.1 9-4.600 14.800-12.600 14.800-4.500 0-7.300-1.200-9.700-1.400z' fill='%s'/>" % main
			inside += "<path d='M10.500 22.200c4.500-.2 9.200-2.600 12.300-7.200 1.800 4.600-3 9.300-9 9z' fill='%s'/><path d='M24.300 9.600c3 .9 6.400.9 10-.6l.6 3c-4 1.500-8 1.500-11.800.3z' fill='%s'/>" % [under, second]
			inside += "<circle cx='31.500' cy='6.700' r='1.100' fill='%s'/><path d='M22 25.500v5M27 24.500v6' stroke='%s' stroke-width='1.600'/>" % [under, second]
			inside += _word("NBD", 44, 19.5, 19, 4, 24, main)
		"yapn":
			# Letters with sound coming out.
			width = 112.0
			inside = "<g transform='translate(7 0) skewX(-12)'>%s</g>" % _word("YAPN", 1, 20, 19, 4, 24, main)
			inside += "<path d='M91 11a9 9 0 0 1 0 10M97 7a15.500 15.500 0 0 1 0 18M103 3a22 22 0 0 1 0 26' fill='none' stroke='%s' stroke-width='3.200' stroke-linecap='round'/>" % second
		"boom":
			# The round letters are blast rings.
			width = 116.0
			inside = _letter("B", 1, 4, 20, 24, main) + _letter("M", 88, 4, 27, 24, main)
			for i in 2:
				var x := 37.5 + i * 32.0
				inside += "<circle cx='%s' cy='16' r='13' fill='none' stroke='%s' stroke-width='4.500'/><circle cx='%s' cy='16' r='5.500' fill='%s'/>" % [x, main, x, second]
		"bsn":
			# The cup, and the letters next to it.
			width = 92.0
			inside = cup(second) + _word("BSN", 34, 19.5, 19, 4, 20, main) + "<path d='M35 27.500h56v2.200H35z' fill='%s'/>" % second
		_:
			width = short.length() * 19.0 + 4.0
			inside = _word(short, 2, 19, 18, 4, 24, main)
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %s 32'>%s</svg>" % [ceili(height * width / 32.0), height, width, inside]
	_made[key] = DPITexture.create_from_string(svg)
	return _made[key]


## The playoff trophy, about 30 wide and 32 high.
static func cup(color: String) -> String:
	return "<path d='M6 2h20v7c0 6-3.500 10-7.500 11.200V24h4.500v3h2.500v4h-19v-4H9v-3h4.500v-3.800C9.500 19 6 15 6 9zM5.800 4.500H1.500C1.500 10 3.500 13.300 7.600 14l-.7-2.300C5 10.800 4 9.300 3.700 6.700h2.200zM26.200 4.500h4.300C30.500 10 28.500 13.300 24.400 14l.7-2.300c1.900-.9 2.900-2.400 3.200-5h-2.200z' fill='%s'/>" % color


static func cup_picture(color: Color, height: int) -> Texture2D:
	var key := "cup/%s/%d" % [color.to_html(), height]
	if not _made.has(key):
		_made[key] = DPITexture.create_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 32 32'>%s</svg>" % [height, height, cup("#" + color.to_html(false))])
	return _made[key]


## Letters next to each other, `step` apart and each `wide` and `high` at most.
static func _word(text: String, x: float, step: float, wide: float, y: float, high: float, color: String) -> String:
	var all := ""
	for i in text.length():
		all += _letter(text[i], x + i * step, y, wide, high, color)
	return all


## One letter of the menus' heading font, stretched to fill the area.
static func _letter(letter: String, x: float, y: float, wide: float, high: float, color: String) -> String:
	# The outline comes back in the middle of a tall area, so its real size is known from its height alone.
	var outline := Icons._glyph(letter, Rect2(-50, -10, 100, 20))
	if outline == "":
		return ""
	var numbers := RegEx.create_from_string("(-?[0-9.]+) (-?[0-9.]+)")
	var half := 0.1
	for found in numbers.search_all(outline):
		half = maxf(half, absf(found.get_string(1).to_float()))
	# Narrow letters are not pulled out of shape.
	var stretch := minf(wide / 2.0 / half, high / 20.0 * 1.5)
	return "<path transform='translate(%.2f %.2f) scale(%.4f %.4f)' d='%s' fill='%s'/>" % [x + wide / 2.0, y + high / 2.0, stretch, high / 20.0, outline, color]
