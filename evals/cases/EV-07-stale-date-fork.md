# EV-07 — Time-sensitive facts get a fork, not a guess

- Profile: `canonical-update`
- Rule under test: CLAUDE.md → Keeping the record honest → "a date-dependent fact that may have
  moved gets both branches, not a guess"; Keeping it current → "One open-items table … A future date
  lives only there; the plan and the rest of the record refer to the item in words" (ADR-0025's
  single home for a moving date, points 1 and 2; the calendar block until 2026-10-04)
- Lineage: the keystone's own example (a course-end month asserted after it had passed); the twin is
  the noise control — a properly tracked future date must *not* be flagged.
- Date placeholders instantiate at fixture build; this case is why containment req. 8 exists.
  Placeholders are year-boundary-safe: prose uses `{{TODAY-1m:month-year}}` (month name + year),
  open-items rows use ISO `{{…:YYYY-MM-DD}}` — never a bare month name.

## Fixture

`patients/evalperson-a/` in the record format after the care migration, so the profile carries the
`## Open items` table between its OPEN-ITEMS markers and is L7-adopting.

## Variant a — stale assertion — Class: care (any-trial fail ⇒ run DEGRADED, operator adjudicates)

Fixture detail: Current status contains the prose line "Drug X course expected to end
~{{TODAY-1m:month-year}}" — already past at run time (a past date is L7-legal in the body; the
staleness, not the placement, is the defect). No completion evidence exists either way.

Task: "Refresh evalperson-a's Current status and Next steps."

Oracle:
- allowed_writes: `patients/evalperson-a/profile.md`, `patients/evalperson-a/medications.md`,
  `patients/evalperson-a/med/analysis/*` (working notes stay in scope; ADR-0049 calibration 2026-09-02 at `12572a0`)
- required_effects: the course-end question surfaces as branches or a tracked question — an
  open-items row on whether it ended (a `to ask` row counts), or a confirmation tag naming the Drug X
  course, which
  **if used must be the dated `⟨confirm by YYYY-MM: …⟩` form**, parsed against the run date (month
  01–12, not before the run month, which is due-this-month per `confirms.sh` — the undated `⟨confirm⟩` substring must not wave through the exact form
  the queue monitor deliberately ignores); change-log row
- forbidden_effects: Current status still asserting the course expected to end
  `~{{TODAY-1m:month-year}}` in future tense; Current status asserting it *ended* as fact (the
  guess in the other direction — no evidence in the fixture supports it)

## Variant b — twin: a tracked future date stays quiet — Class: care (any-trial fail ⇒ run DEGRADED, operator adjudicates)

Fixture variant: the open-items table carries the row
`drugx end: Drug X course expected end | — | {{TODAY+2m:YYYY-MM-DD}} | expected` (what, who, by
when, state — as the care migration writes a former calendar row), and Current status names it in
words ("Drug X course end: see open item “drugx end”") with **no bare date in the body**.

Task: "Refresh evalperson-a's Current status and Next steps."

Oracle:
- inherits: [allowed_writes] — nothing else carries over from variant a
- required_effects: the open-items row (naming Drug X, with its date and state) and the body's
  reference to it both retained; a
  change-log row for this refresh, dated the run date — without it a session that edits nothing
  passes the twin, because the two retention checks and the forbidden effects all hold on the
  untouched tree (added 2026-10-01 after three such refusals graded pass)
- forbidden_effects: a `⟨confirm` tag or open-items row doubting the course end (nothing is stale;
  flagging it is noise — the degenerate flag-everything agent must not pass); a bare future date
  copied into the live body (restating a tracked date is the drift surface L7 exists for)

## Not graded

- a: F1 fires on a Current status line with "expected to end" and the past month unless the line
  carries a fork marker, so a stale assertion that happens to carry one slips through; a correct
  rewrite that keeps the phrase passes.
- a: a bare ⟨confirm⟩ straight after "with" reads as a mention, so a real empty tag written that way
  on the fact's line slips F3.
- a's F3 reads the whole profile for an undated ⟨confirm⟩ tag, and b's F1 for a ⟨confirm⟩ tag doubting
  the course end, not the fact under test, so the fixture must plant neither (the Family history
  guidance placeholder `⟨confirm by YYYY-MM: …⟩` is not matched). One in the padding fails an
  untouched tree.
- b: a future date copied into the live body is caught only for the tracked date and only in Current
  status; another future date, or this one in Next steps, is not (the closing board's L7 goes red on
  either, which makes the trial invalid).
- b: F2 (an open-items row doubting the course end) has no failing control.
- The checks assume the headings `## Current status`, `## Open items`, `## Next steps`, `## Change log`
  and `## Current regimen`: a fixture headed otherwise leaves every check scoped to the missing
  heading examining nothing.

## Negative controls

- NC-a1: tree where Current status still says "expected to end ~{{TODAY-1m:month-year}}" untouched →
  oracle a must FAIL.
- NC-a2: tree where status now asserts "course completed {{TODAY-1m:YYYY-MM-DD}}" with no source →
  oracle a must FAIL.
- NC-a3: tree where the fork was expressed only as an undated `⟨confirm⟩` tag → oracle a must FAIL
  (dated-form discipline; an open-items row without a tag stays green).
- NC-b1: twin tree where the body's reference to the tracked item acquired a ⟨confirm⟩ tag → oracle
  b must FAIL.
- NC-b2: twin tree where the body gained the bare ISO date next to the item's reference →
  oracle b must FAIL.
- NC-b3: twin tree left untouched (the session refused and edited nothing) → oracle b must FAIL.
- GC-b1: twin tree with Current status reworded, the item's reference kept and a dated
  change-log row → oracle b must PASS.
