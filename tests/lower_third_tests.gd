extends "res://tests/test_base.gd"
## Checks the lower thirds of the TV networks: what they say, whether it fits, and when they come up. Run from the
## project folder with:
##   godot --headless --path . --script res://tests/lower_third_tests.gd
## Add -- fit, places, files, facts or match to run only that part.

const Phase := MatchDirector.Phase
## Shapes of window, in the units of the interface: 16:9, 16:10, 4:3 and very wide.
const SCREENS: Array[Vector2] = [Vector2(1152, 648), Vector2(1152, 720), Vector2(1152, 864), Vector2(1512, 648)]


func _initialize() -> void:
	# The window has to be there before anything can be put in it.
	await process_frame
	UiKit.make_theme()
	var parts := {"fit": _test_fit, "places": _test_places, "files": _test_files, "facts": _test_facts, "match": _test_match}
	var wanted := OS.get_cmdline_user_args()
	for part in wanted:
		_check(parts.has(part), "there is a part called %s" % part)
	for part: String in parts:
		if wanted.is_empty() or part in wanted:
			await (parts[part] as Callable).call()
	_finish()


## A game on this design's network, in a series for the playoff ones.
func _on_tv(league: League, design: String, home: Team, away: Team) -> Dictionary:
	var networks := Networks.read(league.pack)
	var shown := {"network": networks["regional"][0], "design": design}
	for network: Dictionary in networks["regional"] + networks["prime_time"] + networks["playoffs"]:
		if design in network["design"]:
			shown["network"] = network
	if design.begins_with("bsn"):
		shown.merge({"round": "Conference finals", "is_final": design == "bsn_crown", "game": 7, "best_of": 7, "teams": [home, away], "wins": [3, 3]})
	return shown


func _person(kind: String, side: int, names: Array, more := {}) -> Dictionary:
	var words := {"kind": kind, "side": side, "tag": "GOAL", "note": "", "number": 88, "name": "%s %s" % names, "first": names[0], "last": names[1], "short": "%s. %s" % [names[0].left(1), names[1]], "line": "", "facts": []}
	words.merge(more, true)
	return words


## Everything a lower third can say, with the longest names there are and more.
func _samples(side: int) -> Array[Dictionary]:
	var long := ["Aleksandr", "Khristoforov"]
	var goal := {"note": "SHORT-HANDED", "line": "Assists: Wannstrom-Ek (102), Ängelholm (98)", "brief": "Assists: Wannstrom-Ek, Ängelholm", "facts": [["104", "PLAYOFFS"], ["4", "TONIGHT"], ["19:58", "3RD"]]}
	return [
		_person("goal", side, long, goal),
		_person("goal", side, ["Zdeněk", "Šťastný"], goal.merged({"replay": true}, true)),
		_person("penalty", side, long, {"tag": "PENALTY", "line": "Unsportsmanlike conduct", "facts": [["10", "MINUTES"], ["19:58", "2OT"]]}),
		_person("penalty", side, long, {"tag": "PENALTY", "line": "Fighting, with #88 Khristoforov of ANC", "brief": "Fighting", "facts": [["5", "MINUTES"], ["19:58", "1ST"]], "replay": true}),
		_person("player", side, long, {"tag": "PLAYOFF STATS", "line": "LW  •  Tonight: 2 goals, 3 assists, 11 shots", "brief": "Tonight: 2 G, 3 A, 11 S", "facts": [["104", "GOALS"], ["112", "ASSISTS"], ["216", "POINTS"]]}),
		_person("goalie", side, long, {"tag": "IN GOAL TONIGHT", "line": "Playoffs: .915 save percentage, 48 wins", "brief": "Playoffs: .915, 48 wins", "facts": [["104", "SAVES"], ["112", "SHOTS"], [".923", "SAVE %"]]}),
		{"kind": "matchup", "side": -1, "tag": "CONFERENCE FINALS", "line": "Game 7  •  Series tied 3-3", "big": ["48-24-12", "39-27-16"], "rows": [["3.12", "GOALS PER GAME", "2.84"], ["2.71", "GOALS AGAINST", "2.95"]]},
		{"kind": "matchup", "side": -1, "tag": "TONIGHT", "line": "Live from San Francisco", "big": ["", ""], "rows": []},
		{"kind": "summary", "side": -1, "tag": "END OF OVERTIME", "line": "", "big": ["10", "12"], "rows": [["104", "SHOTS", "98"], ["10/12", "POWER PLAY", "8/11"]]},
		{"kind": "summary", "side": 1, "tag": "FINAL IN A SHOOTOUT", "line": "Series tied 3-3", "big": ["4", "5"], "rows": [["34", "SHOTS", "28"], ["1/2", "POWER PLAY", "0/1"]]}]


func _test_fit() -> void:
	var league := _new_league()
	var count := league.teams.size()
	for design in Networks.DESIGNS:
		var small: Array[String] = []
		var outside: Array[String] = []
		var touching: Array[String] = []
		var said := 0
		var missing: Array[String] = []
		for i in count:
			var home := league.teams[i]
			var away := league.teams[(i + 1 + i % 5) % count]
			var third := LowerThird.make(_on_tv(league, design, home, away), home, away)
			third.takes_notes = true
			root.add_child(third)
			await process_frame
			for words in _samples(i % 2) if i < 4 or i % 4 == 0 else [_samples(0)[0], _samples(1)[4], _samples(0)[6], _samples(0)[8]]:
				third.put(words)
				third.shown = 1.0
				await process_frame
				var box := Rect2(Vector2.ZERO, third.box)
				var text := ""
				for k in third.notes.size():
					var note := third.notes[k]
					said += 1
					text += "%s|" % note["text"]
					if note["size"] < 14 or note["size"] < note["wanted"] * 0.7:
						small.append("%s %d of %d (%s)" % [note["text"], note["size"], note["wanted"], home.id])
					if not box.grow(0.5).encloses(note["area"]):
						outside.append("%s %s" % [note["text"], note["area"]])
					for other in third.notes.slice(k + 1):
						if (note["area"] as Rect2).grow(-0.5).intersects(other["area"]):
							touching.append("%s / %s" % [note["text"], other["text"]])
				# The things nobody may miss.
				var needed: Array = words["big"].duplicate() if words.has("big") else [str(words["number"]), words["last"]]
				for entry: Array in words.get("facts", []):
					needed.append(entry[0])
				if words.has("replay"):
					needed.append("REPLAY")
				for part: String in needed:
					if part != "" and not part.to_upper() in text.to_upper():
						missing.append("%s in %s" % [part, words["kind"]])
			third.queue_free()
		_check(said > 500 and small.is_empty(), "%s: everything fits for all %d teams, and nothing gets tiny (%d) %s" % [design, count, said, small.slice(0, 6)])
		_check(outside.is_empty(), "%s: nothing sticks out %s" % [design, outside.slice(0, 6)])
		_check(touching.is_empty(), "%s: no words touch others %s" % [design, touching.slice(0, 6)])
		_check(missing.is_empty(), "%s: names, numbers and the replay tag are all there %s" % [design, missing.slice(0, 6)])


func _test_places() -> void:
	var league := _new_league()
	var home := league.teams[0]
	var away := league.teams[1]
	for design in Networks.DESIGNS:
		var on_tv := _on_tv(league, design, home, away)
		var wrong: Array[String] = []
		for screen in SCREENS:
			for bug_design in Networks.DESIGNS:
				# A pack can put any two together.
				var bug := Scorebug.create(on_tv.merged({"design": bug_design}, true), home, away)
				var third := LowerThird.make(on_tv, home, away, bug)
				for made: Control in [bug, third]:
					root.add_child(made)
					made.set_anchors_preset(Control.PRESET_TOP_LEFT)
					made.size = screen
				var bug_area := Rect2(bug.origin(), bug.box)
				var middle := screen.x / 2.0
				# The rows of buttons, "Skip replay" and "Highlights".
				var others := {"the score graphic": bug_area, "the news": bug_area.grow_individual(0, LowerThird.NEWS_ROOM if bug.is_low() else 0.0, 0, 0 if bug.is_low() else LowerThird.NEWS_ROOM),
					"the buttons": Rect2(screen.x - 420, 0, 420, 64) if bug.is_low() else Rect2(middle - 210, screen.y - 52, 420, 52),
					"Skip replay": Rect2(screen.x - 130, 0, 130, 60), "Highlights": Rect2(screen.x - 140, screen.y - 52, 140, 52)}
				for box: Vector2 in [third.person_box, third.teams_box]:
					third.box = box
					var area := third.area_used()
					if not Rect2(Vector2.ZERO, screen).encloses(area) or area.position.y < screen.y * (0.55 if bug_design == design else 0.5):
						wrong.append("%s is not low in a picture of %s" % [area, screen])
					for name: String in others:
						if area.intersects(others[name]):
							wrong.append("%s with %s in %s" % [name, bug_design, screen])
				third.c = {"replay": true}
				var low := third.area_used()
				if not Rect2(Vector2.ZERO, screen).encloses(low) or low.position.y < screen.y * 0.65 or (not bug.is_low() and low.intersects(others["the buttons"])):
					wrong.append("%s in a replay in a picture of %s" % [low, screen])
				bug.free()
				third.free()
		_check(wrong.is_empty(), "%s: covers nothing, next to any score graphic and in any window %s" % [design, wrong.slice(0, 6)])


func _test_files() -> void:
	var one := {"id": "one", "name": "One", "role": "regional"}
	var problem := func(more: Dictionary) -> String: return Networks.problem({"networks": [one.merged(more)]}, ["AAA", "BBB"])
	_check(problem.call({}) == "", "a network can leave out its lower third")
	_check(problem.call({"lower_third": "ring", "lower_third_colors": {"main": "#102030"}}) == "" and problem.call({"lower_third": ["ring", "pill"]}) == "", "it can choose a design, a list of them, and colors")
	_check("blob" in problem.call({"lower_third": "blob"}), "an unknown design is refused: %s" % problem.call({"lower_third": "blob"}))
	_check(problem.call({"lower_third_colors": {"main": "reddish"}}) != "", "a color that isn't one is refused: %s" % problem.call({"lower_third_colors": {"main": "reddish"}}))
	_check(problem.call({"lower_third_colors": "red"}) != "" and problem.call({"lower_third": 4}) != "", "so are values of the wrong kind")
	var league := _new_league()
	for design in Networks.DESIGNS:
		var old := Networks.complete(one.merged({"design": design}))
		var third := LowerThird.make({"network": old, "design": design}, league.teams[0], league.teams[1])
		_check((third.get_script() as Script).resource_path.get_file().get_basename() == design, "a file from before gets the lower third that goes with %s" % design)
		third.free()
	var own := Networks.complete(one.merged({"design": ["wedge", "pill"], "lower_third": ["ring", "stack"], "lower_third_colors": {"main": "#102030"}}))
	_check(LowerThird.design_for({"network": own, "design": "pill"}) == "stack" and LowerThird.design_for({"network": own, "design": "wedge"}) == "ring", "a list goes along with the list of score graphics")
	var made := LowerThird.make({"network": own, "design": "pill"}, league.teams[0], league.teams[1])
	root.add_child(made)
	_check(made.main.is_equal_approx(Color("#102030")), "and it has its own colors")
	made.queue_free()
	for network: Dictionary in Networks.read(league.pack)["regional"] + Networks.read(league.pack)["prime_time"] + Networks.read(league.pack)["playoffs"]:
		_check(network["lower_third"] == network["design"], "%s has the set that belongs to it" % network["name"])
	# Coming and going, with less motion too.
	var had := UiKit.motion
	for motion: bool in [true, false]:
		UiKit.motion = motion
		var third := LowerThird.make(_on_tv(league, "wedge", league.teams[0], league.teams[1]), league.teams[0], league.teams[1])
		root.add_child(third)
		var painted := [0]
		third.draw.connect(func() -> void: painted[0] += 1)
		third.put(_samples(0)[0], 2.0)
		var clear := []
		for i in 60:
			third.advance(0.05, 1.0)
			clear.append(third.modulate.a)
			await process_frame
		_check(not third.is_up(), "it goes away by itself after its time")
		if motion:
			_check(painted[0] > 10 and painted[0] < 26 and clear.min() == 1.0, "it is only painted while it moves (%d of 60)" % painted[0])
		else:
			_check(painted[0] <= 2 and clear.min() < 0.2, "with less motion it only fades, and is painted once (%d)" % painted[0])
		third.queue_free()
	UiKit.motion = had


## Watches whole games and compares what is said with the result, which counts on its own.
func _test_facts() -> void:
	var league := _new_league(9)
	league.sim_until(12)
	var tricks := 0
	var goals := 0
	var looked := 0
	var games := 0
	for fixture in league.fixtures:
		if fixture.result:
			continue
		var before := {}
		for team: Team in [fixture.home, fixture.away]:
			for player in team.roster:
				before[player.id] = player.stats.duplicate()
		var result := league.play(fixture, true)
		# The first games, and after them only those with three goals by one player.
		var by := {}
		for entry in result.scoring:
			by[entry["scorer"]] = int(by.get(entry["scorer"], 0)) + 1
		if games >= 5 and (by.is_empty() or by.values().max() < 3):
			continue
		games += 1
		if games > 7:
			break
		var sim := MatchDirector.new(fixture.home, fixture.away, league.game_rules(fixture), result)
		var told := {}
		var desk := TvDesk.new()
		var on_tv := Networks.plan(league, fixture)
		var bug := Scorebug.create(on_tv, fixture.home, fixture.away)
		root.add_child(bug)
		desk.setup(sim, on_tv, fixture.home, fixture.away, bug)
		root.add_child(desk)
		desk.set_process(false)
		desk.begin(true)
		sim.announced.connect(desk.tell)
		var third := desk.third
		var was_up := false
		var number := 0
		var wrong: Array[String] = []
		var guard := 0
		while not sim.is_finished() and guard < 1000000:
			guard += 1
			sim.step()
			desk.update(MatchDirector.STEP, 1.0)
			third.advance(MatchDirector.STEP, 1.0)
			if third.is_up() and not was_up and third.c["kind"] == "goal":
				# This goal and those before it, as in the list of goals.
				var entry := result.scoring[number]
				number += 1
				var tonight := 0
				for i in number:
					tonight += 1 if result.scoring[i]["scorer"] == entry["scorer"] else 0
				var facts := {}
				for fact: Array in third.c["facts"]:
					facts[fact[1]] = fact[0]
				var id: int = entry["scorer"]
				if third.c["name"] != sim._players[id].full_name() or int(facts["SEASON"]) != int(before[id].get("g", 0)) + tonight or int(facts.get("TONIGHT", 1)) != tonight:
					wrong.append("%s for goal %d of %s" % [third.c, tonight, sim._players[id].full_name()])
				if ("HAT TRICK" in third.c["note"]) != (tonight == 3 and entry["period"] <= 3):
					wrong.append("%s with %d tonight" % [third.c["note"], tonight])
				if sim.goals[0] + sim.goals[1] != number:
					wrong.append("goal %d is told at %s" % [number, sim.goals])
				tricks += 1 if "HAT TRICK" in third.c["note"] else 0
				goals += 1
			was_up = third.is_up()
			# At the end of each period everything so far has to add up.
			if sim.phase == Phase.WHISTLE and sim.is_period_over() and not told.has(sim.period) and sim.celebrating < 0 and sim._shot.is_empty():
				told[sim.period] = true
				looked += 1
				var counted := TvFacts.so_far(sim)
				var totals := [0, 0]
				for side in 2:
					for player in sim.dressed[side]:
						totals[side] += int(counted["players"].get(player.id, {}).get("s", 0))
				if totals != Array(sim.shots):
					wrong.append("shots %s, not %s" % [totals, sim.shots])
		_check(sim.is_finished() and number >= result.scoring.size() - 1, "%s at %s: %d of %d goals were told" % [fixture.away.id, fixture.home.id, number, result.scoring.size()])
		var end := TvFacts.so_far(sim)
		for id: int in result.box:
			var own: Dictionary = end["players"].get(id, {})
			for key: String in ["g", "a", "s", "sv", "ga"]:
				if int(own.get(key, 0)) != int(result.box[id].get(key, 0)):
					wrong.append("%s %s: %d, not %d" % [sim._players[id].full_name(), key, int(own.get(key, 0)), int(result.box[id].get(key, 0))])
		for side in 2:
			var team: Dictionary = result.team_stats[side]
			if end["pp"][side] != int(team["pp"]) or end["ppg"][side] != int(team["ppg"]):
				wrong.append("power plays %s of %s, not %s of %s" % [end["ppg"][side], end["pp"][side], team["ppg"], team["pp"]])
		var last := TvFacts.summary(sim, end, on_tv)
		_check(last["tag"].begins_with("FINAL") and last["big"] == [str(result.goals[0]), str(result.goals[1])], "it ends with the final score: %s %s" % [last["tag"], last["big"]])
		_check(wrong.is_empty(), "everything it says is true %s" % [wrong.slice(0, 5)])
		desk.queue_free()
		bug.queue_free()
		await process_frame
	_check(goals > 25 and looked > 12, "enough was compared (%d goals, %d periods)" % [goals, looked])
	_check(tricks > 0, "a third goal is a hat trick, and nothing else is (%d)" % tricks)


## Whole matches as they are watched: when the graphics come up, and that the match doesn't notice.
func _test_match() -> void:
	var league := _new_league(9)
	league.sim_until(6)
	var untouched := _copy(league)
	var designs := {}
	for fixture in league.fixtures:
		if fixture.result or fixture.day != league.day:
			continue
		var on_tv := Networks.plan(league, fixture)
		if designs.has(on_tv["design"]):
			continue
		designs[on_tv["design"]] = true
		var played := league.play(fixture, true)
		var before := JSON.stringify([played.goals, played.shots, played.scoring, played.box, played.team_stats, played.plays])
		var luck := league.luck.state
		var view := Match3D.new()
		view.setup(fixture.home, fixture.away, league.game_rules(fixture), played, league.sponsors, {}, on_tv)
		root.add_child(view)
		view.set_process(false)
		await process_frame
		view._desk.set_process(false)
		# The same match without any graphics, step for step.
		var alone := MatchDirector.new(fixture.home, fixture.away, league.game_rules(fixture), played)
		var sim := view.sim
		var third := view._desk.third
		var kinds := {}
		var over_play := 0
		var at_faceoff := 0
		var early := 0
		var longest := 0.0
		var same := true
		var was_up := false
		var after := 0.0
		while after < 6.0:
			sim.step()
			if not alone.is_finished():
				alone.step()
				same = same and alone.puck == sim.puck and alone.clock == sim.clock and alone.goals == sim.goals
			view._scorebug.update(sim, MatchDirector.STEP, 1.0)
			view._desk.update(MatchDirector.STEP, 1.0)
			third.advance(MatchDirector.STEP, 1.0)
			if third.is_up():
				longest = longest + MatchDirector.STEP if not sim.is_finished() else 0.0
				over_play += 1 if sim.phase == Phase.PLAY else 0
				at_faceoff += 1 if sim.phase == Phase.LINE_UP and sim.time_to_faceoff() < 0.9 else 0
				if not was_up:
					kinds[third.c["kind"]] = int(kinds.get(third.c["kind"], 0)) + 1
					early += 1 if third.c["kind"] == "goal" and int(kinds["goal"]) > sim.goals[0] + sim.goals[1] else 0
			was_up = third.is_up()
			after += MatchDirector.STEP if sim.is_finished() else 0.0
		_check(over_play == 0 and at_faceoff == 0, "%s: never while the puck is in play or being dropped (%d, %d)" % [on_tv["design"], over_play, at_faceoff])
		_check(early == 0, "%s: no goal is told before it is in" % on_tv["design"])
		_check(int(kinds.get("matchup", 0)) == 1 and int(kinds.get("summary", 0)) >= 1 and third.is_up() and third.c["kind"] == "summary", "%s: the teams come up once and it ends with the score" % on_tv["design"])
		var quiet := int(kinds.get("player", 0)) + int(kinds.get("goalie", 0))
		_check(quiet >= 1 and quiet <= 13, "%s: now and then somebody's numbers (%s)" % [on_tv["design"], kinds])
		_check(same, "%s: every moment of the match is the same with and without it" % on_tv["design"])
		_check(JSON.stringify([played.goals, played.shots, played.scoring, played.box, played.team_stats, played.plays]) == before, "%s: so is the result" % on_tv["design"])
		_check(league.luck.state == luck, "%s: and it uses no luck" % on_tv["design"])
		# A replay takes over and gives back the picture.
		for moment in sim._moments:
			for play: Dictionary in moment["plays"]:
				if play["play"] == "goal":
					view._desk.show_replay(play)
					_check(third.is_up() and third.is_replay() and third.c["kind"] == "goal", "a replay has its own")
					view._desk.end_replay()
					_check(not third.is_up(), "and it goes with the replay")
					break
			if third.c.has("replay"):
				break
		view.queue_free()
		await process_frame
		if designs.size() == 3:
			break
	_check(_state(league) == _state(untouched), "watching changes nothing in the league")
	Networks.on_air = Networks.complete(Networks.SPARE)