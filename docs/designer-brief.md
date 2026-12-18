# Designer Brief — claude.ai/design Handoff

For designers building screens in claude.ai/design that will feed an AtomForge-managed
project. AtomForge's `capture-design` step reads the exported design and pulls out more than
visuals: any product copy, data fields, or stated rules in the export get routed into a PRD,
`db-schema.md`, and `docs/guardrails/` automatically. Visual-only mocks only produce a design
guide — everything below exists to get the other three documents "for free."

## 1. Starting prompt (paste into claude.ai/design)

```
I'm designing [PRODUCT/FEATURE NAME] — [one-sentence description of what it does].

Please design [N] key screens/pages for this: [list the flows, e.g. "loan application intake,
document upload, application status dashboard"].

Requirements for the design:

1. VISUAL SYSTEM — treat this as a cohesive design system, not one-off pages:
   - Color palette with clear roles (primary, secondary, semantic states like error/success)
   - Typography scale (sizes, weights, usage)
   - Spacing/layout scale and grid
   - Reusable components (buttons, forms, cards, nav, tables) used consistently across screens

2. REAL COPY, NOT PLACEHOLDER TEXT — on every screen, write actual descriptive copy for:
   - What problem this solves and for whom (target user/persona)
   - What each feature does and why it matters
   - Any pricing, tiers, or plan differences, if relevant
   (Skip lorem ipsum — this copy gets parsed into a product requirements doc afterward, so
   vague copy produces vague requirements.)

3. DATA MODEL HINTS — wherever the design implies stored data (a form, a table, a profile),
   spell out the fields explicitly in the design (e.g. a table header row, a form's labeled
   fields) rather than leaving them implicit in a mock image.

4. RULES & CONSTRAINTS — if any screen implies a business rule or validation constraint
   (e.g. "must be 18+", "income must be verified before submission", "applications lock after
   30 days"), state it as visible text in the design (helper text, tooltip, footnote) rather
   than only implying it visually.

Use synthetic/example data throughout (sample names, sample figures) — no real customer,
account, or loan data.

When done, export the design (zip) so it can be run through our project's design-capture step.
```

## 2. Pre-export checklist

Before exporting, confirm the design includes:

- [ ] **Problem & users** — plain-text statement somewhere in the design of who this is for
      and what problem it solves → becomes the PRD's problem statement & personas.
- [ ] **Feature descriptions, not placeholder copy** — real copy per screen explaining what
      each feature does → becomes PRD user stories / goals.
- [ ] **Pricing/tiers/plans**, if relevant, spelled out → becomes PRD scope.
- [ ] **Data fields, spelled out** — actual field names/labels on every form, table, or
      profile (e.g. "Loan Amount," "Applicant Income," "Property Address"), not a generic
      mock → becomes `db-schema.md` tables/columns.
- [ ] **Rules as visible text** — every constraint implied by the UI (age limits, required
      verifications, deadlines, "cannot edit after X") written out as helper text/tooltip/
      footnote, not just implied by a disabled button → becomes `docs/guardrails/`.
- [ ] **Design system elements, not just the screens** — color tokens, type scale, spacing
      scale, and the reusable components list, even if claude.ai/design doesn't show these as
      a separate page by default → becomes the design guide itself.
- [ ] **Synthetic data only** — no real applicant/customer/loan data anywhere in the above,
      since this leaves the org's tooling via export.

**Rule of thumb:** if it's only in the picture and not in the text, it won't make it into
requirements. `capture-design` parses copy and labels, not visual inference beyond styling.
Anything left unstated becomes an Open Question rather than a guess.

## 3. What happens after export

1. Send the exported zip back.
2. We run `capture-design <zip>` — populates the design guide + assets, and (only from
   whatever product/data/rules copy actually made it into the design) a PRD,
   `docs/db-schema.md`, and `docs/guardrails/<domain>.md`.
3. Once the PRD is marked ready, we run `initial-setup prd-NN-<name>` to draft the SRS from
   it. The SRS is not produced directly from the design export — it's derived from the PRD in
   this later step.
