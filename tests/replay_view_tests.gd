extends "res://tests/test_base.gd"
## Checks the TV replays of goals and penalties: that they show what was on screen, change nothing about the match, and
## can be interrupted at any time. Run from the project folder with:
##   godot --headless --path . --script res://tests/replay_view_tests.gd
## Add -- same, shown, interrupted, choices, ends, cameras or fouls to run only that part.

const FRAME := 1.0 / 60.0
const MOST_MEGABYTES := 14.0

var _league: League


func _initialize() -> void:
	var parts := {"same": _test_same, "shown": _test_shown, "interrupted": _test_interrupted, "choices": _test_choices, "ends": _test_ends, "cameras": _test_cameras, "fouls": _test_fouls}
	var wanted := OS.get_cmdline_user_args()
	_league = _new_league(9)
	await process_frame
	root.size = Vector2i(1280, 720)
	for part: String in parts:
		if wanted.is_empty() or part in wanted:
			await (parts[part] as Callable).call()
	_finish()


# --- Helpers ---

func _view(game_seed := 5, choice := "all") -> Match3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	var home := _league.teams[0]
	var away := _league.teams[7]
	var view := Match3D.new()
	view.setup(home, away, _league.rules, GameSim.play(home, away, _league.rules, rng, true), _league.sponsors)
	root.add_child(view)
	view.set_process(false)
	view._replays._choice = choice
	return view


## The places in the director's list where something happens.
func _moments(sim: MatchDirector, what: String) -> Array[int]:
	var found: Array[int] = []
	for i in sim._moments.size():
		if (sim._moments[i]["plays"] as Array).any(func(play: Dictionary) -> bool: return play["play"] == what):
			found.append(i)
	return found


## Plays on without drawing until shortly before a moment.
func _go_near(view: Match3D, number: int, before := 8.0) -> void:
	var sim := view.sim
	var moment: Dictionary = sim._moments[number]
	while not sim.is_finished() and (sim.period < int(moment["period"]) or (sim._next <= number and float(moment["time"]) - sim._now > before)):
		sim.step()
		view._replays.notice(sim)


func _frame(view: Match3D, delta := FRAME) -> void:
	view._process(delta)
	await process_frame


## Watches until a replay is in this state. Returns false if that takes too long.
func _until(view: Match3D, state: Replays.State, seconds := 24.0) -> bool:
	for i in int(seconds / FRAME):
		if view._replays.state == state:
			return true
		await _frame(view)
	return view._replays.state == state


## Everything the match knows, to compare two of them.
func _print_of(view: Match3D) -> int:
	var sim := view.sim
	var all := [sim.phase, sim.clock, sim._now, sim._wait, sim._next, sim.goals, sim.shots, sim.puck, sim.puck_vel, sim.puck_height, sim._look.state, view._time]
	for skater in sim.skaters:
		all.append_array([skater.player.id, skater.pos, skater.vel, skater.facing, skater.down, skater.mood])
	return hash(all)


## How everyone is drawn.
func _look_of(view: Match3D) -> Array[Vector3]:
	var found: Array[Vector3] = [view._puck.position]
	for skater in view.sim.skaters:
		var figure: SkaterFigure = view._figures[skater.player.id]
		var skeleton: Skeleton3D = view._replays.recorder._skeletons[skater.player.id]
		found.append(figure.position)
		for bone in skeleton.get_bone_count():
			var turn := skeleton.get_bone_pose_rotation(bone)
			found.append(Vector3(turn.x, turn.y, turn.z))
	return found


func _click(view: Match3D, at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = true
	view._replays._input(event)


func _press(view: Match3D, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	view._replays._input(event)


# --- The match doesn't notice ---

func _test_same() -> void:
	var with_replays := _view()
	var without := _view(5, "off")
	var different := 0
	var steps := 0
	var furthest := 0.0
	var puck_off := 0.0
	var replays := 0
	var numbers := _moments(with_replays.sim, "goal").slice(0, 2)
	numbers.append(_moments(with_replays.sim, "penalty")[1])
	numbers.sort()
	for number in numbers:
		_go_near(with_replays, number)
		_go_near(without, number)
		for i in int(16.0 / FRAME):
			var is_live := true
			with_replays._process(FRAME)
			if with_replays._replays.is_showing():
				replays += 1
				while with_replays._replays.is_showing():
					await process_frame
					with_replays._process(FRAME)
			without._process(FRAME)
			await process_frame
			steps += 1
			if _print_of(with_replays) != _print_of(without):
				different += 1
			if i % 5 == 0:
				var one := _look_of(with_replays)
				var two := _look_of(without)
				puck_off = maxf(puck_off, one[0].distance_to(two[0]))
				for n in range(1, mini(one.size(), two.size())):
					furthest = maxf(furthest, one[n].distance_to(two[n]))
	_check(replays >= 2 and different == 0, "a match with replays goes on exactly like one without (%d replays, %d of %d frames differ)" % [replays, different, steps])
	_check(furthest < 0.02, "and the players are drawn the same after them (at most %.4f apart)" % furthest)
	# How the puck slides onto a stick depends on the blade's pose, which isn't worked out as finely off screen.
	_check(puck_off < 0.2, "and the puck too (at most %.2f m apart for a moment)" % puck_off)
	with_replays.sim.run_to_end()
	without.sim.run_to_end()
	_check(with_replays.sim.goals == without.sim.goals and with_replays.sim.shots == without.sim.shots and with_replays.sim._look.state == without.sim._look.state,
		"the result, the shots and the random numbers are the same at the end")
	with_replays.free()
	without.free()


# --- It shows what was on screen ---

func _test_shown() -> void:
	var view := _view()
	var replays := view._replays
	_go_near(view, _moments(view.sim, "goal")[0])
	var seen := []
	while replays.state == Replays.State.LIVE and seen.size() < 1500:
		view._process(FRAME)
		await process_frame
		var skater := view.sim.skaters[3]
		var id := skater.player.id
		var skeleton: Skeleton3D = replays.recorder._skeletons[id]
		var figure: SkaterFigure = view._figures[id]
		seen.append({"time": replays.recorder.now, "id": id, "place": figure.position, "puck": view._puck.position})
		# Read after the pose is finished, like the recorder does.
		if not skeleton.skeleton_updated.is_connected(_note_hand):
			for other: int in replays.recorder._skeletons:
				var bones: Skeleton3D = replays.recorder._skeletons[other]
				if bones.skeleton_updated.is_connected(_note_hand):
					bones.skeleton_updated.disconnect(_note_hand)
			skeleton.skeleton_updated.connect(_note_hand.bind(skeleton, view))
	_check(await _until(view, Replays.State.SHOWING), "a goal is replayed")
	var clip: ReplayClip = replays.current["clip"]
	var worst := 0.0
	var worst_hand := 0.0
	var count := 0
	for look: Dictionary in seen:
		var time: float = look["time"]
		if time < clip.start() or time > clip.end() or not clip.has_puck(time):
			continue
		count += 1
		clip.show(view, time, null)
		var figure: SkaterFigure = view._figures[look["id"]]
		worst = maxf(worst, maxf(figure.position.distance_to(look["place"]), view._puck.position.distance_to(look["puck"])))
		for hand: Array in _hands:
			if is_equal_approx(hand[0], time) and hand[1] == replays.recorder._skeletons[look["id"]]:
				worst_hand = maxf(worst_hand, (hand[1] as Skeleton3D).get_bone_global_pose(hand[2]).origin.distance_to(hand[3]))
	_check(count > 200 and worst < 0.03, "players and puck are where they were on screen (%d frames, at most %.3f m off)" % [count, worst])
	_check(not _hands.is_empty() and worst_hand < 0.02, "and so are their joints (at most %.3f m off)" % worst_hand)
	var memory := replays.memory()
	_check(clip.end() - clip.start() < ReplayRecorder.SECONDS, "the recording is short")
	_check(float(memory["recording"]) / 1e6 < MOST_MEGABYTES, "and small (%.1f MB, %.1f MB in the list)" % [memory["recording"] / 1e6, memory["list"] / 1e6])
	for i in int(20.0 / FRAME):
		await _frame(view)
	_check(replays.recorder.frames[-1].time - replays.recorder.frames[0].time <= ReplayRecorder.SECONDS + 0.1, "old frames are thrown away")
	view.free()


var _hands := []


func _note_hand(skeleton: Skeleton3D, view: Match3D) -> void:
	if view._replays.state != Replays.State.LIVE or view._replays.recorder._open == null:
		return
	var bone := skeleton.get_bone_count() - 1
	_hands.append([view._replays.recorder.now, skeleton, bone, skeleton.get_bone_global_pose(bone).origin])


# --- Interrupting one ---

func _test_interrupted() -> void:
	var view := _view()
	var replays := view._replays
	var sim := view.sim
	var goals := _moments(sim, "goal")
	_go_near(view, goals[0], 7.0)
	await _until(view, Replays.State.SHOWING)
	var before := _print_of(view)
	_check(replays._camera.current and view._desk.third.is_replay() and replays._graphics._skip.visible, "a replay has its own camera, a tag and a way to skip it")
	# Pause keeps it where it is, and the button for it doesn't skip.
	for i in 60:
		await _frame(view)
	var pause: Button = view._controls.get_child(0)
	_click(view, pause.get_global_rect().get_center())
	_check(replays.is_showing(), "clicking Pause doesn't skip it")
	pause.pressed.emit()
	var time := replays.time
	for i in 30:
		await _frame(view)
	_check(replays.time == time and replays.is_showing(), "Pause stops the replay")
	pause.pressed.emit()
	await _frame(view)
	_check(replays.time > time, "and Play goes on with it")
	_press(view, KEY_SPACE)
	_check(not replays.is_showing() and view._camera.current and _print_of(view) == before, "any key skips it, and the match is where it was")
	for i in 60:
		await _frame(view)
	_check(replays.state == Replays.State.LIVE and sim.phase != MatchDirector.Phase.PLAY, "it doesn't come back")

	_go_near(view, goals[1], 7.0)
	await _until(view, Replays.State.SHOWING)
	_click(view, Vector2(400, 300))
	_check(not replays.is_showing(), "so does a click")
	# Picking it from the list.
	view._paused = true
	replays.pick(replays.kept.size() - 1)
	await _until(view, Replays.State.SHOWING, 3.0)
	before = _print_of(view)
	_check(replays.is_showing(), "a goal can be picked from the list, even in a pause")
	_check(await _until(view, Replays.State.LIVE, 30.0) and _print_of(view) == before and view._paused, "it ends by itself, and the match is still paused")
	view._paused = false

	_go_near(view, goals[2], 7.0)
	await _until(view, Replays.State.SHOWING)
	view._speed = 8
	await _frame(view)
	_check(not replays.is_showing(), "a high speed ends it")
	view._speed = 1

	_go_near(view, goals[3], 7.0)
	await _until(view, Replays.State.SHOWING)
	var skip: Button = view._controls.get_child(view._controls.get_child_count() - 1)
	skip.pressed.emit()
	for i in 10:
		await _frame(view)
	_check(sim.is_finished() and not replays.is_showing() and view._camera.current and view._continue.visible and sim.goals == sim.result.goals, "Skip to end works during one")
	replays.pick(0)
	await _until(view, Replays.State.SHOWING, 3.0)
	_check(replays.is_showing(), "and goals can be watched again after the match")
	view.free()
	await process_frame
	_check(true, "leaving the match during one does no harm")


# --- When there is one ---

func _test_choices() -> void:
	var was := Replays.choice()
	for choice in Replays.CHOICES:
		Replays.set_choice(choice)
		_check(Replays.choice() == choice, "the setting \"%s\" is kept" % choice)
	Replays.set_choice(was)
	for case: Array in [["off", "goal", 1, false], ["goals", "goal", 1, true], ["goals", "penalty", 1, false], ["all", "goal", 2, true], ["all", "goal", 4, false], ["all", "goal", 16, false]]:
		var view := _view(5, case[0])
		view._speed = case[2]
		_go_near(view, _moments(view.sim, case[1])[1], 7.0 * int(case[2]))
		var came := false
		for i in int(16.0 / FRAME):
			await _frame(view)
			came = came or view._replays.is_showing()
			if came:
				break
		_check(came == case[3], "%s at %dx with \"%s\": %s" % [case[1], case[2], case[0], "a replay" if case[3] else "no replay"])
		if case[0] == "off":
			_check(view._replays.kept.size() == 1, "but it's in the list")
		view.free()
	# Long frames, as on a slow PC.
	var slow := _view()
	_go_near(slow, _moments(slow.sim, "goal")[0], 7.0)
	var shown := 0
	for i in 520:
		await _frame(slow, 0.07)
		shown += int(slow._replays.is_showing())
	_check(shown > 50 and slow._replays.state == Replays.State.LIVE, "it works at 14 frames a second too")
	slow.free()


# --- The end of a period or a match ---

func _test_ends() -> void:
	var tried := 0
	for game_seed in range(1, 60):
		var view := _view(game_seed)
		var sim := view.sim
		if sim.result.decided_in == "OT":
			var goal: int = _moments(sim, "goal")[-1]
			_go_near(view, goal, 7.0)
			var came := await _until(view, Replays.State.SHOWING)
			_check(came and not sim.is_finished(), "an overtime winner is replayed before the match ends")
			await _until(view, Replays.State.LEAVING, 30.0)
			for i in int(8.0 / FRAME):
				await _frame(view)
			_check(sim.is_finished() and view._continue.visible and sim.goals == sim.result.goals and view._replays.state == Replays.State.LIVE, "and then the match ends as usual")
			tried += 1
		view.free()
		if tried == 1:
			break
	_check(tried == 1, "there was an overtime winner to look at")
	# A penalty right after a goal: the second one is told about while the first is still on.
	var other := _view()
	_go_near(other, _moments(other.sim, "goal")[0], 7.0)
	await _until(other, Replays.State.COMING)
	other._replays._waiting.append({"what": "penalty", "play": {"play": "penalty", "side": 0, "player": other.sim.skaters[1].player.id, "minutes": 2, "foul": "tripping"}, "called_at": other._replays.recorder.now - 2.0,
		"hit_at": other._replays.recorder.now - 2.4, "guilty": other.sim.skaters[1].player.id, "victim": other.sim.skaters[7].player.id, "at": 0.0, "clock": 100.0, "period": "P1"})
	await _until(other, Replays.State.LEAVING, 30.0)
	var second := await _until(other, Replays.State.SHOWING, 4.0) or other._replays.left_out.has("no camera could see it")
	_check(second, "a second one close behind waits for its turn")
	other.free()


# --- The cameras ---

func _test_cameras() -> void:
	var kinds := {}
	var seen := {"shots": 0, "unsafe": 0, "moments": 0, "puck": 0, "longest": 0.0, "goals": 0, "missing": 0, "covered": 0}
	for game_seed: int in [5, 6]:
		var view := _view(game_seed, "goals")
		var replays := view._replays
		for number in _moments(view.sim, "goal").slice(0, 3):
			_go_near(view, number, 8.0)
			if not await _until(view, Replays.State.SHOWING, 45.0):
				seen["missing"] += 1
				print("      no replay: ", replays.left_out)
				continue
			seen["goals"] += 1
			var story: Dictionary = replays.current["story"]
			kinds[story["kind"]] = int(kinds.get(story["kind"], 0)) + 1
			var angles := ReplayAngles.new(replays.current["clip"], view._broadcast.place)
			var total := 0.0
			for shot in replays.shots:
				total += shot.length()
				seen["shots"] += 1
				var time := shot.starts
				while time < shot.ends:
					if not angles.is_safe(shot.place_at(time), time):
						seen["unsafe"] += 1
					if not shot.is_close and time > float(story["shot_at"]) - 0.5 and time < float(story["in_at"]):
						seen["moments"] += 1
						seen["puck"] += int(angles.sees(shot, angles._clip.puck_at(time), time))
					time += 0.1
			seen["longest"] = maxf(seen["longest"], total)
			replays.stop()
		view.free()
	print("      ", kinds, " ", seen)
	_check(seen["missing"] == 0 and seen["shots"] >= int(seen["goals"]) * 2, "every goal gets a replay with two or three cameras")
	_check(seen["unsafe"] == 0, "no camera is in the boards, the net or a player")
	_check(seen["puck"] > seen["moments"] * 0.8, "the puck can be seen from the shot to the net (%d of %d moments)" % [seen["puck"], seen["moments"]])
	_check(seen["longest"] < 20.0, "none is too long (%.1f s)" % seen["longest"])


# --- Fouls ---

func _test_fouls() -> void:
	var called := 0
	var landed := 0
	var early := 0
	for game_seed in range(20, 26):
		var rng := RandomNumberGenerator.new()
		rng.seed = game_seed
		var home := _league.teams[game_seed % 32]
		var away := _league.teams[(game_seed + 11) % 32]
		var sim := MatchDirector.new(home, away, _league.rules, GameSim.play(home, away, _league.rules, rng, true))
		var was := sim.phase
		var waited := 0.0
		while not sim.is_finished():
			sim.step()
			if sim.phase == MatchDirector.Phase.WHISTLE:
				waited = 0.0 if was != sim.phase else waited + MatchDirector.STEP
				if is_equal_approx(waited, 0.5) and (sim._stop["plays"] as Array).any(func(play: Dictionary) -> bool: return play["play"] in ["penalty", "fight"]):
					called += 1
					var foul := sim.foul_play.latest
					if foul and foul.number == sim._next and foul.has_landed():
						landed += 1
						early += int(foul.since > (FoulPlay.EARLIEST_BOTH if foul.is_mutual else FoulPlay.EARLIEST) + 0.7)
			was = sim.phase
		if sim.goals != sim.result.goals:
			_failures += 1
	_check(landed > called * 0.7, "most fouls are acted out (%d of %d)" % [landed, called])
	_check(early == 0, "and always just before the whistle")
