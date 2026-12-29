class_name Match3D
extends Node3D
## Shows a game that has already been played, acted out by a MatchDirector, with a scoreboard and speed controls.

signal finished(result: GameResult)

const ARENA := preload("res://rink/arena.tscn")
const SPEEDS: Array[int] = [1, 2, 4, 8, 16]
## How long before a faceoff ends the puck leaves the official's hand.
const DROP_TIME := 0.4

var sim: MatchDirector

var _home: Team
var _away: Team
var _speed := 1
var _paused := false
var _time := 0.0
var _camera: Camera3D
var _broadcast: Broadcast
var _bowl: Bowl
var _sponsors: Array[Dictionary] = []
var _opening: Opening
var _opening_plan := {}
var _puck: PuckView
var _nets: NetMotion
var _spray := IceSpray.new()
var _handling := PuckHandling.new()
## Whoever has just passed it, until his stick has come to rest.
var _passer: SkaterFigure
## A puck that is let go starts where the blade really had it, which isn't quite where the sim has it. That gap closes evenly
## over the way it has to go, so that it still runs in a straight line.
var _puck_shift := Vector2.ZERO
var _shift_from := Vector2.ZERO
var _shift_over := 1.0
var _shift_gone := 0.0
var _launches := 0
## Where the puck was drawn last and how fast it went.
var _puck_at := Vector2.ZERO
var _puck_speed := Vector2.ZERO
var _sim_puck := Vector2.ZERO
## Seconds of the match this frame stands for.
var _frame_time := 0.0
var _puck_holder: SkaterFigure
var _prints := JerseyPrints.new()
## The figure for everyone in uniform, by player id.
var _figures := {}
var _crew := OfficialCrew.new()
var _rink: Rink
var _on_tv := {}
var _scorebug: Scorebug
var _desk: TvDesk
var _controls: HBoxContainer
var _continue: Button
## Shows goals and penalties again.
var _replays: Replays


## `played` is the game to show, recorded by GameSim. opening comes from Opening.plan(). Without it, the match starts straight away.
## on_tv is the network and its score graphic, from Networks.plan().
func setup(home: Team, away: Team, rules: Dictionary, played: GameResult, sponsors := Sponsors.complete(League.DEFAULT_SPONSORS), opening := {}, on_tv := {}) -> void:
	_home = home
	_away = away
	_sponsors = sponsors
	_opening_plan = opening
	_on_tv = on_tv if not on_tv.is_empty() else Networks.usual()
	Networks.on_air = _on_tv["network"]
	sim = MatchDirector.new(home, away, rules, played)
	sim.announced.connect(func(text: String) -> void: _desk.tell(text))


func _ready() -> void:
	add_child(_prints)
	if _opening_plan.is_empty() or not Opening.is_on():
		_build()
		return
	_opening = Opening.new()
	_opening.setup(_opening_plan, _home, _away, _prints.crest_for(_home), _on_tv)
	_opening.outside_over.connect(_build)
	_opening.finished.connect(func() -> void: _opening = null)
	add_child(_opening)


## Goes straight to the ice if the opening is still showing.
func skip_opening() -> void:
	if _opening:
		_opening.skip()


func _build() -> void:
	var arena := ARENA.instantiate()
	add_child(arena)
	_camera = arena.get_node("Camera3D")

	_rink = arena.get_node("Rink")
	_rink.set_badge(_prints.crest_for(_home), _home.primary)
	_rink.set_picture(TeamArt.ice_picture(_home))
	_rink.set_event(EventIce.picture(_on_tv), EventIce.middle(_on_tv, _home))
	_bowl = arena.get_node("Bowl")
	_bowl.dress(_home, _away, _sponsors, _prints.crest_for(_home))
	_broadcast = Broadcast.new(_camera, _bowl.camera_offset())
	if not _opening_plan.is_empty():
		_bowl.show_sky(_opening_plan["weather"])
	var trim: Dictionary = _bowl.design["boards"]
	_rink.set_trim(ArenaDesign.color(trim["cap"], _home), ArenaDesign.color(trim["kick"], _home))
	_puck = PuckView.new()
	add_child(_puck)
	_nets = NetMotion.new(_rink)
	add_child(_nets)
	add_child(_spray)
	for side in 2:
		for player: Player in sim.dressed[side]:
			_figures[player.id] = _make_figure(side, player)
	add_child(_crew)
	_crew.setup(sim, "%s-%s" % [_home.id, _away.id], _prints)
	_build_hud()
	_replays = Replays.new()
	add_child(_replays)
	_replays.setup(self)
	_draw_state(0.0)


func _process(delta: float) -> void:
	if _opening:
		if _opening.part == Opening.Part.INSIDE:
			_move_camera(0.0)
			_camera.transform = _opening.inside_camera(_camera.transform)
		return
	if _replays.run(delta):
		return
	if not _paused:
		# Cap long frames so a hitch doesn't cause a burst of catching up. After the game the players carry on celebrating.
		_time += minf(delta, 0.1) * _speed
		while _time >= MatchDirector.STEP:
			sim.step()
			_crew.step(sim)
			_time -= MatchDirector.STEP
			_puck.notice(sim)
			_nets.notice(sim)
			_replays.notice(sim)
			if _speed < 4:
				_spray.notice(sim)
	_draw_state(delta)

	if sim.is_finished() and not _continue.visible:
		_show_end()


func _show_end() -> void:
	_speed = 1
	_paused = false
	_controls.hide()
	_continue.show()


func _make_figure(side: int, player: Player) -> SkaterFigure:
	var figure := SkaterFigure.new()
	figure.side = side
	figure.setup(_home if side == 0 else _away, side == 0, player.position == "G", _prints)
	figure.become(player)
	add_child(figure)
	figure.posed.connect(_on_posed.bind(figure))
	return figure


func _draw_state(delta: float) -> void:
	var ahead := _time
	var rate := 0.0 if _paused else float(_speed)
	var puck_position := sim.puck_seen(ahead)
	var holder: SkaterFigure
	var held_by := sim.puck_holder()
	for skater in sim.skaters:
		var figure: SkaterFigure = _figures[skater.player.id]
		figure.show_skater(skater, sim, ahead, delta, rate)
		if skater == held_by:
			holder = figure
	_crew.show_crew(sim, ahead, delta, rate)
	_show_benches(delta, rate)
	_nets.advance(delta * rate)
	_spray.speed_scale = rate
	var spot := _handle_puck(holder, Vector2(puck_position.x, puck_position.z), puck_position.y, ahead, delta * rate, rate)
	_puck.place(Vector3(spot.x, puck_position.y, spot.y) + _nets.give(puck_position), sim.puck_vel, holder != null, delta * rate)
	# The officials have the puck until it's dropped.
	var left := sim.time_to_faceoff() - _time
	_puck.visible = not sim.is_finished() and not sim.is_covered() and Rink.is_inside(puck_position) and (sim.phase != MatchDirector.Phase.LINE_UP or left < DROP_TIME)
	if sim.phase == MatchDirector.Phase.LINE_UP:
		_puck.position.y += maxf(4.9 * (DROP_TIME * DROP_TIME - pow(DROP_TIME - left, 2.0)), 0.0)

	_move_camera(delta)
	# The building erupts for a home goal and only the visiting fans react to an away goal.
	_bowl.cheer(1.0 if sim.celebrating == 0 else (0.12 if sim.celebrating == 1 else 0.0), delta * rate)
	_bowl.set_score("%s %d   %s %d" % [_away.id, sim.goals[1], _home.id, sim.goals[0]])

	_scorebug.update(sim, delta, rate)
	_desk.update(delta, rate)


## Everyone who isn't on the ice, and the gates for those coming and going.
func _show_benches(delta: float, rate: float) -> void:
	var skating := {}
	var at_gates: Array[Vector2] = []
	for skater in sim.skaters:
		skating[skater.player.id] = true
		if skater.leaving:
			at_gates.append(skater.pos)
	for side in 2:
		for player: Player in sim.dressed[side]:
			if skating.has(player.id):
				continue
			var figure: SkaterFigure = _figures[player.id]
			var place := sim.resting_place(player, side)
			figure.visible = not place.is_empty()
			if place.is_empty():
				continue
			var gesture := ""
			if not place["in_box"] and sim.celebrating == side:
				gesture = "cheer"
			elif not place["in_box"] and sim.stoppage and sim.stoppage.saluting == side:
				gesture = "bench_tap"
			figure.rest(place["spot"], place["standing"], gesture, delta, rate)
			if figure.is_walking() or (place["in_box"] and place["standing"]):
				at_gates.append(Vector2(figure.position.x, figure.position.z))
	_rink.swing_gates(at_gates, delta * rate)


## Where to draw the puck: moved by a stick, or on its own way.
func _handle_puck(holder: SkaterFigure, there: Vector2, height: float, ahead: float, time: float, rate: float) -> Vector2:
	_frame_time = time
	var getter := sim.puck_getter()
	if holder:
		_passer = holder
	for skater in sim.skaters:
		var figure: SkaterFigure = _figures[skater.player.id]
		if figure == holder:
			var body := skater.was_vel.lerp(skater.vel, clampf(ahead / MatchDirector.STEP, 0.0, 1.0))
			if holder != _puck_holder:
				_handling.start(_puck_at, _puck_speed, hash([skater.player.id, sim.period, int(sim.clock * 10.0)]))
			var rest := figure.puck_spot()
			_handling.advance(skater, sim, Vector2(rest.x, rest.z), figure.forehand(), figure.stretched(), body, figure.turning(), time, rate)
			figure.stretch(_handling.stretch, _handling.lift, time, PuckHandling.STRETCH_SPEED if _handling.mode == PuckHandling.Mode.SET else 30.0)
		elif figure == _passer and sim.phase == MatchDirector.Phase.PLAY and rate < PuckHandling.PLAIN_SPEED:
			var after := _handling.follow(time)
			figure.stretch(after, 0.0, time, 4.0)
			if after == Vector2.ZERO:
				_passer = null
		elif skater == getter and height < 0.5 and rate < PuckHandling.PLAIN_SPEED:
			figure.stretch(_reach_for(figure, skater), 0.0, time, 6.0)
		elif absf(skater.pos.x) > PuckMotion.GOAL_LINE - 2.0 and skater.role != "G":
			# Nobody holds his blade through the net.
			var spot := figure.puck_spot()
			var blade := Vector2(spot.x, spot.z)
			figure.stretch((PuckMotion.out_of_net(blade) - blade) * 1.2, 0.0, time, 6.0)
		else:
			figure.stretch(Vector2.ZERO, 0.0, time, 3.0)
	if holder:
		_puck_holder = holder
		_puck_shift = Vector2.ZERO
		_launches = sim.launches
		_sim_puck = there
		return _handling.pos
	if _puck_holder or _launches != sim.launches:
		# Just let go, or knocked somewhere else.
		if _puck_holder:
			_puck_shift = _puck_at - _sim_puck
		_puck_holder = null
		_launches = sim.launches
		_shift_from = _puck_shift
		var end := sim.puck_end()
		_shift_over = maxf(there.distance_to(end) * 0.95, 1.0) if end.is_finite() else 5.0
		_shift_gone = 0.0
		_sim_puck = there
	if sim.phase == MatchDirector.Phase.LINE_UP:
		_shift_from = Vector2.ZERO
	_shift_gone += there.distance_to(_sim_puck)
	_sim_puck = there
	_puck_shift = _shift_from * maxf(1.0 - _shift_gone / _shift_over, 0.0)
	_track_puck(there + _puck_shift, time)
	return _puck_at


## Someone waiting for a pass holds his blade where the puck will come by.
func _reach_for(figure: SkaterFigure, skater: MatchDirector.Skater) -> Vector2:
	var rest := figure.puck_spot()
	var gap := _puck_at - Vector2(rest.x, rest.z)
	var speed := _puck_speed - skater.vel
	var time := clampf(-gap.dot(speed) / maxf(speed.length_squared(), 0.01), 0.0, 0.6)
	var meet := gap + speed * time
	if time >= 0.6 or meet.length() > PuckHandling.STRETCH * 2.0:
		return Vector2.ZERO
	return meet.limit_length(PuckHandling.STRETCH) * smoothstep(0.6, 0.3, time)


func _track_puck(spot: Vector2, time: float) -> void:
	if time > 0.0:
		_puck_speed = (spot - _puck_at) / time
	_puck_at = spot


## Players are posed after _draw_state, so a puck that lies on a blade goes along with it within the same frame.
func _on_posed(figure: SkaterFigure) -> void:
	if figure == _puck_holder:
		var blade := figure.blade_spot()
		var spot := PuckMotion.out_of_net(_handling.seen(Vector2(blade.x, blade.z)))
		_track_puck(spot, _frame_time)
		_puck.position = Vector3(spot.x, _puck.position.y, spot.y)


func _move_camera(delta: float) -> void:
	_broadcast.update(sim, _crew.along_with(_figures), delta, 0.0 if _paused else float(_speed), _time)
	for figure: SkaterFigure in _figures.values():
		figure.show_number(not _broadcast.is_close() and not _broadcast.ice_level)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for margin: String in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + margin, 16)
	layer.add_child(root)

	_scorebug = Scorebug.create(_on_tv, _home, _away)
	layer.add_child(_scorebug)
	_desk = TvDesk.new()
	_desk.setup(sim, _on_tv, _home, _away, _scorebug)
	layer.add_child(_desk)
	_desk.begin(_opening == null)
	# The buttons make room for a score graphic at the bottom.
	var across := Control.SIZE_SHRINK_END if _scorebug.is_low() else Control.SIZE_SHRINK_CENTER
	var down := Control.SIZE_SHRINK_BEGIN if _scorebug.is_low() else Control.SIZE_SHRINK_END
	_controls = HBoxContainer.new()
	_controls.size_flags_horizontal = across
	_controls.size_flags_vertical = down
	root.add_child(_controls)
	if _scorebug.is_low():
		# Up there the crowd is behind them.
		var backing := StyleBoxFlat.new()
		backing.bg_color = Color(0.03, 0.04, 0.07, 0.8)
		backing.set_corner_radius_all(6)
		backing.set_expand_margin_all(6)
		_controls.draw.connect(func() -> void: _controls.draw_style_box(backing, Rect2(Vector2.ZERO, _controls.size)))
	var pause := Button.new()
	pause.text = "Pause"
	pause.pressed.connect(func() -> void:
		_paused = not _paused
		pause.text = "Play" if _paused else "Pause")
	_controls.add_child(pause)
	var group := ButtonGroup.new()
	for speed in SPEEDS:
		var button := Button.new()
		button.text = "%dx" % speed
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = speed == _speed
		button.pressed.connect(func() -> void: _speed = speed)
		_controls.add_child(button)
	var view := Button.new()
	view.text = "Ice level"
	view.toggle_mode = true
	view.toggled.connect(func(on: bool) -> void: _broadcast.ice_level = on)
	_controls.add_child(view)
	var skip := Button.new()
	skip.text = "Skip to end"
	skip.pressed.connect(func() -> void:
		_replays.stop()
		sim.skip_to_end()
		_crew.place(sim)
		_draw_state(0.0)
		_show_end())
	_controls.add_child(skip)

	_continue = Button.new()
	_continue.text = "Continue"
	_continue.custom_minimum_size = Vector2(200, 44)
	_continue.size_flags_horizontal = across
	_continue.size_flags_vertical = down
	_continue.pressed.connect(func() -> void: finished.emit(sim.result))
	_continue.hide()
	root.add_child(_continue)
