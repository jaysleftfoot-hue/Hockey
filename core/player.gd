class_name Player
extends RefCounted
## One hockey player: identity, ratings (1-99), contract and season stats.

const POSITIONS: Array[String] = ["C", "LW", "RW", "D", "G"]
const SKATER_RATINGS: Array[String] = [
	"skating", "shooting", "passing", "puck_handling", "checking", "defense", "faceoffs",
]
const GOALIE_RATINGS: Array[String] = ["reflexes", "positioning", "rebounds"]

## How much each rating counts towards a player's overall, by position.
const OVERALL_WEIGHTS := {
	"C": {"skating": 2, "shooting": 2, "passing": 3, "puck_handling": 2, "checking": 1, "defense": 1, "faceoffs": 2},
	"LW": {"skating": 2, "shooting": 3, "passing": 2, "puck_handling": 2, "checking": 1, "defense": 1},
	"RW": {"skating": 2, "shooting": 3, "passing": 2, "puck_handling": 2, "checking": 1, "defense": 1},
	"D": {"skating": 2, "shooting": 1, "passing": 2, "puck_handling": 1, "checking": 2, "defense": 4},
	"G": {"reflexes": 5, "positioning": 5, "rebounds": 2},
}

## How far his form has to be from normal to be worth a mention. True for about one player in six.
const HOT := 3.0

## The share of players who are "L", see `shoots`. Overall about 62% of skaters shoot left.
const LEFT_SHARE := {"C": 0.7, "LW": 0.8, "RW": 0.35, "D": 0.62, "G": 0.1}

var id := 0
var first_name := ""
var last_name := ""
var age := 18
var position := "C"
var number := 0
## "L" or "R": the side of the body he holds the stick on, so an "R" skater shoots right.
## For goalies it is the hand that holds the stick. The glove is on the other hand, so the usual
## goalie, who "catches left", is "R" here. Screens and roster files show catches(), as listings do.
var shoots := "L"
## What he looks like and wears in the 3D match. See PlayerRandomizer.LOOKS and GEAR.
var looks := {}
var gear := {}
## How he likes to play, from 0 to 100 each. See Tendencies.
var tendencies := {}
## What he sees and decides, from 20 to 99 each. Not part of the overall. See Sense.
var sense := {}
## How hot (above 0) or cold he is, in points added to his ratings. It fades by itself over a few games.
var form := 0.0
## For a goalie: how many of his team's games he has started without a night off.
var starts_in_row := 0
## 0 means not decided yet, here and for the contract. PlayerGenerator.complete() fills them in.
var potential := 0
var salary := 0
var contract_years := 0
## Change these with set_rating(), so that overall() notices.
var ratings := {}
## Season totals: gp, g, a, s, toi (seconds); goalies also use sv, ga and w.
var stats := {}
## The same totals for this year's playoffs.
var playoff_stats := {}
## One entry per finished season: { year, team, age, overall, stats, playoffs }
var career: Array[Dictionary] = []
## Where he was drafted: { year, round, number, team }. Empty for players who never were.
var drafted := {}
## A new deal that starts when this contract ends: { salary, years }. Usually empty.
var extension := {}
var injury := ""
var injury_days := 0
## How far off the scouts are about his potential, and how unsure they say they are.
var scout_error := 0
var scout_range := 0
## The points the user's scouts have spent on him, and "gem" or "bust" if that is what they found. See Scouting.
var scouted := 0
var verdict := ""
## Free agents lower their price the longer they wait: 1.0 is the full price.
var price_factor := 1.0
## The season he last signed as a free agent. He can't be traded until the next one.
var signed_year := 0
## How much his overall changed at the last training camp.
var change := 0
## The code of the country he is from, see world/countries.json, and the town he grew up in.
var nationality := ""
var hometown := ""
## This season's totals outside the main league, and one short row per earlier season there. See World.
var club_stats := {}
var path: Array = []

var _overall := -1


func full_name() -> String:
	return first_name + " " + last_name


func is_goalie() -> bool:
	return position == "G"


func rating(key: String) -> float:
	return float(ratings.get(key, 50))


func set_rating(key: String, value: int) -> void:
	ratings[key] = value
	_overall = -1


func overall() -> int:
	if _overall >= 0:
		return _overall
	var total := 0.0
	var weight_sum := 0.0
	var weights: Dictionary = OVERALL_WEIGHTS[position]
	for key: String in weights:
		total += rating(key) * float(weights[key])
		weight_sum += float(weights[key])
	_overall = roundi(total / weight_sum)
	return _overall


## How far a tendency is from the middle, from -1 to 1. 0 for one that his position does not have.
func tendency(key: String) -> float:
	return (float(tendencies.get(key, 50)) - 50.0) / 50.0


## His style of play, such as "Sniper".
func style() -> String:
	return Tendencies.style(self)


## "Hot", "Cold" or "" for the usual.
func form_text() -> String:
	if absf(form) < HOT:
		return ""
	return "Hot" if form > 0.0 else "Cold"


## "F", "D" or "G"
func group() -> String:
	return position if position in ["D", "G"] else "F"


## The hand a goalie wears his glove on.
func catches() -> String:
	return "L" if shoots == "R" else "R"


## What listings show: the shot of a skater, the glove hand of a goalie.
func hand() -> String:
	return catches() if is_goalie() else shoots


## Turns a chance roll from 0 to 1 into a hand that is usual for the position.
static func usual_hand(for_position: String, roll: float) -> String:
	return "L" if roll < float(LEFT_SHARE[for_position]) else "R"


func is_healthy() -> bool:
	return injury_days <= 0


## What everybody believes. Other teams decide based on this.
func scouted_potential() -> int:
	return clampi(potential + scout_error, overall(), 99)


## What the user's own scouts believe, for everything the user sees.
func seen_potential() -> int:
	return clampi(roundi(potential + Scouting.own_error(self)), overall(), 99) if scouted > 0 else scouted_potential()


func potential_text() -> String:
	var guess := seen_potential()
	var unsure := roundi(scout_range * (1.0 - 0.85 * Scouting.share(self)))
	if unsure <= 0:
		return str(guess)
	return "%d-%d" % [maxi(guess - unsure, overall()), mini(guess + unsure, 99)]


func attack() -> float:
	return (rating("shooting") + rating("passing") + rating("puck_handling") + rating("skating")) / 4.0


func defend() -> float:
	return (rating("defense") * 2.0 + rating("checking") + rating("skating")) / 4.0


func stat(key: String) -> int:
	return int(stats.get(key, 0))


func points() -> int:
	return stat("g") + stat("a")


static func save_percentage(totals: Dictionary) -> float:
	var faced := float(totals.get("sv", 0)) + float(totals.get("ga", 0))
	return float(totals.get("sv", 0)) / faced if faced > 0.0 else 0.0


func add_stats(line: Dictionary, playoffs := false) -> void:
	add_totals(playoff_stats if playoffs else stats, line)


static func add_totals(totals: Dictionary, line: Dictionary) -> void:
	for key: String in line:
		totals[key] = float(totals.get(key, 0)) + float(line[key])


## Regular season totals over his whole career, including this season.
func career_totals() -> Dictionary:
	var totals := stats.duplicate()
	for season in career:
		add_totals(totals, season["stats"])
	return totals


func to_dict() -> Dictionary:
	return {
		"id": id, "first_name": first_name, "last_name": last_name, "age": age,
		"position": position, "number": number, "shoots": shoots,
		"looks": looks.duplicate(), "gear": gear.duplicate(), "tendencies": tendencies.duplicate(), "sense": sense.duplicate(), "form": form, "starts_in_row": starts_in_row, "potential": potential,
		"salary": salary, "contract_years": contract_years,
		"ratings": ratings.duplicate(), "stats": stats.duplicate(), "playoff_stats": playoff_stats.duplicate(),
		"career": career.duplicate(true), "drafted": drafted, "extension": extension,
		"injury": injury, "injury_days": injury_days, "scout_error": scout_error, "scout_range": scout_range, "scouted": scouted, "verdict": verdict,
		"price_factor": price_factor, "signed_year": signed_year, "change": change,
		"nationality": nationality, "hometown": hometown, "club_stats": club_stats.duplicate(), "path": path.duplicate(),
	}


## `odds` are for whatever the data leaves out, see PlayerRandomizer.
static func from_dict(data: Dictionary, odds := PlayerRandomizer.usual()) -> Player:
	var player := Player.new()
	player.id = int(data.get("id", 0))
	player.first_name = str(data.get("first_name", ""))
	player.last_name = str(data.get("last_name", ""))
	player.age = int(data.get("age", 25))
	player.position = str(data.get("position", "C"))
	player.number = int(data.get("number", 0))
	player.shoots = str(data.get("shoots", ""))
	# Older data has no hand, looks, gear, tendencies or sense. This gives the same player the same ones every time.
	var key := "%s/%s/%d" % [player.full_name(), player.position, player.id]
	if not player.shoots in ["L", "R"]:
		player.shoots = usual_hand(player.position, (key.md5_text().left(6).hex_to_int() % 1000) / 1000.0)
	player.potential = int(data.get("potential", 0))
	player.salary = int(data.get("salary", 0))
	player.contract_years = int(data.get("contract_years", 0))
	player.ratings = (data.get("ratings", {}) as Dictionary).duplicate()
	for section in PlayerRandomizer.SECTIONS:
		PlayerRandomizer.section_of(player, section).merge(PlayerRandomizer.clean(section, player.position, data.get(section)))
	PlayerRandomizer.fill(player, key, odds)
	player.form = float(data.get("form", 0.0))
	player.starts_in_row = int(data.get("starts_in_row", 0))
	player.stats = (data.get("stats", {}) as Dictionary).duplicate()
	player.playoff_stats = (data.get("playoff_stats", {}) as Dictionary).duplicate()
	player.career.assign(data.get("career", []))
	player.drafted = data.get("drafted", {})
	player.extension = data.get("extension", {})
	player.injury = str(data.get("injury", ""))
	player.injury_days = int(data.get("injury_days", 0))
	player.scout_error = int(data.get("scout_error", 0))
	player.scout_range = int(data.get("scout_range", 0))
	player.scouted = int(data.get("scouted", 0))
	player.verdict = str(data.get("verdict", ""))
	player.price_factor = float(data.get("price_factor", 1.0))
	player.signed_year = int(data.get("signed_year", 0))
	player.change = int(data.get("change", 0))
	player.nationality = str(data.get("nationality", ""))
	player.hometown = str(data.get("hometown", ""))
	player.club_stats = (data.get("club_stats", {}) as Dictionary).duplicate()
	player.path = data.get("path", [])
	return player
