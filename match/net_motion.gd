class_name NetMotion
extends Node3D
## What a goal does when the puck hits it: the mesh bulges out and swings back, and the goalie's water bottle on top jumps.
## Only for looks.

## How deep a puck of 30 m/s pushes the mesh in metres, how quickly the mesh swings and how much of that is lost.
const DEPTH := 0.3
const SWING := 11.0
const DAMPING := 0.28
## The bottle flies when the puck goes in at least this high and this fast.
const HIGH := 0.65
const FAST := 16.0

var _rink: Rink
## For the left and the right goal: how far the mesh is out now, how fast it moves, and where it was hit.
var _bulge := PackedFloat32Array([0, 0])
var _speed := PackedFloat32Array([0, 0])
var _spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _bottles: Array[Node3D] = []
var _flying: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func _init(rink: Rink) -> void:
	_rink = rink
	for i in 2:
		var bottle := Node3D.new()
		for part: Array in [[0.036, 0.17, 0.085, Color(0.86, 0.9, 0.93)], [0.03, 0.045, 0.19, Color(0.1, 0.35, 0.16)]]:
			var shape := CylinderMesh.new()
			shape.top_radius = part[0] * 0.8
			shape.bottom_radius = part[0]
			shape.height = part[1]
			shape.radial_segments = 10
			var paint := StandardMaterial3D.new()
			paint.albedo_color = part[3]
			paint.roughness = 0.35
			var piece := MeshInstance3D.new()
			piece.mesh = shape
			piece.material_override = paint
			piece.position.y = part[2]
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bottle.add_child(piece)
		add_child(bottle)
		_bottles.append(bottle)
	_put_back()


func _put_back() -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_flying[i] = Vector3.ZERO
		_bottles[i].transform = Transform3D(Basis(), Vector3(side * (Rink.GOAL_LINE_X + 0.55), Rink.GOAL_HEIGHT + 0.02, 0.22))


## Looks at what the puck hit during the last step.
func notice(sim: MatchDirector) -> void:
	if sim.phase == MatchDirector.Phase.LINE_UP and _flying != [Vector3.ZERO, Vector3.ZERO]:
		_put_back()
	for thud in sim.thuds:
		if not thud["what"] in ["net", "post"]:
			continue
		var at: Vector3 = thud["at"]
		var i := 0 if at.x < 0.0 else 1
		var hard: float = thud["speed"]
		if thud["what"] == "net":
			_spot[i] = at
			_speed[i] += hard / 30.0 * DEPTH * SWING * 1.4
		if at.y > HIGH and hard > FAST and _flying[i] == Vector3.ZERO:
			var side := signf(at.x)
			_flying[i] = Vector3(side * hard * 0.08, 1.2 + hard * 0.06, signf(at.z) * -0.7)


## How far a puck lying against the mesh at `spot` moves along with it.
func give(spot: Vector3) -> Vector3:
	var i := 0 if spot.x < 0.0 else 1
	if absf(spot.x) < Rink.GOAL_LINE_X + Rink.GOAL_DEPTH - 0.12 or absf(spot.x) > Rink.GOAL_LINE_X + Rink.GOAL_DEPTH + 0.05 or absf(spot.z) > Rink.GOAL_HALF_WIDTH:
		return Vector3.ZERO
	return Vector3(signf(spot.x) * maxf(_bulge[i], 0.0), 0, 0)


func advance(time: float) -> void:
	for i in 2:
		if _bulge[i] != 0.0 or _speed[i] != 0.0:
			var left := minf(time, 0.5)
			while left > 0.0:
				var part := minf(left, 0.01)
				_speed[i] -= (_bulge[i] * SWING * SWING + _speed[i] * 2.0 * DAMPING * SWING) * part
				_bulge[i] += _speed[i] * part
				left -= part
			if absf(_bulge[i]) < 0.002 and absf(_speed[i]) < 0.02:
				_bulge[i] = 0.0
				_speed[i] = 0.0
			_rink.bulge_net(i, _spot[i], _bulge[i])
		if _flying[i] != Vector3.ZERO and _bottles[i].position.y > 0.04:
			_flying[i].y -= 9.81 * time
			_bottles[i].position += _flying[i] * time
			_bottles[i].rotate(Vector3(0.3, 0.2, 0.9).normalized(), 9.0 * time)
			if _bottles[i].position.y <= 0.04:
				# It lies on the ice until the next faceoff.
				_bottles[i].position.y = 0.036
				_bottles[i].rotation = Vector3(PI / 2.0, _bottles[i].rotation.y, 0)
