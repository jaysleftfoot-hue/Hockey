@tool
class_name Rink
extends StaticBody3D
## 3D hockey rink (NHL proportions). 1 unit = 1 metre, the ice surface is at y = 0,
## and the long side runs along x. The ice markings are drawn by ice.gdshader.

const HALF_LENGTH := 30.48
const HALF_WIDTH := 12.954
const CORNER_RADIUS := 8.534
const CORNER_STEPS := 24

const KICK_PLATE_HEIGHT := 0.2
const BOARD_HEIGHT := 1.07
const GLASS_HEIGHT := 2.6
const BOARD_THICKNESS := 0.15
## Colliders are thicker than the visible boards so a fast puck can't slip through.
const COLLIDER_THICKNESS := 0.6

const GOAL_LINE_X := 27.127
const GOAL_HALF_WIDTH := 0.914
const GOAL_HEIGHT := 1.219
const GOAL_DEPTH := 1.04
const POST_RADIUS := 0.04

const ICE_SHADER := preload("res://rink/ice.gdshader")
const NET_SHADER := preload("res://rink/net.gdshader")


static var _grain: Texture2D
var _ice := ShaderMaterial.new()
var _cap := _new_material(Color("1d4f9c"), 0.4)
var _kick := _new_material(Color("f5c518"), 0.4)
var _white := _new_material(Color("f4f6f8"), 0.4)
var _glass := _new_material(Color(0.75, 0.9, 1.0, 0.045), 0.05)
## The hinges of the gates, in the order of Benches.gates().
var _gates: Array[Node3D] = []
## The mesh of the left and the right goal.
var _nets: Array[ShaderMaterial] = []


func _ready() -> void:
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.05
	physics_material_override.bounce = 0.5

	_build_ice()
	_build_boards()
	_build_goal(-1.0)
	_build_goal(1.0)


## Paints the home team's badge at centre ice.
func set_badge(badge: Texture2D, color: Color) -> void:
	_ice.set_shader_parameter("badge", badge)
	_ice.set_shader_parameter("badge_color", color)


## A full-colour picture for centre ice instead of the badge, or null.
func set_picture(picture: Texture2D) -> void:
	_ice.set_shader_parameter("picture", picture)
	_ice.set_shader_parameter("has_picture", picture != null)


## The playoff art between the blue lines and at centre ice, or null.
func set_event(art: Texture2D, middle: Texture2D) -> void:
	_ice.set_shader_parameter("event_middle", middle)
	_ice.set_shader_parameter("event_art", art)
	_ice.set_shader_parameter("has_event", art != null)


## Colours of the rail on top of the boards and the strip along the ice.
func set_trim(cap: Color, kick: Color) -> void:
	_cap.albedo_color = cap
	_kick.albedo_color = kick


## Tileable noise for scratches and creases, shared with the player materials.
static func grain() -> Texture2D:
	if _grain == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		var image := noise.get_seamless_image(512, 512)
		image.generate_mipmaps()
		_grain = ImageTexture.create_from_image(image)
	return _grain


func _build_ice() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(HALF_LENGTH, HALF_WIDTH) * 2.0
	_ice.shader = ICE_SHADER
	_ice.set_shader_parameter("grain", grain())
	_add_mesh(plane, _ice)
	var size := Vector3(HALF_LENGTH * 2.0 + 2.0, 1.0, HALF_WIDTH * 2.0 + 2.0)
	_add_box_collider(Transform3D(Basis(), Vector3(0, -0.5, 0)), size)


func _build_boards() -> void:
	var white := _new_surface()
	var kick := _new_surface()
	var cap := _new_surface()
	var glass := _new_surface()
	var inner := _outline(0.0)
	var outer := _outline(BOARD_THICKNESS)
	var middle := _outline(BOARD_THICKNESS / 2.0)

	for i in inner.size():
		var j := (i + 1) % inner.size()
		var along := (inner[j] - inner[i]).normalized()
		var outward := Vector3(along.z, 0, -along.x)
		if absf(inner[i].z) > HALF_WIDTH - 0.01 and absf(inner[j].z) > HALF_WIDTH - 0.01:
			_build_long_side(inner[i], outward, white, kick, cap, glass)
			_add_wall_collider(inner[i], inner[j], along, outward)
			continue

		_add_wall(kick, inner[i], inner[j], 0.0, KICK_PLATE_HEIGHT, -outward)
		_add_wall(white, inner[i], inner[j], KICK_PLATE_HEIGHT, BOARD_HEIGHT, -outward)
		_add_wall(white, outer[i], outer[j], 0.0, BOARD_HEIGHT, outward)
		var up := Vector3.UP * BOARD_HEIGHT
		_add_quad(cap, inner[i] + up, inner[j] + up, outer[j] + up, outer[i] + up, Vector3.UP)
		_add_wall(glass, middle[i], middle[j], BOARD_HEIGHT, GLASS_HEIGHT, -outward)

		_add_wall_collider(inner[i], inner[j], along, outward)

	_add_mesh(white.commit(), _white)
	_add_mesh(kick.commit(), _kick)
	_add_mesh(cap.commit(), _cap)

	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glass_mesh := _add_mesh(glass.commit(), _glass)
	glass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for gate in Benches.gates():
		_build_gate(gate)


func _add_wall_collider(a: Vector3, b: Vector3, along: Vector3, outward: Vector3) -> void:
	var center := (a + b) / 2.0 + outward * COLLIDER_THICKNESS / 2.0
	center.y = GLASS_HEIGHT / 2.0
	var facing := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	_add_box_collider(Transform3D(facing, center), Vector3(a.distance_to(b), GLASS_HEIGHT, COLLIDER_THICKNESS))


## The side with the benches or the penalty boxes, which has gates and openings in the glass.
func _build_long_side(corner: Vector3, outward: Vector3, white: SurfaceTool, kick: SurfaceTool, cap: SurfaceTool, glass: SurfaceTool) -> void:
	for piece in Benches.pieces(outward.z < 0.0, absf(corner.x)):
		var a := Vector3(piece["from"], 0, corner.z)
		var b := Vector3(piece["to"], 0, corner.z)
		var back := outward * BOARD_THICKNESS
		if piece["gate"]:
			continue
		var up := Vector3.UP * BOARD_HEIGHT
		_add_wall(kick, a, b, 0.0, KICK_PLATE_HEIGHT, -outward)
		_add_wall(white, a, b, KICK_PLATE_HEIGHT, BOARD_HEIGHT, -outward)
		_add_wall(white, a + back, b + back, 0.0, BOARD_HEIGHT, outward)
		_add_wall(white, a, a + back, 0.0, BOARD_HEIGHT, Vector3.LEFT)
		_add_wall(white, b, b + back, 0.0, BOARD_HEIGHT, Vector3.RIGHT)
		_add_quad(cap, a + up, b + up, b + back + up, a + back + up, Vector3.UP)
		if piece["glass"]:
			_add_wall(glass, a + back / 2.0, b + back / 2.0, BOARD_HEIGHT, GLASS_HEIGHT, -outward)


## A door in the boards. It hangs on the side away from centre ice and swings away from the ice.
func _build_gate(at: Vector2) -> void:
	var hinge := Node3D.new()
	var inwards := -signf(at.x)
	var width := Benches.GATE_WIDTH - 0.03
	hinge.position = Vector3(at.x - inwards * Benches.GATE_WIDTH / 2.0, 0, at.y)
	add_child(hinge)
	var middle := Vector3(inwards * Benches.GATE_WIDTH / 2.0, 0, signf(at.y) * BOARD_THICKNESS / 2.0)
	var parts: Array = [
		[Vector3(width, KICK_PLATE_HEIGHT - 0.012, BOARD_THICKNESS), KICK_PLATE_HEIGHT / 2.0 - 0.003, _kick],
		[Vector3(width, BOARD_HEIGHT - KICK_PLATE_HEIGHT - 0.02, BOARD_THICKNESS), (BOARD_HEIGHT + KICK_PLATE_HEIGHT) / 2.0 - 0.01, _white],
		[Vector3(width, 0.02, BOARD_THICKNESS), BOARD_HEIGHT - 0.01, _cap],
	]
	if at.y > 0.0:
		parts.append([Vector3(width, GLASS_HEIGHT - BOARD_HEIGHT, 0.012), (GLASS_HEIGHT + BOARD_HEIGHT) / 2.0, _glass])
	for part: Array in parts:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := _add_mesh(box, part[2])
		mesh.reparent(hinge, false)
		mesh.position = middle + Vector3.UP * float(part[1])
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The threshold it closes on.
	var step := BoxMesh.new()
	step.size = Vector3(Benches.GATE_WIDTH, 0.02, BOARD_THICKNESS + 0.04)
	var threshold := _add_mesh(step, _new_material(Color(0.62, 0.64, 0.67), 0.4))
	threshold.position = Vector3(at.x, -0.007, at.y + signf(at.y) * (BOARD_THICKNESS / 2.0 + 0.02))
	# The latch, on the players' side.
	var latch := BoxMesh.new()
	latch.size = Vector3(0.16, 0.05, 0.05)
	var handle := _add_mesh(latch, _new_material(Color(0.55, 0.57, 0.6), 0.35))
	handle.reparent(hinge, false)
	handle.position = Vector3(inwards * (width - 0.1), 0.9, signf(at.y) * (BOARD_THICKNESS + 0.025))
	_gates.append(hinge)


## Opens the gates that anyone in `coming` is close to and closes the others.
func swing_gates(coming: Array[Vector2], time: float) -> void:
	var places := Benches.gates()
	for i in _gates.size():
		var wanted := 0.0
		for spot in coming:
			if spot.distance_to(places[i]) < 2.2:
				wanted = 1.75 * signf(places[i].x) * signf(places[i].y)
		_gates[i].rotation.y = move_toward(_gates[i].rotation.y, wanted, time * 4.5)


## side is -1 for the left goal and 1 for the right goal.
func _build_goal(side: float) -> void:
	var front := side * GOAL_LINE_X
	var back := side * (GOAL_LINE_X + GOAL_DEPTH)
	var w := GOAL_HALF_WIDTH
	var top := Vector3.UP * GOAL_HEIGHT
	var front_a := Vector3(front, 0, -w)
	var front_b := Vector3(front, 0, w)
	var back_a := Vector3(back, 0, -w)
	var back_b := Vector3(back, 0, w)

	var frame := _new_material(Color("c8102e"), 0.35)
	for bar: Array in [
		[front_a, front_a + top], [front_b, front_b + top], [front_a + top, front_b + top],
		[back_a, back_a + top], [back_b, back_b + top], [back_a + top, back_b + top],
		[front_a + top, back_a + top], [front_b + top, back_b + top],
		[front_a, back_a], [front_b, back_b], [back_a, back_b],
	]:
		_add_bar(bar[0], bar[1], frame)

	var net := _new_surface()
	_add_mesh_panel(net, back_a, back_b, top, Vector3(side, 0, 0))
	_add_mesh_panel(net, front_a, back_a, top, Vector3(0, 0, -1))
	_add_mesh_panel(net, front_b, back_b, top, Vector3(0, 0, 1))
	_add_mesh_panel(net, front_a + top, front_b + top, back_a - front_a, Vector3.UP)
	var net_material := ShaderMaterial.new()
	net_material.shader = NET_SHADER
	_nets.append(net_material)
	var net_mesh := _add_mesh(net.commit(), net_material)
	net_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Back, sides and top are solid; the front is open.
	var t := POST_RADIUS * 2.0
	var mid_x := (front + back) / 2.0
	var mid_y := GOAL_HEIGHT / 2.0
	_add_box_collider(Transform3D(Basis(), Vector3(back, mid_y, 0)), Vector3(t, GOAL_HEIGHT, w * 2.0 + t))
	_add_box_collider(Transform3D(Basis(), Vector3(mid_x, mid_y, -w)), Vector3(GOAL_DEPTH + t, GOAL_HEIGHT, t))
	_add_box_collider(Transform3D(Basis(), Vector3(mid_x, mid_y, w)), Vector3(GOAL_DEPTH + t, GOAL_HEIGHT, t))
	_add_box_collider(Transform3D(Basis(), Vector3(mid_x, GOAL_HEIGHT, 0)), Vector3(GOAL_DEPTH + t, t, w * 2.0 + t))


## One side of the goal, in small pieces so that it can bulge. UV2 runs from 0 to 1 across it, because the edges are tied to
## the frame.
func _add_mesh_panel(surface: SurfaceTool, from: Vector3, to: Vector3, up: Vector3, normal: Vector3) -> void:
	const PIECES := 10
	var size := Vector2(from.distance_to(to), up.length())
	for i in PIECES:
		for j in PIECES:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var at := (Vector2(i, j) + corner) / PIECES
				surface.set_normal(normal)
				surface.set_uv(at * size)
				surface.set_uv2(at)
				surface.add_vertex(from.lerp(to, at.x) + up * at.y)


## Pushes the mesh of the left (0) or right (1) goal out by `depth` metres around a place.
func bulge_net(goal: int, at: Vector3, depth: float) -> void:
	_nets[goal].set_shader_parameter("hit", at)
	_nets[goal].set_shader_parameter("depth", depth)


## Whether something on the ice or above it can be seen from the stands: not once it is over the boards.
static func is_inside(at: Vector3) -> bool:
	return absf(at.x) < HALF_LENGTH + 0.05 and absf(at.z) < HALF_WIDTH + 0.05


## Points around the rink at ice level, pushed outwards by offset.
func _outline(offset: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var inset := Vector2(HALF_LENGTH - CORNER_RADIUS, HALF_WIDTH - CORNER_RADIUS)
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for corner in 4:
		for i in CORNER_STEPS + 1:
			var angle := (corner + i / float(CORNER_STEPS)) * PI / 2.0
			var p := inset * corners[corner] + Vector2.from_angle(angle) * (CORNER_RADIUS + offset)
			points.append(Vector3(p.x, 0, p.y))
	return points


func _new_surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _new_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_wall(surface: SurfaceTool, a: Vector3, b: Vector3, bottom: float, top: float, normal: Vector3) -> void:
	var low := Vector3.UP * bottom
	var high := Vector3.UP * top
	_add_quad(surface, a + low, b + low, b + high, a + high, normal)


## Adds a quad facing along normal. UVs are in metres.
func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var points: Array[Vector3] = [a, b, c, d]
	var u := a.distance_to(b)
	var v := b.distance_to(c)
	var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(u, 0), Vector2(u, v), Vector2(0, v)]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	# Godot treats clockwise triangles as front-facing.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		order.reverse()
	for i in order:
		surface.set_normal(normal)
		surface.set_uv(uvs[i])
		surface.add_vertex(points[i])


func _add_bar(from: Vector3, to: Vector3, material: Material) -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = POST_RADIUS
	capsule.height = from.distance_to(to) + POST_RADIUS * 2.0
	var bar := _add_mesh(capsule, material)
	bar.transform = Transform3D(Basis(Quaternion(Vector3.UP, from.direction_to(to))), (from + to) / 2.0)


func _add_mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	add_child(instance)
	return instance


func _add_box_collider(where: Transform3D, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var collider := CollisionShape3D.new()
	collider.shape = box
	collider.transform = where
	add_child(collider)
