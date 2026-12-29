class_name PuckView
extends MeshInstance3D
## The puck as it's seen. It wobbles through the air, settles on the ice, and now and then rolls on its edge after a bounce.

const RADIUS := SkaterFigure.PUCK_RADIUS
const HEIGHT := SkaterFigure.PUCK_HEIGHT
## How far it tips over while it flies, in radians, and how many times a second it wobbles.
const WOBBLE := 0.35
const TURNS := 5.0
## One bounce in this many leaves it rolling on its edge.
const ROLLS := 5
## The dark patch under it, in metres across.
const SHADOW_SIZE := 0.42

var _shadow := MeshInstance3D.new()
var _tip := 0.0
var _rolls := 0.0
var _edge := 0.0
var _turned := 0.0


func _init() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = HEIGHT
	mesh = disc
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.02, 0.02, 0.02)
	material_override = rubber
	# Contact with the ice: a soft dark patch right under it, which is what the eye follows from high up in the stands.
	var fade := Gradient.new()
	fade.set_color(0, Color(0.05, 0.06, 0.09, 0.62))
	fade.set_color(1, Color(0.05, 0.06, 0.09, 0.0))
	fade.add_point(0.42, Color(0.05, 0.06, 0.09, 0.5))
	var round_fade := GradientTexture2D.new()
	round_fade.gradient = fade
	round_fade.fill = GradientTexture2D.FILL_RADIAL
	round_fade.fill_from = Vector2(0.5, 0.5)
	round_fade.fill_to = Vector2(1.0, 0.5)
	var patch := PlaneMesh.new()
	patch.size = Vector2.ONE * SHADOW_SIZE
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_texture = round_fade
	patch.material = dark
	_shadow.mesh = patch
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	add_child(_shadow)
	set_notify_transform(true)


## The patch stays flat on the ice wherever the puck goes, and is gone once it's half a metre up.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _shadow.is_inside_tree():
		_shadow.global_transform = Transform3D(Basis(), Vector3(global_position.x, 0.012, global_position.z))
		_shadow.transparency = clampf((global_position.y - HEIGHT) / 0.5, 0.0, 1.0)


## Looks at what it hit during the last step.
func notice(sim: MatchDirector) -> void:
	for thud in sim.thuds:
		if thud["what"] == "body" or float(thud["speed"]) < 3.0:
			continue
		_tip = minf(_tip + float(thud["speed"]) * 0.05, 0.8)
		if hash([sim.clock, sim.period]) % ROLLS == 0 and sim.puck_vel.length() > 3.0:
			_rolls = 1.3


## `spot` is where it touches the ice or floats above it, and `is_held` whether it's on a blade.
func place(spot: Vector3, velocity: Vector2, is_held: bool, time: float) -> void:
	var height := spot.y
	if is_held or velocity.length() < 1.5:
		_rolls = 0.0
	_rolls = maxf(_rolls - time, 0.0)
	_tip = lerpf(_tip, WOBBLE if height > 0.12 else 0.0, 1.0 - exp((-6.0 if height > 0.12 else (-16.0 if is_held else -3.5)) * time))
	_edge = move_toward(_edge, 1.0 if _rolls > 0.0 and height < 0.2 else 0.0, time * 6.0)
	_turned = fposmod(_turned + TURNS * TAU * time, TAU)
	var tilt := Basis(Vector3(cos(_turned), 0, sin(_turned)), _tip * (1.0 - _edge))
	if _edge > 0.0 and velocity.length() > 0.1:
		tilt = Basis(Vector3(velocity.x, 0, velocity.y).normalized(), _edge * PI / 2.0 * 0.92) * tilt
	# Whatever is tipped over still rests on the ice.
	var rest := absf(tilt.y.y) * HEIGHT / 2.0 + sqrt(maxf(1.0 - tilt.y.y * tilt.y.y, 0.0)) * RADIUS
	transform = Transform3D(tilt, Vector3(spot.x, height + rest, spot.z))
