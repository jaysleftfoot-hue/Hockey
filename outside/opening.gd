class_name Opening
extends Node3D
## The shot before a match: the outside of the arena with a caption, a fade, and a short look around inside.
## A click or a key skips it. It only watches: nothing here can change the match.

## The outside has been cleared away behind the black screen, and the arena can be built.
signal outside_over
signal finished

const SETTINGS := "user://settings.cfg"
const OUTSIDE_SECONDS := 5.8
const INSIDE_SECONDS := 2.0
const FADE := 0.35
## Frames to draw behind the black screen, so nothing stutters once it is gone.
const WARM_UP := 3

enum Part { LOADING, OUTSIDE, BUILDING, INSIDE }

var part := Part.LOADING

var _plan: Dictionary
var _home: Team
var _away: Team
var _crest: Texture2D
## The network showing the game, from Networks.plan(), or nothing.
var _on_tv := {}
var _exterior: Exterior
var _camera: Camera3D
var _cover: ColorRect
var _caption: Control
var _third: LowerThird
var _loading: Label
var _time := 0.0
var _frames := 0
var _skipped := false


## Whether matches start with the opening shot. For a settings screen: read is_on() and call set_on().
static func is_on() -> bool:
	var file := ConfigFile.new()
	return file.load(SETTINGS) != OK or bool(file.get_value("match", "opening", true))


static func set_on(on: bool) -> void:
	var file := ConfigFile.new()
	# Keeps any other settings stored in the same file.
	file.load(SETTINGS)
	file.set_value("match", "opening", on)
	file.save(SETTINGS)


## What Match3D.setup() needs to show the opening of a game. The same game always gets the same weather.
static func plan(league: League, fixture: Fixture) -> Dictionary:
	return plan_for(fixture.home, league.date_text(fixture.day), league.rng.seed)


static func plan_for(home: Team, date: String, league_seed: int) -> Dictionary:
	var weather := MatchWeather.on(date, MatchWeather.climate_for(home), hash("%d/%s/%s" % [league_seed, date, home.id]))
	return {"date": date, "weather": weather, "scenery": MatchWeather.scenery_for(home)}


func setup(shot: Dictionary, home: Team, away: Team, crest: Texture2D, on_tv := {}) -> void:
	_on_tv = on_tv
	_plan = shot
	_home = home
	_away = away
	_crest = crest


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_cover)
	# Only seen while the screen is black, which can take a while the first time the game runs on a computer.
	var loading := Label.new()
	loading.text = "Getting the ice ready..."
	loading.add_theme_font_size_override("font_size", 18)
	loading.add_theme_color_override("font_color", Color(0.45, 0.5, 0.58))
	loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cover.add_child(loading)
	_loading = loading
	_build_caption(layer)


func _input(event: InputEvent) -> void:
	var button := event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventScreenTouch
	if button and event.is_pressed() and not event.is_echo():
		get_viewport().set_input_as_handled()
		skip()


func skip() -> void:
	_skipped = true
	if part == Part.INSIDE:
		_finish()
	elif part != Part.BUILDING:
		_leave_outside()


func _process(delta: float) -> void:
	# A slow frame must not make the camera jump.
	_time += minf(delta, 0.05)
	_loading.visible = part == Part.BUILDING
	_third.advance(delta, 1.0)
	match part:
		Part.LOADING:
			_frames += 1
			# The caption is on screen before the work starts.
			if _frames == 2:
				_exterior = Exterior.new()
				add_child(_exterior)
				_exterior.build(_home, _away, _plan["weather"], _plan["scenery"], _crest)
				_camera = Camera3D.new()
				_camera.fov = 46.0
				_camera.near = 0.3
				_camera.far = 5000.0
				_exterior.add_child(_camera)
				_camera.current = true
				_camera.transform = _exterior.camera_at(0.0)
			elif _frames == 2 + WARM_UP:
				part = Part.OUTSIDE
				_time = 0.0
				_third.put(TvFacts.matchup(_home, _away, _on_tv))
		Part.OUTSIDE:
			_camera.transform = _exterior.camera_at(clampf(_time / OUTSIDE_SECONDS, 0.0, 1.0))
			_cover.color.a = maxf(1.0 - _time / FADE, clampf((_time - OUTSIDE_SECONDS + FADE) / FADE, 0.0, 1.0))
			_caption.modulate.a = 1.0 - clampf((_time - OUTSIDE_SECONDS + FADE) / FADE, 0.0, 1.0)
			if _time >= OUTSIDE_SECONDS:
				_leave_outside()
		Part.BUILDING:
			_frames += 1
			if _frames == 2:
				outside_over.emit()
			elif _frames == 2 + WARM_UP:
				if _skipped:
					_finish()
				else:
					part = Part.INSIDE
					_time = 0.0
		Part.INSIDE:
			_cover.color.a = maxf(1.0 - _time / FADE, 0.0)
			if _time >= INSIDE_SECONDS:
				_finish()


## Where the match camera is while looking around inside: it swings from high in a corner to its usual place.
func inside_camera(usual: Transform3D) -> Transform3D:
	var t := smoothstep(0.0, 1.0, clampf(_time / INSIDE_SECONDS, 0.0, 1.0))
	var start := Transform3D(Basis(), Vector3(-25, 9.0, 15.5)).looking_at(Vector3(6, 8.4, -6))
	return Transform3D(start.basis.orthonormalized().slerp(usual.basis.orthonormalized(), t), start.origin.lerp(usual.origin, t))


func _leave_outside() -> void:
	part = Part.BUILDING
	_frames = 0
	_cover.color.a = 1.0
	_caption.hide()
	_loading.show()
	if _exterior:
		_exterior.queue_free()
		_exterior = null


func _finish() -> void:
	finished.emit()
	queue_free()


## Where and when, on the side away from the doors, and below it the network's own graphic with the teams.
func _build_caption(layer: CanvasLayer) -> void:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	_caption = holder
	# White writing has to be readable on snow too.
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(0.02, 0.03, 0.06, 0.0), Color(0.02, 0.03, 0.06, 0.6), Color(0.02, 0.03, 0.06, 0.85)])
	fade.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var shade := GradientTexture2D.new()
	shade.gradient = fade
	shade.fill_to = Vector2(0, 1)
	var dark := TextureRect.new()
	dark.texture = shade
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(dark)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.anchor_top = 0.32
	var is_left := Exterior.side(_plan["weather"], _plan["scenery"]) > 0.0
	_third = LowerThird.make(_on_tv if not _on_tv.is_empty() else Networks.usual(), _home, _away)
	if _third.stand != LowerThird.Stand.WIDE:
		_third.stand = LowerThird.Stand.LEFT if is_left else LowerThird.Stand.RIGHT
	holder.add_child(_third)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rows)
	rows.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	rows.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rows.offset_left = LowerThird.SIDE
	rows.offset_right = -LowerThird.SIDE
	rows.offset_bottom = -LowerThird.LOW - _third.teams_box.y - 12.0
	var line := _network_line()
	line.alignment = BoxContainer.ALIGNMENT_BEGIN if is_left else BoxContainer.ALIGNMENT_END
	rows.add_child(line)
	var date := Time.get_datetime_dict_from_datetime_string(_plan["date"], true)
	var months: Array[String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	var days: Array[String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
	for text: Array in [
		[_home.city, 44, Color.WHITE, UiKit.title_font],
		["%s, %s %d, %d   •   %s" % [days[int(date.get("weekday", 0)) % 7], months[clampi(int(date.get("month", 1)) - 1, 0, 11)], date.get("day", 1), date.get("year", 0), _plan["weather"]["words"]], 20, Color(0.88, 0.91, 0.95), UiKit.plain_font]]:
		var label := Label.new()
		label.text = text[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
		label.add_theme_font_size_override("font_size", text[1])
		label.add_theme_color_override("font_color", text[2])
		label.add_theme_font_override("font", text[3])
		_lift(label)
		rows.add_child(label)
	var hint := Label.new()
	hint.text = "Click or press any key to skip"
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.72, 0.76, 0.82))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_bottom = -20.0


## A soft dark edge, for writing in front of windows and snow.
func _lift(label: Label) -> void:
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.06, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 6)


## The network's logo and what it calls this game.
func _network_line() -> HBoxContainer:
	var shown := _on_tv if not _on_tv.is_empty() else Networks.usual()
	var network: Dictionary = shown["network"]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	var logo := TextureRect.new()
	logo.texture = NetworkMark.of(network, 64)
	logo.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size.y = 34
	line.add_child(logo)
	var words := Label.new()
	words.text = Networks.show_name(shown)
	words.add_theme_font_size_override("font_size", 17)
	words.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	_lift(words)
	line.add_child(words)
	return line
