# Command: review-atom

Trigger: "review atom-03", "review the atom", "refresh atom-03".
Gate: the atom exists. Repeatable: run as many times as needed, at any point.
Purpose: bring the atom document up to date with reality and certify it implementable.

## Steps

1. Read `.atomforge/state.json`, the atom document, its phase plan, and the CURRENT contents
   of every file the atom touches (the codebase may have moved since the atom was written).
2. Check, in order:
   - **Freshness**: does the atom's code still apply cleanly to today's codebase? Imports,
     signatures, paths, schema still correct?
   - **Completeness**: full code blocks, exact paths, verification steps, mode-appropriate
     tests (RED block in tdd mode).
   - **Traceability**: still consistent with its plan item and FR ids.
   - **New information**: anything the user said since creation that changes this atom.
   - **Risk**: re-evaluate the header's `Risk:` and `Risk tags:` against what the atom now
     touches (tags: `auth, pii, money, migration, crypto, infra, external`). Then run
     `python3 .atomforge/scripts/af.py risk atom-NN` — it also flags risky paths and code
     (e.g. `src/auth/`, `migrations/`, `password`, `DROP TABLE`). Never lower a risk the tool
     reports; if you think it is wrong, say so to the user.
3. Update the atom document directly with what you found. Append every non-trivial finding to
   the atom's `## Review Log` section (`<date> — finding — action taken`).
4. Outcome:
   - All checks pass and `af.py risk` says **low** → `python3 .atomforge/scripts/af.py transition
     atom-NN READY` (sets the doc and
     `state.json.atoms` (this command MAY certify low-risk atoms — that is its job).
   - All checks pass but risk is **high** → `af.py transition atom-NN REVIEWED` and tell the
     user: "atom-NN is high-risk (<reasons>). Please read it and, if you agree, run
     `python3 .atomforge/scripts/af.py approve atom-NN` in your own terminal." The agent
     cannot set READY here — the gate hook refuses it, and `af.py approve` refuses to run
     inside Claude Code.
     Also recommend a pre-implement review before coding:
     `python3 .atomforge/scripts/af.py review-session atom-NN --pre` (fresh session; checks
     the planned code against today's code, dependencies and bottlenecks). Its `NOTE` rows
     reach the implementer through `af.py begin`; recording it does not invalidate the
     approval.
   - Problems you cannot fix from available information → keep DRAFT, list what's missing,
     ask the user.
5. Re-running against a READY or REVIEWED atom re-verifies it; if drift is found, status
   drops back to DRAFT and the log says why (a human approval does not survive a changed
   atom: `af.py begin` refuses an atom whose doc changed after approval).
6. **Metrics** (only if `state.json.metrics.enabled`): append a `review-atom` event with
   `result` (`READY`/`REVIEWED`/`DRAFT`) and `driftFindings` (count of non-trivial Review Log entries
   this run). The first event of a unit starts its cycle-time clock.

## Example

> **User:** review atom-02
> **Agent:** re-reads today's `src/db/*` → the atom's import path is stale after atom-01
> restructured folders → fixes the code block, logs "2026-07-10 — import path drifted —
> updated" in the Review Log → all checks pass → `READY`. "atom-02 certified. Next:
> `implement atom-02`."
