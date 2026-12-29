class_name TvDesk
extends Control
## Decides when a lower third comes up during a match: after goals and penalties, at the end of a period and of the game,
## and now and then at a quiet stoppage. There is never more than one, and never one while the puck is in play. What it
## shows is no longer told by the score graphic too. It only watches the match.

## With the match faster than this nobody could read them, and the score graphic tells the news.
const MOST_RATE := 2.0
## Seconds before the puck drops by which the picture is clear again.
const CLEAR := 1.35
## Game seconds between two quiet ones, and how long one stays, in seconds.
const QUIET_GAP := 300.0
## Game seconds without a quiet one after a goal or penalty.
const AFTER_NEWS := 60.0
const QUIET_TIME := 6.0
const GOAL_TIME := 6.5
const PENALTY_TIME := 5.0

var third: LowerThird

var _sim: MatchDirector
var _on_tv: Dictionary
var _bug: Scorebug
## What comes next: [what it says, seconds until then, seconds it stays].
var _waiting: Array[Array] = []
var _rate := 1.0
var _goals := 0
var _told := {}
var _is_replay := false
var _was := MatchDirector.Phase.LINE_UP
var _summed_up := 0
var _with_teams := false
var _last_quiet := -QUIET_GAP / 2.0
var _turn := 0
var _seen := {}


func setup(sim: MatchDirector, on_tv: Dictionary, home: Team, away: Team, bug: Scorebug) -> void:
	_sim = sim
	_on_tv = on_tv
	_bug = bug
	third = LowerThird.make(on_tv, home, away, bug)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(third)


## The score graphic says who plays. Without an opening the teams also get the first quiet stoppage: before the first
## faceoff there is too little time to read it.
func begin(with_teams: bool) -> void:
	_with_teams = with_teams
	_bug.tell("%s at %s" % [_sim._teams[1].full_name(), _sim._teams[0].full_name()])


func _process(delta: float) -> void:
	third.advance(delta, _rate)


## Takes the news of the match, and gives the score graphic what it doesn't show itself.
func tell(text: String) -> void:
	var words := _news()
	if _rate > MOST_RATE and not _sim.is_finished():
		_bug.tell(text)
		return
	if not words.is_empty():
		_last_quiet = maxf(_last_quiet, _sim._played + _sim._now - QUIET_GAP + AFTER_NEWS)
		_waiting.append([words, 1.0 if words["kind"] == "goal" else 0.8, GOAL_TIME if words["kind"] == "goal" else PENALTY_TIME])
	elif not _sim.is_finished() and not text.begins_with("End of"):
		_bug.tell(text)


## The goal or penalty that is being told, or nothing.
func _news() -> Dictionary:
	if _sim.is_finished():
		return {}
	var scored := _sim.goals[0] + _sim.goals[1]
	var is_goal := scored > _goals
	_goals = scored
	for play: Dictionary in _moment()["plays"]:
		if is_goal and play["play"] == "goal":
			return TvFacts.goal(_sim, play)
		if not is_goal and play["play"] in ["penalty", "fight"] and _sim.sent_off and _sim.sent_off.id == play["player"]:
			var name := _name_of(play)
			if not _told.has(name):
				_told[name] = true
				return TvFacts.penalty(_sim, play)
	return {}


static func _name_of(play: Dictionary) -> String:
	return "%d/%s/%s/%s" % [play.get("period", 0), play.get("time", 0.0), play["player"], play.get("foul", "")]


func _moment() -> Dictionary:
	return _sim._moments[mini(_sim._next, _sim._moments.size() - 1)]


## Call it with every picture of the match. `rate` is how much faster than life it runs.
func update(delta: float, rate: float) -> void:
	_rate = rate
	var phase := _sim.phase
	if phase == MatchDirector.Phase.FINISHED:
		if _was != phase:
			_waiting.clear()
			var left := 0.0 if not third.is_up() or third.c["kind"] != "goal" else 3.0
			_waiting.append([TvFacts.summary(_sim, TvFacts.so_far(_sim), _on_tv), 1.2 + left, INF])
	elif phase == MatchDirector.Phase.PLAY or rate > MOST_RATE or (phase == MatchDirector.Phase.LINE_UP and _sim.time_to_faceoff() < CLEAR):
		_waiting.clear()
		third.take_off()
	elif phase == MatchDirector.Phase.WHISTLE:
		if _sim.is_period_over():
			_sum_up()
		elif _was == MatchDirector.Phase.PLAY:
			_fill_a_break()
	_was = phase
	if _waiting.is_empty():
		return
	_waiting[0][1] -= delta * maxf(rate, 1.0 if _sim.is_finished() else 0.0)
	if _waiting[0][1] > 0.0:
		return
	# One that says all there is to say goes on until it has to make room.
	if third.is_up():
		if third._left == INF:
			third.take_off()
		return
	var next: Array = _waiting.pop_front()
	third.put(next[0], next[2])


## The score between two periods. A goal at the very end comes first, and the end of the game has its own.
func _sum_up() -> void:
	if _summed_up == _sim.period or _sim.celebrating >= 0 or not _sim._shot.is_empty() or not _sim._find_play(_sim._stop, "final").is_empty():
		return
	_summed_up = _sim.period
	_waiting.append([TvFacts.summary(_sim, TvFacts.so_far(_sim), _on_tv), 0.6, INF])


## A player or goalie, if it has been quiet for long enough and nothing else has happened.
func _fill_a_break() -> void:
	var now := _sim._played + _sim._now
	if now - _last_quiet < QUIET_GAP or not _sim._shot.is_empty():
		return
	for what: String in ["goal", "penalty", "fight", "injury", "period_end"]:
		if not _sim._find_play(_sim._stop, what).is_empty():
			return
	if _with_teams:
		_with_teams = false
		_last_quiet = now
		_waiting.append([TvFacts.matchup(_sim._teams[0], _sim._teams[1], _on_tv), 1.0, QUIET_TIME])
		return
	var words := TvFacts.someone(_sim, TvFacts.so_far(_sim), _turn, _seen)
	_turn += 1
	if words.is_empty():
		return
	_last_quiet = now
	_seen[words["id"]] = true
	_waiting.append([words, 1.0, QUIET_TIME])


# --- For the replays ---

## The same graphic with a tag that says it's a replay. `play` is the goal, penalty or fight in the recording of the game.
## Call it while the wipe covers the picture. It stays until end_replay(), and the match may stand still meanwhile.
func show_replay(play: Dictionary) -> void:
	_waiting.clear()
	_is_replay = true
	var words := TvFacts.goal(_sim, play) if play["play"] == "goal" else TvFacts.penalty(_sim, play)
	words["replay"] = true
	# Not once more after it.
	_told[_name_of(play)] = true
	third.put(words)
	# What it shows is not what is being replayed, and the button to skip needs its corner.
	_bug.hide()


## Back to the match. Does nothing if there was no replay.
func end_replay() -> void:
	if _is_replay:
		_is_replay = false
		third.clear()
		_bug.show()