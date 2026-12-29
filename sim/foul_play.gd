class_name FoulPlay
extends RefCounted
## Acts out what a penalty is called for. GameSim only says who was sent off, for what and when, so this picks the closest
## opponent, sends the guilty player after him, and lets the foul land in the last second before the whistle.
##
## Like the rest of the director it only moves people around: the call, its time and its length are already decided. It draws
## no random numbers, so nothing else about the game changes.

## How long before the whistle he goes after someone, and how early the foul may land, in seconds.
const LEAD := 4.5
const EARLIEST := 1.1
## Two who go at each other need a little longer.
const EARLIEST_BOTH := 1.8
## A foul that hasn't landed this long after the whistle isn't going to.
const LATEST := 0.35
## How close he has to be with his stick and with his body, in metres.
const STICK_REACH := 1.75
const BODY_REACH := 1.35
## While there is still time, he comes this much closer first.
const CLOSER := 0.25
const IN_TIME := 0.45
const WITH_STICK: Array[String] = ["tripping", "hooking", "slashing", "high-sticking"]
## How often each foul puts someone on the ice, as a share, and how much of his speed he keeps.
const FALLS := {"tripping": 1.0, "hooking": 0.8, "holding": 0.85, "interference": 0.9, "roughing": 0.8, "cross-checking": 0.95, "high-sticking": 0.6}
const KEEPS := {"tripping": 0.85, "hooking": 0.5, "holding": 0.35, "slashing": 0.75, "high-sticking": 0.55}
## How long two players shove each other, in seconds.
const GRAPPLE := 1.6
## How hard the others push, in m/s.
const PUSH := {"interference": 4.6, "roughing": 3.6, "cross-checking": 4.2}


## One penalty on its way.
class Foul:
	## Its place in the director's list of moments.
	var number := -1
	## Such as "tripping", or "fight".
	var kind := ""
	var guilty: MatchDirector.Skater
	var victim: MatchDirector.Skater
	## Whether both were in on it, as in a fight.
	var is_mutual := false
	## Seconds since it landed, or below 0 when it hasn't.
	var since := -1.0
	## Whether anyone watching can tell that something happened.
	var is_clear := false
	## Whether two who went at each other are done.
	var is_over := false
	## How each of them stood after the last step: where he faced and how fast he turned.
	var stood := {}

	func has_landed() -> bool:
		return since >= 0.0


## The latest foul, until the next one is on its way.
var latest: Foul


## Called once after every step of the match.
func update(director: MatchDirector) -> void:
	if latest and latest.has_landed():
		latest.since += MatchDirector.STEP
		_carry_on(director)
	match director.phase:
		MatchDirector.Phase.PLAY:
			_look_ahead(director)
			if latest and not latest.has_landed() and latest.victim:
				_go_after_him(director)
		MatchDirector.Phase.WHISTLE:
			if latest and not latest.has_landed() and latest.victim and latest.number == director._next and director.stoppage.time <= LATEST:
				_try_to_land(director)
	if latest and latest.victim:
		latest.stood = {}
		for skater: MatchDirector.Skater in [latest.guilty, latest.victim]:
			latest.stood[skater] = [skater.facing, skater.spin]


## Finds the next penalty, unless something else stops play first, and whom it is about.
func _look_ahead(director: MatchDirector) -> void:
	for i in range(director._next, director._moments.size()):
		var moment: Dictionary = director._moments[i]
		if moment["period"] != director.period or float(moment["time"]) > director._now + LEAD:
			return
		for play: Dictionary in moment["plays"]:
			if not play["play"] in ["penalty", "fight"]:
				continue
			if latest == null or latest.number != i:
				latest = Foul.new()
				latest.number = i
				latest.kind = play.get("foul", "fight")
				latest.is_mutual = play.has("other")
			if latest.has_landed():
				return
			latest.guilty = director.skater_for(play["player"])
			if latest.guilty == null or latest.guilty.leaving:
				latest.victim = null
			elif latest.is_mutual:
				latest.victim = director.skater_for(play["other"])
			else:
				_choose_victim(director)
			return
		if moment["stops"]:
			return


## The closest opponent, though he'd rather foul the one with the puck. He doesn't change his mind without a reason.
func _choose_victim(director: MatchDirector) -> void:
	var guilty := latest.guilty
	var best: MatchDirector.Skater
	var lowest := INF
	for other in director.skaters:
		if other.side == guilty.side or other.role == "G" or other.leaving or other.down > 0.0:
			continue
		var cost := other.pos.distance_to(guilty.pos) - (2.5 if other == latest.victim else 0.0) - (3.0 if other == director.carrier else 0.0)
		if cost < lowest:
			lowest = cost
			best = other
	latest.victim = best


func _go_after_him(director: MatchDirector) -> void:
	var guilty := latest.guilty
	var victim := latest.victim
	var left: float = float(director._moments[latest.number]["time"]) - director._now
	if left < EARLIEST_BOTH and guilty != director.carrier and guilty.pos.distance_to(victim.pos) < 3.0:
		_turn(guilty, victim.pos - guilty.pos)
	director._errands = director._errands.filter(func(errand: Dictionary) -> bool: return not errand.has("foul"))
	if latest.number == director._next and left <= (EARLIEST_BOTH if latest.is_mutual else EARLIEST):
		_try_to_land(director)
		if latest.has_landed():
			return
	# Whoever is needed for the plays before that does them first.
	if guilty == director._actor or guilty == director.carrier or director._errands.any(func(errand: Dictionary) -> bool: return errand["skater"] == guilty):
		return
	if latest.number == director._next and guilty in director._chain and director._chain.size() > 1:
		director._chain.erase(guilty)
	# He stays a stride away until it's time.
	_send(director, guilty, victim, 0.9 if left < EARLIEST + 0.3 else 2.0)
	if latest.is_mutual and victim != director._actor and victim != director.carrier and left < 3.5:
		_send(director, victim, guilty, 0.9)


## Sends one player to where another will be in a moment, to stop this far from him.
func _send(director: MatchDirector, who: MatchDirector.Skater, to: MatchDirector.Skater, room: float) -> void:
	var soon := clampf(who.pos.distance_to(to.pos) / 8.0, 0.1, 0.8)
	var spot := to.pos + to.vel * soon + to.pos.direction_to(who.pos) * room
	director._errands.append({"skater": who, "spot": MatchDirector.inside_rink(spot, 0.4), "from": 0.0, "follow": false, "at": director._now + soon, "foul": true})


func _try_to_land(director: MatchDirector) -> void:
	var guilty := latest.guilty
	var victim := latest.victim
	var kind := latest.kind
	if guilty.down > 0.0 or victim.down > 0.0 or victim.leaving:
		return
	var gap := guilty.pos.distance_to(victim.pos)
	var reach := STICK_REACH if kind in WITH_STICK else BODY_REACH
	if director.phase == MatchDirector.Phase.PLAY and float(director._moments[latest.number]["time"]) - director._now > IN_TIME:
		reach -= CLOSER
	if gap > reach:
		return
	latest.since = 0.0
	director._count_up("fouls_shown")
	var way := guilty.pos.direction_to(victim.pos) if gap > 0.05 else guilty.facing
	latest.is_clear = latest.is_mutual or kind in ["slashing", "high-sticking"]
	if latest.is_mutual:
		_carry_on(director)
		return
	var change := victim.vel * (float(KEEPS.get(kind, 1.0)) - 1.0)
	if PUSH.has(kind):
		var drive := way * float(PUSH[kind])
		var after := Contact.collide(guilty.vel + drive, victim.vel, Contact.weight(guilty.player), Contact.weight(victim.player), way)
		change = after[1] - victim.vel
		director._bump(guilty, (after[0] - drive - guilty.vel) * 0.5)
	elif kind == "high-sticking":
		change += way * 1.2
	director._bump(victim, change)
	if change.length() > 2.5:
		latest.is_clear = true
	if not kind in ["tripping", "hooking", "holding"]:
		# His body gives way more than his skates do.
		victim.knock += way * 1.6
	victim.stagger = maxf(victim.stagger, 0.6)
	var luck := (hash([latest.number, victim.player.id, kind]) % 1000) / 1000.0
	if luck < float(FALLS.get(kind, 0.0)) and victim != director._actor:
		# Whoever is tripped goes down the way he was skating.
		if kind == "tripping":
			victim.knock += victim.facing * 0.6
		latest.is_clear = true
		_put_down(director, victim)
	if kind in ["tripping", "hooking"]:
		guilty.start_move("pass")
	elif kind in ["slashing", "high-sticking"]:
		guilty.start_move("shoot")
	_carry_on(director)


## What they go on doing for a moment after it, over anything else that's on their minds.
func _carry_on(director: MatchDirector) -> void:
	if latest.is_mutual:
		_grapple(director)
	elif latest.kind in ["holding", "interference", "roughing", "cross-checking"]:
		_hold_mood(latest.guilty, "shove", 0.8)
	if latest.kind == "holding" and latest.since < 0.7:
		# He hangs on to him.
		latest.guilty.vel = latest.guilty.vel.lerp(latest.victim.vel, 0.35)
	if latest.kind == "high-sticking":
		_hold_mood(latest.victim, "hurt", 2.4)


## Two who go at each other stay within arm's reach. In a fight one of them ends up on the ice.
func _grapple(director: MatchDirector) -> void:
	var one := latest.guilty
	var two := latest.victim
	if latest.is_over:
		return
	# It's over sooner once the whistle has gone.
	var is_stopped := director.phase == MatchDirector.Phase.WHISTLE and latest.since > 0.6
	if latest.since > GRAPPLE or is_stopped:
		latest.is_over = true
		if latest.kind != "fight" or one.down > 0.0 or two.down > 0.0 or one.pos.distance_to(two.pos) > BODY_REACH * 1.5:
			return
		var loser := two if hash([latest.number, one.player.id]) % 2 == 0 else one
		var winner := one if loser == two else two
		loser.knock += winner.pos.direction_to(loser.pos) * 2.2
		_put_down(director, loser)
		return
	var way := one.pos.direction_to(two.pos)
	var pull := way * clampf((one.pos.distance_to(two.pos) - 0.85) * 2.5, -1.5, 2.5)
	var drift := (one.vel + two.vel) * 0.45
	one.vel = one.vel.lerp(drift + pull, 0.4)
	two.vel = two.vel.lerp(drift - pull, 0.4)
	_turn(one, way)
	_turn(two, -way)
	one.mood = "shove"
	two.mood = "shove"


func _put_down(director: MatchDirector, skater: MatchDirector.Skater) -> void:
	skater.falls += 1
	skater.down = Contact.DOWN_TIME
	director._count_up("falls")
	if skater == director.carrier:
		director._let_go("loose")
		director._release = ""
	# Someone else gets the puck.
	director._chain.erase(skater)
	if director._chain.is_empty():
		var others := director.skaters.filter(func(other: MatchDirector.Skater) -> bool: return other.role != "G" and not other.leaving and other.down <= 0.0)
		if not others.is_empty():
			others.sort_custom(func(a: MatchDirector.Skater, b: MatchDirector.Skater) -> bool: return a.pos.distance_to(director.puck) < b.pos.distance_to(director.puck))
			director._chain.append(others[0])


## Turns someone towards his opponent instead of where he was going to look, no faster than skates allow.
func _turn(skater: MatchDirector.Skater, look: Vector2) -> void:
	if skater.down > 0.0 or not latest.stood.has(skater):
		return
	var turned := Skating.turn(latest.stood[skater][0], latest.stood[skater][1], look)
	skater.facing = turned[0]
	skater.spin = turned[1]


func _hold_mood(skater: MatchDirector.Skater, mood: String, until: float) -> void:
	if latest.since < until:
		skater.mood = mood
	elif latest.since < until + MatchDirector.STEP * 1.5 and skater.mood == mood:
		skater.mood = ""
