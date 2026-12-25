---
name: path-matrix
description: >-
  Use before writing code for a new behaviour, parameter, result state, table column or guard; before
  opening a PR; and after every fix of a review finding. Lists every path that computes, shows, writes
  or restates the changed thing and closes each with code and a test, so review stops finding one
  missed path per round.
user-invocable: true
---

# Path Matrix

A change made on one path and missed on its siblings is the most common serious review finding:
the editor shows one number, the series another, the committed table a third and the speech a
fourth. This skill makes you list the siblings before anyone else does.

## When

- **Before code**, for any new behaviour, parameter, result state, column or guard. The matrix goes
  into the plan.
- **Before the PR**, as `pre-ship`'s sibling-paths table. The filled matrix goes into the PR's
  Coverage section.
- **After every review fix.** Reopen the rows of each function you touched, and of its siblings.

## Steps

1. Name the changed thing in one line: the parameter, constant, result key, state, column or text
   it is.
2. List its paths. Start from the families below, then grep the thing's code name **and** its
   shown name (the result key, the CSV header, the Russian label) for paths the list misses. The
   callers of the function you edited are only part of the answer: look for every other place that
   computes, shows, writes or restates it.
3. Fill one row per path. Use the columns that apply:

   | Path | Where (file:line) | Computes | Shows / writes | Boundary input (0, limit, unreachable pose, non-finite) | Committed output older than the change | Test |
   |---|---|---|---|---|---|---|

4. Every cell is closed with code and a test, or written under "Not covered" in the PR with the
   reason. An empty cell is not allowed.
5. When a reviewer reports one missing path, fill the whole family before fixing, and fix every
   failing row in the same round.

## Path families in this codebase

A starting list, checked against the code on 2026-12-25. Names are files and functions; grep them
rather than trusting the position. When you find a path that is not here, add it.

**Who solves the balance** (`Balance.solve` in `sim/balance.gd`)
- The editor: `sim/main.gd`, on every slider or mode change.
- The stability map and its chart: `sim/stability_map.gd`.
- The pose search: `sim/optimizer.gd`, driven by `sim/search_panel.gd`.
- The series: `Series.measure` in `sim/series.gd`, driven by `sim/ranking.gd`.
- The on-screen presentation: `sim/presentation.gd`, which also starts its own series.
- The tests call the solver directly, and `test_reference.py` recomputes it in SciPy from
  `build/cases.jsonl`, which `test_balance.gd` writes.

**Who builds a pose** (`Pose.new` in `sim/pose.gd`)
- The same callers as above, plus everything that reads a pose's fields: `sim/rig.gd` (the
  mannequin), `sim/pelvis.gd` (angles), `sim/flight.gd` (trajectories), `sim/sight.gd` (visibility).
- The body profile argument: the base body and two more profiles (`KG`, `HEIGHT`, `BREADTH`, `ARM`,
  `LEG` in `sim/pose.gd`). The editor and `Series` each hold their own `body` and scale the hand
  limit by `Pose.ARM` themselves.

**Constants with more than one copy**
- Weight: the solver scales its output by the profile's own weight (`p.kg*9.81` in
  `Balance.outputs`, masses in `Pose.KG`); `Balance.WEIGHT` is a fixed 75 kg weight that the tests
  use; `test_reference.py` has its own `75*9.81`.
- Friction 0.70 dry and 0.30 wet: `Series.MU`, and literals in `sim/main.gd`, `sim/presentation.gd` and the tests.
- The default hand limit of 350 N: literals in `sim/main.gd`, `sim/stability_map.gd`, `sim/presentation.gd` and the tests.
- Foot geometry: `Balance.corners` and the fractions inside `test_reference.py`.
- Limb lengths: `sim/pose.gd` and the expected values in `test_pose.gd`.

**Result states**
- `Balance.solve` returns `ok`, `edge`, `slip`, `both`, `error` or `invalid` (a pose with an `issue`).
- "Hands over the limit" is decided outside the solver, twice: `Series.measure` turns `ok` into
  `limit`, and the editor computes its own overload flag in `calculate` in `sim/main.gd`.
- `Series.measure` also returns `invalid` for poses the optimizer's `exclusion` rejects.
- Read by the editor's status panel, the map's colours, the optimizer's ordering, the series
  counters, and `REASONS`, which turns them into the Russian text written to CSV.
- That text is matched literally by `strength_report.py`.

**Tables** (`Series.save_csv`, `Series.save_summary`)
- Written from `sim/ranking.gd` (the export button), `test_profiles.gd` and `test_strength.gd`.
- Read by position, not by header: `strength_report.py` indexes columns and rows by number, and
  `strength_template.html` receives the reordered slice. Adding, removing or moving a column breaks
  them without an error in Godot.
- Copies committed under `build/` (`ranking.csv`, `men.csv`, `women.csv`, the trial files,
  `series.csv`, `strength.csv`, `strength.html`) are past outputs and need regenerating.

**Ways to start the application** (`sim/main.gd`)
- The editor by default; `--show` starts the presentation; `--shots`, `--check`, `--ranking-shots`,
  `--paper-shots` and `--search-shot` drive it and save screenshots; tests instantiate
  `main.tscn` themselves; `capture_talk.gd` and `capture_flight.gd` record frames; the exported
  `build/Birch.exe` runs the same scene from a packed copy.
- Panels opened by keys: search, ranking, pelvis, sight, flight, paper lab, presentation. The
  ranking's replay pushes a stored pose back into the editor through `apply`.

**Where a model number is restated by hand**
- `README.md` (worked examples and the speaker's cheat sheet), `presentation/Speech.md`,
  `presentation/Speech.html`, `presentation/Birch-Speech.pptx`, the `CUES` texts and the scene
  parameters in `sim/presentation.gd`.
- `PLAN.md` and `TECH.md` describe intent; a line there that states current behaviour is a claim too.

**Paper lab** (`sim/paper_model.gd`)
- The model, the bench that draws it (`sim/bench.gd`), the lab panel (`sim/paper_lab.gd`), the
  presentation's paper scenes and `test_paper.gd`.
