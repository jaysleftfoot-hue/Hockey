class_name Generational
extends RefCounted
## The kind of player who comes along once in a while: everybody has known his name for years, he can play in the league
## at 18 and he becomes one of the best there are. One arrives at least every LONGEST_WAIT drafts, and nobody knows which.

const VERDICT := "generational"
const LONGEST_WAIT := 7
## The chance in any other year.
const CHANCE := 0.1
## A new league may already have waited this long for one.
const HEAD_START := 5
const POTENTIAL := [98, 99]
## How good he is at 18, in points above an average regular. Other prospects are far below one.
const READY := [4.0, 8.0]
## An Easter egg: once in so many classes there is a center better than anyone who ever played.
const GREAT_ONE_IN := 100_000
const GREAT := "great"
## What each of his ratings is at 18, what they gain every year, and until what age nothing slows him down.
const GREAT_START := 92
const GREAT_GROWTH := 3.0
const GREAT_UNTIL := 35
const GREAT_NUMBER := 99
## Ratings stop at 99, but he does not: how much better he is with the puck in games, in rating points.
const GREAT_TOUCH := 45.0


static func is_one(player: Player) -> bool:
	return player.verdict == VERDICT or is_great(player)


static func is_great(player: Player) -> bool:
	return player.verdict == GREAT


## What a player has in games that his ratings can't show.
static func touch(player: Player) -> float:
	return GREAT_TOUCH if is_great(player) else 0.0


static func rolls_great(dice: RandomNumberGenerator) -> bool:
	return dice.randi_range(1, GREAT_ONE_IN) == 1


## Decides whether this class has one, and if so turns its best skater into him.
static func visit(league: League, players: Array[Player]) -> void:
	# A dice of its own, so that everything else about the class stays as it was.
	var dice := RandomNumberGenerator.new()
	dice.seed = hash("generational/%d/%d" % [league.rng.seed, league.year])
	var egg := RandomNumberGenerator.new()
	egg.seed = hash("great/%d/%d" % [league.rng.seed, league.year])
	if rolls_great(egg):
		make_great(league, players)
		return
	if league.last_generational == 0:
		league.last_generational = league.year - dice.randi_range(1, HEAD_START)
	if league.year - league.last_generational < LONGEST_WAIT and dice.randf() >= CHANCE:
		return
	var best: Player = null
	var best_score := -INF
	for player in players:
		var score := player.potential - float(league.talent[player.group()])
		if not player.is_goalie() and score > best_score:
			best = player
			best_score = score
	if best:
		league.last_generational = league.year
		_make(league, best, dice)


## Turns the best center of the class into the greatest of all time.
static func make_great(league: League, players: Array[Player]) -> void:
	var best: Player = null
	for player in players:
		if player.position == "C" and (best == null or player.potential > best.potential):
			best = player
	if best == null:
		return
	league.last_generational = league.year
	for key: String in Player.SKATER_RATINGS:
		best.set_rating(key, GREAT_START)
	best.potential = 99
	best.scout_error = 0
	best.scout_range = 0
	best.number = GREAT_NUMBER
	best.verdict = GREAT


static func _make(league: League, player: Player, dice: RandomNumberGenerator) -> void:
	player.potential = dice.randi_range(POTENTIAL[0], POTENTIAL[1])
	var wanted := float(league.talent[player.group()]) + dice.randf_range(READY[0], READY[1])
	# Ratings stop at 99, so it can take more than one step.
	for step in 4:
		Development._change_ratings(player, wanted - player.overall(), 0.0, dice)
	player.scout_error = -dice.randi_range(0, 2)
	player.scout_range = 3
	player.verdict = VERDICT


## This year's, or null.
static func in_class(league: League) -> Player:
	if league.draft:
		for player in league.draft.prospects:
			if is_one(player):
				return player
	return null


## What everybody is saying, or "".
static func text(league: League) -> String:
	var player := in_class(league)
	if player and is_great(player):
		return "Nobody has ever seen anything like %s (%s). People already call him the best there will ever be." % [player.full_name(), player.position]
	return "%s (%s) is a generational talent. Every team wants the first pick." % [player.full_name(), player.position] if player else ""
