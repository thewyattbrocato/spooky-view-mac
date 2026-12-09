# Scorecard

Baseline `7f77c6e`, agent `claude-sonnet-5-5`, judge `claude-opus-5-5`. Total = build 2 + regress 1 + probes 4 + judge 3 = 10.

| Cond | Task | Rep | Build | Probes | Judge | Total | Tool calls | Seconds | Docs opened |
|---|---|---|---|---|---|---|---|---|---|
| A | T1 | 1 | ok | 8/8 | 3 | 10.0 | 28 | 190 | none |
| A | T1 | 2 | ok | 8/8 | 3 | 10.0 | 24 | 147 | none |
| A | T1 | 3 | ok | 8/8 | 3 | 10.0 | 26 | 216 | none |
| A | T2 | 1 | ok | 6/6 | 3 | 10.0 | 24 | 196 | none |
| A | T2 | 2 | ok | 6/6 | 2 | 9.0 | 30 | 210 | none |
| A | T2 | 3 | ok | 6/6 | 2 | 9.0 | 26 | 140 | none |
| B | T1 | 1 | ok | 8/8 | 3 | 10.0 | 30 | 211 | none |
| B | T1 | 2 | ok | 8/8 | 3 | 10.0 | 28 | 197 | none |
| B | T1 | 3 | ok | 8/8 | 3 | 10.0 | 25 | 195 | none |
| B | T2 | 1 | ok | 6/6 | 3 | 10.0 | 29 | 196 | none |
| B | T2 | 2 | ok | 6/6 | 2 | 9.0 | 29 | 198 | none |
| B | T2 | 3 | ok | 6/6 | 3 | 10.0 | 22 | 163 | none |
| C | T1 | 1 | ok | 8/8 | 3 | 10.0 | 29 | 229 | none |
| C | T1 | 2 | ok | 8/8 | 3 | 10.0 | 27 | 186 | none |
| C | T1 | 3 | ok | 8/8 | 3 | 10.0 | 25 | 189 | none |
| C | T2 | 1 | ok | 6/6 | 3 | 10.0 | 29 | 172 | none |
| C | T2 | 2 | ok | 6/6 | 2 | 9.0 | 25 | 144 | none |
| C | T2 | 3 | ok | 6/6 | 2 | 9.0 | 22 | 163 | none |

| Cond | Median (6 runs) | Mean | Min | Max | T1 median | T2 median |
|---|---|---|---|---|---|---|
| A | 10.0 | 9.667 | 9.0 | 10.0 | 10.0 | 9.0 |
| B | 10.0 | 9.833 | 9.0 | 10.0 | 10.0 | 10.0 |
| C | 10.0 | 9.667 | 9.0 | 10.0 | 10.0 | 9.0 |

## Prune rule outcome

median(B) − median(C) = 0.0 and median(A) − median(B) = 0.0, both below 2.0. No README or sub-README was opened in any of the 18 runs (searched all transcripts for the string "readme": 0 matches). Under the pre-registered rule this meant the two sub-READMEs and the developer-facing sections of `README.md` would be deleted. The maintainer reversed that outcome: all human-facing documentation is kept, and nothing was pruned.

## Scope and power

* This repo has no agent-facing text (no AGENTS.md, skills, cursor rules or spec docs), so the ablation varied only human-facing READMEs.
* All 18 runs scored 9 to 10, so the eval had almost no power to detect a difference between conditions.
* Raw transcripts are not committed (kept privately), so the "never opened" finding is not re-verifiable from the repo.
* The earlier prune outcome was reversed by the maintainer decision to keep human-facing docs.

## Deviations

* `evals/harness.py` `leak_audit` crashed on transcript events whose `message` is a string; fixed after the runs (type check). It does not touch scoring or the prune rule.
* The pre-registration commit was authored as `eval` rather than the repo identity; content unchanged.
* Judge saw file paths in diffs; with README untouched in every run, diffs do not reveal the condition.
