extends "res://tests/test_base.gd"
## Checks hockey sense: that it is saved, loaded and grows with the years, does in a game what its text says without deciding
## it, and shows in how players and goalies move in the 3D match. Add `-- data`, `sim`, `watch` or `post` for one part.
## Run: godot --headless --path . --script res://tests/sense_tests.gd

const GAMES := 1600
const WATCHED := 20
## Nine of ten shots are taken within this many metres of where the recording has them. Without hockey sense in the 3D match it
## is 2.7 to 3.4 metres, depending on the games.
const CLOSE_ENOUGH := 4.0
const CLEVER := 85
const POOR := 55


func _initialize() -> void:
	var parts := OS.get_cmdline_user_args()
	if parts.is_empty() or "data" in parts:
		_test_made_up()
		_test_saves()
		_test_files()
		_test_career()
		_test_worth()
	if parts.is_empty() or "sim" in parts:
		_test_whole_team()
		_test_parts()
		_test_goalies()
	if parts.is_empty() or "watch" in parts:
		_test_watching()
	if parts.is_empty() or "post" in parts:
		_test_post_clips()
	_finish()


# --- Data ---

func _test_made_up() -> void:
	var players: Array[Player] = []
	for league_seed in 3:
		for team in _new_league(league_seed + 1).teams:
			players.append_array(team.roster)
	var skaters := players.filter(func(player: Player) -> bool: return not player.is_goalie())
	_check(players.all(func(player: Player) -> bool: return player.sense.size() == 4 and Sense.keys_for(player.position).all(func(key: String) -> bool: return player.sense.has(key))),
		"every player has the four parts of his position")
	var most := 0.0
	for key in Sense.keys_for("C"):
		for skill: String in Player.SKATER_RATINGS:
			most = maxf(most, absf(_tied(skaters, key, skill)))
	_check(most < 0.35, "no part is another rating under a new name (strongest tie %.2f)" % most)
	var legs := 0.0
	for key in Sense.keys_for("C"):
		legs = maxf(legs, maxf(absf(_tied(skaters, key, "skating")), absf(_tied(skaters, key, "puck_handling"))))
	_check(legs < 0.2, "speed and hands say little about sense (%.2f)" % legs)
	var slow_and_clever := skaters.filter(func(player: Player) -> bool: return Sense.total(player) >= 77 and player.rating("skating") < 68).size()
	var fast_and_lost := skaters.filter(func(player: Player) -> bool: return Sense.total(player) <= 62 and player.rating("skating") > 78).size()
	_check(slow_and_clever > 5 and fast_and_lost > 5, "there are clever slow players and fast ones with poor sense (%d and %d of %d)" % [slow_and_clever, fast_and_lost, skaters.size()])


## How closely a part of sense follows a rating, from -1 to 1.
func _tied(players: Array, key: String, skill: String) -> float:
	var one: Array = players.map(func(player: Player) -> float: return float(player.sense[key]))
	var two: Array = players.map(func(player: Player) -> float: return player.rating(skill))
	var mean_one := _mean(one)
	var mean_two := _mean(two)
	var both := 0.0
	var spread_one := 0.0
	var spread_two := 0.0
	for i in one.size():
		both += (one[i] - mean_one) * (two[i] - mean_two)
		spread_one += pow(one[i] - mean_one, 2.0)
		spread_two += pow(two[i] - mean_two, 2.0)
	return both / sqrt(spread_one * spread_two)


func _mean(values: Array) -> float:
	var total := 0.0
	for value: float in values:
		total += value
	return total / maxi(values.size(), 1)


func _test_saves() -> void:
	var league := _new_league(4)
	var copy := _copy(league)
	var is_same := true
	for i in league.teams.size():
		for j in league.teams[i].roster.size():
			is_same = is_same and league.teams[i].roster[j].sense == copy.teams[i].roster[j].sense
	_check(is_same, "sense is saved and loaded")
	var old := league.teams[0].roster[0].to_dict()
	old.erase("sense")
	var one := Player.from_dict(old)
	var two := Player.from_dict(old)
	_check(one.sense.size() == 4 and one.sense == two.sense, "a player from an old save gets the same sense every time")


func _test_files() -> void:
	var league := _new_league(4)
	var path := "user://test_sense_%d.csv" % OS.get_process_id()
	RosterFile.write_league(path, league)
	var file := RosterFile.read(path)
	var player := league.teams[0].roster[0]
	var is_same := false
	for label: String in file.squads:
		for entry: Dictionary in file.squads[label]["players"]:
			if entry["last_name"] == player.last_name and entry["first_name"] == player.first_name:
				var read: Dictionary = entry.get("sense", {})
				is_same = is_same or (read.size() == 4 and read.keys().all(func(key: String) -> bool: return int(read[key]) == int(player.sense[key])))
	_check(is_same, "roster files keep sense")
	var plain := FileAccess.open(path, FileAccess.WRITE)
	plain.store_string("team,name,position,age,overall,sense_support\nHFX,Sam Rivers,C,24,80,91\nHFX,Al Berg,D,30,75,\n")
	plain.close()
	file = RosterFile.read(path)
	DirAccess.remove_absolute(path)
	_check(file.player_count() == 2 and file.problems.is_empty(), "files with one column of sense or empty places can be read")


func _test_career() -> void:
	var league := _new_league(4)
	var gains := {"young": [], "old": []}
	var legs: Array = []
	for team in league.teams:
		for player in team.roster:
			if player.is_goalie():
				continue
			for ages: Array in [["young", 19, 25], ["old", 31, 36]]:
				var copy := Player.from_dict(player.to_dict())
				copy.age = ages[1]
				var before := Sense.total(copy)
				while copy.age < int(ages[2]):
					copy.age += 1
					Sense.grow_older(copy, 1, 2000 + copy.age, league.odds["sense"], 0.8)
				gains[ages[0]].append(float(Sense.total(copy) - before))
	_check(_mean(gains["young"]) > 3.0, "young players learn (%+.1f from 19 to 25)" % _mean(gains["young"]))
	_check(_mean(gains["old"]) > -1.0, "and veterans keep it when their legs go (%+.1f from 31 to 36)" % _mean(gains["old"]))


func _test_worth() -> void:
	var league := _new_league(4)
	var player := league.teams[0].roster[0]
	var clever := Player.from_dict(player.to_dict())
	var poor := Player.from_dict(player.to_dict())
	for key: String in player.sense:
		clever.sense[key] = 95
		poor.sense[key] = 45
	_check(clever.overall() == poor.overall(), "it is not part of the overall")
	_check(Trades.player_value(league, clever) > Trades.player_value(league, poor), "but computer teams pay for it")
	_check(Sense.worth(clever) <= Sense.MOST_WORTH and Sense.worth(poor) >= -Sense.MOST_WORTH, "within limits")


# --- In a game ---

## One team against itself with another sense: what is different for the first, per game. `changes` is { key: points }.
func _against_itself(changes: Dictionary, ratings := 0, games := GAMES) -> Dictionary:
	var pairs: Array[Array] = []
	for i in 8:
		var league := _new_league(i + 1)
		var one := league.teams[i]
		var two := _twin(one)
		one.backup_chance = 0.0
		for team: Team in [one, two]:
			for player in team.roster:
				player.form = 0.0
				for key: String in player.sense:
					player.sense[key] = 70 + (int(changes.get(key, 0)) if team == one else 0)
				if team == one and ratings != 0:
					for skill: String in player.ratings:
						player.set_rating(skill, int(player.ratings[skill]) + ratings)
		pairs.append([one, two, league.rules])
	var results: Array[Dictionary] = []
	results.resize(games)
	var play := func(i: int) -> void:
		var pair: Array = pairs[i % 8]
		var us := (i / 8) % 2
		var luck := RandomNumberGenerator.new()
		luck.seed = 900 + i * 31
		var game := GameSim.play(pair[us], pair[1 - us], pair[2], luck)
		var counts := {"wins": float(game.goals[us] > game.goals[1 - us]) - 0.5, "goals": float(game.goals[us] - game.goals[1 - us]), "shots": float(game.shots[us] - game.shots[1 - us]),
			"all_shots": float(game.shots[0] + game.shots[1])}
		for stat: String in ["rushes", "pp"]:
			counts[stat] = float(game.team_stats[us][stat]) - float(game.team_stats[1 - us][stat])
		for stat: String in ["give", "take"]:
			counts[stat] = 0.0
			for side in 2:
				for player: Player in pair[side].roster:
					counts[stat] += float(game.box.get(player.id, {}).get(stat, 0)) * (1.0 if side == 0 else -1.0)
		results[i] = counts
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(play, games, 5))
	var means := {}
	for counts in results:
		for stat: String in counts:
			means[stat] = float(means.get(stat, 0.0)) + float(counts[stat]) / games
	return means


func _twin(team: Team) -> Team:
	var twin := Team.from_dict(JSON.parse_string(JSON.stringify(team.to_dict())))
	twin.id = "TWIN"
	twin.backup_chance = 0.0
	for player in team.roster:
		var copy := Player.from_dict(player.to_dict())
		copy.id += 1000000
		twin.roster.append(copy)
	return twin


func _all_of(position: String, points: int) -> Dictionary:
	var changes := {}
	for key in Sense.keys_for(position):
		changes[key] = points
	return changes


func _test_whole_team() -> void:
	var everyone := _all_of("C", 15)
	everyone.merge(_all_of("G", 15))
	var share := (float(_against_itself(everyone)["wins"]) + 0.5) * 100.0
	_check(share > 54.0 and share < 66.0, "a whole team with 15 points more sense wins more often and still loses often (%.0f%% of its games)" % share)


func _test_parts() -> void:
	var found := _against_itself({"anticipation": 20})
	_check(found["take"] > 0.3 and found["rushes"] < 0.0, "anticipation takes pucks away and gives up rushes (%+.1f and %+.1f a game)" % [found["take"], found["rushes"]])
	found = _against_itself({"support": 20})
	_check(found["rushes"] < 0.0 and found["goals"] > -0.05, "support means fewer rushes, and is still worth having (%+.1f rushes, %+.2f goals)" % [found["rushes"], found["goals"]])
	found = _against_itself({"decisions": 20})
	_check(found["give"] < -0.5 and found["pp"] > 0.0, "good decisions mean fewer giveaways and penalties (%+.1f giveaways, %+.2f power plays)" % [found["give"], found["pp"]])
	_check(HockeySense.pressure(1000.0, 0, true, false) == 0.0 and HockeySense.pressure(100.0, 3, true, false) == 0.0 and HockeySense.pressure(100.0, 1, true, false) == 1.0 and HockeySense.pressure(100.0, 1, false, false) == 0.0,
		"composure only matters late in close games")


func _test_goalies() -> void:
	var found := _against_itself(_all_of("G", 20), 0, GAMES * 2)
	_check(found["goals"] > 0.05 and found["goals"] < 0.8, "a clever goalie saves goals, not games (%.2f a game)" % found["goals"])
	var us := _bench()
	var them := _bench()
	them.goalie_sense[HockeySense.READS] = 1.0
	_check(HockeySense.danger(us, them, "slot", false, 0.0, 0.0) < 1.0 and HockeySense.danger(us, them, "slot", true, 0.0, 0.0) == 1.0, "reading the play helps on passes and not on rebounds")
	them = _bench()
	them.goalie_sense[HockeySense.NERVE] = 1.0
	them.beaten_at = 100.0
	_check(HockeySense.danger(us, them, "slot", false, 0.0, 130.0) < 1.0 and is_equal_approx(HockeySense.danger(us, them, "slot", false, 0.0, 100.0 + HockeySense.SHAKEN), 1.0), "composure helps just after a goal and wears off")
	them = _bench()
	them.goalie_sense[HockeySense.JUDGMENT] = 1.0
	_check(HockeySense.second_chance(them) < 1.0 and HockeySense.freeze(them) > 1.0, "good decisions mean fewer rebounds and more faceoffs")


func _bench() -> GameSim.Bench:
	var bench := GameSim.Bench.new()
	bench.beaten_at = -INF
	return bench


# --- In the 3D match ---

func _test_watching() -> void:
	var is_same := true
	var league := _new_league(3)
	for i in 12:
		var luck := RandomNumberGenerator.new()
		luck.seed = i
		var seen := GameSim.play(league.teams[i], league.teams[i + 1], league.rules, luck, true)
		luck.seed = i
		var unseen := GameSim.play(league.teams[i], league.teams[i + 1], league.rules, luck)
		is_same = is_same and seen.goals == unseen.goals and seen.shots == unseen.shots and seen.box == unseen.box
	_check(is_same, "recording a game doesn't change it")
	var clever := _watch_games(CLEVER)
	var poor := _watch_games(POOR)
	_check(clever["same"] and poor["same"], "clever or not, they act out the goals and shots of the recording")
	_check(clever["start"] < poor["start"] - 0.05, "clever skaters start for a loose puck sooner when the recording leaves them time (%.2f and %.2f seconds, %d and %d times)" % [clever["start"], poor["start"], clever["starts"], poor["starts"]])
	_check(clever["back"] < poor["back"] - 0.1, "and turn back sooner when the puck is lost (%.2f and %.2f seconds)" % [clever["back"], poor["back"]])
	_check(clever["errors"] < CLOSE_ENOUGH and poor["errors"] < CLOSE_ENOUGH, "and both kinds are there for their shots (%.1f and %.1f m off in 9 of 10)" % [clever["errors"], poor["errors"]])
	_check(clever["set"] > poor["set"] + 0.1, "clever goalies are set for more shots (%.0f%% and %.0f%%)" % [clever["set"] * 100.0, poor["set"] * 100.0])
	_check(clever["goal_set"] < clever["save_set"] - 0.1, "a goal comes more often when he isn't set (%.0f%% set, and %.0f%% for saves)" % [clever["goal_set"] * 100.0, clever["save_set"] * 100.0])
	_check(clever["at_post"] > 0.75 and clever["at_post"] > poor["at_post"] + 0.05, "they are at the post when the puck is behind the net or at a sharp angle (%.0f%% and %.0f%% of the time)" % [clever["at_post"] * 100.0, poor["at_post"] * 100.0])
	_check(clever["fooled"] < 0.03 and clever["fooled"] <= poor["fooled"], "and seldom without a reason (%.1f%% and %.1f%%)" % [clever["fooled"] * 100.0, poor["fooled"] * 100.0])


## Watches some games acted out by players who all have this much sense. The recordings are the same every time.
func _watch_games(value: int) -> Dictionary:
	var league := _new_league(2)
	_give_all(league, 70)
	var recordings: Array[GameResult] = []
	var luck := RandomNumberGenerator.new()
	for i in WATCHED:
		luck.seed = i + 40
		recordings.append(GameSim.play(league.teams[i % 11], league.teams[i % 11 + 5], league.rules, luck, true))
	_give_all(league, value)
	var seen: Array[Dictionary] = []
	seen.resize(WATCHED)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(i: int) -> void: seen[i] = _watch_one(league, i % 11, recordings[i]), WATCHED, 5))
	var starts: Array = []
	var backs: Array = []
	var errors: Array = []
	var is_set := {"goal": [], "save": []}
	var nets := {"sharp": 0.0, "at_post": 0.0, "wide": 0.0, "fooled": 0.0}
	var is_same := true
	for one in seen:
		is_same = is_same and one["same"]
		starts.append_array(one["starts"])
		backs.append_array(one["backs"])
		errors.append_array(one["errors"])
		for shot: Dictionary in one["shots"]:
			if is_set.has(shot["result"]):
				is_set[shot["result"]].append(1.0 if shot["speed"] < 0.5 and shot["off"] < 0.3 else 0.0)
		for net: Dictionary in one["nets"].values():
			for key: String in nets:
				nets[key] += float(net[key])
	errors.sort()
	return {"same": is_same, "start": _mean(starts), "starts": starts.size(), "back": _mean(backs), "errors": errors[errors.size() * 9 / 10], "set": _mean(is_set["goal"] + is_set["save"]), "goal_set": _mean(is_set["goal"]), "save_set": _mean(is_set["save"]),
		"at_post": nets["at_post"] / nets["sharp"], "fooled": nets["fooled"] / nets["wide"]}


func _give_all(league: League, value: int) -> void:
	for team in league.teams:
		for player in team.everyone():
			for key: String in player.sense:
				player.sense[key] = value


func _watch_one(league: League, number: int, result: GameResult) -> Dictionary:
	var home := league.teams[number]
	var away := league.teams[number + 5]
	var sim := MatchDirector.new(home, away, league.rules, result)
	var starts: Array = []
	var watch := {}
	var backs: Array = []
	var turning := {}
	while not sim.is_finished():
		sim.step()
		_note_start(sim, watch, starts)
		_note_back(sim, turning, backs)
	return {"same": sim.goals[0] == result.goals[0] and sim.goals[1] == result.goals[1] and sim.shots[0] == result.shots[0] and sim.shots[1] == result.shots[1],
		"starts": starts, "backs": backs, "errors": sim.shot_errors, "shots": sim.reading.shots, "nets": sim.reading.nets}


## Seconds from when a puck gets away until the one who gets to it next pushes off for it. Only those who weren't on their
## way, and who don't have to go at once to have it when the recording says so.
## `watch` is what is being timed now.
func _note_start(sim: MatchDirector, watch: Dictionary, starts: Array) -> void:
	var is_loose := sim.phase == MatchDirector.Phase.PLAY and sim.carrier == null and sim._puck_state == MatchDirector.Puck.LOOSE and sim._meet_at.is_finite()
	if not is_loose or sim._chain_first() == null:
		watch.clear()
		return
	var skater := sim._chain_first()
	if watch.get("skater") != skater:
		watch.clear()
		watch["skater"] = skater
		watch["time"] = 0.0
		watch["done"] = skater.pos.distance_to(sim._meet_at) < 3.5 or _speed_to(sim, skater) > 1.0 or sim.reading._spare(skater) <= 0.4
	if watch["done"]:
		return
	watch["time"] += MatchDirector.STEP
	var speed := _speed_to(sim, skater)
	# Someone who was going the other way and slows down hasn't started yet.
	var pushes: bool = speed > maxf(float(watch.get("speed", INF)), 0.0) + 0.1
	watch["speed"] = speed
	if pushes:
		watch["done"] = true
		starts.append(watch["time"])


## Seconds from when a team loses the puck until those who are ahead of it skate back. `turning` has the side that has the
## puck and { skater: seconds } for those who don't yet.
func _note_back(sim: MatchDirector, turning: Dictionary, backs: Array) -> void:
	if sim.phase != MatchDirector.Phase.PLAY:
		turning.clear()
		return
	var side := sim._possession
	if turning.get("side", side) != side:
		turning.clear()
		for skater in sim.skaters:
			var home := -sim.attack_direction(skater.side)
			if skater.side != side and skater.role != "G" and not skater.leaving and (sim.puck.x - skater.pos.x) * home > 3.0 and skater.vel.x * home < 0.5:
				turning[skater] = 0.0
	turning["side"] = side
	for skater: Variant in turning.keys():
		if not skater is MatchDirector.Skater:
			continue
		turning[skater] += MatchDirector.STEP
		if skater.vel.x * -sim.attack_direction(skater.side) > 1.5:
			backs.append(turning[skater])
			turning.erase(skater)
		elif turning[skater] > 3.0:
			# He has somewhere else to be.
			turning.erase(skater)


func _speed_to(sim: MatchDirector, skater: MatchDirector.Skater) -> float:
	return skater.vel.dot(skater.pos.direction_to(sim._meet_at))


# --- The pose at the post ---

const GOALIE := preload("res://assets/players/goalie.glb")
## Where the post is from the middle of the figure, how thick it is and how high the crossbar.
const POST_AT := 0.914 - ReadingPlay.POST_SPOT.y
const POST_THICK := 0.03
const BAR := 1.22


func _test_post_clips() -> void:
	var lowest := INF
	var highest_edge := -INF
	var deepest := 0.0
	var outside := 0.0
	var bar := 0.0
	var gap := 0.0
	for height: int in [165, 188, 208]:
		for side: int in [1, -1]:
			for time: float in [0.8, 1.77, 2.7, 3.77]:
				var found := _at_post(height, side, time)
				lowest = minf(lowest, found["lowest"])
				deepest = maxf(deepest, found["deepest"])
				outside = maxf(outside, found["outside"])
				bar = maxf(bar, found["bar"])
				if time < PostHug.STAND or (time > PostHug.DOWN and time < PostHug.LOW):
					gap = maxf(gap, found["gap"])
				if time > PostHug.DOWN and time < PostHug.LOW:
					highest_edge = maxf(highest_edge, found["near_pad"])
	_check(lowest > -0.015, "at the post the pads stay out of the ice (%.1f cm)" % (lowest * 100.0))
	_check(highest_edge < 0.025, "and the low one lies along it (%.1f cm above at most)" % (highest_edge * 100.0))
	_check(deepest < 0.015, "nothing goes through the post (%.1f cm)" % (deepest * 100.0))
	_check(bar < 0.015, "or the crossbar (%.1f cm)" % (bar * 100.0))
	_check(outside < 0.02, "or through the net (%.1f cm)" % (outside * 100.0))
	_check(gap < 0.04, "and there is no room for a puck beside his skate (%.1f cm)" % (gap * 100.0))


## A goalie of this height at one moment of the clip for the post on his left (1) or right (-1), in metres.
func _at_post(height: int, side: int, time: float) -> Dictionary:
	var player := Player.new()
	player.position = "G"
	player.age = 28
	player.looks = {"height": height, "weight": roundi(26.0 * height * height / 10000.0), "shoulders": 50, "legs": 50, "jersey_fit": "regular"}
	var shape := BodyShape.new(player)
	var model: Node3D = GOALIE.instantiate()
	root.add_child(model)
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	shape.apply(model, skeleton, BodyShape.bone_starts(skeleton))
	var animation: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	animation.play("post_left" if side > 0 else "post_right")
	animation.seek(time, true)
	skeleton.force_update_all_bone_transforms()
	var hug := PostHug.new()
	hug.share = 1.0
	var place := Transform3D(Basis(), Vector3(-side * hug.room(shape), 0, hug.ahead(shape))) * model.transform
	var pads := PlayerLooks._part("pads_flat")
	var found := {"lowest": INF, "deepest": 0.0, "outside": 0.0, "bar": 0.0, "near_pad": INF, "gap": INF}
	var near := "_L" if side > 0 else "_R"
	for part: Array in [[pads["mesh"], shape.fitted(pads["skin"], true), true], [body.mesh, shape.fitted(body.skin), false]]:
		var points := _posed(part[0], part[1], skeleton)
		for bone: String in points:
			for point: Vector3 in points[bone]:
				point = place * point
				if part[2]:
					found["lowest"] = minf(found["lowest"], point.y)
					if bone == "shin" + near:
						found["near_pad"] = minf(found["near_pad"], point.y)
				if bone == "stick":
					continue
				if point.x * side < POST_AT:
					found["bar"] = maxf(found["bar"], POST_THICK - Vector2(point.y - BAR, point.z + ReadingPlay.POST_SPOT.x).length())
				if point.y > BAR:
					continue
				var from_post := Vector2(point.x * side - POST_AT, point.z + ReadingPlay.POST_SPOT.x)
				found["deepest"] = maxf(found["deepest"], POST_THICK - from_post.length())
				# Behind the goal line, past the post, is the side of the net.
				if from_post.y < -POST_THICK:
					found["outside"] = maxf(found["outside"], from_post.x)
				if point.y < 0.3 and absf(from_post.y) < 0.12:
					found["gap"] = minf(found["gap"], absf(from_post.x) - POST_THICK)
	model.free()
	return found


## Every point of a posed model, by the bone it follows most.
func _posed(mesh: Mesh, skin: Skin, skeleton: Skeleton3D) -> Dictionary:
	var move: Array[Transform3D] = []
	for i in skin.get_bind_count():
		move.append(skeleton.get_bone_global_pose(skeleton.find_bone(skin.get_bind_name(i))) * skin.get_bind_pose(i))
	var found := {}
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each := bones.size() / points.size()
		for i in points.size():
			var point := Vector3.ZERO
			var most := i * each
			for k in range(i * each, (i + 1) * each):
				if weights[k] > 0.0:
					point += move[bones[k]] * points[i] * weights[k]
				if weights[k] > weights[most]:
					most = k
			var bone := str(skin.get_bind_name(bones[most]))
			if not found.has(bone):
				found[bone] = PackedVector3Array()
			found[bone].append(point)
	return found
