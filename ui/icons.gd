class_name Icons
extends RefCounted
## The menu icons, drawn for this game as short vector pictures, so they are sharp at every size.
## They are white; buttons and tables color them.

const PATHS := {
	"home": "M3 11 12 4l9 7M5.5 9.5V20h13V9.5M10 20v-6h4v6",
	"roster": "M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM2.5 20c0-4 2.5-6 6.5-6s6.5 2 6.5 6M16 4.5a3.3 3.3 0 0 1 0 6.2M18 14.4c2.3.7 3.5 2.6 3.5 5.6",
	"lines": "M4 6h4M10 6h4M16 6h4M4 12h4M10 12h4M16 12h4M6 18h4M14 18h4",
	"tactics": "M4 4l5 5M9 4 4 9M17.5 20a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM6 20c0-6 3-9 11-9M14 7.5l3.5 3.5-3.5 3.5",
	"trades": "M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4",
	"signing": "M10 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM3 20c0-4 3-6 7-6 1.5 0 2.800.3 4 .9M18 14v7M14.500 17.500h7",
	"draft": "M8 4h12M8 9h12M8 14h7M4 4v.01M4 9v.01M4 14v.01M13 18l2.500 2.500L20.500 15.500",
	"schedule": "M4 6h16v14H4zM4 10.500h16M8 3.500V7M16 3.500V7M8 14.500h3M14 14.500h2",
	"standings": "M4 20V13h5v7M9.500 20V5h5v15M15 20V10h5v10M3 20h18",
	"playoffs": "M7 4h10v6a5 5 0 0 1-10 0zM7 6H3.500c0 3 1 5 3.800 5M17 6h3.500c0 3-1 5-3.800 5M12 15v4M8 20h8",
	"leaders": "M12 3.500l2.600 5.500 6 .8-4.400 4.200 1.100 6L12 17.100 6.700 20l1.100-6L3.400 9.800l6-.8z",
	"history": "M4 12a8 8 0 1 0 2.600-5.900L4 8.500M4 4v4.500h4.500M12 7.500V12l3 2",
	"save": "M5 4h11l3 3v13H5zM8 4v5h7V4M8 20v-6h8v6",
	"settings": "M4 7h9M17 7h3M4 17h3M11 17h9M15 9.200a2.200 2.200 0 1 0 0-4.400 2.200 2.200 0 0 0 0 4.400zM9 19.200a2.200 2.200 0 1 0 0-4.400 2.200 2.200 0 0 0 0 4.400z",
	"leave": "M13 4H5v16h8M10 12h10M16 8l4 4-4 4",
	"back": "M15 5l-7 7 7 7",
	"forward": "M9 5l7 7-7 7",
	"search": "M10.500 17a6.500 6.500 0 1 0 0-13 6.500 6.500 0 0 0 0 13zM15.500 15.500 21 21",
	"more": "M6 9.500l6 6 6-6",
	"open": "M8 5l7 7-7 7",
	"watch": "M2.500 12C5 7.500 8.300 5.500 12 5.500s7 2 9.500 6.500c-2.500 4.500-5.800 6.500-9.500 6.500S5 16.500 2.500 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
	"hurt": "M12 5v14M5 12h14",
	"check": "M5 12.500l4.500 4.500L19 7",
	"folder": "M3 6h6l2 2.500h10V19H3z",
}

const GEM := "<path d='M6.500 3h11L23 9.500 12 22 1 9.500z' fill='#0b3b23'/><path d='M7.200 4.500h9.600L21 9.300H3z' fill='#7df0ab'/><path d='M3.200 10.300H8L10.800 18.800z' fill='#2fb56b'/><path d='M9 10.300h6L12 20z' fill='#56dc8d'/><path d='M16 10.300h4.800L13.200 18.800z' fill='#1f9152'/><path d='M9.500 4.500h5L16 9.300H8z' fill='#d2ffe3'/>"
const BUST := "<defs><clipPath id='l'><path d='M0 0H13L10 7.500 14 12 10.500 16 12 24H0z'/></clipPath><clipPath id='r'><path d='M13 0H24V24H12L10.500 16 14 12 10 7.500z'/></clipPath></defs><g transform='translate(-.6 1.200) rotate(-7 12 22)'><g clip-path='url(#l)'><path d='M6.500 3h11L23 9.500 12 22 1 9.500z' fill='#4a0b10'/><path d='M7.200 4.500h9.600L21 9.300H3z' fill='#ffa39b'/><path d='M3.200 10.300H8L10.800 18.800z' fill='#d23a35'/><path d='M9 10.300h6L12 20z' fill='#f0605a'/><path d='M16 10.300h4.800L13.200 18.800z' fill='#a8262a'/><path d='M9.500 4.500h5L16 9.300H8z' fill='#ffd0ca'/></g></g><g transform='translate(.8 .2) rotate(9 12 22)'><g clip-path='url(#r)'><path d='M6.500 3h11L23 9.500 12 22 1 9.500z' fill='#4a0b10'/><path d='M7.200 4.500h9.600L21 9.300H3z' fill='#ffa39b'/><path d='M3.200 10.300H8L10.800 18.800z' fill='#d23a35'/><path d='M9 10.300h6L12 20z' fill='#f0605a'/><path d='M16 10.300h4.800L13.200 18.800z' fill='#a8262a'/><path d='M9.500 4.500h5L16 9.300H8z' fill='#ffd0ca'/></g></g>"
const GENERATIONAL := "<path d='M12 .8 15.300 8.100 23.200 9 17.300 14.300 18.900 22.200 12 18.200 5.100 22.200 6.700 14.300 .8 9 8.700 8.100z' fill='#5a3a04'/><path d='M12 3.200 14.500 9.100 20.700 9.800 16 14 17.300 20.100 12 17z' fill='#e2a21d'/><path d='M12 3.200 9.500 9.100 3.300 9.800 8 14 6.700 20.100 12 17z' fill='#ffd45e'/><path d='M12 3.200 9.500 9.100 12 12.200z' fill='#fff2c0'/><path d='M3.300 9.800 8 14 12 12.200z' fill='#f5bd3a'/><path d='M16 14 20.700 9.800 12 12.200z' fill='#c07f10'/>"
const GREAT := "<path d='M1.500 5.500 7 10 12 2 17 10 22.500 5.500 20.500 21.500h-17z' fill='#3b1a5e'/><path d='M3.400 8.600 7.400 11.900 12 4.700 16.600 11.900 20.600 8.600 19.500 16.500h-15z' fill='#ffd45e'/><path d='M12 4.700 16.600 11.900 20.600 8.600 19.500 16.500H12z' fill='#eeb02f'/><path d='M4.700 17.600h14.600l-.4 2.500H5.100z' fill='#b9853a'/><circle cx='12' cy='13.300' r='1.900' fill='#b98cff'/><circle cx='7.300' cy='14' r='1.200' fill='#e3d0ff'/><circle cx='16.700' cy='14' r='1.200' fill='#e3d0ff'/>"

static var _made := {}


static func of(name: String, size := 18) -> Texture2D:
	var key := "%s/%d" % [name, size]
	if not _made.has(key):
		_made[key] = _picture("<path d='%s' fill='none' stroke='#fff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/>" % PATHS[name], 24, size)
	return _made[key]


## The badge of a prospect who turned out to be a gem or a bust: a cut stone, or one that broke.
## A generational talent has a gold star, and the best of all time a crown.
static func verdict(name: String, size := 18) -> Texture2D:
	var key := "verdict/%s/%d" % [name, size]
	if not _made.has(key):
		_made[key] = _picture({"gem": GEM, "bust": BUST, "great": GREAT}.get(name, GENERATIONAL), 24, size)
	return _made[key]


static func _picture(inside: String, box: int, size: int) -> Texture2D:
	return DPITexture.create_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>%s</svg>" % [size, size, box, box, inside])


## The outlines and the patterns inside them that crests are made of.
const CREST_SHAPES: Array[String] = [
	"M12 1.500 21.500 4.500V12c0 5-3.800 8.600-9.500 10.500C6.300 20.600 2.500 17 2.500 12V4.500z",
	"M12 1.500a10.500 10.500 0 1 0 0 21a10.500 10.500 0 0 0 0-21z",
	"M3 2.500h18v12L12 22.500 3 14.500z",
	"M12 1.500 21.500 7v10L12 22.500 2.500 17V7z",
]
const CREST_PATTERNS: Array[String] = ["M-3 21 19 -1h9L6 27z", "M0 13.500l12 5.500 12-5.500V24H0z", "M0 0h24v7H0z", "M0 17h24v2.200H0zM0 20.500h24V24H0z"]


## A crest in the team's colors, for teams without a logo of their own. The same letter and style
## always look the same.
static func crest(primary: Color, secondary: Color, size: int, letter := "", style := 0) -> Texture2D:
	var key := "crest/%s/%s/%d/%s/%d" % [primary.to_html(false), secondary.to_html(false), size, letter, style]
	if not _made.has(key):
		var shape := CREST_SHAPES[style % CREST_SHAPES.size()]
		var pattern := CREST_PATTERNS[style / CREST_SHAPES.size() % CREST_PATTERNS.size()]
		var dark := primary.darkened(0.7).to_html(false)
		var inside := "<defs><clipPath id='c'><path d='%s'/></clipPath></defs><path d='%s' fill='#%s'/><path d='%s' fill='#%s' clip-path='url(#c)'/>" % [shape, shape, primary.to_html(false), pattern, secondary.to_html(false)]
		if letter != "":
			var glyph := _glyph(letter, Rect2(6.5, 6.3, 11, 11.2))
			inside += "<path d='%s' fill='#%s' stroke='#%s' stroke-width='2.400' stroke-linejoin='round'/><path d='%s' fill='#fff'/>" % [glyph, dark, dark, glyph]
		inside += "<path d='%s' fill='none' stroke='#%s' stroke-width='2.200'/><path d='%s' fill='none' stroke='#dde5ee' stroke-width='1'/>" % [shape, dark, shape]
		_made[key] = _picture(inside, 24, size)
	return _made[key]


## A letter of the heading font as an SVG path that fits in the area.
static func _glyph(letter: String, area: Rect2) -> String:
	var text := TextServerManager.get_primary_interface()
	var font: RID = UiKit.head_font.get_rids()[0]
	var shape := text.font_get_glyph_contours(font, 64, text.font_get_glyph_index(font, 64, letter.unicode_at(0), 0))
	if shape.is_empty() or (shape["points"] as PackedVector3Array).is_empty():
		return ""
	var points: PackedVector3Array = shape["points"]
	var bounds := Rect2(points[0].x, points[0].y, 0, 0)
	for point in points:
		bounds = bounds.expand(Vector2(point.x, point.y))
	var zoom := minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	var write := func(point: Vector3) -> String:
		var spot := area.get_center() + (Vector2(point.x, point.y) - bounds.get_center()) * zoom
		return "%.2f %.2f" % [spot.x, spot.y]
	var path := ""
	var first := 0
	for last: int in shape["contours"]:
		var count := last - first + 1
		# Starts on the outline itself. Many round letters begin with a point that only pulls on the curve.
		var start := 0
		while start < count - 1 and points[first + start].z != TextServer.CONTOUR_CURVE_TAG_ON:
			start += 1
		path += "M" + write.call(points[first + start])
		var i := 1
		while i <= count:
			var point := points[first + (start + i) % count]
			var next := points[first + (start + i + 1) % count]
			if point.z == TextServer.CONTOUR_CURVE_TAG_ON:
				path += "L" + write.call(point)
				i += 1
			elif point.z == TextServer.CONTOUR_CURVE_TAG_OFF_CUBIC:
				path += "C%s %s %s" % [write.call(point), write.call(next), write.call(points[first + (start + i + 2) % count])]
				i += 3
			else:
				# Between two curve points in a row the line goes through the middle.
				var on := next.z == TextServer.CONTOUR_CURVE_TAG_ON
				path += "Q%s %s" % [write.call(point), write.call(next if on else (point + next) / 2.0)]
				i += 2 if on else 1
		path += "z"
		first = last + 1
	return path
