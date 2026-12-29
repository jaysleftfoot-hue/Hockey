class_name Replays
extends Node3D
## Shows goals and penalties again, like a TV broadcast: a wipe, a few cameras in slow motion, and back to the live picture.
##
## The match stands still meanwhile and goes on exactly where it was. Nothing here can change a result: a replay only moves
## the players that are drawn, and puts them back. See ReplayRecorder for what is kept, ReplayClip for how it's played,
## ReplayAngles for the cameras and ReplayGraphics for what is written.

const SETTINGS := "user://settings.cfg"
## What the player can choose: every replay, goals only, or none that start by themselves.
const CHOICES: Array[String] = ["off", "goals", "all"]
## Seconds of the match after a goal and after the whistle for a penalty. By then the celebration is well on its way.
const AFTER_GOAL := 4.0
const AFTER_WHISTLE := 2.6
## In a match that runs faster than this, nothing is shown again by itself.
const MOST_SPEED := ReplayRecorder.MOST_SPEED
## How long a wipe takes, in seconds.
const WIPE_TIME := 0.95
## How much of the play a goal needs in the recording, and the longest hole in it, in seconds.
const NEEDS := 1.6
const LONGEST_GAP := 0.3
## How many can be picked from the list.
const MOST_KEPT := 16

enum State { LIVE, COMING, SHOWING, LEAVING }

var state := State.LIVE
## What's being shown: { what, story, words, clip }. And its cameras, for the tests and the tools.
var current := {}
var shots: Array[ReplayAngles.Shot] = []
var shot_number := 0
## The moment of the match that is on screen, and how fast it plays right now.
var time := 0.0
var pace := 1.0
var recorder: ReplayRecorder
## Everything worth seeing so far, oldest first.
var kept: Array[Dictionary] = []
## Goals and fouls that weren't replayed, by reason. For the tests.
var left_out := {}

var _match: Match3D
var _graphics := ReplayGraphics.new()
var _camera := Camera3D.new()
var _focus := CameraAttributesPractical.new()
var _snow := IceSpray.new()
var _menu: MenuButton
var _choice := ""
## What will be shown soon: { what, at (when), ... }
var _waiting: Array[Dictionary] = []
var _wipe := 1.0
var _is_picked := false
var _was_paused := false
## The last wipe has begun.
var _is_leaving := false
## Who had the puck, and until when: { at, from, to }
var _touches: Array[Dictionary] = []
var _carrier := 0
var _was_playing := false
var _landed_at := 0.0
var _landed := -1
## Work that is done on the side, so that the match doesn't stutter: the cameras, and smaller copies for the list.
var _planning := -1
var _shrinking: Array[Dictionary] = []


## Which replays start by themselves: "all", "goals" or "off".
static func choice() -> String:
	var file := ConfigFile.new()
	if file.load(SETTINGS) != OK:
		return "all"
	var chosen := str(file.get_value("match", "replays", "all"))
	return chosen if chosen in CHOICES else "all"


static func set_choice(chosen: String) -> void:
	var file := ConfigFile.new()
	# Keeps any other settings stored in the same file.
	file.load(SETTINGS)
	file.set_value("match", "replays", chosen)
	file.save(SETTINGS)


## Call it when the arena and everyone in it are there.
func setup(shown: Match3D) -> void:
	_match = shown
	_choice = choice()
	recorder = ReplayRecorder.new(shown._crew.along_with(shown._figures), shown._puck, shown._nets, shown._rink._gates, shown._bowl, shown._spray)
	add_child(_snow)
	_snow.hide()
	_camera.near = shown._camera.near
	_camera.far = shown._camera.far
	_focus.dof_blur_far_transition = 5.0
	_focus.dof_blur_amount = 0.07
	add_child(_camera)
	_graphics.setup(shown._home, shown._prints.crest_for(shown._home))
	_graphics.on_air(shown._on_tv["network"], shown._scorebug.is_low())
	_graphics.skipped.connect(stop)
	add_child(_graphics)
	_add_menu()


## Call it before every frame. Returns true while the match has to stand still.
func run(delta: float) -> bool:
	recorder.finish()
	_collect(false)
	delta = minf(delta, 0.1)
	if not _match._paused:
		_was_paused = false
	# Something picked from the list while the match is paused plays anyway.
	var held := 0.0 if _match._paused and not (_is_picked and _was_paused) else delta
	match state:
		State.LIVE:
			_look_for_work()
		State.COMING:
			if not _is_picked and _match._speed > MOST_SPEED:
				stop()
			else:
				_wipe += held / WIPE_TIME
				_graphics.wipe_to(minf(_wipe, 0.5))
				if _wipe >= 0.5:
					_begin()
				if _is_picked or state == State.SHOWING:
					return true
		State.SHOWING:
			if not _is_picked and _match._speed > MOST_SPEED:
				stop()
			elif _advance(held):
				return true
		State.LEAVING:
			_wipe += delta / WIPE_TIME
			_graphics.wipe_to(_wipe)
			if _wipe >= 1.0:
				state = State.LIVE
	recorder.begin(0.0 if _match._paused else delta * _match._speed, _match._speed)
	_menu.visible = not kept.is_empty()
	return false


## Looks at the step the match just made, to know what is worth showing again.
func notice(sim: MatchDirector) -> void:
	var now := recorder.now
	var carrier := sim.carrier.player.id if sim.carrier else 0
	if carrier != _carrier:
		_touches.append({"at": now, "from": _carrier, "to": carrier})
		if _touches.size() > 24:
			_touches.pop_front()
		_carrier = carrier
		recorder.note_carrier(carrier)
	var foul := sim.foul_play.latest
	if foul and foul.since == 0.0:
		_landed_at = now
		_landed = foul.number
	var playing := sim.phase == MatchDirector.Phase.PLAY
	if playing and not _was_playing:
		_waiting.clear()
	elif _was_playing and sim.phase == MatchDirector.Phase.WHISTLE:
		_hear_whistle(sim, now)
	_was_playing = playing
	for event in _waiting:
		if event["what"] == "goal" and event["in_at"] == 0.0 and sim.celebrating >= 0:
			event["in_at"] = now
			event["at"] = now + AFTER_GOAL


## Goes straight back to the live picture.
func stop() -> void:
	if state == State.SHOWING:
		_put_back()
	state = State.LIVE
	current = {}
	_waiting.clear()
	_graphics.show_words(false)
	_graphics.wipe_to(1.0)


## Shows something from the list again, whatever the speed and the setting.
func pick(number: int) -> void:
	if number < 0 or number >= kept.size() or state != State.LIVE:
		return
	_is_picked = true
	_was_paused = _match._paused
	_announce(kept[number].duplicate())


func is_showing() -> bool:
	return state == State.SHOWING


func _input(event: InputEvent) -> void:
	if state != State.SHOWING or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).button_index > MOUSE_BUTTON_MIDDLE:
			return
		# The buttons at the bottom go on doing what they say.
		for control: Control in [_match._controls, _match._continue]:
			if control.is_visible_in_tree() and control.get_global_rect().has_point((event as InputEventMouseButton).position):
				return
	elif event is InputEventKey:
		if (event as InputEventKey).keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_PRINT]:
			return
	elif not (event is InputEventJoypadButton or event is InputEventScreenTouch):
		return
	get_viewport().set_input_as_handled()
	stop()


# --- What happened ---

func _hear_whistle(sim: MatchDirector, now: float) -> void:
	var plays: Array = sim._stop.get("plays", [])
	var found := {}
	for play: Dictionary in plays:
		found[play["play"]] = play
	if found.has("goal"):
		_waiting.append({"what": "goal", "play": found["goal"], "shot": found.get("shot", {}), "shot_at": now, "in_at": 0.0, "at": INF, "clock": sim.clock, "period": sim.period_text()})
	for what: String in ["penalty", "fight"]:
		if not found.has(what):
			continue
		var foul := sim.foul_play.latest
		if foul == null or _landed != sim._next:
			# Nobody saw it, so there is nothing to show.
			_leave_out("the foul couldn't be acted out")
			continue
		if not foul.is_clear:
			_leave_out("the foul was hard to see")
			continue
		_waiting.append({"what": "penalty", "play": found[what], "called_at": now, "hit_at": _landed_at, "guilty": foul.guilty.player.id, "victim": foul.victim.player.id,
			"at": now + AFTER_WHISTLE, "clock": sim.clock, "period": sim.period_text()})


func _leave_out(why: String) -> void:
	left_out[why] = int(left_out.get(why, 0)) + 1


func _look_for_work() -> void:
	for event in _waiting.duplicate():
		if recorder.now < float(event["at"]):
			continue
		_waiting.erase(event)
		var item := _goal(event) if event["what"] == "goal" else _penalty(event)
		if item.is_empty():
			_leave_out("the recording is too short")
			continue
		var small := item.duplicate()
		kept.append(small)
		_shrinking.append({"item": small, "task": WorkerThreadPool.add_task(func() -> void: small["small"] = (item["clip"] as ReplayClip).thinned())})
		if kept.size() > MOST_KEPT:
			kept.pop_front()
		_fill_menu()
		if _match._speed > MOST_SPEED or _choice == "off" or (_choice == "goals" and event["what"] != "goal"):
			continue
		_is_picked = false
		_announce(item)
		return


func _goal(event: Dictionary) -> Dictionary:
	var sim := _match.sim
	var play: Dictionary = event["play"]
	var side: int = play["side"]
	var shot_at: float = event["shot_at"]
	var clip := ReplayClip.new(recorder.since(maxf(shot_at - 6.0, 0.0)))
	if clip.frames.is_empty() or clip.start() > shot_at - NEEDS or clip.longest_gap() > LONGEST_GAP:
		return {}
	# The recording knows best when the puck was over the line.
	var in_at: float = event["in_at"]
	for frame in clip.frames:
		if frame.time >= shot_at and absf(frame.puck.origin.x) >= MatchDirector.GOAL_LINE and absf(frame.puck.origin.z) < 1.0:
			in_at = frame.time
			break
	var scorer: int = play["player"]
	var goalie := 0
	var others: Array[int] = []
	for player: Player in sim.dressed[1 - side]:
		if clip.is_on_ice(player.id, shot_at):
			if player.is_goalie():
				goalie = player.id
			else:
				others.append(player.id)
	# When he got it, and when the pass to him left.
	var got_at := -INF
	var pass_at := shot_at - 2.0
	for i in range(_touches.size() - 1, -1, -1):
		var touch := _touches[i]
		if float(touch["at"]) > shot_at:
			continue
		if got_at == -INF:
			if touch["to"] == scorer:
				got_at = touch["at"]
		elif touch["from"] != 0 and touch["from"] != scorer:
			if got_at - float(touch["at"]) < 2.5 and _match._figures.has(touch["from"]) and (_match._figures[touch["from"]] as SkaterFigure).side == side:
				pass_at = touch["at"]
			break
	var way := sim.attack_direction(side)
	var story := {"scorer": scorer, "goalie": goalie, "way": way, "pass_at": pass_at, "shot_at": shot_at, "in_at": in_at}
	story["kind"] = _kind_of(event["shot"], play, clip, story, others, got_at)
	return {"what": "goal", "play": play, "story": story, "clip": clip, "words": _goal_words(event), "label": "%s %s  Goal: %s" % [event["period"], _clock_text(event["clock"]), sim._players[scorer].last_name]}


func _kind_of(shot: Dictionary, goal: Dictionary, clip: ReplayClip, story: Dictionary, others: Array[int], got_at: float) -> String:
	var shot_at: float = story["shot_at"]
	if goal["empty_net"] or story["goalie"] == 0:
		return "empty net"
	if shot.get("rebound", false):
		return "rebound"
	var net := Vector3(story["way"] * MatchDirector.GOAL_LINE, 0, 0)
	var spot := clip.spot_of(story["scorer"], shot_at)
	if shot_at - got_at < 0.5:
		return "one-timer"
	var is_alone := spot.distance_to(net) < 14.0
	for id in others:
		var other := clip.spot_of(id, shot_at)
		if other.distance_to(net) < spot.distance_to(net) or other.distance_to(spot) < 2.5:
			is_alone = false
	if is_alone:
		return "breakaway"
	return "point" if shot.get("kind", "") == "point" else "shot"


func _penalty(event: Dictionary) -> Dictionary:
	var sim := _match.sim
	var play: Dictionary = event["play"]
	var hit_at: float = event["hit_at"]
	var is_mutual := play.has("other")
	var from := hit_at - (1.0 if is_mutual else 2.0)
	var clip := ReplayClip.new(recorder.since(maxf(from - 0.3, 0.0)))
	if clip.frames.is_empty() or clip.start() > hit_at - 0.8 or clip.longest_gap() > LONGEST_GAP:
		return {}
	var story := {"guilty": event["guilty"], "victim": event["victim"], "is_mutual": is_mutual, "hit_at": hit_at, "from": maxf(from, clip.start()),
		"to": minf(hit_at + (3.4 if is_mutual else 1.7), clip.end())}
	return {"what": "penalty", "play": play, "story": story, "clip": clip, "words": _penalty_words(event),
		"label": "%s %s  Penalty: %s" % [event["period"], _clock_text(event["clock"]), sim._players[play["player"]].last_name]}


# --- What is written ---

func _clock_text(clock: float) -> String:
	var seconds := ceili(clock)
	return "%d:%02d" % [seconds / 60, seconds % 60]


func _goal_words(event: Dictionary) -> Dictionary:
	var sim := _match.sim
	var play: Dictionary = event["play"]
	var scorer: Player = sim._players[play["player"]]
	var is_playoff: bool = sim._rules.get("endless_overtime", false)
	var goals := {}
	var assists := {}
	for goal in sim.result.scoring:
		goals[goal["scorer"]] = int(goals.get(goal["scorer"], 0)) + 1
		for id: int in goal["assists"]:
			assists[id] = int(assists.get(id, 0)) + 1
		if goal["period"] == play["period"] and is_equal_approx(goal["time"], play["time"]):
			break
	var before := func(player: Player, key: String) -> int:
		return int((player.playoff_stats if is_playoff else player.stats).get(key, 0))
	var total: int = before.call(scorer, "g") + int(goals.get(scorer.id, 1))
	var lines: Array[String] = ["%s goal of the %s" % [_ordinal(total), "playoffs" if is_playoff else "season"]]
	var names: Array[String] = []
	for id: int in play["assists"]:
		var helper: Player = sim._players[id]
		names.append("%s (%d)" % [helper.last_name, before.call(helper, "a") + int(assists.get(id, 1))])
	lines.append("Assists: " + ", ".join(names) if names.size() > 1 else ("Assist: " + names[0] if names.size() == 1 else "Unassisted"))
	var how := "Empty net" if play["empty_net"] else str({"PP": "Power play", "SH": "Short-handed"}.get(play["strength"], ""))
	lines.append("%s%s  %s" % [how + "   " if how != "" else "", event["period"], _clock_text(event["clock"])])
	return {"team": _match._home if play["side"] == 0 else _match._away, "title": "GOAL  #%d %s" % [scorer.number, scorer.full_name()], "lines": lines}


func _penalty_words(event: Dictionary) -> Dictionary:
	var sim := _match.sim
	var play: Dictionary = event["play"]
	var minutes: int = play.get("minutes", 5)
	var is_mutual := play.has("other")
	var teams: Array[Team] = [_match._home, _match._away]
	var lines: Array[String] = []
	for key: String in ["player", "other"]:
		if play.has(key):
			var player: Player = sim._players[play[key]]
			lines.append("#%d %s, %s" % [player.number, player.full_name(), teams[int(play["side"]) if key == "player" else 1 - int(play["side"])].name])
	lines.append("%s  %s" % [event["period"], _clock_text(event["clock"])])
	return {"team": teams[play["side"]], "title": "%s  %d minutes%s" % [str(play.get("foul", "fighting")).to_upper(), minutes, " each" if is_mutual else ""], "lines": lines}


static func _ordinal(number: int) -> String:
	var ending := "th"
	if not number % 100 in [11, 12, 13]:
		ending = {1: "st", 2: "nd", 3: "rd"}.get(number % 10, "th")
	return str(number) + ending


# --- Showing it ---

## The wipe is about to come, and the cameras are chosen meanwhile.
func _announce(item: Dictionary) -> void:
	_finish_planning()
	current = item
	state = State.COMING
	_wipe = 0.0
	var stand := _match._broadcast.place
	_planning = WorkerThreadPool.add_task(func() -> void:
		var angles := ReplayAngles.new(item["clip"], stand)
		var found: Array[ReplayAngles.Shot] = []
		if item["what"] == "goal":
			found = angles.goal(item["story"])
		else:
			var shot := angles.foul(item["story"])
			if shot:
				found.append(shot)
		shots = found)


func _finish_planning() -> void:
	if _planning >= 0:
		WorkerThreadPool.wait_for_task_completion(_planning)
		_planning = -1


## Swaps the recordings in the list for the smaller copies that are ready.
func _collect(all: bool) -> void:
	for job in _shrinking.duplicate():
		if all or WorkerThreadPool.is_task_completed(job["task"]):
			WorkerThreadPool.wait_for_task_completion(job["task"])
			var item: Dictionary = job["item"]
			item["clip"] = item["small"]
			item.erase("small")
			_shrinking.erase(job)


func _exit_tree() -> void:
	_finish_planning()
	_collect(true)


## The picture is covered: the live match stops here, and the arena goes back in time.
func _begin() -> void:
	var clip: ReplayClip = current["clip"]
	_finish_planning()
	if shots.is_empty():
		_leave_out("no camera could see it")
		stop()
		return
	clip.hold(_match)
	_match._spray.hide()
	_match._spray.speed_scale = 0.0
	_snow.show()
	_match._desk.show_replay(current["play"])
	_graphics.show_words(true)
	state = State.SHOWING
	_menu.hide()
	_start_shot(0)
	_draw(0.0)
	_camera.current = true


func _start_shot(number: int) -> void:
	shot_number = number
	time = shots[number].starts
	_snow.restart()
	_snow.emitting = false


## Moves the replay on. Returns false when the live match is back.
func _advance(delta: float) -> bool:
	var shot := shots[shot_number]
	pace = shot.pace_at(time)
	time += delta * pace
	if _wipe < 1.0:
		_wipe += delta / WIPE_TIME
		_graphics.wipe_to(_wipe)
	if time >= shot.ends:
		if shot_number + 1 < shots.size():
			_start_shot(shot_number + 1)
		else:
			time = shot.ends
	# The last wipe starts early enough to cover the picture when the replay is over.
	if shot_number == shots.size() - 1 and _wipe >= 1.0 and shot.ends - time <= WIPE_TIME * 0.5 * shot.pace_at(time):
		_wipe = 0.0
		_is_leaving = true
	if _is_leaving and _wipe >= 0.5:
		_put_back()
		state = State.LEAVING
		current = {}
		return false
	_draw(delta)
	return true


func _draw(delta: float) -> void:
	var shot := shots[shot_number]
	(current["clip"] as ReplayClip).show(_match, time, _snow)
	_snow.speed_scale = pace if delta > 0.0 else 0.0
	_camera.fov = shot.fov_at(time)
	_camera.look_at_from_position(shot.place_at(time), shot.aim_at(time))
	_camera.attributes = _focus if shot.is_close else null
	_focus.dof_blur_far_enabled = shot.is_close
	_focus.dof_blur_far_distance = shot.place_at(time).distance_to(shot.aim_at(time)) + 1.8


func _put_back() -> void:
	(current["clip"] as ReplayClip).let_go(_match)
	_is_leaving = false
	_snow.hide()
	_match._spray.show()
	_match._camera.current = true
	_graphics.show_words(false)
	_match._desk.end_replay()


# --- The list ---

func _add_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_menu = MenuButton.new()
	_menu.text = "Highlights"
	_menu.flat = false
	_menu.tooltip_text = "Watch a goal or a penalty of this match again"
	_menu.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_menu.offset_right = -16.0
	_menu.offset_bottom = -16.0
	_menu.hide()
	_menu.get_popup().index_pressed.connect(func(index: int) -> void: pick(kept.size() - 1 - index))
	layer.add_child(_menu)


## The newest is at the top.
func _fill_menu() -> void:
	var list := _menu.get_popup()
	list.clear()
	for i in range(kept.size() - 1, -1, -1):
		list.add_item(kept[i]["label"])


## What the recording and the list take up, in bytes.
func memory() -> Dictionary:
	var total := 0
	for item in kept:
		total += (item["clip"] as ReplayClip).bytes()
	return {"recording": recorder.bytes(), "list": total}
