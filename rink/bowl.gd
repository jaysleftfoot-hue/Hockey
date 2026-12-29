class_name Bowl
extends Node3D
## The arena around the rink: stands, crowd, advertising boards, glass posts and lights.
## Call dress() to build the home team's arena; what it looks like comes from an ArenaDesign.

const HALF_LENGTH := 30.48
const HALF_WIDTH := 12.954
const CORNER_RADIUS := 8.534

const SEAT_WIDTH := 0.56
const STAND_WIDTH := 0.47
const AISLE := 0.62
const OPENING := 1.35
## Rows an entrance into the stands takes up.
const OPENING_ROWS := 5
const FRONT_HEIGHT := 1.0
## Length of one tooth of a factory roof, and the distance between the ridges of a tent.
const TOOTH := 11.0
const RIDGE := 17.0
## The crowd is split into this many sections, so the ones out of view cost nothing.
const CROWD_SECTIONS := 12
## Fans from this row back are made of fewer triangles.
const SIMPLE_FANS_ROW := 6

const AD_SIZE := Vector2(5.0, 0.62)
## Where ads go along the boards, clear of the gates.
const AD_PLACES_FAR: Array[float] = [-18.7, -13.2, -5.65, 5.65, 13.2, 18.7]
const AD_PLACES_NEAR: Array[float] = [-18.6, -13.1, -7.6, 0.0, 7.6, 13.1, 18.6]
const AD_PIXELS := Vector2i(1024, 127)
const CROWD_SHADER := preload("res://rink/crowd.gdshader")
const STRUCTURE_SHADER := preload("res://rink/structure.gdshader")

var design := {}
## Where the walls stand: distance out from the boards on the right, near, left and far sides.
var wall_offsets: Array[float] = [20.0, 20.0, 20.0, 20.0]
## The height of the floor behind the last row, by side.
var wall_levels := {}

var _home: Team
var _mesh := ArenaMesh.new()
var _structure := ShaderMaterial.new()
var _crowd_material := ShaderMaterial.new()
var _excitement := 0.0
var _roof: ArenaRoof
var _fan_spots: Array[PackedFloat32Array] = []


func _ready() -> void:
	_crowd_material.shader = CROWD_SHADER
	_structure.shader = STRUCTURE_SHADER
	_structure.set_shader_parameter("grain", Rink.grain())
	_build_glass_posts()


## Builds the home team's arena and fills it with fans of both teams and the sponsors.
func dress(home: Team, away: Team, sponsors: Array[Dictionary], crest: Texture2D = null) -> void:
	_home = home
	design = ArenaDesign.for_team(home)
	for part: String in ["house_light", "ice_light"]:
		_structure.set_shader_parameter(part, design[part])
	var tint := Color.from_string(design["tint"], Color.WHITE).srgb_to_linear()
	_structure.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
	_structure.set_shader_parameter("crest", crest)
	_crowd_material.set_shader_parameter("brightness", design["crowd_light"])
	_crowd_material.set_shader_parameter("light_tint", Vector3(tint.r, tint.g, tint.b))
	_build_stands(home, away)
	_roof = ArenaRoof.new()
	add_child(_roof)
	_roof.build(self, _mesh, _structure, home)
	var dressing := ArenaDressing.new()
	add_child(dressing)
	dressing.build(self, _mesh, _structure, home, crest)
	add_child(_mesh.instance(_structure))
	_mesh = ArenaMesh.new()
	_build_ads(sponsors, TeamArt.ads(home))


## Matches the view through big windows to the weather outside.
func show_sky(weather: Dictionary) -> void:
	var day := clampf(remap(weather["sun_height"], -8.0, 4.0, 0.0, 1.0), 0.0, 1.0)
	var gray := smoothstep(0.6, 1.0, float(weather["cloud"]))
	var low := Color(0.05, 0.045, 0.06).lerp(Color(0.40, 0.36, 0.36), day).lerp(Color(0.07, 0.07, 0.08).lerp(Color(0.36, 0.38, 0.40), day), gray)
	var high := Color(0.008, 0.014, 0.04).lerp(Color(0.16, 0.28, 0.48), day).lerp(Color(0.05, 0.05, 0.06).lerp(Color(0.30, 0.32, 0.35), day), gray)
	_structure.set_shader_parameter("sky_low", Vector3(low.r, low.g, low.b))
	_structure.set_shader_parameter("sky_high", Vector3(high.r, high.g, high.b))


func set_score(text: String) -> void:
	_roof.set_score(text)


## Eases the crowd towards sitting (0) or jumping (1).
func cheer(amount: float, delta: float) -> void:
	_excitement = move_toward(_excitement, amount, delta * (2.0 if amount > _excitement else 0.35))
	_crowd_material.set_shader_parameter("excitement", _excitement)
	_structure.set_shader_parameter("excitement", _excitement)


## Where the match camera stands. It is lifted if a steep stand would get in its way.
func camera_offset() -> Vector3:
	var camera: Dictionary = design["camera"]
	var place := Vector3(0, camera["height"], camera["back"])
	# It looks over the heads in front of it at everything up to a metre from the near boards.
	var nearest := HALF_WIDTH - 1.0
	for row in _all_rows(design):
		var z: float = HALF_WIDTH + row["offset"]
		if row["sides"].has("near") and z < place.z + 1.0:
			place.y = maxf(place.y, (row["height"] + 1.6) * (place.z - nearest) / (z - nearest) if z < place.z else row["height"] + 2.2)
	return place


# --- Floor plan ---

## The rink's outline pushed outwards, as a closed loop.
static func outline(offset: float, steps := 10) -> PackedVector3Array:
	var points := PackedVector3Array()
	var inset := Vector2(HALF_LENGTH - CORNER_RADIUS, HALF_WIDTH - CORNER_RADIUS)
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for corner in 4:
		for i in steps + 1:
			var angle := (corner + i / float(steps)) * PI / 2.0
			var p := inset * corners[corner] + Vector2.from_angle(angle) * (CORNER_RADIUS + offset)
			points.append(Vector3(p.x, 0, p.y))
	return points


## The outline of the stands or walls, pushed out from the boards by a distance for each of the right, near, left and
## far sides. Whatever the offsets, point i always lies on the same line running back from the ice.
static func plan(corners: String, out: Array[float]) -> PackedVector3Array:
	var points := PackedVector3Array()
	var inset := Vector2(HALF_LENGTH - CORNER_RADIUS, HALF_WIDTH - CORNER_RADIUS)
	var signs: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var bends := PackedVector2Array()
	var marks: Array = [[11.0, 0.0, -11.0], []]
	match corners:
		"square":
			bends = PackedVector2Array([Vector2(1, 1)])
			marks = [[22.0, 11.0, 0.0, -11.0, -22.0], [5.0, -5.0]]
		"cut":
			bends = PackedVector2Array([Vector2(1, 0.4142), Vector2(0.4142, 1)])
			marks = [[12.0, 0.0, -12.0], [0.0]]
		_:
			for i in 9:
				bends.append(Vector2.from_angle(i * PI / 16.0))
	for corner in 4:
		var turn := corner * PI / 2.0
		var reach := Vector2(CORNER_RADIUS + out[0 if corner in [0, 3] else 2], CORNER_RADIUS + out[1 if corner < 2 else 3])
		for bend in bends:
			var p := inset * signs[corner] + bend.rotated(turn) * reach
			points.append(Vector3(p.x, 0, p.y))
		# The straight side that follows this corner.
		for mark: float in marks[corner % 2]:
			if corner % 2 == 0:
				points.append(Vector3(mark * signs[corner].x, 0, signs[corner].y * HALF_WIDTH + signs[corner].y * out[1 if corner < 2 else 3]))
			else:
				points.append(Vector3(signs[corner].x * (HALF_LENGTH + out[2 if corner == 1 else 0]), 0, mark * signs[corner].y))
	return points


## The blocks of seats: which points of the plan each runs between, and which side of the rink it is on.
static func blocks(corners: String) -> Array[Dictionary]:
	var bends := 1 if corners == "square" else (2 if corners == "cut" else 9)
	var straight := Vector2i(5, 2) if corners == "square" else (Vector2i(3, 1) if corners == "cut" else Vector2i(3, 0))
	var marks: Array[int] = []
	var at := 0
	var total := 0
	for corner in 4:
		total += bends + straight[corner % 2]
	for corner in 4:
		for i in ([0, 4, 8] if bends == 9 else range(bends)):
			marks.append(at + i)
		at += bends
		for i in straight[corner % 2]:
			marks.append(at + i)
		at += straight[corner % 2]
	var points := plan(corners, [4.0, 4.0, 4.0, 4.0])
	var found: Array[Dictionary] = []
	for i in marks.size():
		var from := marks[i]
		var to := marks[(i + 1) % marks.size()]
		var span := (to - from + total) % total
		var middle := (points[from] + points[to]) * 0.5
		var side := ""
		var in_corner := absf(middle.x) > HALF_LENGTH - CORNER_RADIUS and absf(middle.z) > HALF_WIDTH - CORNER_RADIUS
		if corners == "cut":
			in_corner = absf(points[from].x) > 22.0 and absf(points[to].x) > 22.0 and absf(points[from].z) > 5.0 and absf(points[to].z) > 5.0
		if in_corner:
			side = "right corners" if middle.x > 0.0 else "left corners"
		elif absf(middle.z) > HALF_WIDTH:
			side = "near" if middle.z > 0.0 else "far"
		else:
			side = "right" if middle.x > 0.0 else "left"
		# The front rows make way here for the benches and penalty boxes.
		var makes_room := side in ["near", "far"] and absf(middle.x) < Benches.ROOM_LENGTH
		found.append({"from": from, "count": span + 1, "side": side, "makes_room": makes_room, "far_corner": in_corner and middle.z < 0.0})
	return found


static func _sides(tier: Dictionary) -> Dictionary:
	var sides := {}
	for side: Variant in tier["sides"]:
		match str(side):
			"all":
				for each: String in ["near", "far", "left", "right", "left corners", "right corners"]:
					sides[each] = true
			"corners":
				sides["left corners"] = true
				sides["right corners"] = true
			_:
				sides[str(side)] = true
	return sides


## Whether a block of seats has this row.
static func _has_row(block: Dictionary, row: Dictionary, depth: float) -> bool:
	return (row["sides"].has(block["side"]) or (block["far_corner"] and row["sides"].has("far corners"))) and not (block["makes_room"] and float(row["offset"]) - depth * 0.5 < Benches.ROOM)


## Every row from the ice up: its distance behind the boards, the height of its floor, and its tier.
static func _all_rows(from: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var offset: float = from["first_row"]
	var height: float = from["first_height"]
	var number := 0
	for t in (from["tiers"] as Array).size():
		var tier: Dictionary = from["tiers"][t]
		var sides := _sides(tier)
		var ground: bool = t == 0 or tier["from_ice"]
		if ground:
			offset = from["first_row"]
			height = from["first_height"]
		else:
			offset += tier["gap"] + tier["depth"]
			height += tier["lift"]
		for r: int in tier["rows"]:
			if r > 0:
				offset += tier["depth"]
				height += tier["rise"]
			rows.append({"offset": offset, "height": height, "tier": t, "row": r, "sides": sides, "number": r if ground else number, "ground": ground})
			number += 1
	return rows


## Where the walls stand, given how far back the rows on each side reach.
static func walls_for(from: Dictionary) -> Array[float]:
	var out: Array[float] = [4.5, 4.5, 4.5, 4.5]
	var gap: float = from["wall"]["gap"]
	var touching := {"right": [0], "near": [1], "left": [2], "far": [3], "right corners": [0, 1, 3], "left corners": [2, 1, 3], "far corners": [0, 2, 3]}
	for row in _all_rows(from):
		for side: String in row["sides"]:
			for i: int in touching.get(side, []):
				out[i] = maxf(out[i], row["offset"] + 0.5 + gap)
	# Room for the camera and its operator.
	out[1] = maxf(out[1], from["camera"]["back"] - HALF_WIDTH + 3.0)
	return out


# --- Stands ---

func _build_stands(home: Team, away: Team) -> void:
	var corners: String = design["corners"]
	var rows := _all_rows(design)
	wall_offsets = walls_for(design)
	var wall_line := plan(corners, wall_offsets)
	var lines := {}
	var line := func(offset: float) -> PackedVector3Array:
		if not lines.has(offset):
			lines[offset] = plan(corners, [offset, offset, offset, offset])
		return lines[offset]
	var floor_color := ArenaDesign.color(design["floor"], home)
	var floor_edge: PackedVector3Array = line.call(0.12)
	var all_blocks := blocks(corners)
	for i in CROWD_SECTIONS * 2:
		_fan_spots.append(PackedFloat32Array())
	var fans := _Fans.new(home, away, design["fans"])

	for b in all_blocks.size():
		var block := all_blocks[b]
		var before := all_blocks[(b - 1 + all_blocks.size()) % all_blocks.size()]
		var after := all_blocks[(b + 1) % all_blocks.size()]
		var section := b * CROWD_SECTIONS / all_blocks.size()
		# The floor in front of the first row, and out to the wall where there are no seats.
		var reached := floor_edge
		var level := 0.0
		var last_tier := -1
		for index in rows.size():
			var row := rows[index]
			var t: int = row["tier"]
			var tier: Dictionary = design["tiers"][t]
			var depth: float = tier["depth"]
			if not _has_row(block, row, depth):
				continue
			var y: float = row["height"]
			var front: PackedVector3Array = line.call(row["offset"] - depth * 0.5)
			var back: PackedVector3Array = line.call(row["offset"] + depth * 0.5)
			var front_part := _part(front, block)
			var back_part := _part(back, block)
			if t != last_tier:
				_build_tier_front(block, tier, last_tier, reached, level, front_part, y, line, row["offset"] - depth * 0.5, floor_color)
				last_tier = t
				level = y
			var opening: int = tier["openings"]
			var in_row: int = row["row"] - opening
			var open_rows := mini(OPENING_ROWS, tier["rows"] - opening - 1)
			var has_opening := opening >= 0 and in_row >= 0 and in_row < open_rows
			# A block next to one without seats simply ends; otherwise half an aisle runs along each edge.
			var joined: Array[bool] = [_has_row(before, row, depth), _has_row(after, row, depth)]
			var trims: Array[float] = [0.0, 0.0]
			for end in 2:
				if joined[end]:
					trims[end] = OPENING if has_opening and _opens(block, b + end) else AISLE
			var seat_front := _trimmed(front_part, trims)
			var seat_back := _trimmed(back_part, trims)
			var concrete := floor_color
			_mesh.strip(_raised(seat_front, level if row["row"] > 0 else y), _raised(seat_front, y), concrete.darkened(0.25))
			_mesh.strip(_raised(seat_front, y), _raised(seat_back, y), concrete.darkened(0.45))
			for end in 2:
				_build_row_end(block, end, tier, row, joined[end], trims[end], front_part, back_part, seat_front, seat_back, level, y, in_row, open_rows, has_opening and trims[end] == OPENING, concrete)
			_build_seats(block, tier, row, line, trims, home)
			_fill_row(block, tier, row, line, trims, section, fans)
			reached = back
			level = y
		# From the last row to the wall.
		var end_line := _part(reached, block)
		var wall := _part(wall_line, block)
		_mesh.strip(_raised(end_line, level), _raised(wall, level), floor_color)
		_build_wall(block, wall, level, home)
		if last_tier >= 0:
			_build_back_rail(end_line, level)
	if design["resurfacer"]:
		_build_resurfacer()
	add_child(Benches.build(_mesh, home, away))
	for spot in Benches.officials():
		_fan_spots[0].append_array([-1.0, 0.0, 0.0, spot.x, 0.0, 1.0, 0.0, spot.y, 0.0, 0.0, -1.0, spot.z, 0.03, 0.03, 0.04, 0.5])
	_show_crowd()


## An ice machine parked in the open corner beyond the right-hand goal.
func _build_resurfacer() -> void:
	var turn := Basis(Vector3.UP, 0.9)
	var at := Vector3(HALF_LENGTH - 0.6, 0.0, -HALF_WIDTH - 0.6)
	var paint := ArenaDesign.color("primary", _home)
	var dark := Color(0.08, 0.08, 0.09)
	for part: Array in [
		[Vector3(0, 0.95, 0), Vector3(3.6, 0.9, 2.0), paint], [Vector3(-1.0, 1.75, 0), Vector3(1.7, 0.8, 1.9), Color(0.9, 0.91, 0.92)],
		[Vector3(0.9, 1.65, 0), Vector3(0.9, 0.5, 0.8), dark], [Vector3(1.0, 2.05, 0), Vector3(0.12, 0.7, 0.6), dark],
		[Vector3(2.1, 0.45, 0), Vector3(0.7, 0.5, 2.2), Color(0.75, 0.76, 0.78)], [Vector3(-0.9, 0.42, 0), Vector3(0.85, 0.84, 2.1), dark],
		[Vector3(1.0, 0.42, 0), Vector3(0.85, 0.84, 2.1), dark], [Vector3(0, 1.1, 0), Vector3(3.64, 0.12, 2.04), Color.WHITE]]:
		_mesh.box(at + turn * (part[0] as Vector3), part[1], part[2], ArenaMesh.Kind.PLAIN, turn)


## The wall or gallery front below a tier, with the walkway and suites tucked under it.
func _build_tier_front(block: Dictionary, tier: Dictionary, last_tier: int, reached: PackedVector3Array, level: float,
		front: PackedVector3Array, y: float, line: Callable, front_offset: float, floor_color: Color) -> void:
	var color := ArenaDesign.color(tier["front_color"], _home)
	var kind: int = ArenaMesh.MATERIALS.get(tier["front"], 0)
	var behind := _part(reached, block)
	if last_tier < 0:
		# The lowest seats stand on a low wall behind the boards' walkway.
		_mesh.strip(_raised(behind, 0.0), _raised(front, 0.0), floor_color)
		_mesh.strip(_raised(front, 0.0), _raised(front, y), color, kind)
		if y > 2.0:
			_build_rail(front, y)
		return
	var under := y - FRONT_HEIGHT
	if under < level + 1.9:
		# Too low to walk under, so it is a solid step up.
		_mesh.strip(_raised(behind, level), _raised(front, level), floor_color)
		_mesh.strip(_raised(front, level), _raised(front, y), color, kind)
	else:
		var suites: float = tier["suites"]
		var wall_offset := front_offset + (0.5 if suites > 0.0 else 1.6)
		var inner: PackedVector3Array = line.call(wall_offset)
		var walls := _part(inner, block)
		# Under a balcony the wall stands behind the rows below it.
		if absf(walls[0].z) + absf(walls[0].x) < absf(behind[0].z) + absf(behind[0].x) + 0.8:
			walls = _pushed(behind, 1.0)
		_mesh.strip(_raised(behind, level), _raised(walls, level), floor_color)
		_mesh.strip(_raised(front, under), _raised(walls, under), color.darkened(0.4))
		if suites > 0.0:
			var top := minf(level + 0.9 + suites, under)
			_mesh.strip(_raised(walls, level), _raised(walls, level + 0.9), color, kind)
			_mesh.strip(_raised(walls, level + 0.9), _raised(walls, top), ArenaDesign.color(tier["suite_color"], _home), ArenaMesh.Kind.SUITE, 0.0, top - level - 0.9)
			_mesh.strip(_raised(walls, top), _raised(walls, under), color, kind)
		else:
			_mesh.strip(_raised(walls, level), _raised(walls, under), color.darkened(0.25), kind)
		if tier["columns"]:
			var foot := front[0].lerp(walls[0], 0.35)
			_mesh.beam(foot + Vector3.UP * level * 0.6, foot + Vector3.UP * under, 0.32, ArenaDesign.color(design["frames"]["color"], _home).lightened(0.1))
	_mesh.strip(_raised(front, under if under >= level + 1.9 else y), _raised(front, y), color, kind)
	if tier["ribbon"]:
		var shown := _pushed(front, -0.06)
		_mesh.strip(_raised(shown, y - 0.86), _raised(shown, y - 0.12), Color.WHITE, ArenaMesh.Kind.RIBBON, 1.0)
	if tier["rail"]:
		_build_rail(front, y)


func _build_rail(points: PackedVector3Array, y: float) -> void:
	var color := Color(0.62, 0.64, 0.67)
	for i in points.size() - 1:
		_mesh.beam(points[i] + Vector3.UP * (y + 0.85), points[i + 1] + Vector3.UP * (y + 0.85), 0.05, color)
		_mesh.beam(points[i] + Vector3.UP * (y + 0.45), points[i + 1] + Vector3.UP * (y + 0.45), 0.03, color)
		var posts := maxi(roundi(points[i].distance_to(points[i + 1]) / 2.2), 1)
		for k in posts:
			var foot := points[i].lerp(points[i + 1], k / float(posts)) + Vector3.UP * y
			_mesh.beam(foot, foot + Vector3.UP * 0.85, 0.045, color)


func _build_back_rail(points: PackedVector3Array, y: float) -> void:
	for i in points.size() - 1:
		_mesh.beam(points[i] + Vector3.UP * (y + 1.0), points[i + 1] + Vector3.UP * (y + 1.0), 0.06, Color(0.5, 0.52, 0.55))


## The edge of a block of seats on one row: steps, the side of an entrance, or the end of the stand.
func _build_row_end(block: Dictionary, end: int, tier: Dictionary, row: Dictionary, joined: bool, trim: float, front: PackedVector3Array, back: PackedVector3Array,
		seat_front: PackedVector3Array, seat_back: PackedVector3Array, level: float, y: float, in_row: int, open_rows: int, open: bool, concrete: Color) -> void:
	var i := 0 if end == 0 else front.size() - 1
	var up := Vector3.UP
	if not joined:
		var bottom: float = 0.0 if row["ground"] else y - FRONT_HEIGHT - row["row"] * tier["rise"]
		_mesh.quad(front[i] + up * bottom, back[i] + up * bottom, back[i] + up * y, front[i] + up * y, ArenaDesign.color(tier["front_color"], _home), ArenaMesh.MATERIALS.get(tier["front"], 0))
		return
	var light := concrete.lightened(0.22)
	if open:
		var floor_y: float = y - in_row * tier["rise"]
		_mesh.quad(front[i] + up * floor_y, seat_front[i] + up * floor_y, seat_back[i] + up * floor_y, back[i] + up * floor_y, concrete)
		_mesh.quad(seat_front[i] + up * floor_y, seat_back[i] + up * floor_y, seat_back[i] + up * (y + 0.35), seat_front[i] + up * (y + 0.35), concrete.lightened(0.35))
		if in_row == open_rows - 1:
			var top: float = y + tier["rise"]
			_mesh.quad(back[i] + up * floor_y, seat_back[i] + up * floor_y, seat_back[i] + up * top, back[i] + up * top, Color(1.0, 0.86, 0.62), ArenaMesh.Kind.PORTAL)
			_mesh.beam(back[i] + up * (top + 0.75), seat_back[i] + up * (top + 0.75), 0.06, Color(0.65, 0.66, 0.68))
			_mesh.beam(back[i] + up * top, seat_back[i] + up * top, 0.24, concrete.lightened(0.4))
		return
	# Two steps for each row, with a bright edge.
	var half := (level + y) * 0.5
	if row["row"] == 0:
		half = y
	var middle_edge := front[i].lerp(back[i], 0.5)
	var middle_seat := seat_front[i].lerp(seat_back[i], 0.5)
	_mesh.quad(front[i] + up * (level if row["row"] > 0 else y), seat_front[i] + up * (level if row["row"] > 0 else y), seat_front[i] + up * y, front[i] + up * y, light.darkened(0.3))
	_mesh.quad(front[i] + up * y, seat_front[i] + up * y, middle_seat + up * y, middle_edge + up * y, light)
	_mesh.quad(middle_edge + up * y, middle_seat + up * y, seat_back[i] + up * y, back[i] + up * y, light.darkened(0.12))


func _build_seats(block: Dictionary, tier: Dictionary, row: Dictionary, line: Callable, trims: Array[float], home: Team) -> void:
	var colors: Array = tier["colors"]
	var color := ArenaDesign.color(colors[mini(row["row"] * colors.size() / tier["rows"], colors.size() - 1)], home)
	var offset: float = row["offset"]
	var y: float = row["height"]
	if tier["seats"] == "standing":
		# Bars to lean on, every third row.
		if row["row"] % 3 == 0:
			var bar := _raised(_trimmed(_part(line.call(offset + 0.3), block), trims), y + 1.05)
			for i in bar.size() - 1:
				_mesh.beam(bar[i], bar[i + 1], 0.07, color)
				var posts := maxi(int(bar[i].distance_to(bar[i + 1]) / 2.0), 1)
				for k in posts + 1:
					var top := bar[i].lerp(bar[i + 1], k / float(posts))
					_mesh.beam(top - Vector3.UP * 1.05, top, 0.06, color)
		return
	var edges: Array[float] = [trims[0] + 0.05, trims[1] + 0.05]
	var pan_front := _trimmed(_part(line.call(offset - 0.2), block), edges)
	var pan_back := _trimmed(_part(line.call(offset + 0.24), block), edges)
	if tier["seats"] == "bench":
		_mesh.strip(_raised(pan_front, y + 0.42), _raised(pan_back, y + 0.42), color, ArenaMesh.Kind.BENCH)
		_mesh.strip(_raised(pan_front, y + 0.32), _raised(pan_front, y + 0.42), color.darkened(0.2), ArenaMesh.Kind.PLAIN)
		return
	_mesh.strip(_raised(pan_front, y + 0.42), _raised(pan_back, y + 0.40), color.darkened(0.15), ArenaMesh.Kind.SEATS, 0.8)
	_mesh.strip(_raised(pan_back, y + 0.38), _raised(_trimmed(_part(line.call(offset + 0.34), block), edges), y + 0.86), color, ArenaMesh.Kind.SEATS, 1.0)


func _build_wall(block: Dictionary, points: PackedVector3Array, level: float, home: Team) -> void:
	var wall: Dictionary = design["wall"]
	var material: String = wall["material"]
	var side: String = block["side"].get_slice(" ", 0)
	if wall.get(side, ""):
		material = wall[side]
	var kind: int = ArenaMesh.MATERIALS.get(material, 0)
	var color := ArenaDesign.color(wall["color"], home)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	# Short pieces, so the top can follow a sloping or curved roof.
	for i in points.size() - 1:
		var pieces := maxi(ceili(points[i].distance_to(points[i + 1]) / 3.0), 1)
		for k in pieces + (1 if i == points.size() - 2 else 0):
			var p := points[i].lerp(points[i + 1], k / float(pieces))
			low.append(p + Vector3.UP * level)
			high.append(p + Vector3.UP * (wall_top(design, wall_offsets, p) + 0.4))
	wall_levels[block["side"]] = maxf(level, wall_levels.get(block["side"], 0.0))
	_mesh.strip(low, high, color, kind, 0.0, design["roof"]["height"])
	if wall["band"]:
		# A painted band at head height behind the last row.
		var band := _pushed(low, -0.05)
		_mesh.strip(_raised(band, 2.6), _raised(band, 4.0), ArenaDesign.color(wall["band"], home))


## Height of the roof above a point, from the shape in the design. The outside of the building uses this too.
static func roof_height(from: Dictionary, walls: Array[float], p: Vector3) -> float:
	var roof: Dictionary = from["roof"]
	var center := Vector2((walls[0] - walls[2]) * 0.5, (walls[1] - walls[3]) * 0.5)
	var half := Vector2(HALF_LENGTH + (walls[0] + walls[2]) * 0.5, HALF_WIDTH + (walls[1] + walls[3]) * 0.5)
	var at := Vector2(clampf((p.x - center.x) / half.x, -1.0, 1.0), clampf((p.z - center.y) / half.y, -1.0, 1.0))
	# Always above the cameras.
	var height := maxf(roof["height"], 15.0)
	var peak: float = roof["peak"]
	match roof["shape"]:
		"gable": return height + peak * (1.0 - absf(at.y))
		"barrel": return height + peak * (1.0 - at.y * at.y)
		"dome": return height + peak * (1.0 - minf(at.length_squared() / 1.5, 1.0))
		"slope": return height + peak * (at.x + 1.0) * 0.5
		# High at both ends and low along the sides, like a saddle.
		"saddle": return height + peak * 0.5 * (1.0 + at.x * at.x - at.y * at.y)
		# Hung from the rim, so it is lowest in the middle.
		"sunken": return height + peak * minf(at.length_squared() / 1.3, 1.0)
		"sawtooth": return height + peak * fposmod(p.x / TOOTH, 1.0)
		"tent":
			# Cloth pulled up along sharp ridges and sagging between them.
			var ridge := absf(fposmod(p.x / RIDGE, 1.0) - 0.5) * 2.0
			return height + peak * (1.0 - pow(absf(at.y), 1.7)) * (0.3 + 0.7 * pow(ridge, 1.6))
	return height


## How high the walls go. Behind a factory roof they reach the tips of the teeth.
static func wall_top(from: Dictionary, walls: Array[float], p: Vector3) -> float:
	if from["roof"]["shape"] == "sawtooth":
		return maxf(from["roof"]["height"], 15.0) + float(from["roof"]["peak"])
	return roof_height(from, walls, p)


# --- Little helpers for lines of points ---

static func _part(points: PackedVector3Array, block: Dictionary) -> PackedVector3Array:
	var part := PackedVector3Array()
	for i: int in block["count"]:
		part.append(points[(block["from"] + i) % points.size()])
	return part


static func _raised(points: PackedVector3Array, y: float) -> PackedVector3Array:
	var up := points.duplicate()
	for i in up.size():
		up[i].y += y
	return up


## Moves a line away from the ice, or towards it when the distance is negative.
static func _pushed(points: PackedVector3Array, distance: float) -> PackedVector3Array:
	var moved := points.duplicate()
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		moved[i] += Vector3(along.z, 0, -along.x) * distance
	return moved


static func _trimmed(points: PackedVector3Array, ends: Array[float]) -> PackedVector3Array:
	var part := points.duplicate()
	var last := part.size() - 1
	part[0] = points[0].move_toward(points[1], ends[0])
	part[last] = points[last].move_toward(points[last - 1], ends[1])
	return part


## Entrances sit at every other aisle, and never where the stand folds at a corner.
func _opens(_block: Dictionary, mark: int) -> bool:
	return mark % 2 == 1


# --- Crowd ---

## Picks what each fan wears.
class _Fans:
	const PLAIN: Array[Color] = [Color(0.03, 0.03, 0.04), Color(0.16, 0.17, 0.2), Color(0.55, 0.55, 0.55), Color(0.05, 0.08, 0.18), Color(0.2, 0.07, 0.06), Color(0.24, 0.2, 0.15)]
	var rng := RandomNumberGenerator.new()
	var primary: Color
	var secondary: Color
	var visitors: Color
	var share := 0.42

	func _init(home: Team, away: Team, wear: Dictionary) -> void:
		rng.seed = hash(home.id)
		share = wear["share"]
		primary = (home.primary if wear["wear"] == "primary" else ArenaDesign.color(wear["wear"], home)).srgb_to_linear()
		secondary = (home.secondary if wear["other"] == "secondary" else ArenaDesign.color(wear["other"], home)).srgb_to_linear()
		visitors = away.primary.srgb_to_linear()

	func shirt(loyal: float) -> Color:
		var roll := rng.randf() / loyal
		if roll < share:
			return primary
		if roll < share + 0.14:
			return Color(0.75, 0.75, 0.75)
		if roll < share + 0.21:
			return secondary
		if roll < share + 0.26:
			return visitors
		return PLAIN[rng.randi() % PLAIN.size()]


func _fill_row(block: Dictionary, tier: Dictionary, row: Dictionary, line: Callable, trims: Array[float], section: int, fans: _Fans) -> void:
	var fill: Array = tier["fill"]
	var deep: float = row["row"] / maxf(tier["rows"] - 1.0, 1.0)
	var chance := clampf(lerpf(float(fill[0]), float(fill[-1]), deep), 0.0, 1.0)
	var standing: bool = tier["seats"] == "standing"
	var width := STAND_WIDTH if standing else SEAT_WIDTH
	var rise := 0.30 if standing else 0.0
	var spots := _fan_spots[section * 2 + int(row["number"] >= SIMPLE_FANS_ROW)]
	var points := _trimmed(_part(line.call(row["offset"]), block), [trims[0] + 0.3, trims[1] + 0.3])
	var rng := fans.rng
	var travelled := 0.0
	for i in points.size() - 1:
		var a := points[i]
		var length := a.distance_to(points[i + 1])
		if length < 0.01:
			continue
		var along := (points[i + 1] - a) / length
		# Fans face the ice.
		var inward := Vector3(-along.z, 0, along.x)
		var right := Vector3.UP.cross(inward)
		while travelled < length:
			if rng.randf() < chance:
				var size := rng.randf_range(0.92, 1.08)
				var spot := a + along * (travelled + rng.randf_range(-0.06, 0.06))
				var wears := fans.shirt(1.5 if standing else 1.0)
				spots.append_array([
					right.x * size, 0.0, inward.x * size, spot.x,
					0.0, size, 0.0, row["height"] + rise,
					right.z * size, 0.0, inward.z * size, spot.z,
					wears.r, wears.g, wears.b, rng.randf()])
			travelled += width
		travelled -= length
	_fan_spots[section * 2 + int(row["number"] >= SIMPLE_FANS_ROW)] = spots


func _show_crowd() -> void:
	var meshes: Array[ArrayMesh] = [_fan_mesh(6, 5), _fan_mesh(5, 3)]
	for group in _fan_spots.size():
		if _fan_spots[group].is_empty():
			continue
		var crowd := MultiMesh.new()
		crowd.transform_format = MultiMesh.TRANSFORM_3D
		crowd.use_custom_data = true
		crowd.mesh = meshes[group % 2]
		crowd.instance_count = _fan_spots[group].size() / 16
		crowd.buffer = _fan_spots[group]
		var fans := MultiMeshInstance3D.new()
		fans.multimesh = crowd
		fans.material_override = _crowd_material
		fans.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Room for jumping, so a section never vanishes at the edge of the screen.
		fans.extra_cull_margin = 1.0
		add_child(fans)
	_fan_spots.clear()

## A seated fan facing +z: rounded body, arms and a head marked in the vertex colour.
func _fan_mesh(sides: int, tall_rings: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_ball(surface, Vector3(0, 0.66, 0), Vector3(0.23, 0.36, 0.16), Color.BLACK, sides, tall_rings)
	add_ball(surface, Vector3(0, 0.38, 0.16), Vector3(0.20, 0.13, 0.26), Color.BLACK, sides, tall_rings)
	add_ball(surface, Vector3(-0.23, 0.62, 0.08), Vector3(0.075, 0.23, 0.12), Color.BLACK, sides, tall_rings)
	add_ball(surface, Vector3(0.23, 0.62, 0.08), Vector3(0.075, 0.23, 0.12), Color.BLACK, sides, tall_rings)
	add_ball(surface, Vector3(0, 1.10, 0.02), Vector3(0.095, 0.13, 0.11), Color.RED, sides, tall_rings)
	# Neighbouring triangles share their corners, which is much less work to draw.
	surface.index()
	return surface.commit()


static func add_ball(surface: SurfaceTool, center: Vector3, radii: Vector3, color: Color, sides: int, tall_rings: int) -> void:
	var rings := tall_rings if radii.y > radii.x else 3
	for ring in rings:
		for side in sides:
			var corners: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var up := (ring + corner.y) / float(rings) * PI - PI / 2.0
				var around := ((side + corner.x) % sides) / float(sides) * TAU
				# Slightly boxy, so few triangles still look round.
				var out := pow(maxf(cos(up), 0.0), 0.7)
				corners.append(Vector3(out * sin(around), sin(up), out * cos(around)))
			# Clockwise from outside, which Godot treats as the front.
			var triangles: Array[int] = [0, 2, 1, 0, 3, 2]
			# The top and bottom come to a point, so half of each piece there would be invisible.
			if ring == 0:
				triangles = [0, 3, 2]
			elif ring == rings - 1:
				triangles = [0, 2, 1]
			for k in triangles:
				surface.set_color(color)
				surface.set_normal((corners[k] / radii).normalized())
				surface.add_vertex(center + corners[k] * radii)


# --- Boards and glass ---

## Uses the league's own ad pictures if it has any, or else the sponsors' names and slogans.
func _build_ads(sponsors: Array[Dictionary], pictures: Array[Texture2D]) -> void:
	var luck := RandomNumberGenerator.new()
	luck.randomize()
	var texts := Sponsors.for_game(sponsors, luck)
	var count := pictures.size() if pictures else texts.size()
	if count == 0:
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(AD_PIXELS.x, AD_PIXELS.y * count)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	for i in count:
		if pictures:
			var ad := TextureRect.new()
			ad.texture = pictures[i]
			ad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ad.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			ad.clip_contents = true
			ad.position = Vector2(0, AD_PIXELS.y * i)
			ad.size = AD_PIXELS
			viewport.add_child(ad)
			continue
		_paint_ad(viewport, texts[i], Rect2(Vector2(0, AD_PIXELS.y * i), AD_PIXELS))
	JerseyPrints.draw_soon(viewport)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var next := 0
	for side: float in [-1.0, 1.0]:
		for place in (AD_PLACES_FAR if side < 0.0 else AD_PLACES_NEAR):
			var x := place * side
			_add_ad(surface, Vector3(x, 0.63, side * (HALF_WIDTH - 0.012)), Vector3(side, 0, 0) * -1.0, next % count, count)
			next += 1
	for side: float in [-1.0, 1.0]:
		_add_ad(surface, Vector3(side * (HALF_LENGTH - 0.012), 0.63, 0), Vector3(0, 0, side), next % count, count)
		next += 1
	var ads := MeshInstance3D.new()
	ads.mesh = surface.commit()
	ads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_texture = viewport.get_texture()
	material.roughness = 0.3
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ads.material_override = material
	add_child(ads)


## The name in big letters, with the slogan on two lines beside it if there is one.
func _paint_ad(viewport: SubViewport, ad: Dictionary, area: Rect2) -> void:
	var panel := ColorRect.new()
	panel.color = Color(str(ad["color"]))
	panel.position = area.position
	panel.size = area.size
	viewport.add_child(panel)
	var inside := area.grow_individual(-30, 0, -30, 0)
	if ad["line"] == "":
		JerseyPrints.add_text(viewport, ad["name"], inside, 82, Color(str(ad["ink"])))
		return
	var name_width := inside.size.x * 0.46
	JerseyPrints.add_text(viewport, ad["name"], Rect2(inside.position, Vector2(name_width, area.size.y)), 100, Color(str(ad["ink"])))
	var halves := Sponsors.two_lines(ad["line"])
	for i in halves.size():
		var top := area.size.y * (0.08 + 0.42 * i if halves.size() > 1 else 0.29)
		var line_area := Rect2(inside.position + Vector2(name_width + 30, top), Vector2(inside.size.x - name_width - 30, area.size.y * 0.42))
		JerseyPrints.add_text(viewport, halves[i], line_area, 48, Color(str(ad["accent"])))


## right is the reading direction for someone standing on the ice.
func _add_ad(surface: SurfaceTool, center: Vector3, right: Vector3, index: int, count: int) -> void:
	var across := right * AD_SIZE.x / 2.0
	var up := Vector3.UP * AD_SIZE.y / 2.0
	var corners: Array[Vector3] = [center - across + up, center + across + up, center + across - up, center - across - up]
	var top := index / float(count)
	var bottom := (index + 1) / float(count)
	var uvs: Array[Vector2] = [Vector2(0, top), Vector2(1, top), Vector2(1, bottom), Vector2(0, bottom)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		surface.set_normal(right.cross(Vector3.UP))
		surface.set_uv(uvs[k])
		surface.add_vertex(corners[k])


func _build_glass_posts() -> void:
	var loop := outline(0.075, 4)
	var posts: Array[Vector3] = []
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		var count := maxi(roundi(a.distance_to(b) / 2.44), 1)
		for k in count:
			var post := a.lerp(b, k / float(count))
			if absf(post.z) < HALF_WIDTH or Benches.has_post(post.x, post.z < 0.0):
				posts.append(post)
	# One at each end of every gap in the glass.
	for far: bool in [true, false]:
		var pieces := Benches.pieces(far, 40.0)
		for i in range(1, pieces.size()):
			if pieces[i]["glass"] != pieces[i - 1]["glass"] or (not far and pieces[i]["gate"] != pieces[i - 1]["gate"]):
				posts.append(Vector3(pieces[i]["from"], 0, (-1.0 if far else 1.0) * (HALF_WIDTH + 0.075)))
	var box := BoxMesh.new()
	box.size = Vector3(0.035, 1.53, 0.035)
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = box
	mesh.instance_count = posts.size()
	for i in posts.size():
		mesh.set_instance_transform(i, Transform3D(Basis(), posts[i] + Vector3.UP * 1.835))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.55, 0.6, 0.65)
	material.metallic = 0.7
	material.roughness = 0.35
	instance.material_override = material
	add_child(instance)
