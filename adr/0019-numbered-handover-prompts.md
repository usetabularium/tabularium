# ADR-0019 — Numbered, append-only handover prompts

- **Status:** Accepted 2026-06-13; retired 2026-10-04; superseded in part by ADR-0030
  2026-10-24
- **Date:** not recorded in its register row (the register was backfilled 2026-06-07)
- **Deciders:** not recorded for the original rule; the operator for points 1 to 3
- **Migrated under ADR-0061: 2026-11-01** (source revision `12572a0`; the amendment history is in
  git). Cut down to what still holds on 2026-11-27 (`adr/README.md`).

## Context

Prompts handed to Claude Code on the host were once numbered files in `cc-prompts/`. After the
2026-09-06 split that folder was a care-only record path, out of reach of the development instance.

## Decision

1. **`cc-prompts/` is frozen at 036 as care history** (operator, 2026-09-07): nothing is added or
   renumbered, and it is never exported. `checks/RECORD-SET` lists it as a record path.
2. **A handover has no number and no register** (operator, 2026-10-04). What it is now: ADR-0030
   point 6 and `contributing/documentation.md` → *Conventions*.
3. **`checks/PUBLISH-HOLD` is the sentinel that gates pushes** (operator, 2026-09-07). It keeps no
   ledger: the public repository's history records each push.

## Alternatives considered

- **Numbered, append-only `cc-prompts/NNN-<slug>.md` prompts with a register** (the original rule,
  2026-06-13; retired 2026-10-04): greppable and gap-evident, but the folder became a care-only path
  and a handover's outcome is in the pull request and git.

## Consequences

- A "handover N" in a tracked file names a note that no longer exists; its outcome is in the
  citing text, the ADRs and git (ADR-0030 point 6).
