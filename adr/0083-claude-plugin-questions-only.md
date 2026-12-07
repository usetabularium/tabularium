# ADR-0083 — The Claude plugin carries the rules for questions only

- **Status:** Proposed 2026-12-05
- **Date:** 2026-12-05
- **Deciders:** operator (+ assistant)

## Context

The folder install is the full product: records, guards, checks and the care contract in one care
folder. Someone who only wants care questions answered by Tabularium's rules has no lighter way
in. A Claude plugin can add rules text and agents to a session. The operator tied the portable core
(ADR-0057) to distributing Tabularium as a Claude plugin (2026-11-27).

## Decision

1. **Questions only.** The plugin makes a session answer care questions by a shorter statement of
   the care rules. It keeps no records and has no setup command; the folder install stays the only
   place records are kept (operator, 2026-11-29).
2. **Published only from the public repository, only on the operator's word.** A marketplace file
   there is its one channel. Before the first release the operator reads one priced run of the
   plugin against plain Claude, then says whether to publish; no pass mark is set (operator,
   2026-11-29 and 2026-12-05).
3. **First-version choices, which may change without a new record:** its contents (the rules text
   and a fact-checker agent), delivery by session-start hooks, and no directory listing, which
   waits until that directory's healthcare policy has been read.
4. **Beside a folder install** the plugin's rules text stays silent, since the contract already
   applies there; its fact-checker agent stays listed.
5. **Where it is supported** is decided by ADR-0057 point 4, surface by surface.

**What settles this proposal** (operator, 2026-12-05). It is accepted with the operator's word to
publish, after he has read the run of point 2.

## Alternatives considered

- **The full product inside the plugin** (2026-11-29): install, update and the two-instance split
  would all be reworked.
- **A setup command in the plugin** (2026-11-29): a second install path to keep tested.
- **A pass mark for the run** (2026-12-05): a run of this size cannot support one.
- **Fixing contents, delivery and listing for good** (2026-12-05): each later change would need a
  new record.

## Consequences

- The care rules exist in two wordings, the contract and the plugin's text, and no check holds
  them together. `contributing/documentation.md` says a change to a care rule names both.
- Until the run nothing about the plugin is measured, and the run covers the emergency rule on
  headless Claude Code only.
- What a release published stays public (ADR-0066), and the plugin's text changes only with a
  release.
- A surface without session-start hooks gets no guaranteed emergency rule.
