class_name Fixture
extends RefCounted
## One scheduled game. result is null until it has been played.

var day := 0
var home: Team
var away: Team
var result: GameResult
## The playoff series this game belongs to, as an index into the current round. -1 in the regular season.
var series := -1


func _init(p_day: int, p_home: Team, p_away: Team) -> void:
	day = p_day
	home = p_home
	away = p_away


func involves(team: Team) -> bool:
	return home == team or away == team


func is_playoff() -> bool:
	return series >= 0
