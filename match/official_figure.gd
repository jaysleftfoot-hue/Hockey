class_name OfficialFigure
extends SkaterFigure
## A referee or linesman in 3D. He skates like the players do, with a model and signals of his own from
## tools/players/build_official.py. Officials decides where he goes.

const OFFICIAL_MODEL := preload("res://assets/players/official.glb")
const SHIRT_SHADER := preload("res://match/official_jersey.gdshader")
## Clips that play once. All the others go round.
const ONCE: Array[String] = ["let_go", "stop"]
## Signals that take the legs along. For the others he can keep skating.
const STANDING: Array[String] = ["over_dot"]
## Where the puck is while it's held, in the hand's space, and how far from the ice it's let go, as Match3D has it fall.
const IN_HAND := Vector3(0.0, 0.150, 0.030)
const LET_GO_HEIGHT := 4.9 * Match3D.DROP_TIME * Match3D.DROP_TIME + PUCK_HEIGHT / 2.0

var _hands := StandardMaterial3D.new()
var _held_puck: MeshInstance3D
var _reach: Reach
var _has_let_go := false
var _had_puck := false


## `number` tells the crew apart, and `seed_text` which faces and names go with this game.
func dress(is_referee: bool, number: int, seed_text: String, prints: JerseyPrints) -> void:
	var nobody := Team.new()
	nobody.primary = Color(0.03, 0.03, 0.035)
	nobody.secondary = Color(0.8, 0.8, 0.8)
	_team = nobody
	_prints = prints
	var model: Node3D = OFFICIAL_MODEL.instantiate()
	model.rotation.y = PI
	add_child(model)
	var worn := _dress_official(model, is_referee)
	_looks = PlayerLooks.new(model, _body, worn, nobody, false)
	_build_animation(model)
	_label = Label3D.new()
	_label.hide()
	add_child(_label)
	_make_puck()
	become(_person(number, seed_text))


## Someone made up. Their face comes from their own random numbers, not the game's.
func _person(number: int, seed_text: String) -> Player:
	var person := Player.new()
	var key := "official/%s/%d" % [seed_text, number]
	person.id = -absi(hash(key)) - 1
	person.position = "D"
	# No two in a crew share a number.
	person.number = 10 + (absi(hash(seed_text)) % 20 + number * 21) % 80
	person.age = 29 + absi(hash(key + "/age")) % 24
	PlayerRandomizer.fill(person, key)
	# Officials are a little smaller than players, and nobody's shirt is loose.
	person.looks["height"] = clampf(float(person.looks["height"]) - 4.0, 176.0, 191.0)
	person.looks["weight"] = 24.8 * pow(float(person.looks["height"]) / 100.0, 2.0)
	person.looks["jersey_fit"] = "regular"
	person.gear["helmet"] = "classic"
	person.gear["visor"] = "clear"
	person.gear["neck_guard"] = "no"
	person.gear["undershirt"] = "black"
	person.gear["skate_holders"] = "white"
	return person


## Bare hands, as dark as the face.
func _wear(player: Player) -> void:
	super(player)
	_hands.albedo_color = PlayerLooks.TONES[int(player.looks["skin"]) - 1]


func _dress_official(model: Node3D, is_referee: bool) -> Dictionary:
	_jersey = ShaderMaterial.new()
	_jersey.shader = SHIRT_SHADER
	_jersey.set_shader_parameter("is_referee", is_referee)
	_jersey.set_shader_parameter("grain", Rink.grain())
	var black := Color(0.020, 0.020, 0.023)
	var helmet := _gear(black, 0.3)
	helmet.set_shader_parameter("gloss", 0.9)
	var boot := _decorated(0, black, Color(0.040, 0.040, 0.044), 0.35)
	boot.set_shader_parameter("gloss", 0.6)
	_hands.roughness = 0.6
	_hands.metallic_specular = 0.35
	var visor := StandardMaterial3D.new()
	visor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor.albedo_color = Color(0.85, 0.9, 0.95, 0.05)
	visor.roughness = 0.05
	visor.metallic_specular = 0.9
	var materials := {
		"jersey": _jersey, "pants": _gear(Color(0.034, 0.034, 0.038), 0.7, 0.0, 0.005), "helmet": helmet, "visor": visor, "collar": _gear(black, 0.8, 0.0, 0.003),
		"base": _gear(black, 0.8, 0.0, 0.004), "hand": _hands, "boot": boot, "toe": _gear(Color(0.030, 0.030, 0.033), 0.45),
		"holder": _gear(Color(0.86, 0.86, 0.86), 0.35), "steel": _gear(Color(0.75, 0.77, 0.8), 0.25, 0.9), "lace": _gear(Color(0.80, 0.80, 0.77), 0.9),
		"fitting": _gear(Color(0.03, 0.03, 0.03), 0.5),
	}
	for part: String in MADE_OF:
		if materials.has(part):
			var made: Array = MATERIALS[MADE_OF[part]]
			materials[part].set_shader_parameter("surface", made[0])
			materials[part].set_shader_parameter("surface_size", made[1])
			materials[part].set_shader_parameter("surface_strength", made[2])
	_body = model.find_children("*", "MeshInstance3D", true, false)[0]
	for surface in _body.mesh.get_surface_count():
		_body.set_surface_override_material(surface, materials[_body.mesh.surface_get_material(surface).resource_name])
	# PlayerLooks also colours what only players have.
	for part: String in ["glove", "glove_trim", "tape", "stick", "pad"]:
		materials[part] = _gear(black, 0.8)
	return materials


# --- Animation ---

func _build_animation(model: Node3D) -> void:
	var animations: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in animations.get_animation_list():
		animations.get_animation(clip).loop_mode = Animation.LOOP_NONE if clip in ONCE else Animation.LOOP_LINEAR
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_footing = Footing.new(_skeleton, false)
	_balance = BodyMotion.new(_skeleton, _footing)
	_reach = Reach.new(_skeleton, _footing)
	_skeleton.add_child(_balance)
	_skeleton.add_child(_footing)
	_skeleton.add_child(_reach)
	_rest_ready(_skeleton, animations, "official")
	_reach.modification_processed.connect(_hold_puck)

	var graph := AnimationNodeBlendTree.new()
	graph.add_node("motion", _skating())
	graph.add_node("pace", AnimationNodeTimeScale.new())
	graph.connect_node("pace", 0, "motion")
	_add_blend(graph, animations, "stop", _clip("stop"), "pace", false)
	graph.add_node("cruise", _cruising())
	graph.add_node("easy_pace", AnimationNodeTimeScale.new())
	graph.connect_node("easy_pace", 0, "cruise")
	graph.add_node("easy", AnimationNodeBlend2.new())
	graph.connect_node("easy", 0, "stop")
	graph.connect_node("easy", 1, "easy_pace")
	_mood_clip = _clip("blow")
	_add_blend(graph, animations, "mood", _mood_clip, "easy", true)
	_mood_layer = graph.get_node("mood")
	_add_move(graph, animations, "let_go", _clip("let_go"), "mood", false)
	graph.connect_node("output", 0, "let_go")
	_tree = AnimationTree.new()
	_tree.tree_root = graph
	model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animations)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


## `is_dropping` is whether he has the puck for the next faceoff.
func show_official(official: Officials.Official, sim: MatchDirector, is_dropping: bool, ahead: float, delta: float, rate: float) -> void:
	show_skater(official, sim, ahead, delta, rate)
	# He has no stick to hold.
	_footing.grip = 0.0
	var left := sim.time_to_faceoff() - ahead
	var lets_go := is_dropping and left < Match3D.DROP_TIME
	if lets_go and not _has_let_go:
		_tree.set("parameters/let_go/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	_has_let_go = lets_go
	_held_puck.visible = is_dropping and not lets_go
	_reach.share = _mood_share if is_dropping and not lets_go and _mood == "over_dot" else 0.0
	_reach.target = Vector3(sim.faceoff_spot.x, LET_GO_HEIGHT, sim.faceoff_spot.y)


## He stays out of battles for the puck.
func _is_battling(_skater: MatchDirector.Skater, _sim: MatchDirector, _speed: float, _time: float) -> bool:
	return false


func _show_mood(mood: String, time: float) -> void:
	if mood != _mood:
		_mood_share = move_toward(_mood_share, 0.0, time * 5.0)
		if _mood_share == 0.0:
			_mood = mood
			if mood != "":
				_mood_clip.animation = mood
				_mood_layer.filter_enabled = not mood in STANDING
	else:
		_mood_share = move_toward(_mood_share, 1.0 if mood != "" else 0.0, time * 4.5)
	_tree.set("parameters/mood/blend_amount", smoothstep(0.0, 1.0, _mood_share))


# --- The puck in his hand ---

func _make_puck() -> void:
	_held_puck = PuckView.new()
	_held_puck.top_level = true
	_held_puck.hide()
	add_child(_held_puck)


## For a replay, which has a puck of its own.
func hide_puck() -> void:
	_had_puck = _held_puck.visible
	_held_puck.hide()


func show_puck_again() -> void:
	_held_puck.visible = _had_puck


func _hold_puck() -> void:
	if _held_puck.visible:
		_held_puck.global_transform = Transform3D(Basis(), _skeleton.global_transform * _reach.puck_spot())


## Moves the right hand the last few centimetres, so that the puck is let go exactly where it's going to fall.
class Reach extends SkeletonModifier3D:
	var share := 0.0
	## In the world.
	var target := Vector3.ZERO

	var _footing: Footing
	var _arm: PackedInt32Array

	func _init(skeleton: Skeleton3D, footing: Footing) -> void:
		_footing = footing
		_arm = PackedInt32Array([skeleton.find_bone("upper_arm_R"), skeleton.find_bone("forearm_R"), skeleton.find_bone("hand_R")])

	func puck_spot() -> Vector3:
		return get_skeleton().get_bone_global_pose(_arm[2]) * IN_HAND

	func _process_modification_with_delta(_delta: float) -> void:
		if share <= 0.0:
			return
		var skeleton := get_skeleton()
		var gap := skeleton.global_transform.affine_inverse() * target - puck_spot()
		_footing.move_end(skeleton, _arm, skeleton.get_bone_global_pose(_arm[2]), gap.limit_length(0.3) * share)
