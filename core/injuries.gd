class_name Injuries
extends RefCounted
## Players sometimes get hurt in games. The "injuries" rule sets how often: 1 is normal, 0 is never.

const KINDS: Array[String] = [
	"Bruised ribs", "Sprained ankle", "Pulled groin", "Shoulder injury", "Knee injury", "Broken finger", "Back spasms", "Wrist injury",
]


## Decides how bad an injury is: { player, kind, days }. Most are short. A few last months.
static func roll(player: Player, rng: RandomNumberGenerator) -> Dictionary:
	return {"player": player, "days": 3 + int(75.0 * pow(rng.randf(), 3.0)), "kind": KINDS[rng.randi() % KINDS.size()]}


static func apply(league: League, team: Team, hurt: Dictionary) -> void:
	var player: Player = hurt["player"]
	player.injury_days = hurt["days"]
	player.injury = hurt["kind"]
	if player.injury_days >= 30 or team == league.user_team:
		league.add_news("%s (%s) is out for %d days: %s." % [player.full_name(), team.name, player.injury_days, player.injury.to_lower()], [team])