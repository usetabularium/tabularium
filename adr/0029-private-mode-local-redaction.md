# ADR-0029 — Private mode (experimental): an operator-designated identifier never transits the API; local redaction + human gate before any model pass

- **Status:** Accepted (experimental) 2026-07-04; v2 record half accepted 2026-09-30, frozen
  2026-10-04, unfrozen for real persons 2026-10-28; v2 masking half proposed 2026-09-30, gated and
  frozen 2026-10-04; superseded in part by ADR-0062 2026-11-05 (point 7's fixed residue shape), and
  by ADR-0068 2026-11-07 (point 13.2's filling at the terminal), by ADR-0072 2026-11-08 (case
  dates on the registry), and by ADR-0075 2026-11-09 (points 13.1–13.3: the v2 tag, `dob=exempt`
  and the cutover date; one private mode), and by ADR-0079 2026-11-13 (points 13.4–13.6 and C3:
  fuller masking ships opt-in), and by ADR-0081 2026-11-17 (the number-only scope and the chosen kinds:
  one level), and by ADR-0082 2026-11-28 (all of it but point 11, the guard
  locator rule, and point 14, ordinary intake).
- **Date:** 2026-07-04
- **Deciders:** operator (+ assistant)
- **Migrated under ADR-0061: 2026-11-01** (source revision `12572a0`; the amendment history is in
  git). Cut down to what still holds on 2026-11-28 (`adr/README.md`).

## Context

This record first decided private mode; ADR-0082 now states that rule. Two decisions made here are
not about private mode alone and stand: how guard output names files (point 11) and how an ordinary
session asks for a document (point 14). The points keep their numbers, because code and docs cite
them.

## Decision

Where this record's other points are stated now. "Retired" means the rule no longer holds.

| Point here | Now |
|---|---|
| 1 (pipeline order) | ADR-0082 points 1 and 9 |
| 2 (detection from what is known of the number) | ADR-0082 points 5 and 7; `tools/private-mode/numbers/` |
| 3 (dates left out of detection) | The rule that the date of birth stays visible to the model is retired (ADR-0082 point 6); the Polish number detector still leaves date-formatted tokens out of its digit stream (`tools/private-mode/redact_ids.py`) |
| 4 (fail closed) | ADR-0082 points 8 and 9 |
| 5 (audit copies) | `tools/private-mode/topics/pipeline.md` |
| 6 (home of the component) | `CONTRIBUTING.md` → *Private mode is one component* |
| 7 (guard L10) | ADR-0082 point 13 |
| 8 (run states; approval bound to the page bytes) | ADR-0082 point 9; `tools/private-mode/topics/pipeline.md` |
| 9 (the token registry and the identifier's file) | ADR-0082 point 15; case dates: ADR-0072 point 4 |
| 10 and 15 (the private-mode session; chat attachments refused) | ADR-0082 point 11; `/private`: `tools/private-mode/README.md` |
| 12 (profile first; the read guard) | ADR-0082 points 11 and 13 |
| 13.1 (a second level, its exemption and cutover date) | Retired; ADR-0082 points 2, 4, 6 and 7 |
| 13.2 (the identity file; handouts filled in locally) | ADR-0082 points 2, 7 and 12; moving tokens: `checks/topics/relay-and-export.md` |
| 13.3 (what is kept, and from when) | ADR-0082 points 6 and 7 |
| 13.4 (masking by rules and a local model) | ADR-0082 points 8 to 10 |
| 13.5 (the model checked for, never installed; a number-only fallback) | Retired; `tools/private-mode/topics/setup.md` and `masking.md` |
| 13.6 (a check on real documents as a gate) | Retired as a gate; optional by ADR-0082 point 10 |
| C1 (read guard: identity file and handout outputs) | ADR-0082 point 13 |
| C2 (guard L10: kept values) | ADR-0082 points 7 and 13 |
| C3 (only the measured model weights) | ADR-0082 point 8 |

### Guard output

11. **The locator rule: guard output names the file, except in private mode** (operator-approved
    guard sweep, 2026-09-27). A red that withholds its locator names no file to act on, and the
    only reason to withhold is that a file name can carry a private-mode person's identifier. Every
    guard prints the tree-relative path, withheld only (a) inside a person folder whose profile
    carries the marker, or whose identity file keeps private mode on because no valid switch-off
    is recorded, or (b) where the owner cannot be established while anyone is private-mode or has
    an unreadable profile. The rule is board-wide,
    because a mis-named scan printed by another guard was the live route by which an identifier in
    a file name would have reached the service. Details taken from a source are withheld for the
    same owners; residue findings stay category-only. While anyone is in private mode, guard L5
    reports matching lines as counts and withholds their text and file names in person folders
    and the reference library (2026-10-25). Owner: `checks/README.md` → *Locator rule*.

### Ordinary intake

14. **In an ordinary session a document is dragged into the chat; a folder ask carries a link**
    (operator, 2026-10-25).
    - **Route.** In an open session, ask for the file dragged into the chat (or the tray, if the
      operator prefers); the tray stays for documents between sessions, for batches and for a
      private-mode person (ADR-0082 point 11). Sending it in that person's session says whose it
      is; a session of several people asks first; `--confirmed` still needs the operator's explicit
      word.
    - **What the client hands over.** A dragged file arrives as its own on-disk path, so the exact
      bytes are filed at A; a type the client cannot read passes as the path only. A pasted image
      is the client's own copy, sometimes reduced: an original (A) when it shows a document's page,
      its illegible values asked for as the document's own file. Another AI's answer stays an
      inference (C); pasted text is the operator's report (B).
    - **The link rule** is general: any folder the session asks the operator to use gets a
      clickable link (`CLAUDE.md` → *Reporting back*).
    - **If the client changes:** should a dragged file stop arriving as its own path, the tray is
      the route again for a PDF; should a misreading be traced to a reduced pasted image, a
      screenshot drops to a reading aid.

## Alternatives considered

- **Withholding locators where no private-mode reason requires it** (rejected 2026-09-27): a red
  that names no file cannot be acted on.
- **A household-wide inbox-first rule** (rejected 2026-09-17; not needed for the ordinary ask
  either, 2026-10-25): it taxed every session to protect one, and a session reads the profile
  before any document anyway.

## Consequences

- Guard findings normally name their files; where point 11 withholds, the operator finds the
  affected file locally.
- No guard holds the ordinary-intake ask: the failure is in a reply, which no board check sees;
  the eval case EV-15 measures it.
