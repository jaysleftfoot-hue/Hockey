class_name Tendencies
extends RefCounted
## How a player likes to play, whatever his ability: each is a number from 0 to 100, with 50 in the middle.
## StyleEffects says what they do in a game. Every one of them gains something and costs something.

## What each is called at both ends, who has it ("F", "D", "G"), and what it does.
const ALL := {
	"shoot": {"title": "Shooting", "low": "Pass first", "high": "Shoot first", "for": ["F", "D"],
		"low_text": "Looks for a teammate: more assists, fewer shots.", "high_text": "Shoots whenever he can: more shots and goals, fewer assists."},
	"net": {"title": "Favorite place", "low": "Perimeter", "high": "Net front", "for": ["F", "D"],
		"low_text": "Carries the puck and shoots from further out.", "high_text": "Lives in front of the net: fewer shots, but better ones. He gets hit more and handles the puck less."},
	"power": {"title": "Shot", "low": "Quick release", "high": "Big shot", "for": ["F", "D"],
		"low_text": "Gets the puck on net before it can be blocked.", "high_text": "Winds up: harder to stop, but blocked and missed more often."},
	"risk": {"title": "With the puck", "low": "Safe", "high": "Creative", "for": ["F", "D"],
		"low_text": "Takes the simple play.", "high_text": "Tries the difficult pass: more controlled entries and chances, more giveaways."},
	"join": {"title": "Attacking", "low": "Stays back", "high": "Joins the rush", "for": ["D"],
		"low_text": "Stays home, so less happens at both ends.", "high_text": "Jumps into the attack: more points for him, more chances at both ends."},
	"forecheck": {"title": "Forechecking", "low": "Stays high", "high": "Goes deep", "for": ["F"],
		"low_text": "Waits in the neutral zone and saves his legs.", "high_text": "Chases pucks behind the net: wins more of them, but tires and leaves more room behind him."},
	"physical": {"title": "Contact", "low": "Uses his stick", "high": "Finishes checks", "for": ["F", "D"],
		"low_text": "Takes the puck away rather than the man.", "high_text": "Hits everything: wins pucks along the boards, but steals fewer and gets caught out of place."},
	"discipline": {"title": "Discipline", "low": "On the edge", "high": "Disciplined", "for": ["F", "D"],
		"low_text": "Hard to get past, and often in the penalty box.", "high_text": "Rarely in the box, but gives opponents more room."},
	"fight": {"title": "Fighting", "low": "Never fights", "high": "Drops the gloves", "for": ["F", "D"],
		"low_text": "Stays out of it.", "high_text": "Stands up for his team, five minutes at a time."},
	"block": {"title": "Shot blocking", "low": "Leaves it to the goalie", "high": "Gets in the way", "for": ["F", "D"],
		"low_text": "Gives his goalie a clear view.", "high_text": "Blocks a lot of shots, and hides some of the others from his goalie."},
	"streaky": {"title": "From night to night", "low": "Steady", "high": "Streaky", "for": ["F", "D", "G"],
		"low_text": "Much the same every night.", "high_text": "Great nights and poor ones, and longer hot and cold spells."},
	"challenge": {"title": "Depth", "low": "Stays deep", "high": "Challenges", "for": ["G"],
		"low_text": "Deep in his net: quick across for passes and rebounds, more open to shots from further out.", "high_text": "Comes out to cut the angle: strong on long shots, weaker on rebounds and against teams that pass well."},
	"smother": {"title": "Loose pucks", "low": "Keeps play going", "high": "Covers up", "for": ["G"],
		"low_text": "Steers pucks to the corners: few faceoffs beside him, more second chances.", "high_text": "Freezes everything: fewer second chances, more faceoffs beside him."},
	"play_puck": {"title": "Handling the puck", "low": "Stays in net", "high": "Plays the puck", "for": ["G"],
		"low_text": "Leaves it to his defensemen: no mistakes, but opponents win more of the pucks they shoot in.", "high_text": "Stops dump-ins and helps the breakout, with the odd costly mistake."},
}
## How ratings usually differ by position, so that a defenseman's shot is compared with other defensemen's.
const USUAL := {
	"F": {"skating": 0.0, "shooting": 0.0, "passing": 0.0, "puck_handling": 0.0, "checking": -4.0, "defense": -5.0},
	"D": {"skating": 0.0, "shooting": -8.0, "passing": 0.0, "puck_handling": -5.0, "checking": 4.0, "defense": 5.0},
	"G": {"reflexes": 0.0, "positioning": 0.0, "rebounds": 0.0},
}
## How many points a tendency moves for each point a rating stands out from the player's others.
const FROM_RATINGS := {
	"shoot": {"shooting": 0.6, "passing": -0.8}, "net": {"checking": 0.45, "shooting": 0.2, "skating": -0.5},
	"power": {"shooting": 0.6, "puck_handling": -0.5}, "risk": {"puck_handling": 0.7, "passing": 0.3, "defense": -0.7},
	"join": {"passing": 0.5, "shooting": 0.4, "skating": 0.3, "defense": -0.9}, "forecheck": {"skating": 0.4, "checking": 0.6, "shooting": -0.3},
	"physical": {"checking": 1.2, "skating": -0.2}, "discipline": {"checking": -0.5, "passing": 0.2}, "fight": {"checking": 1.0, "puck_handling": -0.5},
	"block": {"defense": 1.0, "shooting": -0.3}, "streaky": {}, "challenge": {"reflexes": -0.4, "positioning": 0.4}, "smother": {"rebounds": 0.5}, "play_puck": {},
}
## What a style of play is called, and what it means in a sentence.
const STYLES := {
	"Sniper": "Gets his goals with his shot.", "Playmaker": "Sets up his teammates.", "Power forward": "Scores by going through people to the net.",
	"Net-front scorer": "Makes his living in front of the goalie.", "Two-way forward": "As useful without the puck as with it.",
	"Speedster": "Beats defenders with his legs and hands.", "Grinder": "Wears opponents down on the forecheck.", "Enforcer": "Looks after his teammates.",
	"All-round forward": "Does a bit of everything.",
	"Offensive defenseman": "A fourth attacker who runs the power play.", "Point shooter": "Lets it go from the blue line.", "Stay-at-home defenseman": "Defends first, blocks shots and keeps it simple.",
	"Bruiser": "Makes opponents pay for coming near the net.", "Two-way defenseman": "Can be used at both ends.",
	"Butterfly goalie": "Stays deep and takes away the bottom of the net.", "Challenging goalie": "Comes out to meet the shooter.",
	"Puck-moving goalie": "A third defenseman with the puck.", "Athletic goalie": "Relies on his reflexes.", "Positional goalie": "Makes it look easy by already being there.",
	"Hybrid goalie": "Mixes styles to suit the shot.",
}


## The tendencies a player of this position has, in order.
static func keys_for(position: String) -> Array[String]:
	var group := position if position in ["D", "G"] else "F"
	var keys: Array[String] = []
	for key: String in ALL:
		if group in ALL[key]["for"]:
			keys.append(key)
	return keys


## How far each rating stands out from what is usual for a player like him, given his other ratings.
static func stand_out(player: Player) -> Dictionary:
	var usual: Dictionary = USUAL[player.group()]
	var found := {}
	var middle := 0.0
	for key: String in usual:
		found[key] = player.rating(key) - float(usual[key])
		middle += found[key] / usual.size()
	for key: String in found:
		found[key] -= middle
	return found


## Where his ratings would put a tendency on average, from 0 to 100.
static func expected(player: Player, key: String, odds: Dictionary) -> float:
	var known := stand_out(player)
	var value := float(odds["average"])
	for skill: String in FROM_RATINGS[key]:
		value += float(FROM_RATINGS[key][skill]) * known[skill] * float(odds["from_ratings"])
	return clampf(value, 3.0, 97.0)


## For screens: one entry per tendency, { key, title, value, low, high, word, text }. `word` is how he is
## described and `text` what that means. Both are in the middle for a value near 50.
static func list(player: Player) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for key in keys_for(player.position):
		var about: Dictionary = ALL[key]
		var value := int(player.tendencies[key])
		var word := "Balanced"
		if value >= 60:
			word = about["high"]
		elif value <= 40:
			word = about["low"]
		var text := "Between \"%s\" and \"%s\"." % [str(about["low"]).to_lower(), str(about["high"]).to_lower()]
		if word != "Balanced":
			text = about["high_text"] if value >= 60 else about["low_text"]
		entries.append({"key": key, "title": about["title"], "value": value, "low": about["low"], "high": about["high"], "word": word, "text": text})
	return entries


## His style of play in a word or two, such as "Sniper", from his tendencies and what he is best at.
static func style(player: Player) -> String:
	var best := ""
	var most := 0.0
	var scores := _style_scores(player)
	for name: String in scores:
		if best == "" or scores[name] > most:
			best = name
			most = scores[name]
	return best


static func style_text(player: Player) -> String:
	return STYLES[style(player)]


static func _style_scores(player: Player) -> Dictionary:
	var out := stand_out(player)
	var lean := func(key: String) -> float: return player.tendency(key)
	if player.is_goalie():
		return {
			"Hybrid goalie": 0.45, "Butterfly goalie": -lean.call("challenge") * 1.3, "Challenging goalie": lean.call("challenge") * 1.3,
			"Puck-moving goalie": lean.call("play_puck") * 1.1, "Athletic goalie": out["reflexes"] / 11.0, "Positional goalie": out["positioning"] / 11.0,
		}
	if player.position == "D":
		return {
			"Two-way defenseman": 0.5,
			"Offensive defenseman": lean.call("join") + lean.call("risk") * 0.4 + (out["passing"] + out["puck_handling"]) / 40.0,
			"Point shooter": lean.call("shoot") * 0.8 + lean.call("power") * 0.6 + out["shooting"] / 24.0,
			"Stay-at-home defenseman": -lean.call("join") * 0.9 + lean.call("block") * 0.5 - lean.call("risk") * 0.3 + out["defense"] / 28.0,
			"Bruiser": lean.call("physical") + maxf(lean.call("fight"), 0.0) * 0.5 + out["checking"] / 28.0,
		}
	return {
		"All-round forward": 0.52,
		"Sniper": lean.call("shoot") * 1.1 - maxf(lean.call("net"), 0.0) * 0.4 + out["shooting"] / 24.0,
		"Playmaker": -lean.call("shoot") * 1.1 + out["passing"] / 24.0,
		"Power forward": lean.call("net") * 0.7 + lean.call("physical") * 0.7 + (out["shooting"] + out["checking"]) / 45.0,
		"Net-front scorer": lean.call("net") * 1.3 - maxf(lean.call("physical"), 0.0) * 0.4,
		"Two-way forward": out["defense"] / 16.0 + lean.call("block") * 0.5 + lean.call("discipline") * 0.2,
		"Speedster": out["skating"] / 18.0 + out["puck_handling"] / 40.0 + lean.call("risk") * 0.5,
		"Grinder": lean.call("forecheck") * 0.8 + lean.call("physical") * 0.6 + out["checking"] / 40.0 - out["shooting"] / 40.0,
		"Enforcer": 0.45 + lean.call("fight") + lean.call("physical") * 0.4 if lean.call("fight") > 0.15 else 0.0,
	}


## A year older. Legs go, and with experience players take fewer risks, hit less, stay out of the box and find other ways to
## help. Each also changes a little on his own, and drifts towards what he is good at now.
static func grow_older(player: Player, league_seed: int, year: int, odds: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from("%d/%d/%d/%s" % [league_seed, year, player.id, player.full_name()])
	var years := player.age - (Development.GOALIE_EXTRA_YEARS if player.is_goalie() else 0)
	var veteran := clampf((years - 28) / 4.0, 0.0, 1.0)
	for key in keys_for(player.position):
		var value := float(player.tendencies[key])
		value += (expected(player, key, odds[key]) - value) * 0.06 + rng.randfn(0.0, 2.5)
		value += float({"risk": -1.6, "join": -1.6, "physical": -1.2, "fight": -1.6, "forecheck": -1.4, "discipline": 1.4, "block": 1.6, "shoot": -0.8, "net": 0.8, "streaky": -0.8}.get(key, 0.0)) * veteran
		player.tendencies[key] = clampi(roundi(value), 0, 100)
