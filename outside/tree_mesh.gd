class_name TreeMesh
extends RefCounted
## Simple trees made of a few hundred triangles. foliage.gdshader gives them ragged leaves.
## Vertex red marks leaves and green how far a part sways.


static func make(kind: String, bare: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	match kind:
		"conifer":
			_stick(surface, Vector3.ZERO, Vector3(0, 3, 0), 0.24, 0.16)
			for i in 6:
				var share := i / 5.0
				_cone(surface, Vector3(0, 1.5 + share * 8.6, 0), lerpf(2.9, 0.75, share), lerpf(3.6, 2.6, share), 9, rng)
		"palm":
			var top := Vector3(0.7, 9.5, 0)
			_stick(surface, Vector3.ZERO, Vector3(0.2, 5, 0), 0.26, 0.2)
			_stick(surface, Vector3(0.2, 5, 0), top, 0.2, 0.17)
			for i in 15:
				var angle := i * TAU / 15.0 + rng.randf() * 0.2
				var lift := rng.randf_range(0.0, 1.5)
				var out := Vector3(cos(angle), 0, sin(angle))
				var a := top + out * 1.6 + Vector3.UP * lift
				var b := top + out * 3.4 + Vector3.UP * (lift - 1.6)
				var across := out.cross(Vector3.UP) * 0.42
				_leaf(surface, [top, a + across, b, a - across], 0.8)
		"scrub":
			for i in 5:
				var p := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.4, 1.0), rng.randf_range(-0.9, 0.9))
				_blob(surface, p, Vector3(1.0, 0.75, 1.0) * rng.randf_range(0.6, 1.1), rng)
		"birch":
			_stick(surface, Vector3.ZERO, Vector3(0.1, 7.5, 0), 0.15, 0.05)
			_branches(surface, rng, bare, Vector3(0.1, 7.5, 0), 9, 2.4, 1.7)
		_:
			_stick(surface, Vector3.ZERO, Vector3(0, 3.0, 0), 0.30, 0.22)
			_stick(surface, Vector3(0, 3.0, 0), Vector3(0.2, 6.5, 0.1), 0.22, 0.08)
			_branches(surface, rng, bare, Vector3(0.2, 6.5, 0.1), 11, 3.2, 2.6)
	surface.index()
	return surface.commit()


static func _branches(surface: SurfaceTool, rng: RandomNumberGenerator, bare: bool, top: Vector3, count: int, low: float, reach: float) -> void:
	for i in count:
		var share := i / float(count)
		var angle := i * 2.4 + rng.randf() * 0.5
		var from := Vector3(0, lerpf(low, top.y * 0.92, share), 0)
		var to := from + Vector3(cos(angle), 0, sin(angle)) * reach * lerpf(1.0, 0.5, share) + Vector3.UP * rng.randf_range(1.0, 2.2)
		_stick(surface, from, to, 0.09, 0.03)
		if bare:
			for k in 4:
				var start := from.lerp(to, 0.35 + k * 0.18)
				var turn := angle + (0.9 if k % 2 == 0 else -0.9)
				var tip := start + Vector3(cos(turn), 0.0, sin(turn)) * reach * 0.42 + Vector3.UP * rng.randf_range(0.6, 1.3)
				_stick(surface, start, tip, 0.045, 0.012)
				_stick(surface, start.lerp(tip, 0.5), tip + Vector3(rng.randf_range(-0.5, 0.5), 0.7, rng.randf_range(-0.5, 0.5)), 0.025, 0.008)
		else:
			_blob(surface, to + Vector3.UP * 0.2, Vector3(1.25, 1.0, 1.25) * reach * rng.randf_range(0.42, 0.62), rng)
	if not bare:
		_blob(surface, top, Vector3(1.3, 1.2, 1.3) * reach * 0.55, rng)


static func _stick(surface: SurfaceTool, from: Vector3, to: Vector3, low: float, high: float) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	for i in 4:
		var a := side.rotated(along, i * PI / 2.0)
		var b := side.rotated(along, (i + 1) * PI / 2.0)
		for item: Array in [[from, a, low], [to, a, high], [to, b, high], [from, a, low], [to, b, high], [from, b, low]]:
			surface.set_color(Color(0, clampf((item[0] as Vector3).y / 12.0, 0.0, 1.0) * 0.5, 0))
			surface.set_normal(item[1])
			surface.add_vertex(item[0] + item[1] * item[2])


static func _cone(surface: SurfaceTool, foot: Vector3, wide: float, tall: float, sides: int, rng: RandomNumberGenerator) -> void:
	var rim: Array[Vector3] = []
	for i in sides:
		var angle := i * TAU / sides
		rim.append(foot + Vector3(cos(angle), 0, sin(angle)) * wide * rng.randf_range(0.8, 1.12) + Vector3.UP * rng.randf_range(-0.35, 0.25))
	for i in sides:
		var a := rim[i]
		var b := rim[(i + 1) % sides]
		var middle := foot + Vector3.UP * tall
		for p: Vector3 in [a, b, middle]:
			surface.set_color(Color(1, clampf(p.y / 12.0, 0.0, 1.0), 0))
			surface.set_normal(((p - foot) * Vector3(1, 0, 1)).normalized() * 0.8 + Vector3.UP * 0.6 if p != middle else Vector3.UP)
			surface.add_vertex(p)


static func _blob(surface: SurfaceTool, center: Vector3, size: Vector3, rng: RandomNumberGenerator) -> void:
	var rings := 4
	var sides := 7
	var turn := rng.randf() * TAU
	var points: Array[Vector3] = []
	for ring in rings + 1:
		for i in sides:
			var up := ring / float(rings) * PI - PI / 2.0
			var around := i * TAU / sides + turn
			points.append(Vector3(cos(up) * cos(around), sin(up), cos(up) * sin(around)))
	for ring in rings:
		for i in sides:
			var a := ring * sides + i
			var b := ring * sides + (i + 1) % sides
			for k: int in [a, a + sides, b + sides, a, b + sides, b]:
				surface.set_color(Color(1, clampf(center.y / 10.0, 0.0, 1.0), 0))
				surface.set_normal(points[k])
				surface.add_vertex(center + points[k] * size)


static func _leaf(surface: SurfaceTool, corners: Array[Vector3], sway: float) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		# Blue marks a leaf that is drawn whole.
		surface.set_color(Color(1, sway, 1))
		surface.set_normal(Vector3.UP)
		surface.add_vertex(corners[k])