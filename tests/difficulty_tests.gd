extends SceneTree
## Checks the difficulty levels and what they do to the assistant.
var fails := 0


func _initialize() -> void:
	go.call_deferred()


func check(ok: bool, what: String) -> void:
	print(("pass  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func go() -> void:
	var league := LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, 9)
	Owner.hire(league, league.teams[4])
	var user := league.user_team
	var other: Team = league.teams[11]
	check(Difficulty.level(league) == Difficulty.NORMAL and Difficulty.title(league) == "Pro" and Difficulty.LEVELS.size() == 6, "six levels, and a new league starts on Pro")

	# Contracts: only the user's price moves.
	var player: Player = other.roster[0]
	for one in other.roster:
		if one.overall() > player.overall():
			player = one
	var prices: Array = []
	var theirs: Array = []
	for at in Difficulty.LEVELS.size():
		Difficulty.set_level(league, at)
		prices.append(Contracts.asking_price(league, player, user, 3))
		theirs.append(Contracts.asking_price(league, player, other, 3))
	var rising: bool = true
	for at in range(1, prices.size()):
		rising = rising and prices[at] > prices[at - 1]
	check(rising, "players ask the user for more on every higher level: %s" % [prices])
	check(theirs.min() == theirs.max(), "computer teams always pay the same")

	# Trades: how many of the same offers get a yes.
	var yes: Array = []
	for at in Difficulty.LEVELS.size():
		Difficulty.set_level(league, at)
		var count := 0
		for i in 12:
			for k in 12:
				var offer := TradeOffer.new(user, other)
				offer.assets = [[user.roster[i]], [other.roster[k]]]
				if bool(Trades.answer(league, offer, other)["accepted"]):
					count += 1
		yes.append(count)
	var falling: bool = yes[0] > yes[-1]
	for at in range(1, yes.size()):
		falling = falling and yes[at] <= yes[at - 1]
	check(falling, "of 144 one-for-one offers, fewer are accepted on every higher level: %s" % [yes])
	# Two computer teams among themselves don't care.
	var third: Team = league.teams[2]
	var between: Array = []
	for at in [0, 5]:
		Difficulty.set_level(league, at)
		var count := 0
		for i in 12:
			for k in 12:
				var offer := TradeOffer.new(third, other)
				offer.assets = [[third.roster[i]], [other.roster[k]]]
				if bool(Trades.answer(league, offer, other)["accepted"]):
					count += 1
		between.append(count)
	check(between[0] == between[1], "trades between two computer teams are judged the same: %s" % [between])

	# Owner.
	Difficulty.set_level(league, 0)
	var easy := [Difficulty.trust_change(league, -20), Difficulty.trust_change(league, 20)]
	Difficulty.set_level(league, 5)
	var hard := [Difficulty.trust_change(league, -20), Difficulty.trust_change(league, 20)]
	Difficulty.set_level(league, Difficulty.NORMAL)
	var normal := [Difficulty.trust_change(league, -20), Difficulty.trust_change(league, 20)]
	check(normal == [-20, 20], "on Pro the owner judges as before")
	check(easy[0] > -20 and easy[1] > 20 and hard[0] < -20 and hard[1] < 20, "the owner is kinder below Pro and stricter above: %s %s" % [easy, hard])

	# Success makes the top levels harder, and only those.
	var extra: Array = []
	for at in Difficulty.LEVELS.size():
		Difficulty.set_level(league, at)
		Owner.hire(league, user)
		var before := [Difficulty.trades(league), Difficulty.salaries(league, user)]
		for i in 2:
			Difficulty.note_deal(league)
		check(Difficulty.trades(league) == before[0], "%s: two trades a year bother nobody" % Difficulty.LEVELS[at])
		for i in 4:
			Difficulty.note_deal(league)
		league.owner["fame"] = 1.0
		extra.append([snappedf(Difficulty.trades(league) / before[0], 0.01), snappedf(Difficulty.salaries(league, user) / before[1], 0.01)])
		check((Difficulty.reputation(league) == "") == (at <= Difficulty.NORMAL), "%s: the user is told when his success costs him" % Difficulty.LEVELS[at])
	check(extra[3] == [1.0, 1.0] and extra[4][0] > 1.0 and extra[4][1] > 1.0 and extra[5][0] > extra[4][0] and extra[5][1] > extra[4][1], "busy traders and winners pay more above Pro: %s" % [extra])
	var remembered := float(league.owner["deals"])
	Owner.set_goal(league)
	check(float(league.owner["deals"]) == remembered / 2.0, "half of it is forgotten each year")
	var swap := TradeOffer.new(user, other)
	swap.assets = [[user.roster[0]], [other.roster[0]]]
	Trades.complete(league, swap)
	check(float(league.owner["deals"]) == remembered / 2.0 + 1.0, "a trade of the user's is noticed")
	Owner.hire(league, user)

	# Saving.
	Difficulty.set_level(league, 5)
	var data: Dictionary = JSON.parse_string(JSON.stringify(league.to_dict()))
	var loaded := League.from_dict(data)
	check(loaded != null and Difficulty.title(loaded) == "Bon Hall of Fame", "the level is saved with the league")
	(data["rules"] as Dictionary).erase("difficulty")
	var older := League.from_dict(data)
	check(older != null and Difficulty.level(older) == Difficulty.NORMAL, "a save from before the setting plays on Pro")

	_check_assistant()

	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## The same summer on every level, all of it left to the assistant.
func _check_assistant() -> void:
	var picks: Array = []
	var teams: Array = []
	var paid: Array = []
	for at in Difficulty.LEVELS.size():
		var pick := 0.0
		var strength := 0.0
		var over := 0.0
		var count := 0
		for league_seed in [3, 4, 5]:
			var league := LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, league_seed)
			Difficulty.set_level(league, at)
			for i in [2, 9, 16, 23, 30]:
				league.user_team = league.teams[i]
				Rosters.prepare(league, league.user_team, true)
				strength += _dressed(league.user_team) / 15.0
				if not SeasonCycle.problems(league).is_empty():
					check(false, "%s, %s: a team the assistant sets can play" % [Difficulty.LEVELS[at], league.user_team.name])
			var best: Array[Player] = league.draft.prospects.duplicate()
			best.sort_custom(func(a: Player, b: Player) -> bool: return Draft.own_score(league, a) > Draft.own_score(league, b))
			for i in 5:
				league.year += 1
				var liked: Player = best[0]
				for player in best:
					if Draft.own_score(league, player) + Assistant.mistake(league, player) > Draft.own_score(league, liked) + Assistant.mistake(league, liked):
						liked = player
				pick += best.find(liked) / 15.0
			for player in league.user_team.everyone().slice(0, 6):
				player.contract_years = 0
			league.phase = League.RESIGNING
			league.user_team.dead_cap.clear()
			for player in league.user_team.everyone():
				var asks := Contracts.asking_price(league, player, league.user_team, 1)
				if player.contract_years == 0 and Contracts.extend(league, league.user_team, player, 1, Assistant.pays(league)) == "":
					over += float(player.salary) / asks
					count += 1
		picks.append(snappedf(pick, 0.1))
		teams.append(snappedf(strength, 0.01))
		paid.append(snappedf(over / maxi(count, 1), 0.01))
	print("      the player he drafts first is really number %s, his lineups %s, he pays %s" % [picks, teams, paid])
	check(picks[0] == 0.0 and picks[5] > 15.0 and picks[5] > picks[3] and picks[3] >= picks[1], "he drafts worse on higher levels")
	check(teams[0] >= teams[3] and teams[3] > teams[4] and teams[4] > teams[5], "he picks worse lineups on higher levels")
	check(paid[0] <= paid[3] and paid[5] > paid[4] and paid[4] > paid[3], "he wastes money on the highest levels")


## The average overall of the skaters and the goalie who play.
func _dressed(team: Team) -> float:
	var lineup := team.lineup()
	var sum := 0.0
	for group: String in ["forwards", "defense"]:
		for unit: Array in lineup[group]:
			for player: Player in unit:
				sum += player.overall()
	return (sum + lineup["goalie"].overall()) / 19.0
