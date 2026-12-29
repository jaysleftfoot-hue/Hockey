class_name Exterior
extends Node3D
## The outside of a team's arena, with its town, land, trees and weather. Built for the opening shot and thrown away after it.
## The building uses the same description as the inside (ArenaDesign), so both always match.

const FACADE := preload("res://outside/facade.gdshader")
const GROUND := preload("res://outside/ground.gdshader")
const TOWN := preload("res://outside/town.gdshader")
const FOLIAGE := preload("res://outside/foliage.gdshader")
const LAND := preload("res://outside/land.gdshader")
const SKY := preload("res://outside/sky.gdshader")
const FALLING := preload("res://outside/falling.gdshader")
const PEOPLE := preload("res://outside/people.gdshader")
const FLAG := preload("res://outside/flag.gdshader")

const WALLS := {
	"glass": [Color("6f8ba0"), Color("8aa2b0"), Color("4d6577"), Color("a9b6bd")],
	"mixed": [Color("8b8478"), Color("6f7a84"), Color("9a7b64"), Color("b3aa9c"), Color("59636e")],
	"brick": [Color("8a4a38"), Color("9b5d45"), Color("6f3b30"), Color("a89a86")],
	"stone": [Color("a39a88"), Color("8d8577"), Color("b8ad99"), Color("7a4c3c")],
	"concrete": [Color("9a9a96"), Color("86888a"), Color("aaa59a"), Color("6d7174")],
	"adobe": [Color("c49a72"), Color("b98760"), Color("d3b08c"), Color("a87650")],
	"stucco": [Color("d9cbb4"), Color("e4dccb"), Color("c9b08c"), Color("cfd3cf")],
	"clapboard": [Color("b9c4c9"), Color("a3473c"), Color("e2ddd0"), Color("5d7d8c"), Color("c8a24e")],
}
const ROOFS: Array[Color] = [Color("4a4644"), Color("5b4a40"), Color("3d464a"), Color("6b3f34")]

var _home: Team
var _away: Team
var _design: Dictionary
var _weather: Dictionary
var _scenery: Dictionary
var _walls: Array[float]
var _mesh := ArenaMesh.new()
var _facade := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _crest: Texture2D
var _night := 1.0
var _overcast := 0.0
var _front := 45.0
var _top := 24.0
## The points the camera passes, which stay clear of trees and lamp posts.
var _path: Array[Vector3] = []
var _flip := 1.0


func build(home: Team, away: Team, weather: Dictionary, scenery: Dictionary, crest: Texture2D) -> void:
	_home = home
	_away = away
	_weather = weather
	_scenery = scenery
	_crest = crest
	_rng.seed = hash(home.id + home.city)
	_design = ArenaDesign.for_team(home)
	if _design["outside"]["roof_shape"]:
		# Some ceilings hang inside a building with another roof on top.
		_design["roof"]["shape"] = _design["outside"]["roof_shape"]
		_design["roof"]["height"] += _design["roof"]["peak"]
		_design["roof"]["peak"] = 0.0
	_walls = Bowl.walls_for(_design)
	for i in 4:
		_walls[i] += 1.2
	_front = Bowl.HALF_WIDTH + _walls[1]
	_top = Bowl.roof_height(_design, _walls, Vector3.ZERO)
	var sun: float = weather["sun_height"]
	_night = clampf(remap(sun, 3.0, -7.0, 0.0, 1.0), 0.0, 1.0)
	_overcast = smoothstep(0.6, 1.0, float(weather["cloud"]))
	_flip = side(weather, scenery)
	_path = [Vector3(-88 * _flip, 24, _front + 78), Vector3(-52 * _flip, 9, _front + 66), Vector3(-16 * _flip, 4.2, _front + 47)]
	_facade.shader = FACADE
	for part: String in ["snow", "wet"]:
		_facade.set_shader_parameter(part, weather["snow_cover" if part == "snow" else part])
	_facade.set_shader_parameter("night", maxf(_night, _overcast * 0.55))
	_facade.set_shader_parameter("grain", Rink.grain())
	_build_sky()
	_build_ground()
	_build_arena()
	_build_signs()
	_build_plaza()
	_build_extras()
	add_child(_mesh.instance(_facade))
	_mesh = null
	_build_land()
	_build_town()
	_build_trees()
	_build_people()
	_build_flags()
	_build_falling()


## 1 if the camera comes from the left, -1 from the right. With open water on one side, it always comes from the other.
static func side(weather: Dictionary, scenery: Dictionary) -> float:
	return -1.0 if not scenery["water"] in ["harbour", "lake"] and int(weather["seed"]) % 2 == 1 else 1.0


## Where the camera is and what it looks at, from 0 at the start of the shot to 1 at the end.
func camera_at(t: float) -> Transform3D:
	t = lerpf(t, smoothstep(0.0, 1.0, t), 0.6)
	var from := _path[0].lerp(_path[1], t).lerp(_path[1].lerp(_path[2], t), t)
	var to := Vector3(6.0 * _flip, _top * 0.42, 0.0).lerp(Vector3(0, _top * 0.40, _front - 6.0), t)
	return Transform3D(Basis(), from).looking_at(to)


# --- Light and sky ---

func _build_sky() -> void:
	var sun: float = _weather["sun_height"]
	var day := 1.0 - _night
	var golden := clampf(1.0 - absf(sun - 1.0) / 11.0, 0.0, 1.0) * (1.0 - _overcast)
	var dusk := clampf(remap(sun, -16.0, -4.0, 0.0, 1.0), 0.0, 1.0)
	var top := Color(0.006, 0.010, 0.026).lerp(Color(0.03, 0.06, 0.18), dusk).lerp(Color(0.12, 0.27, 0.58), day)
	var low := Color(0.035, 0.034, 0.045).lerp(Color(0.16, 0.16, 0.27), dusk).lerp(Color(0.48, 0.60, 0.74), day)
	var gray := Color(0.030, 0.032, 0.040).lerp(Color(0.10, 0.12, 0.17), dusk).lerp(Color(0.50, 0.53, 0.57), day)
	# The town lights up low clouds at night, more so above snow.
	gray = gray + Color(0.026, 0.021, 0.019) * _night * (1.0 + 1.0 * float(_weather["snow_cover"]))
	top = top.lerp(gray * 0.8, _overcast * 0.92)
	low = low.lerp(gray, _overcast * 0.9)
	var glow := Color(1.0, 0.45, 0.18) * golden + Color(0.16, 0.10, 0.10) * dusk * (1.0 - golden) * (1.0 - _overcast)
	if sun > 8.0:
		glow = glow.lerp(Color(0.5, 0.45, 0.38), clampf((sun - 8.0) / 8.0, 0.0, 1.0) * (1.0 - _overcast))
	var toward := Vector3(-0.55, 0, -0.8).normalized() * cos(deg_to_rad(sun)) + Vector3.UP * sin(deg_to_rad(sun))

	var paint := ShaderMaterial.new()
	paint.shader = SKY
	var values := {
		"top_color": _rgb(top), "low_color": _rgb(low), "glow_color": _rgb(glow), "sun_direction": toward, "cover": float(_weather["cloud"]),
		"cloud_light": _rgb(low * 0.9 + gray * 0.55 + glow * 0.25), "cloud_dark": _rgb(gray * 0.62),
		"stars": clampf(_night * 1.2 - 0.3, 0.0, 1.0) * (1.0 - dusk * 0.7) * (1.0 - _overcast), "grain": Rink.grain(),
		# Northern lights, on clear nights far north.
		"aurora": 0.8 if absf(float(_weather["latitude"])) > 57.0 and sun < -8.0 and _weather["sky"] in ["clear", "cloudy"] else 0.0,
	}
	for key: String in values:
		paint.set_shader_parameter(key, values[key])
	var sky := Sky.new()
	sky.sky_material = paint
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var world := Environment.new()
	world.background_mode = Environment.BG_SKY
	world.sky = sky
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var ambient := low * 0.7 + top * 0.5 + Color(0.025, 0.026, 0.034)
	var plain := ambient.get_luminance()
	world.ambient_light_color = ambient.lerp(Color(plain, plain, plain), 0.55).clamp()
	# Lying snow throws light back up.
	world.ambient_light_energy = lerpf(2.1, 0.95, day) * (1.0 + 0.7 * _night * float(_weather["snow_cover"]))
	world.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	world.tonemap_mode = Environment.TONE_MAPPER_ACES
	world.tonemap_exposure = 1.0
	world.tonemap_white = 6.0
	world.glow_enabled = true
	world.glow_intensity = 0.7
	world.glow_bloom = 0.04
	world.glow_hdr_threshold = 1.1
	world.ssr_enabled = float(_weather["wet"]) > 0.05 or _scenery["water"] != "none"
	world.ssr_max_steps = 48
	world.ssao_enabled = true
	world.ssao_radius = 1.4
	world.ssao_intensity = 1.6
	world.fog_enabled = true
	world.fog_light_color = low.lerp(gray, 0.4)
	if _weather["sky"] == "fog":
		# Fog shines in the lights of the town.
		world.fog_light_color += Color(0.13, 0.115, 0.10) * _night
	world.fog_light_energy = 1.0
	world.fog_sun_scatter = 0.15
	world.fog_density = {"clear": 0.00035, "cloudy": 0.0005, "overcast": 0.0009, "rain": 0.0022, "snow": 0.0030, "fog": 0.0085}[_weather["sky"]]
	world.fog_sky_affect = 0.97 if _weather["sky"] == "fog" else (0.5 if _weather["sky"] in ["rain", "snow"] else 0.12)
	var holder := WorldEnvironment.new()
	holder.environment = world
	add_child(holder)

	var light := DirectionalLight3D.new()
	var moon := sun < -5.0
	# Low sunlight comes from the side of the camera, so the front of the building is lit.
	var from := Vector3(-0.72 * _flip, maxf(sin(deg_to_rad(sun)), 0.14), 0.62) if not moon else Vector3(0.45 * _flip, 0.75, 0.5)
	light.transform = Transform3D(Basis(), Vector3.ZERO).looking_at(-from.normalized())
	light.light_color = Color(0.55, 0.68, 1.0) if moon else Color(1.0, 0.62, 0.36).lerp(Color(1.0, 0.95, 0.88), clampf(sun / 22.0, 0.0, 1.0))
	light.light_energy = (0.16 if moon else lerpf(0.15, 1.5, clampf((sun + 2.0) / 14.0, 0.0, 1.0))) * lerpf(1.0, 0.22, _overcast)
	light.shadow_enabled = _overcast < 0.9
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 260.0
	light.shadow_blur = 1.5
	add_child(light)


static func _rgb(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)


# --- Ground and distance ---

## Average colour of open land, by ground type and season.
func _land_color() -> Color:
	var colors := {
		"grass": {"green": Color("3f5a22"), "autumn": Color("6a6430"), "bare": Color("6b6242")},
		"dry": {"green": Color("77743c"), "autumn": Color("8a7a48"), "bare": Color("7d7150")},
		"desert": {"green": Color("a5835a"), "autumn": Color("a5835a"), "bare": Color("a08260")},
	}
	return colors[_scenery["ground"]][_weather["leaves"]]


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(5000, 5000)
	var material := ShaderMaterial.new()
	material.shader = GROUND
	var cold := clampf(remap(float(_weather["temperature"]), -7.0, -14.0, 0.0, 1.0), 0.0, 1.0)
	var values := {
		"grain": Rink.grain(), "plaza_front": _front + 14.0, "land": _land_color(), "accent": ArenaDesign.color("primary", _home),
		"water": MatchWeather.WATERS.find(_scenery["water"]), "frozen": cold if _scenery["water"] == "river" else cold * 0.5,
		"snow": _weather["snow_cover"], "wet": _weather["wet"], "raining": 1.0 if _weather["sky"] == "rain" else 0.0, "wind": float(_weather["wind"]) / 40.0,
	}
	if _scenery["ground"] == "desert":
		values["paving"] = Color("a08a72")
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	_show(plane, material)


## Must match shore() in ground.gdshader.
func _is_water(x: float, z: float, margin := 6.0) -> bool:
	match _scenery["water"]:
		"harbour": return z > -330.0 - margin and (z < -105.0 + margin or x > 108.0 - margin)
		"river":
			var bend := sin(x * 0.006) * 26.0
			return z < -112.0 + bend + margin and z > -185.0 + bend - margin
		"lake": return x + z * 0.15 > 115.0 - margin and z < 60.0 + margin
		"inlet": return z < -135.0 - sin(x * 0.01) * 14.0 + margin and z > -620.0 - margin
	return false


func _build_land() -> void:
	# As high as it looks from town: the real slopes are much further away.
	var tall: float = _scenery["terrain_height"] * (0.42 if _scenery["terrain"] == "mountains" else 1.0)
	var kind: String = _scenery["terrain"]
	var noise := FastNoiseLite.new()
	noise.seed = hash(_home.city)
	noise.frequency = 0.0011 if kind == "mountains" else 0.0016
	noise.fractal_octaves = 5
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if kind == "mountains" else FastNoiseLite.FRACTAL_FBM
	# A fan of rings behind the arena; the camera never looks the other way.
	var around := 170
	var out := 24
	var start := 640.0 if kind == "mountains" else 520.0
	var points: Array[PackedVector3Array] = []
	for ring in out + 1:
		var share := ring / float(out)
		var far := start + 2600.0 * pow(share, 1.3)
		var line := PackedVector3Array()
		for i in around + 1:
			var angle := lerpf(-PI * 1.12, PI * 0.12, i / float(around))
			var x := cos(angle) * far
			var z := sin(angle) * far
			var up := noise.get_noise_2d(x, z) * 0.5 + 0.5
			var rise := smoothstep(0.0, 0.7, share)
			var height := tall * rise * (pow(up, 1.7) * 1.5 if kind == "mountains" else 0.35 + up * 0.75)
			line.append(Vector3(x, height - 1.5 - (12.0 if ring == 0 else 0.0), z))
		points.append(line)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	for line in points:
		for p in line:
			surface.add_vertex(p)
	for ring in out:
		for i in around:
			var a := ring * (around + 1) + i
			var b := a + around + 1
			for k: int in [a, b + 1, a + 1, a, b, b + 1]:
				surface.add_index(k)
	surface.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = LAND
	var month_low: float = _weather["temperature"]
	# Mountains keep their snow long after the town has lost it.
	var line_height := 100000.0
	if _weather["snow_cover"] > 0.0:
		line_height = -200.0
	elif kind == "mountains" and month_low < 16.0:
		line_height = lerpf(0.25, 0.95, clampf(month_low / 16.0, 0.0, 1.0)) * tall
	var forest_color := Color("23361d")
	if _weather["leaves"] == "autumn" and not "conifer" in _scenery["trees"].slice(0, 1):
		forest_color = Color("6e4a22")
	elif _weather["leaves"] == "bare" and not "conifer" in _scenery["trees"]:
		forest_color = Color("4a3f35")
	var values := {"grain": Rink.grain(), "land": _land_color(), "forest_color": forest_color, "forest": _scenery["forest"], "snow_line": line_height,
		"rock": Color("8a6a50") if _scenery["ground"] == "desert" else Color("6a6560")}
	for key: String in values:
		material.set_shader_parameter(key, values[key])
	_show(surface.commit(), material)


# --- The arena ---

func _build_arena() -> void:
	var outside: Dictionary = _design["outside"]
	var corners: String = _design["corners"]
	var wall_kind: int = ArenaMesh.MATERIALS.get(outside["walls"] if outside["walls"] else _design["wall"]["material"], 0)
	var wall_color := ArenaDesign.color(outside["wall_color"] if outside["wall_color"] else _design["wall"]["color"], _home)
	var glass := ArenaDesign.color(outside["window_color"], _home)
	var loop := _closed(Bowl.plan(corners, _walls))
	var base: float = outside["base_height"]
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var glassy := []
	for i in loop.size() - 1:
		var pieces := maxi(ceili(loop[i].distance_to(loop[i + 1]) / 4.0), 1)
		for k in pieces:
			low.append(loop[i].lerp(loop[i + 1], k / float(pieces)))
	low.append(low[0])
	for i in low.size():
		high.append(low[i] + Vector3.UP * (_eaves(low[i]) + 0.9))
	for i in low.size() - 1:
		var middle := (low[i] + low[i + 1]) * 0.5
		var end_wall := absf(middle.x) > Bowl.HALF_LENGTH and absf(middle.z) < Bowl.HALF_WIDTH + 4.0
		var side := "right" if middle.x > 0.0 else "left"
		glassy.append((end_wall and _design["wall"][side] == "glass") or (outside["windows"] == "curtain" and middle.z > 8.0))
	# Runs of plain wall and glass wall, so the patterns carry on around corners.
	var from := 0
	while from < glassy.size():
		var to := from
		while to < glassy.size() and glassy[to] == glassy[from]:
			to += 1
		var a := low.slice(from, to + 1)
		var b := high.slice(from, to + 1)
		if glassy[from]:
			var head := PackedVector3Array()
			for k in a.size():
				head.append(a[k] + Vector3.UP * minf(b[k].y - 1.6, 22.0))
			_mesh.strip(a, head, glass, ArenaMesh.Kind.WINDOW)
			_mesh.strip(head, b, wall_color, wall_kind)
		else:
			_mesh.strip(a, b, wall_color, wall_kind)
		from = to
	if base > 0.0:
		var out_low := Bowl._pushed(low, 0.5)
		out_low[-1] = out_low[0]
		var out_high := Bowl._raised(out_low, base)
		_mesh.strip(out_low, out_high, ArenaDesign.color(outside["base_color"], _home), ArenaMesh.Kind.CONCRETE)
		_mesh.strip(out_high, Bowl._raised(low, base), ArenaDesign.color(outside["base_color"], _home).lightened(0.1))
	_build_windows(outside, low, high, base, glass, wall_color, wall_kind)
	_build_roof(outside, corners)
	_build_entrance(outside, glass, wall_color, wall_kind)


static func _closed(points: PackedVector3Array) -> PackedVector3Array:
	var closed := points.duplicate()
	closed.append(points[0])
	return closed


func _roof(p: Vector3) -> float:
	return Bowl.roof_height(_design, _walls, p)


## The top of the wall. Under a factory roof that is where the teeth begin.
func _eaves(p: Vector3) -> float:
	return maxf(_design["roof"]["height"], 15.0) if _design["roof"]["shape"] == "sawtooth" else _roof(p)


## A row of sloping roofs, each ending in tall lit windows.
func _build_teeth(loop: PackedVector3Array, color: Color) -> void:
	var glass := ArenaDesign.color(_design["outside"]["window_color"], _home)
	for tooth in ArenaRoof.teeth(loop, _design):
		var low := Bowl._raised(tooth[0], 1.0)
		var high := Bowl._raised(tooth[1], 1.0)
		_mesh.strip(high, low, color, ArenaMesh.Kind.METAL)
		for end: int in [0, low.size() - 1]:
			# The three-cornered pieces of wall at both ends.
			var corner := Vector3(high[end].x, maxf(_design["roof"]["height"], 15.0) + 0.8, high[end].z)
			_mesh.quad(Vector3(low[end].x, corner.y, low[end].z), low[end], high[end], corner, ArenaDesign.color(_design["outside"]["wall_color"], _home), ArenaMesh.Kind.BRICK)
			_mesh.beam(low[end], high[end], 0.5, color.lightened(0.15), ArenaMesh.Kind.METAL)
		if tooth[2]:
			_mesh.strip(Bowl._raised(tooth[2], 1.0), high, glass, ArenaMesh.Kind.WINDOW)
		else:
			_mesh.strip(Bowl._raised(tooth[1], -4.0), high, color)


## Masts beside the building that hold up the ridges of a tent.
func _build_masts(edge: PackedVector3Array) -> void:
	var steel := Color("e8ecee")
	for k in range(-2, 3):
		var x := k * Bowl.RIDGE
		var ends := ArenaRoof.across(edge, x)
		if ends.x > ends.y:
			continue
		var top := Vector3(x, _roof(Vector3(x, 0, 0)) + 9.0, 0)
		for z: float in [ends.x - 4.0, ends.y + 4.0]:
			var mast := Vector3(x, _roof(Vector3(x, 0, z)) + 13.0, z)
			_mesh.beam(Vector3(x, 0, z + signf(z) * 2.0), mast, 0.7, steel)
			_mesh.box(mast, Vector3(1.0, 1.0, 1.0), ArenaDesign.color("accent", _home), ArenaMesh.Kind.GLOW, Basis(), 1.6)
			for share: float in [0.35, 0.7]:
				var held := Vector3(x, 0, z * (1.0 - share))
				held.y = _roof(held) + 1.1
				_mesh.beam(mast, held, 0.16, steel)
			_mesh.beam(mast, Vector3(x, 0, z + signf(z) * 11.0), 0.16, steel)
		_mesh.beam(Vector3(x, _roof(Vector3(x, 0, 0)) + 1.0, 0), top - Vector3.UP * 5.0, 0.3, steel)


func _build_roof(outside: Dictionary, corners: String) -> void:
	var over: float = outside["roof_overhang"]
	var wide: Array[float] = []
	for i in 4:
		wide.append(_walls[i] + over)
	var color := ArenaDesign.color(outside["roof_color"], _home)
	var shape: String = _design["roof"]["shape"]
	var kind: int = {"dome": ArenaMesh.Kind.CONCRETE, "saddle": ArenaMesh.Kind.CONCRETE, "tent": ArenaMesh.Kind.FABRIC}.get(shape, ArenaMesh.Kind.METAL)
	var edge := Bowl.plan(corners, wide)
	if shape == "sawtooth":
		_build_teeth(edge, color)
		return
	if shape == "tent":
		_build_masts(edge)
	var lines := ArenaRoof.slices(edge, 1.4 if shape == "tent" else 3.0, 17)
	for line in lines:
		for k in line.size():
			line[k].y = _roof(line[k]) + 1.0
	for i in lines.size() - 1:
		_mesh.strip(lines[i + 1], lines[i], color, kind)
	# The thick edge of the roof all the way round.
	var rim := PackedVector3Array()
	var loop := _closed(edge)
	for i in loop.size() - 1:
		var pieces := maxi(ceili(loop[i].distance_to(loop[i + 1]) / 3.0), 1)
		for k in pieces:
			rim.append(loop[i].lerp(loop[i + 1], k / float(pieces)))
	rim.append(rim[0])
	var under := PackedVector3Array()
	for i in rim.size():
		rim[i].y = _roof(rim[i]) + 1.05
		under.append(rim[i] - Vector3.UP * 1.1)
	_mesh.strip(under, rim, color.lightened(0.12))
	if over > 0.8:
		var inner := PackedVector3Array()
		for p in under:
			var back := p - Vector3(p.x, 0, p.z).normalized() * (over + 0.5)
			inner.append(back)
		_mesh.strip(inner, under, color.darkened(0.3))
	if _design["frames"]["style"] == "radial" and shape == "dome":
		# The ribs of the dome show on the outside too.
		var count: int = maxi(_design["frames"]["count"], 1)
		for i in count:
			var toward := Vector3(cos((i + 0.5) / count * TAU), 0, sin((i + 0.5) / count * TAU))
			var before := Vector3.ZERO
			for k in 7:
				var p := toward * lerpf(6.0, _reach(edge, toward) + 0.6, k / 6.0)
				p.y = _roof(p) + 1.5
				if k > 0:
					_mesh.beam(before, p, 1.0, color.lightened(0.15), ArenaMesh.Kind.CONCRETE, 1.4)
				before = p
	elif _design["roof"]["shape"] == "flat":
		# Plant rooms and vents.
		for i in 7:
			var p := Vector3(_rng.randf_range(-32, 32), 0, _rng.randf_range(-16, 10))
			var size := Vector3(_rng.randf_range(4, 10), _rng.randf_range(1.6, 3.2), _rng.randf_range(3, 7))
			_mesh.box(p + Vector3.UP * (_roof(p) + 1.0 + size.y * 0.5), size, Color("7d848b"), ArenaMesh.Kind.METAL)
	elif _design["roof"]["shape"] == "barrel" and outside["walls"] == "brick":
		for i in 5:
			var p := Vector3((i - 2) * 16.0, 0, 0)
			_mesh.box(p + Vector3.UP * (_roof(p) + 1.8), Vector3(2.4, 1.8, 2.4), Color("6f7a72"), ArenaMesh.Kind.METAL)


func _reach(loop: PackedVector3Array, toward: Vector3) -> float:
	for i in loop.size():
		var next := loop[(i + 1) % loop.size()]
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, Vector2(toward.x, toward.z) * 200.0, Vector2(loop[i].x, loop[i].z), Vector2(next.x, next.z))
		if hit != null:
			return (hit as Vector2).length()
	return 40.0


## Calls place(position on the wall, direction along it, direction out) every so many metres round the building.
func _along_wall(low: PackedVector3Array, spacing: float, place: Callable) -> void:
	var walked := spacing * 0.5
	for i in low.size() - 1:
		var length := low[i].distance_to(low[i + 1])
		if length < 0.01:
			continue
		var along := (low[i + 1] - low[i]) / length
		while walked < length:
			place.call(low[i] + along * walked, along, Vector3(along.z, 0, -along.x))
			walked += spacing
		walked -= length


func _build_windows(outside: Dictionary, low: PackedVector3Array, _high: PackedVector3Array, base: float, glass: Color, wall_color: Color, wall_kind: int) -> void:
	var columns: int = outside["columns"]
	var round_trip := 0.0
	for i in low.size() - 1:
		round_trip += low[i].distance_to(low[i + 1])
	var plain := func(p: Vector3) -> bool: return not (absf(p.x) > Bowl.HALF_LENGTH and absf(p.z) < Bowl.HALF_WIDTH + 4.0 and _design["wall"]["right" if p.x > 0.0 else "left"] == "glass")
	match outside["windows"]:
		"arched":
			_along_wall(low, 8.4, func(p: Vector3, along: Vector3, out: Vector3) -> void:
				var tall := minf(_roof(p) - 6.5, 9.0)
				var a := p + out * 0.12 + Vector3.UP * 4.6
				var half := along * 2.1
				_mesh.quad(a - half, a + half, a + half + Vector3.UP * tall, a - half + Vector3.UP * tall, glass, ArenaMesh.Kind.ARCH, Rect2(0, 0, 1, 1))
				_mesh.box(a - Vector3.UP * 0.25 + out * 0.15, Vector3(4.8, 0.4, 0.5), Color("b5aa98"), ArenaMesh.Kind.PLAIN, Basis(along, Vector3.UP, along.cross(Vector3.UP)))
				var pier := p + along * 4.2
				_mesh.box(pier + out * 0.35 + Vector3.UP * (_roof(pier) + 0.4) * 0.5, Vector3(1.5, _roof(pier) + 0.4, 0.8), wall_color.lightened(0.06), wall_kind, Basis(along, Vector3.UP, along.cross(Vector3.UP))))
		"band":
			_along_wall(low, 5.0, func(p: Vector3, along: Vector3, out: Vector3) -> void:
				var a := p + out * 0.1 + Vector3.UP * (_roof(p) - 3.4)
				_mesh.quad(a - along * 2.2, a + along * 2.2, a + along * 2.2 + Vector3.UP * 1.9, a - along * 2.2 + Vector3.UP * 1.9, glass, ArenaMesh.Kind.SUITE, Rect2(p.x, 0, 4.4, 1.9), 1.9))
		"slots":
			_along_wall(low, round_trip / maxf(columns * 2.0, 8.0), func(p: Vector3, along: Vector3, out: Vector3) -> void:
				var tall := _roof(p) - base - 3.6
				var a := p + out * 0.1 + Vector3.UP * (base + 1.4)
				_mesh.quad(a - along * 0.8, a + along * 0.8, a + along * 0.8 + Vector3.UP * tall, a - along * 0.8 + Vector3.UP * tall, glass, ArenaMesh.Kind.SUITE, Rect2(p.x * 3.0, 0, 1.6, tall), tall))
		"factory":
			# Tall steel windows between brick piers.
			_along_wall(low, 7.0, func(p: Vector3, along: Vector3, out: Vector3) -> void:
				var tall := _eaves(p) - 6.0
				var a := p + out * 0.12 + Vector3.UP * 3.4
				_mesh.quad(a - along * 2.3, a + along * 2.3, a + along * 2.3 + Vector3.UP * tall, a - along * 2.3 + Vector3.UP * tall, glass, ArenaMesh.Kind.WINDOW)
				var pier := p + along * 3.5
				_mesh.box(pier + out * 0.35 + Vector3.UP * (_eaves(pier) + 0.6) * 0.5, Vector3(1.2, _eaves(pier) + 0.6, 0.8), wall_color.lightened(0.06), wall_kind, Basis(along, Vector3.UP, along.cross(Vector3.UP))))
		"grid":
			# Boxes of glass and wall, a different pattern on every floor.
			_along_wall(low, 6.0, func(p: Vector3, along: Vector3, out: Vector3) -> void:
				for floor_number in floori((_eaves(p) - base - 2.0) / 5.4):
					if (floori(p.x / 6.0) + floori(p.z / 6.0) + floor_number) % 3 == 0:
						continue
					var a := p + out * 0.14 + Vector3.UP * (base + 1.2 + floor_number * 5.4)
					_mesh.quad(a - along * 2.8, a + along * 2.8, a + along * 2.8 + Vector3.UP * 4.4, a - along * 2.8 + Vector3.UP * 4.4, glass, ArenaMesh.Kind.SUITE, Rect2(p.x + floor_number * 7.0, 0, 5.6, 4.4), 4.4))
		"neon":
			# Lines of light all the way round.
			for k in 5:
				var y := base + 3.0 + k * 3.6
				var line := Bowl._pushed(low, 0.35)
				line[-1] = line[0]
				for i in line.size() - 1:
					if y < _eaves(line[i]):
						_mesh.beam(line[i] + Vector3.UP * y, line[i + 1] + Vector3.UP * y, 0.3, ArenaDesign.color("accent" if k % 2 == 0 else "primary", _home).lightened(0.1), ArenaMesh.Kind.GLOW, 0.0, 2.2)
		"gable":
			_along_wall(low, 6.0, func(p: Vector3, along: Vector3, out: Vector3) -> void:
				if plain.call(p):
					var a := p + out * 0.1 + Vector3.UP * 3.4
					_mesh.quad(a - along * 1.9, a + along * 1.9, a + along * 1.9 + Vector3.UP * 2.6, a - along * 1.9 + Vector3.UP * 2.6, glass, ArenaMesh.Kind.SUITE, Rect2(p.x, 0, 3.8, 2.6), 2.6))
	if columns > 0 and outside["windows"] != "arched":
		# Fins, posts or frames that stand out from the wall, like the ones inside.
		var frame := ArenaDesign.color(_design["frames"]["color"], _home)
		var deep := 2.2 if outside["windows"] == "slots" else 0.8
		_along_wall(low, round_trip / (columns * (2.0 if outside["windows"] == "slots" else 3.0)), func(p: Vector3, along: Vector3, out: Vector3) -> void:
			var spot := p + along * (round_trip / (columns * 4.0) if outside["windows"] == "slots" else 0.0)
			var tall := _roof(spot) + 0.8
			_mesh.box(spot + out * deep * 0.5 + Vector3.UP * tall * 0.5, Vector3(0.7, tall, deep), frame, ArenaMesh.MATERIALS.get(_design["frames"]["material"], 0), Basis(along, Vector3.UP, along.cross(Vector3.UP))))


func _doors(center: Vector3, count: int) -> void:
	for i in count:
		var p := center + Vector3((i - (count - 1) * 0.5) * 2.6, 0, 0)
		_mesh.quad(p + Vector3(1.1, 0, 0), p - Vector3(1.1, 0, 0), p + Vector3(-1.1, 2.9, 0), p + Vector3(1.1, 2.9, 0), Color(1.0, 0.86, 0.62), ArenaMesh.Kind.GLOW, Rect2(0, 0, 1, 1), 0.95)
		_mesh.box(p + Vector3(0, 1.45, 0.05), Vector3(0.12, 2.9, 0.12), Color(0.12, 0.12, 0.13))
		_mesh.box(p + Vector3(1.3, 1.5, 0.05), Vector3(0.4, 3.0, 0.2), Color(0.12, 0.12, 0.13))


func _build_entrance(outside: Dictionary, glass: Color, wall_color: Color, wall_kind: int) -> void:
	var z := _front
	var trim := ArenaDesign.color("primary", _home)
	match outside["entrance"]:
		"arch":
			# A tall brick front with a great arched window, as on old halls.
			var tall := _roof(Vector3(0, 0, z)) + 6.0
			_mesh.box(Vector3(0, tall * 0.5, z + 1.0), Vector3(30, tall, 6.0), wall_color.lightened(0.04), wall_kind)
			_mesh.box(Vector3(0, tall + 0.3, z + 1.0), Vector3(31, 1.0, 7.0), Color("b5aa98"))
			for x: float in [-13.0, 13.0]:
				_mesh.box(Vector3(x, tall * 0.5 + 1.4, z + 1.5), Vector3(4.0, tall + 2.8, 7.0), wall_color, wall_kind)
			var a := Vector3(0, 7.4, z + 4.1)
			_mesh.quad(a + Vector3(6.5, 0, 0), a - Vector3(6.5, 0, 0), a + Vector3(-6.5, 11.0, 0), a + Vector3(6.5, 11.0, 0), glass, ArenaMesh.Kind.ARCH, Rect2(0, 0, 1, 1))
			_mesh.box(Vector3(0, 4.9, z + 6.6), Vector3(20, 1.5, 5.4), Color("2a2624"))
			for i in 20:
				_mesh.box(Vector3(-9.5 + i, 4.0, z + 9.35), Vector3(0.22, 0.22, 0.1), Color(1.0, 0.85, 0.55), ArenaMesh.Kind.GLOW, Basis(), 3.0)
			_doors(Vector3(0, 0, z + 4.15), 6)
		"atrium":
			var tall := _roof(Vector3(0, 0, z)) * 0.72
			var half := 17.0
			var deep := 9.0
			var corners: Array[Vector3] = [Vector3(half, 0, z - 1.0), Vector3(half * 0.86, 0, z + deep), Vector3(-half * 0.86, 0, z + deep), Vector3(-half, 0, z - 1.0)]
			var low := PackedVector3Array(corners)
			_mesh.strip(low, Bowl._raised(low, tall), glass, ArenaMesh.Kind.WINDOW)
			_mesh.box(Vector3(0, tall + 0.4, z + deep * 0.5), Vector3(half * 2.0 + 3.0, 0.9, deep + 4.0), Color("e9edef"))
			_mesh.box(Vector3(0, 4.0, z + deep + 2.2), Vector3(24, 0.35, 4.6), trim)
			_doors(Vector3(0, 0, z + deep + 0.08), 7)
		"stairs":
			# Wide steps up to a deep concrete canopy.
			for i in 6:
				_mesh.box(Vector3(0, 0.15 + i * 0.3, z + 11.0 - i * 0.9), Vector3(44.0 - i * 1.0, 0.3, 14.0 - i * 1.8 + 6.0), Color("9c9488").darkened(0.04 * (i % 2)), ArenaMesh.Kind.PLAIN)
			_mesh.box(Vector3(0, 8.0, z + 4.5), Vector3(36, 2.4, 11.0), wall_color.lightened(0.05), ArenaMesh.Kind.CONCRETE)
			for x: float in [-15.0, -5.0, 5.0, 15.0]:
				_mesh.box(Vector3(x, 4.2, z + 8.0), Vector3(1.6, 6.0, 1.6), wall_color, ArenaMesh.Kind.CONCRETE)
			_mesh.quad(Vector3(16, 1.9, z + 0.6), Vector3(-16, 1.9, z + 0.6), Vector3(-16, 6.8, z + 0.6), Vector3(16, 6.8, z + 0.6), glass, ArenaMesh.Kind.SUITE, Rect2(0, 0, 32, 4.9), 4.9)
			_mesh.box(Vector3(0, 6.7, z + 4.5), Vector3(30, 0.12, 0.5), Color(1.0, 0.9, 0.72), ArenaMesh.Kind.GLOW, Basis(), 2.2)
		"gantry":
			# The old works' gatehouse, with a crane beam over it and chimneys behind.
			var steel := ArenaDesign.color(_design["frames"]["color"], _home)
			_mesh.box(Vector3(0, 5.0, z + 3.0), Vector3(32, 10.0, 7.0), wall_color.lightened(0.05), wall_kind)
			_mesh.box(Vector3(0, 10.2, z + 3.0), Vector3(33, 0.6, 8.0), Color("8d8578"))
			for x: float in [-18.0, 18.0]:
				_mesh.beam(Vector3(x, 0, z + 9.5), Vector3(x, 15.0, z + 9.5), 1.0, steel, ArenaMesh.Kind.METAL)
			_mesh.beam(Vector3(-22, 15.4, z + 9.5), Vector3(22, 15.4, z + 9.5), 1.0, steel, ArenaMesh.Kind.METAL, 1.7)
			_mesh.box(Vector3(20.5, 14.0, z + 9.5), Vector3(2.4, 1.4, 1.8), ArenaDesign.color("accent", _home), ArenaMesh.Kind.METAL)
			_mesh.beam(Vector3(20.5, 13.4, z + 9.5), Vector3(20.5, 7.5, z + 9.5), 0.14, Color(0.1, 0.1, 0.1))
			for x: float in [-34.0, -26.0]:
				_cylinder(Vector3(x, 0, 6), 2.4, 1.6, _eaves(Vector3.ZERO) + 22.0, wall_color, ArenaMesh.Kind.BRICK, 14)
				_cylinder(Vector3(x, _eaves(Vector3.ZERO) + 19.0, 6), 2.0, 2.0, 1.6, ArenaDesign.color("accent", _home), ArenaMesh.Kind.PLAIN, 14)
			_doors(Vector3(0, 0, z + 6.6), 7)
		"sail":
			# One more sail stretched over a glass front.
			var low := PackedVector3Array([Vector3(16, 0, z + 5.0), Vector3(-16, 0, z + 5.0)])
			_mesh.strip(low, Bowl._raised(low, 7.5), glass, ArenaMesh.Kind.WINDOW)
			for x: float in [-16.0, 16.0]:
				_mesh.quad(Vector3(x, 0, z + 5.0), Vector3(x, 0, z - 1.0), Vector3(x, 7.5, z - 1.0), Vector3(x, 7.5, z + 5.0), glass, ArenaMesh.Kind.WINDOW)
			for i in 12:
				var a := (i / 12.0 - 0.5) * 2.0
				var c := ((i + 1) / 12.0 - 0.5) * 2.0
				var rise := func(t: float) -> float: return 7.6 + 5.0 * pow(1.0 - absf(t), 1.6)
				_mesh.quad(Vector3(a * 21.0, rise.call(a) - 0.6, z + 14.0), Vector3(c * 21.0, rise.call(c) - 0.6, z + 14.0), Vector3(c * 19.0, rise.call(c) + 0.8, z - 1.0), Vector3(a * 19.0, rise.call(a) + 0.8, z - 1.0), Color("f2f2ee"), ArenaMesh.Kind.FABRIC)
			for x: float in [-20.5, 20.5]:
				_mesh.beam(Vector3(x, 0, z + 14.5), Vector3(x, 9.0, z + 13.8), 0.5, Color("e8ecee"))
			_doors(Vector3(0, 0, z + 5.1), 7)
		"portal":
			# A black box with rings of light getting smaller towards the doors.
			_mesh.box(Vector3(0, 7.0, z + 3.0), Vector3(34, 14.0, 8.0), Color("101014"))
			for k in 4:
				var half := 16.0 - k * 2.4
				var top := 13.2 - k * 2.0
				var at := z + 10.4 - k * 0.9
				var tint := ArenaDesign.color("accent" if k % 2 == 0 else "primary", _home).lightened(0.1)
				for side: float in [-1.0, 1.0]:
					_mesh.beam(Vector3(side * half, 0, at), Vector3(side * half, top, at), 0.35, tint, ArenaMesh.Kind.GLOW, 0.0, 2.6)
				_mesh.beam(Vector3(-half, top, at), Vector3(half, top, at), 0.35, tint, ArenaMesh.Kind.GLOW, 0.0, 2.6)
			_doors(Vector3(0, 0, z + 7.1), 6)
		"porch":
			# A gabled timber porch on big round posts.
			var wood := ArenaDesign.color(_design["frames"]["color"], _home)
			for side: float in [-1.0, 1.0]:
				for d: float in [2.0, 9.0]:
					_mesh.beam(Vector3(side * 9.5, 0, z + d), Vector3(side * 9.5, 7.6, z + d), 1.0, wood, ArenaMesh.Kind.WOOD)
				var eave := side * 12.0
				_mesh.quad(Vector3(eave, 7.0, z + 11.0), Vector3(eave, 7.0, z - 1.0), Vector3(0, 13.2, z - 1.0), Vector3(0, 13.2, z + 11.0), ArenaDesign.color(outside["roof_color"], _home), ArenaMesh.Kind.METAL)
				_mesh.quad(Vector3(eave, 6.6, z + 10.8), Vector3(eave, 6.6, z - 1.0), Vector3(0, 12.8, z - 1.0), Vector3(0, 12.8, z + 10.8), wood.darkened(0.2), ArenaMesh.Kind.WOOD)
				_mesh.beam(Vector3(eave, 6.9, z + 11.0), Vector3(0, 13.1, z + 11.0), 0.7, wood, ArenaMesh.Kind.WOOD, 1.0)
			_mesh.beam(Vector3(-9.5, 7.6, z + 9.0), Vector3(9.5, 7.6, z + 9.0), 0.8, wood, ArenaMesh.Kind.WOOD, 1.1)
			_mesh.beam(Vector3(0, 7.6, z + 9.0), Vector3(0, 12.6, z + 9.0), 0.6, wood, ArenaMesh.Kind.WOOD)
			_mesh.quad(Vector3(9, 3.2, z + 0.7), Vector3(-9, 3.2, z + 0.7), Vector3(-9, 7.2, z + 0.7), Vector3(9, 7.2, z + 0.7), glass, ArenaMesh.Kind.SUITE, Rect2(0, 0, 18, 4.0), 4.0)
			_doors(Vector3(0, 0, z + 0.75), 5)
		_:
			_mesh.box(Vector3(0, 3.4, z + 2.4), Vector3(26, 6.8, 6.0), wall_color.lightened(0.05), wall_kind)
			_mesh.box(Vector3(0, 5.2, z + 8.5), Vector3(28, 0.7, 8.0), trim)
			for x: float in [-12.5, -4.2, 4.2, 12.5]:
				_mesh.beam(Vector3(x, 0, z + 11.6), Vector3(x, 4.9, z + 11.6), 0.35, Color("e4e8ea"))
			_mesh.box(Vector3(0, 4.78, z + 8.5), Vector3(24, 0.08, 0.5), Color(1.0, 0.94, 0.82), ArenaMesh.Kind.GLOW, Basis(), 2.4)
			_doors(Vector3(0, 0, z + 5.45), 6)


# --- Signs ---

## Everything written on the building goes in one picture: the name on top, tonight's match below, and the logo beside them.
func _build_signs() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1536, 512)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	JerseyPrints.add_text(viewport, _home.full_name().to_upper(), Rect2(8, 0, 1008, 224), 150)
	var board := ColorRect.new()
	board.color = Color(0.03, 0.035, 0.05)
	board.position = Vector2(0, 256)
	board.size = Vector2(1024, 256)
	viewport.add_child(board)
	var stripe := ColorRect.new()
	stripe.color = _home.primary.lightened(0.15)
	stripe.position = Vector2(0, 256)
	stripe.size = Vector2(1024, 26)
	viewport.add_child(stripe)
	JerseyPrints.add_text(viewport, "TONIGHT", Rect2(20, 282, 984, 90), 62, Color(1.0, 0.86, 0.5))
	JerseyPrints.add_text(viewport, "%s  VS  %s" % [_home.name.to_upper(), _away.name.to_upper()], Rect2(20, 366, 984, 120), 100)
	var logo := TeamArt.logo(_home)
	var picture := TextureRect.new()
	picture.texture = logo if logo else _crest
	picture.modulate = Color.WHITE if logo else _home.primary.lightened(0.35)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = Vector2(1034, 10)
	picture.size = Vector2(492, 492)
	viewport.add_child(picture)
	_facade.set_shader_parameter("sign_text", viewport.get_texture())

	var name_part := Rect2(0, 0.02, 0.667, 0.42)
	var match_part := Rect2(0, 0.5, 0.667, 0.5)
	var logo_part := Rect2(0.673, 0.02, 0.32, 0.96)
	var dark := Color(0.10, 0.11, 0.13)
	var z := _front
	var eaves := _roof(Vector3(0, 0, z))
	match _design["outside"]["sign"]:
		"marquee":
			_sign(Vector3(0, 21.8, z + 4.2), Vector2(22, 4.4), name_part, 1.3)
			_sign(Vector3(0, 4.9, z + 9.42), Vector2(13, 1.45), Rect2(0, 0.715, 0.667, 0.235), 1.4)
			_sign(Vector3(-13, 13.5, z + 5.1), Vector2(3.4, 3.4), logo_part, 1.2)
			_sign(Vector3(13, 13.5, z + 5.1), Vector2(3.4, 3.4), logo_part, 1.2)
		"screen":
			_mesh.box(Vector3(29, 13.0, z + 4.0), Vector3(17.0, 9.4, 1.0), dark, ArenaMesh.Kind.PLAIN, Basis(Vector3.UP, 0.12))
			_sign(Vector3(29, 13.0, z + 4.6), Vector2(16, 8.2), match_part, 1.5, 0.12)
			_sign(Vector3(0, eaves * 0.72 + 3.6, z + 9.0), Vector2(27, 4.8), name_part, 1.5)
			if _design["outside"]["entrance"] == "portal":
				# Above the rings of light, not across them.
				_sign(Vector3(-20, eaves * 0.72 + 3.6, z + 9.0), Vector2(6.4, 6.4), logo_part, 1.3)
			else:
				_sign(Vector3(0, eaves * 0.72 - 6.0, z + 9.15), Vector2(7.5, 7.5), logo_part, 1.3)
		"pylon":
			var foot := Vector3(-27 * _flip, 0, z + 23)
			_mesh.box(foot + Vector3(0, 8.5, -1.2), Vector3(1.2, 17, 1.2), Color("9c9488"), ArenaMesh.Kind.CONCRETE)
			_mesh.box(foot + Vector3(0, 13.4, 0), Vector3(12.4, 9.8, 0.9), dark)
			_sign(foot + Vector3(0, 11.2, 0.5), Vector2(11.4, 4.6), match_part, 1.3)
			_sign(foot + Vector3(0, 16.0, 0.5), Vector2(11.4, 2.6), name_part, 1.3)
			_mesh.box(Vector3(0, 8.0, z + 10.0), Vector3(21, 2.4, 0.1), dark)
			_sign(Vector3(0, 8.0, z + 10.12), Vector2(20, 2.2), name_part, 1.4)
			if _design["outside"]["entrance"] != "sail":
				_sign(Vector3(0, eaves - 4.6, z + 2.6), Vector2(8.0, 8.0), logo_part, 1.2)
		"gantry":
			_mesh.box(Vector3(0, 12.6, z + 9.5), Vector3(25, 4.2, 0.4), dark)
			_sign(Vector3(0, 12.6, z + 9.8), Vector2(24, 4.0), name_part, 1.4)
			_sign(Vector3(-12.6, 6.4, z + 6.6), Vector2(4.6, 4.6), logo_part, 1.3)
			_sign(Vector3(0, 6.6, z + 6.6), Vector2(12.0, 5.4), match_part, 1.3)
		"wall":
			if _design["outside"]["entrance"] == "porch":
				# The name hangs from the beam of the porch, with the logo in the gable.
				_mesh.box(Vector3(0, 7.7, z + 9.5), Vector3(15, 3.0, 0.3), dark)
				_sign(Vector3(0, 7.7, z + 9.7), Vector2(14, 3.0), name_part, 1.4)
				_sign(Vector3(0, 10.7, z + 11.4), Vector2(2.8, 2.8), logo_part, 1.3)
			else:
				_mesh.box(Vector3(0, minf(eaves - 1.6, 10.4), z + 1.6), Vector3(25, 5.0, 0.4), dark)
				_sign(Vector3(0, minf(eaves - 1.6, 10.4), z + 2.0), Vector2(24, 4.6), name_part, 1.4)
				_sign(Vector3(0, 6.7, z + 12.6), Vector2(3.0, 3.0), logo_part, 1.3)
			_mesh.box(Vector3(24, 3.3, z + 12), Vector3(8.4, 4.6, 0.6), dark)
			_mesh.box(Vector3(24, 0.6, z + 12), Vector3(1.0, 1.2, 0.5), dark)
			_sign(Vector3(24, 3.3, z + 12.35), Vector2(7.8, 4.0), match_part, 1.3)
		_:
			# Big letters standing on the edge of the roof.
			_mesh.box(Vector3(0, eaves + 1.5, z + 0.6), Vector3(34, 0.4, 0.4), dark)
			_sign(Vector3(0, eaves + 4.5, z + 0.8), Vector2(34, 5.8), name_part, 1.5)
			_sign(Vector3(0, eaves * 0.36, z + 9.2), Vector2(6.5, 6.5), logo_part, 1.2)
			_mesh.box(Vector3(-28 * _flip, 4.4, z + 6.0), Vector3(12.6, 6.8, 0.8), dark)
			_sign(Vector3(-28 * _flip, 4.6, z + 6.5), Vector2(11.8, 5.9), match_part, 1.3)


func _sign(center: Vector3, size: Vector2, part: Rect2, power: float, turn := 0.0) -> void:
	var across := Vector3(size.x * 0.5, 0, 0).rotated(Vector3.UP, turn)
	var up := Vector3.UP * size.y * 0.5
	_mesh.quad(center - across + up, center + across + up, center + across - up, center - across - up, Color.WHITE, ArenaMesh.Kind.PICTURE, part, power)


# --- Around the arena ---

## False close to where the camera flies, and on the building, the street and the water.
func _is_free(p: Vector3, room := 9.0) -> bool:
	if _is_water(p.x, p.z):
		return false
	if absf(p.x) < Bowl.HALF_LENGTH + _walls[0] + 7.0 and p.z < _front + 10.0 and p.z > -_front - 16.0:
		return false
	if absf(p.z - (_front + 54.0)) < 11.0:
		return false
	for i in 11:
		var t := i / 10.0
		var c := _path[0].lerp(_path[1], t).lerp(_path[1].lerp(_path[2], t), t)
		var away := Vector2(p.x - c.x, p.z - c.z)
		if away.length() < room:
			return false
		# Nothing tall close in front of the camera either.
		if away.length() < 34.0 and absf(away.angle_to(Vector2(-c.x, _front - c.z))) < 0.62:
			return false
	return true


func _build_plaza() -> void:
	var z := _front + 14.0
	var post := Color(0.13, 0.14, 0.15)
	var warm := Color(1.0, 0.80, 0.52)
	var lamps := 0
	for side: float in [1.0, -1.0]:
		for i in 6:
			for place: Vector3 in [Vector3(side * (13.0 + i * 13.0), 0, z + 26.0), Vector3(side * (20.0 + i * 22.0), 0, z + 51.0)]:
				if not _is_free(place, 8.0):
					continue
				_mesh.beam(place, place + Vector3.UP * 6.4, 0.16, post)
				_mesh.box(place + Vector3(0, 6.5, 0), Vector3(1.1, 0.16, 0.45), post)
				_mesh.box(place + Vector3(0, 6.36, 0), Vector3(0.9, 0.12, 0.36), warm, ArenaMesh.Kind.GLOW, Basis(), 5.0)
				if lamps < 4 and _night > 0.3 and place.z < z + 30.0:
					_lamp(place + Vector3.UP * 5.8, warm, 5.0 * _night, 24.0)
					lamps += 1
	# Benches and planters.
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var p := Vector3(side * (16.0 + i * 11.0), 0, z + 8.0)
			_mesh.box(p + Vector3.UP * 0.4, Vector3(4.6, 0.8, 2.2), Color("8d8a84"), ArenaMesh.Kind.CONCRETE)
			_mesh.box(p + Vector3(0, 0.45, 2.0), Vector3(3.6, 0.12, 0.55), Color("6e4b2c"), ArenaMesh.Kind.WOOD)
	if _night > 0.15:
		for x: float in [-24.0, 24.0]:
			_lamp(Vector3(x, 9.0, _front + 32.0), Color(1.0, 0.82, 0.58), 5.0 * _night, 40.0)
		# Light spilling from the doors, and floodlights in the team's colour on the walls.
		_lamp(Vector3(0, 4.0, _front + 15.0), Color(1.0, 0.84, 0.62), 5.0 * _night, 30.0)
		var team_light := ArenaDesign.color("primary", _home).lightened(0.25)
		for x: float in [-34.0, 34.0]:
			_lamp(Vector3(x, 3.0, _front + 9.0), team_light, 7.0 * _night, 34.0)
	# Cars going by and parked along the street.
	var cars := MultiMesh.new()
	cars.transform_format = MultiMesh.TRANSFORM_3D
	var car := ArenaMesh.new()
	car.box(Vector3(0, 0.62, 0), Vector3(4.4, 0.62, 1.8), Color.WHITE)
	car.box(Vector3(-0.2, 1.18, 0), Vector3(2.4, 0.55, 1.6), Color(0.10, 0.12, 0.14))
	for w: float in [-1.35, 1.35]:
		car.box(Vector3(w, 0.33, 0), Vector3(0.66, 0.66, 1.84), Color(0.03, 0.03, 0.03))
	for s: float in [-0.6, 0.6]:
		car.box(Vector3(2.2, 0.68, s), Vector3(0.06, 0.18, 0.4), Color(1.0, 0.95, 0.85), ArenaMesh.Kind.GLOW, Basis(), 4.0)
		car.box(Vector3(-2.2, 0.72, s), Vector3(0.06, 0.16, 0.4), Color(1.0, 0.05, 0.03), ArenaMesh.Kind.GLOW, Basis(), 2.5)
	cars.use_colors = true
	cars.mesh = car.commit()
	cars.instance_count = 26
	var paints: Array[Color] = [Color("c8ccd0"), Color("2c3238"), Color("7f1d1d"), Color("26425e"), Color("e6e6e2"), Color("565c60")]
	for i in cars.instance_count:
		var way := 1.0 if i % 2 == 0 else -1.0
		var p := Vector3(_rng.randf_range(-190, 190), 0, _front + 54.0 + way * 6.2)
		if i > 13:
			p = Vector3(-150.0 + i * 11.0, 0, _front + 54.0 + way * 2.1)
		cars.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.0 if way > 0.0 else PI), p))
		cars.set_instance_color(i, paints[_rng.randi() % paints.size()])
	_show_many(cars, _facade)


func _lamp(place: Vector3, color: Color, power: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = place
	light.light_color = color
	light.light_energy = power
	light.omni_range = reach
	light.light_specular = 0.2
	add_child(light)


## Landmarks that say what kind of town this is.
func _build_extras() -> void:
	match _scenery["extra"]:
		"cranes":
			for i in 3:
				var p := Vector3(150.0 + i * 46.0, 0, -345.0)
				var red := Color("b0382c") if i != 1 else Color("3a6ea5")
				for x: float in [-9.0, 9.0]:
					for z: float in [-8.0, 8.0]:
						_mesh.beam(p + Vector3(x, 0, z), p + Vector3(x, 38, z), 2.0, red)
				_mesh.beam(p + Vector3(0, 38, -24), p + Vector3(0, 40, 46), 3.0, red)
				_mesh.beam(p + Vector3(0, 38, 0), p + Vector3(0, 58, 0), 2.0, red)
				_mesh.beam(p + Vector3(0, 58, 0), p + Vector3(0, 40, 44), 0.9, red)
				_mesh.box(p + Vector3(0, 59, 0), Vector3(1.6, 1.6, 1.6), Color(1.0, 0.1, 0.05), ArenaMesh.Kind.GLOW, Basis(), 4.0)
			# A ship at the quay, stacked with containers.
			_mesh.box(Vector3(225, 5, -300), Vector3(120, 12, 18), Color("29384a"))
			for i in 22:
				_mesh.box(Vector3(178 + (i % 11) * 9.0, 14.5 + (i / 11) * 6.0, -300), Vector3(8.4, 5.8, 14), paint_for(i))
		"smokestacks":
			for i in 3:
				var p := Vector3((-215.0 - i * 26.0) * _flip, 0, -330.0 - i * 20.0)
				if _is_water(p.x, p.z):
					continue
				var tall := 62.0 + i * 9.0
				_cylinder(p, 3.4, 2.4, tall, Color("a0522f") if i != 1 else Color("b9b2a6"), ArenaMesh.Kind.BRICK)
				_mesh.box(p + Vector3.UP * (tall + 0.5), Vector3(1.4, 1.4, 1.4), Color(1.0, 0.1, 0.05), ArenaMesh.Kind.GLOW, Basis(), 5.0)
		"silos":
			for i in 7:
				_cylinder(Vector3((-150.0 - i * 13.0) * _flip, 0, -300.0), 6.4, 6.4, 40.0, Color("c9c4b8"), ArenaMesh.Kind.CONCRETE)
			_mesh.box(Vector3(-190.0 * _flip, 28, -300), Vector3(16, 56, 16), Color("d3cec2"), ArenaMesh.Kind.CONCRETE)
			_mesh.box(Vector3(-190.0 * _flip, 43.5, -300), Vector3(92, 5, 9), Color("bdb8ac"), ArenaMesh.Kind.METAL)
		"spires":
			for i in 3:
				var p := Vector3([-125.0, 140.0, -235.0][i] * _flip, 0, [-235.0, -290.0, -330.0][i])
				if _is_water(p.x, p.z):
					p.z = -380.0
				var tall := 32.0 + i * 4.0
				_mesh.box(p + Vector3.UP * tall * 0.5, Vector3(9, tall, 9), Color("9d9484"), ArenaMesh.Kind.CONCRETE)
				_cylinder(p + Vector3.UP * tall, 6.2, 0.15, 26.0, Color("4f7a6a"), ArenaMesh.Kind.PLAIN, 4)
		"yachts":
			for i in 34:
				var p := Vector3(118.0 + (i % 5) * 13.0, 0.6, -84.0 + (i / 5) * 20.0)
				_mesh.box(p, Vector3(8.5, 1.4, 2.6), Color("e9ecee"))
				_mesh.beam(p, p + Vector3.UP * 12.0, 0.16, Color("dfe3e6"))
				_mesh.beam(p + Vector3(0, 1.8, 0), p + Vector3(-3.6, 1.8, 0), 0.3, Color("2f5f86"))


static func paint_for(i: int) -> Color:
	return [Color("a33b2b"), Color("2f5d86"), Color("c9a13b"), Color("4d7a52"), Color("b8b4aa")][i * 7 % 5]


func _cylinder(foot: Vector3, low: float, high: float, tall: float, color: Color, kind: int, sides := 10) -> void:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for i in sides + 1:
		var around := Vector3(cos(i * TAU / sides + 0.785), 0, sin(i * TAU / sides + 0.785))
		a.append(foot + around * low)
		b.append(foot + around * high + Vector3.UP * tall)
	_mesh.strip(a, b, color, kind)
	if high > 1.0:
		_mesh.strip(b, _pinched(b, foot + Vector3.UP * tall), color.darkened(0.2), kind)


static func _pinched(points: PackedVector3Array, middle: Vector3) -> PackedVector3Array:
	var all := points.duplicate()
	all.fill(middle)
	return all


# --- The town ---

func _build_town() -> void:
	var boxes: Array = []
	var roofs: Array = []
	var tall_colors: Array = WALLS.get(_scenery["style"], WALLS["mixed"])
	var low_colors: Array = WALLS.get(_scenery["low_style"], WALLS["brick"])
	var glass := 0.85 if _scenery["style"] == "glass" else 0.25
	var typical: float = _scenery["tower_height"]
	var towers: int = _scenery["towers"]
	# Downtown is a cluster behind the arena, tallest in the middle.
	var middle := Vector2(-150.0 * _flip, -400.0)
	match _scenery["water"]:
		"harbour": middle = Vector2(-70, -430)
		"lake": middle = Vector2(-140, -360)
		"river": middle = Vector2(-150 * _flip, -330)
		"inlet": middle = Vector2(-250 * _flip, -100)
	for i in towers:
		var spread := pow(_rng.randf(), 0.7)
		var angle := _rng.randf() * TAU
		var p := middle + Vector2(cos(angle) * 250.0, sin(angle) * 90.0) * spread
		var height := typical * lerpf(_scenery["peak"], 0.4, spread) * _rng.randf_range(0.65, 1.1)
		var size := Vector2(_rng.randf_range(17, 30), _rng.randf_range(16, 26))
		if _is_water(p.x, p.y, 16.0) or Vector2(p.x, p.y * 1.15).length() < 125.0:
			continue
		var color: Color = tall_colors[_rng.randi() % tall_colors.size()]
		var shine := clampf(glass + _rng.randf_range(-0.25, 0.35), 0.0, 1.0)
		boxes.append([Vector3(p.x, 0, p.y), Vector3(size.x, height, size.y), color, shine, _rng.randf_range(0.25, 0.6), 0.0])
		if _rng.randf() < 0.45 and height > typical * 0.7:
			# Many towers step back near the top.
			boxes.append([Vector3(p.x, height, p.y), Vector3(size.x * 0.62, height * 0.16, size.y * 0.62), color, shine, 0.4, 0.0])
			if _rng.randf() < 0.4:
				boxes.append([Vector3(p.x, height * 1.16, p.y), Vector3(1.0, height * 0.18, 1.0), Color("9aa0a6"), 0.0, 0.0, 1.0])
	# Low buildings along the streets nearer by.
	var pitched: bool = _scenery["low_style"] in ["clapboard", "stone", "brick"]
	for i in int(_scenery["blocks"]) * 3:
		var cell := Vector2(_rng.randi_range(-7, 7), _rng.randi_range(-6, 0))
		var p := Vector2((cell.x + 0.5) * 74.0 + _rng.randf_range(-22, 22), (cell.y + 0.0) * 62.0 - 20.0 + _rng.randf_range(-17, 17))
		if absf(p.x) < 112.0 and p.y > -96.0 or _is_water(p.x, p.y, 14.0):
			continue
		if boxes.size() > towers * 2 + int(_scenery["blocks"]):
			break
		var height := _rng.randf_range(7.0, 15.0)
		var size := Vector2(_rng.randf_range(11, 24), _rng.randf_range(10, 18))
		var color: Color = low_colors[_rng.randi() % low_colors.size()]
		boxes.append([Vector3(p.x, 0, p.y), Vector3(size.x, height, size.y), color, 0.0, _rng.randf_range(0.2, 0.55), 0.0])
		if pitched and _rng.randf() < 0.75:
			roofs.append([Vector3(p.x, height, p.y), Vector3(size.x * 1.06, _rng.randf_range(3.0, 5.5), size.y * 1.08), ROOFS[_rng.randi() % ROOFS.size()], 0.0, 0.0, 1.0])
	# The street the camera arrives on has neighbours too.
	for side: float in [-1.0, 1.0]:
		for i in 5:
			var p := Vector3(side * (118.0 + i * 24.0), 0, _front - 6.0 - (i % 2) * 7.0)
			if _is_water(p.x, p.z, 14.0):
				continue
			var height := _rng.randf_range(9.0, 19.0)
			boxes.append([p, Vector3(21, height, 18), low_colors[_rng.randi() % low_colors.size()], 0.1, 0.5, 0.0])
	var material := ShaderMaterial.new()
	material.shader = TOWN
	material.set_shader_parameter("grain", Rink.grain())
	material.set_shader_parameter("night", maxf(_night, _overcast * 0.35))
	material.set_shader_parameter("snow", _weather["snow_cover"])
	_show_many(_stretched(_unit_box(), boxes), material)
	if roofs:
		_show_many(_stretched(_unit_roof(), roofs), material)


func _stretched(mesh: Mesh, items: Array) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = items.size()
	for i in items.size():
		var item: Array = items[i]
		many.set_instance_transform(i, Transform3D(Basis.from_scale(item[1]), item[0]))
		many.set_instance_color(i, (item[2] as Color).srgb_to_linear())
		many.set_instance_custom_data(i, Color(_rng.randf(), item[3], item[4], item[5]))
	return many


static func _unit_box() -> Mesh:
	var mesh := ArenaMesh.new()
	mesh.box(Vector3(0, 0.5, 0), Vector3.ONE, Color.WHITE)
	return mesh.commit()


static func _unit_roof() -> Mesh:
	var mesh := ArenaMesh.new()
	for s: float in [-1.0, 1.0]:
		mesh.quad(Vector3(0.5 * s, 0, 0.5 * s), Vector3(-0.5 * s, 0, 0.5 * s), Vector3(-0.5 * s, 1, 0), Vector3(0.5 * s, 1, 0), Color.WHITE)
		mesh.quad(Vector3(0.5 * s, 0, -0.5 * s), Vector3(0.5 * s, 0, 0.5 * s), Vector3(0.5 * s, 1, 0), Vector3(0.5 * s, 1, 0), Color.WHITE)
	return mesh.commit()


# --- Trees, people, flags and weather ---

func _build_trees() -> void:
	var leaves: String = _weather["leaves"]
	var kinds: Array[String] = _scenery["trees"]
	var spots := {}
	var add := func(kind: String, p: Vector3, size: float) -> void:
		if not spots.has(kind):
			spots[kind] = []
		spots[kind].append([p, size])
	var count: int = _scenery["tree_count"]
	# Rows along the plaza and the street, then loose groups further out.
	for i in 24:
		var p := Vector3((i % 12 - 5.5) * 13.0, 0, _front + (37.0 if i < 12 else 70.0))
		if _is_free(p, 13.0) and absf(p.x) > 12.0:
			add.call(kinds[(i / 3) % kinds.size()], p, _rng.randf_range(0.85, 1.1))
	for i in count * 2:
		var p := Vector3(_rng.randf_range(-260, 260), 0, _rng.randf_range(-260, _front + 26.0))
		if _is_free(p, 14.0) and (absf(p.x) > 82.0 or p.z < -66.0):
			add.call(kinds[_rng.randi() % kinds.size()], p, _rng.randf_range(0.7, 1.35))
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE
	material.set_shader_parameter("grain", Rink.grain())
	material.set_shader_parameter("snow", _weather["snow_cover"])
	material.set_shader_parameter("wind", clampf(float(_weather["wind"]) / 55.0, 0.04, 1.0))
	for kind: String in spots:
		var bare: bool = leaves == "bare" and kind in ["broadleaf", "birch"]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = TreeMesh.make(kind, bare)
		var list: Array = spots[kind]
		many.instance_count = list.size()
		for i in list.size():
			var size: float = list[i][1]
			many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), list[i][0]))
			var tint := _leaf_color(kind, leaves)
			many.set_instance_custom_data(i, Color(tint.r, tint.g, tint.b, _rng.randf()))
		_show_many(many, material, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


func _leaf_color(kind: String, leaves: String) -> Color:
	var autumn := leaves == "autumn"
	var choices: Array[Color] = [Color("3f6426"), Color("4c7230"), Color("35582a")]
	if kind == "conifer":
		choices = [Color("22391f"), Color("2b4526"), Color("1d3324")]
	elif kind == "palm":
		choices = [Color("56702f"), Color("4a6a30")]
	elif kind == "scrub":
		choices = [Color("6f7a4c"), Color("5c6b3c"), Color("85865a")]
	elif kind == "birch" and autumn:
		choices = [Color("d8a72c"), Color("c98f22"), Color("e0b83a")]
	elif kind == "birch":
		choices = [Color("6f8f3c"), Color("7d9a48")]
	elif autumn:
		choices = [Color("b8481f"), Color("d07a22"), Color("9c2f1c"), Color("d6a032"), Color("7d7a35")]
	return choices[_rng.randi() % choices.size()].srgb_to_linear()

func _build_people() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	Bowl.add_ball(surface, Vector3(0, 1.14, 0), Vector3(0.20, 0.36, 0.14), Color.BLACK, 7, 4)
	Bowl.add_ball(surface, Vector3(0, 1.36, 0), Vector3(0.24, 0.11, 0.13), Color.BLACK, 7, 4)
	for side: float in [-1.0, 1.0]:
		Bowl.add_ball(surface, Vector3(side * 0.24, 1.10, 0.03), Vector3(0.065, 0.33, 0.08), Color.BLACK, 5, 3)
	Bowl.add_ball(surface, Vector3(0, 1.60, 0), Vector3(0.09, 0.125, 0.105), Color.RED, 6, 4)
	Bowl.add_ball(surface, Vector3(0, 1.67, 0.01), Vector3(0.10, 0.085, 0.115), Color.BLUE, 6, 3)
	Bowl.add_ball(surface, Vector3(-0.10, 0.45, 0), Vector3(0.09, 0.45, 0.10), Color(0, 1, 0), 5, 3)
	Bowl.add_ball(surface, Vector3(0.10, 0.45, 0), Vector3(0.09, 0.45, 0.10), Color(0, 0.5, 0), 5, 3)
	surface.index()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = surface.commit()
	# Fewer people hang about in bad weather.
	many.instance_count = 70 if _weather["sky"] in ["rain", "snow"] else 120
	var coats: Array[Color] = [_home.primary, _home.primary, _home.secondary, Color("22262c"), Color("3a4350"), Color("6b2f2a"), Color("55524a"), _away.primary]
	for i in many.instance_count:
		var x := _rng.randf_range(-1.0, 1.0)
		x = signf(x) * (1.0 + absf(x) * 26.0)
		var turn := atan2(x * 0.35, 26.0)
		var coat := coats[_rng.randi() % coats.size()].srgb_to_linear()
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * _rng.randf_range(0.9, 1.08)), Vector3(x * 1.35, 0.02, _front + _rng.randf_range(39.0, 43.0))))
		many.set_instance_custom_data(i, Color(coat.r, coat.g, coat.b, _rng.randf()))
	var material := ShaderMaterial.new()
	material.shader = PEOPLE
	_show_many(many, material, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)


func _build_flags() -> void:
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(3.4, 2.1)
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.center_offset = Vector3(1.7, 0, 0)
	cloth.subdivide_width = 14
	cloth.subdivide_depth = 5
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = cloth
	many.instance_count = 6
	var poles := ArenaMesh.new()
	for i in 6:
		var p := Vector3((21.0 + (i / 2) * 7.0) * (1.0 if i % 2 == 0 else -1.0), 0, _front + 19.0)
		poles.beam(p, p + Vector3.UP * 12.0, 0.18, Color("c9ced2"))
		many.set_instance_transform(i, Transform3D(Basis(), p + Vector3.UP * 10.7))
		many.set_instance_custom_data(i, Color(0, 0, 0, _rng.randf()))
	add_child(poles.instance(_facade))
	var material := ShaderMaterial.new()
	material.shader = FLAG
	material.set_shader_parameter("wind", clampf(float(_weather["wind"]) / 38.0, 0.05, 1.2))
	material.set_shader_parameter("color", _home.primary)
	material.set_shader_parameter("stripe", _home.secondary)
	material.set_shader_parameter("crest", _crest)
	_show_many(many, material)


func _build_falling() -> void:
	var sky: String = _weather["sky"]
	var kind := 0 if sky == "rain" else (1 if sky == "snow" else -1)
	if kind < 0 and _weather["leaves"] == "autumn" and float(_weather["wind"]) > 14.0 and _scenery["trees"].any(func(tree: String) -> bool: return tree in ["broadleaf", "birch"]):
		kind = 2
	if kind < 0:
		return
	var breeze: float = float(_weather["wind"]) / 3.6 * 0.6
	var material := ShaderMaterial.new()
	material.shader = FALLING
	material.set_shader_parameter("kind", kind)
	material.set_shader_parameter("speed", [Vector3(breeze, -13.0, breeze * 0.3), Vector3(breeze * 0.7, -1.5, breeze * 0.3), Vector3(breeze, -1.0, breeze * 0.4)][kind])
	material.set_shader_parameter("piece", [Vector2(0.016, 0.75), Vector2(0.07, 0.07), Vector2(0.16, 0.11)][kind])
	var bright := lerpf(0.75, 0.42, _night)
	material.set_shader_parameter("tint", [Color(0.75 * bright, 0.82 * bright, 0.95 * bright, 0.32), Color(1.25 * bright, 1.3 * bright, 1.4 * bright, 0.85), Color("a85a22").darkened(_night * 0.5)][kind])
	var quad := QuadMesh.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = [6500, 9000, 130][kind]
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D())
		many.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var node := _show_many(many, material)
	# The pieces are moved to the camera by the shader, so the engine must not hide them.
	node.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)


func _show(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _show_many(many: MultiMesh, material: Material, shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.cast_shadow = shadows
	add_child(node)
	return node