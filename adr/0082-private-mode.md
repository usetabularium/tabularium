# ADR-0082 — Private mode: masked on this Mac and approved by the operator before any AI-service pass

- **Status:** Accepted 2026-11-28 (operator)
- **Date:** 2026-11-28
- **Deciders:** operator (+ assistant)
- **Supersedes:** ADR-0062, ADR-0068, ADR-0069, ADR-0073, ADR-0074, ADR-0075, ADR-0076, ADR-0077,
  ADR-0078, ADR-0079 and ADR-0081 wholly; ADR-0029 in part (its point 11, the guard locator rule,
  and point 14, ordinary intake, stand)

## Context
Some operators need a person's national number and other personal details kept from the AI service
while the AI still reads that person's documents. Every call to the service sends its input there,
so a session's discipline cannot meet that need: the value must be absent from the bytes sent.

## Decision
Each point is the rule; the named file owns how it is done and where it stops.

1. **What it is.** An experimental setting per person. Only the operator switches it on; intake
   mentions it once and never sets it. Nothing taken from a page goes to the AI service until it is
   masked on this Mac and the operator has approved it. Every page needs the operator's look-over
   before approval; the tools record the approval and cannot tell whether the look happened
   (operator, 2026-11-17). Owner: `tools/private-mode/README.md`.
2. **Less exposure, not anonymity.** The handle, the age worked out locally and the clinical context
   stay visible. An existing person keeps their handle, its earlier exposure acknowledged; an alias
   is offered at intake; a handle is never randomised or renamed. Owner:
   `tools/private-mode/topics/kept-details.md`.
3. **Priorities.** Record quality outranks masking: where a mask would hurt the record the session
   asks, and a page that cannot be masked safely waits. Keeping each person's record apart outranks
   masking more: what shows that a page may be someone else's stays visible to the operator, whose
   word decides. Owner: README → *Priority order*.
4. **Exact tokens decide.** The marker on the profile's private-mode line switches it on. Every
   bracketed tag on that line must be a known tag spelled exactly, or the tools refuse; words beside
   the tags mean nothing to them (operator, 2026-11-10; 2026-11-15). Owner:
   `tools/private-mode/id_schemes.py`.
5. **Which number.** A tag on that line names the person's number from one shared list (operator,
   2026-11-01). Detection code ships only for listed numbers; another one arrives as a new row with
   its detection, tests and a measured page round (2026-11-13). A number not on the list takes the
   key `unlisted`: the operator covers it by hand before scanning, and the look-over is the only
   check of that (operator, 2026-11-09; 2026-11-10). Owner: `tools/private-mode/numbers/<key>.md`.
6. **One level.** On, it attempts every supported kind of detail on pages, with no choice between
   kinds, and swaps recorded values it can match for placeholders in the working record. Neither
   promises that every detail is gone (operator, 2026-11-17). Off, it masks nothing new.
7. **Kept details.** Recorded values live in an identity file on this Mac. The operator records
   them through a local form or the terminal, never through the chat; masking refuses until the
   file holds a name and a date of birth. The number itself is never typed: the Polish number's
   prefix is worked out from the date of birth, and a number with no date inside is read from a
   page, checked by the operator against its picture, and recorded only when masking finds it
   again. Each kept detail counts from the day it was recorded: the working record is always
   searched for it, other in-scope text from that day on; the number has no such date (operator,
   2026-11-07; 2026-11-09; 2026-11-17). Owner: `tools/private-mode/topics/kept-details.md`.
8. **Masking.** A rules layer and one of two measured local models mask each page, for Polish or US
   papers. Another model or a missing tool refuses the run before any page is processed; a model
   failure on a page leaves the rules layer's masks and holds that page for the operator
   (2026-11-13; operator, 2026-11-17). Every run uses every rule. A detected sign that the page is
   someone else's holds it for the operator's answer; the tool never refiles. A mistaken mask is
   answered by the operator reading the original and reporting the value, not by a run with fewer
   rules (operator, 2026-11-17). Owner: `tools/private-mode/topics/masking.md`.
9. **The gate.** A held page waits. A clean run is never approval: the operator's recorded approval
   binds the page set and its masking generation, and the session verifies that set immediately
   before each AI-service pass (2026-07-10; 2026-07-14; 2026-07-17). A filed masked page is outside
   that check: the ownership ledger catches later changes, and the filing procedure admits only
   pages that passed the gate (operator, 2026-11-07). Owner: `tools/private-mode/topics/pipeline.md`.
10. **Measured method.** A change to the prompt, the model or the frozen settings needs a new
    measuring round first. A check on real documents stays recommended at the operator's choice and
    gates nothing (2026-11-13). Owner: the development repository's masking README (it does not ship).
11. **One route in.** Pages come only through the person's intake tray, after the profile is read
    in a step of its own (2026-09-29). A chat attachment is refused: the session says what reached
    the service, uses nothing from it and links the tray (operator, 2026-09-17; 2026-10-26). If the
    identifier reaches a session anyway, the session stops and ends without repeating or hashing
    it; a disclosure cannot be undone. Owner: README.
12. **Handouts.** For a private-mode person the verifier never opens an original. Where details
    besides the number are kept, or that cannot be established, it checks from text; otherwise it
    opens the filed masked page (operator, 2026-11-07; 2026-11-09). A final render that fills
    placeholders in locally has no plain-text fallback when it fails.
    Owner: `_templates/handout-verifier-prompt.md`.
13. **What holds it.** The pipeline's refusals and gates; guard L10, which searches the record's
    text for the person's number shape and recorded values and reds inconsistent private-mode
    state, printing categories only (2026-09-27); and the read guard, a Claude Code hook that
    refuses recognised reads of protected originals, of the identity file and its form, and of
    protected handout outputs (2026-09-29; operator, 2026-11-07). Each has stated limits. Owners:
    `checks/README.md`, `tools/claude-hooks/README.md`.
14. **Switching off** is the operator's decision, made with the off command: the marker is replaced,
    originals in the person's record become readable, masked copies, placeholders and the identity
    file stay, and nothing new is masked (operator, 2026-11-17). Owner: `topics/kept-details.md`.
15. **Care-only installs** need neither the external token registry nor its identifier-pattern
    file; they still use per-person identity files, and relay and export stay refused without the
    external files (operator, 2026-11-07). Where those files exist, only the operator edits them,
    outside any session (operator, 2026-09-14). Owner: `checks/topics/relay-and-export.md`.

## Alternatives considered
- Prompt discipline alone (rejected 2026-07-04): the value must be absent from the bytes.
- An intake-tray rule for every session (rejected 2026-09-17): it taxed all to protect one.
- One fixed number shape (2026-07-04 to 2026-11-05): silently wrong for another country's number.
- No tag means the first row (2026-11-05 to 2026-11-10): fails narrow once a second row ships.
- "Number not on the list" said in prose (2026-11-08 to 2026-11-10): prose lowered protection.
- A damaged tag refused by pattern (rejected 2026-11-10): patterns never converge.
- Pages wait for an unlisted number (2026-11-05 to 2026-11-10): no route for most countries.
- A typed whole number with no date inside (dropped 2026-11-09): a typo goes unchecked.
- Unshipped number engines kept dormant (removed 2026-11-13): code that could not run.
- A second level by tag with a cutover date (2026-09-30 to 2026-11-09): a detail added later
  forced edits to earlier history.
- Kinds chosen from a tick-list (2026-11-09 to 2026-11-17): two setups and a weaker default.
- Fuller masking as an opt-in tag (2026-11-13 to 2026-11-17): two rule sets and a weaker default.
- A further benchmark round and a real-document check as gates (2026-09-30 to 2026-11-13): replaced
  by judging against the tool of the day.
- Fewer masks when the model is missing (rejected 2026-11-13): the page would look masked.
- Freeing a wrong mask by a number-only rerun (2026-11-13 to 2026-11-17): every run uses every rule.
- No page image for the verifier (2026-09-29 to 2026-11-07): misreadings reached the seal.
- A keyed signature on approvals (rejected 2026-08-09): its key would sit beside what it guards.
- Switching off with old originals kept closed (deferred 2026-11-17): changes several guards.

## Consequences
- Private mode costs a local model, supporting tools, local storage, processing time per page and
  the operator's review of every page, held ones included.
- It is measured on invented pages only. Masking can miss a detail or a sign that a page is someone
  else's, so the operator's look-over stays required.
- The read guard applies in Claude Code only; arbitrary copies, other apps and anything already
  pasted into a chat are outside it.
- Switching off makes the originals in the person's record readable; switching on again is not
  covered yet.
