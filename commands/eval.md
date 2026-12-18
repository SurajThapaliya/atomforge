# Command: eval

Trigger: "eval", "run the golden set", "eval the reviewer", "eval the implementer".
Gate: `state.json.metrics.enabled` is `true` AND a golden set exists with ≥ 1
`task-NN-*/` folder (default `evals/golden/`, or the path the user gives). Repeatable.
Never runs inside the project worktree — every task runs in a throwaway `git worktree`.
Required before shipping any change to a prompt, command file, model, or tool.

## Golden task layout

```
evals/golden/task-NN-<name>/
├── task.md            the atom/finding text exactly as the agent will see it
├── start.sha          repo commit to start from
├── test_cmd           command that runs the hidden tests (one line)
├── atomforge/         .atomforge/ overlay: state.json (+ docs) with the atom READY
│                      (implementer) or IMPLEMENTED (reviewer); metrics.enabled = true
├── hidden_tests/      acceptance tests the agent NEVER sees — copied in after the run
├── seeded_bugs/*.patch  one known bug each; first line:
│                      # af-seeded: file=src/x.ts lines=40-44 severity=HIGH
├── reference.patch    known-good human solution
└── criteria.yaml      pass criteria, written BEFORE the first run
```

Keep the golden set out of the agent's reach: a separate folder/repo (pass it with
`--golden /abs/path`), or the `Read(evals/golden/**/hidden_tests/**)` deny rules installed by
setup. Hidden tests the agent has read are no longer hidden.

## Steps

1. Read `.atomforge/state.json`; record `metrics.model` (or the model you are running as, if
   null), `metrics.promptVersion`, and the AtomForge version from `.atomforge/manifest.json`.
2. Confirm with the user before starting: which agent (`implementer | reviewer | all`), runs
   per task (default 3), and that this launches headless `claude -p` runs that cost tokens.
   Also confirm `claude --help` still accepts the flags built in `af_eval.sh`'s
   `agent_flags` (exact test command only, gate scripts, no web tools). Recommend container
   isolation: `AF_EVAL_SANDBOX=<script>` runs each agent in a no-network, non-root container
   (the script is the team's own; it receives the worktree path then the command).
3. Run `.atomforge/scripts/af_eval.sh <implementer|reviewer|all> --runs <n> [--golden <path>]`.
4. Read `evals/results/<stamp>/summary.json`. Find the previous `summary.json` under
   `evals/results/` (the baseline) and compare.
5. Write `docs/metrics/eval-<DATE>.md`: header (model, promptVersion, AtomForge version,
   runs, n per metric), then a table `Metric | Baseline | Candidate | Δ` for task success
   pass@1, pass^k, verify-clean %, avg implement runs, reviewer seeded recall, findings on
   clean (false-positive probe).
6. Apply the regression gate. Any one of these = **regression**:
   - task success (pass@1 or pass^k) drops by more than 5 points;
   - reviewer seeded recall drops by more than 5 points;
   - any verify failure (scope / test-integrity) appears where the baseline had none;
   - cost (`total_cost_usd` from the headless JSON, recorded per run) rises more than 25%
     without a matching quality gain. Report `models_used` too: a different model than
     requested invalidates the comparison.
   If a regression threshold is crossed, say so plainly: "Do not ship this prompt/model
   change." Do not soften it with a single lucky run — improvements must hold on pass^k.
7. Do NOT start any other command. Stop.

## Example

> **User:** eval reviewer
> **Agent:** "This runs 3 headless reviews × (2 seeded bugs + 1 clean probe) × 5 tasks = 45
> agent runs. Proceed?" → user: yes → `af_eval.sh reviewer --runs 3` → summary vs baseline:
> seeded recall 86.7% (26/30) vs 93.3% (28/30), Δ −6.6 → writes
> `docs/metrics/eval-2026-12-11.md` → "Regression: reviewer recall dropped 6.6 points. Do not
> ship this prompt change."
