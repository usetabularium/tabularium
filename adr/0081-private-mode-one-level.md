# ADR-0081 — Private mode is one level: on, it masks every personal detail it is proven for; off, nothing new

- **Status:** Accepted 2026-11-17 (operator); supersedes in part ADR-0079 points 1, 2, 3, 5, 6 and 8 and
  point 7's claim that more is hidden than by the number alone, and ADR-0029's number-only scope and its
  chosen kinds of kept details
- **Date:** 2026-11-17
- **Deciders:** operator (+ assistant)

## Context

Private mode had two levels: number-only, and fuller masking as an opt-in tag (ADR-0079), with the kept
details chosen kind by kind. The re-measure of the shipped path passed on Polish pages and, with one
stated friction, on US pages. Two levels meant two rule sets and a weaker default.

## Decision

1. **One level.** On, private mode masks every kind of personal detail the tool is proven for, on pages and
   in the record: the national ID, names, dates of birth, addresses, phones, e-mails, other ID and document
   numbers, case, visit and order numbers, barcodes and other personal details. Off, it masks nothing new.
   No choice between kinds (operator, 2026-11-17: "Everything only"; case numbers included, same day).
2. **Name and date of birth are always recorded** on this Mac, because masking compares each page with
   them; every other kind is kept when recorded. A name the handle spells is kept with a warning, never
   refused (operator, 2026-11-17).
3. **Its prerequisites are its own:** one of two measured local models and its tools, a recorded name and
   date of birth, Polish or US papers. The measured qwen3.5:9b runs when present, else its q4_K_M build by that
   exact tag, which setup installs; any other is refused, and the run log and manifest name the one that masked
   (operator, 2026-11-17: "Both, measured first"). Missing tools refuse turning it on; setup offers the install
   in one yes, with its size.
4. **The private-mode line decides the papers:** a line naming only the Polish number means Polish papers,
   only the US number US papers. When it names both, or a number not on the list, the session asks the
   operator per batch and passes the answer as one exact option (operator, 2026-11-17). Another language is
   refused until measured.
5. **A mask in the wrong place is never freed by a rerun.** The operator reads the untouched original and
   reports the value, recorded as their report. Every run uses every number rule (operator, 2026-11-17).
6. **Switching off opens everything** (operator, 2026-11-17: "Off opens originals"): one exact token takes
   the marker's place; the old originals become readable; masked copies, placeholders and the identity
   file stay; nothing new is masked; the operator restores details by hand from a list. To keep old
   originals closed, private mode stays on. Switching on again is not covered yet.
7. **The intake mentions it once, in one neutral line,** and never sets it.
8. **Claims:** experimental; measured on invented pages; nothing promised but that every page passes the
   operator's eyes. Another valid Polish national ID beside the label holds the page and the operator is
   asked whose it is, except one with the person's own date of birth, which the tool cannot tell from
   theirs (operator, 2026-11-17: "State it as a limit"); a namesake's page with the same date of birth may
   pass; the rules look for no other US number, so on US pages only the local model's reading says whose
   page it is; a namesake's document without a national ID may pass; the operator's word decides whose
   document it is. What ships is what was measured, for both papers (the re-reads and the prefix the
   benchmark used included).

## Alternatives considered

- 2026-11-13 to 2026-11-17: fuller masking as an opt-in tag over number-only private mode (ADR-0079),
  with kept details chosen kind by kind; replaced because two levels meant two rule sets and a weaker
  default.
- Switching off with the old originals kept closed: needs a record of what was filed while private mode
  was on and a change to several guards and the care contract; left for a later change.

## Consequences

- Every private-mode person needs one of the two local models (about 6.6 GB), zbar and Pillow, and about a minute a
  page; more pages are held, on US pages about one in twenty of the person's own.
- A change to the prompt, the model or the frozen settings is a new method and needs a new measuring round.
- Held by: the masking pipeline's refusals, the private-mode line's exact tokens (L10) and the read guard.
