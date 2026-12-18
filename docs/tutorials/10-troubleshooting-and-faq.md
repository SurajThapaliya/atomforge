# 10. Troubleshooting and FAQ

## The gate blocked something

That's the gate doing its job. Read its message. It names the unmet condition.

| Message is about… | Usual fix |
|---|---|
| Source write outside `implement` | Run `implement <unit>`. Code is written only there. |
| File not in the unit's `## Files` | `review-atom <unit>` to add it to the atom (or edit the finding), then implement |
| Status transition skipped | Run the missing command (`validate`, `review-change`, …) |
| Human approval needed | Run the `af.py` command it names **in your own terminal** |
| Doc changed after approval | Re-read it and run `af.py approve` again |
| Another unit is in implement | Finish it (`af.py end`) or `af.py abort <unit>` |
| HIGH finding unresolved | Fix it, mark it `WONT-FIX invalid:`, or sign `af.py accept-risk` |
| Review is stale | Run `review <unit>` again. The code changed after the last session. |

Never ask the agent to get around a block with `python -c`, another path or another tool.
The protocol forbids it, and the hook blocks the common forms.

## Common problems

**"The agent forgot where we were."** Say `status`. Everything reloads from disk.

**The gate doesn't seem to do anything.** Check that `python3` is on the PATH that Claude
Code uses. If the interpreter is missing, the hook fails open. Run `af.py doctor`. Also check
that `state.json` doesn't contain `"gate": {"enabled": false}`.

**`state.json` and a document disagree.** The agent stops and asks. Decide which one is
right, then run `af.py repair <unit> --use doc|state --reason "…"`.

**Setup exited with code 4.** `CLAUDE.md` has broken `<!-- ATOMFORGE:BEGIN` / `END` markers.
Fix them by hand (one of each, BEGIN first) and re-run.

**Setup exited with code 5.** The framework files don't match the release `SHA256SUMS`. Get
a clean copy from the author.

**Review session doesn't start.** `af.py review-session` needs the `claude` CLI. Other
harnesses fall back to a marked self-review, which doesn't satisfy the gate for high-risk
units.

**A unit is BLOCKED.** It hit the iteration cap. Look at why the fixes keep failing, then a
person runs `af.py unblock <unit> --reason "…"`.

**Lots of `*.bak.*` files.** These are setup backups, and they're git-ignored.
`af.py prune --older-than 30` previews old ones.

## FAQ

**Can I skip the process for a tiny fix?** No. Use the finding path. It takes minutes and you
get a test, a review and a clean commit.

**Can I edit the docs by hand?** Yes, documents are meant to be edited. But status changes go
through commands and `af.py transition`, never through hand edits.

**Can I add my own command or skill?** Yes. See `EXTENDING.md` in the framework folder.
Custom additions in a licensed project are still covered by the AtomForge license.

**Can I share AtomForge with another team or project?** Not without the author's written
permission. Contact Suraj Thapaliya <SurajThapaliya@gmail.com>.

**Who do I ask for help or a setup?** The author, Suraj Thapaliya.

Back to the [tutorial index](README.md) · [Cheat sheet](cheatsheet.md)
