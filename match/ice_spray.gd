class_name IceSpray
extends GPUParticles3D
## Snow thrown up by skates that dig in: hard stops, tight turns and falls. One particle system for the whole rink.

## Every flake that is thrown up, so that a replay can throw the same ones again.
signal thrown(at: Vector3, velocity: Vector3)

const FLAKES := 1000
## Slowing down and turning (m/s²) from which a skate throws snow, and the speed he needs for it.
const STOP_FROM := 5.0
const TURN_FROM := 7.4
const SLOWEST := 2.2


func _init() -> void:
	amount = FLAKES
	lifetime = 0.55
	emitting = false
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3(-32, -1, -14), Vector3(64, 5, 28))
	var flight := ParticleProcessMaterial.new()
	flight.gravity = Vector3(0, -7.0, 0)
	flight.damping_min = 2.0
	flight.damping_max = 4.0
	flight.scale_min = 0.5
	flight.scale_max = 1.4
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.45))
	growth.add_point(Vector2(1, 1))
	var growing := CurveTexture.new()
	growing.curve = growth
	flight.scale_curve = growing
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.6))
	fade.set_color(1, Color(1, 1, 1, 0))
	var fading := GradientTexture1D.new()
	fading.gradient = fade
	flight.color_ramp = fading
	process_material = flight
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	var edge := Gradient.new()
	edge.set_color(0, Color(1, 1, 1, 1))
	edge.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = edge
	var snow := StandardMaterial3D.new()
	snow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	snow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	snow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	snow.vertex_color_use_as_albedo = true
	snow.albedo_color = Color(0.93, 0.96, 1.0)
	snow.albedo_texture = dot
	var flake := QuadMesh.new()
	flake.size = Vector2(0.17, 0.17)
	flake.material = snow
	draw_pass_1 = flake


## Looks at the step the sim just made. Skaters who aren't on their skates' edges leave nothing.
func notice(sim: MatchDirector) -> void:
	for skater in sim.skaters:
		var speed := skater.was_vel.length()
		if speed < SLOWEST or skater.role == "G":
			continue
		var way := skater.was_vel / speed
		var change := (skater.vel - skater.was_vel) / MatchDirector.STEP
		var digs := maxf(-change.dot(way) - STOP_FROM, absf(change.dot(way.orthogonal())) - TURN_FROM)
		if skater.down > skater.up_for and skater.vel.length() > Contact.STILL_ENOUGH:
			digs = 1.0
		if digs <= 0.0 or change.length() > 14.0:
			continue
		var place := Vector3(skater.pos.x, 0.03, skater.pos.y)
		for i in int(minf(digs, 3.0) * 2.5 + speed * 1.2):
			# Only for looks, so it doesn't matter that these are different every time.
			var aside := Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
			var out := way * speed * randf_range(0.5, 1.0) + Vector2(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8))
			throw(place + aside, Vector3(out.x, randf_range(0.4, 2.2) * minf(speed / 5.0, 1.2), out.y))


func throw(at: Vector3, velocity: Vector3) -> void:
	emit_particle(Transform3D(Basis(), at), velocity, Color.WHITE, Color.WHITE, EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY)
	thrown.emit(at, velocity)
