class_name TeamArt
extends RefCounted
## Finds the picture files people add to restyle a team. Everything is optional:
## whatever is missing or unreadable is drawn by the game instead.
## Folders are described in README.md under "Team graphics".

const TYPES: Array[String] = ["png", "webp", "jpg", "jpeg"]
const FONT_TYPES: Array[String] = ["ttf", "otf"]
const LARGEST_SIDE := 2048
const LARGEST_FILE := 40_000_000
const TEMPLATES: Array[String] = ["jersey_template", "mask_template"]
const HELP := """TEAM GRAPHICS

Every team has a folder here, named after its id. Put any of these pictures in it:

  logo.png          The team logo, on a clear background.
  shoulder.png      A different logo for the shoulders.
  jersey_home.png   The home jersey, painted over jersey_template.png.
  jersey_away.png   The road jersey.
  mask.png          The goalie mask, painted over mask_template.png.
  ice.png           Centre ice, if it should differ from the logo.
  banner.png        The banners under the arena's roof (tall, about 3 by 5).
  wall.png          The painting on the arena's end walls (4 times wider than tall).
  arena.json        Changes to the inside of the team's arena. See README.md.
  font.ttf          The lettering for names and numbers (.otf works too).
  settings.json     Optional choices, shown below.

Pictures can be .png, .webp or .jpg. Clear parts of a jersey or mask show the game's own design.
For rink ads, put any number of wide pictures (about 8 times wider than tall) in the "ads" folder.
A font.ttf placed next to this file is used by every team without its own.

settings.json, with everything it can hold:

  {
    "front_logo": true,
    "shoulder_logo": true,
    "home_number": "#ffffff",
    "home_number_outline": "#000000",
    "away_number": "#101010",
    "away_number_outline": "#ffffff"
  }

Turn front_logo off if you painted the logo onto the jersey yourself.
Use the same color where the top of a sleeve meets the shoulder, or the join will look rough.
Delete a file to go back to the game's own design. Changes show up the next time you watch a game.
"""

## Pictures already read, by path: [time the file changed, texture or null].
static var _read := {}


## The team's own picture, or null.
static func picture(team: Team, name: String) -> Texture2D:
	for folder in team.graphics:
		var path := _find(folder, name, TYPES)
		if path:
			var texture := _load(path)
			if texture:
				return texture
	return null


static func logo(team: Team) -> Texture2D:
	return picture(team, "logo")


## The lettering for names and numbers, or null for the usual one.
static func font(team: Team) -> FontFile:
	for folder in team.graphics:
		for place: String in [folder, folder.get_base_dir()]:
			var path := _find(place, "font", FONT_TYPES)
			if path.is_empty():
				continue
			var made := _load_font(path)
			if made:
				return made
			push_warning("Could not read the font %s" % path)
	return null


## Null unless the font can really draw a number, since a damaged file would leave players without one.
static func _load_font(path: String) -> FontFile:
	var made: FontFile
	if ResourceLoader.exists(path):
		made = load(path)
	else:
		made = FontFile.new()
		if made.load_dynamic_font(path) != OK:
			return null
	return made if made and made.has_char("8".unicode_at(0)) and made.has_char("A".unicode_at(0)) else null


## A small logo for menus, or the team's two colours if it has none.
static func icon(team: Team, size: int) -> Texture2D:
	var own := logo(team)
	if own:
		var small := own.get_image()
		small.clear_mipmaps()
		small.resize(size, size, Image.INTERPOLATE_LANCZOS)
		return ImageTexture.create_from_image(small)
	var swatch := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	swatch.fill_rect(Rect2i(0, size / 6, size, size * 2 / 3), team.primary)
	swatch.fill_rect(Rect2i(size * 2 / 3, size / 6, size - size * 2 / 3, size * 2 / 3), team.secondary)
	return ImageTexture.create_from_image(swatch)


## Pictures for the rink boards, from the home team's league.
static func ads(home: Team) -> Array[Texture2D]:
	var found: Array[Texture2D] = []
	for folder in home.graphics:
		var names := {}
		for file in _files(folder.get_base_dir().path_join("ads")):
			if file.get_extension().to_lower() in TYPES:
				names[file] = true
		var sorted := names.keys()
		sorted.sort()
		for file: String in sorted:
			var texture := _load(folder.get_base_dir().path_join("ads").path_join(file))
			if texture:
				found.append(texture)
		if not found.is_empty():
			break
	return found


static func paint_jersey(material: ShaderMaterial, team: Team, is_home: bool) -> void:
	var side := "home" if is_home else "away"
	var choices := _settings(team)
	var front := logo(team)
	var shoulder := picture(team, "shoulder")
	_give(material, "logo", front)
	_give(material, "shoulder_logo", shoulder if shoulder else front)
	_give(material, "paint", picture(team, "jersey_" + side))
	material.set_shader_parameter("show_front", choices.get("front_logo", true) != false)
	material.set_shader_parameter("show_shoulders", choices.get("shoulder_logo", true) != false)
	for part: String in ["print", "outline"]:
		var chosen := str(choices.get(side + ("_number" if part == "print" else "_number_outline"), ""))
		if Color.html_is_valid(chosen):
			material.set_shader_parameter(part + "_color", Color.html(chosen))


static func paint_mask(material: ShaderMaterial, team: Team) -> void:
	_give(material, "logo", logo(team))
	_give(material, "paint", picture(team, "mask"))


static func ice_picture(team: Team) -> Texture2D:
	var ice := picture(team, "ice")
	return ice if ice else logo(team)


## Makes the folder people put pictures in, with one folder per team, instructions and templates. Returns its real path.
static func prepare_folder(league: League) -> String:
	var root := League.own_graphics_folder(league.pack)
	for team in league.teams:
		DirAccess.make_dir_recursive_absolute(root.path_join(team.id))
	DirAccess.make_dir_recursive_absolute(root.path_join("ads"))
	var help := FileAccess.open(root.path_join("READ ME.txt"), FileAccess.WRITE)
	if help:
		help.store_string(HELP.replace("\n", "\r\n"))
		var list := "\r\nTeam folders:\r\n"
		for team in league.teams:
			list += "  %s = %s\r\n" % [team.id, team.full_name()]
		help.store_string(list)
	for template in TEMPLATES:
		(load("res://match/templates/%s.png" % template) as Texture2D).get_image().save_png(root.path_join(template + ".png"))
	return ProjectSettings.globalize_path(root)


## Plain descriptions of files that will not be used, and why.
static func problems(league: League) -> Array[String]:
	var found: Array[String] = []
	for team in league.teams:
		for folder in team.graphics:
			for file in _files(folder):
				var name := file.get_basename().to_lower()
				var type := file.get_extension().to_lower()
				if type == "import" or file.begins_with("."):
					continue
				var path := folder.path_join(file)
				if type in TYPES and name in ["logo", "shoulder", "jersey_home", "jersey_away", "mask", "ice", "banner", "wall"]:
					if _load(path) == null:
						found.append("%s/%s could not be read as a picture." % [team.id, file])
				elif name in ["settings", "arena"] and type == "json":
					if not JSON.parse_string(FileAccess.get_file_as_string(path)) is Dictionary:
						found.append("%s/%s has a typing mistake in it." % [team.id, file])
				elif name == "font" and type in FONT_TYPES:
					if _load_font(path) == null:
						found.append("%s/%s could not be read as a font." % [team.id, file])
				else:
					found.append("%s/%s is not a name the game looks for." % [team.id, file])
	return found


static func _give(material: ShaderMaterial, name: String, texture: Texture2D) -> void:
	material.set_shader_parameter(name, texture)
	material.set_shader_parameter("has_" + name, texture != null)


## A player's own changes to the inside of a team's arena.
static func arena_changes(team: Team) -> Dictionary:
	return _settings(team, "arena.json")


static func _settings(team: Team, file := "settings.json") -> Dictionary:
	for folder in team.graphics:
		var path := folder.path_join(file)
		if FileAccess.file_exists(path):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:
				return data
			push_warning("%s is not valid, so it was skipped." % path)
	return {}


static func _files(folder: String) -> PackedStringArray:
	var files := PackedStringArray()
	if DirAccess.dir_exists_absolute(folder):
		for file in DirAccess.get_files_at(folder):
			# Finished games list built-in pictures only by their import files.
			var name := file.trim_suffix(".import")
			if not name in files:
				files.append(name)
	return files


static func _find(folder: String, name: String, types: Array[String]) -> String:
	for file in _files(folder):
		if file.get_basename().to_lower() == name and file.get_extension().to_lower() in types:
			return folder.path_join(file)
	return ""


static func _load(path: String) -> Texture2D:
	var changed := FileAccess.get_modified_time(path)
	if _read.has(path) and _read[path][0] == changed:
		return _read[path][1]
	var image := Image.new()
	if ResourceLoader.exists(path):
		image = (load(path) as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
	else:
		var data := FileAccess.get_file_as_bytes(path)
		if data.is_empty() or data.size() > LARGEST_FILE or not _decode(image, data):
			push_warning("Could not use the picture %s" % path)
			image = null
	var texture: Texture2D = null
	if image and not image.is_empty():
		image.convert(Image.FORMAT_RGBA8)
		var largest := maxi(image.get_width(), image.get_height())
		if largest > LARGEST_SIDE:
			var shrink := LARGEST_SIDE / float(largest)
			image.resize(maxi(int(image.get_width() * shrink), 1), maxi(int(image.get_height() * shrink), 1), Image.INTERPOLATE_LANCZOS)
		# Stops dark fringes round clear edges.
		image.fix_alpha_edges()
		if path.get_file().get_basename().to_lower() in ["logo", "shoulder", "ice"]:
			image = _squared(image)
		image.generate_mipmaps()
		texture = ImageTexture.create_from_image(image)
	_read[path] = [changed, texture]
	return texture


## Goes by what is in the file, because pictures are often saved with the wrong ending.
static func _decode(image: Image, data: PackedByteArray) -> bool:
	if data.size() < 12:
		return false
	if data[0] == 0x89 and data[1] == 0x50:
		return image.load_png_from_buffer(data) == OK
	if data[0] == 0xFF and data[1] == 0xD8:
		return image.load_jpg_from_buffer(data) == OK
	if data.slice(8, 12).get_string_from_ascii() == "WEBP":
		return image.load_webp_from_buffer(data) == OK
	return false


## Centres a picture on a clear square with a thin margin, so logos of any shape keep their proportions.
static func _squared(image: Image) -> Image:
	var side := int(maxi(image.get_width(), image.get_height()) * 1.03) + 2
	var square := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	square.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (Vector2i.ONE * side - image.get_size()) / 2)
	square.fix_alpha_edges()
	return square