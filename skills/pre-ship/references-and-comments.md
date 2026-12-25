## Pass 8 — Dangling-Reference Inlining

A comment that points at an artifact the repository does not contain is a dead reference. Plans, chats and review threads often live outside version control — or in an untracked file that never gets committed. Do not assume either way; `git ls-files` decides. When the code's rationale lives only in that external artifact, the next reader cannot recover *why* the code does what it does, or *what* it must preserve.

Scan every comment, doc-comment, printed message and string literal **introduced or modified in the diff** for references to out-of-band artifacts:
- Decision-record / spec identifiers: `ADR-4`, `the spec`, `the design doc`.
- Plan section / anchor refs: `§5.1`, `section 9`, `per the plan`, `PLAN.md:341`, a backlog item number.
- Doc filenames carrying rationale: `NOTES.md`, `HANDOFF.md`, any `*.md`.
- Any PR / review-thread / memory-file id — `PR #42 review [High]`, a `reference_*` / `feedback_*` memory-file slug — bare or trailing an otherwise complete sentence. These are never kept: the sentence must carry the why on its own and the id is dropped.
- Vague pointers: "as discussed", "see the doc", "per the review".

A citation of a published source the model takes a number from (a paper, a dataset such as the anthropometric survey named in `sim/pose.gd`) is not a dangling reference: it is the number's origin and stays, as long as it identifies the source.

For each hit, resolve whether the referent is actually in the repo — `git ls-files <doc>` (untracked counts as NOT committed), or grep for the section. Then write exactly one verdict:

1. **Committed and reachable → keep the pointer.** A one-line gist alongside the pointer is a bonus, not required.
2. **Not committed → inline the load-bearing rule.** Expand the bare pointer into the actual rule it encodes, in one or two lines, so the comment stands alone. Then drop the pointer.
   **"Inlined" has teeth:** it means a sentence a newcomer with no plan / chat / vocabulary context understands. Renaming the pointer to a coined term is NOT inlining. If you cannot state the rule in plain words, you do not yet understand it well enough to keep the comment.
3. **Pure provenance, no behaviour gated → delete it.** An "added in PR #n" note encodes no rule; `git blame` already holds it.

**The test:** if the referenced artifact were deleted tomorrow, would the next reader still know *why* this code does what it does and *what* it must not break? If no, inline more. Inline the rule, not the whole document.

Pre-existing dangling references in the touched function are worth flagging in the same pass, but only diff-introduced or diff-modified ones are blockers for READY.

## Pass 9 — Comment Quality

A comment is for the reader, not the writer. This codebase has few comments, and the ones that exist state a physical or geometric fact the code cannot show (`# The four extreme corners span all eight coplanar contact columns.` in `sim/balance.gd`). Hold every comment in the diff to that bar.

Scan every comment and doc-comment **introduced or modified in the diff**. Hold each to seven criteria:

1. **WHY, not what.** It explains the reason, the physical assumption, the trade-off or the non-obvious consequence — not a narration of the line below it.
2. **Plain language — the cold-reader test.** Rule every comment as if the reader has never seen the plan, the chat or the review. Each of these is a failure and must be **unwrapped into plain words inline, or cut**:
   - a **PR, review or memory-file id** — it names a place to look, not a meaning. The verdict is Rewrite with the reference dropped, or Delete.
   - a **coined internal term** used as if it explained itself — name the thing in the world instead (`the point between the feet`, `the force both hands share`).
   - **unexplained shorthand** — say what actually happens (`the pivot rule cycles on a degenerate basis` → `the solver can loop forever when several contact points give the same answer`), unless the term is the standard name of the method and a reader can look it up.
3. **Length follows content — usually 1–3 lines.** A 10-line comment on a 6-line function is a smell.
4. **Surprising, not obvious.** Self-explanatory code gets no comment. Reserve comments for a decision a future reader would otherwise have to reverse-engineer: a sign convention, a coordinate frame, a unit, a magic number's derivation, why two similar things both exist.
5. **Once, where the misread would happen.** A fact stated at the function is not repeated at its callers or in the test.
6. **Tests: the name and the check message carry the behaviour.** A test comment is justified only for a non-obvious setup. One that paraphrases the check below it is a Delete.
7. **Language.** Comments in this repository are in English; text shown to the user is in Russian.

**Enumerate — do not bulk-certify.** A blanket "all comments are fine" is an **invalid Pass 9 and voids READY**. List EVERY comment introduced or modified in the diff, one row each, **quoted verbatim**. The row count must match the diff.

| Comment (verbatim) | file:line | Verdict |
|---|---|---|

For each row, exactly one verdict:
1. **"Rewrite → «paste the new text»."** Produce the shorter, plainer version now, show it in the row, and apply it (this becomes mid-audit surface — see the re-run rule).
2. **"Delete."** It restates self-explanatory code and carries no why.
3. **"Keep — justified: «one-line reason»."** Load-bearing and already passes the cold-reader test.

Examples of the verdicts:
- Delete: `# Calculate the balance` above `result=Balance.solve(...)`.
- Rewrite: `# see plan item 4` becomes `# Hands may push on the rock but never pull it.`
- Keep: `# The minimum support force is independent of the user's strength.` It explains why one cached solution serves every limit.

If the diff introduces or modifies no comments, state "No comments introduced or modified — comment-quality N/A" and move on. Do not invent comments to critique.
