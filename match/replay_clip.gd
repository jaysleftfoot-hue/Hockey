class_name ReplayClip
extends RefCounted
## A few seconds of a match from ReplayRecorder, and how to put the arena back to any moment of them. Between two frames
## everything is drawn on its way from the one to the other, which is what makes slow motion smooth.
##
## It borrows the players that are on the ice. hold() remembers how they stand now, and let_go() puts them back exactly so.

## Someone who is further away than this in the next frame didn't skate there.
const JUMP := 1.5
## Whoever sits on the bench is moved every so many frames.
const REST_EVERY := 5

var frames: Array[ReplayRecorder.Frame] = []

## For each player: in which frames he is, and his place there.
var _seen := {}
var _held := {}
var _puck_held := []
var _nets_held := []
var _gates_held := PackedFloat32Array()
var _excitement_held := 0.0
var _snow_until := 0.0
var _turn := 0
var _drawn := {}


func _init(from: Array[ReplayRecorder.Frame]) -> void:
	frames = from
	for i in frames.size():
		var ids := frames[i].ids
		for place in ids.size():
			var id := ids[place]
			if not _seen.has(id):
				_seen[id] = [PackedInt32Array(), PackedInt32Array()]
			_seen[id][0].append(i)
			_seen[id][1].append(place)


func start() -> float:
	return frames[0].time if not frames.is_empty() else 0.0


func end() -> float:
	return frames[-1].time if not frames.is_empty() else 0.0


## The longest time without a frame.
func longest_gap() -> float:
	var longest := 0.0
	for i in range(1, frames.size()):
		longest = maxf(longest, frames[i].time - frames[i - 1].time)
	return longest


## A copy to keep for later: half the frames, and those who sit still only once.
func thinned() -> ReplayClip:
	var fewer: Array[ReplayRecorder.Frame] = []
	var seated := {}
	for i in range(0, frames.size(), 2):
		var from := frames[i]
		var frame := ReplayRecorder.Frame.new()
		frame.time = from.time
		frame.puck = from.puck
		frame.puck_shown = from.puck_shown
		frame.carrier = from.carrier
		frame.hits = from.hits
		frame.bulges = from.bulges
		frame.bottles = from.bottles
		frame.gates = from.gates
		frame.excitement = from.excitement
		frame.snow = from.snow + (frames[i + 1].snow if i + 1 < frames.size() else PackedVector3Array())
		fewer.append(frame)
	for id: int in _seen:
		var last := -1
		for n in (_seen[id][0] as PackedInt32Array).size():
			var number: int = _seen[id][0][n]
			var place: int = _seen[id][1][n]
			var from := frames[number]
			var into := number / 2
			if into == last or (seated.get(id, false) and from.on_ice[place] == 0):
				continue
			last = into
			seated[id] = from.on_ice[place] == 0
			var bones := from.turns.size() / from.ids.size()
			var frame := fewer[into]
			frame.ids.append(id)
			frame.on_ice.append(from.on_ice[place])
			frame.places.append(from.places[place])
			frame.turns.append_array(from.turns.slice(place * bones, (place + 1) * bones))
			frame.joints.append_array(from.joints.slice(place * bones, (place + 1) * bones))
	return ReplayClip.new(fewer)


func bytes() -> int:
	var total := 0
	for frame in frames:
		total += frame.bytes()
	return total


# --- Looking things up ---

## The last frame at or before a time, and how far it is to the next one, from 0 to 1.
func _around(time: float) -> Array:
	var low := 0
	var high := frames.size() - 1
	while low < high:
		var middle := (low + high + 1) / 2
		if frames[middle].time <= time:
			low = middle
		else:
			high = middle - 1
	if low >= frames.size() - 1:
		return [low, 0.0]
	return [low, clampf((time - frames[low].time) / maxf(frames[low + 1].time - frames[low].time, 0.0001), 0.0, 1.0)]


func puck_at(time: float) -> Vector3:
	var around := _around(time)
	var here := frames[around[0]].puck.origin
	return here if around[1] == 0.0 else here.lerp(frames[around[0] + 1].puck.origin, around[1])


## Whether the puck can be seen lying or flying somewhere, rather than in a glove or an official's hand.
func has_puck(time: float) -> bool:
	return frames[_around(time)[0]].puck_shown


func players() -> Array:
	return _seen.keys()


## The two times closest to this one at which a player was drawn: [frame, place, frame, place, how far from one to the other].
func _between(id: int, time: float) -> Array:
	var numbers: PackedInt32Array = _seen[id][0]
	var places: PackedInt32Array = _seen[id][1]
	var number: int = _around(time)[0]
	var next := numbers.bsearch(number, false)
	var before := maxi(next - 1, 0)
	next = mini(next, numbers.size() - 1)
	var from := frames[numbers[before]].time
	var to := frames[numbers[next]].time
	var share := clampf((time - from) / (to - from), 0.0, 1.0) if to > from else 0.0
	return [numbers[before], places[before], numbers[next], places[next], share]


## Where a player is: (x, y, z, which way he faces).
func place_of(id: int, time: float) -> Vector4:
	if not _seen.has(id):
		return Vector4(0, 0, 0, 0)
	var at := _between(id, time)
	var one := frames[at[0]].places[at[1]]
	var two := frames[at[2]].places[at[3]]
	if Vector3(one.x - two.x, one.y - two.y, one.z - two.z).length() > JUMP:
		return one
	var there := one.lerp(two, at[4])
	there.w = lerp_angle(one.w, two.w, at[4])
	return there


func spot_of(id: int, time: float) -> Vector3:
	var place := place_of(id, time)
	return Vector3(place.x, place.y, place.z)


func is_on_ice(id: int, time: float) -> bool:
	if not _seen.has(id):
		return false
	var at := _between(id, time)
	return frames[at[0]].on_ice[at[1]] == 1


# --- Showing it ---

## Remembers how everything looks now.
func hold(match_view: Match3D) -> void:
	_held.clear()
	_drawn.clear()
	var everyone := match_view._crew.along_with(match_view._figures)
	for id: int in everyone:
		var figure: SkaterFigure = everyone[id]
		var skeleton: Skeleton3D = figure.find_children("*", "Skeleton3D", true, false)[0]
		var turns: Array[Quaternion] = []
		var joints := PackedVector3Array()
		for bone in skeleton.get_bone_count():
			turns.append(skeleton.get_bone_pose_rotation(bone))
			joints.append(skeleton.get_bone_pose_position(bone))
		# What corrects a pose has already done its work in a recorded one.
		var helpers := {}
		for child in skeleton.get_children():
			if child is SkeletonModifier3D:
				helpers[child] = (child as SkeletonModifier3D).active
				(child as SkeletonModifier3D).active = false
		_held[id] = {"figure": figure, "skeleton": skeleton, "place": figure.transform, "shown": figure.visible, "turns": turns, "joints": joints, "helpers": helpers}
		figure.show_number(false)
		if figure is OfficialFigure:
			(figure as OfficialFigure).hide_puck()
	var nets := match_view._nets
	_puck_held = [match_view._puck.transform, match_view._puck.visible]
	_nets_held = [nets._spot.duplicate(), nets._bulge.duplicate(), nets._bottles.map(func(bottle: Node3D) -> Transform3D: return bottle.transform)]
	_gates_held = PackedFloat32Array(match_view._rink._gates.map(func(gate: Node3D) -> float: return gate.rotation.y))
	_excitement_held = match_view._bowl._excitement
	_snow_until = -INF


## Puts everything where it was at this moment of the match.
func show(match_view: Match3D, time: float, spray: IceSpray) -> void:
	var around := _around(time)
	var here := frames[around[0]]
	var next := frames[mini(around[0] + 1, frames.size() - 1)]
	var share: float = around[1]
	match_view._puck.transform = here.puck.interpolate_with(next.puck, share) if here.puck.origin.distance_to(next.puck.origin) < 6.0 else here.puck
	match_view._puck.visible = here.puck_shown
	for i in 2:
		match_view._rink.bulge_net(i, here.hits[i], lerpf(here.bulges[i], next.bulges[i], share))
		match_view._nets._bottles[i].transform = here.bottles[i].interpolate_with(next.bottles[i], share)
	for i in here.gates.size():
		match_view._rink._gates[i].rotation.y = lerpf(here.gates[i], next.gates[i], share)
	match_view._bowl.cheer(lerpf(here.excitement, next.excitement, share), 100.0)
	_throw_snow(time, spray)
	# The ones on the bench hardly move, so they take turns.
	_turn += 1
	for id: int in _seen:
		if not _drawn.has(id) or (id + _turn) % REST_EVERY == 0 or is_on_ice(id, time):
			_drawn[id] = true
			_show_player(id, time)


func _show_player(id: int, time: float) -> void:
	var held: Dictionary = _held[id]
	var figure: SkaterFigure = held["figure"]
	var at := _between(id, time)
	var one := frames[at[0]]
	var two := frames[at[2]]
	var place := place_of(id, time)
	figure.visible = true
	figure.position = Vector3(place.x, place.y, place.z)
	figure.rotation.y = place.w
	figure._show_shadow(one.on_ice[at[1]] == 1)
	var skeleton: Skeleton3D = held["skeleton"]
	var bones := skeleton.get_bone_count()
	var first: int = at[1] * bones
	var second: int = at[3] * bones
	var share: float = at[4]
	for bone in bones:
		var a := one.turns[first + bone]
		var b := two.turns[second + bone]
		skeleton.set_bone_pose_rotation(bone, Quaternion(a.x, a.y, a.z, a.w).slerp(Quaternion(b.x, b.y, b.z, b.w), share) if share > 0.0 else Quaternion(a.x, a.y, a.z, a.w))
		skeleton.set_bone_pose_position(bone, one.joints[first + bone].lerp(two.joints[second + bone], share))


func _throw_snow(time: float, spray: IceSpray) -> void:
	if spray == null:
		return
	if _snow_until > time or _snow_until == -INF:
		_snow_until = time
		return
	var number: int = _around(time)[0]
	while number >= 0 and frames[number].time > _snow_until:
		var snow := frames[number].snow
		for i in range(0, snow.size(), 2):
			spray.throw(snow[i], snow[i + 1])
		number -= 1
	_snow_until = time


## Puts everything back the way hold() found it.
func let_go(match_view: Match3D) -> void:
	for id: int in _held:
		var held: Dictionary = _held[id]
		var figure: SkaterFigure = held["figure"]
		var skeleton: Skeleton3D = held["skeleton"]
		figure.transform = held["place"]
		figure.visible = held["shown"]
		figure._show_shadow(not figure.is_resting())
		for bone in skeleton.get_bone_count():
			skeleton.set_bone_pose_rotation(bone, held["turns"][bone])
			skeleton.set_bone_pose_position(bone, held["joints"][bone])
		for helper: SkeletonModifier3D in held["helpers"]:
			helper.active = held["helpers"][helper]
		if figure is OfficialFigure:
			(figure as OfficialFigure).show_puck_again()
	_held.clear()
	match_view._puck.transform = _puck_held[0]
	match_view._puck.visible = _puck_held[1]
	for i in 2:
		match_view._rink.bulge_net(i, _nets_held[0][i], _nets_held[1][i])
		match_view._nets._bottles[i].transform = _nets_held[2][i]
	for i in _gates_held.size():
		match_view._rink._gates[i].rotation.y = _gates_held[i]
	match_view._bowl.cheer(_excitement_held, 100.0)
