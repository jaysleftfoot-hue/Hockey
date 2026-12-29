class_name Handedness
extends RefCounted
## What playing on the side that doesn't suit a player's shot does to him. Only the game sim
## (GameSim) applies this. Slots are "LW", "C", "RW", "LD", "RD" and "G".
##
## The natural side is the side of his shot: a left shot on the left, a right shot on the right.
## The effects are small on purpose, and gains and losses roughly cancel out.

## Percent added to or taken from each skill on the wrong side. A league can change these with the
## rules "off_wing" and "off_side_defense", or turn them off with "shooting_hand_matters".
const OFF_WING := {"shooting": 4.0, "passing": -3.0, "defending": -3.0}
const OFF_SIDE_DEFENSE := {"shooting": 2.0, "passing": -3.0, "defending": -3.0}
## A player who suits his side only goes ahead of one who is at most this much better.
const CLOSE_IN_ABILITY := 2

const _NORMAL := {"shooting": 1.0, "passing": 1.0, "defending": 1.0}


## True when the slot is on the side that doesn't suit his shot. Never for centers and goalies.
static func is_off_side(player: Player, slot: String) -> bool:
	match slot:
		"LW", "LD":
			return player.shoots == "R"
		"RW", "RD":
			return player.shoots == "L"
	return false


## What to multiply his skills by in this slot: { shooting, passing, defending }. 1.0 is normal.
## "defending" is for Player.defend(), the others are for the ratings of the same name.
static func multipliers(player: Player, slot: String, rules: Dictionary) -> Dictionary:
	if not is_off_side(player, slot) or not bool(rules.get("shooting_hand_matters", true)):
		return _NORMAL
	var defaults := OFF_SIDE_DEFENSE if slot in ["LD", "RD"] else OFF_WING
	var percent: Dictionary = rules.get("off_side_defense" if slot in ["LD", "RD"] else "off_wing", defaults)
	var result := {}
	for skill: String in _NORMAL:
		result[skill] = 1.0 + float(percent.get(skill, defaults[skill])) / 100.0
	return result


## A short explanation for the lines screen, or "" when there is nothing to say.
static func note(player: Player, slot: String, rules: Dictionary) -> String:
	var effect := multipliers(player, slot, rules)
	var better: Array[String] = []
	var worse: Array[String] = []
	for skill: String in effect:
		if effect[skill] > 1.0:
			better.append(skill)
		elif effect[skill] < 1.0:
			worse.append(skill)
	if better.is_empty() and worse.is_empty():
		return ""
	var parts: Array[String] = []
	if not better.is_empty():
		parts.append("a little better at " + " and ".join(better))
	if not worse.is_empty():
		parts.append("a little worse at " + " and ".join(worse))
	return "%s: %s" % ["Off side" if slot in ["LD", "RD"] else "Off wing", ", ".join(parts)]
