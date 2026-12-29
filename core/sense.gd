class_name Sense
extends RefCounted
## Hockey sense: what a player sees and decides, whatever his legs and hands can do. Each part is a number from 20 to 99 like
## the ratings, with 70 for the usual regular. HockeySense says what they do in a game, and ReadingPlay how they show on the ice.
##
## They are not part of the overall, so a clever player is worth a little more than he looks. The line to the ratings:
## "defense" is how well a skater checks the man in front of him, and "support" where he is before there is a man to check.
## A goalie's "positioning" is his angle on a shooter he can see, and his sense is about being set in time and choosing well.

## Every part: what it is called, who has it ("skater" or "goalie"), and what it means at both ends.
const ALL := {
	"anticipation": {"title": "Anticipation", "for": "skater", "about": "Knowing where the puck will be.",
		"high_text": "Gets to loose pucks early and steps into passes. Now and then he guesses wrong, and leaves a gap behind him.",
		"low_text": "Follows the puck instead of reading it, so he is late to loose ones."},
	"support": {"title": "Support", "for": "skater", "about": "Where he goes without the puck.",
		"high_text": "Finds open ice, gives his teammates a pass and keeps a good gap. He stays behind the play, so his team gets fewer rushes.",
		"low_text": "Drifts: he is hard to find with a pass and leaves room in his own end."},
	"decisions": {"title": "Decisions", "for": "skater", "about": "Choosing the right play.",
		"high_text": "Waits for the better shot, so he takes a few less. Fewer giveaways, icings, offsides and careless penalties.",
		"low_text": "Forces plays: bad shots, giveaways, icings, offsides and needless penalties."},
	"composure": {"title": "Composure", "for": "skater", "about": "The same player when it matters.",
		"high_text": "Plays his own game late in close games and in overtime. The rest of the night it makes no difference.",
		"low_text": "Hurries when a close game gets late."},
	"reads": {"title": "Reads", "for": "goalie", "about": "Being set and square before the shot.",
		"high_text": "Sees passes and shots through traffic early. It doesn't help on rebounds, when there is no time to read anything.",
		"low_text": "Follows the puck late, so passes across and shots through traffic catch him moving."},
	"posts": {"title": "Post play", "for": "goalie", "about": "Closing the short side.",
		"high_text": "Seals the post when the puck is behind the net or at a sharp angle, and leaves it in time.",
		"low_text": "Leaves a gap at the post, or hugs it when he should be out facing the shooter."},
	"judgment": {"title": "Decisions", "for": "goalie", "about": "When to come out, cover up or play the puck.",
		"high_text": "Covers the dangerous ones and picks his moments. Fewer second chances, but more faceoffs beside him.",
		"low_text": "Comes out at the wrong time and leaves pucks lying in front."},
	"nerve": {"title": "Composure", "for": "goalie", "about": "The next shot after a goal.",
		"high_text": "Shakes off a goal, and is at his best late in close games. The rest of the night it makes no difference.",
		"low_text": "One goal often brings another."},
}
const LOWEST := 20
const HIGHEST := 99
## The usual value for someone who plays regularly, which has no effect at all.
const USUAL := 70.0
## How much of what sets a player apart is the same in all four parts. The rest is different in each.
const SHARED := 0.6
## What years of hockey add, by age. Goalies are three years behind. It fades long after the legs have.
const EXPERIENCE := {18: -8.0, 20: -6.0, 22: -3.5, 24: -1.5, 26: 0.0, 28: 1.5, 30: 2.8, 33: 4.0, 38: 4.0, 43: 2.0}
## Composure takes more years than the rest, and reading the play fewer.
const YEARS_MATTER := {"composure": 1.3, "nerve": 1.3, "anticipation": 0.8}
## Points for each point a rating stands out from the player's others. Only ratings that come from the same habits are here:
## fast skaters and good hands say nothing about sense.
const FROM_RATINGS := {
	"support": {"defense": 0.22}, "decisions": {"passing": 0.22}, "anticipation": {"defense": 0.12}, "composure": {},
	"reads": {"positioning": 0.15}, "posts": {"positioning": 0.15}, "judgment": {"rebounds": 0.15}, "nerve": {},
}
## Points for a tendency at 100 instead of 50.
const FROM_STYLE := {
	"decisions": {"risk": -4.0, "discipline": 3.0}, "support": {"forecheck": -2.0, "join": -2.0, "block": 2.0}, "composure": {"streaky": -3.0, "fight": -2.0},
	"judgment": {"play_puck": 2.0}, "nerve": {"streaky": -4.0},
}
## Words for a value, from this number up.
const WORDS := {84: "Exceptional", 77: "Very good", 72: "Good", 66: "Average", 58: "Below average", 0: "Poor"}
## How many points of overall ten points of sense are worth to computer teams. That is less than they are worth on the ice
## (see tests/sense_tests.gd), so there is something for a GM to find.
const WORTH := 0.5
const MOST_WORTH := 1.5


## The parts that players of this position have, in order.
static func keys_for(position: String) -> Array[String]:
	var who := "goalie" if position == "G" else "skater"
	var keys: Array[String] = []
	for key: String in ALL:
		if ALL[key]["for"] == who:
			keys.append(key)
	return keys


## How far one part is from the usual, where 1 is twenty points better.
static func edge(player: Player, key: String) -> float:
	return clampf((float(player.sense.get(key, USUAL)) - USUAL) / 20.0, -1.5, 1.5)


## All of it as one number.
static func total(player: Player) -> int:
	var sum := 0.0
	var keys := keys_for(player.position)
	for key in keys:
		sum += float(player.sense.get(key, USUAL))
	return roundi(sum / keys.size())


static func word(value: int) -> String:
	for from: int in WORDS:
		if value >= from:
			return WORDS[from]
	return ""


## For screens: { key, title, value, word, about, text } for each part. `text` is what the value means for this player.
static func list(player: Player) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for key in keys_for(player.position):
		var about: Dictionary = ALL[key]
		var value := int(player.sense[key])
		var text := "What you expect from a regular."
		if value >= 72:
			text = about["high_text"]
		elif value < 66:
			text = about["low_text"]
		entries.append({"key": key, "title": about["title"], "value": value, "word": word(value), "about": about["about"], "text": text})
	return entries


# --- Making it up and growing older ---

static func experience(player: Player, key: String) -> float:
	var years := float(player.age - (Development.GOALIE_EXTRA_YEARS if player.is_goalie() else 0))
	var before := 18
	for age: int in EXPERIENCE:
		if years <= age:
			var share := clampf(inverse_lerp(before, age, years), 0.0, 1.0) if age > before else 1.0
			return lerpf(EXPERIENCE[before], EXPERIENCE[age], share) * float(YEARS_MATTER.get(key, 1.0))
		before = age
	return float(EXPERIENCE[before]) * float(YEARS_MATTER.get(key, 1.0))


## The usual value for someone of his age, with his ratings and style.
static func expected(player: Player, key: String, odds: Dictionary) -> float:
	var known := Tendencies.stand_out(player)
	var value := float(odds["average"]) + experience(player, key)
	for skill: String in FROM_RATINGS[key]:
		value += float(FROM_RATINGS[key][skill]) * float(known[skill]) * float(odds["from_ratings"])
	var habits: Dictionary = FROM_STYLE.get(key, {})
	for habit: String in habits:
		value += float(habits[habit]) * player.tendency(habit) * float(odds["from_ratings"])
	return value


## Makes up the sense of one player. `odds` is "sense" in players.json.
static func make(player: Player, rng: RandomNumberGenerator, odds: Dictionary) -> Dictionary:
	var made := {}
	var clever := rng.randfn(0.0, sqrt(SHARED))
	for key in keys_for(player.position):
		var one: Dictionary = odds[key]
		var luck := clever + rng.randfn(0.0, sqrt(1.0 - SHARED))
		made[key] = _limited(expected(player, key, one) + luck * float(one["spread"]))
	return made


## A year older: experience adds up, faster for those who play. `played` is the share of the season's games he was in.
static func grow_older(player: Player, league_seed: int, year: int, odds: Dictionary, played := 0.5) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from("sense/%d/%d/%d/%s" % [league_seed, year, player.id, player.full_name()])
	player.age -= 1
	var before := {}
	for key in keys_for(player.position):
		before[key] = experience(player, key)
	player.age += 1
	for key: String in before:
		var gain := experience(player, key) - float(before[key])
		if gain > 0.0:
			gain *= 0.6 + 0.8 * clampf(played, 0.0, 1.0)
		var value := float(player.sense[key])
		value += gain + (expected(player, key, odds[key]) - value) * 0.03 + rng.randfn(0.0, 1.4)
		player.sense[key] = _limited(value)


static func _limited(value: float) -> int:
	return clampi(roundi(value), LOWEST, HIGHEST)


# --- What it is worth ---

## What computer teams add to his overall for it when they trade, sign, draft and pick lines, in points.
static func worth(player: Player) -> float:
	if player.sense.is_empty():
		return 0.0
	return clampf((total(player) - USUAL - experience(player, "support")) / 10.0 * WORTH, -MOST_WORTH, MOST_WORTH)
