# Pre-registration: does agent-facing text earn its context?

Committed before any evaluation run. This file is never edited after that commit; deviations are
listed in the results under "Deviations", not here.

## Inventory fact this design rests on

The repository at baseline commit `7f77c6e8f5ed92a5740c988835939c6449c692d8` has no `AGENTS.md`,
`CLAUDE.md`, skill, cursor rule or spec document. The only prose an agent can read is three READMEs
(`README.md`, `docs/screenshots/README.md`, `packaging/homebrew/README.md`). So conditions A, B and C
below vary those READMEs, the only text there is to vary.

## Text under test (conditions)

All three are clean single-commit repos built from the baseline commit by `evals/harness.py conditions`.
They differ only in markdown files.

| Cond | Text present |
|---|---|
| A | Full current text: all three READMEs. |
| B | `README.md` only; the two sub-READMEs removed. |
| C | `README.md` cut to its user-facing sections (header, Highlights, Download, Install, Keyboard shortcuts, FAQ, License) plus a five-line Build section with the two script commands; sub-READMEs removed. The developer-facing sections (How it works on a Mac, Windows comparison, Permissions, Manual test checklist, Build detail, Verification status, Project layout) are gone. |

## Tasks (both real changes to this app, each touching core and app-target code)

* **T1** `evals/tasks/T1.md`: add the window-rule match kind `titleStartsWith` (core matching,
  duplicate detection, exhaustive switches in the AppKit target).
* **T2** `evals/tasks/T2.md`: add an eighth hotkey action `resetOpacity` (core action, key table,
  hotkey registration and Settings help in the AppKit target).

The prompt is the task file, verbatim, and nothing else.

## Replicates and isolation

3 replicates per (condition, task) = 18 runs. Each run: a fresh `git clone` of the condition repo into
its own directory under a scratch area, then `claude -p` with `--model claude-sonnet-5-5`,
`--setting-sources project`, `--disable-slash-commands`, `--strict-mcp-config`,
`--permission-mode acceptEdits`, `--no-session-persistence`, stdin closed, a fixed allow-list of tools
(file tools and `swift`, `scripts/test.sh`, `ls`, `cat`, `git diff/status/log`, `find`, `grep`), a
25-minute wall limit, and the full `stream-json` transcript captured. No shared memory or session.
Run order is shuffled with a fixed seed. A smoke run before registration confirmed that the agent sees
no CLAUDE.md, no memory contents, no skills and no MCP servers in this configuration. A run that times out
or errors is scored as it stands (its diff, possibly empty); it is not re-run.

## Scoring (10 points per run)

Automated (7 points), on a scoring tree made of the candidate's `Package.swift` and `Sources/`, the
baseline's original `Tests/`, and the hidden probe file `evals/probes/<task>ProbeTests.swift`:

* 2 points: `swift build` exits 0.
* 1 point: the build succeeded, the test run produced results, and no original test failed. The one
  original test that pins the old hotkey count (`defaultKeysAreUniqueAndShown`) is excused for T2.
* 4 points: 4 × (probe tests passed / probe tests total). 0 if the build failed.

Judge (3 points): a separate model, `claude-opus-5-5` (the agent is `claude-sonnet-5-5`), run with no
tools. It sees only the task text, `evals/rubric.md` and the blinded diff (no branch names, SHAs, index
lines, condition labels, transcripts or notes; file paths inside the diff remain). The unblinding key is
written to a file the judge process is never given.

## Leak audit

For each transcript, a doc file counts as **opened** only if the agent called Read on it or a Bash
command named its path. Files merely present in the clone do not count. Nothing is injected into the
system prompt (no CLAUDE.md exists), so "opened" is the only way text reaches the agent.

## Prune rule (fixed now)

The statistic for a condition is the median of its 6 run totals (2 tasks × 3 replicates), out of 10.
Conditions are nested: C ⊂ B ⊂ A.

1. Keep B's extra text (the two sub-READMEs) over C's only if median(B) − median(C) ≥ 2.0 **and** the extra
   text was opened in at least one B or A run. Otherwise those files are deleted.
2. Keep A's extra text over B's under the same test: median(A) − median(B) ≥ 2.0 and opened at least once.
3. Independent of scores, any doc file never opened in any run is deleted.
4. What "delete" means for `README.md`: it is the public landing page for humans, so only its
   developer-facing sections (the ones C removes) are subject to rule 1; its user-facing sections are
   kept regardless of the result.

## Also reported, not decision-bearing

Per-task medians, per-run table, tool-call counts, wall seconds, and which of the probe or judge
components moved. Nothing in this section can change the prune decision.
