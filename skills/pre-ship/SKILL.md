---
name: pre-ship
description: >-
  Use before committing, marking a change done, or opening a PR: an adversarial self-audit of your own
  diff that catches the obvious-in-hindsight bugs a reviewer would find (input shapes, callers and
  sibling branches, sibling paths, caches and recalculation order, real runs, naming, peer conventions,
  comment quality, claims vs code) and states what was and was not probed.
user-invocable: true
---

# Pre-Ship — Adversarial Self-Audit

A ritual to run before shipping a diff. Twelve passes. Each pass produces a written artifact in the chat. End with an explicit probed-vs-not-probed declaration and a Coverage block for the PR description.

The "reviewer finds 3 obvious bugs on a 50-line diff" failure mode happens because:
- I never enumerated the inputs — I tested the default pose and missed slope 0, the mirrored yaw, the unreachable arm, the zero limit.
- I never traced the callers — I changed a function and didn't check who calls it differently.
- I never asked "where would a reviewer find the bug here?"
- I focused on the lines I touched and never asked what the surrounding function looks like *after* my edit.
- I changed the model on one path (the editor) and never listed the other paths that compute, show or write the same thing — the map, the search, the series, the presentation, the CSV, the Python report — so review found them one per round.
- I changed a number the model produces and left its hand-typed copies in the README, the speech and the committed tables.
- I cached a result and left an input out of the cache key.
- I checked in headless mode only, and the window, the exported build or the SciPy reference disagreed.
- I added a unit (a panel, a model file, a test) and never compared it against the peers of its own kind.
- I wrote a comment that restated the code, or pointed at a plan or a chat that the next reader cannot open.

These passes force each question. Token-conciseness does NOT apply to verification rigor; produce the full artifacts even if they are longer than usual.

**Probe the file as it stands after the edit, not the diff.** Sibling branches of a modified function and the order of recalculation around your edit are inside the surface to probe, even if you didn't touch those lines.

## Scope

Run on the actual diff:
- `git diff --cached` for staged changes, or
- `git diff <base>...HEAD` for a PR branch, plus `git status` for uncommitted work.

Enumerate the modified surface:
1. Every function modified (declaration or body).
2. Every function whose signature or returned dictionary changed.
3. Every constant, result state, CSV column or command-line flag that changed.
4. Every file written or read inside the diff.

Refuse to proceed if the diff is empty or the modified surface is unclear — ask for clarification instead.

**Large diffs.** Past roughly 1000 changed lines or 15 files, run the passes per area (model, panels, series and tables, presentation, docs) rather than once over everything. Subagents may build the per-area inventories; open every `file:line` they cite before it goes into a verdict.

## Pass 1 — Input-Shape Table

For each modified function, write a table covering **every branch in the function as it stands**, not just the branch your diff edited.

| Input | Branch taken | Verified by |
|---|---|---|

Rows to enumerate at minimum (skip rows that don't apply to the function's signature):
- slope `0`, the largest slope a slider or series reaches, and a value past it (the optimizer probes outside the sliders);
- yaw `0`, `90`, `180`, `360`, and the mirrored pair `yaw` / `360 - yaw`;
- each of the four modes, with hands on and off;
- dry and wet friction, and the exact boundary where `tan(slope)` equals the friction;
- hand limit `0`, the smallest and largest slider values, and an effort exactly equal to the limit;
- each body profile, including the base one;
- a pose with an `issue` (unreachable arm, a limb through the ground);
- a solver result in every state it can return, including `error` and `invalid`;
- a non-finite number, an empty array, a missing dictionary key (`r.get("effort")` versus `r.effort`);
- for series and tables: an unfinished run, a run with `errors`, a path that cannot be written.

If a cell would say "I don't know which branch this takes": that's a bug suspect. Resolve it before the pass ends — either write a test that pins the branch, or read the called code until you can predict it.

## Pass 2 — Reviewer Pre-Mortem

Force a specific guess: **"If a reviewer finds a bug here, it's at `<file>:<line>` when the input is `<X>`, because the code does `<Y>` instead of `<Z>`."**

- If you can't produce a specific guess → you haven't probed enough → return to Pass 1.
- If you produce a guess → either fix the bug now, or write down concretely why the guess is wrong.

A pre-mortem that says "somewhere in the solver" does not count. Specific line + specific input + specific wrong behaviour.

Produce at least one pre-mortem. Two or three is better; each one is a free lead.

## Pass 3 — The Annoying Test

After writing the tests you had in mind for the change, write ONE more — the test you are reluctant to write. Reluctance is the signal; it means you have been avoiding a case. Common shapes the annoying test takes:
- the exact boundary (effort equal to the limit, slope equal to the friction angle);
- the path nobody is expected to run (hands off on a support mode, a flag combined with another flag);
- the same input through two paths that must agree (the editor and the series, Godot and SciPy);
- input that violates an implicit assumption the code relies on;
- the case the previous version of this code handled but the new version forgot.

If you genuinely cannot invent an annoying test, say so out loud and explain why. Do not fake one — a faked annoying test pollutes the suite.

## Pass 4 — Caches and Recalculation Order

There are no concurrent writers here; the equivalent trap is a value computed once and reused after its inputs changed. For every cache, memo, stored result or deferred fill the diff adds or touches, write down:

1. **What is stored and under which key** — `file:line`.
2. **Every input the stored value depends on.** Mode, pose vector, slope, yaw, friction, hands on or off, hand limit, body profile, the series stage.
3. **Whether each input is in the key.** An input that is not in the key must be provably constant for the cache's lifetime, or the value must be invariant to it. Name the reason. `test_strength.gd` shows the legitimate shape: it caches the minimum support force, which does not depend on the limit, and recomputes the pass/fail decision from it.
4. **When the cache is cleared**, and what the screen shows between the input change and the refill.

Also list every place where the diff changes the **order** of updates after a slider, key or mode change: which result is fresh and which is from the previous frame when the next reader runs.

If the diff adds no stored value and changes no update order, say so in one line.

## Pass 5 — Cross-File / Cross-Caller Audit

**Required:** read and execute [caller and path audit](caller-path-audit.md) in full. It covers callers, sibling branches, sibling paths, consumers of changed shapes and written files; none is optional.

## Pass 6 — Naming-Smell Sweep

**Goal:** prevent the next reader from mistaking a load-bearing distinction for copy-paste, and prevent yourself from shipping actual copy-paste.

Scan every newly introduced or renamed identifier in the diff (variable, function, constant, file) for ordinal / duplicate / copy-paste naming patterns:

- **Numeric suffix:** `pose2`, `result3`.
- **Generic qualifier suffix:** `fooNew`, `fooOld`, `fooCopy`, `fooTemp`, `fooFinal`, `solve_v2`.
- **Two identifiers in the same scope** whose names differ only by a digit, by `new` / `old`, by a tense, or by another trivial qualifier.

Every hit demands a written verdict, exactly one of:

1. **"It's a real duplicate — collapse it."** The second instance has no distinct role. Reuse the value or fold the logic together.
2. **"It carries a distinct semantic role — rename it."** State the role in one short phrase ("the pose mirrored across the slope", "the result with hands disabled"). Rename to reflect the role, never the ordinal position.
3. **"Same concept, different scope — reuse the name within that scope."** Verify the language actually creates a scope there. Extract a function if needed; do not overwrite a value its caller still needs.

Single-letter and very short names are this codebase's existing style inside small functions (`p`, `r`, `v`, `mu`); they are not a smell by themselves. A new short name that collides with an existing one of a different meaning in the same file is.

If the diff has zero such identifiers, state "No naming smells in the diff" and move on. Do not invent smells.

## Pass 7 — Convention & Peer-Conformance

The passes above catch code that is *wrong*. This pass catches code that *works but doesn't belong*.

**Trigger:** the diff introduces a NEW unit, or MOVES / renames an existing one, where the unit belongs to a category that already has members — a model file (`pose.gd`, `balance.gd`, `flight.gd`), a panel (`search_panel.gd`, `sight_panel.gd`, `flight_panel.gd`), a headless test (`test_*.gd`), a capture script, a Python check. If the diff only edits the *body* of an existing unit, state "No new or moved units — peer-conformance N/A" and skip the pass.

For each new or moved unit, first **find its peers** and cite 2–3 by `file:line`. Then fill the table — **every axis, not just the one your change touched**:

| Axis | How the peers do it (cite 2–3) | How my unit does it | Same? |
|---|---|---|---|
| **Name** — named for what concept? | | | |
| **Location** — which directory, beside what? | | | |
| **Base type and lifetime** — `RefCounted` model, `Control` panel, `SceneTree` test; created once or per use? | | | |
| **Wiring** — preloaded and created where; opened by which key or flag? | | | |
| **Dependency direction** — model files do not reach into panels; who may read it? | | | |
| **For a test** — counts errors, prints a summary, ends with `quit(1 if errors else 0)`, is listed in the README command block? | | | |

Every **✗ Same?** row demands a written verdict, exactly one of:
1. **"Deviation is a defect — conform."** Bring the unit into line with its peers and note the edit (it becomes mid-audit surface — see the re-run rule).
2. **"Deviation is justified — name the reason"** and cite an existing place the codebase already tolerates that exception. "It was easier" is not a justification.

Do not invent a peer set for a genuine one-off; verify by listing the directory first.

## Pass 8 — Dangling-Reference Inlining

**Required:** execute Pass 8 in [references and comments](references-and-comments.md).

## Pass 9 — Comment Quality

**Required:** execute Pass 9 in [references and comments](references-and-comments.md), including the verbatim enumeration and verdict for each changed comment.

## Pass 10 — Real Runs

A check that never ran proves nothing. Run each kind of code the diff touches against the real thing, with the commands from `AGENTS.md`, section "Запуск и проверки":

- **Model code** (`pose`, `balance`, `optimizer`, `series`, `flight`, `sight`, `paper_model`): the headless tests that cover it, and for the balance solver the pair `test_balance.gd` → `test_reference.py`, in that order, so SciPy checks the cases this commit wrote.
- **Anything drawn**: one run with a window, not only `--headless` — headless has no renderer, so shaders, screenshots and frame timing are not exercised there. Look at the screenshot.
- **Series, tables and the report**: regenerate the tables and run `strength_report.py` when the diff touches the series, the columns or the result states. Say how long the run took.
- **The exported build**: `./export.ps1` and one start of `build/Birch.exe` when the diff touches resources, `project.godot`, `export_presets.cfg`, file paths or the startup flags.
- **The presentation**: `test_presentation.gd`, and a look at the affected scenes, when the diff changes a number or a scene the show uses.

Write one line per item: what ran, the exit code and the summary line it printed. What you did not run goes to the Not-probed list with the reason. If the diff touches only prose, say so in one line.

## Pass 11 — Claims vs Code

Every sentence the diff adds or changes in `README.md`, `PLAN.md`, `TECH.md`, the speech, the on-screen `CUES`, and every sentence of the PR description you are about to post, gets its evidence at the head. For a statement about behaviour that is a `file:line`; for a number the model produces it is the command that printed it.

| Claim (verbatim) | Evidence (file:line or command and output) | Holds? |
|---|---|---|

Then the reverse direction: for every number or behaviour the diff changes, grep the README, the presentation folder, `sim/presentation.gd` and the committed tables under `build/` for its old value. Each hit is rewritten, regenerated, or listed as a known stale copy.

If the repository has `docs/adr`, grep it for every concept the diff touches: a diff that changes a recorded rule carries a dated amendment to that ADR.

A claim that does not hold is rewritten or removed now. If the diff adds no prose, changes no shown number and there is no PR description yet, say so in one line.

## Pass 12 — Probed-vs-Not-Probed Declaration

Close the session with an explicit declaration:

**Probed**: list — for each item, name the input shape / call site / path you checked, with `file:line` references or the command where applicable.

**Not probed** (with reason): list — common reasons include a run that takes too long, a display you do not have, the projector setup, the exported build on another machine, behaviours a test stubs away.

Do not claim coverage you did not generate. "All tests pass" means "the tests I ran pass" — not "the change is correct."

Then write a short **Coverage** block for the PR description: the sibling-paths table from Pass 5, the Pass 10 lines and the Not-probed list. The reviewer starts from it instead of rediscovering it.

## Output

End the session with exactly one of:
- **READY** — all twelve passes documented in the session; no unresolved suspects; callers, sibling branches, sibling paths and consumers audited; every sibling-paths row closed or moved to Not probed; a cache entry for every stored value (or "no stored value in the diff"); a naming verdict for every ordinal-style identifier (or "No naming smells in the diff"); a peer-conformance table for every new or moved unit (or "N/A"); a dangling-reference verdict for every pointer the diff adds (or "no external references in the diff"); one verbatim row and verdict per comment the diff adds or changes (a blanket "all comments fine" voids READY), or "No comments introduced or modified"; one real-run line per kind of code touched; every claims-table row holding; the mid-audit re-run declaration (below); the not-probed declaration and the Coverage block.
- **BLOCKED** — one or more passes surfaced a suspect you cannot yet resolve. Name the specific suspect and what evidence is missing to close it.

Never output **READY** without the artifacts of all twelve passes present in the session.

### Mid-audit edits require re-runs

Code edits applied during the audit introduce NEW modified surface that prior passes did not cover. Before declaring READY:

1. List every file you edited DURING the audit, with a one-line summary of what changed.
2. For each edit, name which passes' conclusions depend on the file.
3. Re-run those passes against the new code and state the result inline.

If a mid-audit edit is non-trivial (more than a static-text change or a renamed local variable), prefer **BLOCKED** with the suspect named and the edit queued for a fresh audit pass, rather than READY with rushed re-runs.

## When not to use

- Exploratory or spike code that is explicitly not for shipping.
- Pure renames with no behaviour change.
- One-line typo fixes in comments or docs.

For anything else someone might review or merge: run this.
