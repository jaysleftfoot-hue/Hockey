class_name Portraits
extends Node
## Takes pictures of the players for the menus: the same faces, builds and uniforms as in the 3D match,
## with the helmet off. Pictures are taken one at a time in the background and kept, so a screen
## never waits for them. PortraitView shows one.

## BUST is head and shoulders for cards. HALF is a big one down to the hips for the top of a page, turned
## to the left, and HALF_TURNED the same turned to the right.
enum Kind { BUST, HALF, HALF_TURNED }

const SIZES := { Kind.BUST: Vector2i(432, 288), Kind.HALF: Vector2i(720, 860), Kind.HALF_TURNED: Vector2i(720, 860) }
## Where the camera is and what it looks at, from the player's head, and how wide it sees.
const CAMERAS := {
	Kind.BUST: [Vector3(0.45, 0.12, -2.6), Vector3(0.0, 0.03, 0.0), 10.2],
	Kind.HALF: [Vector3(0.85, 0.02, -4.4), Vector3(0.0, -0.17, 0.0), 10.6],
	Kind.HALF_TURNED: [Vector3(-0.85, 0.02, -4.4), Vector3(0.0, -0.17, 0.0), 10.6],
}
const MOST_KEPT := { Kind.BUST: 110, Kind.HALF: 10, Kind.HALF_TURNED: 5 }
## Parts of the uniform that would hide the face, and what is only in the way close up.
const OFF: Array[String] = ["helmet", "visor", "fitting", "strap", "mask"]
const OFF_CLOSE_UP: Array[String] = ["stick", "tape", "glove", "glove_trim", "steel", "lace", "holder", "toe"]
## How many dressed figures are kept ready: usually one of each side, skater and goalie.
const FIGURES_KEPT := 4
## Frames to wait after a page asks for pictures, so that the page itself is drawn first.
const PAGE_FIRST := 4
## Seconds without work before the figures are put away.
const PUT_AWAY := 20.0

static var _studio: Portraits
## Finished pictures by key, the oldest first.
static var _kept := { Kind.BUST: {}, Kind.HALF: {}, Kind.HALF_TURNED: {} }

## { key, kind, player, team, wanted (Callables that take the texture) }, the next one last.
var _jobs: Array[Dictionary] = []
var _job := {}
var _step := 0
var _idle := 0.0
var _wait := 0
var _view: SubViewport
var _camera: Camera3D
var _prints: JerseyPrints
var _figures := {}
var _hidden := StandardMaterial3D.new()
## The face pictures, read ahead by another thread.
var _faces: Array[Resource] = []
var _reading: PackedStringArray = []


func _enter_tree() -> void:
	_studio = self


func _exit_tree() -> void:
	if _studio == self:
		_studio = null


## The picture if there is one already. If not, null, and `when_ready` is called with it later.
## That must be a method, not a lambda, so that it can be told when its owner is gone.
## Without `urgent` it waits until everything else is done.
static func ask(player: Player, team: Team, kind: Kind, when_ready := Callable(), urgent := true) -> Texture2D:
	var key := _key(player, team)
	var kept: Dictionary = _kept[kind]
	if kept.has(key):
		var picture: Texture2D = kept[key]
		# The ones used last are thrown away last.
		kept.erase(key)
		kept[key] = picture
		return picture
	if _studio:
		_studio._add_job(key, player, team, kind, when_ready, urgent)
	return null


## Puts the studio away, such as while a match is on. The pictures stay.
static func rest() -> void:
	if _studio:
		_studio._jobs.clear()
		_studio._job = {}
		_studio._put_away()


## Forgets the pictures, such as after team graphics changed.
static func forget() -> void:
	for kind: Kind in _kept:
		(_kept[kind] as Dictionary).clear()
	if _studio:
		_studio._put_away()


static func _key(player: Player, team: Team) -> String:
	return "%d/%s/%d/%d/%s" % [player.id, player.full_name(), player.age, player.number, "%s/%s/%s" % [team.id, team.primary.to_html(), team.secondary.to_html()] if team else ""]


func _add_job(key: String, player: Player, team: Team, kind: Kind, when_ready: Callable, urgent: bool) -> void:
	var job := {"key": key, "kind": kind, "player": player, "team": team, "wanted": [] as Array[Callable], "extra": not urgent}
	if _job.get("key") == key and _job["kind"] == kind:
		job = _job
	else:
		for i in _jobs.size():
			if _jobs[i]["key"] == key and _jobs[i]["kind"] == kind:
				job = _jobs[i]
				if urgent:
					_jobs.remove_at(i)
				break
		if urgent:
			_wait = PAGE_FIRST
			job["extra"] = false
			_jobs.append(job)
		elif not job in _jobs:
			_jobs.push_front(job)
	if when_ready.is_valid():
		(job["wanted"] as Array[Callable]).append(when_ready)
	set_process(true)


## One small step a frame, so that the menus stay smooth.
func _process(delta: float) -> void:
	if _wait > 0:
		_wait -= 1
		return
	if _view == null:
		if _jobs.is_empty():
			_idle_for(delta)
		elif _reading.is_empty() and _faces.is_empty():
			_start_reading()
		elif _has_read():
			_build_studio()
		return
	match _step:
		0:
			_job = _next_job()
			if _job.is_empty():
				_idle_for(delta)
				return
			_idle = 0.0
			_step = 1 if _figure_for(_job) else 0
		1:
			_pose()
			_step = 2
		2:
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
			_step = 3
		3:
			_step = 4
		4:
			_finish(_view.get_texture().get_image())
			_job = {}
			_step = 0


func _idle_for(delta: float) -> void:
	_idle += delta
	if _idle > PUT_AWAY:
		_put_away()
		set_process(false)


func _put_away() -> void:
	if _view:
		_view.queue_free()
		_view = null
	_figures.clear()
	_faces.clear()
	_reading.clear()
	_step = 0
	if not _job.is_empty():
		_jobs.append(_job)
		_job = {}


## The newest job that somebody still waits for, or one for later.
func _next_job() -> Dictionary:
	while not _jobs.is_empty():
		var job: Dictionary = _jobs.pop_back()
		if job["extra"] or (job["wanted"] as Array[Callable]).any(func(one: Callable) -> bool: return one.is_valid()):
			return job
	return {}


func _start_reading() -> void:
	for file in ResourceLoader.list_directory(PlayerLooks.FACES):
		if file.get_extension() in ["png", "jpg"]:
			_reading.append(PlayerLooks.FACES + file)
			ResourceLoader.load_threaded_request(_reading[-1])


func _has_read() -> bool:
	for path in _reading:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	for path in _reading:
		_faces.append(ResourceLoader.load_threaded_get(path))
	_reading.clear()
	return true


func _build_studio() -> void:
	_hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hidden.albedo_color = Color.TRANSPARENT
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_prints = JerseyPrints.new()
	_view.add_child(_prints)
	_camera = Camera3D.new()
	_view.add_child(_camera)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.62, 0.72, 0.9)
	air.environment.ambient_light_energy = 0.22
	air.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_view.add_child(air)
	# A warm light from the front, a weak one from the other side, and a cold rim from behind.
	for light: Array in [[Vector3(-32, 148, 0), 0.95, Color(1.0, 0.95, 0.88), true], [Vector3(-8, 235, 0), 0.22, Color(0.7, 0.82, 1.0), false],
			[Vector3(-24, 55, 0), 1.1, Color(0.8, 0.9, 1.0), false], [Vector3(-24, -50, 0), 1.3, Color(0.8, 0.9, 1.0), false]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		sun.shadow_enabled = light[3]
		sun.directional_shadow_max_distance = 8.0
		_view.add_child(sun)


## True once the right figure stands in the studio. Making a new one takes a frame of its own.
func _figure_for(job: Dictionary) -> bool:
	var player: Player = job["player"]
	var team: Team = job["team"] if job["team"] else _nobodys_team()
	var key := "%s/%s/%s/%s" % [team.id, team.primary.to_html(), team.secondary.to_html(), player.is_goalie()]
	var is_new := not _figures.has(key)
	if is_new:
		if _figures.size() >= FIGURES_KEPT:
			var oldest: String = _figures.keys()[0]
			(_figures[oldest] as Node).queue_free()
			_figures.erase(oldest)
		var figure := SkaterFigure.new()
		figure.setup(team, true, player.is_goalie(), _prints)
		_view.add_child(figure)
		_figures[key] = figure
	for other: String in _figures:
		(_figures[other] as SkaterFigure).visible = other == key
	job["figure"] = _figures[key]
	if is_new:
		_jobs.append(job)
	return not is_new


## Players without a team wear a plain practice jersey.
static func _nobodys_team() -> Team:
	var team := Team.new()
	team.primary = Color("39434f")
	team.secondary = Color("aab6c2")
	return team


func _pose() -> void:
	var figure: SkaterFigure = _job["figure"]
	var player: Player = _job["player"]
	var kind: Kind = _job["kind"]
	figure.become(player)
	figure.bare_head()
	figure.show_number(false)
	var tree: AnimationTree = figure.find_children("*", "AnimationTree", true, false)[0]
	# Close up he stands straight. From further back he is in his stance, with the stick out of his face.
	tree.set("parameters/sit/blend_amount", 1.0 if kind == Kind.BUST or player.is_goalie() else 0.0)
	tree.set("parameters/stand/blend_amount", 1.0)
	tree.advance(0.4)
	var hidden := OFF.duplicate()
	if kind == Kind.BUST or player.is_goalie():
		hidden.append_array(OFF_CLOSE_UP)
	for body: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
		if body.name == "Head" or body.mesh == null:
			continue
		if not body.has_meta("worn"):
			body.set_meta("worn", range(body.mesh.get_surface_count()).map(func(i: int) -> Material: return body.get_surface_override_material(i)))
		for i in body.mesh.get_surface_count():
			# Hair and beards get their materials another way and have none of their own.
			var made_of := body.mesh.surface_get_material(i)
			var part := made_of.resource_name if made_of else ""
			body.set_surface_override_material(i, _hidden if part in hidden else body.get_meta("worn")[i])
	_view.size = SIZES[kind]
	var shot: Array = CAMERAS[kind]
	var skeleton: Skeleton3D = figure.find_children("*", "Skeleton3D", true, false)[0]
	var head := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head"))).origin
	_camera.fov = shot[2]
	_camera.look_at_from_position(head + shot[0], head + shot[1])


func _finish(picture: Image) -> void:
	picture.generate_mipmaps()
	var texture := ImageTexture.create_from_image(picture)
	var kept: Dictionary = _kept[_job["kind"]]
	kept[_job["key"]] = texture
	while kept.size() > MOST_KEPT[_job["kind"]]:
		kept.erase(kept.keys()[0])
	for one: Callable in _job["wanted"]:
		if one.is_valid():
			one.call(texture)