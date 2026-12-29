class_name StyleEffects
extends RefCounted
## What a player's tendencies do in a game (GameSim). They change who does what and what kind of game it is, not
## who is better: every gain has a price, and the usual player, at 50 for everything, plays exactly as his ratings say.
##
## Some effects belong to one player, such as who takes the shot. The others come from everyone on the ice together and are
## worked out from the average of their leanings, from -1 to 1.

## The leanings that count for everyone on the ice: places in Skater.habits, and in Skater.grit. They are vectors
## because those add up quickly.
enum {RISK, JOIN, CHASE, HIT}
enum {EDGE, BLOCK, FIGHT}

## Fighters are rare, so this one starts from the bottom of the scale instead of the middle.
const FIGHTING := 7.0
## What sqrt(_team_ * _team_) of FIGHT comes to for usual teams.
const USUAL_FIGHT := 1.35

## A big shot at its strongest: how much more it is blocked, misses, goes in and leaves a rebound.
const POWER := {"blocked": 0.30, "missed": 0.16, "danger": 0.13, "rebound": 0.25}
## How much a goalie's night depends on the day. Skaters and goalies who are streaky swing up to this much more.
const STREAKY := 0.7
## A goalie who challenges: how much more dangerous shots from far out, from close in and after a rebound are, and how much more for
## each point the attackers are better at moving the puck than usual.
const CHALLENGE := {"far": -0.16, "slot": 0.0, "crease": 0.07, "rebound": 0.13, "passing": 0.012}
const USUAL_PASSING := 76.0
## How often a goalie loses a dumped puck that he goes to play.
const MISPLAY := 0.008


## Changes how often a skater does each thing, and fills in his leanings. A tendency multiplies it by up to exp(number).
static func apply(skater: GameSim.Skater) -> void:
	var player := skater.player
	var shoot := player.tendency("shoot")
	var net := player.tendency("net")
	var join := player.tendency("join")
	var chase := player.tendency("forecheck")
	var physical := player.tendency("physical")
	var risk := player.tendency("risk")
	var block := player.tendency("block")
	# From here on, a high number is a player on the edge.
	var edge := -player.tendency("discipline")
	skater.power = player.tendency("power")
	var weights := skater.weights
	weights[GameSim.CARRY] *= exp(-0.62 * shoot - 0.30 * net + 0.28 * risk + 0.62 * join)
	weights[GameSim.OUTSIDE] *= exp(0.66 * shoot - 0.85 * net + 1.05 * join - 0.12 * chase)
	weights[GameSim.SLOT] *= exp(0.60 * shoot + 1.05 * join)
	weights[GameSim.CREASE] *= exp(0.50 * shoot + 0.85 * net + 0.85 * join)
	weights[GameSim.POINT] *= exp(0.80 * shoot - 0.70 * net + 0.45 * skater.power + 0.25 * join)
	weights[GameSim.CHECK] *= exp(0.35 * chase + 1.55 * physical)
	weights[GameSim.STEAL] *= exp(0.50 * chase - 0.80 * physical)
	weights[GameSim.BLOCK] *= exp(1.15 * block)
	weights[GameSim.FOUL] *= exp(0.30 * physical + 1.35 * edge)
	weights[GameSim.HIT_BY] *= exp(0.50 * net + 0.20 * physical)
	weights[GameSim.FIGHT] = exp(FIGHTING * float(player.tendencies.get("fight", 22)) / 100.0 - 2.0)
	skater.weights = weights
	skater.habits = Vector4(risk, join, chase, physical)
	skater.grit = Vector3(edge, block, weights[GameSim.FIGHT])
	# Style only decides between players who are about as good.
	skater.for_power = skater.create + skater.shot + 3.0 * absf(shoot) + 4.0 * maxf(net, 0.0)
	skater.for_point = skater.create + skater.shot * 0.5 + 7.0 * join
	skater.for_kill = skater.guard + 5.0 * block - 3.0 * edge

## How far his night can swing from his usual level.
static func swing(player: Player) -> float:
	return 1.0 + STREAKY * player.tendency("streaky")


# --- What the people on the ice do together. Each is a multiplier, 1.0 for usual players. ---

## How much more often a creative player gives the puck away.
const GIVEAWAYS := 0.75
## How much faster legs go on a hard forecheck.
const TIRING := 0.12


## The team with the puck getting out of its own end.
static func breakout(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return 1.0 - 0.09 * them.habits[CHASE] - 0.05 * them.grit[EDGE] - 0.03 * them.habits[HIT] - 0.04 * us.habits[RISK] + 0.013 * _in_net(us, us.play_puck)


## Getting over the other blue line, with fewer men back when they chase.
static func entry(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return 1.0 + 0.09 * them.habits[CHASE] - 0.05 * them.grit[EDGE] - 0.03 * us.habits[RISK]


## Doing it with the puck on the stick.
static func control(us: GameSim.Bench) -> float:
	return 1.0 + 0.25 * us.habits[RISK] + 0.08 * us.habits[JOIN]


## Winning the puck back after shooting it in.
static func dump_in(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return 1.0 + 0.22 * us.habits[CHASE] + 0.18 * us.habits[HIT] - 0.07 * _in_net(them, them.play_puck)


## The goalie giving a dumped puck away in front of an open net.
static func misplay(them: GameSim.Bench) -> float:
	return MISPLAY * (1.0 + 0.95 * them.play_puck)


static func losses(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return 1.0 + 0.10 * us.habits[RISK] + 0.07 * them.habits[HIT] + 0.085 * them.grit[EDGE]


static func blocks(them: GameSim.Bench) -> float:
	return 1.0 + 0.55 * them.grit[BLOCK]


## How good a chance is. Whoever attacks with more people also leaves more room behind.
static func danger(us: GameSim.Bench, them: GameSim.Bench, kind: String, is_rebound: bool) -> float:
	var open := 0.16 * us.habits[JOIN] + 0.05 * us.habits[RISK] + 0.16 * them.habits[JOIN] + 0.09 * them.habits[HIT] + 0.15 * them.grit[BLOCK]
	var angle: float = CHALLENGE["far"]
	if kind in ["slot", "crease"]:
		# He has further to go when the puck is passed across.
		angle = CHALLENGE["rebound" if is_rebound else kind] + CHALLENGE["passing"] * (us.create - USUAL_PASSING)
	return 1.0 + open + angle * _in_net(them, them.challenge)


static func second_chance(them: GameSim.Bench) -> float:
	return 1.0 + 0.05 * _in_net(them, them.challenge) - 0.12 * _in_net(them, them.smother)


static func freeze(them: GameSim.Bench) -> float:
	return 1.0 + 0.75 * _in_net(them, them.smother)


static func hits(hitters: GameSim.Bench) -> float:
	return 1.0 + 0.8 * hitters.habits[HIT]


## The chance that a penalty goes to `them`, from the usual chance and how close to the edge both teams play.
static func blame(usual: float, them: GameSim.Bench, us: GameSim.Bench) -> float:
	var odds := usual / (1.0 - usual) * exp(1.3 * (them.grit[EDGE] - us.grit[EDGE]))
	return odds / (1.0 + odds)


## It takes two to fight.
static func fights(one: GameSim.Bench, other: GameSim.Bench) -> float:
	return minf(sqrt(one.grit[FIGHT] * other.grit[FIGHT]) / USUAL_FIGHT, 8.0)


## A goalie only matters while he is in his net.
static func _in_net(side: GameSim.Bench, leaning: float) -> float:
	return 0.0 if side.goalie_out else leaning
