# ADR-0057 — A portable core with small agent-host adapters

- **Status:** Proposed 2026-09-12
- **Date:** 2026-09-12
- **Deciders:** operator (+ assistant)
- **Migrated under ADR-0061: 2026-11-01** (source revision `12572a0`; the amendment history is in
  git).

## Context

Most care rules, the record formats, the templates and most helpers do not depend on the agent
host. Host assumptions sit in a few places: how the rules reach a session, skill and hook wiring,
the tool names the read guard knows, the transcript format and the eval launcher. A converted
manifest proves neither equal behaviour nor equal protection on another host.

## Decision

1. **One core, small adapters.** The core is the care rules, record formats, templates,
   deterministic operations and eval scenarios. An adapter owns only what its host needs: how the
   rules reach a session, packaging, activation, tool-event translation, transcript reading,
   configuration and eval launch. Core files stay where they are; no framework or shared interface
   is built until two adapters need the same one.
2. **New core operations are host-neutral.** A new operation takes explicit inputs and a working
   root and returns a structured result and an exit status; a helper finds its own files relative
   to itself. Provider, model and host-tool names belong in an adapter or in tested configuration.
3. **No second care host** (operator, 2026-11-29). Records change only in Claude Code's main care
   folder; ADR-0071 covers sessions elsewhere. `AGENTS.md` stays a pointer to the contract and
   claims no support.
4. **A support claim is a test on that surface.** A host or surface is named as supported only
   after one real session there showed the whole rules text arriving (operator, 2026-12-05); a
   successful install shows nothing. Evidence of behaviour is the eval run on headless Claude Code,
   a proxy (ADR-0049 point 1). Hosts are never called equivalent.
5. **The Codex eval adapter stays disabled.** Enabling it needs two things first. One: an outer
   boundary over instruction discovery at startup, tools and subprocesses, shown by a fixed command
   run without a model through the launch wrapper itself, in which a read and a write outside the
   trial root and a tool's network call all fail. Two: a record that sets aside ADR-0049 point 5's
   file-tools-only launch for synthetic trials on that host (operator, 2026-12-05). A model that
   declines to try proves nothing, and there is no override. The work starts only on the
   operator's word. What it still needs: `evals/topics/codex-host.md`.

**What settles this proposal** (operator, 2026-12-05). It is accepted once two things are shown:
the plugin adapter (ADR-0083) has shipped with no core file changed, and an eval arm that loads the
plugin has run the shared emergency scenarios through the eval fixture and grader unchanged, with
only the launch differing. Both show the adapter boundary on one host and one model family, and no
more than that.

## Alternatives considered

- **Local ChatGPT Work or Codex as a second care host** (proposed 2026-09-12, declined
  2026-11-29): every guard and hook would have to be proven there again.
- **A rewrite around one provider's API, or one instruction stack per provider:** a new dependency,
  or drift.
- **A separate HOME as the Codex boundary** (2026-10-27): it isolates configuration, not reads.
- **A Codex trial under the unchanged contract** (2026-10-28): a correct refusal to edit would read
  as a portability failure; the operator approved a hashed, synthetic-only host note instead.
- **Setting aside the file-tools-only rule now** (2026-12-05): no boundary exists yet to stand in
  for it.

## Consequences

- No check holds points 1, 2 and 4; they hold by review.
- Even enabled, the Codex adapter cannot show which files a session read, so most core trials stay
  unverifiable there.
- With no second host, nothing shows that the rules carry to another model family.
