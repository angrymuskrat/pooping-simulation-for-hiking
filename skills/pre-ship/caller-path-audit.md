## Pass 5 — Cross-File / Cross-Caller Audit

The largest source of multi-round reviews on small diffs is: **you changed X, but Y calls X a way you did not audit.**

For each function whose signature, returned dictionary or behaviour changed:
1. `rg` every caller across the repository: `sim/`, the root `test_*.gd` and `capture_*.gd` scripts, and the Python files.
2. For each call site, write down the file:line and one of:
   - "Still works because `<reason>`" — name the reason concretely (the call site never passes the new edge input; the new behaviour is a strict superset; etc.).
   - "Breaks because `<reason>`" — name the broken assumption and fix or queue a fix.

GDScript here is mostly untyped: a renamed dictionary key, a reordered array or a changed positional argument is not reported until that line runs. A caller you did not run is a caller you did not check.

**Also audit sibling branches of the modified function itself.** If your edit changed the branch for one mode, enumerate the other modes and the hands-off branch in the same function and audit them against the Pass 1 input-shape table. The edit drew your attention; the lines you didn't touch escaped it.

### Sibling paths (forced table)

The caller grep finds who calls the function you changed. It does not find the other code that computes, shows, writes or restates the same thing: the map beside the editor, the series beside the search, the CSV beside the screen, the SciPy reference beside the solver, the speech beside the table. Those are where "fixed here, not there" review rounds come from. For every behaviour, parameter, constant, state or column the diff adds or changes, list those paths with the `path-matrix` skill (grep the code name and the shown name: result key, CSV header, label text) and fill one row per path:

| Path | Where (file:line) | Applies the change? | Test |
|---|---|---|---|

Close every row with code and a test, or move it to the Pass 12 Not-probed list with the reason. A blank cell voids READY.

### Consumers of a changed shape (mandatory)

For each shape that changed — a result dictionary, a pose field, the pose vector `[yaw, height, lean, shift]`, a row array, a CSV column list:
1. `rg` every consumer: panels, the series, tests, capture scripts, `strength_report.py`, `strength_template.html`.
2. For each, check that it still reads the right position or key.

Two consumers need special care because they read by position and fail silently or late:
- `strength_report.py` indexes CSV rows and columns by number and compares result text literally. A new, removed or moved column in `Series.save_csv` or `Series.save_summary` shifts every index after it.
- `test_reference.py` unpacks each line of `build/cases.jsonl` positionally and carries its own copies of the weight and the foot geometry. A change to what `test_balance.gd` writes, or to those constants in `sim/balance.gd`, must be mirrored there.

If you find yourself thinking "that consumer is out of scope" — it is in scope. The audit is on the FILE AS IT STANDS, not the diff alone.

**Do NOT pattern-match the change shape.** ("I changed one default, let me search for other identical defaults.") Trace by data flow or call graph, not by syntactic match.

### Files the diff writes or reads

For every `FileAccess.open`, `save_png`, `DirAccess` call and Python file operation in the diff:
- Where does the path point when run from `--path sim` with a script outside it (`res://../build/...`), from the editor, and from the exported build, where `res://` is a packed read-only copy?
- Is the failure handled? `FileAccess.open` returns `null` on failure; the existing writers return `false` and the caller reports it.
- Is the file tracked? `build/` is ignored, yet some tables in it are committed; a regenerated tracked file shows up in `git status` and belongs to the diff's claims.

### Language gotchas to probe

- GDScript: integer division (`current/5`) and `%` on negatives; `int` versus `float` keys and comparisons (`slope in TEST` with a float slope); `Array` and `Dictionary` are passed by reference, so a stored result that is later edited changes the cache too — `duplicate()` where a copy is meant; `x if x else default` replaces a legitimate `0`; `Dictionary.get(key)` returns `null` for a missing key while `dict.key` raises; angles in degrees on sliders and radians in trigonometry; `is_finite()` before a number reaches the screen or a table.
- Python: `x or default` replaces a legitimate `0` or `""`; `float("")` raises on an empty CSV cell; the files are read as `utf-8-sig` with `;` as the separator.
- CSV: Godot writes numbers with `str()`, so the decimal separator is a dot while the UI text uses a comma.
