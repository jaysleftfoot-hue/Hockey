class_name OfficialCrew
extends Node3D
## The two referees and two linesmen on the ice in a watched game: Officials decides where they go, and an OfficialFigure
## shows each of them. Hide this node to have a match without them.

var officials := Officials.new()
var figures: Array[OfficialFigure] = []


## `game` tells one match from another, so that each has a crew of its own.
func setup(sim: MatchDirector, game: String, prints: JerseyPrints) -> void:
	officials.place(sim)
	for official in officials.crew:
		var figure := OfficialFigure.new()
		figure.dress(official.is_referee, figures.size(), game, prints)
		add_child(figure)
		figures.append(figure)


## Call after every step of the game.
func step(sim: MatchDirector) -> void:
	officials.step(sim)


## Puts them in place at once, after skipping ahead.
func place(sim: MatchDirector) -> void:
	officials.place(sim)


## Call every frame, `ahead` seconds into the last step.
func show_crew(sim: MatchDirector, ahead: float, delta: float, rate: float) -> void:
	if not visible:
		return
	for i in figures.size():
		var official := officials.crew[i]
		figures[i].show_official(official, sim, official == officials.dropper, ahead, delta, rate)


## The players' figures and these together, for a camera that looks for a clear view.
func along_with(players: Dictionary) -> Dictionary:
	if not visible:
		return players
	var everyone := players.duplicate()
	for i in figures.size():
		everyone[-1 - i] = figures[i]
	return everyone


# --- For replays ---

## Where everyone is and what he's doing after this step. Keep one of these for each step to show it again.
func record() -> Array:
	return officials.record()


## Shows a recorded step instead of the present one. Before a replay, keep a record() to go back to the match with.
func show_recorded(step_record: Array, sim: MatchDirector, ahead: float, delta: float, rate: float) -> void:
	officials.restore(step_record)
	show_crew(sim, ahead, delta, rate)
