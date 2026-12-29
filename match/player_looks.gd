class_name PlayerLooks
extends RefCounted
## Gives a SkaterFigure one player's head, hair, beard and gear, from Player.looks and Player.gear. The options are listed
## in PlayerRandomizer, and the models come from tools/players/build_heads.py.
##
## Pictures and gear are shared by everyone. A head is made for each player from one model, see HeadShapes.

const HEADS_MODEL := preload("res://assets/players/heads.glb")
const GOALIE_MODEL := preload("res://assets/players/goalie_gear.glb")
const FACES := "res://assets/players/faces/"
const SKIN_SHADER := preload("res://match/skin.gdshader")
const HAIR_SHADER := preload("res://match/hair.gdshader")
const FUZZ_SHADER := preload("res://match/fuzz.gdshader")
const BROW_SHADER := preload("res://match/brow.gdshader")
const BEARD_SHADER := preload("res://match/beard.gdshader")
const EYE_SHADER := preload("res://match/eye.gdshader")

## The cheek's colour for every skin tone.
const TONES: Array[Color] = [
	Color("d0a088"), Color("cc967a"), Color("c69072"), Color("bf8763"), Color("ad7752"), Color("966344"), Color("7f5036"), Color("68402b"), Color("533222"), Color("40271b"),
]
## The skin pictures for each complexion, for light, medium and dark tones, and the colour of the cheek in each picture.
const COMPLEXIONS: Array[Array] = [
	["light_0", "light_1", "light_2", "light_3", "light_4", "light_5"],
	["light_1", "asian_1", "light_2", "light_0", "light_5", "light_3"],
	["dark_0", "dark_1", "dark_2", "dark_1", "dark_2", "dark_0"],
]
const CHEEKS := {
	"asian_1": Vector3(0.720, 0.411, 0.257), "dark_0": Vector3(0.094, 0.038, 0.018), "dark_1": Vector3(0.132, 0.045, 0.021), "dark_2": Vector3(0.178, 0.062, 0.033),
	"light_0": Vector3(0.849, 0.470, 0.294), "light_1": Vector3(0.660, 0.387, 0.252), "light_2": Vector3(0.703, 0.404, 0.254),
	"light_3": Vector3(0.841, 0.462, 0.313), "light_4": Vector3(0.837, 0.450, 0.295), "light_5": Vector3(0.749, 0.313, 0.140),
}
## The picture of each eye colour, how much of its colour is left, and what it is dyed.
const EYES := {
	"blue": ["blue", 0.55, Color(1.00, 1.08, 1.18)], "light blue": ["lightblue", 0.50, Color(0.78, 0.84, 0.92)], "grey": ["grey", 0.6, Color(0.66, 0.74, 0.82)],
	"green": ["green", 0.40, Color(1.02, 1.00, 0.78)], "hazel": ["brownlight", 0.70, Color(0.85, 0.80, 0.66)], "brown": ["brownlight", 0.62, Color(0.46, 0.32, 0.22)],
}
const HAIR_COLORS := {
	"black": Color("15110f"), "dark brown": Color("2a1c13"), "brown": Color("4a3120"), "light brown": Color("6f4f33"),
	"dark blond": Color("8a6a45"), "blond": Color("b39363"), "auburn": Color("55301f"), "red": Color("84482a"),
}
## How thick the eyebrows are.
const BROWS := {"light": 0.8, "normal": 1.3, "heavy": 2.2}
## How far back the hairline is, and how much further at the temples, in metres.
const HAIRLINES := {"low": [0.0, 0.0], "high": [0.006, 0.004], "receding": [0.009, 0.026]}
## Hairstyles that are layers over the scalp instead of locks: how many, and how long on the sides and on top, in metres.
const FUZZY := {"buzz cut": [4, 0.0018, 0.0026], "crew cut": [7, 0.0028, 0.0080], "tight curls": [11, 0.0090, 0.0185]}
## Hairstyles that hang out from under a helmet. The others can't be told from paint far away, so there they are.
const HANGING: Array[String] = ["long", "flow"]
const PAINTED_BEYOND := 17.0
## For every kind of beard: its number in hairline.gdshaderinc, and how thickly short hairs grow on the skin itself.
const BEARDS := {
	"clean": [1, 0.10], "stubble": [1, 0.60], "heavy stubble": [2, 0.85], "scruff": [8, 0.80], "moustache": [3, 0.85],
	"moustache and stubble": [9, 0.85], "goatee": [4, 0.85], "chin beard": [5, 0.85], "trimmed beard": [10, 0.90],
	"short beard": [6, 0.95], "full beard": [7, 1.0],
}
## The hair of the longer kinds: which cards in heads.glb, how much of their length is left, how far they stand off the skin,
## the share of all cards that grow, and the share of those with only a few loose hairs.
const WHISKERS := {
	"scruff": ["short", 0.50, 0.55, 1.0, 1.0], "moustache": ["short", 1.0, 1.0, 1.0, 0.1], "moustache and stubble": ["short", 1.0, 1.0, 1.0, 0.1], "goatee": ["short", 1.0, 1.0, 1.0, 0.15],
	"chin beard": ["long", 0.80, 0.9, 0.9, 0.15], "trimmed beard": ["short", 0.68, 0.7, 1.0, 0.65], "short beard": ["short", 1.0, 1.0, 1.0, 0.35], "full beard": ["long", 1.0, 1.0, 0.9, 0.1],
}
## The eyebrow pictures.
const BROW_PICTURES: Array[int] = [1, 4, 5, 8, 9, 12]
## The numbers in Player.looks that push his face one way or the other, by the shape in heads.glb that each belongs to. 50 leaves
## the face as it is.
const FEATURES := {"jaw": "jaw", "chin": "chin", "cheeks": "cheeks", "nose_size": "nose_size", "nose_bridge": "nose_bridge", "nose_width": "nose_width", "mouth_width": "mouth", "eye_size": "eyes", "ears": "ears"}
## Small differences that his "details" number decides: how strong each usually is.
const DETAILS := {
	"cheekbones": 0.45, "nose_tip": 0.45, "nose_ball": 0.55, "lips": 0.50, "mouth_height": 0.45, "eye_gap": 0.50, "eye_slant": 0.45, "eye_fold": 0.45, "brow_height": 0.40,
	"brow_angle": 0.45, "temples": 0.45, "forehead": 0.45, "ear_lobes": 0.5, "cleft": 0.45, "square": 0.45,
	"uneven_jaw": 0.55, "uneven_nose": 0.55, "uneven_eyes": 0.45, "uneven_mouth": 0.55, "uneven_ears": 0.5,
}
## What each expression does to the face without a helmet on. During a game everyone is more serious.
const EXPRESSIONS := {"relaxed": {}, "slight smile": {"smile": 0.75}, "smile": {"grin": 1.15}, "smirk": {"smirk": 0.85, "smile": 0.2}, "serious": {"stern": 0.85}}
## Nobody shaves in the playoffs: what a beard has at least become after this many games.
const PLAYOFF_BEARDS := {4: "stubble", 8: "heavy stubble", 14: "short beard"}
## Both ends of a scar on the first head: across and up.
const SCARS := {"none": Vector4.ZERO, "cheek": Vector4(0.044, 1.739, 0.054, 1.718), "chin": Vector4(-0.004, 1.667, -0.014, 1.661), "brow": Vector4(-0.032, 1.791, -0.037, 1.774)}

const WHITE := Color(0.80, 0.80, 0.78)
const BLACK := Color(0.035, 0.035, 0.038)
const PLAIN := {"white": WHITE, "black": BLACK, "yellow": Color(0.78, 0.66, 0.10), "grey": Color(0.30, 0.31, 0.33)}
const STICKS := {"black": [Color(0.02, 0.02, 0.022), Color(0.16, 0.16, 0.17)], "white": [Color(0.72, 0.73, 0.74), Color(0.03, 0.03, 0.035)],
	"silver": [Color(0.30, 0.31, 0.33), Color(0.62, 0.64, 0.67)], "gold": [Color(0.05, 0.045, 0.035), Color(0.62, 0.45, 0.14)], "red": [Color(0.06, 0.06, 0.065), Color(0.62, 0.04, 0.05)]}
const CAGES := {"chrome": Color(0.80, 0.82, 0.85), "white": Color(0.75, 0.75, 0.75), "black": Color(0.02, 0.02, 0.022), "gold": Color(0.60, 0.44, 0.15)}

## The head itself. The figure turns its shadow on and off.
var head: MeshInstance3D
## The leg pads, for goalies.
var pads: MeshInstance3D
var shape: BodyShape

var _player: Player
var _team: Team
var _is_goalie := false
var _is_bare := false
var _model: Node3D
var _body: MeshInstance3D
## The figure's own materials by part, as made by SkaterFigure, and the colours they started with.
var _worn: Dictionary
var _colors := {}
var _skin := ShaderMaterial.new()
var _hair := ShaderMaterial.new()
var _fuzz := ShaderMaterial.new()
var _beard := ShaderMaterial.new()
var _brow := ShaderMaterial.new()
## What the head was last made from, so that it isn't made again for nothing.
var _made_from := ""
var _skin_binds: Skin
var _hair_mesh: MeshInstance3D
var _beard_mesh: MeshInstance3D
var _face_guard: MeshInstance3D
var _neck: MeshInstance3D
## The skeleton and skin as they were modelled.
var _bone_starts: Dictionary
var _model_skin: Skin


func _init(model: Node3D, body: MeshInstance3D, worn: Dictionary, team: Team, is_goalie: bool) -> void:
	_model = model
	_body = body
	_worn = worn
	_team = team
	_is_goalie = is_goalie
	for part: String in ["helmet", "glove", "glove_trim", "tape", "stick"]:
		if worn[part] is ShaderMaterial:
			_colors[part] = [worn[part].get_shader_parameter("color"), worn[part].get_shader_parameter("stripe_color")]
	_colors["pad"] = worn["pad"].get_shader_parameter("color")
	_skin.shader = SKIN_SHADER
	_skin.set_shader_parameter("detail", load(FACES + "skin_detail.png"))
	_hair.shader = HAIR_SHADER
	_brow.shader = BROW_SHADER
	# Before the visor or cage in front of them.
	for soft: ShaderMaterial in [_hair, _fuzz, _beard, _brow]:
		soft.render_priority = -1
	_hair.set_shader_parameter("picture", load(FACES + "strands.png"))
	_fuzz.shader = FUZZ_SHADER
	_beard.shader = BEARD_SHADER
	_beard.set_shader_parameter("picture", load(FACES + "whiskers.png"))
	for material: ShaderMaterial in [_skin, _fuzz, _beard]:
		material.set_shader_parameter("grain", Rink.grain())
	var skeleton: Skeleton3D = body.get_parent()
	_bone_starts = BodyShape.bone_starts(skeleton)
	_model_skin = body.skin
	head = _add_part("Head", skeleton, true)
	_hair_mesh = _add_part("Hair", skeleton, false)
	_beard_mesh = _add_part("Beard", skeleton, false)
	_face_guard = _add_part("FaceGuard", skeleton, false)
	_neck = _add_part("NeckGuard", skeleton, false)
	pads = _add_part("Pads", skeleton, true)


static func _add_part(title: String, skeleton: Skeleton3D, shadow: bool) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	if not shadow:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(part)
	part.skeleton = NodePath("..")
	return part


## Dresses the figure as this player. The same player always looks the same.
func wear(player: Player) -> void:
	_player = player
	shape = BodyShape.new(player)
	shape.apply(_model, _body.get_parent(), _bone_starts)
	_body.skin = shape.fitted(_model_skin)
	_wear_face()
	_wear_beard()
	_wear_hair()
	_wear_gear()


## Shows him without his helmet, such as for a portrait.
func bare_head(bare: bool) -> void:
	if bare != _is_bare:
		_is_bare = bare
		_make_head()
		_wear_beard()
		_wear_hair()
		_wear_gear()


# --- Face ---

## The colour of his hair, and the share of it that has gone grey.
func _hair_color() -> Color:
	return HAIR_COLORS[_player.looks["hair"]]


func _grey() -> float:
	return clampf((_player.age - 34) / 14.0, 0.0, 0.5)


## A colour with this share of grey hairs in it, as the skin shows it from under the hair.
static func _greyed(color: Color, share: float) -> Color:
	return color.srgb_to_linear().lerp(Color(0.30, 0.28, 0.25), share).linear_to_srgb()


func _wear_face() -> void:
	var looks := _player.looks
	var tone := int(looks["skin"])
	var picture: String = COMPLEXIONS[0 if tone <= 3 else (1 if tone <= 5 else 2)][int(looks["complexion"]) - 1]
	var target := TONES[tone - 1].srgb_to_linear()
	_skin.set_shader_parameter("picture", load("%sskin_%s.jpg" % [FACES, picture]))
	_skin.set_shader_parameter("tint", Vector3(target.r, target.g, target.b) / CHEEKS[picture])
	_skin.set_shader_parameter("tone", TONES[tone - 1])
	_skin.set_shader_parameter("age", clampf((_player.age - 20) / 18.0, 0.0, 1.0))
	# Blood shows less through darker skin.
	_skin.set_shader_parameter("flush", float(looks["redness"]) / 100.0 * clampf(1.15 - tone * 0.09, 0.2, 1.0))
	_skin.set_shader_parameter("freckles", float(looks["freckles"]) / 100.0)
	_skin.set_shader_parameter("scar", SCARS[looks["scar"]])
	var details := int(looks["details"])
	_skin.set_shader_parameter("luck", Vector2(fmod(details * 0.618, 1.0), fmod(details * 0.414, 1.0)))
	_brow.set_shader_parameter("color", _hair_color().lerp(HAIR_COLORS["dark brown"], 0.35))
	_brow.set_shader_parameter("thickness", BROWS[looks["brows"]])
	var number := BROW_PICTURES[details % BROW_PICTURES.size()]
	# The widest one is for heavy eyebrows only.
	_brow.set_shader_parameter("picture", load("%sbrow_%d.png" % [FACES, 4 if number == 9 and looks["brows"] != "heavy" else number]))
	_make_head()


## Makes his head, unless he already has it on.
func _make_head() -> void:
	var from := "%s/%d/%s" % [JSON.stringify(_player.looks), _player.age, _is_bare]
	if from == _made_from:
		return
	_made_from = from
	_skin_binds = HeadShapes.sized(_part("face")["skin"], size_of(_player))
	head.mesh = HeadShapes.made(shapes_of(_player, _is_bare), not _is_bare, Vector3.ZERO if _is_goalie else size_of(_player))
	for part: MeshInstance3D in [head, _hair_mesh, _beard_mesh]:
		part.skin = _skin_binds
	for surface in head.mesh.get_surface_count():
		var part := head.mesh.surface_get_material(surface).resource_name
		head.set_surface_override_material(surface, {"skin": _skin, "eye": _eye(_player.looks["eyes"]), "brow": _brow, "lash": _lashes(), "teeth": _teeth()}[part])


## How much of every shape in heads.glb goes into a player's head. The same player always gets the same ones.
static func shapes_of(player: Player, is_bare: bool) -> Dictionary:
	var looks := player.looks
	var amounts := {"face_%d" % looks["face"]: 1.0}
	for feature: String in FEATURES:
		amounts[FEATURES[feature]] = (float(looks[feature]) - 50.0) / 50.0 * 1.6
	var luck := RandomNumberGenerator.new()
	luck.seed = int(looks["details"]) * 7919
	for detail: String in DETAILS:
		amounts[detail] = clampf(luck.randfn(0.0, DETAILS[detail]), -1.1, 1.1)
	amounts["aged"] = clampf((player.age - 23) / 15.0, 0.0, 1.0) * luck.randf_range(0.6, 1.1)
	var mood: Dictionary = EXPRESSIONS[looks["expression"]]
	for name: String in mood:
		amounts["smile" if name == "grin" and not is_bare else name] = mood[name] * (1.0 if is_bare else 0.4)
	return amounts


## How wide, tall and long his head is compared with the model.
static func size_of(player: Player) -> Vector3:
	var luck := fmod(int(player.looks["details"]) * 0.271, 1.0) - 0.5
	return Vector3(1.0 + (float(player.looks["face_width"]) - 50.0) / 50.0 * 0.075, 1.0 + (float(player.looks["face_length"]) - 50.0) / 50.0 * 0.060, 1.0 + luck * 0.05)

## The kind of beard he has right now: what he likes, or whatever has grown since the playoffs started.
func beard_now() -> String:
	var kinds := BEARDS.keys()
	var kind: String = _player.looks["beard"]
	if _player.age < 20 and WHISKERS.has(kind):
		kind = "stubble"
	for games: int in PLAYOFF_BEARDS:
		if int(_player.playoff_stats.get("gp", 0)) >= games and kinds.find(PLAYOFF_BEARDS[games]) > kinds.find(kind):
			kind = PLAYOFF_BEARDS[games]
	return kind


func _wear_beard() -> void:
	var kind := beard_now()
	var beard: Array = BEARDS[kind]
	# Beards grow in slowly.
	var density := clampf(float(_player.looks["beard_density"]) / 100.0 * clampf((_player.age - 15) / 8.0, 0.4, 1.0), 0.0, 1.0)
	# A little redder than the hair on his head, blond ones most.
	var color := _hair_color().lerp(Color("7a4524"), lerpf(0.09, 0.30, clampf(_hair_color().get_luminance() * 3.0, 0.0, 1.0)))
	color = color.lerp(Color("c89a62"), 0.45 * smoothstep(0.30, 0.55, _hair_color().get_luminance()))
	# Dark beards are never quite black, or they would be one flat shape in the lights of a rink.
	color = color.lerp(Color("463c35"), 0.42 * clampf(1.0 - color.get_luminance() / 0.2, 0.0, 1.0))
	_skin.set_shader_parameter("beard_kind", beard[0])
	_skin.set_shader_parameter("beard_depth", float(beard[1]) * lerpf(0.55, 1.0, density))
	_skin.set_shader_parameter("beard_color", _greyed(color, _grey() * 1.3))
	_beard_mesh.visible = WHISKERS.has(kind) and (not _is_goalie or _is_bare)
	if _beard_mesh.visible:
		var hair: Array = WHISKERS[kind]
		_beard_mesh.mesh = HeadShapes.beard(_part("beard_" + hair[0])["mesh"], kind, beard[0] in [3, 4, 5, 9], beard[0] in [3, 9], hair[3])
		_beard_mesh.extra_cull_margin = 0.05
		_beard.set_shader_parameter("held_points", HeadShapes.held_points(head.mesh))
		_beard.set_shader_parameter("size", size_of(_player))
		_beard.set_shader_parameter("cut", hair[1])
		_beard.set_shader_parameter("loft", hair[2])
		_beard.set_shader_parameter("loose", hair[4])
		_beard_mesh.material_override = _beard
		_beard_mesh.visibility_range_end = PAINTED_BEYOND
		_beard.set_shader_parameter("beard_kind", beard[0])
		_beard.set_shader_parameter("density", lerpf(0.45, 1.0, density))
		_beard.set_shader_parameter("color", color)
		_beard.set_shader_parameter("grey", _grey() * 1.3)
		_beard.set_shader_parameter("strapped", not _is_bare)


func _wear_hair() -> void:
	var style: String = _player.looks["hair_style"]
	var line: Array = HAIRLINES[_player.looks["hairline"]]
	# A receding hairline takes its time.
	var share := clampf((_player.age - 21) / 9.0, 0.15, 1.0) if _player.looks["hairline"] == "receding" else 1.0
	for material: ShaderMaterial in [_skin, _hair, _fuzz, _beard]:
		material.set_shader_parameter("hairline", line[0] * share)
		material.set_shader_parameter("receding", line[1] * share)
	_skin.set_shader_parameter("hair_color", _greyed(_hair_color(), _grey()))
	_skin.set_shader_parameter("scalp", 0.22 if style == "bald" else (0.98 if style == "buzz cut" else 1.0))
	# A goalie's mask covers everything but long hair.
	_hair_mesh.visible = style != "bald" and (_is_bare or not _is_goalie or style in HANGING)
	if not _hair_mesh.visible:
		return
	if FUZZY.has(style):
		_hair_mesh.mesh = HeadShapes.layers(head.mesh, "scalp" if _is_bare else "under", FUZZY[style][0])
		_fuzz.set_shader_parameter("hair_length", Vector2(FUZZY[style][1], FUZZY[style][2]))
		_fuzz.set_shader_parameter("strapped", not _is_bare)
	else:
		_hair_mesh.mesh = _part(("hair_" if _is_bare else "under_") + style.replace(" ", "_"))["mesh"]
	var material := _fuzz if FUZZY.has(style) else _hair
	material.set_shader_parameter("color", _hair_color())
	material.set_shader_parameter("grey", _grey())
	material.set_shader_parameter("curls", style == "tight curls")
	material.set_shader_parameter("wet", {"slicked back": 1.0, "flow": 0.45, "swept back": 0.25}.get(style, 0.0))
	_hair_mesh.material_override = material
	_hair_mesh.visibility_range_end = 0.0 if _is_bare or style in HANGING else PAINTED_BEYOND

# --- Gear ---

func _wear_gear() -> void:
	var gear := _player.gear
	var bright := _team.primary if _team.primary.get_luminance() > 0.08 else _team.secondary
	var pick := func(choice: String) -> Color: return PLAIN.get(choice, bright)
	_worn["base"].set_shader_parameter("color", (pick.call(gear["undershirt"]) as Color).darkened(0.1))
	_worn["lace"].set_shader_parameter("color", pick.call(gear["laces"]))
	_worn["holder"].set_shader_parameter("color", Color(0.88, 0.88, 0.88) if gear["skate_holders"] == "white" else pick.call(gear["skate_holders"]))
	var stick: Array = STICKS.get(gear["stick"], _colors["stick"])
	_worn["stick"].set_shader_parameter("color", stick[0])
	_worn["stick"].set_shader_parameter("stripe_color", stick[1])
	_worn["tape"].set_shader_parameter("color", pick.call(gear["grip_tape"]))
	_worn["tape"].set_shader_parameter("stripe_color", pick.call(gear["blade_tape_color"]))
	_worn["tape"].set_shader_parameter("wound_grip", gear["grip_pattern"] == "spiral" and gear["grip_tape"] != "black")
	if _is_goalie:
		_wear_goalie_gear(gear)
	else:
		_wear_skater_gear(gear)


func _wear_skater_gear(gear: Dictionary) -> void:
	_worn["tape"].set_shader_parameter("tape_pattern", ["full", "toe", "middle", "stripes"].find(gear["blade_tape"]))
	_worn["helmet"].set_shader_parameter("shell", ["classic", "vented", "ridged"].find(gear["helmet"]))
	var glove: Color = _colors["glove"][0]
	var trim: Color = _colors["glove_trim"][0]
	if gear["gloves"] == "team":
		glove = _team.primary
	elif gear["gloves"] == "two-tone":
		trim = _team.primary if _team.primary.get_luminance() > 0.06 else WHITE
	_worn["glove"].set_shader_parameter("color", glove)
	_worn["glove_trim"].set_shader_parameter("color", trim)
	var visor: String = gear["visor"]
	var has_guard := visor in ["cage", "bubble"]
	for surface in _body.mesh.get_surface_count():
		if _body.mesh.surface_get_material(surface).resource_name == "visor":
			_body.set_surface_override_material(surface, _glass("none" if has_guard else visor))
	_face_guard.visible = has_guard and not _is_bare
	if has_guard:
		_put_on(_face_guard, "gear_" + visor, _glass("clear") if visor == "bubble" else _plain(CAGES["chrome"], 0.35, 0.8))
	_neck.visible = gear["neck_guard"] == "yes"
	if _neck.visible:
		_put_on(_neck, "gear_neck_guard", _plain(PLAIN["grey"] if gear["undershirt"] == "black" else BLACK, 0.9, 0.0))


func _wear_goalie_gear(gear: Dictionary) -> void:
	var mask: ShaderMaterial = _worn["mask"]
	var colors: Array = {
		"team": [_team.primary, _team.secondary], "swapped": [_team.secondary, _team.primary],
		"dark": [Color(0.03, 0.03, 0.035), _team.primary if _team.primary.get_luminance() > 0.05 else _team.secondary], "light": [Color(0.72, 0.73, 0.75), _team.primary],
	}[gear["mask_colors"]]
	mask.set_shader_parameter("art", PlayerRandomizer.GEAR["mask_art"]["options"].find(gear["mask_art"]))
	mask.set_shader_parameter("base_color", colors[0])
	mask.set_shader_parameter("accent_color", colors[1])
	mask.set_shader_parameter("seed", Vector2(fmod(_player.id * 0.618, 1.0), fmod(_player.id * 0.414, 1.0)))
	_worn["steel"].set_shader_parameter("stripe_color", CAGES[gear["mask_cage"]])
	var leather: ShaderMaterial = _worn["pad"]
	var gloves: String = gear["pads_color"] if gear["gloves_color"] == "matching" else gear["gloves_color"]
	leather.set_shader_parameter("color", _leather(gear["pads_color"])[0])
	leather.set_shader_parameter("stripe_color", _leather(gear["pads_color"])[1])
	leather.set_shader_parameter("glove_color", _leather(gloves)[0])
	leather.set_shader_parameter("glove_stripe", _leather(gloves)[1])
	leather.set_shader_parameter("design", PlayerRandomizer.GEAR["pads"]["options"].find(gear["pads"]))
	leather.set_shader_parameter("dark_roll", gear["pads_roll"] == "colored")
	leather.set_shader_parameter("luck", fmod(_player.id * 0.618, 1.0))
	leather.set_shader_parameter("wear", 0.25 + 0.6 * fmod(_player.id * 0.414, 1.0))
	_worn["pad_trim"].set_shader_parameter("color", _leather(gloves)[1])
	var model := _part("pads_" + str(gear["pads_build"]).get_slice(" ", 0))
	pads.mesh = model["mesh"]
	pads.skin = shape.fitted(model["skin"], true)
	for surface in pads.mesh.get_surface_count():
		pads.set_surface_override_material(surface, _worn[pads.mesh.surface_get_material(surface).resource_name])
	_neck.visible = gear["throat_guard"] == "yes" and not _is_bare
	if _neck.visible:
		_put_on(_neck, "throat_guard", _glass("smoke"))


## The colour of a piece of leather gear, and of the artwork on it.
func _leather(choice: String) -> Array:
	match choice:
		"team":
			return [_team.primary, _colors["pad"]]
		"dark":
			return [Color(0.05, 0.05, 0.055), _team.primary if _team.primary.get_luminance() > 0.05 else _team.secondary]
	return [_colors["pad"], _team.primary]


static func _put_on(part: MeshInstance3D, name: String, material: Material) -> void:
	var model := _part(name)
	part.mesh = model["mesh"]
	part.skin = model["skin"]
	part.set_surface_override_material(0, material)


# --- Shared by everyone ---

static var _parts := {}
static var _shared := {}


## A model from heads.glb or goalie_gear.glb: { mesh, skin }.
static func _part(name: String) -> Dictionary:
	if _parts.is_empty():
		for file: PackedScene in [HEADS_MODEL, GOALIE_MODEL]:
			var scene := file.instantiate()
			for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
				_parts[str(part.name)] = {"mesh": part.mesh, "skin": part.skin}
			scene.free()
		HeadShapes.read(_parts["face"]["mesh"])
		HeadShapes.read_beards(_parts["beard_points"]["mesh"])
	return _parts[name]


static func _eye(color: String) -> ShaderMaterial:
	if not _shared.has("eye " + color):
		var eye := ShaderMaterial.new()
		eye.shader = EYE_SHADER
		var about: Array = EYES[color]
		eye.set_shader_parameter("picture", load("%seye_%s.png" % [FACES, about[0]]))
		eye.set_shader_parameter("strength", about[1])
		eye.set_shader_parameter("dye", Vector3(about[2].r, about[2].g, about[2].b))
		_shared["eye " + color] = eye
	return _shared["eye " + color]


static func _teeth() -> StandardMaterial3D:
	return _plain(Color(0.66, 0.61, 0.54), 0.25, 0.0)

static func _lashes() -> ShaderMaterial:
	if not _shared.has("lash"):
		var lash := ShaderMaterial.new()
		lash.shader = BROW_SHADER
		lash.render_priority = -1
		lash.set_shader_parameter("picture", load(FACES + "lash.png"))
		lash.set_shader_parameter("thickness", 0.6)
		lash.set_shader_parameter("color", Color(0.03, 0.02, 0.015))
		_shared["lash"] = lash
	return _shared["lash"]


static func _glass(kind: String) -> StandardMaterial3D:
	if not _shared.has(kind):
		var glass := _plain(Color(0.85, 0.9, 0.95, 0.05), 0.05, 0.0).duplicate() as StandardMaterial3D
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.metallic_specular = 0.9
		match kind:
			"smoke":
				glass.albedo_color = Color(0.03, 0.035, 0.04, 0.55)
			"mirrored":
				glass.albedo_color = Color(0.20, 0.30, 0.42, 0.62)
				glass.metallic = 0.9
				glass.roughness = 0.12
			"none":
				glass.albedo_color = Color.TRANSPARENT
				glass.metallic_specular = 0.0
		_shared[kind] = glass
	return _shared[kind]


static func _plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var key := "%s/%.2f" % [color.to_html(), roughness]
	if not _shared.has(key):
		var plain := StandardMaterial3D.new()
		plain.albedo_color = color
		plain.roughness = roughness
		plain.metallic = metallic
		_shared[key] = plain
	return _shared[key]
