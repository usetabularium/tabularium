# ADR-0078 — Private mode drops the Czech/Slovak and French number engines it never shipped

- **Status:** Accepted 2026-11-13 (operator); supersedes in part ADR-0062 point 5 (the Czech/Slovak and French numbers as planned follow-ups)
- **Date:** 2026-11-13
- **Deciders:** operator (+ assistant)

## Context

ADR-0062 point 5 planned three numbers after the Polish one: the US, the Czech/Slovak and the French.
All three were built in the masking tool, but only the US row was measured on rendered pages and
shipped; the other two engines stayed in the code with their rows off the number list, so the tool
refused their keys. Code that cannot run still has to be read, reviewed and kept passing its tests.

## Decision

1. The masking tool carries detection only for the numbers on the list: today the Polish and the US
   one. The Czech/Slovak and French engines, their labels, the French printed-code hold and their
   tests are removed (operator, 2026-11-13: "cut the unused Czech/Slovak and French number code in the
   same release").
2. Such a number is offered again only as a new row with its detection, unit cases and a rendered page
   round, as ADR-0062's *Consequences* describe for any country. Until then it is an unlisted number,
   covered by hand (ADR-0076, ADR-0077).

## Alternatives considered

- Keep the engines dormant until a page round passes them: unmaintained code beside the shipped path,
  with no date for that round.

## Consequences

- Less code in the one tool every private-mode page passes through; nothing changes for a shipped key.
- Bringing either number back starts from git history and needs its page round first.
