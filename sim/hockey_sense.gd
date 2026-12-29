class_name HockeySense
extends RefCounted
## What hockey sense (Sense) does in a game, for GameSim. Everything here is a multiplier on something the engine already
## does, and exactly 1.0 for usual players, so a league keeps its averages. No effect draws luck of its own.
##
## Skaters count as the average of everyone on the ice, so one clever man helps a little and a clever five help a lot. Most
## parts have a price: whoever steps into passes is sometimes caught, support means fewer rushes, patience means fewer shots,
## and composure only matters when a game is close and late.

## Places in Skater.sense and Bench.sense, which are Vector4s because the engine adds them up at every line change.
enum {ANTICIPATION, SUPPORT, DECISIONS, COMPOSURE}
## Places in Bench.goalie_sense.
enum {READS, POSTS, JUDGMENT, NERVE}

## Turns all of it up or down. At 0 hockey sense does nothing.
const STRENGTH := 0.6
## How much sense twenty points above the usual changes what one skater does: exp(strength * sense).
const STEALS := 0.40
const SLOTS := 0.14
const CREASES := 0.10
const FOULS := -0.40
## The same for a team, in the order anticipation, support, decisions, composure. With the puck in the attacking zone, patience
## means waiting for a better shot, so there are fewer of them, and care means giving it away less.
const PATIENCE := Vector4(0, 0.018, -0.026, 0)
const CARE := Vector4(0, -0.020, -0.045, 0)
## Without it: nothing is open, and passes are read.
const DENIAL := Vector4(0, -0.020, 0, 0)
const BOTHER := Vector4(0.055, 0, 0, 0)
## How good a chance is, for those with the puck and those without.
const FINDING := Vector4(0, 0.022, 0.042, 0)
const COVERING := Vector4(0, 0.026, 0, 0)
## What a goalie takes off it, by where the shot is from, in the order reads, posts, judgment, nerve. He reads long shots
## through traffic and passes across the slot. Shots from beside the net and wraparounds are among the ones in close, and a
## few of those from outside have a sharp angle.
const STOPPING := {"point": Vector4(0.060, 0, 0.012, 0), "outside": Vector4(0.020, 0.030, 0.012, 0), "slot": Vector4(0.060, 0, 0.012, 0), "crease": Vector4(0.030, 0.090, 0.012, 0)}
## On a rebound there is no time to read anything.
const STOPPING_REBOUNDS := {"point": Vector4(0, 0, 0.012, 0), "outside": Vector4(0, 0.030, 0.012, 0), "slot": Vector4(0, 0, 0.012, 0), "crease": Vector4(0, 0.090, 0.012, 0)}
## A close game gets tense over these last seconds of the last period.
const LATE := 600.0
## How long a goal against stays in a goalie's head, in seconds of play.
const SHAKEN := 300.0


# --- Getting ready ---

## The sense of one skater, after changing how often he does each thing.
static func apply(player: Player, weights: PackedFloat32Array) -> Vector4:
	var sense := Vector4(Sense.edge(player, "anticipation"), Sense.edge(player, "support"), Sense.edge(player, "decisions"), Sense.edge(player, "composure")) * STRENGTH
	weights[GameSim.STEAL] *= exp(STEALS * sense[ANTICIPATION])
	weights[GameSim.SLOT] *= exp(SLOTS * sense[SUPPORT])
	weights[GameSim.CREASE] *= exp(CREASES * sense[SUPPORT])
	weights[GameSim.FOUL] *= exp(FOULS * sense[DECISIONS])
	return sense


static func of_goalie(goalie: Player) -> Vector4:
	return Vector4(Sense.edge(goalie, "reads"), Sense.edge(goalie, "posts"), Sense.edge(goalie, "judgment"), Sense.edge(goalie, "nerve")) * STRENGTH


## Remembers the average of everyone on the ice, and what it does to play in the attacking zone. That is worked out here, once
## per line change, because the engine asks for it all the time.
static func think_together(side: GameSim.Bench, sense: Vector4) -> void:
	side.sense = sense
	side.patience = exp(sense.dot(PATIENCE))
	side.care = exp(sense.dot(CARE))
	side.denial = exp(sense.dot(DENIAL))
	side.bother = exp(sense.dot(BOTHER))


## How tense it is, from 0 to 1: `left` is the seconds left of the last period, and `lead` the difference in goals.
static func pressure(left: float, lead: int, is_last: bool, is_overtime: bool) -> float:
	if is_overtime:
		return 1.0
	if not is_last or absi(lead) > 1:
		return 0.0
	return clampf((LATE - left) / (LATE * 0.4), 0.0, 1.0)


# --- With the puck in our end and between the blue lines ---

## Getting out: someone is open for a pass, unless they read it.
static func breakout(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return exp(0.022 * us.sense[SUPPORT] + 0.016 * us.sense[DECISIONS] - 0.022 * them.sense[ANTICIPATION])


## Getting in, against a good gap or a poor one.
static func entry(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return exp(0.020 * us.sense[SUPPORT] - 0.028 * them.sense[SUPPORT])


## The price: whoever stays behind the puck isn't ahead of it, and whoever steps up for a pass can be beaten.
static func rush(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return exp(-0.09 * us.sense[SUPPORT] + 0.09 * them.sense[ANTICIPATION])


## How often a failed play is an icing, an offside or a pass to the other team.
static func mistakes(us: GameSim.Bench) -> float:
	return exp(-0.28 * us.sense[DECISIONS])


## Getting to a loose puck first.
static func loose_puck(us: GameSim.Bench, them: GameSim.Bench) -> float:
	return exp(0.055 * (us.sense[ANTICIPATION] - them.sense[ANTICIPATION]))


# --- In their end ---

## Losing the puck late in a close game.
static func nerves(us: GameSim.Bench, tension: float) -> float:
	return exp(-0.10 * tension * us.sense[COMPOSURE])


## How good a chance is: found and defended by those without the puck, and read by the goalie.
static func danger(us: GameSim.Bench, them: GameSim.Bench, kind: String, is_rebound: bool, tension: float, now: float) -> float:
	var open := us.sense.dot(FINDING) - them.sense.dot(COVERING)
	if tension > 0.0:
		open += 0.10 * tension * (us.sense[COMPOSURE] - them.sense[COMPOSURE])
	if not them.goalie_out:
		var stops: Vector4 = STOPPING_REBOUNDS[kind] if is_rebound else STOPPING[kind]
		open -= them.goalie_sense.dot(stops)
		var since := now - them.beaten_at
		if tension > 0.0 or since < SHAKEN:
			open -= 0.11 * maxf(tension, 1.0 - since / SHAKEN) * them.goalie_sense[NERVE]
	return exp(open)


# --- After a save, and whistles ---

static func second_chance(them: GameSim.Bench) -> float:
	return 1.0 if them.goalie_out else exp(-0.10 * them.goalie_sense[JUDGMENT])


## The price: every puck he covers is a faceoff beside him.
static func freeze(them: GameSim.Bench) -> float:
	return 1.0 if them.goalie_out else exp(0.10 * them.goalie_sense[JUDGMENT])


## Penalties nobody had to take.
static func fouls(side: GameSim.Bench) -> float:
	return exp(-0.10 * side.sense[DECISIONS])


## Whether a lost puck counts as his giveaway or their takeaway.
static func giveaways(carrier: GameSim.Skater) -> float:
	return exp(-0.35 * carrier.sense[DECISIONS])


static func takeaways(them: GameSim.Bench) -> float:
	return exp(0.35 * them.sense[ANTICIPATION])