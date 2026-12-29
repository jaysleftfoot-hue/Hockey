extends "res://tests/test_base.gd"
## Checks what sets players apart: looks, gear, tendencies and form. Run from the project folder with:
##   godot --headless --path . --script res://tests/player_tests.gd
## Add `-- basics`, `-- heads`, `-- puck`, `-- defending`, `-- nights` or `-- goalies` for one part.

## With 1,000 games luck moves a share of wins by 1.6 points, too much for a limit of 5 when discipline is really worth 3. With 3,000 it is 0.9.
const GAMES := 3000
## Each tendency: the number of a player that it is about, and the lowest and highest that number may be at 90 compared with 10.
const PUCK := {"shoot": ["s", 1.4, 9.0], "net": ["s", 0.3, 0.9], "power": [], "risk": ["give", 1.4, 9.0], "join": ["g", 1.4, 9.0]}
const DEFENDING := {"forecheck": ["take", 1.15, 9.0], "physical": ["hit", 1.8, 20.0], "discipline": ["pim", 0.0, 0.7], "fight": ["pim", 1.2, 9.0], "block": ["blk", 1.5, 9.0]}
const NIGHTS := {"streaky": [], "challenge": [], "smother": [], "play_puck": []}


func _initialize() -> void:
	var parts := {
		"basics": [_test_making, _test_saving, _test_heads, _test_guards, _test_beards, _test_odds, _test_files, _test_appearance, _test_pairs, _test_form, _test_ageing],
		"heads": [_test_heads, _test_guards, _test_beards],
		"puck": [_test_tendencies.bind(PUCK)], "defending": [_test_tendencies.bind(DEFENDING)], "nights": [_test_tendencies.bind(NIGHTS)], "goalies": [_test_goalie_styles, _test_goalie_worth],
	}
	var wanted := OS.get_cmdline_user_args()
	for part: String in parts:
		# Heads are part of the basics.
		if wanted.is_empty() and part != "heads" or part in wanted:
			for test: Callable in parts[part]:
				test.call()
	_finish()


func _everyone(league: League) -> Array[Player]:
	var players: Array[Player] = league.free_agents.duplicate()
	for team in league.teams:
		players.append_array(team.everyone())
	return players


func _details(player: Player) -> String:
	return JSON.stringify([player.looks, player.gear, player.tendencies], "", true)


func _test_making() -> void:
	var league := _new_league()
	var complete := true
	var most := 0
	for team in league.teams:
		var faces := {}
		for player in team.roster:
			for section in PlayerRandomizer.SECTIONS:
				var own := PlayerRandomizer.section_of(player, section)
				complete = complete and own.size() == PlayerRandomizer.fields_for(section, player).size()
				complete = complete and PlayerRandomizer.problem({section: own}) == ""
			var face := "%s/%s/%s/%s" % [player.looks["skin"], player.looks["face"], player.looks["hair"], player.looks["beard"]]
			faces[face] = int(faces.get(face, 0)) + 1
			most = maxi(most, faces[face])
	_check(complete, "every player has looks, gear and tendencies")
	_check(most <= 2, "nobody looks like more than one teammate")

	var player := league.teams[0].roster[0]
	var before := player.to_dict()
	PlayerRandomizer.randomize_players([player], ["looks"], league.odds, ["skin", "height"])
	_check(player.looks != before["looks"] and player.looks["skin"] == before["looks"]["skin"] and player.looks["height"] == before["looks"]["height"], "new looks can keep chosen parts")
	_check(player.gear == before["gear"] and player.tendencies == before["tendencies"] and player.ratings == before["ratings"], "and leave everything else alone")
	_check(PlayerRandomizer.set_value(player, "looks", "beard", "goatee") == "" and player.looks["beard"] == "goatee", "one part can be set by hand")
	_check("Use " in PlayerRandomizer.set_value(player, "looks", "beard", "purple") and player.looks["beard"] == "goatee", "but not to something that isn't there")


func _test_saving() -> void:
	var league := _new_league(2)
	SeasonCycle.advance(league)
	league.sim_until(6)
	var copy := _copy(league)
	_check(_state(copy) == _state(league), "looks, gear, tendencies and form are saved and loaded the same")
	var old := league.teams[3].roster[4].to_dict()
	for section in PlayerRandomizer.SECTIONS + (["form"] as Array[String]):
		old.erase(section)
	var first := Player.from_dict(old)
	_check(_details(first) == _details(Player.from_dict(old)) and first.ratings == old["ratings"], "players from old saves get the same looks and tendencies every time, and keep their ratings")


func _test_odds() -> void:
	var folder := "user://test_pack_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(folder)
	var write := func(text: String) -> void: FileAccess.open(folder.path_join("players.json"), FileAccess.WRITE).store_string(text)
	write.call('{"looks": {"beard": {"full beard": 1}}, "tendencies": {"fight": {"average": 90}}}')
	var odds := PlayerRandomizer.read(folder)
	var league := _new_league()
	PlayerRandomizer.randomize_players(league.teams[0].roster, PlayerRandomizer.SECTIONS, odds)
	var bearded := league.teams[0].roster.all(func(player: Player) -> bool: return player.looks["beard"] == "full beard")
	var fights := 0.0
	for player in league.teams[0].roster:
		fights += float(player.tendencies.get("fight", 90)) / league.teams[0].roster.size()
	_check(bearded and fights > 75.0, "a league pack can bring its own odds")
	var clear := true
	for wrong: Array in [["{", "line 1"], ['{"looks": {"beard": {"purple": 1}}}', "purple"], ['{"gear": {"visor": {"clear": 0}}}', "above 0"], ['{"tendencies": {"dance": {}}}', "dance"], ['{"looks": {"people": []}}', "people"]]:
		write.call(wrong[0])
		if not PlayerRandomizer.read(folder).is_empty() or not wrong[1] in PlayerRandomizer.error:
			clear = false
			print("      ", wrong[0], " -> ", PlayerRandomizer.error)
	write.call('{"looks": {"features": {"average": 50, "spread": 0}}}')
	var plain := Player.from_dict(league.teams[1].roster[0].to_dict())
	PlayerRandomizer.randomize_players([plain], ["looks"], PlayerRandomizer.read(folder))
	_check(plain.looks["jaw"] == 50 and plain.looks["ears"] == 50, "and can make every face as plain as the model")
	_check(clear, "mistakes in the odds are explained")
	DirAccess.remove_absolute(folder.path_join("players.json"))
	DirAccess.remove_absolute(folder)


func _test_heads() -> void:
	var league := _new_league(4)
	var player := league.teams[0].roster[0]
	var older := player.to_dict()
	for key: String in PlayerRandomizer.FEATURES + (["expression", "redness", "freckles", "details"] as Array[String]):
		older["looks"].erase(key)
	var again := Player.from_dict(older)
	var kept := true
	for key: String in older["looks"]:
		kept = kept and again.looks[key] == player.looks[key]
	_check(kept and again.looks.size() == player.looks.size() and again.looks == Player.from_dict(older).looks, "players from before faces had features keep their looks, and get the same features every time")

	_check(PlayerLooks.BEARDS.keys() == PlayerRandomizer.LOOKS["beard"]["options"] and PlayerLooks.EXPRESSIONS.keys() == PlayerRandomizer.LOOKS["expression"]["options"], "every beard and expression can be shown")
	var there := true
	for style: String in PlayerRandomizer.LOOKS["hair_style"]["options"]:
		for start: String in ["hair_", "under_"]:
			there = there and (style == "bald" or PlayerLooks.FUZZY.has(style) or not PlayerLooks._part(start + style.replace(" ", "_")).is_empty())
	_check(there, "every hairstyle has a model, with and without a helmet")
	PlayerLooks._part("face")
	var names := HeadShapes.names()
	var known := range(1, int(PlayerRandomizer.LOOKS["face"]["limits"][1]) + 1).all(func(number: int) -> bool: return "face_%d" % number in names)
	for shapes: Array in [PlayerLooks.FEATURES.values(), PlayerLooks.DETAILS.keys(), ["aged"]] + PlayerLooks.EXPRESSIONS.values().map(func(mood: Dictionary) -> Array: return mood.keys()):
		known = known and shapes.all(func(shape: String) -> bool: return shape in names)
	_check(known, "the head model has every face, feature and expression")

	var points := func(who: Player, bare: bool) -> PackedVector3Array: return HeadShapes.made(PlayerLooks.shapes_of(who, bare), not bare).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(points.call(player, true) == points.call(Player.from_dict(player.to_dict()), true), "the same player always has the same head")
	var least := INF
	var highest := 0.0
	var covered := true
	var heads: Array[PackedVector3Array] = []
	for teammate in league.teams[0].roster:
		var head: PackedVector3Array = points.call(teammate, false)
		var size := PlayerLooks.size_of(teammate)
		for point in head:
			highest = maxf(highest, (HeadShapes.EYES + (point - HeadShapes.EYES) * size).y)
			# The temples in front are in the open.
			if absf(point.x) > 0.070 and point.y > 1.825 and point.z < 0.045:
				covered = covered and ((point - HeadShapes.HELMET_MIDDLE) / HeadShapes.HELMET_SIZE).length() < 1.01
		for other in heads:
			var apart := 0.0
			for i in range(0, head.size(), 7):
				apart = maxf(apart, head[i].distance_to(other[i]))
			least = minf(least, apart)
		heads.append(head)
	_check(least > 0.003, "no two teammates have the same head: the closest differ by %.1f mm somewhere" % (least * 1000.0))
	_check(covered and highest < 1.953, "heads stay inside the helmet: the tallest reaches %.1f cm" % (highest * 100.0))


## The inside of a visor, cage or bubble, to measure how much room a face has behind it.
func _guard(name: String) -> TriangleMesh:
	if name != "visor":
		return (PlayerLooks._part("gear_" + name)["mesh"] as Mesh).generate_triangle_mesh()
	var body: Node = load("res://assets/players/skater.glb").instantiate()
	var visor := ArrayMesh.new()
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(surface).resource_name == "visor":
				visor.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.mesh.surface_get_arrays(surface))
	body.free()
	return visor.generate_triangle_mesh()


## How far in front of this point the guard is, or INF if it does not cover it. Below zero means the point sticks out.
func _room(guard: TriangleMesh, point: Vector3) -> float:
	var axis := Vector3(0.0, point.y, -0.012)
	var hit := guard.intersect_ray(axis, (point - axis).normalized())
	return INF if hit.is_empty() else axis.distance_to(hit["position"]) - axis.distance_to(point)


## Nobody's face comes through what he wears in front of it.
func _test_guards() -> void:
	var players := _everyone(_new_league(4)).filter(func(player: Player) -> bool: return not player.is_goalie())
	var deepest := -INF
	for number in range(0, players.size(), 5):
		var size := PlayerLooks.size_of(players[number])
		var skin := HeadShapes.made(PlayerLooks.shapes_of(players[number], false), true, size).surface_get_arrays(0)
		var points: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] = HeadShapes.EYES + (points[i] - HeadShapes.EYES) * size
		var bare := []
		bare.resize(Mesh.ARRAY_MAX)
		bare[Mesh.ARRAY_VERTEX] = points
		bare[Mesh.ARRAY_INDEX] = skin[Mesh.ARRAY_INDEX]
		var whole := ArrayMesh.new()
		whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
		var face := whole.generate_triangle_mesh()
		for part in 10:
			var spot := HeadShapes.STRAP[1].lerp(HeadShapes.STRAP[2], part / 9.0)
			var out := HeadShapes._on_strap(spot)[1]
			var hit := face.intersect_ray(spot + out * 0.05, -out)
			if not hit.is_empty():
				deepest = maxf(deepest, (hit["position"] - spot).dot(out))
	_check(deepest < 0.0025, "no cheek swallows the chin strap: the widest reaches %.1f mm past its middle, and it is 4.4 mm thick from there" % (deepest * 1000.0))
	for name: String in ["visor", "bubble", "cage"]:
		var guard := _guard(name)
		var least := INF
		var covered := 0
		# One player in three and one point in five are plenty, and much quicker.
		for number in range(0, players.size(), 3):
			var size := PlayerLooks.size_of(players[number])
			var points: PackedVector3Array = HeadShapes.made(PlayerLooks.shapes_of(players[number], false), true).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(number % 5, points.size(), 5):
				var point := HeadShapes.EYES + (points[i] - HeadShapes.EYES) * size
				if point.z > 0.045 and point.y > 1.66:
					var room := _room(guard, point)
					least = minf(least, room)
					covered += int(room < INF)
		_check(covered > 1000 and least > 0.004, "no face touches the %s: the closest has %.1f mm left" % [name, least * 1000.0])


## Every kind of beard on every face, worked out the way beard.gdshader does it.
func _test_beards() -> void:
	var player := _new_league(4).teams[0].roster[0]
	PlayerLooks._part("face")
	# The chin strap on one side, as in tools/players/body.py, which makes heads a little bigger in the end.
	var strap: Array[Vector3] = [Vector3(0.0765, 1.722, 0.022), Vector3(0.0590, 1.676, 0.050), Vector3(0.0320, 1.6465, 0.082), Vector3(0.0, 1.6420, 0.0935)]
	for i in strap.size():
		strap[i] = Vector3(strap[i].x * 1.04, 1.694 + (strap[i].y - 1.64) * 1.04, strap[i].z * 1.04)
	var plain := HeadShapes.held_points(HeadShapes.made({}, true)).get_image()
	var complete := true
	var most_stretched := 1.0
	var closest := INF
	var furthest := 0.0
	var changed := false
	var bubble := _guard("bubble")
	var room := INF
	for number in range(1, int(PlayerRandomizer.LOOKS["face"]["limits"][1]) + 1):
		player.looks["face"] = number
		player.looks["details"] = number * 5
		var head := HeadShapes.made(PlayerLooks.shapes_of(player, false), true)
		var held := HeadShapes.held_points(head).get_image()
		changed = changed or held.get_data() != HeadShapes.held_points(HeadShapes.made(PlayerLooks.shapes_of(Player.from_dict(player.to_dict()), false), true)).get_image().get_data()
		var rows := held.get_height() / 2
		for kind: String in PlayerLooks.WHISKERS:
			var about: Array = PlayerLooks.WHISKERS[kind]
			var area: int = PlayerLooks.BEARDS[kind][0]
			var arrays := HeadShapes.beard(PlayerLooks._part("beard_" + about[0])["mesh"], kind, area in [3, 4, 5, 9], area in [3, 9], about[3]).surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var holds: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			complete = complete and corners.size() > 900
			# One hair in some, to save time.
			for i in range(number % 7 * 6, corners.size() - 2, 42):
				# Where both ends of a piece are, on the middle face and on this one.
				var before: Array[Vector3] = []
				var ends: Array[Vector3] = []
				for corner in [corners[i], corners[i + 2]]:
					for picture: Image in [plain, held]:
						var moved := Vector3.ZERO
						var facing := Vector3.ZERO
						var total := 0.0
						for k in 3:
							var id := int(holds[corner * 4 + k])
							var share := (holds[corner * 4 + k] - id) / 0.98
							complete = complete and id < rows * HeadShapes.HELD_ROW
							var there := picture.get_pixel(id % HeadShapes.HELD_ROW, id / HeadShapes.HELD_ROW)
							var normal := picture.get_pixel(id % HeadShapes.HELD_ROW, id / HeadShapes.HELD_ROW + rows)
							moved += Vector3(there.r, there.g, there.b) * share
							facing += Vector3(normal.r, normal.g, normal.b) * share
							total += share
						var high: float = holds[corner * 4 + 3] * 0.001 * about[2]
						high = lerpf(high, minf(high, 0.0006), minf(colors[corner].a / 0.6, 1.0))
						(before if picture == plain else ends).append(points[corner] + moved / total + facing.normalized() * high)
					furthest = maxf(furthest, minf(holds[corner * 4 + 3] * 0.001 * about[2], 0.0006) if colors[corner].a > 0.59 else holds[corner * 4 + 3] * 0.001 * about[2])
					# Where the strap presses hardest there is no hair left to go over it.
					if colors[corner].a < 0.70:
						for k in strap.size() - 1:
							var side := Vector3(absf(points[corner].x), points[corner].y, points[corner].z)
							closest = minf(closest, side.distance_to(Geometry3D.get_closest_point_to_segment(side, strap[k], strap[k + 1])))
				room = minf(room, _room(bubble, HeadShapes.EYES + (ends[1] - HeadShapes.EYES) * PlayerLooks.size_of(player)))
				var length := before[0].distance_to(before[1])
				if length > 0.0015:
					most_stretched = maxf(most_stretched, ends[0].distance_to(ends[1]) / length)
	_check(complete and most_stretched < 2.0, "every kind of beard fits every face: no hair is pulled longer than %.2f times" % most_stretched)
	_check(not changed, "the same player always has the same beard")
	_check(closest > 0.0042, "no hair crosses the chin strap: the nearest is %.1f mm from its middle" % (closest * 1000.0))
	_check(room > 0.0, "no hair comes through a bubble: the closest has %.1f mm left" % (room * 1000.0))
	_check(furthest < 0.020, "no hair stands off the face by more than %.1f mm" % (furthest * 1000.0))


func _read(text: String, extension: String) -> RosterFile:
	var path := "user://test_players_%d.%s" % [OS.get_process_id(), extension]
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	var file := RosterFile.read(path)
	DirAccess.remove_absolute(path)
	return file


func _test_files() -> void:
	var league := _new_league(3)
	var path := "user://test_players_%d.csv" % OS.get_process_id()
	RosterFile.write_league(path, league)
	var file := RosterFile.read(path)
	DirAccess.remove_absolute(path)
	var same := file.problems.is_empty()
	for team in league.teams:
		for i in team.roster.size():
			var read: Dictionary = file.squads[team.id]["players"][i]
			for section in PlayerRandomizer.SECTIONS:
				same = same and read[section] == PlayerRandomizer.section_of(team.roster[i], section)
	_check(same, "an exported roster brings looks, gear and tendencies back")

	file = _read("team,name,position,beard,skin,visor,style_physical,checking\nBOS,A Man,C,Full Beard,4,smoke,88,60\nBOS,B Man,C,purple,40,,lots,60\n", "csv")
	var man: Dictionary = file.squads["BOS"]["players"][0]
	_check(man["looks"] == {"beard": "full beard", "skin": 4} and man["gear"] == {"visor": "smoke"} and man["tendencies"] == {"physical": 88} and man["ratings"]["checking"] == 60, "single columns can be used, and a tendency is not mixed up with a rating")
	_check(file.problems.size() == 3 and "Use clean, stubble" in file.problems[0] + file.problems[1], "wrong values are explained: %s" % file.problems[0])
	file = _read('{"BOS": [{"name": "C Man", "position": "G", "looks": {"hair": "red"}, "tendencies": {"challenge": 70}}]}', "json")
	man = file.squads["BOS"]["players"][0]
	_check(man["looks"] == {"hair": "red"} and man["tendencies"] == {"challenge": 70}, "JSON files can hold them too")
	var entry := {"position": "C", "looks": {"skin": 99}}
	_check("skin can't be" in LeagueLoader.player_problem(entry.merged({"first_name": "D", "last_name": "Man"})), "a league pack with a wrong value is refused")
	var player := league.teams[0].roster[0]
	var kept: Variant = player.looks["face"]
	RosterImport._update(player, {"ratings": {}, "looks": {"skin": 7}})
	_check(player.looks["skin"] == 7 and player.looks["face"] == kept, "importing onto a current player only changes what the file says")


## What somebody looks like must have nothing to do with how good he is, how he plays, or what he is paid.
func _test_appearance() -> void:
	var league := _new_league(4)
	var fixture := league.next_fixture(league.teams[0])
	var line := func() -> String:
		var result := league.play_with(fixture, 7, true)
		return JSON.stringify([result.box, result.to_dict(), result.plays], "", true)
	var before: String = line.call()
	PlayerRandomizer.randomize_players(_everyone(league), ["looks", "gear"], league.odds)
	_check(line.call() == before, "a game goes exactly the same when everyone looks different and wears other gear")

	var pairs := {}
	for league_seed in 8:
		for player in _everyone(_new_league(100 + league_seed)):
			var other := {"overall": player.overall(), "potential": player.potential, "salary": player.salary, "age": player.age}
			if not player.is_goalie():
				other.merge(player.ratings.duplicate())
				other.merge({"to shoot": player.tendencies["shoot"], "to hit": player.tendencies["physical"], "to fight": player.tendencies["fight"], "discipline": player.tendencies["discipline"], "to risk": player.tendencies["risk"]})
			for key: String in other:
				if not pairs.has(key):
					pairs[key] = []
				pairs[key].append([float(player.looks["skin"]), float(other[key])])
	var worst := 0.0
	var worst_key := ""
	for key: String in pairs:
		var strength := absf(_correlation(pairs[key]))
		if strength > worst:
			worst = strength
			worst_key = key
	# With this many players, chance alone gives up to about 0.05 for the largest of these.
	_check(worst < 0.06, "skin tone has no connection with ability, tendencies or pay among %d players: the largest of %d is %.3f, for %s" % [pairs["overall"].size(), pairs.size(), worst, worst_key])


func _correlation(pairs: Array) -> float:
	var x := 0.0
	var y := 0.0
	for pair: Array in pairs:
		x += pair[0] / pairs.size()
		y += pair[1] / pairs.size()
	var together := 0.0
	var spread_x := 0.0
	var spread_y := 0.0
	for pair: Array in pairs:
		together += (pair[0] - x) * (pair[1] - y)
		spread_x += (pair[0] - x) ** 2
		spread_y += (pair[1] - y) ** 2
	return together / sqrt(spread_x * spread_y)


func _twin(team: Team, id: String) -> Team:
	var twin := Team.from_dict(team.to_dict())
	twin.id = id
	twin.backup_chance = 0.0
	twin.tactics = Tactics.complete({})
	for player in team.roster:
		var copy := Player.from_dict(player.to_dict())
		copy.id += 0 if id == "A" else 100000
		for key: String in copy.tendencies:
			copy.tendencies[key] = 22 if key == "fight" else 50
		twin.roster.append(copy)
	return twin


## Plays two teams against each other. Returns the first team's share of wins, goals per game for and against, and its stats in `box`.
func _series(first: Team, second: Team, rules: Dictionary, games := GAMES) -> Dictionary:
	var results: Array = []
	results.resize(games)
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 104729 + 11
		results[i] = GameSim.play(first if i % 2 == 0 else second, second if i % 2 == 0 else first, rules, rng, false), games, 6)
	WorkerThreadPool.wait_for_group_task_completion(work)
	var got := {"wins": 0.0, "goals": 0.0, "against": 0.0, "box": {}}
	for i in games:
		var result: GameResult = results[i]
		got["wins"] += (1.0 if result.winner() == i % 2 else 0.0) / games
		got["goals"] += float(result.goals[i % 2]) / games
		got["against"] += float(result.goals[1 - i % 2]) / games
		for player in first.roster:
			if result.box.has(player.id):
				if not got["box"].has(player.id):
					got["box"][player.id] = {}
				Player.add_totals(got["box"][player.id], result.box[player.id])
	return got


## One player with a tendency at 10 and then at 90: his own numbers must follow. A whole team of them must not win more.
func _test_tendencies(about: Dictionary) -> void:
	var league := _new_league(6)
	var usual := _twin(league.teams[2], "B")
	for key: String in about:
		var found: Array[Dictionary] = []
		var wins: Array[float] = []
		var goals: Array[float] = []
		for value: int in [10, 90]:
			var trying := _twin(league.teams[2], "A")
			var place := "G" if "G" == Tendencies.ALL[key]["for"][0] else ("D" if key == "join" else "C")
			var one := trying.depth(place)[0]
			one.tendencies[key] = value
			if not about[key].is_empty():
				found.append(_series(trying, usual, league.rules, 300)["box"][one.id])
			for player in trying.roster:
				if player.tendencies.has(key):
					player.tendencies[key] = value
			var team := _series(trying, usual, league.rules)
			wins.append(team["wins"])
			goals.append(team["goals"] + team["against"])
		# Linemates who are all alike get in each other's way (see Lines), so they may win a little less, but not more.
		var fair: bool = wins.min() > 0.43 and wins.max() < 0.55
		_check(fair, "%s: teams at 10 and 90 win %.1f%% and %.1f%%, with %.2f and %.2f goals in their games" % [key, wins[0] * 100.0, wins[1] * 100.0, goals[0], goals[1]])
		if not about[key].is_empty():
			var stat: String = about[key][0]
			var more: float = found[1].get(stat, 0.0) / maxf(found[0].get(stat, 0.0), 1.0)
			_check(more > about[key][1] and more < about[key][2], "%s: his %s at 90 is %.2f times that at 10" % [key, stat, more])


## Every way of playing in goal gains something and costs something. Counted per game from recorded games, for a goalie at 10 and at 90.
func _test_goalie_styles() -> void:
	const RECORDED := 1500
	var league := _new_league(6)
	var usual := _twin(league.teams[2], "B")
	var got := {}
	for key: String in ["challenge", "smother", "play_puck"]:
		for value: int in [10, 90]:
			var team := _twin(league.teams[2], "A")
			team.depth("G")[0].tendencies[key] = value
			var counts: Array = []
			counts.resize(RECORDED)
			var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
				var rng := RandomNumberGenerator.new()
				rng.seed = i * 104729 + 13
				var mine := i % 2
				var result := GameSim.play(team if mine == 0 else usual, usual if mine == 0 else team, league.rules, rng, true)
				var found := {"shots": float(result.shots[1 - mine])}
				var dumped := false
				for play in result.plays:
					var what := ""
					if dumped and not play["play"] in ["hit", "injury", "change"]:
						dumped = false
						if play["with"] == mine:
							found["stopped"] = float(found.get("stopped", 0.0)) + 1.0
					if play["play"] == "entry" and play["side"] != mine and not play["control"]:
						dumped = true
						found["dumped"] = float(found.get("dumped", 0.0)) + 1.0
					if play["play"] == "shot" and play["side"] != mine and play["result"] in ["goal", "save"] and play["kind"] != "empty_net":
						what = ("second " if play["rebound"] else ("far " if play["kind"] in ["point", "outside"] else "close ")) + str(play["result"])
					elif play["play"] in ["freeze", "misplay", "breakout"] and play["side"] == mine:
						what = play["play"]
					if what != "":
						found[what] = float(found.get(what, 0.0)) + 1.0
				counts[i] = found, RECORDED, 6)
			WorkerThreadPool.wait_for_group_task_completion(work)
			var totals := {"misplay": 0.0}
			for found: Dictionary in counts:
				Player.add_totals(totals, found)
			for place: String in ["far", "close", "second"]:
				var faced: float = totals[place + " save"] + totals[place + " goal"]
				totals[place] = totals[place + " save"] / faced
				totals[place + " faced"] = faced
			totals["stopped"] /= totals["dumped"]
			for name: String in ["shots", "freeze", "misplay", "breakout", "second faced"]:
				totals[name] /= RECORDED
			got["%s %d" % [key, value]] = totals
	var deep: Dictionary = got["challenge 10"]
	var out: Dictionary = got["challenge 90"]
	_check(out["far"] > deep["far"] + 0.004 and out["second"] < deep["second"] - 0.015, "a goalie who challenges stops %.3f of the long shots instead of %.3f, but %.3f instead of %.3f after a rebound" % [out["far"], deep["far"], out["second"], deep["second"]])
	var loose: Dictionary = got["smother 10"]
	var covers: Dictionary = got["smother 90"]
	_check(covers["second faced"] < loose["second faced"] * 0.92 and covers["freeze"] > loose["freeze"] * 1.8, "one who covers up faces %.1f second chances instead of %.1f, but %.1f faceoffs beside him instead of %.1f" % [covers["second faced"], loose["second faced"], covers["freeze"], loose["freeze"]])
	var stays: Dictionary = got["play_puck 10"]
	var plays: Dictionary = got["play_puck 90"]
	_check(plays["stopped"] > stays["stopped"] + 0.02 and plays["misplay"] > stays["misplay"] * 3.0, "one who plays the puck helps get back %.1f%% of dump-ins instead of %.1f%%, but loses it behind his net %.2f times a game instead of %.2f" % [plays["stopped"] * 100.0, stays["stopped"] * 100.0, plays["misplay"], stays["misplay"]])

	var sim := GameSim.new()
	sim._rng = RandomNumberGenerator.new()
	sim._rng.seed = 3
	var goalie := usual.depth("G")[0]
	var swings: Array[float] = []
	var middle := 0.0
	for value: int in [10, 90]:
		goalie.tendencies["streaky"] = value
		goalie.form = 0.0
		var squares := 0.0
		for i in 5000:
			var night := sim._night(goalie)
			goalie.form = sim.result.form[goalie.id]
			squares += night * night / 5000.0
			middle += night / 10000.0
		swings.append(sqrt(squares))
	_check(swings[1] > swings[0] * 2.0 and absf(middle) < 0.6, "a streaky goalie's nights differ by %.1f points and a steady one's by %.1f, around the same average (%.1f)" % [swings[1], swings[0], middle])


## Goalies with the same overall are worth the same, whatever they are best at and however they play.
## 6,000 games have a standard error of 0.65 points, and each kind may really be up to one point off, so 3 is a fair limit.
func _test_goalie_worth() -> void:
	const EACH := 6000
	var league := _new_league(6)
	var usual := _twin(league.teams[2], "B")
	var kinds := {
		"reflexes": [{"reflexes": 90, "positioning": 75, "rebounds": 70}, {}], "positioning": [{"reflexes": 75, "positioning": 90, "rebounds": 70}, {}],
		"rebounds": [{"reflexes": 76, "positioning": 76, "rebounds": 99}, {}],
		"deep and calm": [{}, {"challenge": 10, "smother": 10, "play_puck": 10}], "busy": [{}, {"challenge": 90, "smother": 90, "play_puck": 90}],
		"streaky": [{}, {"streaky": 90}],
	}
	for kind: String in kinds:
		var team := _twin(league.teams[2], "A")
		for side: Team in [team, usual]:
			for backup: Player in side.depth("G").slice(1):
				side.roster.erase(backup)
		for goalie: Player in [team.depth("G")[0], usual.depth("G")[0]]:
			for key: String in Player.GOALIE_RATINGS:
				goalie.set_rating(key, 80)
		var goalie := team.depth("G")[0]
		for key: String in kinds[kind][0]:
			goalie.set_rating(key, kinds[kind][0][key])
		goalie.tendencies.merge(kinds[kind][1], true)
		var wins: float = _series(team, usual, league.rules, EACH)["wins"]
		_check(goalie.overall() == 80 and absf(wins - 0.5) < 0.03, "%s: a goalie of this kind at 80 wins %.1f%% against a usual one at 80" % [kind, wins * 100.0])

## Two equally good players of different kinds must have clearly different numbers, but be worth about the same.
func _test_pairs() -> void:
	var league := _new_league(6)
	var usual := _twin(league.teams[2], "B")
	var kinds := {
		"sniper": [{"shooting": 12, "passing": -12}, {"shoot": 85, "power": 70}],
		"playmaker": [{"shooting": -12, "passing": 9, "checking": -4, "puck_handling": 3}, {"shoot": 15, "risk": 75}],
	}
	var got := {}
	for kind: String in kinds:
		var team := _twin(league.teams[2], "A")
		var star := team.depth("C")[0]
		for key: String in Player.SKATER_RATINGS:
			star.set_rating(key, 80 + int(kinds[kind][0].get(key, 0)))
		while star.overall() != 80:
			star.set_rating("skating", int(star.ratings["skating"]) + signi(80 - star.overall()))
		star.tendencies.merge(kinds[kind][1], true)
		got[kind] = _series(team, usual, league.rules)
		got[kind].merge(got[kind]["box"][star.id])
	_check(got["sniper"]["g"] > got["playmaker"]["g"] * 1.7 and got["playmaker"]["a"] > got["sniper"]["a"] * 1.3, "of two centers at 80, the sniper has %.0f goals and %.0f assists a season and the playmaker %.0f and %.0f" % [
		got["sniper"]["g"] * 82.0 / GAMES, got["sniper"]["a"] * 82.0 / GAMES, got["playmaker"]["g"] * 82.0 / GAMES, got["playmaker"]["a"] * 82.0 / GAMES])
	_check(absf(got["sniper"]["wins"] - got["playmaker"]["wins"]) < 0.06, "and their teams win %.1f%% and %.1f%%" % [got["sniper"]["wins"] * 100.0, got["playmaker"]["wins"] * 100.0])


func _test_form() -> void:
	var league := _new_league(5)
	SeasonCycle.advance(league)
	league.sim_until(40)
	var hot := 0
	var highest := 0.0
	var count := 0
	for team in league.teams:
		for player in team.roster:
			highest = maxf(highest, absf(player.form))
			hot += 1 if player.form_text() != "" else 0
			count += 1
	_check(hot > count / 20 and hot < count / 3 and highest < 15.0, "%d of %d players are hot or cold after 40 days, the most by %.1f points" % [hot, count, highest])
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var player := league.teams[0].depth("C")[0]
	player.form = 8.0
	for i in 60:
		var result := GameSim.play(league.teams[0], league.teams[1], league.rules, rng)
		player.form = float(result.form.get(player.id, player.form))
	_check(player.form < 6.5, "a hot spell fades by itself, from 8.0 to %.1f" % player.form)


func _test_ageing() -> void:
	var league := _new_league(8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var generator := PlayerGenerator.new(league.names, rng, league.odds)
	var young := {"physical": 0.0, "block": 0.0}
	var old := {"physical": 0.0, "block": 0.0}
	for i in 60:
		var player := generator.create("LW", i % 4)
		player.age = 22
		for key: String in young:
			young[key] += player.tendencies[key] / 60.0
		for year in 15:
			player.age += 1
			Tendencies.grow_older(player, 1, 2000 + year, league.odds["tendencies"])
		for key: String in old:
			old[key] += player.tendencies[key] / 60.0
	_check(old["physical"] < young["physical"] - 3.0 and old["block"] > young["block"] + 3.0, "from 22 to 37 players hit less (%.0f to %.0f) and block more (%.0f to %.0f)" % [young["physical"], old["physical"], young["block"], old["block"]])