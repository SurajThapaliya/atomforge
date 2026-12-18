# AtomForge Tutorials

Step-by-step guides for starting and using AtomForge. Read them in order the first time;
after that, use the [cheat sheet](cheatsheet.md).

> **Licensed use only.** AtomForge is proprietary software by Suraj Thapaliya
> <SurajThapaliya@gmail.com>. You may set it up and use it only with the author's written
> permission, or have the author set it up for you. See [LICENSE](../../LICENSE).

| # | Tutorial | You will learn |
|---|---|---|
| 1 | [Before you start](01-before-you-start.md) | What AtomForge is, the vocabulary, what you need installed |
| 2 | [Install and set up](02-install-and-setup.md) | Put AtomForge into a project, agent-driven or scripted |
| 3 | [Your first project](03-your-first-project.md) | Requirements → stack → plan → atoms |
| 4 | [The atom loop](04-the-atom-loop.md) | review-atom → implement → review → validate → review-change → commit → open-pr |
| 5 | [Bugs and small changes](05-bugs-and-small-changes.md) | The finding path: fix a bug without a whole phase |
| 6 | [Human approvals and risk](06-human-approvals-and-risk.md) | The commands only a person can run, and why |
| 7 | [Design, PRDs and guardrails](07-design-prd-guardrails.md) | Feed designs, product docs and rules into the pipeline |
| 8 | [Metrics and eval](08-metrics-and-eval.md) | Measure the agent against evidence it did not write |
| 9 | [Existing codebases and teams](09-existing-codebases-and-teams.md) | Brownfield projects, branches, CI, CODEOWNERS |
| 10 | [Troubleshooting and FAQ](10-troubleshooting-and-faq.md) | When the gate blocks you, and what to do |
| — | [Cheat sheet](cheatsheet.md) | Every command on one page |

## The whole workflow in one picture

```
setup ─► initial-setup ─► mark-ready srs ─► define-stack ─► create-plan
                                                               │
                      ┌────────────────────────────────────────┴───────────────┐
                Feature path                                              Finding path
        mark-ready phase-NN ─► create-atoms                     (bug / small addition)
                      │                                                      │
     per atom: review-atom ─► implement ─► review ─► validate      implement finding-NN
               ─► review-change ─► commit ─► open-pr                ─► (review) ─► commit
```

Every arrow is a command **you** type. AtomForge never starts the next step on its own.
