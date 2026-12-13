# Research: which test framework for test-first GDScript on Godot 4.8

Ticket: #8 (part of the wayfinder map, #1). Researched 2026-12-13 against the GUT and gdUnit4 repos, release notes, compatibility tables and docs, and a headless check with the local `godot` 4.8.stable.official.6b1d9928d.

**Question.** Which unit-testing framework fits test-first GDScript on Godot 4.8, GUT or gdUnit4? The criteria are Godot 4.8 compatibility, headless CLI runs for agents and CI, scene and node testing, mocking, and maintenance status. The answer should also say how to run tests from the command line.

## Recommendation

Use **gdUnit4**, pinned to the **v6.2.3** release tag, and run it with `addons/gdUnit4/runtest.sh --headless --ignoreHeadlessMode -a res://test -c`. Move to **v7.0.0** once it is released, because that line officially targets Godot 4.7 and 4.8.

The deciding factor is how each framework reports a broken run, since that is what an agent working test-first sees. In the local runs:

- **A test file that does not parse.** gdUnit4 exits **105**. GUT drops the file without failing the run, prints "All tests passed" and exits **0**. A new red test with a typo therefore reads as green.
- **A project that has not been imported.** GUT exits **0** after an error; it calls `quit(0)` on purpose [14]. gdUnit4 exits non-zero.
- **GUT's documented `-d` flag** opened Godot's interactive `debug>` prompt when stdin was attached, and the run waited there until the timeout. gdUnit4's `runtest.sh` already passes `--remote-debug` so that this cannot happen [6].

On the other criteria gdUnit4 is level with GUT or ahead. Its scene runner covers the node and scene testing we need. Its mocks, spies and argument matchers are first-class. It is much more actively maintained, has a first-party GitHub Action for CI, and its master branch already runs CI against 4.8 release candidates.

**Caveat.** Neither framework officially lists Godot **4.8-stable** yet, which was released on 2026-12-10, three days before this research [18]. Both passed on 4.8.stable in the local check (see the appendix). This is observed behaviour, not a support promise.

## Comparison

| Criterion | gdUnit4 | GUT |
|---|---|---|
| **Godot 4.8 compatibility (official)** | Table: v6.2.x covers 4.5–4.7.1. Master (v7.0.0, unreleased) covers "v4.7, v4.7.1, v4.8.dev7" [1]. Master CI runs **4.8-rc2** [3]. Master dropped support below 4.7 [4]. | Table: 9.7.1 (`godot_4_7` branch) covers 4.7.x, and `main` covers 4.6.x [11]. There is no 4.8 branch. 9.7.0 needed "Compatibility changes for Godot 4.7" that broke doubles [12]. |
| **Godot 4.8 compatibility (observed)** | v6.2.3 and master: all tests green on 4.8.stable, headless. | 9.7.1: all tests green on 4.8.stable, headless. |
| **Headless CLI** | `runtest.sh` / `runtest.cmd`, with `GODOT_BIN` or `--godot_binary` [5][6]. By default it refuses to run headless (exit 103) unless you pass `--ignoreHeadlessMode` [7]. | `godot -s addons/gut/gut_cmdln.gd -gdir=… -gexit` [13]. `.gutconfig.json` is supported. |
| **Exit codes** | 0 pass, 100 failures, 101 warnings, 103 headless refused, 104 Godot version unsupported, 105 script errors detected [5][7]. | 0 pass, 1 any failure; pending tests do not count [13]. **Also 0** when a test script fails to parse or the project is not imported (observed; [14]). |
| **Reports** | HTML and JUnit XML in `res://reports/` by default (`-rd`, `-rc`) [5]. | JUnit XML with `-gjunit_xml_file` [13]. |
| **Fail-fast default** | Stops at the first failure unless `-c` is passed [5]. | Runs everything. |
| **Scene / node testing** | `scene_runner("res://x.tscn")` gives frame simulation (`simulate_frames`), mouse, key and touch input simulation, signal awaiting and accessors [9]. Nodes are auto-freed and orphan nodes are detected [2]. | `add_child_autofree`, `wait_frames` and `wait_physics_frames` [17], `watch_signals` and signal asserts, `InputSender` for input [16], and orphan asserts [12]. |
| **Mocking** | `mock(Class)` and `spy(instance)`, `verify(m).method(args)`, `do_return(x).on(m).method()`, argument matchers [8]. | Doubles, partial doubles, stubs and spies (`double`, `partial_double`, `stub(...).to_return`, `assert_called`) [15]. Since 9.7.0, doubles return a type-default value instead of `null` [12]. |
| **CI integration** | First-party `godot-gdunit-labs/gdUnit4-action` [10]. | No first-party action; you call the CLI yourself. |
| **Maintenance (last 6 months, default branch)** | About 100 commits from 6 authors. Releases v6.2.0 (Jul), v6.2.1 (Aug), v6.2.2 (Oct) and v6.2.3 (Nov 2026) [2]. Moved to the `godot-gdunit-labs` org. 3 open PRs. | 7 commits from 3 authors; last commit on `main` was 2026-08-18. Last release was 9.7.1 (2026-07-10) [12]. 84 open issues and 11 open PRs. |
| **Licence** | MIT. | MIT (`addons/gut/LICENSE.md`). |

## Details

### Godot 4.8 compatibility

- **gdUnit4.**
  - The README table lists v6.2.x for 4.5 through 4.7.1, and master (v7.0.0) for "v4.7, v4.7.1, v4.8.dev7" [1].
  - PR #1564 (2026-12-09) moved the master PR-CI matrix to `4.8-rc2` [3]. The v6.2.x branch CI stops at 4.7.1.
  - v6.2.3's `plugin.gd` only enforces a *minimum* Godot version of 4.5. It refused nothing on 4.8.stable, and its exit code 104 (version unsupported) never fired.
- **GUT.**
  - The README maps 9.7.1 to 4.7.x on a dedicated `godot_4_7` branch, while `main` is still on 4.6.x [11].
  - Each Godot minor has needed its own branch and release. 9.7.0 had breaking changes to doubles, caused by Godot 4.7's stricter return-type checks [12].
  - There is no `godot_4_8` branch, and nothing has been committed since 2026-08-18. Expect a lag after each Godot minor.

### Headless runs for agents and CI

- **gdUnit4's headless guard.**
  - The CI runner checks `DisplayServer.get_name() == "headless"` and exits 103 with this message: "Godot 'InputEvents' are not transported by the Godot engine in headless mode" [7].
  - `--ignoreHeadlessMode` turns the guard off.
  - In the local check, a scene-runner mouse click (`simulate_mouse_button_pressed`) still reached `_unhandled_input` headless with that flag set. That is one data point, not a guarantee.
  - The official CI action runs under `xvfb-run` by default. Its `headless` input "requires GdUnit4 v7 or newer (v6 needs "--ignoreHeadlessMode")" [10], so the guard appears to be relaxed in v7.
  - For our agents on v6.2.3, `--headless --ignoreHeadlessMode` is the practical choice.
- **GUT and input.**
  - With `InputSender.new(Input)`, which goes through the global Input singleton, 0 clicks arrived headless.
  - With `InputSender.new(node)`, which delivers to the node directly, the click arrived [16].
- **The false-green paths in GUT.**
  - `_parse_script` in `test_collector.gd` loads each test script. If the result does not inherit from `GutTest`, which includes a script that failed to load, it returns `[]` and logs nothing more [14]. The default `failure_error_types` (`engine`, `gut`, `push_error`) applies only to errors raised *during* a test, so it does not catch this.
  - `gut_cmdln.gd` calls `quit(0)` when GUT's class_names have not been imported [14].
  - If GUT were chosen anyway, a wrapper would have to fail the run when it sees `SCRIPT ERROR` or `Failed to load script` in the output.

### Scene / node testing and mocking

Both frameworks cover what an RTS needs: instancing `.tscn` scenes, stepping frames, awaiting signals, and doubling collaborators. Neither is missing a capability we would rely on.

- gdUnit4's `scene_runner` bundles scene lifetime, frame stepping and input in one object [9].
- GUT spreads the same jobs across `add_child_autofree`, `wait_*` and `InputSender` [16][17].
- gdUnit4's mocking reads as `verify(mock).method(args)` [8]. GUT's reads as `assert_called(double, "method", [args])` [15].

## How to run tests from the command line

### gdUnit4 (recommended)

```bash
# one-time, after cloning or adding files: build the class_name cache
godot --headless --path . --import

# run from the project root (runtest.sh uses --path .)
export GODOT_BIN="$(command -v godot)"          # must be a full path; the script checks it with -f / -x
./addons/gdUnit4/runtest.sh --headless --ignoreHeadlessMode -a res://test -c
# a single suite or test:
./addons/gdUnit4/runtest.sh --headless --ignoreHeadlessMode -a res://test/foo_test.gd -c
#   -i ClassATest:test_abc   ignore a suite or test
#   -rd <dir>                report directory (default res://reports/)
# exit: 0 pass | 100 failures | 101 warnings | 103 headless refused | 105 script errors
```

- The plugin did not need to be enabled in `project.godot` for CLI runs.
- On Windows, use `addons\gdUnit4\runtest.cmd`.
- For GitHub Actions, use `godot-gdunit-labs/gdUnit4-action` [10].
- Add `reports/` to `.gitignore`.

### GUT (for reference)

```bash
godot --headless --path . --import
godot --headless -s --path "$PWD" addons/gut/gut_cmdln.gd -gdir=res://test -gexit -gjunit_xml_file=res://junit.xml
# exit: 0 pass | 1 failure. Leave out -d, or add `--remote-debug tcp://127.0.0.1:0 </dev/null`, so it cannot hang at debug>
```

## Sources

1. gdUnit4 README, "Compatibility Overview" table (master): https://github.com/godot-gdunit-labs/gdUnit4#readme
2. gdUnit4 releases v6.2.0–v6.2.3 (notes: orphan detection overhaul, mock/spy fixes, 4.7 fixes): https://github.com/godot-gdunit-labs/gdUnit4/releases
3. gdUnit4 PR #1564, "Updating the Godot versions of the CI matrix" (`4.8-rc1` → `4.8-rc2`): https://github.com/godot-gdunit-labs/gdUnit4/pull/1564
4. gdUnit4 #1354, "Bumping master to v7.0.0 and dropping support for Godot below 4.7": https://github.com/godot-gdunit-labs/gdUnit4/issues/1354
5. gdUnit4 docs, "Command Line Tool" (options, exit codes, reports): https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/cmd/
6. gdUnit4 `runtest.sh` at v6.2.3 (`GODOT_BIN` / `--godot_binary`, `--remote-debug tcp://127.0.0.1:0`): https://github.com/godot-gdunit-labs/gdUnit4/blob/v6.2.3/addons/gdUnit4/runtest.sh
7. gdUnit4 `GdUnitTestCIRunner.gd` (headless check, `--ignoreHeadlessMode`) and `GdUnitTestSessionRunner.gd` (`RETURN_*` exit codes 0/100/101/103/104/105) at v6.2.3: https://github.com/godot-gdunit-labs/gdUnit4/tree/v6.2.3/addons/gdUnit4/src/core/runners
8. gdUnit4 docs, Mock and Spy: https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/mock/ and https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/spy/
9. gdUnit4 docs, Scene Runner: https://godot-gdunit-labs.github.io/gdUnit4/latest/advanced_testing/sceneRunner/
10. gdUnit4-action (GitHub Action): https://github.com/godot-gdunit-labs/gdUnit4-action
11. GUT README, "Version Links" table: https://github.com/bitwes/Gut#readme
12. GUT releases 9.6.1, 9.7.0 (Godot 4.7 breaking change to doubles) and 9.7.1: https://github.com/bitwes/Gut/releases
13. GUT docs, Command Line (options, `-gexit`, JUnit XML, exit codes 0/1): https://gut.readthedocs.io/en/latest/Command-Line.html
14. GUT source at v9.7.1: `addons/gut/test_collector.gd` `_parse_script` (lines 72–85) and `addons/gut/gut_cmdln.gd` (lines 16–17, `quit(0)` when class_names are not imported): https://github.com/bitwes/Gut/tree/v9.7.1/addons/gut
15. GUT docs, Doubles / Partial Doubles / Stubbing / Spies: https://gut.readthedocs.io/en/latest/Doubles.html, https://gut.readthedocs.io/en/latest/Partial-Doubles.html, https://gut.readthedocs.io/en/latest/Stubbing.html, https://gut.readthedocs.io/en/latest/Spies.html
16. GUT docs, Mocking Input (`InputSender`): https://gut.readthedocs.io/en/latest/Mocking-Input.html
17. GUT docs, Awaiting (`wait_frames`, `wait_physics_frames`, `wait_for_signal`): https://gut.readthedocs.io/en/latest/Awaiting.html
18. Godot 4.8-stable release (published 2026-12-10): https://github.com/godotengine/godot/releases/tag/4.8-stable
19. Maintenance counts: GitHub REST API, `repos/{owner}/{repo}/commits?since=2026-06-13`, `/pulls?state=open` and repo metadata, queried 2026-12-13.

## Appendix: headless check (Godot 4.8.stable)

This was done in a scratch project outside the repo; no Godot project was added here. The fixture was:

- `Wallet` (a RefCounted class with `earn` / `spend`)
- `Harvester` (a Node3D scene that moves in `_process`, calls `wallet.earn` on `unload()` and emits `delivered(amount)`)
- `Clicker` (a Node scene that counts left clicks in `_unhandled_input`)

Each framework had equivalent tests: a plain assert, a mock or double with call verification, a stubbed return, a signal assert, frame stepping on an instanced `.tscn`, a mouse click, and one deliberate failure.

The project was imported with `godot --headless --path . --import` before every run except the two "fresh checkout" rows.

| Run | Exit | Result |
|---|---|---|
| gdUnit4 v6.2.3, `--headless` without `--ignoreHeadlessMode` | 103 | "Headless mode is not supported!" |
| gdUnit4 v6.2.3, `--headless --ignoreHeadlessMode -c`, with one deliberate failure | 100 | 5 passed, 1 failed; HTML and XML reports written |
| gdUnit4 v6.2.3, same, deliberate failure removed, plus the mouse-click test | 0 | 6/6 passed, including `simulate_mouse_button_pressed` |
| gdUnit4 v6.2.3, plus a test suite with a parse error | 105 | Parse error reported with file and line |
| gdUnit4 master (v7.0.0-dev), same suite | 0 | 6/6 passed |
| gdUnit4 v6.2.3, fresh checkout (no `.godot/`, no import) | 1 | Parse errors (`GdUnitTestCIRunner` not found), so the failure is visible |
| GUT 9.7.1, `-d … -gexit`, with one deliberate failure | 1 | 4/5 passed |
| GUT 9.7.1, deliberate failure removed, `-gjunit_xml_file` | 0 | 4/4 passed; JUnit XML written |
| GUT 9.7.1, with a test script that has a parse error, without `-d` | **0** | "SCRIPT ERROR … Failed to load script", then "4/4 passed", "All tests passed!" |
| GUT 9.7.1, same, with `-d` and stdin attached | hang | Stopped at Godot's `debug>` prompt until killed |
| GUT 9.7.1, same, `-d --remote-debug tcp://127.0.0.1:0 </dev/null` | **0** | Same false green, no hang |
| GUT 9.7.1, `InputSender.new(Input)` click | 1 | 0 clicks received headless |
| GUT 9.7.1, `InputSender.new(node)` click | 0 | Passed |
| GUT 9.7.1, fresh checkout (no `.godot/`, no import) | **0** | "ERROR: Some GUT class_names have not been imported", and no tests ran |
