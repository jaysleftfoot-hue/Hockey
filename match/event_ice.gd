class_name EventIce
extends RefCounted
## The playoff art painted on the ice, one for the earlier rounds and another for the final. The words are what the
## network calls them in networks.json. Pictures called ice_playoffs.png and ice_final.png in the "networks" folder next
## to the team graphics replace them; they should be 11 wide by 8 high on a clear background.

const SIZE := Vector2i(1408, 1024)
const GOLD := "#d9a520"
const PALE_GOLD := "#ffe08a"
const SILVER := "#e4eaf0"
const NAVY := "#0b2350"
const BLACK := "#0a0a0e"

static var _made := {}


## The picture for a game planned by Networks.plan(), or null outside the playoffs.
static func picture(on_tv: Dictionary) -> Texture2D:
	if not on_tv.has("round"):
		return null
	var network: Dictionary = on_tv["network"]
	var is_final: bool = on_tv["is_final"]
	var own := _own(network, "ice_final" if is_final else "ice_playoffs")
	if own:
		return own
	return _draw(str(network["final" if is_final else "event"]), is_final)


## The picture for centre ice: the cup with the home team's logo on it, in a ring of the team's color. Pictures called
## ice_playoffs_middle.png and ice_final_middle.png replace it, for every team.
static func middle(on_tv: Dictionary, home: Team) -> Texture2D:
	if not on_tv.has("round"):
		return null
	var network: Dictionary = on_tv["network"]
	var is_final: bool = on_tv["is_final"]
	var own := _own(network, "ice_final_middle" if is_final else "ice_playoffs_middle")
	if own:
		return own
	if UiKit.head_font == null:
		UiKit._make_fonts()
	var metal := GOLD if is_final else SILVER
	var dark := BLACK if is_final else NAVY
	var ring := home.primary if home.primary.get_luminance() < 0.6 else home.secondary
	if ring.get_luminance() > 0.6:
		ring = Color(dark)
	var art := "<circle cx='200' cy='200' r='198' fill='%s'/><circle cx='200' cy='200' r='193' fill='%s'/><circle cx='200' cy='200' r='187' fill='#%s'/>" % [dark, metal, ring.to_html(false)]
	art += "<circle cx='200' cy='200' r='147' fill='%s'/><circle cx='200' cy='200' r='142' fill='%s'/>" % [metal, dark]
	art += _arc(str(network["final" if is_final else "event"]).to_upper(), 167.0, 27.0, false, "#ffffff")
	art += _arc(home.city.to_upper(), 167.0, 27.0, true, "#ffffff")
	for side: int in [-1, 1]:
		art += "<path transform='translate(%d 200)' d='M0 -9 2.600 -2.800 9 -2.800 4 1.300 5.800 7.800 0 4-5.800 7.800-4 1.300-9 -2.800-2.600 -2.800z' fill='%s'/>" % [200 + side * 167, metal]
	art += _cup(200, 94, 218, PALE_GOLD if is_final else SILVER, GOLD if is_final else "#a9b8c9", dark)
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='1536' height='1536' viewBox='0 0 400 400'>%s</svg>" % art
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	# The team's own logo if it has one, on the bowl.
	var logo := TeamArt.logo(home)
	if logo == null:
		logo = Icons.crest(home.primary, home.secondary, 512, home.name.left(1).to_upper(), absi(hash(home.id)))
	var badge := logo.get_image()
	if badge:
		badge = badge.duplicate()
		if badge.is_compressed():
			badge.decompress()
		badge.convert(Image.FORMAT_RGBA8)
		var size := Vector2(badge.get_size())
		size *= 420.0 / maxf(size.x, size.y)
		badge.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
		image.blend_rect(badge, Rect2i(Vector2i.ZERO, badge.get_size()), Vector2i(768 - int(size.x) / 2, 608 - int(size.y) / 2))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _own(network: Dictionary, name: String) -> Texture2D:
	for folder: String in network.get("pictures", []):
		for type: String in TeamArt.TYPES:
			var path := folder.path_join("%s.%s" % [name, type])
			if FileAccess.file_exists(path) or ResourceLoader.exists(path):
				var own := TeamArt._load(path)
				if own:
					return own
	return null


static func _draw(title: String, is_final: bool) -> Texture2D:
	var key := "%s/%s" % [title, is_final]
	if _made.has(key):
		return _made[key]
	if UiKit.head_font == null:
		UiKit._make_fonts()
	# The last word gets a line of its own.
	var words := title.to_upper().strip_edges().rsplit(" ", false, 1)
	if words.is_empty():
		return null
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 330 240'>%s</svg>" % [SIZE.x, SIZE.y, _final(words) if is_final else _playoffs(words)]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	image.fix_alpha_edges()
	image.generate_mipmaps()
	_made[key] = ImageTexture.create_from_image(image)
	return _made[key]


## A navy shield with the cup in silver.
static func _playoffs(words: PackedStringArray) -> String:
	var shield := "M88 34H242L262 92H318L300 172H276L262 222Q212 225 165 234Q118 225 68 222L54 172H30L12 92H68Z"
	var art := "<path d='%s' fill='%s' stroke='%s' stroke-width='9' stroke-linejoin='round'/><path d='%s' fill='%s' stroke='%s' stroke-width='3.500' stroke-linejoin='round'/>" % [shield, NAVY, NAVY, shield, NAVY, SILVER]
	# Ice chips either side of the cup.
	for side: int in [-1, 1]:
		art += "<g transform='translate(165 0) scale(%d 1)'><path d='M46 46H70L78 70H50zM52 76H80L84 88H54z' fill='#2f6fc4'/></g>" % side
	art += _cup(165, 4, 88, SILVER, "#a9b8c9", NAVY)
	art += "<path d='M22 98H308L294 166H36z' fill='%s'/>" % SILVER
	art += _line(words[0], 165, 104, 232, 56, NAVY)
	if words.size() > 1:
		art += _line(words[1], 165, 176, 180, 38, SILVER)
	return art


## A black and gold plate with laurels round the cup.
static func _final(words: PackedStringArray) -> String:
	var plate := "M44 90H286L324 128L298 230H32L6 128Z"
	var art := ""
	for side: int in [-1, 1]:
		# A branch that climbs out of the plate, with leaves on both sides.
		var leaves := ""
		for i in 6:
			var turn := deg_to_rad(-4.0 + i * 13.0)
			var at := Vector2(50.0 + cos(turn) * 34.0, 90.0 - sin(turn) * 72.0)
			for way: int in ([-1, 1] if i < 5 else [0]):
				var angle := -90.0 - i * 9.0 + way * 38.0
				leaves += "<path transform='translate(%.1f %.1f) rotate(%.1f)' d='M0 0Q8 -8.500 21 0Q8 8.500 0 0z'/>" % [at.x, at.y, angle]
		for look: String in ["fill='%s' stroke='%s' stroke-width='7'" % [BLACK, BLACK], "fill='%s' stroke='%s' stroke-width='0.800'" % [GOLD, BLACK]]:
			art += "<g transform='translate(165 0) scale(%d 1)' stroke-linejoin='round' %s>%s</g>" % [side, look, leaves]
	art += "<path d='%s' fill='%s' stroke='%s' stroke-width='10' stroke-linejoin='round'/><path d='%s' fill='%s' stroke='%s' stroke-width='4.500' stroke-linejoin='round'/>" % [plate, BLACK, BLACK, plate, BLACK, GOLD]
	art += _cup(165, 5, 97, PALE_GOLD, GOLD, BLACK)
	art += _line(words[0], 165, 109, 226, 44, "#ffffff")
	if words.size() > 1:
		art += _line(words[1], 165, 161, 236, 60, GOLD)
	return art


## Letters round the middle of a 400 wide picture, along the top or along the bottom.
static func _arc(text: String, radius: float, high: float, below: bool, color: String) -> String:
	var outlines: Array[String] = []
	var widths: Array[float] = []
	var total := 0.0
	for letter in text:
		var outline := Icons._glyph(letter, Rect2(-50, -10, 100, 20))
		outlines.append(outline)
		widths.append(_half(outline) * 2.0 * high / 20.0 + high * 0.16)
		total += widths[-1]
	# Long names are squeezed so that both lines fit in the ring.
	var squeeze := minf(1.0, radius * deg_to_rad(156.0) / total)
	var along := -total * squeeze / 2.0
	var line := ""
	for i in outlines.size():
		var turn := (along + widths[i] * squeeze / 2.0) / radius
		along += widths[i] * squeeze
		var at := Vector2(200.0 + sin(turn) * radius, 200.0 + cos(turn) * radius * (1.0 if below else -1.0))
		line += "<path transform='translate(%.2f %.2f) rotate(%.2f) scale(%.4f %.4f)' d='%s' fill='%s'/>" % [at.x, at.y, rad_to_deg(-turn if below else turn), high / 20.0 * squeeze, high / 20.0, outlines[i], color]
	return line


## Half the width of a letter drawn 20 high around the middle.
static func _half(outline: String) -> float:
	var half := 2.5
	for found in RegEx.create_from_string("(-?[0-9.]+) (-?[0-9.]+)").search_all(outline):
		half = maxf(half, absf(found.get_string(1).to_float()))
	return half


static func _cup(middle: float, top: float, high: float, color: String, shade: String, edge: String) -> String:
	var parts: Array[String] = [
		"M7 5H1.500C1.500 10.500 4 14 9 14.500V12C6 11.500 4.300 9.800 4 7.300H7z", "M25 5H30.500C30.500 10.500 28 14 23 14.500V12C26 11.500 27.700 9.800 28 7.300H25z",
		"M6 2H26V9C26 15 22.500 19 18 20V23H14V20C9.500 19 6 15 6 9z", "M10.500 23H21.500V26.300H24V30.500H8V26.300H10.500z",
	]
	var shape := ""
	for part in parts:
		shape += "<path d='%s'/>" % part
	# The right side lies in the shade, and light catches the left.
	var light := "<path d='M20.500 2H26V9C26 15 22.500 19 18 20C20 17 20.500 13 20.500 9zM18 23H21.500V26.300H24V30.500H18z' fill='%s'/><path d='M8.600 4.500H10.600V10C10.600 12 11.300 13.700 12.300 15C9.800 13.700 8.600 11.500 8.600 9z' fill='#ffffff'/>" % shade
	return "<g transform='translate(%.2f %.2f) scale(%.4f)'><g fill='%s' stroke='%s' stroke-width='3' stroke-linejoin='round'>%s</g><g fill='%s'>%s</g>%s</g>" % [middle - 16.0 * high / 32.0, top, high / 32.0, edge, edge, shape, color, shape, light]


## A line of letters across a width at most.
static func _line(text: String, middle: float, top: float, wide: float, high: float, color: String) -> String:
	var letters: Array[String] = []
	var widths: Array[float] = []
	var gap := high * 0.10
	var total := -gap
	for letter in text:
		var outline := Icons._glyph(letter, Rect2(-50, -10, 100, 20))
		var half := _half(outline)
		letters.append(outline)
		widths.append(half * 2.0 * high / 20.0)
		total += widths[-1] + gap
	# Short words may grow a little wider and long ones are squeezed to fit.
	var stretch := minf(wide / total, 1.5)
	var x := middle - total * stretch / 2.0
	var line := ""
	for i in letters.size():
		line += "<path transform='translate(%.2f %.2f) scale(%.4f %.4f)' d='%s' fill='%s'/>" % [x + widths[i] * stretch / 2.0, top + high / 2.0, high / 20.0 * stretch, high / 20.0, letters[i], color]
		x += (widths[i] + gap) * stretch
	return line
