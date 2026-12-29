extends SceneTree
## Redraws the pictures of the arenas behind the menus, in ui/backdrops. Run it after changing an arena:
##   godot --path . --script res://tools/make_backdrops.gd

const SIZE := Vector2i(1600, 900)
## The blurred copy that fills the whole screen.
const SOFT := Vector2i(480, 270)
const FROM := Vector3(-25, 9.0, 15.5)
const TOWARDS := Vector3(6, 6.4, -6)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = SIZE
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	# The menus add the team's colors, so the seats are plain here.
	var team := Team.new()
	team.primary = Color("5a6675")
	team.secondary = Color("c8d2dd")
	for name in ArenaDesign.BUILT_IN:
		team.arena = name
		var arena := Match3D.ARENA.instantiate()
		viewport.add_child(arena)
		(arena.get_node("Bowl") as Bowl).dress(team, team, Sponsors.complete(League.DEFAULT_SPONSORS))
		var camera: Camera3D = arena.get_node("Camera3D")
		camera.fov = 60.0
		camera.look_at_from_position(FROM, TOWARDS)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := viewport.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.save_webp("res://ui/backdrops/%s.webp" % name, true, 0.85)
		picture.resize(SOFT.x / 5, SOFT.y / 5, Image.INTERPOLATE_LANCZOS)
		picture.resize(SOFT.x, SOFT.y, Image.INTERPOLATE_CUBIC)
		picture.save_webp("res://ui/backdrops/%s_soft.webp" % name, true, 0.9)
		arena.queue_free()
		await process_frame
	quit()