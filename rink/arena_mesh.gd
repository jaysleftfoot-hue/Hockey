class_name ArenaMesh
extends RefCounted
## Collects the flat pieces of a building into one mesh, so a whole arena is drawn in one go.
## Texture coordinates are in metres, for the patterns in building.gdshaderinc.

## The same numbers as in building.gdshaderinc.
enum Kind { PLAIN, BRICK, WOOD, CONCRETE, METAL, SEATS, BENCH, SUITE, RIBBON, WINDOW, GLOW, BANNER, PORTAL, DECK, PICTURE, ARCH, FABRIC, MURAL, TITLE, CLOTH }
## What arena files call the materials for walls, floors and roofs.
const MATERIALS := {
	"plain": Kind.PLAIN, "brick": Kind.BRICK, "wood": Kind.WOOD, "concrete": Kind.CONCRETE, "metal": Kind.METAL,
	"glass": Kind.WINDOW, "deck": Kind.DECK, "fabric": Kind.FABRIC,
}

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _kinds := PackedVector2Array()
var _indices := PackedInt32Array()


## Corners go around the edge. The front is the side they run clockwise on.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind := Kind.PLAIN, uv := Rect2(), extra := 0.0) -> void:
	if uv.size == Vector2.ZERO:
		uv = Rect2(uv.position, Vector2(a.distance_to(b), b.distance_to(c)))
	var first := _vertices.size()
	var normal := (d - a).cross(b - a)
	if normal.is_zero_approx():
		normal = (c - a).cross(b - a)
	normal = normal.normalized()
	var info := Vector2(kind, extra)
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_vertices.append(d)
	_uvs.append(uv.position)
	_uvs.append(Vector2(uv.end.x, uv.position.y))
	_uvs.append(uv.end)
	_uvs.append(Vector2(uv.position.x, uv.end.y))
	for i in 4:
		_normals.append(normal)
		_colors.append(color)
		_kinds.append(info)
	for i: int in [0, 1, 2, 0, 2, 3]:
		_indices.append(first + i)


## A band between two lines with the same number of points. v runs from 0 at the first line,
## in metres, or up to height when that is given.
func strip(low: PackedVector3Array, high: PackedVector3Array, color: Color, kind := Kind.PLAIN, height := 0.0, extra := 0.0) -> void:
	var u := 0.0
	for i in low.size() - 1:
		var length := low[i].distance_to(low[i + 1])
		if length < 0.01 and high[i].distance_to(high[i + 1]) < 0.01:
			continue
		length = maxf(length, 0.01)
		quad(low[i], low[i + 1], high[i + 1], high[i], color, kind, Rect2(u, 0.0, length, height if height > 0.0 else maxf(low[i].distance_to(high[i]), 0.01)), extra)
		u += length


## A square bar without end caps.
func beam(from: Vector3, to: Vector3, width: float, color: Color, kind := Kind.PLAIN, tall := 0.0, extra := 0.0) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(along) * (tall if tall > 0.0 else width) * 0.5
	side *= width * 0.5
	var corners: Array[Vector3] = [side + up, side - up, -side - up, -side + up]
	for i in 4:
		var p := corners[i]
		var q := corners[(i + 1) % 4]
		quad(from + p, to + p, to + q, from + q, color, kind, Rect2(), extra)


func box(center: Vector3, size: Vector3, color: Color, kind := Kind.PLAIN, turn := Basis(), extra := 0.0) -> void:
	var half := size * 0.5
	for axis in 3:
		for sign: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sign
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			if axis == 1:
				u.x = 1.0
				v.z = -sign
			else:
				v.y = 1.0
				u = v.cross(n)
			var middle := center + turn * (n * half)
			var across := turn * (u * half)
			var up := turn * (v * half)
			quad(middle + across - up, middle - across - up, middle - across + up, middle + across + up, color, kind, Rect2(), extra)


func is_empty() -> bool:
	return _vertices.is_empty()


func commit() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _kinds
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func instance(material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node