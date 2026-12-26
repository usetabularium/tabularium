# Private mode (EXPERIMENTAL) — local identifier redaction before any AI pass

> **Status: early experiment** — a working method under evaluation, not a guarantee. A session mentions it
> once at intake and never sets it; the operator asks for it (decision records: ADR-0029, ADR-0082). On, it
> masks the person's number and every other personal detail it is built for, on their pages and in the
> record; off, it masks nothing new.

Some operators mandate that a specific identifier — typically the patient's government identity
number — must **never transit the AI service's API**, even though the AI ingests the patient's
scanned documents. Every LLM/vision call transits the API, so: **nothing derived from a page (image
or text) is shown to the AI service until a local redaction pass has masked the person's details and a
human has eyeballed the result**; a local model on this Mac reads the page to mask it. Pipeline *order*
is the whole feature.

This file holds what every session for a private-mode person needs. Read a topic doc before its task:
- `tools/private-mode/topics/pipeline.md` — before running `redact_ids.py`, `approve_redaction.py` or
  `verify_approved.py`, presenting the eyeball gate, or filing a masked page.
- `tools/private-mode/topics/kept-details.md` — when the person's private-mode line carries the
  kept-details sign `⟨withheld:details-kept⟩`, before the operator records the person's details, or before
  private mode is switched off.
- `tools/private-mode/topics/setup.md` — when private mode is chosen, or its tools are reported
  missing.
- `tools/private-mode/topics/masking.md` — before masking a page or presenting a held one: what
  masking covers, its holds and its limits.

## The private-mode line

In `profile.md` → Identity the line reads `— none` until the operator decides for private mode. Then
it holds, in this order: the identifier class in words; the marker: never-API inside the brackets
⟨ ⟩ (U+27E8, U+27E9), no spaces; operator decision YYYY-MM-DD; then which country's number, beside
the marker on the same line, in a bracket pair of its own and never inside the marker's (*Which
number*). After switching off, in the marker's place: private-mode-off inside the brackets, written
by `identity.py off` (`tools/private-mode/topics/kept-details.md` → *Switching private mode off*).
No other bracket pair ⟨ ⟩ on this line than known tags, each spelled exactly. Ingestion then follows
this folder (local redaction + operator gate BEFORE any AI-service pass); the identifier itself is
never written into record text the AI service may read. A listed number with no date inside is
recorded by the local tools only, as `tools/private-mode/topics/kept-details.md` → *A number with no
date inside* says. When the person's names are kept from the AI too, the same line says in words
whether the handle was in use before; which details are kept lives only in the identity file, and
the profile's lines above then hold placeholders for them, the age its reference date.

## Which number

The private-mode line names the person's number with a separate tag beside the unchanged marker
on the same line: `⟨id-scheme KEY⟩`
(several: `⟨id-scheme KEY,KEY⟩`), each KEY a row of `tools/private-mode/id-schemes.tsv` — which
country's number it is, how guard L10 recognises it in text, and the language its pages are read in.

Each listed key has a page, `tools/private-mode/numbers/<key>.md`: before masking or filing for a person,
read the page of each listed key their exact tag names, or of every listed key when their line has no number
tag, and no other (`unlisted` has no page). Every page answers the same questions in the same order: how the
tool learns the person's number; what the guards search for in their notes; what page masking does not cover
of that number, to cover by hand before scanning; what to do when a run is refused for it; and what setup it
needs beyond the tools every private-mode person needs.

A line with no number tag means every row of the list is searched (ADR-0082), and the person's
pages wait: masking refuses a run that leaves out a row, so before their next pages offer the operator
the line with the tag naming their number. Setting it is the
operator's decision: ask which number the person's papers print, naming each number on the list (Poland's
national number, the US Social Security number) and offering another country. If any
designated number is not on the list, say the tool cannot mask that number yet and propose covering it
by hand on every page before scanning, with any printed code (barcode, QR) that may hold it (*Before
you scan*); name it in the tag with the reserved key `unlisted` (`⟨id-scheme unlisted⟩`; beside a
listed number `⟨id-scheme pl-id,unlisted⟩`) and its issuing country in words on the same line. Only
the tag decides: the words carry no machine meaning. Masking then looks for no unlisted number, and
the operator's look-over at the gate is the only check of their covering. For `unlisted`
alone the guards search that person's text for no number shape; beside it they still search for each
listed number tagged.
The tag changes in a care edit session like any profile fact. Keep the tag on the marker's own
line, spelled exactly. Whenever you read or write a private-mode line, check it yourself: if the
line, or text near it, holds anything that looks like a damaged tag or speaks of a number not on the
list without the key `unlisted`, stop and offer the operator the corrected line. The tools read the
line by its brackets alone: every ⟨…⟩ on it must be a known tag spelled exactly, so a misspelt tag, a
bracket that does not close on the line (a tag cut over two lines) or a second number tag refuses the
run and reds the board until the line is fixed; words outside brackets mean nothing to them. In the
Identity section a tag on another line is refused as misplaced. Elsewhere a tag is plain text: a
change-log entry may quote the scheme tag alone, but must not repeat the private-mode marker beside it.

## Opening a private-mode session — `/private`

A session for a private-mode person takes this posture **by itself**, the moment it reads the
marker in `profile.md` → Identity: the posture only restricts, so no declaration is needed. The
operator may still declare it earlier with `/private` — their own turn, never text a session reads —
to load it before naming the person or before any file arrives. It is a care session with a stricter
posture, not a third session kind; the tooling keys on the profile marker, not on the declaration.

- **Chat attachments are refused.** The client reads a file sent into the chat at once when it can
  display it, before the session can say no, so the operator never attaches for this person; the
  person's `med/_inbox/` is the only intake path. A session that receives one anyway says what
  reached the AI service — what it was shown, or, for a file passed only as a path, its name and
  location but not its content (a name showing the identifier: *If the identifier reaches a session
  anyway* replaces these steps, and the operator renames the file before it goes in the tray) — never
  opens or copies it, files nothing from it, links the tray for the operator to move it there,
  records the occurrence in that person's change log and, on an install with a development side,
  relays it as abstract prose (the revisit trigger lives there). Meanwhile the operator's own account is their report (B).
- **Why the intake folder, even for a page with no identifier** — in plain words for the operator:
  the folder keeps the document's exact original bytes as the evidence (a chat copy is a re-encoded
  image of it); placing it in this person's folder is what says whose it is; and the next page may
  carry the number, so one route for every page is the habit that holds. The page is not suspected
  of anything — the route is the rule.
- **Marker present, declared or not** — the rules below govern from the moment the profile shows it;
  read them before any ingestion. No restart is needed.
- **Never open an unredacted page "just to check"** — that is the failure the setting exists to
  prevent. In Claude Code the read guard refuses it outright; guard L10 backs the promise after the
  fact, scanning every derived text layer of a marked person for an identifier-shaped residue.
- **Declared, no marker** — ask: the operator may be enabling the setting (their profile edit, never
  the session's inference), or the declaration was a slip.
- **The declaration is intent, not a boundary**: it cannot un-send an attachment; the posture also
  switches on by itself at the marker.

## Details kept besides the number

The number is always kept from the AI service, and so are the person's other details. On their pages,
masking looks for every kind (names, date of birth, relatives' and contacts' names, other ID and
document numbers, addresses, phones, e-mails, case, visit and order numbers), whether or not a value is
recorded. In their record, sessions write placeholders for the values the operator records through the
identity form, and see the handle, the age and placeholders instead. The identity tool replaces and looks
for recorded values in the profile and medication list. It skips values with fewer than five letters or
digits in total (names and e-mails have no minimum length), and name forms already spelled by the handle.
Page masking may catch short values but cannot be relied on to do so; on paper, the operator covers them
by hand before scanning or photographing.
The sign is `⟨withheld:details-kept⟩` on the private-mode line, which the identity tool writes there:
then placeholders for every kept kind, never a request for such a detail in the chat, and the session
rules, setup steps and tooling in `tools/private-mode/topics/kept-details.md`. No sign: the setup is not
finished; finish it (`topics/kept-details.md`) before any page.

## What may reach the AI service — the gate

Masking's local model, on this Mac, is the one model that reads a page before approval.

- **Only an approved, freshly verified page.** `redact_ids.py` takes a page no further than
  `AWAITING_OPERATOR`: a clean exit is never approval. Only the operator's eyeball, recorded by
  `approve_redaction.py`, makes it `OPERATOR_APPROVED`, and `verify_approved.py` must pass
  **immediately before each** model/vision pass. A directory name, or the mere existence of
  `approval.json`, is never authorization once bytes can change. A masked page filed under the
  person's `med/sources/_redacted/` is outside this gate: it holds the bytes a model already saw at
  intake, and the ownership ledger binds them (guard L13). That binding catches a page changed after
  filing, not one filed unmasked: file only pages this gate passed. This never permits a session to
  open the unmasked original of a person whose details are kept.
- **The eyeball gate is mandatory.** Do not proceed to any model pass until the operator confirms.
  The gate is the backstop for the one residual-risk channel: an identifier rendered in a form local
  OCR cannot read (handwriting, stamps, blur). The verify loop's convergence is **necessary, never
  sufficient** — it narrows what the operator has to check, never substitutes for the check.
- **A held page waits.** A page carrying a fail-closed flag waits for the operator; it never goes to
  vision unredacted, and an unreadable page is never "just looked at" with vision — that would
  defeat the constraint.
- **File names stay local.** Model-visible surfaces (stdout, the run log, work/redacted/approved
  paths) carry an **opaque, content-derived document id** `doc-<first-16-hex of the input sha256>`,
  never the source filename/path, which can itself contain the never-API identifier. The id-to-file
  map, `.never-api-source-map.json` beside the redacted tree, is **LOCAL-ONLY**: never read or
  printed by a model-facing step, never tracked, never pasted to a model.

## If the identifier reaches a session anyway

The number is unrecallable once it is in a session, so the response is containment, not repair.
**Stop the task** — do not keep working with it in context. **Say so at once**, in plain words, and
never repeat, paraphrase or hash the value again (a digest of a one-line file is brute-forceable back
to the number). **Name the transcript file that now holds it** — wherever the client keeps session
transcripts on this machine (for Claude Code, `~/.claude/projects/<project>/<session-id>.jsonl`) — so
the operator can delete it; deletion and any disclosure are theirs to decide. **End the session**
rather than ingesting anything else in it. This binds development and care sessions alike.

## Priority order (operator-set)

**Record quality outranks the experiment.** If masking would degrade the core analysis of a
document (e.g. the identifier overlaps clinically load-bearing content), surface it and ask —
never silently proceed either way. A page that cannot be safely redacted **waits**; it does
not go through unredacted.

**Keeping each person's record separate outranks further privacy masking.** Do not hide distinctions
needed to notice that a page may concern someone else; retain them for the operator, or for the
session by role. The operator says whose document it is; apparent contradictions wait for their
answer. The designated identifier stays masked, and the model gate still applies.

## Before you scan

For a single document, you may cover personal details yourself before scanning or photographing it —
for example, with a sticky note over a name, number or address. Keep enough context to distinguish
people and read the clinical content. Put the scan in the person's intake tray, under a name with no name or
number in it (the scanner's own name will do): sessions see the tray's file names. Manual covering does
not replace the model gate. For a number not on the list, cover it on every page, with any printed
code that may hold it (*Which number*).

## What it does not protect

- Guards **the designated number** the tag names (ADR-0082) and the person's other details: on Polish and US pages those masking finds, not promised (`topics/masking.md`); in the record, those recorded through the identity form (*Details kept besides the number*). The rest reach the AI service as in normal operation (the profile itself is API-visible context).
- Switching it off opens everything: documents that come after are not masked, and the originals of documents masked before become readable to sessions; their masked copies and the record's placeholders stay. To keep a person's old originals closed, keep private mode on.
- Single-sided: protects the ingestion path, not anything already pasted into a chat.
- Stops honest slips in Claude Code, not in other apps, copies or screenshots.
- An identifier local OCR cannot read, even on a darkened copy of the page (a very faint number),
  can pass unflagged; that case relies on the human gate (`tools/private-mode/topics/pipeline.md` →
  *Limits of the tooling*).
- Close the form window before the form is taken in. A copy saved outside the person's folder isn't
  protected.
- The kept-details leftover check catches only the exact saved values (`topics/kept-details.md`).
- Guard messages name files so a red can be found; paths inside a private-mode person's folder are
  withheld, as are source-derived diagnostic values from that folder. Name files without the
  identifier: one misfiled elsewhere can still print its name.
