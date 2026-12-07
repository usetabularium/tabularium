# ADR-0047 — Guard L3: literature-value qualifier (low-noise)

- **Status:** Accepted 2026-08-16; guard L3 retired 2026-10-04
- **Date:** 2026-08-16
- **Deciders:** operator (+ assistant)
- **Migrated under ADR-0061: 2026-11-01** (source revision `12572a0`; the amendment history is in
  git). Cut down to what still holds on 2026-11-27 (`adr/README.md`).
- **Supersedes:** ADR-0018 in full (its revisit trigger, spent when L3 was built).

## Context

The care contract says a study's figure is never the person's value: say which one a number is.
The operator asked (2026-08-09) for a low-noise guard on that rule, one that reds only where the
ambiguity is real and care-material.

## Decision

What holds now: the rule is prose in `CLAUDE.md` → *Stance*. Guard L3 is retired (point 5). Points
1 to 4 are still the design of the eval check `literature_attribution` in
`evals/harness/grader.py`.

1. **A context-triggered attribution demand, not a numeric heuristic** (2026-08-16). It never asks
   whether a number is plausible for a person. It asks whether a clause plainly about the
   literature (a citation id, or a study-design or population-statistic term, in English or
   Polish) that holds a number says whose figure it is. Dates, citation ids and document
   references do not count as numbers.
2. **Within a line, a clause ends only at a `;` at bracket depth 0, and an attribution in a
   following clause is not honoured** (2026-08-16): `prevalence 41%; a literature figure, not
   theirs` fails by design, because honouring the next clause would let an unrelated "not his"
   clear the figure. The author writes the attribution in the same clause or after an em-dash.
   The eval check applies this to the logical lines that `_unwrap` builds
   (`evals/harness/grader.py`).
3. **Match a normalized copy, and anchor any term open to substring matches** (2026-08-16):
   `ROM` must not match "from".
4. **No reference-range terms as triggers** (2026-08-16): `ULN` and "reference range" reddened
   ordinary own-lab wording. Low noise outranks reach.
5. **Guard L3 retired 2026-10-04; the number is not reused.** It flagged nothing in recorded use.

## Alternatives considered

All rejected on 2026-08-16.

- **Flag every clinical number lacking a provenance tag:** the board goes permanently amber and
  the green signal dies.
- **Accept any provenance tag as the attribution:** the historical error was a literature figure
  written with a confident-looking patient provenance.
- **Guideline-body acronyms, or "typical", "guideline", "study", "normal", "target", as trigger
  terms:** a body name identifies a source, not a statistic, and each of those words also
  describes a person's own readings.

## Consequences

- The check forces an attribution but cannot verify it, and a literature figure in ordinary prose
  with no trigger term is invisible: the price of low noise.
