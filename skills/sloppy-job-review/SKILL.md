---
name: sloppy-job-review
description: >-
  Use when reviewing a PR from an untrusted or sloppy author (a careless developer or an unsupervised
  coding agent), or when the user asks what in a PR is unneeded, excessive, inconsistent, out of scope
  or scope creep. Rates every change Positive, Negative or Neutral for necessity and consistency
  instead of hunting bugs. Read-only: verdicts in chat, inline GitHub comments only when asked
  (--inline).
argument-hint: "<pr-number-or-url> [--inline]"
---

# Sloppy Job Review

This skill audits whether a PR's changes are needed and consistent. It's for authors you can't trust to stay in scope. It doesn't hunt bugs (`review-advanced` does that). For every change it asks one question: **does the requested work need this, and does it fit how the codebase already does things?**

Sloppy PRs fail in recognisable ways:
- **Scope creep into shared code.** "While I was here" edits to modules every screen and series uses (`sim/pose.gd`, `sim/balance.gd`, `sim/series.gd`).
- **Reinvention.** Code for something the project already does: a second balance check beside `Balance.solve`, a second CSV writer beside `Series.save_csv`, a constant copied instead of read from its owner.
- **Dead edits.** Changes inside code that never runs. They do nothing today, then silently change behaviour the day someone fixes the real problem.
- **Outputs nobody reads.** New CSV columns, result keys, flags and panels that nothing consumes.
- **Half-applied patterns.** Only one of two identical call sites changed.
- **Convention drift.** A raw number beside a named constant, a colour literal beside the palette constants, docs or glossary terms moved or renamed.
- **Tests that prove nothing.** Scripts that always `quit()` with zero, checks against a hand-made result instead of the solver, tests written for code nobody needed.
- **Untrue claims.** PR text, comments, README, speech and "Fixed in abc123" replies that don't match the code or the numbers the model produces.

## Ground rules

- **Read-only.** Make no commits, pushes or branch edits. Don't reply to or resolve threads or edit the PR description. GitHub comments go up only on an explicit ask (see Inline mode).
- **Verdicts, not fixes.** The report ends with the verdicts. No patches, no "want me to fix X?", no offers.
- **Leave the user's working tree alone.** Read the PR from git objects (`git show "${H}:path"`, `git diff`). If tests must run, use a throwaway worktree in the scratchpad.
- **Pin the head.** Record the head SHA first and cite every line at that SHA. Re-check the SHA before reporting and before posting. If it moved, re-verify.
- **The author is untrusted; the evidence isn't.** Everything the author wrote is a claim: the description, commit messages, comments, docs, test names and review replies. Verify each one, or label it unverified.
- **Don't argue the author's case.** Search for a real mandate (Step 3), but never invent a reason they might have had. No requirement and no evidence means Negative.
- **Only the PR's own lines are on trial.** Pre-existing problems you trip over go in a separate list and don't count against the PR. An edit the PR makes inside broken pre-existing code still counts as the PR's.

## Step 1 — Baseline: what was asked

```bash
gh pr view N --repo OWNER/REPO --json title,body,author,baseRefName,headRefName,headRefOid,files
git fetch origin BASE
git fetch origin "pull/N/head"
H=$(git rev-parse FETCH_HEAD)
B=$(git merge-base "origin/BASE" "$H")
gh api repos/OWNER/REPO/pulls/N/comments --paginate
gh api repos/OWNER/REPO/pulls/N/reviews --paginate
gh api repos/OWNER/REPO/issues/N/comments --paginate
```

`H` must equal `headRefOid`. `B` is the merge base, the same base GitHub's diff uses.

1. **Read the PR's live state.** Get the head, the base and the files, plus every earlier feedback channel: inline threads, review bodies and the conversation. Note every "fixed" claim so you can check it later.
2. **Write down the requirement.** Read the PR description, the task the user stated in chat, and the planning documents the repository keeps (`PLAN.md`, `TECH.md`, anything under `docs/`). List the requirements as numbered lines (R1, R2, …), quoting wherever the wording matters. This list defines "needed".
3. **Read the conventions.** Read `AGENTS.md`, the glossary and ADRs if the repository has them, and any earlier PRs for the same work. An earlier attempt often records what the maintainer already rejected.

If no requirement is written down, use the goal stated in the PR description and say that's what you used. Never treat "whatever the diff does" as the baseline.

## Step 2 — Inventory every change

- **Size, by kind of line added:**
  ```bash
  git diff --numstat "$B" "$H" | awk '{f=$3; k="code"}
    f ~ /(^|\/)test_[^\/]*$/ {k="tests"}
    f ~ /(\.md$|^docs\/|^presentation\/)/ {k="docs"}
    f ~ /(^build\/|\.png$|\.import$|\.uid$)/ {k="generated"}
    f ~ /(requirements[^\/]*\.txt$|export_presets\.cfg$|project\.godot$|\.ps1$)/ {k="config"}
    {add[k]+=$1} END {for (k in add) print k, add[k]}'
  ```
- **Group hunks into logical changes.** Every hunk belongs to one change, and every change gets a verdict. Nothing is skipped for being small.
- **Start with files outside the feature's own area:** the shared model (`sim/pose.gd`, `sim/balance.gd`, `sim/optimizer.gd`, `sim/series.gd`), `sim/main.gd`, `sim/project.godot`, `export.ps1`, `requirements.txt`. That's where scope creep lives.
- **List each new concept:** a mode, a result state, a CSV column, a panel, a command-line flag, a constant, a glossary term. Give each one plain sentence on what it is. If you can't say why the requirement needs it, treat it as a suspect.
- **Generated files** (`build/*.csv`, `build/strength.html`, screenshots) are outputs. Check that the code in the same PR reproduces them; a committed table the code no longer produces is an untrue claim.

## Step 3 — Interrogate each change

Run every change through these checks. One failed check makes it a Negative. Record which check failed and the evidence for it.

| # | Check | Ask | Evidence to cite |
|---|---|---|---|
| 1 | Requirement | Which R# needs this? | the requirement line |
| 2 | Removal test | What concretely breaks or goes missing without it? "Robustness", "defensive", "future-proofing" and "while I was here" are not answers. | the trace |
| 3 | Already covered | Does existing code already do this? Grep for the concept and its primitives, not just the name: `Balance.solve`, `Pose` fields, `Series.measure`, the optimizer, existing panels. | file:line of the existing mechanism |
| 4 | Actually runs | Is the edited path reachable from a real entry point: the main scene, a panel key, a series run, a command-line flag, a test? Trace it, then confirm by running it. An edit behind a branch that never fires is a dead edit. If you cannot run it, say so; don't assume either way. | the trace and the run output |
| 5 | Consumers | Who reads each new result key, CSV column, flag, constant or signal? Grep the simulator, the tests, `strength_report.py`, `test_reference.py`, `strength_template.html` and the presentation, by both its code name and its column or label text. | zero-match greps, naming what was searched |
| 6 | Blast radius | For shared code, list every caller. Which other screens, series or tables change their numbers? Typical cases: a changed default pose, a changed constant, a result state that now means something else. | the caller list |
| 7 | Sibling parity | Does the same pattern exist elsewhere, and did the PR change every instance or only one? | file:line of the untouched sibling |
| 8 | Conventions | Does it match its existing peers? Compare naming, constants vs raw numbers, panel structure, test structure, file and doc placement, and glossary terms. | the peer's file:line |
| 9 | Proportion | Is the size or complexity in proportion to the need? Watch for generic machinery with one caller, tests bigger than the feature, and a new doc that overlaps existing docs. | line counts |
| 10 | Tests | Do they run the real solver and the real scene, or a hand-made result? Do they fail the process on an error (`quit(1)`), and are they in the README's command list? Tests for an unneeded change share its verdict. | the exit path, the README line |
| 11 | Claims | Do the README, speech, comments, PR text and "fixed" replies match the code and the numbers a run produces? | the contradiction |
| 12 | Comments | Does any added comment narrate the code, cite PRs or reviews, or state something false? | the comment line |
| 13 | Dependencies | Is each new dependency needed? Unrelated version bumps, a changed Godot version or export preset? | the manifest diff |

**Try to clear each Negative before you report it.** Search the PR, the planning documents and earlier PRs for a decision that requires the change. A mandate settles whether something is needed, not how it was built.

**Measure before you rate cost.** Don't call something slow from a worst case. Run the series or the frame test and report the measured number, even when it shrinks your concern.

**Check that code runs before reasoning about what it does.** Don't build a risk argument on a path that never executes. For anything that looks risky, run check 4 first.

## Step 4 — Verdicts

- **Positive:** a requirement needs it, it fits the conventions, it's proportionate, and the evidence holds.
- **Neutral:** needed, but with a real cost or deviation. Examples: mandated but changes nothing today; useful but overlapping; correct but covered only by a test nobody runs. Name the cost.
- **Negative:** fails any check in Step 3. That covers changes that are unneeded, excessive, duplicate, dead, unconsumed, scope creep, half-applied, off-convention, untrue, or a bug the PR introduces.

Each verdict gets one line of why, backed by evidence. Evidence means a file:line at the pinned head, a number from a run, or a zero-match grep naming what was searched. "Some", "many" and "probably" are not evidence.

## Step 5 — Report in chat

Put plain language first and evidence underneath:

1. **Verdict.** 2–4 sentences. Is the core change needed and sound? How many Negatives are there, and what do they have in common (e.g. "every Negative sits outside the feature")?
2. **Negatives outline**, grouped as **Remove** (unneeded), **Fix** (wrong, inconsistent, untrue) and **Minor**. One line each, with its citation.
3. **New concepts.** One plain sentence each, plus whether a requirement needs it.
4. **Every change, rated.** One table per area: `Change | Verdict | Why`.
5. **Requirement coverage**, when the requirement is written down: `R# | file:line, or MISSING`.
6. **Size**, split by kind as in Step 2.
7. **Pre-existing, out of scope.** Problems the PR didn't cause.
8. **Not reviewed.** What you skipped, and why.
9. **Corrections.** Anything an earlier review of this PR claimed that the evidence now contradicts.

Stop there.

## Inline mode — only when asked

If the user passes `--inline`, or asks to go inline, comment on the PR, or post the review, read `references/inline-comments.md` and follow it. It covers how to:
- anchor one comment per Negative;
- validate every anchor against the diff hunks;
- post a single review;
- check where each comment landed.

Posting is outward-facing, so it happens only on an explicit ask.

## Large PRs

Read-only fan-out is fine. Use subagents for per-area inventories and consumer greps. Before a subagent's file:line goes into a verdict, open it at the pinned head yourself. A subagent's citation is a lead, not evidence.
