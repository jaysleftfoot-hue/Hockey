class_name SimMath
extends RefCounted
## Formulas shared by GameSim and the 3D match, so ratings mean the same in both.

const AVERAGE_GOAL_CHANCE := 0.098


## How much better a is than b as a multiplier: 1.0 when equal.
static func edge(a: float, b: float, strength := 0.015) -> float:
	return exp((a - b) * strength)


static func goalie_skill(goalie: Player) -> float:
	return (goalie.rating("reflexes") + goalie.rating("positioning")) / 2.0


## Chance that a shot on goal goes in. quality is 1.0 for an average scoring chance.
## shooting is the shooter's multiplier from Handedness.
static func goal_chance(shooter: Player, goalie: Player, quality := 1.0, shooting := 1.0) -> float:
	var skill := edge(shooter.rating("shooting") * shooting, goalie_skill(goalie), 0.012)
	return clampf(AVERAGE_GOAL_CHANCE * quality * skill, 0.005, 0.6)


## Picks an index at random, in proportion to the weights.
static func pick(weights: Array[float], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for weight in weights:
		total += weight
	var roll := rng.randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll < 0.0:
			return i
	return weights.size() - 1


## Three rounds and then sudden death. Returns the winning side.
static func shootout(shooters: Array, goalies: Array[Player], rng: RandomNumberGenerator) -> int:
	var score: Array[int] = [0, 0]
	var attempt := 0
	while attempt < 3 or score[0] == score[1]:
		for side in 2:
			var options: Array = shooters[side]
			var shooter: Player = options[attempt % options.size()]
			if rng.randf() < goal_chance(shooter, goalies[1 - side], 3.3):
				score[side] += 1
		attempt += 1
	return 0 if score[0] > score[1] else 1


## A lineup's forwards, best shooters first.
static func shootout_order(lineup: Dictionary) -> Array:
	var order: Array = []
	for forwards: Array in lineup["forwards"]:
		order.append_array(forwards)
	order.sort_custom(func(a: Player, b: Player) -> bool: return a.rating("shooting") > b.rating("shooting"))
	return order


## Finishes a tied game with a shootout. The winner is credited with one extra goal.
static func settle_shootout(result: GameResult, lineups: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	var goalies: Array[Player] = [lineups[0]["goalie"], lineups[1]["goalie"]]
	var winner := shootout([shootout_order(lineups[0]), shootout_order(lineups[1])], goalies, rng)
	result.goals[winner] += 1
	result.decided_in = "SO"
