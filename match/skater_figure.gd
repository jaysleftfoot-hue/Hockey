class_name SkaterFigure
extends Node3D
## A 3D player: the model in team colours, animated to match what the MatchDirector says they're doing.
## The models come from tools/players.

const SKATER_MODEL := preload("res://assets/players/skater.glb")
const GOALIE_MODEL := preload("res://assets/players/goalie.glb")
const JERSEY_SHADER := preload("res://match/jersey.gdshader")
const GEAR_SHADER := preload("res://match/gear.gdshader")
const GOALIE_GEAR_SHADER := preload("res://match/goalie_gear.gdshader")
const MASK_SHADER := preload("res://match/mask.gdshader")
## Real surfaces for the gear. Each has a picture, the width of one repeat in metres, and how bumpy it is.
const MATERIALS := {
	"leather": [preload("res://assets/players/materials/leather.png"), 0.26, 1.5],
	"nylon": [preload("res://assets/players/materials/nylon.png"), 0.30, 1.0],
	"mesh": [preload("res://assets/players/materials/mesh.png"), 0.15, 1.3],
	"plastic": [preload("res://assets/players/materials/plastic.png"), 0.30, 0.35],
	"rubber": [preload("res://assets/players/materials/rubber.png"), 0.12, 1.2],
}
## What each part is made of.
const MADE_OF := {
	"jersey": "mesh", "sock": "mesh", "pants": "nylon", "base": "nylon", "strap": "nylon", "lace": "nylon",
	"glove": "leather", "glove_trim": "leather", "pad": "leather", "pad_trim": "leather",
	"boot": "plastic", "toe": "plastic", "holder": "plastic", "helmet": "plastic", "fitting": "rubber", "tape": "nylon",
}

const LOOPS: Array[String] = [
	"ready", "sit", "stand", "skate", "sprint", "glide", "lean_left", "lean_right", "cross_left", "cross_right", "backward", "stop", "shuffle_left", "shuffle_right", "cheer", "fist_pump",
	"cruise", "cruise_left", "cruise_right", "stroll", "thighs", "trail", "tap", "tap_right", "pat", "hug", "slump", "shake", "shove", "tired", "lined_up", "draw", "hurt", "bench_tap",
	"relax", "cover", "raise", "battle",
]
## Moods from Stoppage that take the legs as well. The others leave them gliding. Goalies always use their whole body.
const WHOLE_BODY: Array[String] = ["tired", "lined_up", "draw", "hurt", "battle"]
## Moods in which the lower hand is off the stick.
const ONE_HANDED: Array[String] = ["trail", "tap", "tap_right", "pat", "hug", "slump", "shake", "hurt"]
## Moods in which the head does something of its own instead of looking around.
const HEAD_BUSY: Array[String] = ["slump", "shake", "tired", "draw", "cover", "hurt"]
## Players further than this from the puck, and slower than this, stand up and glide while they can.
const EASY_DISTANCE := 5.0
const EASY_SPEED := 6.6
## How long it takes to get over the boards, and how high.
const HOP_TIME := 0.7
const HOP_HEIGHT := 0.95
## Walking pace behind the boards.
const WALK_SPEED := 1.9
const LOWER_BODY: Array[String] = ["pelvis", "thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R"]
## The puck is drawn bigger than a real one so it can be seen from the stands.
const PUCK_RADIUS := 0.06
const PUCK_HEIGHT := 0.036
## Skating speed (m/s) at which the stride animation plays at its normal rate.
const STRIDE_SPEED := 6.5
const STRIDE_GAIN := 0.55
const STRIDE_TIME := 0.32
## What the ice and the air take from a skater, in m/s², at no speed and for each (m/s)² of it.
const ICE_DRAG := 0.06
const AIR_DRAG := 0.0035
## How long the body takes to come round to where he's heading, in seconds.
const TURN_DELAY := 0.16
## Two opponents this close, and slower than this, are fighting for the puck with their bodies.
const BATTLE_ROOM := 1.35
const BATTLE_SPEED := 3.0
## Seconds after a save in which the goalie is still down on the ice, and how far into the clip he's down.
const DOWN_FOR := 0.85
const DOWN_AFTER := 0.18
## Where each skating animation sits: left to right for turning, and up from backwards through standing and gliding to striding.
const SKATING := {
	"backward": Vector2(0, -1), "ready": Vector2(0, 0), "glide": Vector2(0, 1), "skate": Vector2(0, 2),
	"lean_left": Vector2(-1, 1), "lean_right": Vector2(1, 1), "cross_left": Vector2(-1, 2), "cross_right": Vector2(1, 2), "sprint": Vector2(0, 3),
}
const SKATING_TRIANGLES: Array[Array] = [
	["backward", "ready", "lean_left"], ["backward", "ready", "lean_right"], ["ready", "glide", "lean_left"], ["ready", "glide", "lean_right"],
	["glide", "skate", "lean_left"], ["glide", "skate", "lean_right"], ["skate", "cross_left", "lean_left"], ["skate", "cross_right", "lean_right"],
	["skate", "sprint", "cross_left"], ["skate", "sprint", "cross_right"],
]
## Sideways push (m/s²) that takes a full lean, and slowing down that starts and finishes turning the skates sideways to stop.
const FULL_LEAN := 8.0
## In the fall animations, in seconds: on the ice, about to get up, and the end. See tools/players/falls.py.
const FALL_PARTS: Array[float] = [0.6, 1.14, 2.6]
const STOP_FROM := 4.5
const STOP_FULL := 7.5
## Every move that can be started with play(), and how many seconds in the puck is hit, let go or stopped. Cheers have no such moment.
const MOMENTS := {"shoot": 0.35, "wrist": 0.35, "pass": 0.15, "save": 0.17, "glove": 0.17, "blocker": 0.17, "check": 0.28, "cheer": 0.0, "fist_pump": 0.0}
## How long a cheer started with play() lasts, in seconds.
const CHEER_TIME := 2.4
## Shots from further out than this are slap shots.
const SLAP_RANGE := 14.0

## Sent when the pose for this frame is finished, which is after everything has had its _process.
signal posed

## 0 for home, 1 for away.
var side := 0

var _is_goalie := false
var _prints: JerseyPrints
var _team: Team
var _tree: AnimationTree
var _jersey: ShaderMaterial
var _looks: PlayerLooks
var _label: Label3D
var _player: Player
var _moves_seen := 0
## Where the player is on the SKATING map. For goalies x is the shuffle: -1 left, 1 right.
var _motion := Vector2.ZERO
var _cheer := 0.0
## 1 when sitting on the bench or in the box, and 0 when standing there.
var _sit := 0.0
## 1 when off the ice.
var _off := 0.0
var _resting := false
var _is_walking := false
## Time a player sitting still hasn't been animated for yet.
var _owed := 0.0
## Coming on: where from, relative to the skater, and how much of it is left.
var _hop_from := Vector3.ZERO
var _hop_left := 0.0
var _body: MeshInstance3D
var _cheer_left := 0.0
var _stop := 0.0
## 1 when standing up and gliding along, and 0 when bent over and working.
var _easy := 0.0
var _easy_motion := Vector2.ZERO
## The rest turns of joints that need one of their own, for skaters and for goalies.
static var _rests := {}

var _mood := ""
var _mood_share := 0.0
var _mood_layer: AnimationNodeBlend2
var _mood_clip: AnimationNodeAnimation
## A goalie at his post, and nothing for skaters.
var _hug: PostHug
## Seconds played, starting at a different number for everyone so that nobody moves in step.
var _age := 0.0
## How far the head is turned to look at something: across and up, in radians.
var _look := Vector2.ZERO
var _push := 0.0
var _last_vel := Vector2.ZERO
var _accel := Vector2.ZERO
## How fast he's turning, in radians a second.
var _spin := 0.0
## How far the blade is from where the animation has it, in the world.
var _stretch := Vector2.ZERO
## How fast the blade is moving, from where the animation has it. The stick has weight: arms speed it up and slow it down.
var _stretch_vel := Vector2.ZERO
## Strides are pushes: each one gives him about STRIDE_GAIN m/s. They build up as his legs have to make up for what he's gaining and for what
## the ice and the air take, and a stride lasts STRIDE_TIME once it has begun.
var _stride_due := 0.0
var _stride_left := 0.0
## Seconds left of a fight for the puck, so that it doesn't start and stop with every step.
var _battle := 0.0
var _skeleton: Skeleton3D
var _footing: Footing
var _balance: BodyMotion
var _falls_seen := 0
var _fall_clip: AnimationNodeAnimation
## The clips that are swapped to vary shots, saves and celebrations.
var _shot_clip: AnimationNodeAnimation
var _save_clip: AnimationNodeAnimation
## For a save from down on the ice, straight after another one.
var _again_clip: AnimationNodeAnimation
var _last_save := -10.0
var _saves_low := false
var _cheer_clip: AnimationNodeAnimation


## The home team wears its main colour and the away team wears white.
func setup(team: Team, is_home: bool, is_goalie: bool, prints: JerseyPrints) -> void:
	_is_goalie = is_goalie
	_team = team
	_prints = prints
	var model: Node3D = (GOALIE_MODEL if is_goalie else SKATER_MODEL).instantiate()
	# The models face +z but the game treats -z as forward.
	model.rotation.y = PI
	add_child(model)
	var worn := _dress(model, team, is_home)
	_looks = PlayerLooks.new(model, _body, worn, team, is_goalie)
	_build_animation(model)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.2
	_label.font_size = 48
	_label.outline_size = 12
	_label.pixel_size = 0.0055
	_label.modulate.a = 0.85
	add_child(_label)


## Dresses the figure as one player for the whole game.
func become(player: Player) -> void:
	_wear(player)
	_age = float(hash(player.id) % 1000) / 100.0
	_tree.advance(_age)


## How fast he's moving over the ice.
func velocity() -> Vector3:
	return Vector3.ZERO if _resting else Vector3(_last_vel.x, 0, _last_vel.y)


## Shows him without a helmet or mask, which the menus do. Call it after become().
func bare_head(bare := true) -> void:
	_looks.bare_head(bare)


func is_resting() -> bool:
	return _resting


## How high his eyes are right now, above the ice.
func eye_height() -> float:
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("head"))).origin.y + 0.1


## Whether he's on his way to his seat, or getting up from it.
func is_walking() -> bool:
	return _is_walking


func is_seated() -> bool:
	return _sit == 1.0


## Leaves the bench or the box. Someone who was close by comes over the boards or through the gate; at the start of a
## period everyone is simply in place.
func _come_on(skater: MatchDirector.Skater) -> void:
	_resting = false
	_is_walking = false
	_show_shadow(true)
	_footing.active = true
	_moves_seen = skater.move_count
	_falls_seen = skater.falls
	skater.knock = Vector2.ZERO
	_balance.still()
	_last_vel = skater.vel
	_accel = Vector2.ZERO
	_spin = 0.0
	_stretch = Vector2.ZERO
	_footing.reach = Vector3.ZERO
	_battle = 0.0
	_motion = Vector2.ZERO
	_push = 0.0
	_stop = 0.0
	_easy = 0.0
	_mood_share = 0.0
	_cheer = 0.0
	_cheer_left = 0.0
	_hop_left = 0.0
	var gap := position - Vector3(skater.pos.x, 0, skater.pos.y)
	if gap.length() < 5.0:
		_hop_from = gap
		_hop_left = HOP_TIME
		if gap.z < 0.0 and not _is_goalie:
			_tree.set("parameters/hop/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_off = 0.0
		rotation.y = atan2(-skater.facing.x, -skater.facing.y)


## Shows a player who isn't on the ice: walking to `spot` behind the boards, sitting there, or on his feet at the boards.
## `gesture` is "cheer", "bench_tap" for a glove held out over the boards, or nothing.
func rest(spot: Vector3, standing: bool, gesture: String, delta: float, rate: float) -> void:
	var cheering := gesture == "cheer"
	var time := delta * rate
	var side_of_ice := signf(spot.z)
	var wall := MatchDirector.HALF_WIDTH
	if not _resting:
		_resting = true
		_balance.still()
		_hop_left = 0.0
		_motion = Vector2.ZERO
		_label.hide()
		_show_shadow(false)
		_tree.set("parameters/motion/blend_position", 0.0 if _is_goalie else Vector2.ZERO)
		if not _is_goalie:
			_tree.set("parameters/stop/blend_amount", 0.0)
		if position.z * side_of_ice < wall - 2.5:
			# The period is over, so he has had time to get there.
			position = spot
			_sit = 1.0
			_off = 1.0
		else:
			_sit = 0.0
	var aisle := side_of_ice * (wall + Benches.AISLE)
	var target := spot
	var has_arrived := absf(position.x - spot.x) < 0.12
	if position.z * side_of_ice < wall + 0.3:
		# Through the gate first.
		target = Vector3(Benches.box_gate(side).x if side_of_ice > 0.0 else Benches.bench_gate(side, position.x).x, Benches.FLOOR, aisle)
	elif not has_arrived:
		target = Vector3(spot.x, Benches.FLOOR, aisle)
	elif cheering:
		# Clear of the boards, with room for a stick in the air.
		target.z = aisle + side_of_ice * 0.35
	elif standing or gesture != "":
		target.z = aisle
	var from := position
	position = position.move_toward(target, WALK_SPEED * time)
	_is_walking = position != target or not has_arrived
	var wants_seat := has_arrived and not standing and gesture == ""
	_sit = move_toward(_sit, 1.0 if wants_seat else 0.0, time * 2.2)
	_off = move_toward(_off, 1.0, time * 3.0)
	_tree.set("parameters/sit/blend_amount", smoothstep(0.0, 1.0, _off))
	_tree.set("parameters/stand/blend_amount", smoothstep(0.0, 1.0, 1.0 - _sit))
	var look := Vector3(0, 0, -side_of_ice)
	if not has_arrived and absf(position.x - from.x) > absf(position.z - from.z):
		look = position - from
	rotation.y = lerp_angle(rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-10.0 * time))
	if not _is_goalie:
		if gesture != "" and _cheer == 0.0:
			# Both arms up. A fist pump would swing the stick through the boards.
			_cheer_clip.animation = gesture
		_cheer_left = maxf(_cheer_left - time, 0.0)
		_cheer = move_toward(_cheer, 1.0 if gesture == _cheer_clip.animation else 0.0, time * 4.0)
		_tree.set("parameters/cheer/blend_amount", _cheer)
		_footing.grip = 1.0 - _cheer
		_footing.turn = Vector2.ZERO
	# Players sitting still take turns being animated, which saves a lot of work.
	_owed += time
	var is_still := _sit == 1.0 and _off == 1.0 and not _is_walking and _cheer == 0.0
	# The sitting pose needs no help to keep skates and stick in place.
	if _footing.active == is_still:
		_footing.active = not is_still
	if is_still and (Engine.get_process_frames() + get_index()) % 6:
		return
	_tree.advance(_owed)
	_owed = 0.0


func _show_shadow(shown: bool) -> void:
	for mesh: MeshInstance3D in [_body, _looks.head, _looks.pads]:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shown else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func is_goalie() -> bool:
	return _is_goalie


## ahead is how far past the sim's last step to draw, in seconds. rate is the playback speed.
func show_skater(skater: MatchDirector.Skater, sim: MatchDirector, ahead: float, delta: float, rate: float) -> void:
	var time := delta * rate
	if _resting:
		_come_on(skater)
	var spot := skater.seen(ahead)
	position = Vector3(spot.x, 0, spot.y)
	if _hop_left > 0.0:
		_hop_left = maxf(_hop_left - time, 0.0)
		var done := 1.0 - _hop_left / HOP_TIME
		position += _hop_from * (1.0 - smoothstep(0.12, 0.95, done))
		if _hop_from.z < 0.0:
			position.y += sin(pow(done, 0.75) * PI) * HOP_HEIGHT
	_off = move_toward(_off, 0.0, time * 6.0)
	_tree.set("parameters/sit/blend_amount", smoothstep(0.0, 1.0, _off))
	var speed := skater.vel.length()
	_turn_body(skater, speed, time)

	# The sim moves in steps, so its changes of speed are smoothed out over a few of them.
	_accel = _accel.lerp(((skater.vel - skater.was_vel) / MatchDirector.STEP).limit_length(10.0), 1.0 - exp(-12.0 * time))
	_last_vel = skater.vel
	_age += time
	_show_mood("battle" if _is_battling(skater, sim, speed, time) else skater.mood, time)
	if _is_goalie:
		_hug.advance(_tree, skater.post if skater.mood == "" else 0, skater.is_low, time)
		var shift := skater.facing * _hug.ahead(_looks.shape) - skater.facing.orthogonal() * _hug.side * _hug.room(_looks.shape)
		position += Vector3(shift.x, 0, shift.y)
	_look_around(skater, sim, ahead, time)
	if _is_goalie:
		var right := Vector2(cos(rotation.y), -sin(rotation.y))
		_motion.x = move_toward(_motion.x, clampf(skater.vel.dot(right) / 1.2, -1.0, 1.0), time * 6.0)
		_tree.set("parameters/motion/blend_position", _motion.x)
	else:
		_move_legs(skater, sim, speed, time)
		var cheering := skater.side == sim.celebrating and not skater.mood in ["hug", "pat", "tap", "tap_right"]
		if cheering and _cheer == 0.0:
			play("fist_pump" if (skater.player.id + sim.goals[skater.side]) % 2 else "cheer")
		_cheer_left = maxf(_cheer_left - time, 0.0) if skater.mood == "" or cheering else 0.0
		_cheer = move_toward(_cheer, 1.0 if cheering or _cheer_left > 0.0 else 0.0, time * 4.0)
		_tree.set("parameters/cheer/blend_amount", _cheer)
		var free := maxf(_cheer, _mood_share if _mood in ONE_HANDED else 0.0)
		_footing.grip = 1.0 - maxf(free, clampf(_motion.y - 2.0, 0.0, 1.0) * (1.0 - _easy))
		if skater.falls != _falls_seen:
			_falls_seen = skater.falls
			# Knocked over backwards or forwards, whichever way he was sent.
			_fall_clip.animation = "fall_back" if skater.knock.dot(skater.facing) < 0.0 else "fall_front"
			_tree.set("parameters/fall/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		if skater.down > 0.0:
			_footing.grip = 0.0
			_show_fall(skater)
	_keep_balance(skater, sim, speed, time)
	_tree.set("parameters/pace/scale", clampf(speed / STRIDE_SPEED, 0.65, 1.35))
	if skater.move_count != _moves_seen:
		_moves_seen = skater.move_count
		_start_move(skater, sim)
	# Everything runs on match time, so it all holds still while paused and fades keep up at high speeds.
	_tree.advance(time)


## Comes round to where he's going without a jerk, and keeps up with a long turn instead of trailing behind it.
func _turn_body(skater: MatchDirector.Skater, speed: float, time: float) -> void:
	var look := atan2(-skater.facing.x, -skater.facing.y)
	var turning := skater.spin
	if not _is_goalie and skater.down <= 0.0 and speed > 2.0:
		# In a turn the sim's facing trails behind the way the player is going, which would look like skidding.
		var share := smoothstep(0.45, 0.8, skater.vel.dot(skater.facing) / speed) * smoothstep(2.0, 3.5, speed)
		look = lerp_angle(look, atan2(-skater.vel.x, -skater.vel.y), share)
		turning = lerpf(turning, skater.vel.cross(_accel) / (speed * speed), share)
	var target := rotation.y + angle_difference(rotation.y, look) - clampf(turning, -2.5, 2.5) * TURN_DELAY
	var moved := Broadcast._ease(rotation.y, _spin, target, TURN_DELAY, time)
	rotation.y = moved[0]
	_spin = moved[1]


## Where the fall animation should be. It goes down at its own pace, holds him on the ice while he slides and lies there,
## and gets him up in the time his balance takes.
func _show_fall(skater: MatchDirector.Skater) -> void:
	if skater.down_for <= 0.0:
		return
	var gone := skater.down_for - skater.down
	var length := FALL_PARTS[2]
	var at := 0.0
	if gone < Contact.GOING_DOWN:
		at = gone / Contact.GOING_DOWN * FALL_PARTS[0]
	elif skater.down > skater.up_for:
		var lying := maxf(skater.down_for - Contact.GOING_DOWN - skater.up_for, 0.01)
		at = lerpf(FALL_PARTS[0], FALL_PARTS[1], clampf((gone - Contact.GOING_DOWN) / lying, 0.0, 1.0))
	else:
		at = lerpf(FALL_PARTS[1], length, 1.0 - skater.down / maxf(skater.up_for, 0.01))
	_tree.set("parameters/fall_seek/seek_request", at)


## Whether he's shoulder to shoulder with an opponent over the puck, slow enough to dig in.
func _is_battling(skater: MatchDirector.Skater, sim: MatchDirector, speed: float, time: float) -> bool:
	if _is_goalie or skater.down > 0.0 or skater.leaving or sim.phase != MatchDirector.Phase.PLAY:
		_battle = 0.0
		return false
	_battle -= time
	if speed < BATTLE_SPEED and skater.pos.distance_squared_to(sim.puck) < 4.0:
		for other in sim.skaters:
			if other.side != skater.side and other.role != "G" and other.down <= 0.0 and other.pos.distance_squared_to(skater.pos) < BATTLE_ROOM * BATTLE_ROOM:
				_battle = 0.5
				break
	return _battle > 0.0


## Leans into turns and stops, gives way when he's hit, and puts his shoulder into whoever he's fighting for the puck.
func _keep_balance(skater: MatchDirector.Skater, sim: MatchDirector, speed: float, time: float) -> void:
	_balance.hit(skater.knock * (0.35 if _is_goalie else 1.0))
	skater.knock = Vector2.ZERO
	# What his edges are about to do, not what they did: he has to lean before the turn can pull him round.
	_balance.accel = Vector2.ZERO if _is_goalie or skater.leaving and _hop_left > 0.0 else _accel.lerp(skater.accel.limit_length(10.0), 0.6)
	_balance.way = skater.vel / speed if speed > 0.5 else skater.facing
	_balance.shown = _motion.x * (1.0 - _easy) + _easy_motion.x * 0.5 * _easy
	_balance.hips = lerpf(_balance.hips, _hips_for(skater, speed), 1.0 - exp(-9.0 * time))
	_balance.press = Vector2.ZERO
	if sim.phase == MatchDirector.Phase.PLAY and not _is_goalie:
		for other in sim.skaters:
			var gap := other.pos - skater.pos
			if other.side != skater.side and absf(gap.x) < 1.4 and absf(gap.y) < 1.4 and other.role != "G":
				_balance.press += gap.normalized() * clampf((1.4 - gap.length()) / 0.4, 0.0, 1.0)
		_balance.press = _balance.press.limit_length(1.0)
	_balance.advance(time, clampf((speed - 0.8) / 2.0, 0.0, 1.0) if skater.down <= 0.0 else 0.0, _is_in_picture())


## How far his skates should turn from where he faces to run along the ice. Forwards and backwards are both fine, and beyond
## about sixty degrees he really does skid.
func _hips_for(skater: MatchDirector.Skater, speed: float) -> float:
	if _is_goalie or speed < 0.8 or skater.down > 0.0:
		return 0.0
	var off := angle_difference(rotation.y, atan2(-skater.vel.x, -skater.vel.y))
	if absf(off) > PI / 2.0:
		off -= signf(off) * PI
	return clampf(off, -BodyMotion.MOST_HIPS, BodyMotion.MOST_HIPS) * smoothstep(1.5, 1.05, absf(off)) * (1.0 - _stop) * smoothstep(0.8, 1.8, speed)


func _is_in_picture() -> bool:
	var camera := get_viewport().get_camera_3d()
	var chest := global_position + Vector3.UP
	var ahead := -camera.global_basis.z
	# Someone at the edge still shows an arm or a stick.
	var middle := camera.global_position + ahead * ahead.dot(chest - camera.global_position)
	return camera.is_position_in_frustum(chest.move_toward(middle, 1.8))


## Fades from one mood to the next, standing plainly in between.
func _show_mood(mood: String, time: float) -> void:
	if mood == "easy":
		mood = ""
	if mood != _mood:
		_mood_share = move_toward(_mood_share, 0.0, time * 5.0)
		if _mood_share == 0.0:
			_mood = mood
			if mood != "":
				_mood_clip.animation = mood
				_mood_layer.filter_enabled = not _is_goalie and not mood in WHOLE_BODY
	else:
		_mood_share = move_toward(_mood_share, 1.0 if mood != "" else 0.0, time * 4.0)
	_tree.set("parameters/mood/blend_amount", smoothstep(0.0, 1.0, _mood_share))


## Turns the head towards the puck, or whatever has his attention while play is stopped.
func _look_around(skater: MatchDirector.Skater, sim: MatchDirector, ahead: float, time: float) -> void:
	var target := Vector2.ZERO
	var spot := skater.gaze
	if sim.phase == MatchDirector.Phase.PLAY:
		spot = sim.puck_seen(ahead)
		if skater.sees.is_finite():
			spot = Vector3(skater.sees.x, spot.y, skater.sees.y)
	var carries := skater == sim.carrier and not _is_goalie
	if carries and sim.phase == MatchDirector.Phase.PLAY:
		# Down at the puck now and then, but mostly up: at whoever gets the pass, or else at the net.
		var to_mate := sim.pass_way() if sim.lets_go_in() < 0.9 else Vector2.ZERO
		if to_mate != Vector2.ZERO:
			spot = Vector3(skater.pos.x + to_mate.x * 8.0, 1.2, skater.pos.y + to_mate.y * 8.0)
		elif sin(_age * 2.3) > -0.4:
			spot = Vector3(sim.attack_direction(skater.side) * MatchDirector.GOAL_LINE, 1.0, 0.0)
		else:
			spot = Vector3.INF
	if spot.is_finite() and (carries or skater != sim.carrier) and skater.down <= 0.0 and not _mood in HEAD_BUSY:
		var way := to_local(spot) - Vector3(0, 1.7, 0)
		var across := atan2(-way.x, -way.z)
		# Nobody can see behind himself.
		var turned := _hug.turned() if _is_goalie else 0.0
		if absf(across - turned) < 2.2 and way.length() > 0.6:
			target = Vector2(clampf(across - turned, -1.15, 1.15), clampf(atan2(way.y, Vector2(way.x, way.z).length()) + 0.12, -0.45, 0.4))
	_look = _look.lerp(target, 1.0 - exp(-5.0 * time))
	_footing.turn = _look


## Picks the skating animation from how the player is moving, speeding up and turning.
func _move_legs(skater: MatchDirector.Skater, sim: MatchDirector, speed: float, time: float) -> void:
	var way := skater.vel / maxf(speed, 0.1)
	var gaining := _accel.dot(way)
	var stopped := sim.phase != MatchDirector.Phase.PLAY
	var works: bool = skater == sim.carrier or skater.pos.distance_to(sim.puck) < EASY_DISTANCE or speed > EASY_SPEED or absf(gaining) > 2.0
	# A stride only when his legs really have to push: to speed up, or to make up for what the ice and the air took.
	var needed := gaining + ICE_DRAG + AIR_DRAG * speed * speed if speed > 0.8 else 0.0
	_stride_due += maxf(needed, 0.0) * time / STRIDE_GAIN
	if _stride_left <= 0.0 and _stride_due >= 1.0:
		_stride_due = minf(_stride_due - 1.0, 1.0)
		_stride_left = STRIDE_TIME
	_stride_left -= time
	if needed < -1.0:
		_stride_due = 0.0
	var in_step := _stride_left > 0.0
	# Players stride while speeding up or holding speed, and glide while slowing down.
	var rest := 0.0
	if skater == sim.carrier:
		# With the puck he keeps his feet under him: never quite still in a glide.
		rest = 0.3
	_push = move_toward(_push, 1.0 if speed > 1.0 and gaining > -1.5 and (in_step or gaining > 1.2 or speed > 7.4) else rest, time * 2.5)
	var lined_up := stopped and skater.mood == ""
	_easy = move_toward(_easy, 0.0 if lined_up or (works and not stopped) else (0.35 if speed > 7.0 else 1.0), time * (2.2 if stopped or not works else 5.0))
	_tree.set("parameters/easy/blend_amount", smoothstep(0.0, 1.0, _easy))
	var pushes := speed > 0.8 and (gaining > 1.0 or (in_step and gaining > -0.6 and speed > 1.6))
	_easy_motion.x = move_toward(_easy_motion.x, clampf(way.cross(_accel) / 4.0, -1.0, 1.0) * clampf(speed - 0.8, 0.0, 1.0), time * 2.5)
	_easy_motion.y = move_toward(_easy_motion.y, 1.0 if pushes else 0.0, time * 2.5)
	_tree.set("parameters/cruise/blend_position", _easy_motion)
	_tree.set("parameters/easy_pace/scale", clampf(speed / 4.0, 0.75, 1.3))
	var races: bool = skater != sim.carrier and speed > 6.4 and gaining > -0.5 and skater.pos.distance_to(sim.puck) > 2.5 and not stopped
	var target := Vector2(0, clampf((speed - 0.3) / 0.6, 0.0, 1.0))
	if way.dot(skater.facing) < -0.4:
		target.y = -target.y
	else:
		target.y += _push * clampf((speed - 1.0) / 1.5, 0.0, 1.0) + (1.0 if races and _push == 1.0 else 0.0)
		target.x = clampf(way.cross(_accel) / FULL_LEAN, -1.0, 1.0) * clampf(speed - 1.5, 0.0, 1.0)
	_motion = _motion.move_toward(target, time * 5.0)
	_tree.set("parameters/motion/blend_position", _motion)
	var stopping := clampf((-gaining - STOP_FROM) / (STOP_FULL - STOP_FROM), 0.0, 1.0) if speed > 1.2 and target.y > 0.0 else 0.0
	_stop = move_toward(_stop, stopping, time * 6.0)
	_tree.set("parameters/stop/blend_amount", _stop)


## Starts one of the MOMENTS by name, over whatever the player is doing. "save", "glove" and "blocker" are for goalies and the rest for skaters.
func play(move: String) -> void:
	var slot := move
	match move:
		"shoot", "wrist":
			_shot_clip.animation = move
			slot = "shoot"
		"save", "glove", "blocker":
			# Still down from the last one: he reaches from where he is, without standing up first.
			var is_down := _age - _last_save < DOWN_FOR
			_saves_low = is_down and not _saves_low
			_last_save = _age
			slot = "again" if _saves_low else "save"
			var clip := _again_clip if _saves_low else _save_clip
			clip.animation = move
			clip.start_offset = DOWN_AFTER if is_down else 0.0
		"cheer", "fist_pump":
			_cheer_clip.animation = move
			_cheer_left = CHEER_TIME
			return
	_tree.set("parameters/%s/request" % slot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _start_move(skater: MatchDirector.Skater, sim: MatchDirector) -> void:
	if _is_goalie and _hug.share > 0.5:
		# At the post he already covers everything that is left.
		return
	if skater.move == "shoot":
		var net := Vector2(sim.attack_direction(skater.side) * MatchDirector.GOAL_LINE, 0)
		play("shoot" if skater.pos.distance_to(net) > SLAP_RANGE else "wrist")
	else:
		play(skater.move)


## Numbers float over players in the wide view and disappear in close-ups.
func show_number(shown: bool) -> void:
	_label.visible = shown and not _resting


## Sends the blade this far, in the world, from where the animation has it, and lifts it a little.
func stretch(by: Vector2, lift: float, time: float, speed := PuckHandling.STRETCH_SPEED) -> void:
	if by == Vector2.ZERO and _stretch == Vector2.ZERO:
		_footing.lift = 0.0
		return
	# A spring for his arms and a damper for the stick's weight, as fast as `speed` allows at most.
	var firm := clampf(speed * 4.0, 10.0, 60.0)
	var left := time
	while left > 0.0:
		var part := minf(left, 0.008)
		left -= part
		_stretch_vel += ((by - _stretch) * firm * firm - _stretch_vel * 2.0 * firm) * part
		_stretch_vel = _stretch_vel.limit_length(maxf(speed, 3.0) * 1.3)
		_stretch += _stretch_vel * part
	if _stretch.distance_to(by) < 0.002 and _stretch_vel.length() < 0.05:
		_stretch = by
		_stretch_vel = Vector2.ZERO
	var local := _skeleton.global_basis.orthonormalized().inverse() * Vector3(_stretch.x, 0, _stretch.y)
	_footing.reach = Vector3(local.x, 0, local.z)
	_footing.lift = lift


func stretched() -> Vector2:
	return _stretch


## Where the blade really is, stretched or not: the middle of a puck against its forehand.
func blade_spot() -> Vector3:
	return _skeleton.global_transform * _footing.held


## Points from the blade to its forehand side, on the ice.
func forehand() -> Vector2:
	var way := _skeleton.global_basis * _footing.face
	return Vector2(way.x, way.z).normalized()


func turning() -> float:
	return _spin


## Where a puck this player is carrying goes: on the ice against the forehand of the blade.
func puck_spot() -> Vector3:
	var spot := _skeleton.global_transform * _footing.carry
	spot.y = 0.0
	return spot


func _wear(player: Player) -> void:
	_player = player
	_label.text = str(player.number)
	_jersey.set_shader_parameter("back_print", _prints.back_for(player, _team))
	_looks.wear(player)
	_footing.lengthen(_looks.shape.stick)


# --- Uniform ---

## Returns the materials it made, by part.
func _dress(model: Node3D, team: Team, is_home: bool) -> Dictionary:
	var white := Color(0.86, 0.87, 0.89)
	var main := team.primary if is_home else white
	var accent := team.secondary if is_home else team.primary
	# Lettering and stripes need to stand out from the jersey.
	if absf(accent.get_luminance() - main.get_luminance()) < 0.18:
		accent = white if main.get_luminance() < 0.5 else Color(0.08, 0.08, 0.1)
	var stripe := white if is_home else team.secondary
	if is_home and absf(stripe.get_luminance() - main.get_luminance()) < 0.18:
		stripe = team.secondary
	var dark := team.primary.darkened(0.55)

	_jersey = ShaderMaterial.new()
	_jersey.shader = JERSEY_SHADER
	_jersey.set_shader_parameter("base_color", main)
	_jersey.set_shader_parameter("stripe_color", stripe)
	_jersey.set_shader_parameter("edge_color", accent)
	_jersey.set_shader_parameter("print_color", accent)
	_jersey.set_shader_parameter("crest", _prints.crest_for(team))
	_jersey.set_shader_parameter("style", Team.JERSEYS.find(team.jersey))
	_jersey.set_shader_parameter("grain", Rink.grain())
	_jersey.set_shader_parameter("outline_color", _outline_for(accent, main, stripe))
	TeamArt.paint_jersey(_jersey, team, is_home)
	var mask := ShaderMaterial.new()
	mask.shader = MASK_SHADER
	mask.set_shader_parameter("grain", Rink.grain())
	mask.set_shader_parameter("crest", _prints.crest_for(team))
	mask.set_shader_parameter("base_color", team.primary)
	mask.set_shader_parameter("accent_color", team.secondary)
	TeamArt.paint_mask(mask, team)
	var sock := _gear(main, 0.9, 0.0, 0.006)
	sock.set_shader_parameter("triple_stripe", team.jersey == "stripes")
	sock.set_shader_parameter("stripe", Vector2(0.30, 0.44))
	sock.set_shader_parameter("stripe_color", stripe)
	sock.set_shader_parameter("edge_color", accent)
	var helmet := _gear(main, 0.35)
	helmet.set_shader_parameter("gloss", 0.8)
	var pants := _gear(dark, 0.6, 0.0, 0.004)
	pants.set_shader_parameter("seams", true)
	pants.set_shader_parameter("thread_color", dark.lightened(0.25))
	# Skates and sticks are mostly black, so their artwork uses whichever team colour shows up on it.
	var bright := team.primary if team.primary.get_luminance() > 0.08 else team.secondary
	var shaft := _decorated(6 if _is_goalie else 5, bright, Color(0.085, 0.085, 0.092), 0.25)
	shaft.set_shader_parameter("gloss", 0.6)
	# Both have white grips. The home team tapes its blades black and the away team white.
	var cloth := Color(0.80, 0.80, 0.77)
	var tape := _decorated(7, Color(0.085, 0.085, 0.088) if is_home and not _is_goalie else cloth, cloth, 0.95)
	if _is_goalie:
		shaft.set_shader_parameter("blade_tilt", deg_to_rad(19))
		tape.set_shader_parameter("blade_tilt", deg_to_rad(19))
	var visor := StandardMaterial3D.new()
	visor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor.albedo_color = Color(0.85, 0.9, 0.95, 0.05)
	visor.roughness = 0.05
	visor.metallic_specular = 0.9

	var pad := ShaderMaterial.new()
	pad.shader = GOALIE_GEAR_SHADER
	pad.set_shader_parameter("grain", Rink.grain())
	pad.set_shader_parameter("color", white)
	pad.set_shader_parameter("edge_color", team.secondary)

	var boot := _decorated(1, bright, Color(0.105, 0.107, 0.118), 0.35)
	boot.set_shader_parameter("gloss", 0.7)
	var trim := _decorated(2, bright, Color(0.032, 0.032, 0.035), 0.42)
	trim.set_shader_parameter("gloss", 0.35)

	var materials := {
		"mask": mask, "strap": _gear(Color(0.80, 0.73, 0.58), 0.95, 0.0, 0.003),
		"jersey": _jersey, "sock": sock, "visor": visor,
		"pants": pants, "helmet": helmet, "base": _gear(Color(0.02, 0.02, 0.022), 0.8, 0.0, 0.004),
		"glove": _gear(dark.lightened(0.05), 0.5, 0.0, 0.004), "glove_trim": _gear(accent, 0.5, 0.0, 0.004),
		"boot": boot, "toe": trim,
		"holder": _decorated(3, bright, Color(0.88, 0.88, 0.88), 0.35), "steel": _decorated(4, bright, Color(0.75, 0.77, 0.8), 0.25, 0.9),
		"lace": _gear(Color(0.85, 0.85, 0.82), 0.9), "fitting": _gear(Color(0.03, 0.03, 0.03), 0.6),
		"stick": shaft, "tape": tape,
		"pad": pad, "pad_trim": _gear(team.primary, 0.55),
	}
	for part: String in MADE_OF:
		var made: Array = MATERIALS[MADE_OF[part]]
		materials[part].set_shader_parameter("surface", made[0])
		materials[part].set_shader_parameter("surface_size", made[1])
		materials[part].set_shader_parameter("surface_strength", made[2])
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	_body = body
	for surface in body.mesh.get_surface_count():
		body.set_surface_override_material(surface, materials[body.mesh.surface_get_material(surface).resource_name])
	return materials


## Number outlines use the stripe colour unless it would vanish against the number or the jersey.
func _outline_for(number: Color, jersey: Color, stripe: Color) -> Color:
	for option: Color in [stripe, Color(0.93, 0.94, 0.95), Color(0.03, 0.03, 0.04)]:
		if absf(option.get_luminance() - number.get_luminance()) > 0.18 and absf(option.get_luminance() - jersey.get_luminance()) > 0.18:
			return option
	return jersey


func _gear(color: Color, roughness: float, metallic := 0.0, relief := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = GEAR_SHADER
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("roughness", roughness)
	material.set_shader_parameter("metallic", metallic)
	material.set_shader_parameter("relief", relief)
	material.set_shader_parameter("grain", Rink.grain())
	return material


## A skate or stick part. artwork is the design drawn by skates_sticks.gdshaderinc.
func _decorated(artwork: int, accent: Color, color: Color, roughness: float, metallic := 0.0) -> ShaderMaterial:
	var material := _gear(color, roughness, metallic)
	material.set_shader_parameter("artwork", artwork)
	material.set_shader_parameter("stripe_color", accent)
	return material


# --- Animation ---

func _build_animation(model: Node3D) -> void:
	var animations: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for loop in LOOPS:
		if animations.has_animation(loop):
			animations.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_footing = Footing.new(_skeleton, _is_goalie)
	_balance = BodyMotion.new(_skeleton, _footing)
	_skeleton.add_child(_balance)
	_skeleton.add_child(_footing)
	_rest_ready(_skeleton, animations, "goalie" if _is_goalie else "skater")
	_footing.modification_processed.connect(posed.emit)

	var graph := AnimationNodeBlendTree.new()
	graph.add_node("motion", _shuffling() if _is_goalie else _skating())
	graph.add_node("pace", AnimationNodeTimeScale.new())
	graph.connect_node("pace", 0, "motion")
	var last := "pace"
	if _is_goalie:
		_hug = PostHug.new()
		last = _hug.add_to(graph, last)
		_mood_clip = _clip("relax")
		last = _add_blend(graph, animations, "mood", _mood_clip, last, false)
		_mood_layer = graph.get_node("mood")
		last = _add_off_ice(graph, last)
		_save_clip = _clip("save")
		last = _add_move(graph, animations, "save", _save_clip, last, false)
		_again_clip = _clip("save")
		last = _add_move(graph, animations, "again", _again_clip, last, false)
		for clip: AnimationNodeAnimation in [_save_clip, _again_clip]:
			clip.use_custom_timeline = true
			clip.stretch_time_scale = false
			clip.timeline_length = animations.get_animation("save").length
	else:
		last = _add_blend(graph, animations, "stop", _clip("stop"), last, false)
		graph.add_node("cruise", _cruising())
		graph.add_node("easy_pace", AnimationNodeTimeScale.new())
		graph.connect_node("easy_pace", 0, "cruise")
		graph.add_node("easy", AnimationNodeBlend2.new())
		graph.connect_node("easy", 0, last)
		graph.connect_node("easy", 1, "easy_pace")
		_mood_clip = _clip("trail")
		last = _add_blend(graph, animations, "mood", _mood_clip, "easy", true)
		_mood_layer = graph.get_node("mood")
		last = _add_off_ice(graph, last)
		_shot_clip = _clip("wrist")
		last = _add_move(graph, animations, "pass", _clip("pass"), last, true)
		last = _add_move(graph, animations, "shoot", _shot_clip, last, false)
		last = _add_move(graph, animations, "check", _clip("check"), last, false)
		_cheer_clip = _clip("cheer")
		last = _add_blend(graph, animations, "cheer", _cheer_clip, last, true)
		last = _add_move(graph, animations, "hop", _clip("hop"), last, false)
		_fall_clip = _clip("fall_back")
		last = _add_move(graph, animations, "fall", _fall_clip, last, false)
		# The fall is played at the pace of what really happens to him: see _show_fall().
		graph.disconnect_node("fall", 1)
		graph.add_node("fall_seek", AnimationNodeTimeSeek.new())
		graph.connect_node("fall_seek", 0, "fall_clip")
		graph.connect_node("fall", 1, "fall_seek")
	graph.connect_node("output", 0, last)

	_tree = AnimationTree.new()
	_tree.tree_root = graph
	model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(animations)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


## Godot mixes animations by how far each joint has turned from its rest pose, so this rests the skeleton in the ready stance.
## In the pose it was modelled in, some joints turn about halfway round, go opposite ways there and fling the stick into the air.
func _rest_ready(skeleton: Skeleton3D, animations: AnimationPlayer, model: String) -> void:
	var stance := animations.get_animation("ready")
	if not _rests.has(model):
		_rests[model] = _middle_turns(animations, stance)
	var turns: Dictionary = _rests[model]
	for track in stance.get_track_count():
		var bone := skeleton.find_bone(stance.track_get_path(track).get_concatenated_subnames())
		var rest := skeleton.get_bone_rest(bone)
		if stance.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			rest.basis = Basis(turns.get(stance.track_get_path(track), stance.rotation_track_interpolate(track, 0.0)))
		elif stance.track_get_type(track) == Animation.TYPE_POSITION_3D:
			rest.origin = stance.position_track_interpolate(track, 0.0)
		skeleton.set_bone_rest(bone, rest)


## A few joints still turn nearly halfway round from the ready stance in some animation, such as an arm at a faceoff.
## Those rest in between instead, as close to all of them as they can.
static func _middle_turns(animations: AnimationPlayer, stance: Animation) -> Dictionary:
	var turns := {}
	for track in stance.get_track_count():
		if stance.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := stance.track_get_path(track)
		var ready := stance.rotation_track_interpolate(track, 0.0)
		var seen: Array[Quaternion] = [ready]
		var furthest := 0.0
		for clip in animations.get_animation_list():
			var animation := animations.get_animation(clip)
			var same := animation.find_track(path, Animation.TYPE_ROTATION_3D)
			for i in 13 if same >= 0 else 0:
				seen.append(animation.rotation_track_interpolate(same, animation.length * i / 12.0))
				furthest = maxf(furthest, ready.angle_to(seen[-1]))
		if furthest < 2.0:
			continue
		# Moves towards whichever is furthest away, in ever smaller steps.
		var middle := ready
		for i in 80:
			var far := middle
			for turn in seen:
				if turn.angle_to(middle) > far.angle_to(middle):
					far = turn
			middle = middle.slerp(far, 1.0 / (i + 2.0)).normalized()
		turns[path] = middle
	return turns


func _skating() -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-1, -1)
	space.max_space = Vector2(1, 3)
	space.auto_triangles = false
	# Everything keeps time together, so strides and crossovers mix on the same step.
	space.sync = true
	for animation: String in SKATING:
		space.add_blend_point(_clip(animation), SKATING[animation], -1, animation)
	var order := SKATING.keys()
	for corners in SKATING_TRIANGLES:
		space.add_triangle(order.find(corners[0]), order.find(corners[1]), order.find(corners[2]))
	return space


## Gliding upright, straight or in a curve, with a lazy push now and then.
func _cruising() -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-1, 0)
	space.max_space = Vector2(1, 1)
	space.auto_triangles = false
	space.sync = true
	space.add_blend_point(_clip("cruise_left"), Vector2(-1, 0), -1, "left")
	space.add_blend_point(_clip("cruise"), Vector2(0, 0), -1, "straight")
	space.add_blend_point(_clip("cruise_right"), Vector2(1, 0), -1, "right")
	space.add_blend_point(_clip("stroll"), Vector2(0, 1), -1, "push")
	space.add_triangle(0, 1, 3)
	space.add_triangle(1, 2, 3)
	return space


func _shuffling() -> AnimationNodeBlendSpace1D:
	var space := AnimationNodeBlendSpace1D.new()
	space.add_blend_point(_clip("shuffle_left"), -1.0, -1, "left")
	space.add_blend_point(_clip("ready"), 0.0, -1, "still")
	space.add_blend_point(_clip("shuffle_right"), 1.0, -1, "right")
	return space


## Sitting or standing on the bench, faded in over the skating.
func _add_off_ice(graph: AnimationNodeBlendTree, below: String) -> String:
	graph.add_node("sit_clip", _clip("sit"))
	graph.add_node("stand_clip", _clip("stand"))
	graph.add_node("stand", AnimationNodeBlend2.new())
	graph.connect_node("stand", 0, "sit_clip")
	graph.connect_node("stand", 1, "stand_clip")
	graph.add_node("sit", AnimationNodeBlend2.new())
	graph.connect_node("sit", 0, below)
	graph.connect_node("sit", 1, "stand")
	return "sit"


## Adds an animation that can be faded in over the graph so far.
func _add_blend(graph: AnimationNodeBlendTree, animations: AnimationPlayer, move: String, clip: AnimationNodeAnimation, below: String, upper_body: bool) -> String:
	var blend := AnimationNodeBlend2.new()
	if upper_body:
		_spare_legs(blend, animations.get_animation(clip.animation))
	graph.add_node(move + "_clip", clip)
	graph.add_node(move, blend)
	graph.connect_node(move, 0, below)
	graph.connect_node(move, 1, move + "_clip")
	return move


## Adds a one-off move on top of the graph so far.
func _add_move(graph: AnimationNodeBlendTree, animations: AnimationPlayer, move: String, clip: AnimationNodeAnimation, below: String, upper_body: bool) -> String:
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.1
	shot.fadeout_time = 0.25
	if upper_body:
		_spare_legs(shot, animations.get_animation(clip.animation))
	graph.add_node(move + "_clip", clip)
	graph.add_node(move, shot)
	graph.connect_node(move, 0, below)
	graph.connect_node(move, 1, move + "_clip")
	return move


## Makes a move only use the upper body, leaving the legs skating.
func _spare_legs(node: AnimationNode, clip: Animation) -> void:
	node.filter_enabled = true
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if not path.get_concatenated_subnames() in LOWER_BODY:
			node.set_filter_path(path, true)


func _clip(animation: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = animation
	return node


## Halfway between two animations the skates and stick can end up in the ice, and the lower hand off the stick.
## This puts them back, bending the knee or elbow to suit.
class Footing extends SkeletonModifier3D:
	## The corners of the steel, and the end of the shaft and the lower edge of the blade, in the models' rest pose.
	const STEEL: Array[Vector3] = [Vector3(0.125, 0.007, 0.190), Vector3(0.125, 0.0, 0.160), Vector3(0.125, 0.0, -0.075), Vector3(0.125, 0.006, -0.098)]
	const BLADE: Array[Vector3] = [Vector3(0, -0.995, 0.928), Vector3(-0.003, -0.995, 1.073), Vector3(-0.018, -0.986, 1.178)]
	## The middle of a puck held against the forehand, clear of the deepest part of the curve by about a centimetre.
	const ON_BLADE := Vector3(-PUCK_RADIUS - 0.023, -0.995, 1.088)
	const ON_GOALIE_BLADE := Vector3(-PUCK_RADIUS - 0.021, -0.950, 1.070)
	## A blade higher than this has left the puck behind.
	const LIFTED := 0.06
	## How much of a reach the chest turns along with, how far at most, in radians, how far it leans after it, in radians
	## for each metre and at most, and how quickly it follows the hands.
	const ALONG := 0.55
	const MOST_ALONG := 0.4
	const DIP := 0.22
	const MOST_DIP := 0.13
	const BODY_PACE := 10.0
	## From the wrist to the middle of the fist, as in rig.py.
	const FIST := 0.10

	## How firmly the lower hand holds the stick. Goalies and players who are cheering have that hand free.
	var grip := 0.0
	## How far to turn the head from where the animation has it: across and up, in radians.
	var turn := Vector2.ZERO
	## Where the puck is carried, in the skeleton's space. It stays put while the blade is up for a slap shot.
	var carry := Vector3.ZERO
	## How far to move the blade from where the animation has it, and how high to lift it, in the skeleton's space.
	var reach := Vector3.ZERO
	var lift := 0.0
	## Where a puck on the blade is after that, and which way the forehand faces.
	var held := Vector3.ZERO
	var face := Vector3.LEFT

	## The thigh, shin and foot on each side.
	var legs: Array[PackedInt32Array] = []
	var _arm: PackedInt32Array
	var _top_arm: PackedInt32Array
	var _stick := -1
	var _neck := -1
	var _head := -1
	var _spine := -1
	var _chest := -1
	## The reach as far as his upper body has followed it.
	var _followed := Vector3.ZERO
	var _steel: Array[PackedVector3Array] = []
	var _blade := PackedVector3Array()
	var _on_blade := Vector3.ZERO
	var _middle := Vector3.ZERO
	## From the stick as it was modelled to its bone.
	var _bind: Transform3D

	var _is_goalie := false

	func _init(skeleton: Skeleton3D, is_goalie: bool) -> void:
		_is_goalie = is_goalie
		for side: String in ["_L", "_R"]:
			legs.append(PackedInt32Array([skeleton.find_bone("thigh" + side), skeleton.find_bone("shin" + side), skeleton.find_bone("foot" + side)]))
			var mirror := Vector3(1 if side == "_L" else -1, 1, 1)
			_steel.append(_on_bone(skeleton, legs[-1][2], STEEL.map(func(p: Vector3) -> Vector3: return p * mirror)))
		_arm = PackedInt32Array([skeleton.find_bone("upper_arm_L"), skeleton.find_bone("forearm_L"), skeleton.find_bone("hand_L")])
		_top_arm = PackedInt32Array([skeleton.find_bone("upper_arm_R"), skeleton.find_bone("forearm_R"), skeleton.find_bone("hand_R")])
		_stick = skeleton.find_bone("stick")
		_neck = skeleton.find_bone("neck")
		_head = skeleton.find_bone("head")
		_spine = skeleton.find_bone("spine")
		_chest = skeleton.find_bone("chest")
		_bind = skeleton.get_bone_global_rest(_stick).affine_inverse()
		lengthen(0.0)

	## Sets how much longer than the model's the stick is.
	func lengthen(by: float) -> void:
		var longer := _bind * Transform3D(Basis(), BodyShape.SHAFT * by)
		# A goalie's blade meets the shaft at another angle, so only its heel is watched.
		_blade = longer * PackedVector3Array(BLADE.slice(0, 1) if _is_goalie else BLADE)
		_on_blade = longer * (ON_GOALIE_BLADE if _is_goalie else ON_BLADE)
		_middle = longer * Vector3(0, ON_BLADE.y, ON_BLADE.z)

	func _on_bone(skeleton: Skeleton3D, bone: int, points: Array) -> PackedVector3Array:
		return skeleton.get_bone_global_rest(bone).affine_inverse() * PackedVector3Array(points)

	func _process_modification_with_delta(delta: float) -> void:
		var skeleton := get_skeleton()
		for i in 2:
			var foot := skeleton.get_bone_global_pose(legs[i][2])
			var sunk := -_lowest(foot, _steel[i])
			if sunk > 0.002:
				move_end(skeleton, legs[i], foot, Vector3(0, sunk, 0))
		var stick := skeleton.get_bone_global_pose(_stick)
		if blade_height(stick) < 0.0:
			stick = lay_stick(skeleton, 0.0)
		var spot := stick * _on_blade
		if spot.y < LIFTED:
			carry = spot
		var further := reach
		var high := maxf(blade_height(stick), lift)
		_followed = _followed.lerp(reach, 1.0 - exp(-BODY_PACE * delta))
		if _followed.length_squared() > 0.0001:
			_go_along(skeleton, spot)
			stick = skeleton.get_bone_global_pose(_stick)
			# His body has done part of it, and the arms do the rest.
			further += spot - stick * _on_blade
			further.y = 0.0
		if further.length_squared() > 0.00001:
			stick = _reach_out(skeleton, stick, further, high)
			spot = stick * _on_blade
		held = spot if spot.y < LIFTED * 2.0 else carry
		face = spot - stick * _middle
		if grip > 0.0:
			var hand := skeleton.get_bone_global_pose(_arm[2])
			var fist := hand * Vector3(0, FIST, 0) - stick.origin
			var along := (stick * _blade[0] - stick.origin).normalized()
			move_end(skeleton, _arm, hand, (along * fist.dot(along) - fist) * grip)
		if turn.length_squared() > 0.0001:
			# The neck does part of the turning.
			var neck := skeleton.get_bone_global_pose(_neck)
			neck.basis = Basis(Vector3.UP, turn.x * 0.35) * neck.basis
			skeleton.set_bone_global_pose(_neck, neck)
			var head := skeleton.get_bone_global_pose(_head)
			head.basis = Basis(Vector3.UP, turn.x * 0.65) * head.basis
			var side_axis := Vector3(cos(turn.x), 0, -sin(turn.x))
			head.basis = Basis(side_axis, -turn.y) * head.basis
			skeleton.set_bone_global_pose(_head, head)

	## Turns and leans the upper body after the stick, a little behind the hands. His eyes stay where they were.
	func _go_along(skeleton: Skeleton3D, blade: Vector3) -> void:
		var from := blade - skeleton.get_bone_global_pose(_spine).origin
		from.y = 0.0
		var twist := clampf(from.signed_angle_to(from + _followed, Vector3.UP) * ALONG, -MOST_ALONG, MOST_ALONG)
		var dip := Basis(Vector3.UP.cross(_followed).normalized(), minf(_followed.length() * DIP, MOST_DIP) * 0.5)
		for bone: int in [_spine, _chest]:
			var pose := skeleton.get_bone_global_pose(bone)
			pose.basis = dip * Basis(Vector3.UP, twist * 0.5) * pose.basis
			skeleton.set_bone_global_pose(bone, pose)
		var neck := skeleton.get_bone_global_pose(_neck)
		neck.basis = Basis(Vector3.UP, -twist * 0.8) * neck.basis
		skeleton.set_bone_global_pose(_neck, neck)

	## Turns the stick round the top hand and brings that hand along, so that the blade gets to its place at the same slant.
	func _reach_out(skeleton: Skeleton3D, stick: Transform3D, by: Vector3, high: float) -> Transform3D:
		var butt := stick.origin
		var from := stick * _middle - butt
		var to := from + by
		from.y = 0.0
		to.y = 0.0
		var swing := Basis(Vector3.UP, clampf(from.signed_angle_to(to, Vector3.UP), -0.9, 0.9))
		var moved := (to - swing * from).limit_length(0.35) + Vector3.UP * lift
		var top := skeleton.get_bone_global_pose(_top_arm[2])
		var after := butt + moved + swing * (top.origin - butt)
		move_end(skeleton, _top_arm, top, after - top.origin)
		# The stick stays in that hand, also when the arm isn't long enough.
		moved += skeleton.get_bone_global_pose(_top_arm[2]).origin - after
		stick = Transform3D(swing * stick.basis, butt + moved)
		skeleton.set_bone_global_pose(_stick, stick)
		var height := blade_height(stick)
		return lay_stick(skeleton, high) if absf(height - high) > 0.002 else stick

	func blade_height(stick: Transform3D) -> float:
		return _lowest(stick, _blade)

	## Tips the stick up or down from the top hand until the blade is this high.
	func lay_stick(skeleton: Skeleton3D, height: float) -> Transform3D:
		var stick := skeleton.get_bone_global_pose(_stick)
		var shaft := stick * _blade[0] - stick.origin
		var up := height - blade_height(stick)
		var tilt := asin(clampf((shaft.y + up) / shaft.length(), -1.0, 1.0)) - asin(shaft.y / shaft.length())
		stick.basis = Basis(shaft.cross(Vector3.UP).normalized(), tilt) * stick.basis
		skeleton.set_bone_global_pose(_stick, stick)
		return stick

	func _lowest(pose: Transform3D, points: PackedVector3Array) -> float:
		var low := INF
		for point in points:
			low = minf(low, (pose * point).y)
		return low

	## Moves a foot or hand, bending its knee or elbow the way it already bends. limb is the upper, lower and end bones.
	func move_end(skeleton: Skeleton3D, limb: PackedInt32Array, end: Transform3D, by: Vector3) -> void:
		var upper := skeleton.get_bone_global_pose(limb[0])
		var lower := skeleton.get_bone_global_pose(limb[1])
		var a := upper.origin.distance_to(lower.origin)
		var b := lower.origin.distance_to(end.origin)
		var line := end.origin + by - upper.origin
		var reach := minf(line.length(), (a + b) * 0.999)
		line = line.normalized()
		var target := upper.origin + line * reach
		var bend := lower.origin - upper.origin
		bend = (bend - line * bend.dot(line)).normalized()
		var along := (a * a - b * b + reach * reach) / (2.0 * reach)
		var joint := upper.origin + line * along + bend * sqrt(maxf(a * a - along * along, 0.0))
		upper.basis = Basis(Quaternion((lower.origin - upper.origin).normalized(), (joint - upper.origin).normalized())) * upper.basis
		lower.basis = Basis(Quaternion((end.origin - lower.origin).normalized(), (target - joint).normalized())) * lower.basis
		lower.origin = joint
		end.origin = target
		skeleton.set_bone_global_pose(limb[0], upper)
		skeleton.set_bone_global_pose(limb[1], lower)
		skeleton.set_bone_global_pose(limb[2], end)
