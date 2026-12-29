extends "res://tests/test_base.gd"
## Checks the blue lines, the goals and what stops play in watched games. Run from the project folder with:
##   godot --headless --path . --script res://tests/line_tests.gd
## Add `-- rates` or `-- lines` for one part.

const LINE := MatchDirector.BLUE_LINE

var _calls := 0
var _seen_calls := 0
var _soon_calls := 0
var _called := -1


func _initialize() -> void:
	var league := LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, 9)
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "rates" in args:
		_test_rates(league)
	if args.is_empty() or "lines" in args:
		_test_lines(league)
	_finish()


## The numbers are what 60 real games had, with room for luck.
func _test_rates(league: League) -> void:
	var counts := {}
	const GAMES := 60
	for i in GAMES:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		for play in GameSim.play(league.fixtures[i].home, league.fixtures[i].away, league.rules, rng, true).plays:
			counts[play["play"]] = counts.get(play["play"], 0.0) + 1.0 / GAMES
	for real: Array in [["offside", 5.3, 1.2], ["icing", 8.2, 1.6], ["out_of_play", 9.7, 1.7], ["freeze", 17.6, 2.5], ["faceoff", 58.9, 4.5]]:
		var here: float = counts.get(real[0], 0.0)
		_check(absf(here - real[1]) < real[2], "%s happens about %.1f times a game (%.1f)" % [real[0], real[1], here])


func _test_lines(league: League) -> void:
	var entries := 0
	var early := 0
	var posts := 0
	var through := 0
	for i in 5:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var home := league.fixtures[i].home
		var away := league.fixtures[i].away
		var sim := MatchDirector.new(home, away, league.rules, GameSim.play(home, away, league.rules, rng, true))
		var over: Array[float] = [-99.0, -99.0]
		# The same, at the moment the puck went in.
		var then: Array[float] = [-99.0, -99.0]
		sim.announced.connect(func(text: String) -> void:
			if text.begins_with("Offside"):
				_calls += 1
				_called = sim._moments[sim._next]["main"]["with"]
				_soon_calls += 1 if absf(sim.puck.x) < LINE - 0.1 else 0)
		while not sim.is_finished():
			var from := sim.puck.x
			var side := sim._possession
			for each in 2:
				over[each] = _furthest(sim, each)
			sim.step()
			for each in 2:
				var ahead := sim.attack_direction(each)
				if sim.puck.x * ahead > LINE and from * ahead <= LINE:
					then[each] = over[each]
			if _called >= 0:
				_seen_calls += 1 if then[_called] > 0.0 else 0
				_called = -1
			if sim.phase != MatchDirector.Phase.PLAY:
				continue
			var way := sim.attack_direction(side)
			if sim.puck.x * way > LINE and from * way <= LINE:
				entries += 1
				early += 1 if over[side] > 1.0 else 0
			for skater in sim.skaters:
				if skater.role == "G" and absf(skater.pos.x) > MatchDirector.GOAL_LINE - 0.35 and absf(skater.pos.y) > 0.6:
					posts += 1
			for at in sim._body.trail:
				# Right after a goal the trail is still the one of the goal.
				if Vector2(at.x, at.z).distance_to(sim.puck) > 4.0:
					continue
				var deep := absf(at.x) - MatchDirector.GOAL_LINE
				if sim.puck_holder() == null and not sim._body.in_net and deep > 0.05 and deep < 1.0 and absf(at.z) < 0.88 and at.y < 1.18:
					through += 1
	_check(_seen_calls >= _calls * 0.6, "Most offsides show someone over the line first (%d of %d)" % [_seen_calls, _calls])
	_check(_soon_calls == 0, "No offside is called before the puck is over the line (%d)" % _soon_calls)
	_check(early < entries * 0.17, "Hardly anyone else is in the zone before the puck (%d of %d times)" % [early, entries])
	_check(posts < 150, "Goalies don't stand in the posts (%d steps)" % posts)
	_check(through == 0, "No loose puck gets into a net from the side or the back (%d)" % through)


## How far the furthest of a side without the puck is over the line.
func _furthest(sim: MatchDirector, side: int) -> float:
	var most := -99.0
	for skater in sim.skaters:
		if skater.side == side and skater.role != "G" and skater != sim.carrier and not skater.leaving and skater.down <= 0.0:
			most = maxf(most, skater.pos.x * sim.attack_direction(side) - LINE)
	return most
