class_name BodyShape
extends RefCounted
## Gives a figure the build of one player, from his height, weight, shoulders, legs and jersey fit in Player.looks.
##
## Height comes from longer or shorter bones, and width from skins that are stretched to fit, one for each figure. That costs
## nothing while the game runs, and leaves heads, skates, gloves and pads at a believable size. Taller players also get a
## longer stick, which keeps every animation in reach of the ice. Only looks change: the sim never sees any of this.

## The figures are modelled at this height (cm) and build (kg per square metre).
const MODEL_HEIGHT := 186.0
const MODEL_BUILD := 26.0
## How much of the difference in height goes to everything alike. The bones do the rest.
const EVEN_SHARE := 0.35
## Heights on the model, in metres: the top of the helmet, and the part of it that no bone makes longer (head, neck and skates).
const TOP := 1.94
const UNCHANGING := 0.40
const ANKLE := 0.14
## Lengths of the leg from hip to ankle, the back from hip to neck, and the stick.
const LEG := 0.92
const BACK := 0.574
const STICK := 1.36
## Which way the shaft of the stick runs, as in stick.py.
const SHAFT := Vector3(0, -0.7314, 0.6820)
## How much longer than average the longest legs are, for the same height.
const LEG_RANGE := 0.045
## The share by which the build has to differ for a "heavy" of 1, and the most of it anyone gets.
const HEAVY_BUILD := 0.115
const MOST_HEAVY := 1.5
## How much wider and deeper a heavy of 1 makes each part of the body.
const THICKER := {
	"pelvis": Vector2(0.070, 0.090), "spine": Vector2(0.085, 0.130), "chest": Vector2(0.040, 0.075), "upper": Vector2(0.080, 0.080), "forearm": Vector2(0.060, 0.060),
	"thigh": Vector2(0.080, 0.080), "shin": Vector2(0.075, 0.075),
}
## Half the distance between the shoulders on the model, how far each moves out at 100 instead of 50, and at a heavy of 1.
const SHOULDER := 0.205
const WIDER := 0.021
const HEAVY_WIDER := 0.006
const FITS := {"snug": -1.0, "regular": 0.0, "loose": 1.0}
## How much wider a loose jersey is on each part of the body.
const LOOSER := {"pelvis": 0.025, "spine": 0.045, "upper": 0.050, "forearm": 0.050}
## A goalie's gloves, blocker and the width of his pads follow his height this much, up to the biggest that the rules allow:
## pads of 28 cm, and a blocker of 20.3 by 38.1 cm.
const GEAR_SHARE := 0.6
const MOST_GEAR := 1.012
## Players keep filling out until this age.
const GROWN := 22
const BACKBONE: Array[String] = ["spine", "chest", "neck"]
## The bone at the other end of each bone that runs along a limb.
const NEXT := {"upper_arm": "forearm", "forearm": "hand", "thigh": "shin", "shin": "foot"}

## How long the bones are compared with the model's.
var legs := 1.0
var trunk := 1.0
var arms := 1.0
## The size of what the bones leave alone.
var even := 1.0
## How much longer the stick is, in metres.
var stick := 0.0
## How far each shoulder is moved out, in metres.
var shoulders := 0.0
## From lean below 0 to heavy above it.
var heavy := 0.0
## From -1 for a snug jersey to 1 for a loose one.
var fit := 0.0
## The size of a goalie's gear, for a figure whose size is already `even`.
var gear := 1.0


func _init(player: Player) -> void:
	var looks := player.looks
	var tall := float(looks["height"]) / MODEL_HEIGHT
	even = pow(tall, EVEN_SHARE)
	if player.is_goalie():
		gear = minf(pow(tall, GEAR_SHARE), MOST_GEAR) / even
	var bones := (TOP * tall / even - UNCHANGING) / (TOP - UNCHANGING)
	legs = bones * (1.0 + LEG_RANGE * _swing(looks["legs"]))
	# What the legs gain, the back loses.
	trunk = bones - (legs - bones) * LEG / BACK
	arms = bones
	stick = STICK * (bones - 1.0)
	var build := float(looks["weight"]) / pow(float(looks["height"]) / 100.0, 2.0) / MODEL_BUILD - 1.0
	heavy = clampf(build / HEAVY_BUILD, -MOST_HEAVY, MOST_HEAVY) - 0.22 * clampi(GROWN - player.age, 0, 4)
	shoulders = WIDER * _swing(looks["shoulders"]) + HEAVY_WIDER * heavy
	fit = FITS[looks["jersey_fit"]]


static func _swing(value: Variant) -> float:
	return (float(value) - 50.0) / 50.0


## Sets the size of the model and its bones. `rest` holds where they start on the model, from bone_starts().
func apply(model: Node3D, skeleton: Skeleton3D, rest: Dictionary) -> void:
	model.scale = Vector3.ONE * even
	# The animations move the hips for the model's own legs.
	skeleton.motion_scale = legs
	model.position.y = -ANKLE * (legs - 1.0) * even
	for bone: String in rest:
		var start: Vector3 = rest[bone]
		if bone in BACKBONE:
			start.y *= trunk
		elif bone.begins_with("upper_arm"):
			start.y *= trunk
			start.x += signf(start.x) * shoulders
		elif bone.begins_with("forearm") or bone.begins_with("hand"):
			start *= arms
		elif bone.begins_with("shin") or bone.begins_with("foot"):
			start *= legs
		var index := skeleton.find_bone(bone)
		skeleton.set_bone_rest(index, Transform3D(skeleton.get_bone_rest(index).basis, start))
		skeleton.set_bone_pose_position(index, start)


## The skin of a model stretched to fit this build. Leg pads get longer with the legs, and as wide as the rest of the gear.
func fitted(skin: Skin, is_pads := false) -> Skin:
	var starts := {}
	for i in skin.get_bind_count():
		starts[str(skin.get_bind_name(i))] = skin.get_bind_pose(i).affine_inverse().origin
	var fitting: Skin = skin.duplicate()
	for i in skin.get_bind_count():
		var bone := str(skin.get_bind_name(i))
		var start: Vector3 = starts[bone]
		var size := Basis()
		var kind := bone.get_slice("_", 0)
		var thicker: Vector2 = THICKER.get(kind, Vector2.ZERO) * (0.0 if is_pads else heavy)
		if is_pads:
			thicker = Vector2.ONE * (gear - 1.0)
		else:
			thicker += Vector2.ONE * float(LOOSER.get(kind, 0.0)) * fit
		if bone == "stick":
			size = _stretched(SHAFT, 1.0 + stick / STICK, 1.0)
		elif bone in ["pelvis", "spine", "chest"]:
			size = Basis.from_scale(Vector3(1.0 + thicker.x, trunk, 1.0 + thicker.y))
			if bone == "chest":
				size = size.scaled(Vector3(1.0 + shoulders / SHOULDER * 0.8, 1.0, 1.0))
		elif NEXT.has(bone.left(-2)):
			var end: Vector3 = starts[NEXT[bone.left(-2)] + bone.right(2)]
			size = _stretched((end - start).normalized(), legs if kind in ["thigh", "shin"] else arms, 1.0 + thicker.x)
		elif kind == "hand" or (is_pads and kind == "foot"):
			size = Basis.from_scale(Vector3.ONE * gear)
		else:
			continue
		fitting.set_bind_pose(i, skin.get_bind_pose(i) * Transform3D(size, start - size * start))
	return fitting


## Makes things longer one way and thicker the other two.
static func _stretched(along: Vector3, longer: float, wider: float) -> Basis:
	var more := longer - wider
	return Basis(Vector3(wider, 0, 0) + along * along.x * more, Vector3(0, wider, 0) + along * along.y * more, Vector3(0, 0, wider) + along * along.z * more)


## Where each bone that can change its length starts, on its parent.
static func bone_starts(skeleton: Skeleton3D) -> Dictionary:
	var starts := {}
	for bone in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(bone)
		if name in BACKBONE or name.get_slice("_", 0) in ["upper", "forearm", "hand", "shin", "foot"]:
			starts[name] = skeleton.get_bone_rest(bone).origin
	return starts