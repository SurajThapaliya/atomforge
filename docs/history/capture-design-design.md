# Design: `capture-design` — Design-Input Capture for AtomForge

Date: 2026-07-12 · Status: APPROVED (brainstorm complete)
Author: Suraj + Claude

## 1. Problem & Goal

Users arrive with visual design material — a complete claude.ai/design export (zip or
extracted folder), mock images, loose brand assets (logo, CSS, palette docs), or written
design requirements. AtomForge today has no place to capture this, so UI atoms are written
without a design source of truth and agents invent colors, fonts, and layouts.

**Goal:** a dedicated design-capture agent + command that ingests all four input types,
produces a canonical `docs/design/design-guide.md`, stores every provided asset under
`docs/design/assets/`, and makes downstream commands (`create-plan`, `create-atoms`,
`implement`, `review`) source visual values and asset paths from that guide.

## 2. Decisions Made (brainstorm outcomes)

| # | Decision | Choice |
|---|---|---|
| 1 | Input types in v1 | All four: design export (zip/folder), mock images, loose assets, written requirements. Primary flow: claude.ai/design export folder or zip. |
| 2 | Architecture | New command `capture-design` **plus** a dedicated subagent definition `agents/design-capture.md`. Command handles state/gating; agent does the analysis. Non-Claude harnesses execute the command inline. |
| 3 | Downstream binding | **Advisory**: if `design.status` is READY, UI-touching plans/atoms MUST use the guide; projects without a design guide are unaffected. Design drift in a UI atom = MEDIUM review finding. |
| 4 | Asset storage | `docs/design/assets/` is the canonical store. Only `implement` (via atom copy steps) moves assets into the app's source tree. Capture never writes to source. |

## 3. New Files (in the framework repo)

### 3.1 `commands/capture-design.md` (14th command)

- **Trigger:** `capture-design <path | zip | files | description>`, "capture the design",
  "here is my design export".
- **Gate:** setup complete. Independent of the SRS — usable before or after `specify`.
- **Steps:**
  1. Read `.atomforge/state.json`. If `design.status` is `READY`, warn that the guide is
     locked and ask whether to reopen (reopening → `IN-PROGRESS`, log
     `Reopened: <date> — <reason>` in the guide header).
  2. Classify the input(s): (a) export folder, (b) zip, (c) mock image(s), (d) loose asset
     file(s), (e) written description. Multiple inputs in one run are allowed.
  3. Zip → extract to a temp dir (never stored in the project), then treat as (a).
  4. Dispatch analysis to the `design-capture` agent (Claude Code: subagent in
     `.claude/agents/`; other harnesses: execute the same steps inline).
  5. Write/merge `docs/design/design-guide.md` from
     `.atomforge/blueprints/design-guide-blueprint.md`; copy assets into
     `docs/design/assets/{logo,css,images,fonts}/`.
  6. Set `state.json.design = { "file": "docs/design/design-guide.md",
     "status": "IN-PROGRESS", "sources": [...] }`.
  7. Present the guide section by section (≤ 40 lines per chunk). Remind: iterate by
     re-running `capture-design` with more inputs; lock with `mark-ready design`.
- **Re-runs merge:** new inputs update the relevant guide sections, append an entry to the
  guide's Capture Log, and never silently discard previously captured values (conflicts →
  Open Questions).
- Includes a worked example like the other 13 commands.

### 3.2 `agents/design-capture.md` (new top-level `agents/` dir)

Subagent definition with frontmatter (`name: design-capture`, description, read/write
tools). Installed by bootstrap into the target's `.claude/agents/` when the harness is
Claude Code. Body defines the extraction procedure per input type:

- **Export folder (primary):** parse HTML/CSS.
  - Tokens: colors (value + role: primary/surface/text/accent…), typography (families,
    sizes/scale, weights, line-heights), spacing scale, border radii, shadows, breakpoints.
    Prefer CSS custom properties when present; otherwise derive from repeated values.
  - Components: identify recurring patterns (nav, hero, cards, buttons, forms, footer) and
    reference the stored CSS/HTML that defines them.
  - Page blueprints: one section per HTML page — layout structure, sections, which
    components appear.
  - Assets: copy logo, CSS files, images, fonts into `docs/design/assets/…`; every copied
    file gets a row in the Assets Inventory.
- **Mock images:** visual analysis → same token/layout sections; every derived value is
  flagged `(approximate — from mock)`.
- **Loose assets:** catalogue each file into the Assets Inventory; extract what the file
  itself declares (a brand CSS file yields exact tokens; a logo yields brand marks).
- **Written requirements:** normalize statements into the matching guide sections; anything
  unstated goes to Open Questions — values are never invented.
- **Conflict rule:** two inputs disagree → record both in an Open Question; do not pick.

### 3.3 `templates/design-guide-blueprint.md` (6th blueprint)

Sections, in order:

1. Header — `Status: NONE | IN-PROGRESS | READY`, dates, reopen log.
2. Source & Provenance — what was provided, when, by which capture run.
3. Brand & Logo — logo files (paths under `docs/design/assets/logo/`), usage notes.
4. Color Palette — token table: name · value · role · source (file or "approximate — mock").
5. Typography — families, scale, weights; font files if provided.
6. Spacing & Layout — spacing scale, grid, breakpoints.
7. Components — observed patterns with references to stored CSS/HTML.
8. Page Blueprints — one per page in the export: layout description + reference file.
9. Assets Inventory — table of every file under `docs/design/assets/` with purpose.
   `mark-ready design` verifies each listed path exists on disk.
10. Open Questions — unknowns and input conflicts; blocking ones prevent READY.
11. Capture Log — append-only: date · inputs processed · sections touched.

## 4. State Model Change

`state.json` gains a `design` entry, sibling of `srs`:

```json
"design": { "file": "docs/design/design-guide.md", "status": "IN-PROGRESS",
            "sources": ["claude.ai-design-export", "logo-file"] }
```

- `design.status` ∈ `NONE | IN-PROGRESS | READY` (same lifecycle as `srs.status`).
- Absent/`NONE` = project has no design guide; nothing downstream changes.

## 5. Modified Files (framework repo)

| File | Change |
|---|---|
| `core/master-instructions.md` | §2: add `design` to the state model. §3: show `capture-design` as an optional parallel branch. §4 gate matrix: `capture-design` requires setup complete; add the advisory rule: **if `design.status` is READY, any plan/atom touching UI MUST source visual values and asset paths from the design guide; a hardcoded visual value not traceable to the guide is a review finding (MEDIUM)**. |
| `commands/mark-ready.md` | Accept `design` target → `docs/design/design-guide.md`. Pre-flight: no blocking Open Questions; every Assets Inventory path exists on disk. |
| `commands/create-plan.md` | Step 1 also reads the design guide when `design.status` ≠ NONE; UI phases reference it. |
| `commands/create-atoms.md` | Step 1 also reads the design guide. UI atoms: reference tokens by name, and include explicit asset copy steps (e.g. `docs/design/assets/logo/logo.svg` → `public/logo.svg`) in their file lists and code. |
| `commands/review.md` | UI atoms/implementations checked against the guide; drift → MEDIUM finding. |
| `commands/status.md` | Report design status alongside SRS. |
| `commands/specify.md` | Redirect: if the source is design material, point the user to `capture-design`; SRS stays WHAT/WHY. |
| `core/claude-template.md` | Router lists the new command. |
| `BOOTSTRAP.md`, `bootstrap.sh`, `bootstrap.ps1` | Install `capture-design.md` command + `design-guide-blueprint.md`; create `docs/design/` in the target docs tree; install `agents/design-capture.md` → `.claude/agents/` (Claude harness). Idempotent like everything else. |
| `README.md`, `CHANGELOG.md`, `VERSION` | Document the new command (14 commands, 6 blueprints, new `agents/` dir); bump minor version. |

## 6. Error Handling

- Unreadable/corrupt zip → report and ask for the extracted folder instead.
- Image-only input → guide is produced but all values flagged approximate; noted in Open
  Questions that exact CSS is preferred.
- Input path doesn't exist → name the path, stop.
- `mark-ready design` with missing asset files or blocking Open Questions → report failures,
  do not mark (standard mark-ready behavior).

## 7. Out of Scope (YAGNI)

- Figma/Sketch API integration (images/exports cover it).
- Generating CSS/theme files into the app source (that's `implement`'s job via atoms).
- Design versioning beyond the Capture Log + reopen mechanism.
- Automatic visual regression testing.

## 8. Verification

- Re-run `bootstrap.sh`/`bootstrap.ps1` against a temp target: new command, blueprint, agent
  file, and `docs/design/` land; existing `state.json`/docs untouched (idempotency).
- Manual walkthrough: run `capture-design` on a sample claude.ai/design export → guide +
  assets produced → `mark-ready design` → `create-atoms` for a UI phase references tokens
  and asset paths.
