class_name DraftPick
extends RefCounted
## The right to choose a player in one round of one year's draft. Can be traded.

var year := 0
var draft_round := 1
## The team whose finish decides how early the pick is.
var original: Team
var owner: Team
## Place in the whole draft, once the order is known. 0 before that.
var number := 0


func _init(p_year: int, p_round: int, team: Team) -> void:
	year = p_year
	draft_round = p_round
	original = team
	owner = team


func text() -> String:
	var from := "" if original == owner else " (from %s)" % original.id
	var place := ", pick %d" % number if number > 0 else ""
	return "%d round %d%s%s" % [year, draft_round, place, from]


func to_dict() -> Dictionary:
	return {"year": year, "round": draft_round, "original": original.id, "owner": owner.id, "number": number}


static func from_dict(data: Dictionary, league: League) -> DraftPick:
	var pick := DraftPick.new(int(data["year"]), int(data["round"]), league.team_by_id(str(data["original"])))
	pick.owner = league.team_by_id(str(data["owner"]))
	pick.number = int(data["number"])
	return pick
