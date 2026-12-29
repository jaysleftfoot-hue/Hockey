class_name Assistant
extends RefCounted
## The user's assistant GM. On High School he sees players for what they are. On every level up he misjudges them more,
## throws money at them and finds fewer players, until he is hardly any use on Bon Hall of Fame.
## Computer teams, the coach and the scouts are not affected.

## How far off his view of a player usually is, in points of overall.
const MISTAKES: Array[float] = [0.0, 1.0, 2.2, 3.8, 7.2, 11.0]
## What he pays, against what the player asks for. A little more wins the bidding, a lot more is money thrown away.
const PAYS: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.05, 1.13]
## How many free agents he makes offers to on one day.
const OFFERS: Array[int] = [3, 3, 2, 2, 1, 1]
const WORDS: Array[String] = ["He knows his job.", "He knows his job.", "He gets most things right.", "He makes some mistakes.", "He makes a lot of mistakes.", "He is hardly any help."]

static var _dice := RandomNumberGenerator.new()


## What he adds to or takes off a player's overall. He keeps his opinion for the whole year.
static func mistake(league: League, player: Player) -> float:
	_dice.seed = hash([player.id, league.year, "assistant"])
	return _dice.randfn() * MISTAKES[Difficulty.level(league)]


## A player's overall, the way the assistant sees it when he is the one deciding.
static func overall(league: League, player: Player, decides: bool) -> float:
	return player.overall() + (mistake(league, player) if decides else 0.0)


static func pays(league: League) -> float:
	return PAYS[Difficulty.level(league)]


static func offers(league: League) -> int:
	return OFFERS[Difficulty.level(league)]


## How far to trust him, for the menus.
static func word(league: League) -> String:
	return WORDS[Difficulty.level(league)]
