class_name Contact
extends RefCounted
## What happens when players run into each other. Weight and speed decide how hard it is, as with any two bodies. Pure maths.

## Bodies hardly bounce: this much of the closing speed comes back.
const BOUNCE := 0.12
## The kinds of checks, from light to heavy, by how much they change the speed of whoever is hit, in m/s.
const SOLID := 2.0
const HEAVY := 3.6
## A player with average balance goes down from this much.
const FALL := 3.7
## Someone this close to the boards is hit into them.
const NEAR_BOARDS := 1.3
## From losing his feet to skating again, in seconds, as long as the animation takes. And how quickly a body sliding on
## the ice slows down, in m/s².
const DOWN_TIME := 2.6
const SLIDE_SLOWING := 2.4
## The parts of a fall, in seconds: going down, and getting up for someone with average balance. In between he lies or slides
## until he has stopped, and longer if the hit knocked the wind out of him.
const GOING_DOWN := 0.6
const GETTING_UP := 1.45
## Still sliding faster than this, in m/s, nobody can get up.
const STILL_ENOUGH := 0.7
## The boards give a little and send back this much of the speed a body hits them with.
const BOARDS_BOUNCE := 0.25
## Skates glide along their blades but hold sideways, so a hit that comes across them tips a body over more than one that
## comes from in front, and one from behind catches him with his weight forward. How much each counts.
const ACROSS_TIPS := 1.0
const FRONT_TIPS := 0.55
const BEHIND_TIPS := 0.85


## With everything he wears.
static func weight(player: Player) -> float:
	return float(player.looks.get("weight", 90.0)) + 10.0


## The velocities of two players after they meet. `way` points from the first to the second.
static func collide(one: Vector2, two: Vector2, weight_one: float, weight_two: float, way: Vector2, bounce := BOUNCE) -> Array[Vector2]:
	var closing := (one - two).dot(way)
	if closing <= 0.0:
		return [one, two]
	var push := way * closing * (1.0 + bounce) / (1.0 / weight_one + 1.0 / weight_two)
	return [one - push / weight_one, two + push / weight_two]


## How much of a change of speed tips a body over, with skates running along `way` and his chest to `facing`. A player
## who sees it coming braces himself and takes some of it in his legs.
static func tipping(change: Vector2, way: Vector2, facing: Vector2, braced: bool) -> float:
	var along := change.dot(way)
	var across := absf(change.cross(way))
	var from_behind := change.dot(facing) > 0.0
	var tips := Vector2(across * ACROSS_TIPS, absf(along) * (BEHIND_TIPS if from_behind else FRONT_TIPS)).length()
	return tips * (0.8 if braced else 1.0)


## How long a fall keeps him off his skates: { total, up } in seconds, `up` being the part spent getting up. He goes down,
## slides on the ice until he's slow enough, lies a moment longer the harder it was, and gets up as quickly as his
## balance lets him. Never longer than DOWN_TIME.
static func fall_time(speed: float, tipped: float, balance: float) -> Dictionary:
	var sliding := maxf(speed - STILL_ENOUGH, 0.0) / SLIDE_SLOWING
	var dazed := clampf((tipped - FALL) * 0.12, 0.0, 0.5)
	var up := GETTING_UP * clampf(1.15 - (balance - 50.0) * 0.006, 0.8, 1.15)
	var lying := maxf(maxf(sliding - GOING_DOWN, 0.0), 0.15) + dazed
	var total := minf(GOING_DOWN + lying + up, DOWN_TIME)
	return {"total": total, "up": minf(up, total - GOING_DOWN - 0.1)}


## How hard someone is hit: { kind ("glancing", "solid" or "heavy"), falls, stagger (seconds off balance) }. `balance` is
## from 0 to 99. About one check in ten puts someone on the ice.
static func result(change: float, balance: float, may_fall: bool) -> Dictionary:
	var kind := "glancing" if change < SOLID else ("solid" if change < HEAVY else "heavy")
	return {"kind": kind, "falls": may_fall and change > FALL + (balance - 70.0) * 0.012, "stagger": clampf(change * 0.13, 0.12, 0.7)}