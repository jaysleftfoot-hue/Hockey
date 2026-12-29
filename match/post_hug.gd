class_name PostHug
extends RefCounted
## Shows a goalie closing the short side: standing against the post, and down with one pad along the ice. ReadingPlay
## decides when and which. The two clips come from tools/players/posts.py, which says what is where in them.

## Seconds in the clips: he stands until STAND, is down at DOWN, stays there until LOW, and is up again at UP.
const STAND := 1.6
const DOWN := 1.94
const LOW := 3.54
const UP := 4.0
## How far his near skate is from the middle of the figure on the model, and how much of that is the skate itself, in metres.
const REACH := 0.62
const SKATE := 0.14
## How far his head is turned towards the post in the clips, in radians.
const LOOK := 0.698
## How long it takes to get to the post and away from it, in seconds.
const FADE := 0.28

## How much of him is at the post, from 0 to 1.
var share := 0.0
## The post he is at: 1 for the one on his left and -1 for the right.
var side := 1

var _time := 0.0
var _clip: AnimationNodeAnimation


## Adds the clips to a goalie's animations, over everything so far.
func add_to(graph: AnimationNodeBlendTree, below: String) -> String:
	_clip = AnimationNodeAnimation.new()
	_clip.animation = "post_left"
	graph.add_node("post_clip", _clip)
	graph.add_node("post_time", AnimationNodeTimeSeek.new())
	graph.connect_node("post_time", 0, "post_clip")
	graph.add_node("post", AnimationNodeBlend2.new())
	graph.connect_node("post", 0, below)
	graph.connect_node("post", 1, "post_time")
	return "post"


## `post` is where he should be, or 0 for neither, and `is_low` whether he goes down there.
func advance(tree: AnimationTree, post: int, is_low: bool, time: float) -> void:
	if post != 0 and post == side or (post != 0 and share == 0.0):
		if share == 0.0:
			side = post
			_clip.animation = "post_left" if side > 0 else "post_right"
			_time = STAND if is_low else 0.0
		share = move_toward(share, 1.0, time / FADE)
	elif share > 0.0:
		# He gets up before he leaves.
		is_low = false
		share = move_toward(share, 0.0, time / FADE * (0.35 if _is_down() else 1.0))
	if share > 0.0:
		_play(is_low, time)
		tree.set("parameters/post_time/seek_request", _time)
	tree.set("parameters/post/blend_amount", smoothstep(0.0, 1.0, share))


func _is_down() -> bool:
	return _time > (STAND + DOWN) * 0.5 and _time < (LOW + UP) * 0.5


func _play(is_low: bool, time: float) -> void:
	var before := _time
	_time += time
	if is_low:
		if before < STAND or before > LOW:
			_time = STAND
		elif _time >= LOW:
			_time = DOWN + fmod(_time - DOWN, LOW - DOWN)
	elif before >= STAND and before < DOWN:
		# He changes his mind on the way down.
		_time = UP - (UP - LOW) * (before - STAND) / (DOWN - STAND)
	elif before >= DOWN and before < LOW:
		_time = LOW
	elif _time >= UP:
		_time = 0.0
	elif before < STAND and _time >= STAND:
		_time -= STAND


## How far to move him away from the post, in metres, so that the skate of someone his size touches it.
func room(shape: BodyShape) -> float:
	return (((REACH - SKATE) * shape.legs + SKATE) * shape.even - REACH) * share


## How far to move him out from the goal line, in metres, so that a tall goalie's back is clear of the crossbar.
func ahead(shape: BodyShape) -> float:
	return maxf(shape.even - 1.0, 0.0) * 0.75 * share


## How far his head is turned by the clips.
func turned() -> float:
	return LOOK * side * share
