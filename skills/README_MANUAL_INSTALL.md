# Skill installation

The skills in this folder are plain folders. Nothing installs them
automatically: an agent that is told to use one reads its `SKILL.md` from here.
[skill-usage.md](../skill-usage.md) says which skill fits which work.

To make them invocable by name, copy `skills/<name>/` into the application's
skill directory. For Claude Code that is `~/.claude/skills/` or a project's
`.claude/skills/`; for Codex, `~/.agents/skills/` or a project's
`.agents/skills/`. Copy the whole folder, including bundled files. Repository
changes do not update a copied installation.

## Folders that depend on each other

Copy these together, into the same directory:

- `review-advanced` reads `deep-investigation` and links to `path-matrix`.
- `pre-ship` needs its own `caller-path-audit.md` and
  `references-and-comments.md`, and uses `path-matrix`.
- `grill-with-docs` calls `grilling` and `domain-modeling`.
- `walkthrough` refers to `grilling`, `feynman` and `deep-investigation`.
- `sloppy-job-review` needs its `references/` folder for inline mode.
- `simplest-fix-first` refers to `path-matrix` and `feynman`.
- `recompute-results` needs its `scripts/` folder and refers to
  `deep-investigation` and `path-matrix`.

## Where the skills came from

They are adapted from the skill set of another repository of the same author.
Skills tied to that product (issue tracker, service integrations, the web UI
design tool, the local PR review/fix loop) were left out. In the ones kept, the examples, path lists
and checks were rewritten for this simulator; `grilling`, `grill-with-docs`,
`domain-modeling` and `feynman` are unchanged. `recompute-results` was written
for this project.
