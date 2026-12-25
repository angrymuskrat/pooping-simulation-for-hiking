---
name: walkthrough
description: >-
  Explain a bug, finding, mechanism or decision interactively, step by step, until the user gets it:
  each round asks the question a newcomer would ask next and answers it at once; the user steers with
  options (next question, side question, explain simpler); light checks only now and then. Use for
  "walk me through", "explain step by step", "grill me until I understand", "I don't get X".
---

# Walkthrough: explain through the learner's questions

The user learns by steering, not by being tested. Ask the questions a newcomer would ask, answer each one right away, and let the user choose where to go next. You are done when the user can state the root cause in their own words.

Use `grilling` to stress-test a plan or a decision, and `feynman` for a one-shot written explanation. This skill takes feynman's method (verified premise, dependency order, real names) and grilling's rounds.

## Before round 1

1. **Verify, don't recall.** Trace every fact the explanation leans on in the code, the generated tables, a test run or the PR; run `deep-investigation` when the mechanism is not yet proven. Name the one fact that would collapse the explanation if it were false, and check it first.
2. **Plan the path in dependency order.** Nothing appears before what it rests on. Usually 5–8 steps: the parts and what normal looks like; the structural facts (what lives where, what is recomputed on every slider move and what is cached); the old behaviour; the change; the failure; the impact; the root cause and the fix.
3. **Fix the frame in one line.** If the user's label is off (calls a Medium "the High", names the wrong component), correct it in one sentence and move on.
4. **Tell the user the shape:** "N steps; after each you pick the next question; I'll check only now and then."

## A round

One step per round, with one to four question-and-answer pairs:

```
## Step k of N: <what this step establishes>

❓ **<the question a newcomer would ask next>**

➡️ <the answer: short sentences, real names in code spans, evidence as `file:line`>

---

❓ **<the follow-up question>**

➡️ <the answer>

**In one line:** <the step's takeaway>
```

- Answer every question in the round that asks it. Never leave the user to work it out.
- Give each actor a role label ("the engine", "the reviewer", "the card"), tie it once to its real identifier, and never refer to an actor with a pronoun.
- Every number gets its origin before it is used. One idea per sentence. No scaffolding ("note that", "as said above").
- Verify each round's new facts before writing it, even late in the session. When a fact turns out different, say what you found.

## Steering: the options after a round

Call AskUserQuestion with one question:

- Make it stand on its own: a one- or two-sentence recap of the step, then "Which question next?" The dialog can hide the text above it.
- Two to four options: the next main-path question first, then one or two side questions the user may have, then "Explain simpler". Free text is added automatically.
- Mark nothing as recommended: the user's curiosity decides the route.

## Checks: rare and fair

- At most one check every two or three rounds, only on what you have just explained, with the answer readable in the text above.
- Phrase it as "does this match your picture?" or as a prediction. Options: the right answer, one or two real misconceptions, "Explain simpler".
- Never ask about something you have not explained. A quiz before the explanation reads as "how am I supposed to know?" and stalls the session.
- Calibration. Fair: after explaining that the map is filled in small portions while the current pose is solved on every slider move, "After the slope changes, which of the two numbers is fresh?". Unfair: "What does this check actually read?" asked before the code line was shown.

## Handling what comes back

| The user picks or writes | You do |
|---|---|
| The next question | The next round. |
| A side question | Verify its facts first (code, data, PR description, reviews), answer it fully, then offer the main path again. |
| "Explain simpler" | The same step with fewer terms and one everyday comparison. Put the real name in brackets after each part the first time, and keep that mapping fixed. |
| A free-text picture that is partly wrong | Say which half is right and which half is wrong, with the evidence. The wrong half is often the bug itself. Then offer the step again. |
| "Why was it designed this way?" with no written reason | Search the PR, its reviews, `PLAN.md` and `TECH.md`. If nothing records the reason, say so, and separate what the code establishes from what is unknown. |
| Declines the dialog or wants to clarify | Ask in plain text what they want to clarify, and open no new dialog until they answer. |

## Ending

- When the main path is done, offer a say-it-back round: the user states the root cause in their own words, you reflect it back concretely and correct any gap.
- Then offer what comes next (the fix, posting, nothing). Act only on an explicit yes.
