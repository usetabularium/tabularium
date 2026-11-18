# ADR-0080 — Inference first: a check on a model's output is proposed, and the operator decides

- **Status:** Accepted 2026-11-15 (operator)
- **Date:** 2026-11-15
- **Deciders:** operator (+ assistant)

## Context

A deterministic check on what a model writes is rigid where the model is not: it makes faults of its
own, and one for an unlikely failure is bloat to maintain. Reviews tend to add one for every failure
that can be imagined.

## Decision

Code reads a model's output through exact fields and holds on unusable data. Any further check is
proposed to the operator, who picks: cover now, test first, or leave (`guard-admission` skill,
question 6). Hard guards for confidentiality and record integrity are outside this decision.

Operator, 2026-11-15: "leave space for inference where we can prove it to do its work well enough";
"some scenarios are no-brainer to cover, some call for a test, other scenarios won't even justify the
spend associated with the test. Raise this to operator's decision."

## Alternatives considered

- Check every model output by default: faults and upkeep without shown benefit.
- Require evidence of failure before any check: blocks covering a likely, cheap case early.

## Consequences

Fewer checks, each with the operator's choice in the pull request that adds it.
