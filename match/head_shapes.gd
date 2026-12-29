class_name HeadShapes
extends RefCounted
## Makes a player's own head out of the one in heads.glb. That model is the middle of all faces and knows how far each of its
## points moves for every face, feature and expression (see SHAPES in tools/players/heads.py). A head is the middle one
## with all of those added in the player's own amounts. This is done once per player, so it costs nothing while drawing.
##
## Short hair is layers over the skin, so it is made here as well, from the finished head. Beards are cards of hair that everyone
## shares, see match/beard.gdshader: here they only get a picture that says where the points of the skin went.

## The shape hair and the tops of the ears are kept inside when a helmet is on: its middle, and half its width, height and depth.
const HELMET_MIDDLE := Vector3(0.0, 1.8562, -0.010)
const HELMET_SIZE := Vector3(0.0894, 0.0967, 0.1144)
## What the head is made wider, longer and taller from.
const EYES := Vector3(0.0, 1.8256, 0.0)
## The middle of the helmet's chin strap on the left side, from the helmet to the chin, see helmet() in tools/players/body.py.
const STRAP: Array[Vector3] = [Vector3(0.0920, 1.8167, 0.0066), Vector3(0.0796, 1.7793, 0.0233), Vector3(0.0614, 1.7314, 0.0524), Vector3(0.0333, 1.7008, 0.0857)]
## Somewhere in the jaw. The strap is pulled towards it.
const JAW := Vector3(0.0, 1.760, 0.020)

static var _parts: Array[Dictionary] = []
static var _patches := {}
static var _ears := PackedInt32Array()
static var _cheeks := PackedInt32Array()


## Reads the model. Every part, such as skin or eyes, becomes { name, arrays, lods, shapes: { name: [points, how far, how the
## light changes] } }, with only the points that move.
static func read(model: Mesh) -> void:
	for surface in model.get_surface_count():
		var arrays := model.surface_get_arrays(surface)
		var part := {"name": model.surface_get_material(surface).resource_name, "material": model.surface_get_material(surface), "arrays": arrays, "lods": {}, "shapes": {}}
		var stored: Dictionary = RenderingServer.mesh_get_surface(model.get_rid(), surface)
		for lod: Dictionary in stored.get("lods", []):
			part["lods"][lod["edge_length"]] = _indices(lod["index_data"], stored["vertex_count"])
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var moved := model.surface_get_blend_shape_arrays(surface)
		for i in moved.size():
			var there: PackedVector3Array = moved[i][Mesh.ARRAY_VERTEX]
			var facing: PackedVector3Array = moved[i][Mesh.ARRAY_NORMAL]
			var which := PackedInt32Array()
			var far := PackedVector3Array()
			var turn := PackedVector3Array()
			for point in points.size():
				var change := there[point] - points[point]
				var tilt := facing[point] - normals[point]
				if change.length_squared() > 1e-10 or tilt.length_squared() > 1e-4:
					which.append(point)
					far.append(change)
					turn.append(tilt)
			if not which.is_empty():
				part["shapes"][str((model as ArrayMesh).get_blend_shape_name(i))] = [which, far, turn]
		_parts.append(part)
	_measure_skin()
	var skin: PackedVector3Array = _parts[0]["arrays"][Mesh.ARRAY_VERTEX]
	for point in skin.size():
		if absf(skin[point].x) > 0.070 and skin[point].y > 1.785:
			_ears.append(point)
		var side := Vector3(absf(skin[point].x), skin[point].y, skin[point].z)
		if side.x > 0.015 and side.distance_to(_on_strap(side)[0]) < 0.045:
			_cheeks.append(point)


## Gives the skin a flat map in metres, across and up, for hairs that are drawn on it: round the head, and in under the chin.
## Nothing grows inside the mouth.
static func _measure_skin() -> void:
	var points: PackedVector3Array = _parts[0]["arrays"][Mesh.ARRAY_VERTEX]
	var spots := PackedFloat32Array()
	for point in points:
		spots.append(atan2(point.x, point.z + 0.015) * 0.078)
		spots.append(point.y - 0.75 * (0.100 - point.z) * smoothstep(1.725, 1.690, point.y))
	_parts[0]["arrays"][Mesh.ARRAY_CUSTOM0] = spots
	var colors: PackedColorArray = _parts[0]["arrays"][Mesh.ARRAY_COLOR]
	var lips := {}
	var places: PackedVector2Array = _parts[0]["arrays"][Mesh.ARRAY_TEX_UV2]
	for i in points.size():
		if absf(places[i].x) < 0.030 and absf(1.0 - places[i].y - 1.694) < 0.010:
			var strip := roundi(absf(places[i].x) / 0.004)
			lips[strip] = maxf(lips.get(strip, 0.0), points[i].z)
	for i in points.size():
		var ahead: float = lips.get(roundi(absf(places[i].x) / 0.004), 0.0)
		if absf(places[i].x) < 0.030 and absf(1.0 - places[i].y - 1.694) < 0.022 and points[i].z < ahead - 0.013:
			colors[i].g = 0.0
	_parts[0]["arrays"][Mesh.ARRAY_COLOR] = colors


static func is_read() -> bool:
	return not _parts.is_empty()


static func _indices(bytes: PackedByteArray, points: int) -> PackedInt32Array:
	if points > 65536:
		return bytes.to_int32_array()
	var result := PackedInt32Array()
	result.resize(bytes.size() / 2)
	for i in result.size():
		result[i] = bytes.decode_u16(i * 2)
	return result


## Everything the model can do, by name.
static func names() -> Array:
	return _parts[0]["shapes"].keys()


## A head with shapes added: { name: amount }. With a helmet the tops of the ears are pressed flat.
## A chin strap presses on wide cheeks if the size is given that sized() will make of the head.
static func made(amounts: Dictionary, with_helmet: bool, size := Vector3.ZERO) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for part in _parts:
		if part["name"] == "teeth" and amounts.get("grin", 0.0) + amounts.get("parted", 0.0) < 0.05:
			continue
		var arrays: Array = part["arrays"].duplicate()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
		var shapes: Dictionary = part["shapes"]
		for name: String in amounts:
			var amount: float = amounts[name]
			if absf(amount) < 0.01 or not shapes.has(name):
				continue
			var which: PackedInt32Array = shapes[name][0]
			var far: PackedVector3Array = shapes[name][1]
			var turn: PackedVector3Array = shapes[name][2]
			for i in which.size():
				var point := which[i]
				points[point] += far[i] * amount
				normals[point] += turn[i] * amount
		if part["name"] == "skin":
			for i in normals.size():
				normals[i] = normals[i].normalized()
			if with_helmet:
				for point in _ears:
					points[point] = tucked(points[point])
				for point in _cheeks if size.x > 0.0 else PackedInt32Array():
					points[point] = EYES + (strapped(EYES + (points[point] - EYES) * size) - EYES) / size
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		var extra := Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT if part["name"] == "skin" else 0
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], part["lods"], extra)
		mesh.surface_set_material(mesh.get_surface_count() - 1, part["material"])
	return mesh


static func tucked(point: Vector3) -> Vector3:
	var from := point - HELMET_MIDDLE
	var share := smoothstep(1.793, 1.821, point.y)
	return HELMET_MIDDLE + from * (1.0 - share * (1.0 - minf(1.0 / (from / HELMET_SIZE).length(), 1.0)))


## The point of the chin strap closest to this one on the left side, and which way is out from the face there.
static func _on_strap(point: Vector3) -> Array[Vector3]:
	var best := STRAP[0]
	var along := Vector3.UP
	for i in STRAP.size() - 1:
		var here := Geometry3D.get_closest_point_to_segment(point, STRAP[i], STRAP[i + 1])
		if i == 0 or here.distance_squared_to(point) < best.distance_squared_to(point):
			best = here
			along = (STRAP[i + 1] - STRAP[i]).normalized()
	return [best, (best - JAW).slide(along).normalized()]


## The chin strap presses a cheek in where it would otherwise disappear in it.
static func strapped(point: Vector3) -> Vector3:
	var side := Vector3(absf(point.x), point.y, point.z)
	var strap := _on_strap(side)
	var from := side - strap[0]
	var over := from.dot(strap[1]) + 0.0015
	if over <= 0.0:
		return point
	var share := 1.0 - smoothstep(0.004, 0.026, from.slide(strap[1]).length())
	# The chin itself stands out in front of the strap.
	side -= strap[1] * over * share * smoothstep(0.015, 0.035, side.x) * (1.0 - smoothstep(1.800, 1.815, side.y))
	return Vector3(side.x * signf(point.x), side.y, side.z)


## Makes the whole head, with its hair and beard, wider, taller and longer. Returns what holds it to the skeleton.
static func sized(skin: Skin, size: Vector3) -> Skin:
	var result: Skin = skin.duplicate()
	var stretch := Transform3D(Basis.from_scale(size), EYES - EYES * size)
	for bind in skin.get_bind_count():
		if skin.get_bind_name(bind) == &"head" or skin.get_bind_name(bind) == &"" and bind == 0:
			result.set_bind_pose(bind, skin.get_bind_pose(bind) * stretch)
	return result


# --- Beards ---

## Points in one row of the picture that beard.gdshader reads.
const HELD_ROW := 128
## The skin points that beards hold on to, by the numbers the cards know them by.
static var _held := PackedInt32Array()
static var _beards := {}


## Finds the points that beards hold on to: the model file stores its points in another order than it was built in.
static func read_beards(numbered: Mesh) -> void:
	var skin: PackedVector3Array = _parts[0]["arrays"][Mesh.ARRAY_VERTEX]
	var near := {}
	for point in skin.size():
		if skin[point].y < 1.85:
			var cell := Vector3i((skin[point] * 1000.0).round())
			if not near.has(cell):
				near[cell] = PackedInt32Array()
			near[cell].append(point)
	var arrays := numbered.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var numbers: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		var number := roundi(numbers[i].x)
		if number >= _held.size():
			_held.resize(number + 1)
		var middle := Vector3i((points[i] * 1000.0).round())
		var best := 1.0
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for point: int in near.get(middle + Vector3i(x, y, z), PackedInt32Array()):
						var away := skin[point].distance_squared_to(points[i])
						if away < best:
							best = away
							_held[number] = point


## The cards for a kind of beard, without the ones that never show: only those on the middle of the face if narrow, only those
## under the nose if on_lip, and only this share of all cards. The same for everyone.
static func beard(model: Mesh, key: String, narrow: bool, on_lip: bool, share: float) -> ArrayMesh:
	if _beards.has(key):
		return _beards[key]
	var arrays := model.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var roots: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var all := PackedInt32Array()
	var few := PackedInt32Array()
	for i in range(0, corners.size(), 3):
		var corner := corners[i]
		var luck := colors[corner].g
		if luck > share or (narrow and absf(roots[corner].x) > 0.042) or (on_lip and 1.0 - roots[corner].y < 1.688):
			continue
		all.append(corner)
		all.append(corners[i + 1])
		all.append(corners[i + 2])
		if luck < share * 0.4:
			few.append(corner)
			few.append(corners[i + 1])
			few.append(corners[i + 2])
	# Two straight directions, from which the shader sees how the head is turned.
	var up := PackedVector3Array()
	up.resize(points.size())
	up.fill(Vector3.UP)
	var ahead := PackedFloat32Array([0.0, 0.0, 1.0, 1.0])
	while ahead.size() < points.size() * 4:
		ahead.append_array(ahead)
	ahead.resize(points.size() * 4)
	arrays[Mesh.ARRAY_NORMAL] = up
	arrays[Mesh.ARRAY_TANGENT] = ahead
	arrays[Mesh.ARRAY_INDEX] = all
	var mesh := ArrayMesh.new()
	# Where a pixel is bigger than these metres, fewer cards are enough, because the skin has the beard's colour by then.
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.0025: few}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_beards[key] = mesh
	return mesh


## Where the skin under a beard is on a finished head, as a picture: how far each point moved from the middle face, and below
## that the way it faces.
static func held_points(head: ArrayMesh) -> ImageTexture:
	var skin := head.surface_get_arrays(0)
	var points: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = skin[Mesh.ARRAY_NORMAL]
	var middle: PackedVector3Array = _parts[0]["arrays"][Mesh.ARRAY_VERTEX]
	var rows := ceili(_held.size() / float(HELD_ROW))
	var values := PackedFloat32Array()
	values.resize(HELD_ROW * rows * 2 * 3)
	var at := 0
	var below := HELD_ROW * rows * 3
	for point in _held:
		var moved := points[point] - middle[point]
		var normal := normals[point]
		values[at] = moved.x
		values[at + 1] = moved.y
		values[at + 2] = moved.z
		values[below + at] = normal.x
		values[below + at + 1] = normal.y
		values[below + at + 2] = normal.z
		at += 3
	return ImageTexture.create_from_image(Image.create_from_data(HELD_ROW, rows * 2, false, Image.FORMAT_RGBF, values.to_byte_array()))


# --- Layers of short hair ---

## Copies of a patch of the finished head for fuzz.gdshader, which moves each one further out. The patches are "scalp", and "under" for what shows of the scalp below a helmet.
static func layers(head: ArrayMesh, patch: String, count: int) -> ArrayMesh:
	var key := "%s/%d" % [patch, count]
	if not _patches.has(key):
		_patches[key] = _patch(patch, count)
	var kept: PackedInt32Array = _patches[key]["kept"]
	var skin := head.surface_get_arrays(0)
	var points: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = skin[Mesh.ARRAY_NORMAL]
	var one := PackedVector3Array()
	var facing := PackedVector3Array()
	for point in kept:
		one.append(points[point])
		facing.append(normals[point])
	var arrays: Array = _patches[key]["arrays"].duplicate()
	arrays[Mesh.ARRAY_VERTEX] = _repeated(one, count)
	arrays[Mesh.ARRAY_NORMAL] = _repeated(facing, count)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The parts of a patch that are the same for everyone. UV is the place on the middle head across and in depth, and UV2 the
## height and how far out the layer is.
static func _patch(patch: String, count: int) -> Dictionary:
	var skin: Array = _parts[0]["arrays"]
	var points: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var places: PackedVector2Array = skin[Mesh.ARRAY_TEX_UV2]
	var colors: PackedColorArray = skin[Mesh.ARRAY_COLOR]
	var corners: PackedInt32Array = skin[Mesh.ARRAY_INDEX]
	var wanted := func(point: int) -> bool:
		var across := absf(places[point].x)
		var height := 1.0 - places[point].y
		match patch:
			"under":
				return colors[point].b > 0.42 and height < 1.80 and not (across > 0.0765 and height < 1.79 and height > 1.715 and points[point].z > -0.030 and points[point].z < 0.018)
		return colors[point].b > 0.42 and not (across > 0.0765 and height < 1.79 and height > 1.715 and points[point].z > -0.030 and points[point].z < 0.018)
	var number := {}
	var kept := PackedInt32Array()
	var indices := PackedInt32Array()
	for i in range(0, corners.size(), 3):
		if wanted.call(corners[i]) or wanted.call(corners[i + 1]) or wanted.call(corners[i + 2]):
			for corner in corners.slice(i, i + 3):
				if not number.has(corner):
					number[corner] = kept.size()
					kept.append(corner)
				indices.append(number[corner])
	var spots := PackedVector2Array()
	var heights := PackedVector2Array()
	var shades := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var all := PackedInt32Array()
	var per_point: int = skin[Mesh.ARRAY_BONES].size() / points.size()
	for layer in count:
		for point in kept:
			spots.append(Vector2(places[point].x, 0.010 + (-points[point].z - 0.010) / 1.04))
			heights.append(Vector2(1.0 - places[point].y, (layer + 1.0) / count))
			shades.append(colors[point])
			for i in per_point:
				bones.append(skin[Mesh.ARRAY_BONES][point * per_point + i])
				weights.append(skin[Mesh.ARRAY_WEIGHTS][point * per_point + i])
		for corner in indices:
			all.append(corner + layer * kept.size())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_TEX_UV] = spots
	arrays[Mesh.ARRAY_TEX_UV2] = heights
	arrays[Mesh.ARRAY_COLOR] = shades
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = all
	return {"kept": kept, "arrays": arrays}


static func _repeated(values: PackedVector3Array, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in count:
		result.append_array(values)
	return result