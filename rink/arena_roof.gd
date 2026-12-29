class_name ArenaRoof
extends Node3D
## Everything above the seats: ceiling, trusses, lights, banners and the hung scoreboard.

const RIBBON_PIXELS := Vector2i(2048, 80)
const SCREEN_PIXELS := Vector2i(512, 256)

var _design: Dictionary
var _walls: Array[float]
var _loop: PackedVector3Array
var _mesh: ArenaMesh
var _home: Team
var _screen: SubViewport
var _screen_text: Label
var _score := ""


func build(bowl: Bowl, mesh: ArenaMesh, structure: ShaderMaterial, home: Team) -> void:
	_design = bowl.design
	_walls = bowl.wall_offsets
	_loop = Bowl.plan(_design["corners"], _walls)
	_mesh = mesh
	_home = home
	_build_ceiling()
	_build_frames()
	_build_lights()
	_build_banners()
	_build_scoreboard()
	_build_ribbon_text(structure)


func set_score(text: String) -> void:
	# Redrawing the screen only when it changes keeps it free the rest of the time.
	if text == _score:
		return
	_score = text
	_screen_text.text = text
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE


func _height(p: Vector3) -> float:
	return Bowl.roof_height(_design, _walls, p)


## Where a line across the building at x meets the walls, as [lowest z, highest z].
static func across(loop: PackedVector3Array, x: float) -> Vector2:
	var found := Vector2(INF, -INF)
	for i in loop.size():
		var a := loop[i]
		var b := loop[(i + 1) % loop.size()]
		if (a.x - x) * (b.x - x) > 0.0 or is_equal_approx(a.x, b.x):
			continue
		var z := lerpf(a.z, b.z, (x - a.x) / (b.x - a.x))
		found = Vector2(minf(found.x, z), maxf(found.y, z))
	return found


## Lines running across the building that together cover it: each has points from the far wall to the near one.
static func slices(loop: PackedVector3Array, step: float, points: int) -> Array[PackedVector3Array]:
	var low := INF
	var high := -INF
	for p in loop:
		low = minf(low, p.x)
		high = maxf(high, p.x)
	var count := ceili((high - low) / step)
	var lines: Array[PackedVector3Array] = []
	for i in count + 1:
		var x := lerpf(low + 0.01, high - 0.01, i / float(count))
		var ends := across(loop, x)
		var line := PackedVector3Array()
		for k in points:
			line.append(Vector3(x, 0, lerpf(ends.x, ends.y, k / float(points - 1))))
		lines.append(line)
	return lines


func _build_ceiling() -> void:
	var roof: Dictionary = _design["roof"]
	var color := ArenaDesign.color(roof["color"], _home)
	if roof["shape"] == "sawtooth":
		_build_teeth(color)
		return
	var lines := slices(_loop, 1.4 if roof["shape"] == "tent" else 4.0, 13)
	for line in lines:
		for k in line.size():
			line[k].y = _height(line[k])
	for i in lines.size() - 1:
		_mesh.strip(lines[i], lines[i + 1], color, ArenaMesh.MATERIALS.get(roof["material"], 0))


## A factory roof: sloping pieces with a row of windows at the end of each.
func _build_teeth(color: Color) -> void:
	var kind: int = ArenaMesh.MATERIALS.get(_design["roof"]["material"], 0)
	var steel := _frame_color(_design["frames"])
	for tooth in teeth(_loop, _design):
		_mesh.strip(tooth[0], tooth[1], color, kind)
		if tooth[2]:
			var foot: PackedVector3Array = tooth[2]
			for i in foot.size() - 1:
				# Seen from below, only the sky is behind the glass.
				var peak: float = tooth[1][i].y - foot[i].y
				_mesh.quad(foot[i], foot[i + 1], tooth[1][i + 1], tooth[1][i], steel, ArenaMesh.Kind.WINDOW, Rect2(foot[i].z, 10.0, foot[i + 1].z - foot[i].z, peak), 10.0 + peak)


## The pieces of a factory roof over an outline, each as [low edge, high edge, foot of the windows or nothing].
static func teeth(loop: PackedVector3Array, design: Dictionary) -> Array[Array]:
	var low := INF
	var high := -INF
	for p in loop:
		low = minf(low, p.x)
		high = maxf(high, p.x)
	var height := maxf(design["roof"]["height"], 15.0)
	var peak: float = design["roof"]["peak"]
	var line := func(x: float, y: float) -> PackedVector3Array:
		var ends := across(loop, clampf(x, low + 0.01, high - 0.01))
		var points := PackedVector3Array()
		for k in 9:
			points.append(Vector3(x, y, lerpf(ends.x, ends.y, k / 8.0)))
		return points
	var found: Array[Array] = []
	for k in range(floori(low / Bowl.TOOTH), ceili(high / Bowl.TOOTH)):
		var from := maxf(k * Bowl.TOOTH, low)
		var to := minf((k + 1) * Bowl.TOOTH, high)
		var whole := to < high - 0.1
		found.append([line.call(from, height + peak * (from / Bowl.TOOTH - k)), line.call(to, height + peak * (to / Bowl.TOOTH - k)),
			line.call(to, height) if whole else PackedVector3Array()])
	return found


## Where frames that run across the building stand. They hold up the ridges of a tent and the valleys of a factory roof.
func _frame_places(count: int, low: float, high: float) -> Array[float]:
	var spacing: float = {"sawtooth": Bowl.TOOTH, "tent": Bowl.RIDGE}.get(_design["roof"]["shape"], 0.0)
	var places: Array[float] = []
	if spacing > 0.0:
		for k in range(ceili((low + 0.5) / spacing), floori((high - 0.5) / spacing) + 1):
			places.append(k * spacing)
		return places
	for i in count:
		places.append(lerpf(low, high, (i + 0.5) / count))
	return places


func _build_frames() -> void:
	var frames: Dictionary = _design["frames"]
	var count: int = frames["count"]
	if count == 0:
		return
	var low := INF
	var high := -INF
	for p in _loop:
		low = minf(low, p.x)
		high = maxf(high, p.x)
	match frames["style"]:
		"radial":
			# Ribs running up to a ring in the middle.
			var ring := PackedVector3Array()
			for i in count:
				var angle := (i + 0.5) / float(count) * TAU
				var toward := Vector3(cos(angle), 0, sin(angle))
				var outer := _reach(toward)
				var inner := toward * 7.0
				ring.append(inner + Vector3.UP * (_height(inner) - 0.6))
				_add_beam_along(inner, outer, frames, 8)
			for i in count:
				_mesh.beam(ring[i], ring[(i + 1) % count], 0.9, _frame_color(frames), _frame_kind(frames), 1.4)
			for at: float in [0.4, 0.7]:
				for i in count:
					var a := _reach(Vector3(cos((i + 0.5) / count * TAU), 0, sin((i + 0.5) / count * TAU))) * at
					var b := _reach(Vector3(cos((i + 1.5) / count * TAU), 0, sin((i + 1.5) / count * TAU))) * at
					_mesh.beam(a + Vector3.UP * (_height(a) - 0.35), b + Vector3.UP * (_height(b) - 0.35), 0.35, _frame_color(frames), _frame_kind(frames), 0.6)
		"grid":
			for i in count:
				var x := lerpf(low, high, (i + 0.5) / count)
				var ends := across(_loop, x)
				_add_truss(Vector3(x, 0, ends.x), Vector3(x, 0, ends.y), frames, 14)
			for z: float in [-15.0, -5.0, 5.0, 15.0]:
				_add_truss(Vector3(low + 4.0, 0, z), Vector3(high - 4.0, 0, z), frames, 20)
		_:
			var places := _frame_places(count, low, high)
			for x in places:
				var ends := across(_loop, x)
				var from := Vector3(x, 0, ends.x)
				var to := Vector3(x, 0, ends.y)
				if frames["style"] == "beam" or frames["style"] == "arch":
					_add_beam_along(from, to, frames, 14)
				else:
					_add_truss(from, to, frames, 14)
			if _design["roof"]["shape"] == "tent":
				return
			# Purlins tie the frames together.
			for k in 7:
				var share := (k + 1) / 8.0
				for i in places.size() - 1:
					var x1 := places[i]
					var x2 := places[i + 1]
					var e1 := across(_loop, x1)
					var e2 := across(_loop, x2)
					var a := Vector3(x1, 0, lerpf(e1.x, e1.y, share))
					var b := Vector3(x2, 0, lerpf(e2.x, e2.y, share))
					_mesh.beam(a + Vector3.UP * (_height(a) - 0.25), b + Vector3.UP * (_height(b) - 0.25), frames["width"] * 0.8, _frame_color(frames), _frame_kind(frames))


func _frame_color(frames: Dictionary) -> Color:
	return ArenaDesign.color(frames["color"], _home)


func _frame_kind(frames: Dictionary) -> int:
	return ArenaMesh.MATERIALS.get(frames["material"], 0)


## The wall point in a direction from the middle.
func _reach(toward: Vector3) -> Vector3:
	for i in _loop.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, Vector2(toward.x, toward.z) * 200.0,
			Vector2(_loop[i].x, _loop[i].z), Vector2(_loop[(i + 1) % _loop.size()].x, _loop[(i + 1) % _loop.size()].z))
		if hit != null:
			return Vector3(hit.x, 0, hit.y)
	return toward * 40.0


## A solid beam that follows the roof. Arches carry on down the walls as posts.
func _add_beam_along(from: Vector3, to: Vector3, frames: Dictionary, pieces: int) -> void:
	var tall: float = frames["tall"]
	var color := _frame_color(frames)
	var before := Vector3.ZERO
	for i in pieces + 1:
		var p := from.lerp(to, i / float(pieces))
		p.y = _height(p) - tall * 0.5
		if i > 0:
			_mesh.beam(before, p, frames["width"], color, _frame_kind(frames), tall)
		before = p
	if frames["style"] == "arch":
		for end: Vector3 in [from, to]:
			var foot := end.move_toward(to if end == from else from, 0.5)
			_mesh.beam(foot + Vector3.UP * 0.5, foot + Vector3.UP * (_height(end) - 0.2), frames["width"], color, _frame_kind(frames), tall)
			# A brace where the post meets the arch.
			var lean := end.move_toward(to if end == from else from, 5.0)
			_mesh.beam(foot + Vector3.UP * (_height(end) - 5.0), lean + Vector3.UP * (_height(lean) - tall), frames["width"] * 0.7, color, _frame_kind(frames), tall * 0.5)


func _add_truss(from: Vector3, to: Vector3, frames: Dictionary, pieces: int) -> void:
	var tall: float = frames["tall"]
	var width: float = frames["width"]
	var color := _frame_color(frames)
	var tops := PackedVector3Array()
	var feet := PackedVector3Array()
	for i in pieces + 1:
		var p := from.lerp(to, i / float(pieces))
		var top := _height(p) - 0.3
		tops.append(Vector3(p.x, top, p.z))
		# Deepest in the middle, like most long trusses.
		var middle := 1.0 - absf(i / float(pieces) - 0.5) * 2.0
		feet.append(Vector3(p.x, top - tall * lerpf(0.65, 1.0, middle), p.z))
	for i in pieces:
		_mesh.beam(tops[i], tops[i + 1], width, color)
		_mesh.beam(feet[i], feet[i + 1], width, color)
		_mesh.beam(tops[i], feet[i], width * 0.6, color.darkened(0.1))
		if i % 2 == 0:
			_mesh.beam(tops[i], feet[i + 1], width * 0.6, color.darkened(0.1))
		else:
			_mesh.beam(feet[i], tops[i + 1], width * 0.6, color.darkened(0.1))


func _build_lights() -> void:
	var lights: Dictionary = _design["lights"]
	var tint := ArenaDesign.color(lights["color"], _home, Color(0.95, 0.98, 1.0))
	# The lamps that light the ice are the same in every arena, so players always look their best.
	for x: float in [-23.0, -8.0, 8.0, 23.0]:
		for z: float in [-8.0, 8.0]:
			var light := SpotLight3D.new()
			light.position = Vector3(x, 17.0, z)
			light.rotation_degrees = Vector3(-90.0 + signf(z) * 14.0, 0, 0)
			light.spot_angle = 52.0
			light.spot_range = 32.0
			light.spot_attenuation = 0.6
			light.spot_angle_attenuation = 0.8
			# Only a hint of the arena's own colour reaches the ice.
			light.light_color = Color(0.95, 0.98, 1.0).lerp(tint, 0.25)
			light.light_energy = 1.7
			light.light_specular = 0.2
			light.shadow_enabled = absf(x) < 10.0
			light.shadow_blur = 1.6
			add_child(light)
	# The lamps people see, which also shine in the ice, helmets and visors.
	var size := Vector3(lights["length"], 0.12, lights["width"])
	var columns: int = lights["columns"]
	var rows: int = lights["rows"]
	var hood := Color(0.12, 0.12, 0.13)
	if lights["ring"]:
		for row in rows:
			for i in columns:
				var angle := (i + 0.5) / columns * TAU
				var p := Vector3(cos(angle) * (13.0 + row * 9.5), 0, sin(angle) * (7.0 + row * 6.5))
				_add_lamp(p, size, Basis(Vector3.UP, -angle + PI / 2.0), tint, lights, hood)
	else:
		for i in columns * rows:
			var p := Vector3((i % columns - (columns - 1) * 0.5) * 60.0 / columns, 0, (i / columns - (rows - 1) * 0.5) * 30.0 / rows)
			_add_lamp(p, size, Basis(), tint, lights, hood)


func _add_lamp(p: Vector3, size: Vector3, turn: Basis, color: Color, lights: Dictionary, hood: Color) -> void:
	p.y = maxf(_height(p) - lights["drop"], 13.5)
	_mesh.box(p, size, color, ArenaMesh.Kind.GLOW, turn, lights["power"])
	_mesh.box(p + Vector3.UP * 0.2, size * Vector3(1.08, 2.0, 1.25), hood, ArenaMesh.Kind.PLAIN, turn)
	_mesh.beam(p + Vector3.UP * 0.3, Vector3(p.x, _height(p), p.z), 0.05, hood)


func _build_banners() -> void:
	var banners: Dictionary = _design["banners"]
	var titles := mini(_home.titles.size(), ArenaDressing.MOST_TITLES)
	var count: int = maxi(banners["count"], titles)
	var size := Vector2(banners["width"], banners["height"])
	for i in count:
		var p: Vector3
		var turn := Basis()
		if banners["where"] == "sides":
			var side := -1.0 if i % 2 == 0 else 1.0
			p = Vector3((i / 2 - (count / 2 - 1) * 0.5) * 60.0 / maxf(count / 2.0, 1.0), 0, side * (Bowl.HALF_WIDTH + 1.5))
		else:
			# Two rows across the building, above the goals.
			var end := -1.0 if i % 2 == 0 else 1.0
			p = Vector3(end * 25.0, 0, (i / 2 - (count / 2 - 1) * 0.5) * (size.x + 0.55))
			turn = Basis(Vector3.UP, PI / 2.0)
		p.y = maxf(_height(p) - banners["drop"], 11.5 + size.y)
		var color := ArenaDesign.color(["primary", "secondary", "#e8e8ea"][(i / 2) % 3], _home)
		var side_step := turn * Vector3(size.x * 0.5, 0, 0)
		var kind := ArenaMesh.Kind.BANNER
		var part := Rect2(0, 0, 1, 1)
		if i < titles:
			# Championships come first, on the team's brightest color.
			kind = ArenaMesh.Kind.TITLE
			part = Rect2(i / float(ArenaDressing.MOST_TITLES), 0, 1.0 / ArenaDressing.MOST_TITLES, 1)
			color = ArenaDesign.color("accent", _home)
		for face: float in [-1.0, 1.0]:
			var out := turn * Vector3(0, 0, 0.03 * face)
			_mesh.quad(p - side_step * face + out, p + side_step * face + out, p + side_step * face + out - Vector3.UP * size.y, p - side_step * face + out - Vector3.UP * size.y,
				color, kind, part, i * 1.7)
		_mesh.beam(p - side_step, p + side_step, 0.07, Color(0.2, 0.2, 0.22))


func _build_scoreboard() -> void:
	_screen = SubViewport.new()
	_screen.size = SCREEN_PIXELS
	_screen.disable_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_screen)
	var back := ColorRect.new()
	back.color = Color(0.02, 0.05, 0.12)
	back.size = _screen.size
	_screen.add_child(back)
	var stripe := ColorRect.new()
	stripe.color = _home.primary
	stripe.position = Vector2(0, 214)
	stripe.size = Vector2(512, 42)
	_screen.add_child(stripe)
	JerseyPrints.add_text(_screen, _home.full_name().to_upper(), Rect2(12, 214, 488, 42), 30, Color.WHITE if _home.primary.get_luminance() < 0.5 else Color.BLACK)
	_screen_text = JerseyPrints.add_text(_screen, "BON HOCKEY", Rect2(10, 0, 492, 214), 84, Color.WHITE)

	var board: Dictionary = _design["scoreboard"]
	var width: float = board["width"]
	var height: float = board["height"]
	var y: float = maxf(board["y"], 11.5 + height * 0.5)
	var body := ArenaDesign.color(board["color"], _home)
	# Each screen: where it stands, which way it faces and its size.
	var faces: Array[Array] = []
	match board["shape"]:
		"none":
			return
		"octagon":
			var apothem := width * 0.5 / tan(PI / 8.0)
			for i in 8:
				var turn := Basis(Vector3.UP, i * PI / 4.0)
				faces.append([turn * Vector3(0, 0, apothem), turn, Vector2(width, height)])
		"wide":
			# Two long curved sides and two short ends.
			for side: float in [0.0, PI]:
				for k in 3:
					var turn := Basis(Vector3.UP, side + (k - 1) * 0.30)
					faces.append([Basis(Vector3.UP, side) * Vector3((k - 1) * width * 0.325, 0, 3.0 - absf(k - 1) * 0.52), turn, Vector2(width * 0.335, height)])
				faces.append([Basis(Vector3.UP, side + PI / 2.0) * Vector3(0, 0, width * 0.49), Basis(Vector3.UP, side + PI / 2.0), Vector2(3.6, height * 0.75)])
		"ends":
			# One flat board above each goal.
			for side: float in [-1.0, 1.0]:
				var turn := Basis(Vector3.UP, -side * PI / 2.0)
				var x := side * (Bowl.HALF_LENGTH + _walls[0 if side > 0.0 else 2] - 0.8)
				faces.append([Vector3(x, 0, 0), turn, Vector2(width, height)])
		_:
			for i in 4:
				var turn := Basis(Vector3.UP, i * PI / 2.0)
				faces.append([turn * Vector3(0, 0, width * 0.5), turn, Vector2(width, height)])
	var screens := SurfaceTool.new()
	screens.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces:
		var turn: Basis = face[1]
		var size: Vector2 = face[2]
		var middle: Vector3 = face[0] + Vector3.UP * y
		var right := turn * Vector3(size.x * 0.5, 0, 0)
		var up := Vector3.UP * size.y * 0.5
		var out := turn * Vector3(0, 0, 0.06)
		_mesh.box(middle - out * 4.0, Vector3(size.x + 0.3, size.y + 0.35, 0.44), body, ArenaMesh.Kind.PLAIN, turn)
		var corners: Array[Vector3] = [middle + out - right + up, middle + out + right + up, middle + out + right - up, middle + out - right - up]
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			screens.set_uv(uvs[k])
			screens.add_vertex(corners[k])
		# Sponsors' strip in the team colour above and below.
		for edge: float in [-1.0, 1.0]:
			if board["shape"] != "ends":
				_mesh.box(middle + Vector3.UP * edge * (size.y * 0.5 + 0.42) - out * 3.0, Vector3(size.x + 0.1, 0.5, 0.5), ArenaDesign.color("primary", _home), ArenaMesh.Kind.GLOW, turn, 0.5)
	if board["shape"] != "ends":
		var top := y + height * 0.5 + 0.6
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var p := Vector3(x * width * 0.3, top, z * 1.6)
				_mesh.beam(p, Vector3(p.x, _height(p), p.z), 0.07, Color(0.25, 0.26, 0.28))
		# Closes the box from above and below.
		var reach: float = 3.0 if board["shape"] == "wide" else width * (1.2 if board["shape"] == "octagon" else 0.5)
		var half_x: float = width * 0.48 if board["shape"] == "wide" else reach * 0.95
		for level: float in [-1.0, 1.0]:
			_mesh.box(Vector3(0, y + level * height * 0.5, 0), Vector3(half_x * 1.4, 0.3, reach * 1.35), body)
	var node := MeshInstance3D.new()
	node.mesh = screens.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _screen.get_texture()
	node.material_override = material
	add_child(node)


## The words that run around the ribbon displays.
func _build_ribbon_text(structure: ShaderMaterial) -> void:
	var color := ArenaDesign.color("primary", _home).srgb_to_linear()
	structure.set_shader_parameter("ribbon_color", Vector3(color.r, color.g, color.b) * 1.5)
	var ribbons := (_design["tiers"] as Array).any(func(tier: Dictionary) -> bool: return tier["ribbon"])
	if not ribbons:
		return
	var viewport := SubViewport.new()
	viewport.size = RIBBON_PIXELS
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	JerseyPrints.draw_soon(viewport)
	add_child(viewport)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = RIBBON_PIXELS
	viewport.add_child(back)
	var words := "%s   ///   LET'S GO %s   ///   " % [_home.city.to_upper(), _home.name.to_upper()]
	JerseyPrints.add_text(viewport, words, Rect2(0, 0, RIBBON_PIXELS.x, RIBBON_PIXELS.y), 62)
	structure.set_shader_parameter("ribbon_text", viewport.get_texture())