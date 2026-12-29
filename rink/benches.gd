class_name Benches
extends RefCounted
## The team benches, the penalty boxes and the officials' booth between them: where everything is, and how it's built.
## The benches are on the far side (-z), where the broadcast camera sees them, and the boxes are opposite, as in the
## rulebook. Everything is measured from centre ice: the home team has the left half (-x) and the visitors the right.

const HALF_WIDTH := 12.954
const BOARD_HEIGHT := 1.07
const GLASS_HEIGHT := 2.6
const BOARD_THICKNESS := 0.15

## Where a bench, a box and the officials' booth start and end along the boards.
const BENCH := Vector2(0.7, 10.6)
const BOX := Vector2(1.4, 5.0)
## The middles of the gates in the boards.
const BENCH_GATES: Array[float] = [1.3, 10.0]
const BOX_GATE := 4.4
const GATE_WIDTH := 0.8
## How far behind the ice things are: the way past the seats, the seats, and the back wall.
const AISLE := 0.62
const SEAT := 1.35
const DEPTH := 2.45
## Height of the floor above the ice.
const FLOOR := 0.2
const SEAT_HEIGHT := 0.42
const SEATS := 17
const SEAT_SPACING := 0.575
const FIRST_SEAT := 1.05
const BOX_SEATS := 5
const BOX_SEAT_SPACING := 0.54
const FIRST_BOX_SEAT := 1.85
## Rows of the stands that would start closer to the ice than this make way for the benches, along this much of the boards.
const ROOM := 2.5
const ROOM_LENGTH := 11.5


## Sides are 0 for home and 1 for away, as in MatchDirector.
static func half(side: int) -> float:
	return -1.0 if side == 0 else 1.0


static func bench_seat(side: int, seat: int) -> Vector3:
	return Vector3(half(side) * (FIRST_SEAT + seat * SEAT_SPACING), FLOOR, -HALF_WIDTH - SEAT)


static func box_seat(side: int, seat: int) -> Vector3:
	return Vector3(half(side) * (FIRST_BOX_SEAT + mini(seat, BOX_SEATS - 1) * BOX_SEAT_SPACING), FLOOR, HALF_WIDTH + SEAT)


## The gate of a team's bench closest to x, as a point on the ice.
static func bench_gate(side: int, x: float) -> Vector2:
	var best := half(side) * BENCH_GATES[0]
	for gate in BENCH_GATES:
		if absf(half(side) * gate - x) < absf(best - x):
			best = half(side) * gate
	return Vector2(best, -HALF_WIDTH)


static func box_gate(side: int) -> Vector2:
	return Vector2(half(side) * BOX_GATE, HALF_WIDTH)


## Every gate, as points on the ice.
static func gates() -> Array[Vector2]:
	var all: Array[Vector2] = []
	for side in 2:
		for gate in BENCH_GATES:
			all.append(Vector2(half(side) * gate, -HALF_WIDTH))
		all.append(box_gate(side))
	return all


## Splits a long side of the boards into pieces: { from, to, gate, glass }. There is no glass in front of the benches.
static func pieces(far: bool, length: float) -> Array[Dictionary]:
	var marks: Array[float] = [-length, length]
	var middles: Array[float] = BENCH_GATES if far else ([BOX_GATE] as Array[float])
	for sign: float in [-1.0, 1.0]:
		for gate in middles:
			marks.append(sign * gate - GATE_WIDTH / 2.0)
			marks.append(sign * gate + GATE_WIDTH / 2.0)
		if far:
			marks.append(sign * BENCH.x)
			marks.append(sign * BENCH.y)
	marks.sort()
	var found: Array[Dictionary] = []
	for i in marks.size() - 1:
		var middle := absf(marks[i] + marks[i + 1]) / 2.0
		var is_gate := middles.any(func(gate: float) -> bool: return absf(middle - gate) < GATE_WIDTH / 2.0)
		found.append({"from": marks[i], "to": marks[i + 1], "gate": is_gate, "glass": not far or middle < BENCH.x or middle > BENCH.y})
	return found


## Whether a post of the glass can stand here.
static func has_post(x: float, far: bool) -> bool:
	for piece in pieces(far, 40.0):
		if x > float(piece["from"]) - 0.1 and x < float(piece["to"]) + 0.1 and (piece["gate"] or not piece["glass"]):
			return false
	return true


## Adds the benches and boxes to an arena's mesh, and returns the glass around them.
static func build(mesh: ArenaMesh, home: Team, away: Team) -> MeshInstance3D:
	var glass := ArenaMesh.new()
	for side in 2:
		var team := home if side == 0 else away
		_build_area(mesh, glass, -1.0, half(side), BENCH, team, true)
		_build_area(mesh, glass, 1.0, half(side), BOX, team, false)
	_build_booth(mesh, glass)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.9, 1.0, 0.06)
	material.roughness = 0.05
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return glass.instance(material)


## `z` is which side of the ice it's on and `x` which half.
static func _build_area(mesh: ArenaMesh, glass: ArenaMesh, z: float, x: float, along: Vector2, team: Team, is_bench: bool) -> void:
	var middle := x * (along.x + along.y) / 2.0
	var length := along.y - along.x
	var back := z * (HALF_WIDTH + DEPTH)
	var front := z * (HALF_WIDTH + BOARD_THICKNESS)
	var rubber := Color(0.16, 0.165, 0.18)
	var paint := ArenaDesign.color("primary", team)
	var trim := ArenaDesign.color("secondary", team)
	mesh.box(Vector3(middle, FLOOR / 2.0, (front + back) / 2.0), Vector3(length, FLOOR, absf(back - front)), rubber)
	# The back wall, with a stripe and a rail, and glass between the players and the crowd.
	mesh.box(Vector3(middle, 0.6, back), Vector3(length, 1.2, 0.1), paint)
	mesh.box(Vector3(middle, 1.0, back - z * 0.055), Vector3(length, 0.08, 0.01), trim)
	mesh.box(Vector3(middle, 1.22, back), Vector3(length, 0.05, 0.14), Color(0.62, 0.64, 0.67))
	_pane(glass, Vector3(x * along.x, 1.2, back), Vector3(x * along.y, 1.2, back))
	for end: float in [along.x, along.y]:
		mesh.box(Vector3(x * end, BOARD_HEIGHT / 2.0, (front + back) / 2.0), Vector3(0.08, BOARD_HEIGHT, absf(back - front)), Color(0.86, 0.87, 0.89))
		_pane(glass, Vector3(x * end, BOARD_HEIGHT, front), Vector3(x * end, BOARD_HEIGHT, back))
		mesh.box(Vector3(x * end, (BOARD_HEIGHT + GLASS_HEIGHT) / 2.0, back), Vector3(0.05, GLASS_HEIGHT - BOARD_HEIGHT, 0.05), Color(0.55, 0.6, 0.65))

	# The seat: a padded plank on legs.
	var seats := SEATS if is_bench else BOX_SEATS
	var spacing := SEAT_SPACING if is_bench else BOX_SEAT_SPACING
	var first := FIRST_SEAT if is_bench else FIRST_BOX_SEAT
	var plank := (seats - 1) * spacing + 0.55
	var plank_middle := x * (first + (seats - 1) * spacing / 2.0)
	var seat_z := z * (HALF_WIDTH + SEAT + 0.04)
	var top := FLOOR + SEAT_HEIGHT
	mesh.box(Vector3(plank_middle, top - 0.035, seat_z), Vector3(plank, 0.07, 0.36), paint.darkened(0.35))
	var legs := maxi(roundi(plank / 1.5), 2)
	for i in legs:
		var leg := plank_middle + (i / float(legs - 1) - 0.5) * (plank - 0.3)
		mesh.box(Vector3(leg, FLOOR + (SEAT_HEIGHT - 0.07) / 2.0, seat_z), Vector3(0.06, SEAT_HEIGHT - 0.07, 0.3), Color(0.5, 0.52, 0.55))
	if not is_bench:
		return

	# A shelf behind the boards with water bottles and towels, between the gates.
	var from: float = BENCH_GATES[0] + GATE_WIDTH / 2.0 + 0.1
	var to: float = BENCH_GATES[1] - GATE_WIDTH / 2.0 - 0.1
	var shelf_z := front + z * 0.08
	mesh.box(Vector3(x * (from + to) / 2.0, 0.80, shelf_z), Vector3(to - from, 0.03, 0.16), Color(0.75, 0.76, 0.78))
	var bottles := int((to - from) / 0.22)
	for i in bottles:
		if i % 5 == 4:
			mesh.box(Vector3(x * (from + 0.12 + i * 0.22), 0.85, shelf_z), Vector3(0.2, 0.08, 0.13), Color(0.9, 0.9, 0.9))
			continue
		var spot := Vector3(x * (from + 0.12 + i * 0.22), 0.90, shelf_z)
		mesh.box(spot, Vector3(0.07, 0.17, 0.07), Color(0.88, 0.9, 0.9) if i % 2 else trim)
		mesh.box(spot + Vector3.UP * 0.105, Vector3(0.035, 0.05, 0.035), Color(0.08, 0.08, 0.09))
	# Spare sticks leaning in a rack against the back wall.
	for i in 7:
		var foot := Vector3(x * (along.y - 0.35 - i * 0.11), FLOOR, back - z * 0.32)
		var butt := foot + Vector3(0, 1.45, z * 0.24)
		mesh.beam(foot, butt, 0.035, Color(0.1, 0.1, 0.11) if i % 3 else trim)
		mesh.beam(foot, foot + Vector3(0, 0.04, -z * 0.26), 0.02, Color(0.1, 0.1, 0.11), ArenaMesh.Kind.PLAIN, 0.07)


## Where the timekeeper and the scorer sit, between the two boxes.
static func _build_booth(mesh: ArenaMesh, glass: ArenaMesh) -> void:
	var width := (BOX.x - 0.04) * 2.0
	var back := HALF_WIDTH + DEPTH
	var front := HALF_WIDTH + BOARD_THICKNESS
	mesh.box(Vector3(0, FLOOR / 2.0, (front + back) / 2.0), Vector3(width, FLOOR, back - front), Color(0.16, 0.165, 0.18))
	mesh.box(Vector3(0, 0.6, back), Vector3(width, 1.2, 0.1), Color(0.3, 0.32, 0.36))
	mesh.box(Vector3(0, 1.22, back), Vector3(width, 0.05, 0.14), Color(0.62, 0.64, 0.67))
	_pane(glass, Vector3(-BOX.x, 1.2, back), Vector3(BOX.x, 1.2, back))
	mesh.box(Vector3(0, 0.94, front + 0.3), Vector3(width, 0.05, 0.5), Color(0.45, 0.36, 0.26), ArenaMesh.Kind.WOOD)
	for x: float in [-0.75, 0.75]:
		# A screen and a microphone each.
		mesh.box(Vector3(x, 1.12, front + 0.2), Vector3(0.42, 0.27, 0.04), Color(0.06, 0.06, 0.07))
		mesh.beam(Vector3(x + 0.32, 0.96, front + 0.35), Vector3(x + 0.26, 1.22, front + 0.5), 0.02, Color(0.06, 0.06, 0.07))


## An upright sheet of glass, from the height of its corners up to the top of the rink's glass.
static func _pane(glass: ArenaMesh, a: Vector3, b: Vector3) -> void:
	glass.quad(a, b, Vector3(b.x, GLASS_HEIGHT, b.z), Vector3(a.x, GLASS_HEIGHT, a.z), Color.WHITE)


## Places for the officials: { spot, colour } for two people facing the ice.
static func officials() -> Array[Vector3]:
	return [Vector3(-0.75, FLOOR, HALF_WIDTH + 0.95), Vector3(0.75, FLOOR, HALF_WIDTH + 0.95)]