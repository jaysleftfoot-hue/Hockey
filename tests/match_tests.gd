extends "res://tests/test_base.gd"
## Checks MatchDirector: that a watched game shows exactly what GameSim decided, and that players and
## puck move like they could on real ice. Run from the project folder with:
##   godot --headless --path . --script res://tests/match_tests.gd
## Add -- games, playoffs, rules, skipping or camera to run only that part.

const GAMES := 18


func _initialize() -> void:
	var parts := {"games": _test_games, "playoffs": _test_playoffs, "rules": _test_odd_rules, "skipping": _test_skipping, "camera": _test_camera}
	var wanted := OS.get_cmdline_user_args()
	for part: String in parts:
		if wanted.is_empty() or part in wanted:
			await (parts[part] as Callable).call()
	_finish()


## Acts out one game and returns what was seen.
func _follow(home: Team, away: Team, rules: Dictionary, game_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed
	var result := GameSim.play(home, away, rules, rng, true)
	var sim := MatchDirector.new(home, away, rules, result)
	var seen := {"result": result, "sim": sim, "goals": [], "crowded": 0, "steps": 0, "wrong_ice": 0, "checks": 0, "fast": 0, "far": 0, "puck_jumps": 0, "held": 0, "longest": 0, "lost": 0, "boxed": 0,
		"late": 0, "furthest": 0.0, "touching": 0, "hurried": 0, "moods": {}, "goal_pause": 0, "trace": 0}
	var recorded := {}
	for play in result.plays:
		recorded[play["play"]] = int(recorded.get(play["play"], 0)) + 1
	seen["recorded"] = recorded
	var expected: Array = [[], []]
	var last_change := 0
	var before: Array[int] = [0, 0]
	var puck := sim.puck
	var dead := 0
	while not sim.is_finished() and int(seen["steps"]) < 400_000:
		var was := sim.phase
		var period := sim.period
		var here: Array = [[], []]
		if was == MatchDirector.Phase.LINE_UP:
			for skater in sim.skaters:
				if not skater.leaving:
					here[skater.side].append(skater.player.id)
		sim.step()
		seen["steps"] += 1
		dead = dead + 1 if sim.phase != MatchDirector.Phase.PLAY else 0
		var pause := "goal_pause" if sim.stoppage and sim.stoppage.pause == Stoppage.HUG_ENDS else "longest"
		seen[pause] = maxi(seen[pause], dead)
		if sim.stoppage:
			_watch_stoppage(sim, seen)
		for side in 2:
			if sim.goals[side] > before[side] and not sim.is_finished():
				seen["goals"].append([sim.period, side, sim.scorer.id, sim._length - sim.clock])
		before = sim.goals.duplicate()
		if sim.phase == MatchDirector.Phase.PLAY and was == MatchDirector.Phase.PLAY and period == sim.period:
			if puck.distance_to(sim.puck) > 60.0 * MatchDirector.STEP:
				seen["puck_jumps"] += 1
			seen["held"] += 1 if sim.carrier else 0
		puck = sim.puck
		for skater in sim.skaters:
			if skater.vel.length() > 11.0:
				seen["fast"] += 1
			if absf(skater.pos.x) > 30.5 or absf(skater.pos.y) > 13.2:
				seen["far"] += 1
		if int(seen["steps"]) % 10 == 0:
			_count_lost(sim, seen)
		if sim.skaters.size() > 22:
			seen["crowded"] += 1
		# When the puck is dropped, exactly the players the engine has on the ice are there. The next change may start at once after it.
		if was == MatchDirector.Phase.LINE_UP and sim.phase == MatchDirector.Phase.PLAY:
			var time: float = sim._moments[sim._next - 1]["time"]
			while last_change < result.plays.size():
				var play: Dictionary = result.plays[last_change]
				if int(play["period"]) > sim.period or (play["period"] == sim.period and float(play["time"]) > time):
					break
				if play["play"] == "change":
					expected[play["side"]] = play["players"] + ([play["goalie"]] if play["goalie"] else [])
				last_change += 1
			for side in 2:
				here[side].sort()
				var wanted: Array = (expected[side] as Array).duplicate()
				wanted.sort()
				seen["checks"] += 1
				if here[side] != wanted:
					seen["wrong_ice"] += 1
	return seen


## Between whistles nobody moves too fast or through anyone else, and everyone is where he should be when the puck drops.
func _watch_stoppage(sim: MatchDirector, seen: Dictionary) -> void:
	for i in sim.skaters.size():
		var one := sim.skaters[i]
		seen["moods"][one.mood] = int(seen["moods"].get(one.mood, 0)) + 1
		if one.vel.length() > 9.5 and sim.stoppage.time > 1.5:
			seen["hurried"] += 1
		seen["trace"] = hash([seen["trace"], one.player.id, one.pos, one.facing, one.mood])
		if sim.phase == MatchDirector.Phase.LINE_UP and sim.time_to_faceoff() <= MatchDirector.STEP and not one.leaving:
			var off := one.pos.distance_to(sim.faceoff_position(one))
			seen["furthest"] = maxf(seen["furthest"], off)
			seen["late"] += 1 if off > (1.5 if one.role == "G" else 1.0) else 0
		for j in range(i + 1, sim.skaters.size()):
			var two := sim.skaters[j]
			if not sim._is_at_gate(one) and not sim._is_at_gate(two) and absf(one.pos.y) < 12.0 and absf(two.pos.y) < 12.0 and sim.stoppage.time > 0.5 and one.pos.distance_to(two.pos) < 0.3:
				seen["touching"] += 1


## Everyone in uniform is in exactly one place: on the ice, on a seat of his own, in the penalty box, or hurt.
func _count_lost(sim: MatchDirector, seen: Dictionary) -> void:
	var taken := {}
	var skating := {}
	for skater in sim.skaters:
		if skating.has(skater.player.id):
			seen["lost"] += 1
		skating[skater.player.id] = true
	for side in 2:
		for player: Player in sim.dressed[side]:
			var place := sim.resting_place(player, side)
			if skating.has(player.id):
				# Someone on his way to the box has a place there already.
				seen["lost"] += 1 if not place.is_empty() and not place["in_box"] else 0
				continue
			if place.is_empty():
				seen["lost"] += 0 if sim._gone.has(player.id) else 1
				continue
			seen["boxed"] += 1 if place["in_box"] else 0
			# With absurdly many penalties the last seat in the box is shared.
			var is_shared: bool = place["in_box"] and (place["standing"] or place["spot"] == Benches.box_seat(side, Benches.BOX_SEATS - 1))
			if taken.has(place["spot"]) and not is_shared:
				seen["lost"] += 1
			taken[place["spot"]] = true


func _goals_match(seen: Dictionary) -> bool:
	var result: GameResult = seen["result"]
	var shown: Array = seen["goals"]
	if shown.size() != result.scoring.size():
		return false
	for i in shown.size():
		var goal := result.scoring[i]
		if shown[i][0] != goal["period"] or shown[i][1] != goal["side"] or shown[i][2] != goal["scorer"] or absf(float(shown[i][3]) - float(goal["time"])) > 0.1:
			return false
	return true


## Everything recorded was acted out, except what is only a note about the lineup or the end.
func _all_acted(seen: Dictionary) -> bool:
	var sim: MatchDirector = seen["sim"]
	for what: String in seen["recorded"]:
		if what in ["period", "change", "final", "injury", "tactics"]:
			continue
		if sim.acted.get(what, 0) != seen["recorded"][what]:
			print("      %s: %d recorded, %d shown" % [what, seen["recorded"][what], sim.acted.get(what, 0)])
			return false
	return true


func _test_games() -> void:
	var league := _new_league(2)
	var all: Array = []
	all.resize(GAMES)
	var start := Time.get_ticks_msec()
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
		all[i] = _follow(league.teams[i % 16], league.teams[(i + 3 + i / 16) % 16], league.rules, i + 100), GAMES, 6)
	WorkerThreadPool.wait_for_group_task_completion(work)
	var took := Time.get_ticks_msec() - start
	var totals := {"goals": true, "acted": true, "shots": true, "finished": true, "wrong_ice": 0, "checks": 0, "fast": 0, "far": 0, "crowded": 0, "puck_jumps": 0, "steps": 0, "held": 0, "longest": 0, "lost": 0, "boxed": 0, "late": 0, "furthest": 0.0, "touching": 0, "hurried": 0, "goal_pause": 0}
	var moods := {}
	var jumps: Array[float] = []
	var misplaced: Array[float] = []
	var plays := 0
	for seen: Dictionary in all:
		var sim: MatchDirector = seen["sim"]
		totals["finished"] = totals["finished"] and sim.is_finished()
		totals["goals"] = totals["goals"] and _goals_match(seen)
		totals["acted"] = totals["acted"] and _all_acted(seen)
		for key: String in ["wrong_ice", "checks", "fast", "far", "crowded", "puck_jumps", "steps", "held", "lost", "boxed", "late", "touching", "hurried"]:
			totals[key] += seen[key]
		for key: String in ["longest", "goal_pause", "furthest"]:
			totals[key] = maxf(totals[key], seen[key])
		moods.merge(seen["moods"])
		jumps.append_array(sim.jumps)
		misplaced.append_array(sim.shot_errors)
		plays += sim._moments.size()
	_check(totals["finished"], "watched games reach the end")
	_check(totals["goals"], "every goal is shown at the right time, by the right player")
	_check(totals["acted"], "every recorded play is acted out")
	_check(totals["wrong_ice"] == 0, "the right players are on the ice at every faceoff (%d checked)" % totals["checks"])
	_check(totals["fast"] == 0 and totals["far"] == 0, "nobody skates impossibly fast or leaves the rink")
	_check(totals["puck_jumps"] < GAMES * 2, "and it never moves too fast to follow (%d times in %d games)" % [totals["puck_jumps"], GAMES])
	_check(totals["lost"] == 0 and totals["boxed"] > 0, "everyone who isn't playing is on the bench or in the penalty box (%d mistakes)" % totals["lost"])
	_check(totals["late"] == 0, "everyone is in his place at every faceoff (at most %.2f m off)" % totals["furthest"])
	_check(totals["touching"] < GAMES * 5 and totals["hurried"] == 0, "between whistles players keep out of each other's way (%d close calls) and nobody rushes (%d times)" % [totals["touching"], totals["hurried"]])
	_check(totals["longest"] * MatchDirector.STEP < 11.7 and totals["goal_pause"] * MatchDirector.STEP < 14.2, "no pause is too long (%.1f s, or %.1f s after a goal)" % [totals["longest"] * MatchDirector.STEP, totals["goal_pause"] * MatchDirector.STEP])
	var missing: Array[String] = []
	for mood: String in ["hug", "tap", "tap_right", "pat", "shove", "shake", "slump", "tired", "lined_up", "draw", "cover", "raise"]:
		if not moods.has(mood):
			missing.append(mood)
	_check(missing.is_empty(), "players hug, shove, tap gloves and catch their breath %s" % ", ".join(missing))
	var again := _follow(league.teams[0], league.teams[3], league.rules, 100)
	_check(again["trace"] == all[0]["trace"], "the same game always plays out the same way between whistles")
	jumps.sort()
	misplaced.sort()
	var big := jumps.filter(func(jump: float) -> bool: return jump > 2.0).size()
	_check(big < plays * 0.01, "the puck gets where it has to be without jumping (%d of %d plays over 2 m)" % [big, plays])
	_check(misplaced[misplaced.size() * 9 / 10] < 3.0, "shots come from where the engine says")
	print("      jumps: %d, longest %.1f m; shot places: half within %.1f m, 90%% within %.1f m, worst %.1f m" % [
		jumps.size(), jumps[-1] if not jumps.is_empty() else 0.0, misplaced[misplaced.size() / 2], misplaced[misplaced.size() * 9 / 10], misplaced[-1]])
	print("      %.0f minutes to watch a game; more than 22 on the ice %.1f%% of the time; %d ms a game" % [
		totals["steps"] * MatchDirector.STEP / 60.0 / GAMES, 100.0 * totals["crowded"] / totals["steps"], took / GAMES])


func _test_playoffs() -> void:
	var league := _new_league(4)
	var fixture := Fixture.new(0, league.teams[0], league.teams[1])
	fixture.series = 0
	var rules := league.game_rules(fixture).merged({"period_minutes": 2, "overtime_minutes": 2}, true)
	var fine := true
	var longest := 0
	for i in 14:
		var seen := _follow(fixture.home, fixture.away, rules, i)
		var sim: MatchDirector = seen["sim"]
		fine = fine and sim.is_finished() and _goals_match(seen) and _all_acted(seen) and sim.result.decided_in != "SO"
		longest = maxi(longest, sim.period)
	_check(fine and longest > 4, "playoff overtime is shown until someone scores (up to %d overtimes)" % (longest - 3))


func _test_odd_rules() -> void:
	var league := _new_league(5)
	var fine := true
	var odd: Array[Dictionary] = [
		{"penalties": 6.0, "fighting": 8.0, "injuries": 30.0}, {"penalties": 0.0, "injuries": 0.0, "period_minutes": 5}, {"periods": 1, "period_minutes": 1},
		{"overtime_minutes": 0, "shootout": false}, {"overtime_skaters": 4, "period_minutes": 3}, {"overtime_skaters": 5, "period_minutes": 2, "shootout": false},
	]
	for changes in odd:
		for i in 2:
			var seen := _follow(league.teams[i], league.teams[i + 5], league.rules.merged(changes, true), i + 7)
			fine = fine and (seen["sim"] as MatchDirector).is_finished() and _goals_match(seen) and _all_acted(seen) and seen["wrong_ice"] == 0 and seen["lost"] == 0
	_check(fine, "games with unusual rules can be watched too")


## Watching or skipping leaves the league exactly as simulating does.
func _test_skipping() -> void:
	var league := _new_league(6)
	SeasonCycle.advance(league)
	league.sim_until(8)
	var copy := _copy(league)
	var fixture := league.next_fixture(league.teams[2])
	league.sim_until(fixture.day)
	copy.sim_until(fixture.day)
	var played := _watch(league, fixture)
	var sim := MatchDirector.new(fixture.home, fixture.away, league.game_rules(fixture), played)
	for i in 2000:
		sim.step()
	sim.skip_to_end()
	var score := sim.goals.duplicate()
	league.sim_day()
	copy.sim_day()
	_check(sim.is_finished() and score == fixture.result.goals and sim.shots == fixture.result.shots, "skipping shows the same final score and shots")
	_check(_state(league) == _state(copy), "watching a game leaves the league exactly as simulating it does")


## Plays the start of a game on screen, frame by frame, and checks that the TV camera behaves.
func _test_camera() -> void:
	var league := LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, 9)
	await process_frame
	root.size = Vector2i(1280, 720)
	for speed: int in [1, 2, 8]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var view := Match3D.new()
		view.setup(league.teams[0], league.teams[7], league.rules, GameSim.play(league.teams[0], league.teams[7], league.rules, rng, true), league.sponsors)
		root.add_child(view)
		await process_frame
		view.set_process(false)
		view._speed = speed
		var broadcast := view._broadcast
		var camera := broadcast.camera
		var screen := root.get_visible_rect().size
		var last := camera.global_transform
		var last_turn := 0.0
		var showing := -1
		var from := Vector3.ZERO
		var held := 0
		var seen := {"cuts": 0, "shortest": INF, "in_play": 0, "jumps": 0, "plays": 0, "puck": 0}
		for frame in 14000 if speed == 1 else 8000:
			view._process(1.0 / 60.0)
			var now := camera.global_transform
			var turn := rad_to_deg(now.basis.get_rotation_quaternion().angle_to(last.basis.get_rotation_quaternion()))
			held += 1
			if broadcast.showing != showing or (showing != 0 and broadcast._shot_from != from):
				if showing > 0:
					seen["shortest"] = minf(seen["shortest"], held / 60.0)
				if broadcast.showing != 0:
					seen["cuts"] += 1
				held = 0
			elif held > 1 and (absf(turn - last_turn) > 0.6 or now.origin.distance_to(last.origin) > 0.01):
				seen["jumps"] += 1
			if view.sim.phase == MatchDirector.Phase.PLAY:
				seen["plays"] += 1
				if broadcast.is_close():
					seen["in_play"] += 1
				var puck := camera.unproject_position(Vector3(view.sim.puck.x, 0.0, view.sim.puck.y))
				if Rect2(Vector2.ZERO, screen).has_point(puck):
					seen["puck"] += 1
			showing = broadcast.showing
			from = broadcast._shot_from
			last = now
			last_turn = turn
		var share: float = 100.0 * seen["puck"] / seen["plays"]
		_check(seen["jumps"] == 0, "at %dx the camera never jerks except at a cut (%d times)" % [speed, seen["jumps"]])
		_check(share > (99.0 if speed < 3 else 90.0), "  and it keeps the puck in the picture (%.1f%% of the time)" % share)
		if speed <= Broadcast.MAX_SPEED:
			_check(seen["cuts"] > 0 and seen["in_play"] == 0 and seen["shortest"] >= 0.95, "  with close-ups after whistles, never during play (%d, the shortest %.1f s)" % [seen["cuts"], seen["shortest"]])
		else:
			_check(seen["cuts"] == 0, "  without any close-ups")
		view.free()
