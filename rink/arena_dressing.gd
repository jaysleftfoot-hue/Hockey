class_name ArenaDressing
extends Node3D
## What makes an arena its team's own: the painting on the walls, championship banners and whatever hangs from the roof.

const MOST_TITLES := 8
const MURAL_PIXELS := Vector2i(2048, 512)
const TITLE_PIXELS := Vector2i(256, 512)
## Nothing hangs lower than this, so that it never gets in front of a camera.
const LOWEST := 14.5

var _bowl: Bowl
var _design: Dictionary
var _walls: Array[float]
var _loop: PackedVector3Array
var _mesh: ArenaMesh
var _structure: ShaderMaterial
var _home: Team
var _crest: Texture2D


func build(bowl: Bowl, mesh: ArenaMesh, structure: ShaderMaterial, home: Team, crest: Texture2D) -> void:
	_bowl = bowl
	_design = bowl.design
	_walls = bowl.wall_offsets
	_loop = Bowl.plan(_design["corners"], _walls)
	_mesh = mesh
	_structure = structure
	_home = home
	_crest = crest
	var own_banner := TeamArt.picture(home, "banner")
	structure.set_shader_parameter("banner", own_banner)
	structure.set_shader_parameter("has_banner", own_banner != null)
	_build_mural()
	_build_titles()
	var decor: Dictionary = _design["decor"]
	var colors: Array[Color] = [ArenaDesign.color(decor["color"], home), ArenaDesign.color(decor["other"], home)]
	match decor["style"]:
		"pennants": _build_pennants(decor, colors)
		"lanterns": _build_lanterns(decor, colors)
		"neon": _build_neon(decor, colors)
		"drapes": _build_drapes(decor, colors)
		"streamers": _build_streamers(decor, colors)
		"sails": _build_sails(decor, colors)


func _height(p: Vector3) -> float:
	return Bowl.roof_height(_design, _walls, p)


# --- The painting on the walls ---

func _build_mural() -> void:
	var mural: Dictionary = _design["mural"]
	if mural["show"] == "none":
		return
	var places: Array[String] = []
	if _design["scoreboard"]["shape"] == "ends" and mural["walls"] == "ends":
		# The scoreboards hang there already.
		places.append("far")
		mural = mural.merged({"walls": "far"}, true)
	if mural["walls"] in ["ends", "all"]:
		places.append_array(["left", "right"])
	if mural["walls"] in ["far", "all"]:
		places.append("far")
	var wall: Dictionary = _design["wall"]
	var painted := false
	for side in places:
		if (wall[side] if wall[side] else wall["material"]) == "glass":
			continue
		painted = _paint_wall(side, mural) or painted
	if not painted:
		return
	var own := TeamArt.picture(_home, "wall")
	_structure.set_shader_parameter("mural", own if own else _draw_mural(mural))


## Puts the painting in the middle of a wall, above the band behind the last row. False if there is no room.
func _paint_wall(side: String, mural: Dictionary) -> bool:
	var middle := Vector3(0, 0, -Bowl.HALF_WIDTH - _walls[3])
	if side != "far":
		middle = Vector3((Bowl.HALF_LENGTH + _walls[0]) if side == "right" else -(Bowl.HALF_LENGTH + _walls[2]), 0, 0)
	var top := _height(middle) - 1.6
	if _design["roof"]["shape"] == "sawtooth":
		top = maxf(_design["roof"]["height"], 15.0) - 0.8
	var bottom: float = _bowl.wall_levels.get(side, 0.0) + (4.4 if _design["wall"]["band"] else 2.4)
	var tall := minf(top - bottom, mural["height"])
	if tall < 1.5:
		return false
	bottom += (top - bottom - tall) * 0.4
	var half := tall * MURAL_PIXELS.x / MURAL_PIXELS.y * 0.5
	var line := _wall_line(middle, half)
	var paint := ArenaDesign.color(mural["back"] if mural["back"] else _design["wall"]["color"], _home)
	var length := 0.0
	for i in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	var walked := 0.0
	for i in line.size() - 1:
		var step := line[i].distance_to(line[i + 1])
		var low := Vector3.UP * bottom
		var high := Vector3.UP * (bottom + tall)
		_mesh.quad(line[i] + high, line[i + 1] + high, line[i + 1] + low, line[i] + low, paint, ArenaMesh.Kind.MURAL,
			Rect2(walked / length, 0.0, step / length, 1.0), 1.0 if mural["back"] else 0.0)
		walked += step
	return true


## Points along the wall to both sides of a place on it, a little in front of the wall. Runs from left to right as seen from the ice.
func _wall_line(middle: Vector3, half: float) -> PackedVector3Array:
	var total := 0.0
	var starts := PackedFloat32Array()
	var best := INF
	var center := 0.0
	for i in _loop.size():
		var a := _loop[i]
		var b := _loop[(i + 1) % _loop.size()]
		starts.append(total)
		var near := Geometry3D.get_closest_point_to_segment(middle, a, b)
		if near.distance_to(middle) < best:
			best = near.distance_to(middle)
			center = total + a.distance_to(near)
		total += a.distance_to(b)
	var at := func(along: float) -> Vector3:
		along = fposmod(along, total)
		var i := starts.size() - 1
		while starts[i] > along:
			i -= 1
		return _loop[i].move_toward(_loop[(i + 1) % _loop.size()], along - starts[i])
	var points := PackedVector3Array()
	var pieces := ceili(half * 2.0 / 0.8)
	for k in pieces + 1:
		points.append(at.call(center - half + half * 2.0 * k / pieces))
	return Bowl._pushed(points, -0.14)


func _draw_mural(mural: Dictionary) -> Texture2D:
	var viewport := _new_viewport(MURAL_PIXELS)
	var behind := ArenaDesign.color(mural["back"] if mural["back"] else _design["wall"]["color"], _home)
	var ink := ArenaDesign.color(mural["words"], _home) if mural["words"] else _clearest(behind)
	var parts: String = mural["show"]
	var words := Rect2(24, 0, MURAL_PIXELS.x - 48, MURAL_PIXELS.y)
	if parts != "name":
		var logo := TeamArt.logo(_home)
		var picture := TextureRect.new()
		picture.texture = logo if logo else _crest
		picture.modulate = Color.WHITE if logo else ink
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size = Vector2(472, 472)
		picture.position = Vector2(20 if parts == "both" else (MURAL_PIXELS.x - 472) / 2, 20)
		viewport.add_child(picture)
		words = Rect2(530, 0, MURAL_PIXELS.x - 550, MURAL_PIXELS.y)
	if parts != "crest":
		var font := TeamArt.font(_home)
		if mural["text"]:
			JerseyPrints.add_text(viewport, (mural["text"] as String).to_upper(), words, 330, ink, 0, font)
		else:
			JerseyPrints.add_text(viewport, _home.city.to_upper(), Rect2(words.position + Vector2(0, 18), Vector2(words.size.x, 150)), 124, ink, 0, font)
			JerseyPrints.add_text(viewport, _home.name.to_upper(), Rect2(words.position + Vector2(0, 150), Vector2(words.size.x, 350)), 300, ink, 0, font)
	return viewport.get_texture()


## The team color that is easiest to read on a wall, or white or black if neither is.
func _clearest(behind: Color) -> Color:
	var best := Color.WHITE if behind.get_luminance() < 0.45 else Color(0.06, 0.06, 0.07)
	for name: String in ["accent", "primary", "secondary"]:
		var option := ArenaDesign.color(name, _home)
		if absf(option.get_luminance() - behind.get_luminance()) > 0.28:
			return option
	return best


# --- Championship banners. ArenaRoof hangs them. ---

func _build_titles() -> void:
	if _home.titles.is_empty():
		return
	var viewport := _new_viewport(Vector2i(TITLE_PIXELS.x * MOST_TITLES, TITLE_PIXELS.y))
	var shown := _home.titles.slice(-MOST_TITLES)
	for i in shown.size():
		var left := i * TITLE_PIXELS.x
		JerseyPrints.add_text(viewport, _home.city.to_upper(), Rect2(left + 22, 40, TITLE_PIXELS.x - 44, 60), 48)
		JerseyPrints.add_text(viewport, "CHAMPIONS", Rect2(left + 18, 130, TITLE_PIXELS.x - 36, 90), 70)
		JerseyPrints.add_text(viewport, str(shown[i]), Rect2(left + 18, 240, TITLE_PIXELS.x - 36, 200), 130)
	_structure.set_shader_parameter("titles", viewport.get_texture())


func _new_viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	JerseyPrints.draw_soon(viewport)
	add_child(viewport)
	return viewport


# --- Hanging decorations ---

## The wall in a direction from the middle of the ice.
func _reach(angle: float) -> Vector3:
	var toward := Vector2.from_angle(angle)
	for i in _loop.size():
		var a := _loop[i]
		var b := _loop[(i + 1) % _loop.size()]
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, toward * 200.0, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if hit != null:
			return Vector3(hit.x, 0, hit.y)
	return Vector3(toward.x, 0, toward.y) * 40.0


## Points of a line hung between the middle of the roof and the wall, sagging a little.
func _hung(angle: float, drop: float, sag: float, pieces: int) -> PackedVector3Array:
	var outer := _reach(angle) * 0.97
	var inner := outer.normalized() * 9.0
	var from := inner + Vector3.UP * maxf(_height(inner) - drop * 0.5, LOWEST + sag)
	var to := outer + Vector3.UP * maxf(_height(outer) - drop, LOWEST + sag)
	var points := PackedVector3Array()
	for k in pieces + 1:
		var t := k / float(pieces)
		var p := from.lerp(to, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		p.y = minf(p.y, _height(p) - 0.4)
		points.append(p)
	return points


func _build_pennants(decor: Dictionary, colors: Array[Color]) -> void:
	for i: int in decor["count"]:
		var line := _hung((i + 0.5) / decor["count"] * TAU, decor["drop"], 1.6, 18)
		for k in line.size() - 1:
			_mesh.beam(line[k], line[k + 1], 0.03, Color(0.2, 0.2, 0.22))
			var a := line[k].lerp(line[k + 1], 0.12)
			var b := line[k].lerp(line[k + 1], 0.88)
			var tip := (a + b) * 0.5 - Vector3.UP * 1.35
			_mesh.quad(a, b, tip, tip, colors[k % 2], ArenaMesh.Kind.CLOTH, Rect2(0, 0, 1, 1))


func _build_lanterns(decor: Dictionary, colors: Array[Color]) -> void:
	var count: int = decor["count"]
	var columns := maxi(ceili(count / 3.0), 1)
	for i in count:
		var row := i / columns - 1
		var p := Vector3(((i % columns) + 0.5 - columns * 0.5) * 62.0 / columns, 0, row * 13.0)
		# Clear of the scoreboard.
		if absf(p.x) < 8.0 and row == 0:
			continue
		var top := _height(p)
		p.y = maxf(top - decor["drop"] - 1.2 * (i % 2), LOWEST + 1.0)
		_mesh.beam(p + Vector3.UP * 0.9, Vector3(p.x, top, p.z), 0.05, Color(0.08, 0.08, 0.08))
		_mesh.box(p, Vector3(0.85, 1.3, 0.85), colors[0].lerp(Color(1.0, 0.8, 0.45), 0.35), ArenaMesh.Kind.GLOW, Basis(Vector3.UP, i * 0.7), 1.7)
		for y: float in [-0.72, 0.0, 0.72]:
			_mesh.box(p + Vector3.UP * y, Vector3(1.05, 0.12, 1.05), colors[1].darkened(0.7), ArenaMesh.Kind.METAL, Basis(Vector3.UP, i * 0.7))


## Glowing tubes along the walls and the fronts of the balconies.
func _build_neon(decor: Dictionary, colors: Array[Color]) -> void:
	var rings: Array[Array] = []
	var level := 0.0
	for side: String in _bowl.wall_levels:
		level = maxf(level, _bowl.wall_levels[side])
	for k in 2:
		rings.append([_walls, level + 4.6 + k * 0.9])
	for row in Bowl._all_rows(_design):
		if row["row"] == 0 and row["tier"] > 0 and row["sides"].size() == 6:
			var out: float = row["offset"] - _design["tiers"][row["tier"]]["depth"] * 0.5 - 0.12
			var around: Array[float] = [out, out, out, out]
			rings.append([around, row["height"] - 0.94])
	for i in rings.size():
		var loop := Bowl.plan(_design["corners"], rings[i][0])
		loop.append(loop[0])
		var line := Bowl._pushed(loop, -0.2)
		for k in line.size() - 1:
			if rings[i][1] < _height(line[k]) - 0.5:
				_mesh.beam(line[k] + Vector3.UP * rings[i][1], line[k + 1] + Vector3.UP * rings[i][1], 0.13, colors[i % 2], ArenaMesh.Kind.GLOW, 0.0, 2.6)
	# Rings of light under the roof.
	for k in 3:
		var around := PackedVector3Array()
		for i in 41:
			var p := Vector3(cos(i / 40.0 * TAU) * (12.0 + k * 7.0), 0, sin(i / 40.0 * TAU) * (6.0 + k * 5.0))
			around.append(p + Vector3.UP * maxf(_height(p) - decor["drop"], LOWEST))
		for i in 40:
			_mesh.beam(around[i], around[i + 1], 0.16, colors[k % 2], ArenaMesh.Kind.GLOW, 0.0, 2.6)


## Long cloths down the walls behind the last row.
func _build_drapes(decor: Dictionary, colors: Array[Color]) -> void:
	var count: int = decor["count"]
	for i in count:
		var angle := (i + 0.5) / count * TAU
		var p := _reach(angle)
		# The painting has the middle of the end walls to itself.
		if absf(p.z) < 11.0 and _design["mural"]["show"] != "none":
			continue
		var line := _wall_line(p, 0.9)
		var top := _height(p) - 0.8
		var level: float = _bowl.wall_levels.get("far" if p.z < 0.0 else "near", 0.0)
		var bottom := maxf(level + 2.3, top - 9.0)
		if top - bottom < 2.0:
			continue
		for k in line.size() - 1:
			_mesh.quad(line[k] + Vector3.UP * top, line[k + 1] + Vector3.UP * top, line[k + 1] + Vector3.UP * bottom, line[k] + Vector3.UP * bottom,
				colors[i % 2], ArenaMesh.Kind.CLOTH, Rect2(k * 0.8, 0, 0.8, 5))


## Wide ribbons of cloth from the middle of the roof to the walls.
func _build_streamers(decor: Dictionary, colors: Array[Color]) -> void:
	for i: int in decor["count"]:
		var line := _hung((i + 0.5) / decor["count"] * TAU, decor["drop"], 2.4, 14)
		var side := (line[-1] - line[0]).cross(Vector3.UP).normalized()
		for k in line.size() - 1:
			var wide := lerpf(0.5, 1.3, k / 14.0)
			var wider := lerpf(0.5, 1.3, (k + 1) / 14.0)
			_mesh.quad(line[k] - side * wide, line[k] + side * wide, line[k + 1] + side * wider, line[k + 1] - side * wider, colors[i % 2], ArenaMesh.Kind.CLOTH, Rect2(0, k, wide * 2.0, 1))


## Three-cornered cloths stretched under the roof.
func _build_sails(decor: Dictionary, colors: Array[Color]) -> void:
	var count: int = decor["count"]
	for i in count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := (i / 2 - (count / 2 - 1) * 0.5) * 60.0 / maxf(count / 2.0, 1.0)
		var corners: Array[Vector3] = [Vector3(x - 4.5, 0, side * 7.5), Vector3(x + 4.0, 0, side * 9.0), Vector3(x + 1.0, 0, side * 19.0)]
		var drops: Array[float] = [0.4, 2.2, 1.0]
		for k in 3:
			corners[k].y = maxf(_height(corners[k]) - decor["drop"] - drops[k], LOWEST + 1.0 - drops[k] * 0.3)
			_mesh.beam(corners[k], Vector3(corners[k].x, _height(corners[k]), corners[k].z), 0.04, Color(0.5, 0.5, 0.52))
		_mesh.quad(corners[0], corners[1], corners[2], corners[2], colors[(i / 2) % 2], ArenaMesh.Kind.CLOTH, Rect2(0, 0, 4, 6))
