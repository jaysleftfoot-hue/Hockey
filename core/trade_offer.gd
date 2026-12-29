class_name TradeOffer
extends RefCounted
## A proposed trade between two teams. Assets are Players and DraftPicks.

## teams[0] gives assets[0] to teams[1], and the other way round.
var teams: Array[Team] = []
var assets: Array[Array] = [[], []]


func _init(first: Team, second: Team) -> void:
	teams = [first, second]


func side_of(team: Team) -> int:
	return teams.find(team)


func is_empty() -> bool:
	return assets[0].is_empty() and assets[1].is_empty()


func players(side: int) -> Array[Player]:
	var found: Array[Player] = []
	for asset: Variant in assets[side]:
		if asset is Player:
			found.append(asset)
	return found


func picks(side: int) -> Array[DraftPick]:
	var found: Array[DraftPick] = []
	for asset: Variant in assets[side]:
		if asset is DraftPick:
			found.append(asset)
	return found


## What one side gives, in words.
func list_text(side: int) -> String:
	var parts: Array[String] = []
	for player in players(side):
		parts.append("%s %s" % [player.position, player.full_name()])
	for pick in picks(side):
		parts.append("a %d round %d pick" % [pick.year, pick.draft_round])
	return "nothing" if parts.is_empty() else ", ".join(parts)


func to_dict() -> Dictionary:
	var data := {"teams": [teams[0].id, teams[1].id], "players": [[], []], "picks": [[], []]}
	for side in 2:
		for player in players(side):
			data["players"][side].append(player.id)
		for pick in picks(side):
			data["picks"][side].append(pick.to_dict())
	return data


static func from_dict(data: Dictionary, league: League) -> TradeOffer:
	var offer := TradeOffer.new(league.team_by_id(str(data["teams"][0])), league.team_by_id(str(data["teams"][1])))
	for side in 2:
		for id: Variant in data["players"][side]:
			offer.assets[side].append(league.player_by_id(int(id)))
		for entry: Dictionary in data["picks"][side]:
			for pick in league.picks:
				if pick.year == int(entry["year"]) and pick.draft_round == int(entry["round"]) and pick.original.id == str(entry["original"]):
					offer.assets[side].append(pick)
	return offer
