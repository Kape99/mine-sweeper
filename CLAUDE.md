# CLAUDE.md

Godot 4.7 mobile minesweeper (GDScript). Engine available locally as `godot` (4.7.2).

## Verification

| Purpose | Command | Typical time |
|---|---|---|
| Run all tests before trusting a change (imports first — required for `class_name` resolution) | `./Scripts/Tests/run_tests.sh` (globs `Scenes/Tests/test_*.tscn`, 60 s/suite timeout, non-zero exit on any failure) | ~21 s (20 suites) |
| Run one test suite for focused debugging | `godot --headless --path . Scenes/Tests/test_<name>.tscn` (exit 0 = pass, prints PASS/FAIL per assertion) | < 1 s |
| Smoke boot the real game (catches autoload/compile errors that only surface at startup) | `godot --headless --path . --quit-after 10` | ~1 s |
| Rebuild class/import cache | `godot --headless --path . --import` | ~3 s |

Notes:

- Per-script checks (`godot --check-only --script ...`) do **not** work here: they cannot resolve autoload identifiers (`GlobalState`, `Settings`). Use the full suite instead.
- No linter/formatter is installed (no `gdlint`/`gdformat`). CI runs the full suite as a mandatory gate: every workflow (pages, android-apk, android-release) has a `test` job and the build/deploy jobs use `needs: test`.
- Perf scenes (`Scenes/Tests/perf_*.tscn`) are benchmarks, not pass/fail suites; `run_tests.sh` excludes them.

Cannot be verified from the command line: touch input feel, camera pinch-zoom, visual layout on real devices, the Talo leaderboard round-trip (network).

Never edit or commit `upload.keystore` (signing key). Never edit: `.godot/` (generated cache), `addons/talo/` (vendored plugin), `Asset/**` binary resources, `*.uid` files (engine-managed).

Stack skill to load: none
