class_name PlayerGenerator
extends RefCounted
## Creates fictional players from a league's names.json.

const PROSPECT_AGE := 18
## The ways in which players differ from each other at the same overall, in points: shot or pass, attack or defense, speed or strength.
const PULLS: Array[Dictionary] = [
	{"shooting": 7.0, "passing": -7.0},
	{"puck_handling": 6.0, "shooting": 2.5, "passing": 2.5, "defense": -7.0, "checking": -3.0},
	{"skating": 5.5, "checking": -6.5},
]
const GOALIE_PULLS: Array[Dictionary] = [{"reflexes": 5.5, "positioning": -5.5}, {"rebounds": 7.0, "reflexes": -1.5, "positioning": -1.5}]

var _rng: RandomNumberGenerator
var _odds: Dictionary
## Seeds what sets the next player apart, without using any of the league's own luck.
var _key := ""
## Where the next players are from, or "" to leave it to chance. See People.
var country := ""
var _people: People


## `odds` say what the players look like, wear and do. See PlayerRandomizer.
func _init(names: Dictionary, rng: RandomNumberGenerator, odds := PlayerRandomizer.usual()) -> void:
	_rng = rng
	_odds = odds
	_people = People.of(names)


## depth is the player's place on the depth chart: 0 is the best at the position.
func create(position: String, depth: int) -> Player:
	var player := _new_player(position)
	player.age = clampi(roundi(_rng.randfn(26.5, 4.5)), 18, 40)
	var drop := 2.5 if position == "D" else 5.0
	_roll_ratings(player, 82.0 - depth * drop + _rng.randfn(0.0, 4.0))
	complete(player)
	return player


## An 18-year-old for the draft. He starts well below his potential, and the scouts are not sure of it.
func create_prospect(league: League, position: String, potential: float) -> Player:
	var player := _new_player(position)
	player.id = league.new_player_id()
	player.age = PROSPECT_AGE
	_roll_ratings(player, 50.0)
	player.potential = roundi(potential)
	Scouting.doubt(player, float(league.talent[player.group()]), _rng)
	_shift_ratings(player, Scouting.seeming(player, potential) - _rng.randf_range(18.0, 33.0))
	player.potential = clampi(roundi(potential), player.overall(), 99)
	complete(player)
	return player


## Someone from a lower league who can fill in at the minimum salary.
func create_replacement(league: League, position: String) -> Player:
	var player := _new_player(position)
	player.id = league.new_player_id()
	player.age = _rng.randi_range(23, 29)
	_roll_ratings(player, 50.0)
	_shift_ratings(player, float(league.market[player.group()]) - _rng.randf_range(1.0, 5.0))
	player.potential = player.overall()
	complete(player)
	player.salary = int(league.rules["minimum_salary"])
	player.contract_years = 1
	return player


## Fills in anything a custom player left out: missing ratings, potential, number and contract length.
## Looks, gear and tendencies are filled in too. Salaries are set later, when the whole league is known.
func complete(player: Player) -> void:
	for key in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
		if not player.ratings.has(key):
			player.set_rating(key, 60)
	var overall := player.overall()
	if player.potential <= 0:
		var growth := maxf(27.0 - player.age, 0.0) * _rng.randf_range(0.3, 2.2)
		player.potential = clampi(roundi(overall + growth), overall, 99)
	player.potential = maxi(player.potential, overall)
	if player.contract_years <= 0:
		player.contract_years = _rng.randi_range(1, clampi(38 - player.age, 1, 6))
	if player.number <= 0:
		player.number = _rng.randi_range(30, 39) if player.is_goalie() else _rng.randi_range(2, 98)
	if player.nationality == "" or player.hometown == "":
		_people.guess(player)
	PlayerRandomizer.fill(player, _key, _odds)


func _new_player(position: String) -> Player:
	_key = str(_rng.state)
	var player := Player.new()
	_people.place(player, _key, country)
	var names := _people.names_for(player)
	player.first_name = str(names[0][_rng.randi() % names[0].size()])
	player.last_name = str(names[1][_rng.randi() % names[1].size()])
	player.position = position
	player.shoots = Player.usual_hand(position, _rng.randf())
	return player


func _roll_ratings(player: Player, base: float) -> void:
	for key in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
		var value := base + _rng.randfn(0.0, 5.0)
		if player.position == "D":
			value += {"defense": 5.0, "checking": 4.0, "shooting": -8.0, "puck_handling": -5.0, "faceoffs": -40.0}.get(key, 0.0)
		elif player.position != "G":
			value += {"defense": -5.0, "checking": -4.0}.get(key, 0.0)
			if key == "faceoffs" and player.position != "C":
				value -= 25.0
		player.set_rating(key, clampi(roundi(value), 20, 99))
	_specialise(player)


## Makes him better at some things and worse at others without changing his overall, so that two players who are
## just as good are not good at the same things.
func _specialise(player: Player) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PlayerRandomizer.seed_from(_key + "/ratings")
	var amount := float(_odds["ratings"]["specialists"])
	var overall := player.overall()
	for pull: Dictionary in GOALIE_PULLS if player.is_goalie() else PULLS:
		var way := rng.randfn(0.0, amount)
		for key: String in pull:
			player.set_rating(key, clampi(roundi(player.rating(key) + way * float(pull[key])), 20, 99))
	# Ratings that hit the limits take a few tries to make up for.
	for attempt in 6:
		if player.overall() == overall:
			break
		_shift_ratings(player, overall)


func _shift_ratings(player: Player, overall: float) -> void:
	var change := roundi(overall - player.overall())
	for key: String in player.ratings:
		player.set_rating(key, clampi(int(player.ratings[key]) + change, 20, 99))
