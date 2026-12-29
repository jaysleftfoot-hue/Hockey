extends SceneTree
## Redraws the painting templates in match/templates from the player models. Run it after changing the jersey or mask:
##   godot --path . --script res://tools/make_templates.gd

const CLOTH := Color(0.80, 0.84, 0.90)
const LINE := Color(0.25, 0.32, 0.45)
const GUIDE := Color(0.80, 0.25, 0.20)


## Paints one model part flat, the way its shader reads the finished picture.
class Drawing extends Control:
	var shapes: Array[PackedVector2Array] = []
	var notes: Array = []
	var boxes: Array = []

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.96, 0.97, 0.98))
		for shape in shapes:
			draw_primitive(shape, PackedColorArray([CLOTH, CLOTH, CLOTH]), PackedVector2Array())
		for box: Array in boxes:
			draw_rect(box[0], box[1], false, 4.0)
		for note: Array in notes:
			draw_string(ThemeDB.fallback_font, note[0], note[1], HORIZONTAL_ALIGNMENT_CENTER, note[2], note[3], note[4])


func _initialize() -> void:
	var jersey := Drawing.new()
	_flatten(jersey, "res://assets/players/skater.glb", "jersey", _jersey_spot, 150.0)
	for x: float in [0.0, 1024.0]:
		jersey.boxes.append([Rect2(x, 0, 1024, 1248), LINE])
		jersey.boxes.append([Rect2(x, 1248, 1024, 800), LINE])
	jersey.boxes.append([Rect2(512 - 232, 320, 464, 464), GUIDE])
	jersey.boxes.append([Rect2(1536 - 296, 248, 592, 704), GUIDE])
	jersey.boxes.append([Rect2(512 - 120, 1448, 240, 192), GUIDE])
	jersey.boxes.append([Rect2(1536 - 120, 1448, 240, 192), GUIDE])
	jersey.notes = [
		[Vector2(0, 60), "FRONT", 1024, 48, LINE], [Vector2(1024, 60), "BACK", 1024, 48, LINE],
		[Vector2(0, 1310), "LEFT SLEEVE (outside in the middle)", 1024, 36, LINE], [Vector2(1024, 1310), "RIGHT SLEEVE (outside in the middle)", 1024, 36, LINE],
		[Vector2(0, 560), "logo.png goes here", 1024, 36, GUIDE], [Vector2(1024, 600), "name and number go here", 1024, 36, GUIDE],
		[Vector2(0, 1560), "number", 1024, 36, GUIDE], [Vector2(1024, 1560), "number", 1024, 36, GUIDE],
		[Vector2(0, 2030), "cuff", 1024, 32, LINE], [Vector2(1024, 2030), "cuff", 1024, 32, LINE],
		[Vector2(0, 1232), "bottom edge", 1024, 32, LINE], [Vector2(1024, 1232), "bottom edge", 1024, 32, LINE],
	]
	await _save(jersey, Vector2i(2048, 2048), "jersey_template")
	var mask := Drawing.new()
	_flatten(mask, "res://assets/players/goalie.glb", "mask", _mask_spot, 500.0)
	mask.notes = [
		[Vector2(768, 60), "FRONT", 512, 44, LINE], [Vector2(256, 60), "GOALIE'S RIGHT SIDE", 512, 36, LINE],
		[Vector2(1280, 60), "GOALIE'S LEFT SIDE", 512, 36, LINE], [Vector2(0, 60), "BACK", 256, 36, LINE], [Vector2(1792, 60), "BACK", 256, 36, LINE],
	]
	await _save(mask, Vector2i(2048, 1024), "mask_template")
	quit()


func _flatten(sheet: Drawing, model: String, part: String, spot: Callable, widest: float) -> void:
	var scene := (load(model) as PackedScene).instantiate()
	var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != part:
			continue
		var data := mesh.surface_get_arrays(surface)
		var places: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var details: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var corners: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		for i in range(0, corners.size(), 3):
			var shape := PackedVector2Array()
			for k in 3:
				var c := corners[i + k]
				shape.append(spot.call(places[c].x, 1.0 - places[c].y, details[c].x, 1.0 - details[c].y))
			# Skip pieces that run across a gap between two parts of the sheet.
			if shape[0].distance_to(shape[1]) < widest and shape[1].distance_to(shape[2]) < widest and shape[2].distance_to(shape[0]) < widest:
				sheet.shapes.append(shape)
	scene.free()


## The same sums as painted() in jersey.gdshader.
func _jersey_spot(side: float, height: float, sleeve: float, depth: float) -> Vector2:
	if sleeve < 0.001:
		return Vector2(1536.0 - side * 1600.0 if depth > 0.0 else 512.0 + side * 1600.0, (1.64 - height) * 1600.0)
	var turn := atan2(depth, absf(side) - 0.205 + height - 1.5) / TAU
	return Vector2(1024.0 * (0.5 - turn) + 1024.0 if side < 0.0 else 1024.0 * (0.5 + turn), 1248.0 + sleeve * 800.0)


## The same sums as mask.gdshader.
func _mask_spot(side: float, height: float, _inside: float, depth: float) -> Vector2:
	return Vector2(0.5 + atan2(side, 0.02 - depth) / TAU, (1.95 - height) / 0.38) * Vector2(2048.0, 1024.0)


func _save(sheet: Drawing, size: Vector2i, name: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sheet.size = size
	viewport.add_child(sheet)
	root.add_child(viewport)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	viewport.get_texture().get_image().save_png("res://match/templates/%s.png" % name)
	viewport.queue_free()