class_name Coach
extends RefCounted
## The head coach of a team. He makes a small difference every night, picks the tactics the GM leaves to him,
## and decides how much young players learn. Good teams usually have good coaches, but not always.
## A team can bring its own in league.json: "coach": { "name": "Dale Moreau", "age": 54, "tactics": 80, "teaching": 71, "motivation": 77 }.
## Only the name is needed.

const SKILLS: Array[String] = ["tactics", "teaching", "motivation"]
## What to expect at each level, and how far a coach can be from it.
const USUAL := {"contender": 81.0, "middle": 75.0, "needs_help": 71.0, "dumpster_fire": 66.0}
const AVERAGE := 74.0
const SPREAD := 6.5
const SKILL_SPREAD := 6.0
const LIMITS := [40, 99]
const RETIRES_AT := 66
## Rating points every player gains in a game for each point of motivation above the average.
const LIFT := 0.014
## How much more young players learn for each point of teaching above the average.
const LEARNING := 0.01

const PRAISE := {"tactics": "a sharp tactician", "teaching": "great with young players", "motivation": "gets the most out of his players"}

var name := ""
var age := 0
var tactics := 0
var teaching := 0
var motivation := 0


func overall() -> int:
	return roundi((tactics + teaching + motivation) / 3.0)


## Such as "Dale Moreau, 78, a sharp tactician".
func about() -> String:
	var best := SKILLS[0]
	for skill in SKILLS:
		if get(skill) > get(best):
			best = skill
	return "%s, %d, %s" % [name, overall(), PRAISE[best]]


func lift() -> float:
	return (motivation - AVERAGE) * LIFT


func learning() -> float:
	return clampf(1.0 + (teaching - AVERAGE) * LEARNING, 0.7, 1.25)


## How much he follows his own taste instead of what suits his players, 1 being the usual.
func stubbornness() -> float:
	return clampf(1.0 - (tactics - AVERAGE) * 0.025, 0.4, 1.7)


## What is wrong with a team's coach in league.json, or "".
static func problem(entry: Dictionary) -> String:
	if entry.get("coach") == null:
		return ""
	if not entry["coach"] is Dictionary or str((entry["coach"] as Dictionary).get("name", "")).is_empty():
		return "Team %s: \"coach\" needs a \"name\"." % entry["id"]
	for skill in SKILLS + ["age"]:
		var wrong := LeagueLoader.number_problem(entry["coach"], skill, LIMITS if skill != "age" else [25, 90])
		if wrong != "":
			return "Team %s, coach: %s" % [entry["id"], wrong]
	return ""


## Gives every team without a coach one, and fills in what is missing about the others.
static func fill(league: League) -> void:
	var is_ranked := league.teams.any(func(team: Team) -> bool: return team.rank > 0)
	for team in league.teams:
		var expected := AVERAGE
		if team.level != "":
			expected = USUAL[team.level]
		elif is_ranked:
			expected = lerpf(USUAL["contender"], USUAL["dumpster_fire"], float(team.rank) / maxi(league.teams.size() - 1, 1))
		_complete(league, team, expected)


## Everyone gets a year older. The oldest stop, and a new man can be better or worse.
static func new_year(league: League) -> void:
	for team in league.teams:
		if team.coach == null:
			continue
		team.coach.age += 1
		var rng := _luck(league, team)
		if team.coach.age >= RETIRES_AT and rng.randf() < 0.2 + (team.coach.age - RETIRES_AT) * 0.1:
			var old := team.coach.name
			team.coach = null
			_complete(league, team, AVERAGE)
			league.add_news("%s (%s) retired as head coach. %s takes over." % [old, team.name, team.coach.name], [team])


static func _complete(league: League, team: Team, expected: float) -> void:
	var rng := _luck(league, team)
	var level := expected + rng.randfn(0.0, SPREAD)
	if team.coach == null:
		team.coach = Coach.new()
	var coach := team.coach
	if coach.name == "":
		var first: Array = league.names["first"]
		var last: Array = league.names["last"]
		coach.name = "%s %s" % [first[rng.randi() % first.size()], last[rng.randi() % last.size()]]
	if coach.age <= 0:
		coach.age = rng.randi_range(41, 63)
	for skill in SKILLS:
		var value := clampi(roundi(level + rng.randfn(0.0, SKILL_SPREAD)), LIMITS[0], LIMITS[1])
		if int(coach.get(skill)) <= 0:
			coach.set(skill, value)


## His own luck, so that coaches change nothing about which players a league gets.
static func _luck(league: League, team: Team) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("coach %d %d %s" % [league.rng.seed, league.year, team.id])
	return rng


func to_dict() -> Dictionary:
	return {"name": name, "age": age, "tactics": tactics, "teaching": teaching, "motivation": motivation}


static func from_dict(data: Variant) -> Coach:
	if not data is Dictionary:
		return null
	var coach := Coach.new()
	coach.name = str(data.get("name", ""))
	coach.age = int(data.get("age", 0))
	for skill in SKILLS:
		coach.set(skill, int(data.get(skill, 0)))
	return coach