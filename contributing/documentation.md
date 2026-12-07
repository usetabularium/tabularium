# Documentation, decisions and handovers

Read when: you add, move, rename or retire a doc; grow or split a doc a session loads whole; change
a fact other docs state, or remove a passage; add or change a rule in `CLAUDE.md`; write an ADR, a
proposal, a runbook or a brief for another session; state what an evaluation shows; make a
structural decision; or change an issue's status.

## Documentation map (where each kind of doc lives — for discoverability)
The [layout tree](instances.md#repository-layout--the-machinery) is the *folder* view; this is the *doc-kind* view — read it to know where a given
kind of writing belongs. One fact, one home; don't restate the same fact across docs.

### Current-state ownership

`docs/` is the maintainer's own: `docs/KNOWN-ISSUES.md`, `docs/ROADMAP.md`, `docs/FLIP-RUNBOOK.md` and the
rest are absent from an export. An adopter keeps the same kinds of list wherever suits them, for example
their repository's issue tracker, and reads each mention of them in this contract as that.

- **Issue status, acceptance criteria and closure evidence:** `docs/KNOWN-ISSUES.md` owns active
  issues, `docs/KNOWN-ISSUES-CLOSED.md` resolutions and `docs/ACCEPTED-RISKS.md` accepted risks. Move rows on state
  transitions; one authoritative row per ID. Routine backlog work reads only the active file.
  Consult a specific archived entry for subsystem changes or regressions; review accepted-risk
  triggers at release and relevant user/client/threat/access changes. Other docs cite the appropriate
  owner by ID, never copying a register row; they do not maintain another status list. These
  registers are DEV-local, so what they say about limitations stays off the remote; from a worktree,
  read them at `"$(git rev-parse --git-common-dir)/../docs/"`.
- **Required workflows:** `CLAUDE.md` for care and shared safety, `CONTRIBUTING.md` and its
  topic docs for building.
  `checks/README.md` owns tool usage and recovery instructions, and
  `checks/topics/relay-and-export.md` the operator's relay, registry and export procedures. Keep the
  detail a reader needs to act,
  and link to the owner for the rest.
- **Decisions and dated evidence:** ADRs hold decisions; change logs and pull requests hold dated
  evidence. These records describe what was decided or observed then; consult the current owner
  before treating a historical statement as today's instruction.

When changing a fact, update its owner and search for the affected claim and IDs in current guidance.
Replace duplicate status or implementation summaries with links; retain any action-critical warning.
Before removing a passage, verify that its unique rationale, constraints and evidence have a durable
home. An accepted ADR is not rewritten: a changed decision gets a new ADR that supersedes it
(`adr/README.md`, ADR-0061). Dated logs remain historical. Required
reconciliation of a template-derived per-person record (`profile.md`, `medications.md`, the handout
register) still follows the KI closure checklist and `CLAUDE.md` — these links do not replace
self-contained patient records or load development docs into care context. The policy docs under
`_templates/person/` are shared, not copied into a person's folder, so changing one needs no per-person
reconciliation.

| Kind of doc | Home | Notes / governed by |
|---|---|---|
| **Keystone / operating contract** | `CLAUDE.md` | always-read; the care rules and the patient-facing layout. Ships (abstract). |
| **Codex entry surface** | `AGENTS.md` | required by Codex/`AGENTS.md`-aware agents; points first to `CLAUDE.md`, which routes build work to `CONTRIBUTING.md` — never a content copy. Ships (abstract). |
| **Build contract** | `CONTRIBUTING.md` + topic docs in `contributing/` | read in a build session: the entry file holds what every build session needs and routes each task to one topic doc (*How this contract is split*). Ships. |
| **Per-person records** | `patients/<h>/` | the tree and what each part holds: `CLAUDE.md` → *Layout*. Local. |
| **Architecture decisions and proposals** | `adr/NNNN-*.md`, one file per decision, indexed in `adr/README.md` | why/when; one decision per file, superseded rather than amended (ADR-0061); Proposed distinguishes discussion from accepted policy. The index holds one line per decision (number, title, status); the reasoning lives only in the file. Ships. |
| **Release notes** | the annotated `vX.Y.Z` tag's message | ADR-0054; written once, in the [releases.md](releases.md) template. Never a file; no GitHub Releases in DEV. |
| **Confirmed system limitations** | `docs/KNOWN-ISSUES.md` (active); `docs/KNOWN-ISSUES-CLOSED.md` (resolved); `docs/ACCEPTED-RISKS.md` (accepted) | read per *Current-state ownership*; the active register owns lifecycle rules. DEV-local. |
| **Record set / instance tooling** | `checks/RECORD-SET` (tracked) + the untracked `.tabularium-instance`, `checks/FIREWALL-REGISTRY`, `checks/CARE-RELEASE`, `checks/CARE-EXCEPTION` | ADR-0050; one list, read by L19/L20, mirrored by `.gitignore`; `checks/install-instance.sh` writes the per-instance files. |
| **Product roadmap** | `docs/ROADMAP.md` | the tool's forward direction (privacy/durability, guards, templates). DEV-local. |
| **Runbooks, drafts and other private planning** | a named file in `docs/` (e.g. `docs/FLIP-RUNBOOK.md`) | DEV-local; before deleting one (*Conventions*), move any live decision to an ADR, `docs/KNOWN-ISSUES.md` or `docs/ROADMAP.md`. Retired record paths (`cc-prompts/`, `_archive/`) and the unused top-level `_inbox/`: the [layout tree](instances.md#repository-layout--the-machinery). |
| **Public-facing front matter** | `README.md`, `NOTICE.md`, `CITATION.cff`, `LICENSE`, `TRADEMARKS.md` | what a recipient of the skeleton reads. The `README.md` technical description owns what the project is technically; the `CITATION.cff` abstract follows it. `NOTICE.md` owns the intended-purpose wording; the README's intended-purpose statement stays in sync. Ships. |
| **Human orientation** | the public website, **https://usetabularium.com/how-it-works/** | ADR-0051: no tracked generated HTML here; humans orient on the website, agents on `CLAUDE.md`. |
| **Reference library** | `reference-library/` (README ships; index/lists local) | a cache of vetted citations, added as they are cited; two-tier verification. The index starts from `_templates/reference-index.md`. |
| **Session skills** (`/architect`, `/private`, `/update`, `guard-admission`) | `tools/claude-skills/<name>/SKILL.md` → installed to `.claude/skills/` | `/architect` and `/private` are pointers, never contracts: their rules live in `CONTRIBUTING.md` → *Opening a build session* and `tools/private-mode/README.md` → *Opening a private-mode session*. `/update` holds its steps (`contributing/releases.md` owns the release and adoption rules); `guard-admission` holds the admission test. Which trees get which: `tools/claude-skills/README.md`. **Ships**, file by file; adopters edit `/architect` for their own setup. |
| **On-screen interview capture** | `tools/interview_capture/` | ADR-0041; files on-screen answers word for word from the session transcript. The method: `_templates/person/med/sources/README.md` → *Filing on-screen answers*. **Ships.** |
| **Templates** | `_templates/` | profile / medications / handout scaffolds. `_templates/person/` holds the shared policy docs (the filing checklist and its topic pages, the capture guide, the intake-tray note), read from there in every person's session and never copied into a person's folder, and the handout register copied at scaffold. Ships. |
| **Live-session counts** | `tools/session_counts/` | counts-only report on live care sessions, run by the operator; command, limits and relay scan in its `README.md`. Tracked in DEV, **not exported**. |
| **Essence plugin** | `tools/claude-plugin/` | a Claude plugin for questions only: a session-start hook adds the care rules for answers without records (`essence.md`, held under the hook cap by its test), and adds nothing inside a folder install; plus a fact-checker agent. Details in its `README.md`; the root `.claude-plugin/marketplace.json` lists it. **Ships.** |
| **Behavioral eval** | `evals/` | ADR-0049; tests the *agent's* behavior on synthetic fixtures (`checks/` tests artifacts). Runs and contents: `evals/README.md`; what ships: the [layout tree](instances.md#repository-layout--the-machinery). |

"Ships" = in the publish ALLOW-list; "Tracked in DEV, not exported" = product held out of the export
until a deliberate promotion; "Local" = a `checks/RECORD-SET` path (gitignored + publish-DENY; lives
in CARE); "DEV-local" = untracked in the DEV main checkout's `docs/`, never exported.
`RECORD-SET` and the export script's ALLOW/DENY arrays are the two lists; `.gitignore` mirrors both —
guard L20 checks the RECORD-SET half, git history the export script's half.

## Conventions — the building lane

- **An ADR is for a decision that meets `adr/README.md` → *Essentials only*** (its own
  `adr/NNNN-*.md` file and a line in the index) — so we track why/when and don't relitigate. Any other
  change is explained in its pull request and commit; routine content edits stay in change logs.
- **Proposals stay durable and visibly proposed.** Substantial design reasoning and acceptance
  criteria live in tracked ADRs; discuss in their PRs, and conclude by accepting or rejecting the
  ADR. Merging a Proposed document does not accept its policy. A `docs/` runbook may point to it for execution but must not
  be a specification's only home.
- **Open work lives in `docs/KNOWN-ISSUES.md` and `docs/ROADMAP.md`** — one issue list. Findings go
  in the pull request body or a known-issue row; private planning (a runbook, a
  draft) goes in a DEV-local `docs/` file. A handover is the brief one session passes another — the
  files to read, the scope, the preflight, the deliverable, and any constraint that would do real
  damage if missed — plus the pull request body for what was done. Nothing goes to an inbox. Delete a
  runbook when its work lands.
- **A doc a session loads whole carries rules, not history.** `CLAUDE.md`, `AGENTS.md`,
  `CONTRIBUTING.md`, the docs they point to, topic docs and skills cost context in every session
  that reads them: state the current rule and at most a clause of why. A decision's longer rationale
  and dated operator rulings go to its ADR; a changed decision gets a new ADR. Other provenance and
  incident history go to the commit and pull request, which also keep the old wording.
- **A doc split by role** keeps an entry file (what every reader needs, plus one line per topic doc
  saying when to read it) and puts its topic docs in a folder of their own beside it, as
  `CONTRIBUTING.md` and `contributing/`, or `tools/private-mode/README.md` and `topics/`. Each topic
  doc opens with a `Read when:` line and does not restate the entry.
- **An evidence claim says what was measured, and where.** "Fewer detected lapses", "in these
  runs", "on synthetic records", the model named, the run's date or tag. Never "safer",
  "certifies", "proven", a patient outcome, or a trend across model sizes from two models. The
  method's aims may be stated as aims.
- **A change to `CLAUDE.md`'s emergency section** also recommends the emergency stress test's
  current-rule arm, with its cost (`evals/topics/emergency-stress.md`).
- **A change to a care rule in `CLAUDE.md`** names the essence plugin's rules text
  (`tools/claude-plugin/essence.md`) in its pull request and says whether that text changes too. No
  check holds the two wordings together.
