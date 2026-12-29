class_name Owner
extends RefCounted
## The user's boss: sets a goal each season and gains or loses trust depending on the result.
## league.owner is { goal, rounds, place, trust, fired, deals, fame }. The last two are for Difficulty.

const START_TRUST := 60


## A goal that fits how strong the team looks. `rounds` is the playoff round to reach, `place` the
## worst acceptable place in the standings.
static func set_goal(league: League) -> void:
	if league.user_team == null:
		return
	var teams := league.teams.size()
	var strength := league.user_team.rank + 1
	var goal := {"trust": int(league.owner.get("trust", START_TRUST)), "fired": false, "rounds": 0, "place": teams, "goal": "",
		# Half of what other GMs remember about his trades is forgotten each year.
		"deals": float(league.owner.get("deals", 0.0)) / 2.0, "fame": float(league.owner.get("fame", 0.0))}
	var spots := Playoffs.team_count(league) if bool(league.rules["playoffs"]) else 0
	if spots == 0 or spots == teams or strength > spots:
		goal["place"] = clampi(strength, 1, maxi(teams - 1, 1))
		goal["goal"] = "Finish %s or better" % ordinal(goal["place"])
	elif strength > ceili(spots * 0.6):
		goal["rounds"] = 1
		goal["goal"] = "Make the playoffs"
	elif strength > spots / 4 or spots < 8:
		goal["rounds"] = 2
		goal["goal"] = "Win a playoff round"
	else:
		goal["rounds"] = 3
		goal["goal"] = "Win two playoff rounds"
	league.owner = goal


static func judge(league: League) -> void:
	if league.user_team == null or not league.owner.has("goal"):
		return
	Difficulty.note_season(league)
	var change := 0
	if league.history[-1]["champion_id"] == league.user_team.id:
		change = 40
	elif int(league.owner["rounds"]) > 0:
		var rounds := league.playoffs.rounds_reached(league.user_team)
		var reached := rounds - int(league.owner["rounds"])
		if reached >= 0:
			change = 12 + reached * 14
		elif rounds > 0:
			# Anyone can lose a series to a hot goalie, so this costs much less than missing the playoffs.
			change = reached * 5
		else:
			change = -8 + reached * 8
	else:
		var place := league.standings().find(league.user_team) + 1
		var gap := (int(league.owner["place"]) - place) / float(league.teams.size())
		change = 12 + int(gap * 30.0) if gap >= 0.0 else -10 + int(gap * 40.0)
	change = Difficulty.trust_change(league, change)
	var trust := clampi(int(league.owner["trust"]) + change, 0, 100)
	league.owner["trust"] = trust
	league.owner["fired"] = trust <= 0 and bool(league.rules["owner_can_fire"])
	league.add_news("The owner is %s with the season. The goal was: %s." % [
		"thrilled" if change >= 25 else ("pleased" if change > 0 else ("disappointed" if change > -20 else "angry")),
		str(league.owner["goal"]).to_lower()], [league.user_team])


static func mood(league: League) -> String:
	var trust := int(league.owner.get("trust", START_TRUST))
	if trust >= 80:
		return "Your job is very safe"
	if trust >= 50:
		return "Your job is safe"
	if trust >= 25:
		return "The owner is getting impatient"
	return "Your job is in danger"


## Makes the user the GM of a team, with a fresh start with its owner.
static func hire(league: League, team: Team) -> void:
	league.user_team = team
	league.bids.clear()
	league.trade_offers.clear()
	league.owner = {}
	set_goal(league)


static func ordinal(number: int) -> String:
	if number % 100 in [11, 12, 13]:
		return "%dth" % number
	return "%d%s" % [number, {1: "st", 2: "nd", 3: "rd"}.get(number % 10, "th")]
