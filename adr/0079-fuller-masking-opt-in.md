# ADR-0079 — Fuller masking is an opt-in step of private mode, measured on invented pages, never a promise

- **Status:** Accepted 2026-11-13 (operator); supersedes in part ADR-0029 points 13.4–13.6 and control C3 (their gate), and ADR-0077 points 3 and 4 (2026-11-15: a damaged tag widened the search; the marker line's refusals were not to grow); points 1, 2, 3, 5, 6 and 8 and point 7's "more is hidden" claim superseded by ADR-0081 2026-11-17 (one level)
- **Date:** 2026-11-13
- **Deciders:** operator (+ assistant)

## Context

Private mode masks one designated number before any page reaches the AI service. Its broad-masking half
(ADR-0029 point 13) waited for a benchmark round and a real-document check; on 2026-11-09 the operator
stopped automatic masking at the number. Later rounds on invented pages came close to every mark, and the
operator chose to judge the method against today's tool, which masks no names at all.

## Decision

1. **An opt-in step after the number's masking** (operator, 2026-11-13: a release candidate judged against
   today's tool, not against perfection; its release not gated on the next measuring round). A rules layer
   and a local model on the operator's Mac also mask names, dates of birth, addresses, phones, e-mails,
   other ID, case and visit numbers and barcodes. It is the method measured in rounds 3 to 6, frozen as
   round 6's variant, and the benchmark calls the shipped code. It only adds masks and holds: a page is
   never less masked than by the number alone.
2. **Switched on per person by one exact tag** on the private-mode line, the operator's decision; the session
   passes one option. Polish pages only until the US page's whose-page check is measured.
   **One structural rule reads the private-mode line, for this tag and the number tag** (operator,
   2026-11-15: "One structural rule for both tags"): every ⟨…⟩ token on it is read by its head and must be a
   known tag in its exact form; an unknown head, another form or a bracket that does not close on the line
   refuses the run and reds the board until the line is fixed. Words outside brackets carry no machine
   meaning and are never refused. A misspelt number tag no longer widens the search; no tag at all still
   searches every row.
3. **Refuse, never fall back:** a tagged run on a Mac where the model is missing, silent or not the measured
   weights does not start; the message names the decision (start or install the model, or remove the
   tag). Number-only private mode stays for a Mac that cannot run the model (operator, 2026-11-13).
4. **Whose page it is stays checked locally:** a page that contradicts the person holds with a question to
   the operator, never a refile. A reply that cannot be read holds the page. Holds use the existing flags and
   gate; the operator's look-over stays the one approval step.
5. **It compares each page with the person's kept details**, read from their identity file: at least a name
   and a date of birth, or the run is refused; the input never carries the whole national number, and is
   measured before any tag. Pillow is one extra install, for fuller masking only (operator, 2026-11-14:
   "Confirm both").
6. **Medical text masked by mistake** is freed by the operator's number-only rerun of that document,
   recorded like any rerun.
7. **Claims:** experimental; measured on invented pages; not promised that nothing personal reaches the AI
   service; promised that more is hidden than by the number alone and that every page passes the operator's
   eyes.
8. **Later step, its own change: fuller masking becomes private mode's default** once the re-measure confirms
   the shipped path, where its prerequisites hold (Polish papers, a kept name and date of birth, a Mac that
   runs it); number-only otherwise, or on the operator's word (operator, 2026-11-15). Until then it is opt-in
   behind the tag.

## Alternatives considered

- Fall back to number-only with a flag when the model is missing: a page would look masked at the look-over.
- Keep the ADR-0029 gates (round 4 on two seeds, a real-document check): replaced by the operator's ruling;
  the real-document check stays recommended, his choice.

## Consequences

- Needs Ollama with the pinned model, zbar and Pillow; about a minute a page; more pages held; smaller Macs untested.
- A change to the prompt, the model or the frozen settings is a new method and needs a new measuring round.
- A relative's own document may pass the whose-page check: a stated limit.
