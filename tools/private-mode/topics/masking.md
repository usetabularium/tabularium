# Private mode — what masking covers (EXPERIMENTAL)

Read before masking a page for a private-mode person or presenting a held one. Every rule in
`tools/private-mode/README.md` still holds for the AI service, which sees only a page the operator approved;
the one exception is the local masking model, which runs on this Mac and reads the unmasked page so it can
mask it. This doc says what masking covers.

## What it is

Masking is one step: the number, then a rules layer and a local model on this Mac, mask the person's and any
relative's or contact's names, dates of birth, addresses, phones, e-mails, other ID, case and visit
numbers and barcodes. Clinicians, facilities, dates of documents and all medical content are meant to stay
readable; some medical text is masked by mistake; the operator reads it on the original and reports it
(*At the look-over*). The local model sees the unmasked page; the AI service sees only the masked page you
approved.

Say it as it is: experimental. On 150 invented Polish pages, 0 to 6 personal details stayed visible; on 82
invented US pages, the national ID once in 118 printings, a phone once in 109 and a case reference twice in
63. Private mode runs one of two local models, the first this Mac has: qwen3.5:9b, the one measured above, which
setup installs, or its q4_K_M build (`qwen3.5:9b-q4_K_M`), which earlier setups installed. On a larger set of 164 invented US pages (round 6's pages
and round 7's planted documents) the q4_K_M build left more visible: a phone 8 times in 196 (qwen3.5:9b: 4), a name 3 times in 328 (0), a case reference never in 131
(2); it masked medical text by mistake more often, 3.2% against 1.5%. On invented Polish pages it protected as
well and masked medical text by mistake less often (6 items against 13), but held 2 more clean pages of 40 (4
against 2). Real documents vary more. Not promised: that nothing personal reaches the AI service. Promised: every
page passes the operator's eyes. Costs: about a minute a page, more pages held for the look-over, some
medical text masked by mistake.

## What it needs

Private mode masks this way for every person who has it. It needs:
- Polish or US papers. The private-mode line decides which: a line naming only `pl-id` means Polish papers,
  only `us-ssn` US papers. When it names both numbers, or a number not on the list, ask the operator for
  each batch whether the papers are Polish or US, and pass the answer as `--papers pl` or `--papers us`.
  Papers in another language wait for their own measuring, and a run for them is refused;
- the person's name and date of birth recorded through the identity form (`kept-details.md`): masking
  compares each page with them, on this Mac only;
- this Mac running it: `bash tools/private-mode/check-setup.sh` lists the local model (either of the two above), the barcode reader,
  Python 3.10 or newer and Pillow 12.3.0, with the install line for this Mac's Python.

Without them private mode is not turned on: name what is missing and how to get it. Measured on a 24 GB
Mac; smaller Macs are untested. Keep Ollama's debug logging off: when on, it can write the person's kept
details into Ollama's own log.

## Running it

Pass `--label-token` (the ID label exactly as printed) and, only when the operator was asked, `--papers pl` or
`--papers us` (`topics/pipeline.md` → *Masking*); a run without the label, or without papers the line does not
decide, is refused. When neither measured model is on this Mac with its measured weights, Ollama is not started, or Pillow or the
barcode reader is missing, the run is refused before any page: tell the operator in one sentence that they start or
install it (the setup check names the command); the pages wait. A person whose name or date of birth is not
recorded is refused the same way: the operator records their name and date of birth through the identity
form; the pages wait. Never work round it. The run log and the document's manifest name the model that masked; the
transcription names it too (`topics/pipeline.md` → *Filing*).

## At the look-over

The operator still looks over every page and approves it (`topics/pipeline.md` → *The operator eyeball
gate*). A page where masking added masks for a personal detail carries the reason `personal-detail`. Each
flag below holds the page:
- `DETAIL_UNPLACED` — a detail the model saw may still be visible somewhere on the page, or the page
  held more text than the model is given: the operator looks over the masked page for it;
- `DETAIL_UNREADABLE` — something that may be a personal detail could not be read: the operator looks
  for it on the masked page and checks the untouched original;
- `MODEL_REPLY_UNREADABLE` — the model gave no usable answer for this page, so only the rules layer
  masked it: the operator looks over the whole page with care. When a page is flagged MODEL_REPLY_UNREADABLE,
  also ask whose page it is: the model's whose-page answer was lost;
- `CODE_READER_FAILED` — barcodes on this page may be unmasked: the operator checks every printed code;
- `OWNER_MISMATCH` — the page may concern someone else. Ask the operator whose it is; their word decides.
  Never refile it yourself, and file nothing from it until they answer.

A flagged page that is fine as masked is approved with `--accept-flagged`, as for any hold.

**Medical text masked by mistake:** the operator reads the untouched original themselves and tells the
session the value; record it as their report (B), with the date, and say in the masked-region note what the
mask covers. No run unmasks it; the same holds for a number masked by mistake.

## Limits

- Each model's pin is the manifest Ollama wrote for its tag: qwen3.5:9b's under Ollama 0.40.15, which setup
  rebuilds from the pieces Ollama's registry still serves by checksum; qwen3.5:9b-q4_K_M's under Ollama 0.40.16.
  If the registry stops serving a piece, setup says so. Other bytes under a tag, from a moved registry tag or
  another Ollama version, and private mode refuses to mask.
- Whose page it is: another valid Polish national ID beside the ID label holds the page and the operator is
  asked whose it is, except one with the person's own date of birth, which the tool cannot tell from theirs;
  a namesake's page with the same date of birth may pass. The rules look for no other US number: on US pages
  only the local model's reading of the page says whose it is. A namesake's or a relative's document with no
  national ID on the page may pass. The operator's word on whose document it is decides; never refile it
  yourself.
- On US pages, in the measured run 5 of the person's own 82 pages were held as possibly someone else's; ask
  the operator whose they are.
- Switching private mode off opens the person's originals, those masked before included
  (`kept-details.md` → *Switching private mode off*).
- A detail the local reading cannot see (handwriting, a stamp, faint print) may stay visible: the look-over
  is the check.
- A name the model lists with a professional title before it (a doctor's, a nurse's) is taken for a
  clinician's and left visible: a titled name that is not among the person's kept details can stay visible.
- A label the model copies in front of a detail ("Name:") is dropped before the detail is looked for on the
  page; this only changes where a mask goes, never whether the page holds.
- Pages are about a minute each, so a large pile takes a while; the Mac should not sleep meanwhile.
