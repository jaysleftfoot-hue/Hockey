# 3D match engine checks

Run from the Godot project root with Godot 4.8. Import the project in the editor first, or run `godot --headless --editor --import --path .`.

```sh
godot --headless --path . --script res://tests/engine_smoke.gd
godot --headless --path . --script res://tests/match_tests.gd -- camera
godot --headless --path . --script res://tests/match_tests.gd -- games
```

- `engine_smoke.gd`: three deterministic short matches, checks the score, shots, recorded plays, skating bounds, and players on ice or on the bench.
- `match_tests.gd -- camera`: camera cuts, motion and puck visibility at 1x, 2x and 8x.
- `match_tests.gd -- games`: 18 full-length match simulations. Allow several minutes.
- `replay_view_tests.gd`: replay behavior and camera checks.
- `line_tests.gd -- lines`: blue-line, offside and goal geometry checks.

Initial imported-project baseline: 18/18 short-match and 9/9 camera checks passed. The full-length suite exceeded a 150-second time limit and needs a longer run. Headless camera checks cover scene and camera logic, not rendered image quality or GPU performance.

The December 26 archive did not include `test_base.gd`; the restored helper supports the 3D match and simulation tests. The unrelated franchise suite still references additional missing helpers and is outside this baseline.
