class_name ReplayRecorder
extends RefCounted
## Keeps the last seconds of a match the way they were drawn: every joint of every player, the puck, the nets, the gates and
## the snow. A replay plays this back, so it shows exactly what was on screen.
##
## The joints are read when the skeleton is finished for the frame, after balance, feet and stick have been put right, so it
## doesn't matter how a pose came about.

## How much is kept, in seconds of the match.
const SECONDS := 14.0
## Frames closer together than this are left out, so a fast screen doesn't fill the memory.
const SHORTEST := 1.0 / 62.0
## The match running faster than this isn't recorded, because it isn't replayed either.
const MOST_SPEED := 2


## Everything drawn in one frame.
class Frame:
	## Seconds of the match watched so far, whistles included.
	var time := 0.0
	var puck := Transform3D()
	var puck_shown := false
	## Whether the puck is on a stick, by player id, or 0.
	var carrier := 0
	## For each goal: where the mesh was hit, and how far it's out there.
	var hits := PackedVector3Array()
	var bulges := PackedFloat32Array()
	var bottles: Array[Transform3D] = []
	var gates := PackedFloat32Array()
	var excitement := 0.0
	## Snow thrown up since the frame before: place and speed in turns.
	var snow := PackedVector3Array()
	## Who was drawn, by player id, and the officials below zero. Players who sit still aren't there in every frame.
	var ids := PackedInt32Array()
	var on_ice := PackedByteArray()
	## (x, y, z, which way he faces) for each of them, and then his joints one after the other.
	var places := PackedVector4Array()
	var turns := PackedVector4Array()
	var joints := PackedVector3Array()

	func bytes() -> int:
		return 700 + ids.size() * 5 + places.size() * 16 + turns.size() * 16 + (joints.size() + snow.size()) * 12


var frames: Array[Frame] = []
## Seconds of the match watched so far.
var now := 0.0

var _figures := {}
var _skeletons := {}
var _puck: Node3D
var _nets: NetMotion
var _gates: Array[Node3D] = []
var _bowl: Bowl
## The frame that's being drawn, or null when this one is left out.
var _open: Frame
var _carrier := 0
var _snow := PackedVector3Array()


func _init(figures: Dictionary, puck: Node3D, nets: NetMotion, gates: Array[Node3D], bowl: Bowl, spray: IceSpray) -> void:
	_figures = figures
	_puck = puck
	_nets = nets
	_gates = gates
	_bowl = bowl
	for id: int in figures:
		var skeleton: Skeleton3D = (figures[id] as Node).find_children("*", "Skeleton3D", true, false)[0]
		_skeletons[id] = skeleton
		skeleton.skeleton_updated.connect(_keep_pose.bind(id))
	spray.thrown.connect(func(at: Vector3, velocity: Vector3) -> void:
		if _snow.size() < 1200:
			_snow.append(at)
			_snow.append(velocity))


## Call it before a frame is drawn, with the seconds of the match it stands for.
func begin(time: float, speed: int) -> void:
	now += time
	if speed > MOST_SPEED:
		forget()
		return
	if time <= 0.0 or (not frames.is_empty() and now - frames[-1].time < SHORTEST):
		return
	_open = Frame.new()
	_open.time = now


func note_carrier(id: int) -> void:
	_carrier = id


## Call it once the frame has been drawn, which is just before the next one.
func finish() -> void:
	if _open == null:
		return
	var frame := _open
	_open = null
	if frame.ids.is_empty():
		return
	frame.puck = _puck.transform
	frame.puck_shown = _puck.visible
	frame.carrier = _carrier
	frame.hits.append_array(_nets._spot)
	frame.bulges = _nets._bulge.duplicate()
	for bottle in _nets._bottles:
		frame.bottles.append(bottle.transform)
	for gate in _gates:
		frame.gates.append(gate.rotation.y)
	frame.excitement = _bowl._excitement
	frame.snow = _snow
	_snow = PackedVector3Array()
	frames.append(frame)
	var old := 0
	while old < frames.size() and frames[old].time < now - SECONDS:
		old += 1
	if old > 0:
		frames = frames.slice(old)


func forget() -> void:
	frames.clear()
	_open = null
	_snow.clear()


## Everything kept since a moment, for ReplayClip. The frames are shared, not copied.
func since(time: float) -> Array[Frame]:
	var first := 0
	while first < frames.size() - 1 and frames[first + 1].time <= time:
		first += 1
	return frames.slice(first)


func bytes() -> int:
	var total := 0
	for frame in frames:
		total += frame.bytes()
	return total


func _keep_pose(id: int) -> void:
	if _open == null:
		return
	var figure: SkaterFigure = _figures[id]
	if not figure.visible or id in _open.ids:
		return
	var spot := figure.position
	_open.ids.append(id)
	_open.on_ice.append(0 if figure.is_resting() else 1)
	_open.places.append(Vector4(spot.x, spot.y, spot.z, figure.rotation.y))
	var skeleton: Skeleton3D = _skeletons[id]
	for bone in skeleton.get_bone_count():
		var turn := skeleton.get_bone_pose_rotation(bone)
		_open.turns.append(Vector4(turn.x, turn.y, turn.z, turn.w))
		_open.joints.append(skeleton.get_bone_pose_position(bone))
