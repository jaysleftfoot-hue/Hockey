extends SceneTree
## Shared helpers restored for the 3D match tests.
## Keep game code and the existing test assertions independent of these fixtures.
var _failures := 0
var _checks := 0

func _check(ok: bool, what: String) -> void:
	_checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_failures += 1

func _finish() -> void:
	print("%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)

func _new_league(seed_value := 1) -> League:
	var loader := LeagueLoader.new()
	var league := loader.load_pack(LeagueLoader.DEFAULT_PACK, seed_value)
	assert(league != null, loader.error)
	league.luck.seed = seed_value
	return league

func _copy(league: League) -> League:
	var copy := League.from_dict(league.to_dict().duplicate(true))
	copy.luck.seed = league.luck.seed
	copy.luck.state = league.luck.state
	return copy

func _state(league: League) -> String:
	return JSON.stringify(league.to_dict(), "", true, true)

func _watch(league: League, fixture: Fixture) -> GameResult:
	return league.play(fixture, true)
