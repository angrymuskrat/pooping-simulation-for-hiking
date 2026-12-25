# Skill usage

Read [AGENTS.md](AGENTS.md) first. This manifest routes work to the skills
checked into this repository; the referenced `SKILL.md` is the authority for its
workflow. Read it before applying the skill, including any referenced file
needed for the current task. Announce the selected skill and its purpose.

## Sources and precedence

- `skills/<name>/SKILL.md` contains executable agent workflows.
- `README.md`, `PLAN.md`, `TECH.md` and `presentation/` are project documents,
  not invoked skills.
- Platform skills such as Superpowers supplement repository skills when
  available. Do not assume they are installed.
- Explicit user scope and authorization take precedence over skill defaults;
  skills do not grant permission to commit, push, publish or message others.
- Select the smallest relevant set. A skill inventory is not an instruction to
  run every skill, interview or review.

## Routing

| Work | Repository skill | Use |
|---|---|---|
| Any proposed fix, design, or review recommendation | [simplest-fix-first](skills/simplest-fix-first/SKILL.md) | State the concrete gap and choose the smallest change that closes it. Larger changes need a demonstrated failure of the simple fix. |
| Debugging, a wrong number or disputed behaviour | [deep-investigation](skills/deep-investigation/SKILL.md) | Reproduce with one command, trace the number from the screen or table back to the solver, verify hypotheses against runs. |
| New behaviour, parameter, result state, table column or guard; a review finding that a path lacks it; a fix of such a finding | [path-matrix](skills/path-matrix/SKILL.md) | List every path that computes, shows, writes or restates the changed thing and close each with code and a test, or name it as not covered. Used before code, before the PR and after each review fix. |
| After a change to the model, the series, the scoring or the table format; checking that committed tables match the code | [recompute-results](skills/recompute-results/SKILL.md) | Rerun the series, profiles, strength sweep, report and presentation check in order; show which committed tables under `build/` changed; find the hand-typed copies of the old numbers in the README, speech, slides and tests. Does not commit. |
| Before a commit, completion claim, or PR | [pre-ship](skills/pre-ship/SKILL.md) | Audit input shapes, callers, sibling paths, caches, real runs, naming, peer conventions, comments and the claims in texts; report verified and unverified cases and a Coverage block for the PR description. |
| Code or PR review | [review-advanced](skills/review-advanced/SKILL.md) | Review fresh code and live threads, reproduce findings by running; report evidence, coverage map and comment hygiene separately. Output in chat by default. |
| What in a PR is unneeded, excessive, out of scope or inconsistent | [sloppy-job-review](skills/sloppy-job-review/SKILL.md) | Rate every change Positive, Negative or Neutral against the stated goal, existing code, consumers and conventions. Read-only, verdicts in chat; post inline only on request. |
| User asks to stress-test a plan | [grilling](skills/grilling/SKILL.md) | Ask each round's independent questions together, each with a recommended answer; look facts up instead of asking; act only after the user confirms a shared understanding. |
| User asks for an interview that also records domain decisions | [grill-with-docs](skills/grill-with-docs/SKILL.md) | Explicit invocation only (`disable-model-invocation: true`); composes `grilling` and `domain-modeling`. |
| Defining terms of the model or recording a design decision | [domain-modeling](skills/domain-modeling/SKILL.md) | Keep `CONTEXT.md` a glossary. Create ADRs in `docs/adr` only for consequential, surprising trade-offs. Neither file exists yet; they are created when the first term or decision is settled. |
| Explaining a mechanism, a result or a causal chain | [feynman](skills/feynman/SKILL.md) | Define actors and terms before using them; every number gets its origin; connect evidence to the smallest fix in plain language. |
| User wants something explained step by step, steering the explanation | [walkthrough](skills/walkthrough/SKILL.md) | Each round asks the question a newcomer would ask next and answers it at once; the user picks the next question, a side question or a simpler version. |

## Implementation workflow

1. Inspect the current branch, working tree, applicable instructions, the task
   and the relevant project documents. A handoff or a remembered review is a
   navigation aid, not current evidence.
2. Apply `simplest-fix-first`. For new behaviour, write down what changes in the
   model and what the screen, the tables and the texts will show, and the
   `path-matrix` of every path the behaviour must work on.
3. Reuse an existing isolated worktree. Create a task branch when requested;
   preserve unrelated changes.
4. Implement one observable behaviour at a time, red then green, following
   AGENTS.md's test and comment rules.
5. When the change reaches the model, the series or the tables, run
   `recompute-results` before the audit, so the audit sees the new numbers.
6. Run the relevant checks from AGENTS.md and `pre-ship`; report what was and
   was not probed. A diff past roughly 3000 changed lines or 40 files goes
   through `sloppy-job-review` first and is split where it can be. Use
   `review-advanced` when a separate review is required.

If a required tool or file is unavailable, continue independent authorized
work and state the precise remaining limit. Do not claim a check passed when it
could not run.

When changing the skill set, update this routing table and links in the same
change. Preserve each skill's trigger and scope rather than introducing a
second, contradictory workflow here.
