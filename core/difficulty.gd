class_name Difficulty
extends RefCounted
## How hard the GM's job is, from High School to Bon Hall of Fame. It is the rule "difficulty", saved with the league.
## It only changes how other people deal with the user: computer GMs in trades, players and agents in contract talks,
## the owner,
## and how good his assistant is. Games on the ice are played exactly the same on every level.

const LEVELS: Array[String] = ["High School", "Junior", "College", "Pro", "All-Star", "Bon Hall of Fame"]
## The level the game is tuned for. Leagues from before the setting play on it.
const NORMAL := 3

## How much more than a fair trade computer teams want from the user, on top of the league's own "trade_difficulty".
const TRADES: Array[float] = [0.72, 0.82, 0.92, 1.0, 1.1, 1.35]
## What players ask of the user's team, against what they ask of anyone else. Even on Pro a GM has to earn his bargains.
const SALARIES: Array[float] = [0.82, 0.9, 1.01, 1.12, 1.22, 1.3]
## On the top levels success makes the job harder. How much more other GMs want for each trade the user made lately beyond
## QUIET_DEALS, and the most that adds up to. Someone who rarely trades never notices.
const WARY: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.055, 0.12]
const QUIET_DEALS := 2.0
const MOST_WARY := 0.6
## How much more players ask of the user after finishing first. It shrinks to nothing for a place in the middle.
const WINNERS_PAY: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.22, 0.5]
## How much trust a bad season costs with the owner. A good season earns as much less as a bad one costs more.
const OWNER: Array[float] = [0.5, 0.7, 0.85, 1.0, 1.25, 1.5]


static func level(league: League) -> int:
	return clampi(int(league.rules.get("difficulty", NORMAL)), 0, LEVELS.size() - 1)


static func set_level(league: League, to: int) -> void:
	league.rules["difficulty"] = clampi(to, 0, LEVELS.size() - 1)


static func title(league: League) -> String:
	return LEVELS[level(league)]


static func trades(league: League) -> float:
	return TRADES[level(league)] * (1.0 + wariness(league))


## For a deal with this team. Computer teams always pay the normal price.
static func salaries(league: League, team: Team) -> float:
	return SALARIES[level(league)] * (1.0 + winners_pay(league)) if team != null and team == league.user_team else 1.0


## How much more other GMs want because the user trades so often.
static func wariness(league: League) -> float:
	return minf(maxf(float(league.owner.get("deals", 0.0)) - QUIET_DEALS, 0.0) * WARY[level(league)], MOST_WARY)


## How much more players want because the user's team won so much last season.
static func winners_pay(league: League) -> float:
	return float(league.owner.get("fame", 0.0)) * WINNERS_PAY[level(league)]


## The user made a trade.
static func note_deal(league: League) -> void:
	league.owner["deals"] = float(league.owner.get("deals", 0.0)) + 1.0


## The season is over: 1 for finishing first, 0 for the middle of the table or worse.
static func note_season(league: League) -> void:
	var place := league.standings().find(league.user_team)
	league.owner["fame"] = clampf(1.0 - place / (league.teams.size() / 2.0), 0.0, 1.0)


## What the user's own success costs him right now, or "".
static func reputation(league: League) -> String:
	var parts: Array[String] = []
	var wary := roundi(wariness(league) * 100.0)
	if wary > 0:
		parts.append("Other GMs have noticed how often you trade and want %d%% more. It wears off when you trade less." % wary)
	var pay := roundi(winners_pay(league) * 100.0)
	if pay > 0:
		parts.append("After last season players want to be paid like winners and ask you for %d%% more." % pay)
	return " ".join(parts)


## What a change in the owner's trust becomes on this level.
static func trust_change(league: League, change: int) -> int:
	var by := OWNER[level(league)]
	return roundi(change * by) if change < 0 else roundi(change / by)


## One line for the settings screen.
static func explain(league: League) -> String:
	var at := level(league)
	var words: Array[String] = [
		_against(TRADES[at], "Other GMs want a fair price in trades", "Other GMs want about %d%% more in trades", "Other GMs accept about %d%% less in trades"),
		_against(SALARIES[at], "players ask you for what they ask anyone", "players ask you for %d%% more than anyone else", "players ask you for %d%% less than anyone else"),
		"the owner has normal patience" if at == NORMAL else ("the owner is more patient" if at < NORMAL else "the owner is harder to please")]
	return "%s, %s, and %s.%s Your assistant: %s" % [words[0], words[1], words[2],
		" Trading often and winning a lot make both prices worse." if at > NORMAL else "", Assistant.word(league)]


## The sentence that fits a price, with how many percent it is off the usual.
static func _against(price: float, same: String, more: String, less: String) -> String:
	var percent := roundi(absf(price - 1.0) * 100.0)
	return same if percent < 3 else (more if price > 1.0 else less) % percent
