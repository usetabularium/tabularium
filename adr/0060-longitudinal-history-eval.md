# ADR-0060 — Longitudinal eval: does a maintained record beat one session over the raw history?

- **Status:** Rejected 2026-12-06 (proposed 2026-10-01)
- **Date:** 2026-10-01
- **Deciders:** operator (+ assistant)
- **Migrated under ADR-0061: 2026-11-01** (source revision `12572a0`; the amendment history is in
  git).

## Context

The comparison of Tabularium with the same model without it (ADR-0049 point 17) covers contained
tasks: one person, one task, one session. The operator's hypothesis (2026-10-01): the method earns
its keep in keeping a long history current and answering from it. This record proposed an eval of
that: questions answered from a record Tabularium maintained across sessions, against one plain
session reading the raw documents.

## Decision

No long-history eval is built (operator, 2026-12-06). Probes of the plain arm came first. Pages had
neutral names in shuffled order and each session got the bare question.
- Invented history, 28 documents (the size of real use): 12 of 12 answers right, every page read,
  about $0.26 a question. 3 of about 90 cited pages were wrong, in 2 replies.
- Invented history, 200 documents over 18 years: 6 of 6 right, every page read, about $1.55 a
  question. 12 cited pages were wrong, in 5 of 6 replies.
- One real history of scanned pages, keyed from its pages and checked by the operator where answers
  differed: plain replies 9 of 10 right, no wrong citation; the maintained record 6 of 6. A plain
  session cost about $2.60 to $3.50 a question.

In these probes a plain session answered almost every question right from the raw pages alone.
Whether a maintained record answers better stays unmeasured; the operator judged any gap too small to
be worth an eval. A maintained record may still save reading cost on real scans and keep sources sound
as the pile grows; neither was compared.

## Alternatives considered

- **The eval as proposed** (three arms, histories too long for one session): real histories fit one
  session, and at that size the probes left too little difference to measure.
- **A scored record arm**, on answers and cited sources: at real size the plain arm slipped in 2 of
  12 invented replies and 1 of 10 real ones, too few to compare without many more runs.

## Consequences

- Nothing is added to maintain; the probes left nothing in the tree.
- The finding is narrow: one model, small counts, one invented and one real history.
- Reopen when a real history passes about 100 documents, or on a real lapse in answering from a long
  history or in citing its source.
