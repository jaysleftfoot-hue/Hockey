extends "res://tests/test_base.gd"
## Checks that a generational talent comes along at least every seven drafts, and that he becomes one.
##   godot --headless --path . --script res://tests/generational_tests.gd

const YEARS := 280


func _initialize() -> void:
	var league := _new_league(5)
	league.user_team = league.teams[0]
	SeasonCycle.open(league)
	var gaps: Array[int] = []
	var last := 0
	var found: Array[Player] = []
	var first := league.year
	var most := 0
	var clear_favorite := 0
	for i in YEARS:
		league.year += 1
		var players := Draft.make_class(league, 60)
		Generational.visit(league, players)
		var here := players.filter(func(p: Player) -> bool: return Generational.is_one(p))
		most = maxi(most, here.size())
		if here.is_empty():
			continue
		gaps.append(league.year - (last if last > 0 else first))
		last = league.year
		found.append(here[0])
		Draft.sort_by_scouts(league, players)
		clear_favorite += int(players[0] == here[0])
	_check(most == 1, "never two in one class")
	_check(gaps.max() <= Generational.LONGEST_WAIT, "never more than %d years apart (longest %d)" % [Generational.LONGEST_WAIT, gaps.max()])
	_check(gaps.min() < 4, "sometimes sooner, so nobody can count on it %s" % [gaps.slice(0, 20)])
	print("      one every %.1f years" % (YEARS / float(found.size())))
	_check(clear_favorite == found.size(), "everybody has him first (%d of %d)" % [clear_favorite, found.size()])
	var start := found.map(func(p: Player) -> int: return p.overall())
	_check(found.all(func(p: Player) -> bool: return p.overall() >= float(league.talent[p.group()]) + 2.0), "he can play at 18 (%d to %d overall)" % [start.min(), start.max()])
	Scouting._study(league, found[0], Scouting.FULL)
	_check(Generational.is_one(found[0]), "scouting him changes nothing")
	var peaks: Array[int] = []
	for p in found:
		var peak := 0
		while p.age < 30:
			p.age += 1
			Development.age_player(p, league.rng)
			peak = maxi(peak, p.overall())
		peaks.append(peak)
	peaks.sort()
	print("      best overall of each: ", peaks)
	_check(peaks[0] >= 93 and peaks[peaks.size() / 2] >= 96, "he becomes one of the best there are (%d to %d)" % [peaks[0], peaks[-1]])

	# In a real league, and saved.
	league = _new_league(5)
	league.last_generational = league.year - Generational.LONGEST_WAIT
	SeasonCycle.open(league)
	var him := Generational.in_class(league)
	_check(him != null and league.last_generational == league.year, "he comes when it has been seven years")
	_check(league.news.any(func(entry: Dictionary) -> bool: return him.full_name() in str(entry["text"])), "the news talk about him: %s" % Generational.text(league))
	var loaded := _copy(league)
	_check(loaded.last_generational == league.last_generational and Generational.in_class(loaded) != null and Generational.in_class(loaded).id == him.id, "he survives saving and loading")
	_check(_state(loaded) == _state(league), "nothing else is lost")
	_great()
	_finish()


## The Easter egg.
func _great() -> void:
	var dice := RandomNumberGenerator.new()
	var hits := 0
	for i in 3_000_000:
		dice.seed = i * 7919 + 13
		hits += int(Generational.rolls_great(dice))
	_check(hits >= 14 and hits <= 50, "the best of all time is in one of 100,000 classes (%d in 3,000,000)" % hits)
	var league := _new_league(6)
	SeasonCycle.open(league)
	Generational.make_great(league, league.draft.prospects)
	var him := Generational.in_class(league)
	_check(him != null and Generational.is_great(him) and him.number == 99 and him.position == "C", "he is a center with number 99")
	print("      ", Generational.text(league))
	var ranked := league.draft.prospects.duplicate()
	Draft.sort_by_scouts(league, ranked)
	_check(ranked[0] == him, "everybody has him first")
	var loaded := _copy(league)
	_check(Generational.is_great(Generational.in_class(loaded)), "he survives saving and loading")
	var by_age := {18: him.overall()}
	while him.age < 40:
		him.age += 1
		Development.age_player(him, league.rng)
		by_age[him.age] = him.overall()
	print("      overall by age: ", by_age)
	_check(by_age[18] >= 90 and by_age[21] == 99 and by_age[34] == 99 and by_age[40] < 99, "he is the best at once and for a very long time")
