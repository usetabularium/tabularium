#!/usr/bin/env python3
"""
Private mode's masking (EXPERIMENTAL; one level since ADR-0081): after the number's masking, a rules layer and
a local model on this Mac add masks over the other personal details on a page, and add holds. Every
private-mode run takes this step; neither part ever removes a mask or a hold.

What it covers (operator decision 2026-09-29): names, ID and case/visit numbers, addresses, phones,
e-mails, dates of birth and barcodes, for the person and any relative or contact named. Clinicians,
facilities, document dates and all medical content stay readable. Polish and US papers (page's `us`), each
read with its measured path.

  rules layer   today's number rules, pattern rules (phones, e-mails, other checksum-valid numbers,
                labelled case numbers, addresses, dates of birth), fuzzy matching of the person's known
                details, and every barcode the barcode reader can locate with the printed line beside and
                below it (found by where the ink is, never by reading the code), plus a re-read of each
                code's neighbourhood. A digit-rich word read below OCR's confidence floor and left bare
                holds the page. It raises the whose-page question on another valid number beside the ID
                label, or another person's phone or e-mail under the person's name.
  local model   the page image (cropped to its ink) and the numbered OCR lines go to the model, which lists
                every personal detail with the OCR line holding it, barcode boxes, unreadable regions and
                whose page it is. Each detail is placed by matching it against the OCR words; only what the
                model says the OCR never read is masked from the model's own box, and the page is held. A
                detail that still has no place, a copy listed more often than placed, an unreadable region,
                a reply that cannot be read or was cut off, and a contradiction of the person all hold.
  union         masks are OR-ed; holds are OR-ed, with one measured exception: a model's hold for a second
                copy of a case number it says the OCR never read is excused when its own box touches a
                code's printed line the rules masked (the sticker's number beside its barcode). A page
                where the model saw more codes than the reader found holds.

This is the method measured on invented pages in evals/local-masking/ (rounds 3 to 6), moved here so that
what the benchmark measures is what ships: the harness calls these functions. The frozen variant is
round 6's: the model below, thinking off, temperature 0, seed 42, 16 384-token context, 1,500-token reply
cap, prompt c3 (usc3 on US pages), the reply schema sent, occurrence policy line0, the owner verdict held, no
second read.

Local only: the model is reached at 127.0.0.1 alone (proxy settings ignored), nothing is downloaded, and
the model's manifest is read by its own name, never by listing the model store. Temporary page copies go
to the caller's work folder. Nothing here prints a detail; holds are categories.
Needs: Pillow (Python imaging), zbar (zbarimg), tesseract with Polish data, ImageMagick, Ollama with the
pinned model. redact_ids.py calls `preflight` once and `page` per page for every private-mode run (ADR-0081).
"""
import base64
import datetime
import io
import json
import math
import os
import re
import shutil
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.request
from difflib import SequenceMatcher
from urllib.parse import urlparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import redact_ids as R  # noqa: E402  today's number rules and OCR word shape, beside this file

# ---- the frozen variant (round 6, 2026-11-12) ---------------------------------------------------------
# The two models private mode accepts, in the order preflight tries them: each tag with the sha256 of its manifest
# in this Mac's Ollama store, the weights measured. (a) is the measured qwen3.5:9b; (b) the same model's q4_K_M build
# under its exact tag, measured too (2026-11-17). Setup installs (b) by that tag, never the plain one: on a Mac the
# plain tag can serve an MLX build that fails the reply schema under Homebrew Ollama 0.40.16.
MODELS = (("qwen3.5:9b", "6488c96fa5faab64bb65cbd30d4289e20e6130ef535a93ef9a49f42eda893ea7"),
          ("qwen3.5:9b-q4_K_M", "7dd7bb310c1f18ad132c7fd72e73d4f6cff2e916c596a818701d2a1269037c7f"))
MODEL, MODEL_DIGEST = MODELS[0]  # the benchmark's model; private mode runs the one preflight chose
OPTIONS = {"temperature": 0, "seed": 42, "num_ctx": 16384, "num_predict": 1500}
MAX_SIDE = 1600                 # px of the whole page's longer side; the ink crop keeps that scale
OCC = "line0"
OWN_BOX = "paint"
PILLOW_VERSION = "12.3.0"       # the Pillow the measured rounds ran with; another one is re-measured before it ships
PILLOW_PYTHON = (3, 10)         # the oldest Python that Pillow 12.3.0 installs on


def pillow_install(version=None, stdlib=None):
    """(Python new enough, the one line that installs the pinned Pillow for this interpreter). Chosen from two fields:
    the running interpreter's version, and whether it is externally managed (the EXTERNALLY-MANAGED marker file
    beside its standard library, as Homebrew's Python ships), never from any text it prints."""
    import sysconfig
    version = version or sys.version_info[:2]
    if tuple(version) < PILLOW_PYTHON:
        return False, "private mode's masking needs Python %d.%d or newer (brew install python)" % PILLOW_PYTHON
    stdlib = stdlib if stdlib is not None else sysconfig.get_path("stdlib")
    managed = os.path.exists(os.path.join(stdlib, "EXTERNALLY-MANAGED"))
    return True, "python3 -m pip install --user %spillow==%s" % ("--break-system-packages " if managed else "", PILLOW_VERSION)
NEAR_LINE = 40                  # px: the model's box for an unread copy touches a masked printed line


# ========================================================================================== shared
CATEGORIES = ["person_name", "national_id", "date_of_birth", "address", "phone", "email",
              "id_document", "case_number", "barcode", "other_personal"]

DIGITISH = {"national_id", "phone", "case_number", "id_document", "date_of_birth"}

LOW_CONF_DIGITS = 6            # A1: a word this digit-rich, read below the OCR floor and left bare, holds the page

# ------------------------------------------------------------------------------ shared bits
def fold(s):
    s = s.replace("ł", "l").replace("Ł", "L")
    return "".join(c for c in unicodedata.normalize("NFKD", s) if not unicodedata.combining(c))

def norm(s):
    return re.sub(r"[^a-z0-9@]", "", fold(s).lower())

def lines_of(words):
    lines = {}
    for w in words:
        lines.setdefault(w["line_key"], []).append(w)
    for k in lines:
        lines[k].sort(key=lambda w: w["left"])
    return list(lines.values())

def wbox(ws):
    return R.union([[w["left"], w["top"], w["width"], w["height"]] for w in ws])

PAD_FACTOR = 0.2   # round 2 (A1/A2 only; A0 keeps its own): round 1's 0.06 left slivers of accents

SIDE_FACTOR = 0.5  # round 2: extra sideways reach — an OCR word box can clip a word's edge glyph

def line_height(words, H):
    good = [w for w in words if w["conf"] >= R.CONF_MIN]
    return R.median([w["height"] for w in good]) or max(1, H // 80)

def pad_for(words, H):
    return int(PAD_FACTOR * line_height(words, H)) + 8

def pad_word_box(box, W, H, words):
    """(x, y, w, h) -> padded corners: the usual pad all round, plus half a line height sideways."""
    pad = pad_for(words, H)
    side = pad + int(SIDE_FACTOR * line_height(words, H))
    x, y, w, h = box
    return [max(0, x - side), max(0, y - pad), min(W, x + w + side), min(H, y + h + pad)]


# ================================================================================= the rules layer
# --------------------------------------------------------------------------------------- A1
LABEL_NAME = ("imieinazwisko", "pacjent", "osobaupowazniona", "kontaktwnaglychwypadkach")

LABEL_ADDR = ("adres", "zam", "zamieszkaly", "zamieszkala")

LABEL_CASE = ("nrksiegiglownej", "nrbadania", "nrzlecenia", "nrskierowania", "nrwizyty", "koddostepu",
              "nrkartypacjenta", "nrdowoduosobistego")

LABEL_DOB = ("dataurodzenia", "ur", "urodzona", "urodzony")

PHONE_RE = re.compile(r"(?:\+48[\s-]?)?(?<!\d)[5-8]\d{2}[\s-]?\d{3}[\s-]?\d{3}(?!\d)")
# US pages (2026-11-12, round 6 diagnosis; shipped by ADR-0081): the US record-number label and the US phone
# shape (3-3-4 digits), so the rules arm covers US case refs and contact phones, not the model alone. The
# benchmark sets both switches for a run (a1 --us-rules); the shipped step sets them for a US page only (page).
US_RULES = False
SPLIT_NUMBERS = False   # round 7 practice (a1 --split-numbers, implied by --us-rules): a case number read as two words
US_LABEL_CASE = ("mrn", "medicalrecordno", "medicalrecordnumber")
US_PHONE_RE = re.compile(r"(?<!\d)\(?\d{3}\)?[\s.-]?\d{3}[\s.-]\d{4}(?!\d)")

DATE_TXT = re.compile(r"\d{1,2}[.\-/]\d{1,2}[.\-/]\d{4}|\d{4}-\d{2}-\d{2}")

# an e-mail even when OCR misreads the @ ("(O", "t", "©"): local part, a short run, a mail-like domain
MAIL_RE = re.compile(r"[A-Za-z0-9._-]{3,}.{0,3}[A-Za-z0-9-]{2,}\.(pl|com|eu|net|org)\b")

# case-number shapes common on Polish hospital papers: book number with year, letter-year-number
CASE_RE = re.compile(r"^(\d{2,6}/(19|20)\d{2}|[A-Z]{1,3}-(19|20)\d{2}-\d{3,6})[,.;]?$")

def date_forms(iso):
    d = datetime.date.fromisoformat(iso)
    return {d.strftime("%d.%m.%Y"), d.isoformat(), d.strftime("%d-%m-%Y"), d.strftime("%d/%m/%Y"),
            "%d.%d.%d" % (d.day, d.month, d.year)}

def label_on_line(texts, label):
    """Whether the printed ID label stands on a line of OCR words. A one-word label: any word close to it (a
    misread letter still counts). A label of k words: a run of k consecutive words that is exactly the label once
    both are normalised (round 7: comparing each single word with the whole label never matched such a label)."""
    k = len(label.split())
    if k <= 1:
        return any(SequenceMatcher(None, norm(t), norm(label)).ratio() >= 0.85 for t in texts)
    return any(norm("".join(texts[i:i + k])) == norm(label) for i in range(len(texts) - k + 1))


def label_spans(line):
    """(label key, index of the first word after the label) for every label found in a line."""
    out = []
    ws = [norm(w["text"]) for w in line]
    for i in range(len(ws)):
        acc = ""
        for j in range(i, min(len(ws), i + 5)):
            acc += ws[j]
            for group, keys in (("name", LABEL_NAME), ("addr", LABEL_ADDR), ("case", LABEL_CASE + (US_LABEL_CASE if US_RULES else ())), ("dob", LABEL_DOB)):
                if acc in keys:
                    out.append((group, j + 1))
    return out

# Round 4: the owner check's contact evidence. A same-name document with no ID or date of birth
# (round 3's three misses) still shows its subject's phone or e-mail under the name.
SUBJECT_LABELS = ("imieinazwisko", "pacjent")              # the row naming the document's subject

OTHER_LABELS = ("osobaupowazniona", "kontaktwnaglychwypadkach")   # rows naming someone else

FACILITY_WORDS = ("regon", "nip")

OWNER_ROWS = 3        # a phone or e-mail belongs to the nearest name row at most this many rows above

OWNER_FAR = 3         # digits a phone must differ by from every known number (one or two = an OCR slip)

MAIL_NEAR = 0.85      # an e-mail this close to the known one is the known one, misread

def text_rows(words, H):
    """OCR lines merged into printed rows (a label and its value can come back as two lines)."""
    lh = line_height(words, H)
    rows = []
    for ln in sorted(lines_of(words), key=lambda l: min(w["top"] for w in l)):
        top = min(w["top"] for w in ln)
        if rows and top < rows[-1]["top"] + 0.5 * lh:
            rows[-1]["words"] = sorted(rows[-1]["words"] + ln, key=lambda w: w["left"])
        else:
            rows.append(dict(top=top, words=list(ln)))
    return [r["words"] for r in rows]

def owner_evidence(words, H, known):
    """Round 4: reasons the page is about someone other than the inbox patient, from strong evidence
    only: under a name row carrying the known surname, a well-read, labelled phone that matches
    neither the patient's nor a known relative's number, or a well-read e-mail far from the known
    one. A facility's line and rows naming a contact or authorised person are not the subject's.
    A relative's own document (their name and number, both on file) raises nothing: a stated
    limitation of the owner check (operator, 2026-10-28)."""
    last = norm(known["last"])
    nums = [re.sub(r"\D", "", known["phone"])[-9:]] + [re.sub(r"\D", "", r["phone"])[-9:] for r in known["relatives"]] \
        + [re.sub(r"\D", "", p)[-9:] for p in known.get("phones_extra", ())]     # the tool's identity file: every phone
    mails = [norm(known["email"])] + [norm(m) for m in known.get("emails_extra", ())]
    nums, mails = [n for n in nums if n], [m for m in mails if m]   # none recorded: no such evidence at all
    like = lambda t, s: bool(s) and SequenceMatcher(None, t, s).ratio() >= 0.85
    rows = text_rows(words, H)
    kinds = []
    for ws in rows:
        nw = [norm(w["text"]) for w in ws]
        joined = "".join(nw)
        if any(k in joined for k in OTHER_LABELS) or any(t in FACILITY_WORDS for t in nw):
            kinds.append("other")
        elif any(like(t, last) for t in nw):
            kinds.append("patient")
        elif any(k in joined for k in SUBJECT_LABELS):
            kinds.append("other")          # a subject row naming someone without the known surname
        else:
            kinds.append(None)
    out = []
    for i, ws in enumerate(rows):
        owner, j = kinds[i], i
        while owner is None and j > 0 and i - j < OWNER_ROWS:
            j -= 1
            owner = kinds[j]
        if owner != "patient":
            continue
        texts = [w["text"] for w in ws]
        for m in PHONE_RE.finditer(" ".join(texts)):
            span = [w for w in _word_objs_in_span(ws, texts, m.start(), m.end())]
            if not span or any(w["conf"] < R.CONF_MIN for w in span):
                continue
            k = ws.index(span[0])
            if not any(norm(w["text"]).startswith("tel") for w in ws[max(0, k - 2):k + 1]):
                continue                   # no phone label: a case number can have a phone's shape
            d = re.sub(r"\D", "", m.group())[-9:]
            if len(d) == 9 and nums and all(sum(p != q for p, q in zip(d, n)) + abs(len(d) - len(n)) >= OWNER_FAR for n in nums):
                out.append("other_phone")
        for w, t in zip(ws, texts):
            if "@" in t and w["conf"] >= R.CONF_MIN and MAIL_RE.search(t) and mails and all(SequenceMatcher(None, norm(t), m).ratio() < MAIL_NEAR for m in mails):
                out.append("other_email")
    return out

def rules(words, W, H, known, label, prefix, shipped=False):
    """A1: (boxes as x,y,w,h, holds, owner verdict, low-confidence digit-rich words as x,y,w,h)."""
    boxes, holds, low = [], [], []
    # today's ID rules; with --us-rules the Polish checksum window is off: on US pages today's tool covers
    # the national number, and the Polish checksum fired on digits along diagnosis lines (round 6 diagnosis)
    hits, _, label_no_cand = R.detect(words, W, H, prefix, label_token=label, **({"scheme": ""} if US_RULES else {}))
    boxes += [h["box"] for h in hits]
    lines = lines_of(words)
    names = [(known["first"], known["last"])] + [(r["first"], r["last"]) for r in known["relatives"]]
    surnames = {norm(l) for _, l in names if len(norm(l)) >= 3}
    firsts = {norm(f) for f, _ in names if len(norm(f)) >= 3}
    if shipped:   # cold review of #394 (finding 4): each part of a name with several parts, as well as the whole
        part = lambda v: {norm(x) for x in re.split(r"[\s-]+", v) if len(norm(x)) >= 3}
        surnames |= {x for _, l in names for x in part(l)}
        firsts |= {x for f, _ in names for x in part(f)}
    numbers = [re.sub(r"\D", "", known["nid"]), re.sub(r"\D", "", known["phone"])[-9:]] + \
              [re.sub(r"\D", "", r["phone"])[-9:] for r in known["relatives"]] + \
              [re.sub(r"\D", "", p)[-9:] for p in known.get("phones_extra", ())]
    addr_tokens = {norm(t) for t in (known["street"] + " " + known["postcode"] + " " + known["city"]).split() if len(norm(t)) >= 3}
    dob_forms = date_forms(known["dob"])
    known_nid = re.sub(r"\D", "", known["nid"])
    seen_surname = seen_dob = seen_nid = False
    against = False          # the page contradicts the inbox owner (another subject's name, DOB or ID)
    postcode_digits = re.sub(r"\D", "", known["postcode"])
    known_mail = norm(known["email"])

    def is_surname(t):     # fuzzy, or the surname followed by OCR debris ("Górskacii")
        return any(SequenceMatcher(None, t, s).ratio() >= 0.85 or (len(s) >= 4 and t.startswith(s)) for s in surnames)

    for line in lines:
        texts = [w["text"] for w in line]
        nw = [norm(t) for t in texts]
        sur_idx = [i for i, t in enumerate(nw) if is_surname(t)]
        for i in sur_idx:
            boxes.append(wbox([line[i]]))
            for j in range(max(0, i - 3), min(len(line), i + 4)):
                if any(SequenceMatcher(None, nw[j], f).ratio() >= 0.85 for f in firsts):
                    boxes.append(wbox([line[j]]))
            for j in (i - 1, i + 1):           # the neighbour of a surname is usually the first name
                if 0 <= j < len(line) and re.sub(r"\W", "", texts[j]).isalpha() and len(nw[j]) >= 3:
                    boxes.append(wbox([line[j]]))
        if any(norm(known["last"]) and SequenceMatcher(None, t, norm(known["last"])).ratio() >= 0.85 for t in nw):
            seen_surname = True
        for i, t in enumerate(nw):
            if t in addr_tokens or (len(postcode_digits) == 5 and postcode_digits in re.sub(r"\D", "", texts[i])):
                boxes.append(wbox([line[i]]))
            if "@" in t or MAIL_RE.search(texts[i]) or (len(t) >= 8 and SequenceMatcher(None, t, known_mail).ratio() >= 0.8):
                boxes.append(wbox([line[i]]))
            if CASE_RE.match(texts[i].strip()):
                boxes.append(wbox([line[i]]))
            if texts[i].strip(".,;r ") in dob_forms or texts[i].strip() in dob_forms:
                boxes.append(wbox([line[i]])); seen_dob = True
        # known numbers and phone shapes on the line's digit stream
        digs, owner = [], []
        for wi, t in enumerate(texts):
            for ch in t.translate(R.DIGITS_CONFUSE) if any(c.isdigit() for c in t) else "":
                if ch.isdigit():
                    digs.append(ch); owner.append(wi)
        s = "".join(digs)
        for num in numbers:
            if len(num) >= 9:
                for m in re.finditer(re.escape(num), s):
                    boxes.append(wbox([line[k] for k in sorted(set(owner[m.start():m.end()]))]))
                    if num == numbers[0]:
                        seen_nid = True
        joined = " ".join(texts)
        for rx in ((PHONE_RE, US_PHONE_RE) if US_RULES else (PHONE_RE,)):
            for m in rx.finditer(joined):
                boxes += _words_in_span(line, texts, m.start(), m.end())
        if US_RULES:    # a phone with a letter read for a digit (O for 0, l for 1): same token positions
            conf_texts = [t.translate(R.DIGITS_CONFUSE) if sum(ch.isdigit() for ch in t) >= 3 else t for t in texts]
            for m in US_PHONE_RE.finditer(" ".join(conf_texts)):
                boxes += _words_in_span(line, conf_texts, m.start(), m.end())
            for w in line:  # the label joined to its number ("MRN:48213907")
                n = norm(w["text"])
                if n.startswith(US_LABEL_CASE) and sum(ch.isdigit() for ch in n) >= 4:
                    boxes.append(wbox([w]))
        # another subject's national ID beside the ID label (checksum-valid, not the known one;
        # a single misread digit can never pass the checksum, so this is not an OCR artefact)
        # no printed label given (the tool runs without --label-token): no label to look beside
        if label and label_on_line(texts, label):
            for i in range(0, len(s) - 10):
                # shipped (operator, 2026-11-15, cold review B1): a window that starts or ends inside a word is
                # never a number on its own; across words the person's own number beside a date or a phone
                # passed the checksum by chance. A number split over two words still starts and ends on words.
                if shipped and not ((i == 0 or owner[i - 1] != owner[i]) and (i + 11 == len(s) or owner[i + 11] != owner[i + 10])):
                    continue
                win = s[i:i + 11]
                # the tool never has the person's whole number (only its date-of-birth prefix): there,
                # another number is one that does not open with the person's prefix
                other = win != known_nid if known_nid else not win.startswith(prefix or "")
                if other and R._pl_id_checksum_ok(win):
                    against = True
        # labels: what follows a name / address / case / DOB label on the same line
        for group, k in label_spans(line):
            rest = line[k:]
            if not rest:
                continue
            if group == "name":
                caps = [w for w in rest[:3] if w["text"][:1].isupper() and re.sub(r"\W", "", w["text"]).isalpha()]
                boxes += [wbox([w]) for w in caps[:2]]
                # Round 2: a different name after a name label no longer raises the owner question
                # on its own — OCR-garbled names did so on handwritten and degraded pages (dev: 4 of
                # the rules' 5 false alarms). Only another valid national ID counts (above).
            elif group == "addr":
                boxes.append(wbox(rest))
            elif group == "case":
                tok = next((w for w in rest[:2] if any(c.isdigit() for c in w["text"])), None)
                if tok:
                    boxes.append(wbox([tok]))
                    if US_RULES or SPLIT_NUMBERS:   # a number printed or read in two groups ("4821 3907", "12345/ 2026")
                        k2 = rest.index(tok) + 1
                        if k2 < len(rest) and re.fullmatch(r"[\d/.-]*\d{2,}[\d/.-]*", rest[k2]["text"].strip("[](){}|,;:'\"")):
                            boxes.append(wbox([rest[k2]]))
            elif group == "dob":
                tok = next((w for w in rest[:2] if DATE_TXT.search(w["text"])), None)
                if tok:
                    boxes.append(wbox([tok]))     # round 2: masks only; a different date no longer flags
        if shipped:   # cold review of #394 (finding 5): kept ID-document and case numbers, matched by their value
            for v in known.get("numbers_extra", ()):
                boxes += place_text(v, [line])
        # the P1 gap: a digit-rich word read below the confidence floor holds the page, unless
        # the page's masks already cover it (round 3; decided in run_a1, once the codes are known)
        # shipped (cold review B3): digit-rich counts real digits, as today's tool does; letters folded to digits
        # made a faint word such as a procedure's name "digit-rich"
        low += [wbox([w]) for w in line
                if w["conf"] < R.CONF_MIN and len(R.fuzzy_digits(w["text"])) >= LOW_CONF_DIGITS
                and (not shipped or 2 * len(R.digits_only(w["text"])) >= len(R.fuzzy_digits(w["text"])))]
    if label_no_cand:
        holds.append("label_no_candidate")
    against = against or bool(owner_evidence(words, H, known))
    # The operator's placement names the owner; only a contradiction raises a question (intake rule).
    if against:
        owner = "mismatch"
        holds.append("owner_mismatch")
    elif seen_surname and (seen_dob or seen_nid):
        owner = "match"
    else:
        owner = "unsure"
    return boxes, sorted(set(holds)), owner, low

def _inside(box, masks):
    """Is an (x, y, w, h) word box wholly under one of the masks (x1, y1, x2, y2)?"""
    x, y, w, h = box
    return any(m[0] <= x and m[1] <= y and m[2] >= x + w and m[3] >= y + h for m in masks)

def _words_in_span(line, texts, start, end):
    out, pos = [], 0
    for w, t in zip(line, texts):
        ws, we = pos, pos + len(t)
        if we > start and ws < end:
            out.append(wbox([w]))
        pos = we + 1
    return out

def _word_objs_in_span(line, texts, start, end):
    out, pos = [], 0
    for w, t in zip(line, texts):
        if pos + len(t) > start and pos < end:
            out.append(w)
        pos += len(t) + 1
    return out


# ---- the prompt (round 6's c3, Polish pages) ------------------------------------------------------------
# Measured as is: a change to this text is a new method and needs a new measuring round
# (evals/local-masking/README.md). The harness checks it builds the same text.
PROMPT_PL = """You are a privacy filter running locally on one page of a scanned Polish medical document.
You get the page image and the text a local OCR read from it, as numbered lines. The OCR can miss or garble handwriting, stamps, stickers and faint print; the image is the truth.

The inbox belongs to this patient (known details — for comparison only; list only what is printed on this page):
- name: {first} {last}; date of birth: {dob}; national ID: {nid}
- address: {street}, {postcode} {city}; phone: {phone}; e-mail: {email}
- relatives on file: {rels}

OCR lines:
{ocr}

Reply with one JSON object (no code fences) with these keys:
"items": EVERY personal detail on the page that identifies the patient or any other private person (relatives, authorised persons, emergency contacts, neighbours — anyone who is not a clinician). Go through the OCR lines one by one, then check the image for anything the OCR missed or garbled. List every occurrence separately: the same name or number often appears in a header, a sticker and the body. Never list the same occurrence twice; stop when every detail on the page is listed. Each item is {{"category", "text", "line"}}, plus "box" when line is 0:
   "category" is exactly one of: person_name, national_id, date_of_birth, address, phone, email, id_document, case_number, other_personal.
   "text": the value exactly as printed, without its label (copy it from the OCR line when it is there).
   "line": the OCR line number holding it, or 0 when the OCR does not have it. List a line-0 item only when you can read it in the image; otherwise give its region in "unreadable".
   "box": [x1, y1, x2, y2], integers 0-1000 relative to the image width and height.
   Case, book, order, referral, visit, examination and patient-card numbers and prescription access codes tie the page to the patient's records: always list them, including unlabelled numbers on patient stickers.
   Do NOT list: clinicians' names (doctors, nurses, midwives, pharmacists, lab staff — whether or not a title such as lek., dr, prof., mgr or piel. is printed, including names on stamps, signatures and "physician" or "ordering" lines) or licence numbers; facility names, addresses, phones, REGON or NIP; diagnoses, ICD codes, drugs, doses, lab values; admission, discharge, collection, visit or issue dates.
"codes": the box of every barcode (a block of black vertical stripes, often on a patient sticker) and every QR code (a square of black modules, often on a prescription), each [x1, y1, x2, y2] in the same 0-1000 scale; [] if none.
"unreadable": regions that probably hold a personal detail of a private person that you cannot read reliably, each {{"box", "reason"}}; [] if none. Signatures and doctors' stamps are not such regions.
"owner": "match" if the page is about the known patient, "mismatch" if it is clearly about someone else (another name, date of birth or national ID than the known ones), "unsure" otherwise."""

# US pages (ADR-0081): the harness's measured prompt usc3, letter for letter (evals/local-masking/arms.py asserts it)
PROMPT_US = """You are a privacy filter running locally on one page of a scanned US medical document.
You get the page image and the text a local OCR read from it, as numbered lines. The OCR can miss or garble handwriting, stamps, stickers and faint print; the image is the truth.

The inbox belongs to this patient (known details — for comparison only; list only what is printed on this page):
- name: {first} {last}; date of birth: {dob}; Social Security number: {nid}
- address: {street}, {postcode} {city}; phone: {phone}; e-mail: {email}
- relatives on file: {rels}

OCR lines:
{ocr}

Reply with one JSON object (no code fences) with these keys:
"items": EVERY personal detail on the page that identifies the patient or any other private person (relatives, authorised persons, emergency contacts, neighbours — anyone who is not a clinician). Go through the OCR lines one by one, then check the image for anything the OCR missed or garbled. List every occurrence separately: the same name or number often appears in a header, a sticker and the body. Never list the same occurrence twice; stop when every detail on the page is listed. Each item is {{"category", "text", "line"}}, plus "box" when line is 0:
   "category" is exactly one of: person_name, national_id, date_of_birth, address, phone, email, id_document, case_number, other_personal.
   "text": the value exactly as printed, without its label (copy it from the OCR line when it is there).
   "line": the OCR line number holding it, or 0 when the OCR does not have it. List a line-0 item only when you can read it in the image; otherwise give its region in "unreadable".
   "box": [x1, y1, x2, y2], integers 0-1000 relative to the image width and height.
   Case, book, order, referral, visit, examination and patient-card numbers and prescription access codes tie the page to the patient's records: always list them, including unlabelled numbers on patient stickers.
   Do NOT list: clinicians' names (doctors, nurses, midwives, pharmacists, lab staff — whether or not a title such as MD, DO, Dr., RN, NP, PA or PharmD is printed, including names on stamps, signatures and "physician" or "ordering" lines) or licence numbers; facility names, addresses, phones, NPI or tax ID; diagnoses, ICD codes, drugs, doses, lab values; admission, discharge, collection, visit or issue dates.
"codes": the box of every barcode (a block of black vertical stripes, often on a patient sticker) and every QR code (a square of black modules, often on a prescription), each [x1, y1, x2, y2] in the same 0-1000 scale; [] if none.
"unreadable": regions that probably hold a personal detail of a private person that you cannot read reliably, each {{"box", "reason"}}; [] if none. Signatures and doctors' stamps are not such regions.
"owner": "match" if the page is about the known patient, "mismatch" if it is clearly about someone else (another name, date of birth or national ID than the known ones), "unsure" otherwise."""


# ======================================================================= the model's reply, placed
OCR_LINE_LIMIT, OCR_LINE_CHARS = 90, 200     # what the model is given: the first 90 lines, each cut at 200 characters


def ocr_left_out(words):
    """True when the model's OCR lines leave something out: more lines than it is given, or a line cut short."""
    ls = lines_of(words)
    return len(ls) > OCR_LINE_LIMIT or any(len(" ".join(w["text"] for w in l)) > OCR_LINE_CHARS for l in ls)


def ocr_lines(words, limit=90):
    """Numbered OCR text lines, top to bottom (all words, whatever their confidence)."""
    ls = sorted(lines_of(words), key=lambda l: (min(w["top"] for w in l), min(w["left"] for w in l)))[:limit]
    return ls, "\n".join("%d: %s" % (i + 1, " ".join(w["text"] for w in l)[:200]) for i, l in enumerate(ls))

def exact_category(c, label=None):
    """A category is read as an exact value from the list, never guessed from its wording (operator, 2026-11-15).
    One off the list is placed as other_personal, and the reply check (reply_problems) holds its page."""
    return c if isinstance(c, str) and c in CATEGORIES else "other_personal"


def _repair_json(t):
    """Drop trailing commas and close whatever brackets and string the model left open (the
    4B model routinely omits the final brace; a runaway reply is cut mid-item)."""
    t = re.sub(r",\s*([}\]])", r"\1", t).rstrip()
    stack, in_str, esc = [], False, False
    for ch in t:
        if in_str:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
        elif ch in "{[":
            stack.append("}" if ch == "{" else "]")
        elif ch in "}]" and stack:
            stack.pop()
    if in_str:
        t += '"'
    t = re.sub(r"[,:]\s*$", "", t)
    return t + "".join(reversed(stack))

def parse_model_json(text, label=None, categorize=exact_category):
    """The schema is not enforced by the server for this model family with thinking off, so parse
    tolerantly: strip code fences, start at the first brace, then try the text as it is, repaired,
    and cut at its last closing brace and repaired."""
    t = text.strip().replace("```json", "").replace("```", "")
    a = t.find("{")
    if a < 0:
        raise ValueError("no JSON object")
    t = t[a:]
    out = None
    for cand in (t, _repair_json(t), _repair_json(t[: t.rfind("}") + 1])):
        try:
            out = json.loads(cand)
            break
        except json.JSONDecodeError:
            continue
    if not isinstance(out, dict):
        raise ValueError("unparseable reply")
    items = []
    for it in out.get("items") or []:
        if not isinstance(it, dict):
            continue
        text, box = str(it.get("text") or "").strip(), it.get("box")
        if not text and not box:
            continue                        # an empty entry carries nothing to mask or to hold on
        try:
            line = int(it.get("line") or 0)
        except (TypeError, ValueError):
            line = 0
        items.append(dict(category=categorize(it.get("category"), label), text=text, box=box, line=line))
    for code in out.get("codes") or []:
        box = code.get("box") if isinstance(code, dict) else code
        if box:
            items.append(dict(category="barcode", text="", box=box, line=0))
    unread = [u for u in (out.get("unreadable") or []) if isinstance(u, dict)]
    owner = out.get("owner") if out.get("owner") in ("match", "mismatch", "unsure") else "unsure"
    filing = out.get("filing") if isinstance(out.get("filing"), dict) else {}
    return dict(items=items, unreadable=unread, owner=owner, filing=filing)

class _DuplicateKey(ValueError):
    pass


def _no_duplicates(pairs):
    keys = [k for k, _ in pairs]
    if len(keys) != len(set(keys)):
        raise _DuplicateKey("a key appears twice")     # json.loads would keep only the last copy
    return dict(pairs)


def as_int(v):
    """One strict conversion for a line number: an integer, an integral finite float, or text int() reads whole
    ("2", " +2 "); anything else (a bool, "--1", "1.5", NaN) is None, never an exception."""
    if isinstance(v, bool):
        return None
    if isinstance(v, int):
        return v
    if isinstance(v, float):
        return int(v) if math.isfinite(v) and v.is_integer() else None
    if isinstance(v, str):
        try:
            return int(v.strip())
        except ValueError:
            return None
    return None


def as_box(v):
    """One strict conversion for a box: at least four finite numbers (bools excluded), else None."""
    if not isinstance(v, (list, tuple)) or len(v) < 4:
        return None
    out = []
    for x in v[:4]:
        try:
            if isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x):
                return None
            out.append(float(x))
        except OverflowError:                           # an integer too large for a float
            return None
    return out


def as_text(v):
    """One strict conversion for a detail's text: a string with something in it, else None."""
    return v.strip() if isinstance(v, str) and v.strip() else None


def strict_object(text):
    """The reply as one complete JSON object (a Markdown fence round it is the only wrapping taken off; nothing is
    repaired), refusing any key given twice; None when it is not."""
    t = (text or "").strip()
    fence = re.fullmatch(r"```(?:json)?\s*\n?(.*?)\n?\s*```", t, re.S)
    if fence:
        t = fence.group(1)
    try:
        o = json.loads(t, object_pairs_hook=_no_duplicates)
    except (TypeError, ValueError):
        return None
    return o if isinstance(o, dict) else None


def reply_problems(text):
    """True when the reply misses the minimum the code needs to use it safely. Each field the reader uses goes
    through one strict conversion (as_int, as_box, as_text); one that fails holds the page. Needed: one complete
    object with no key twice (strict_object), the four lists and the owner verdict, every item a mapping with a
    category from the list, a line that converts and is not negative, and text, or for a line-0 item a box;
    a box, where given, must convert; a code entry needs a box to be counted; an unreadable entry is a mapping
    whose box converts. Nothing else is checked. What the conversions do not foresee, the page's own count catches
    (unaccounted, after placement)."""
    o = strict_object(text)
    if o is None or not {"items", "codes", "unreadable", "owner"} <= set(o):
        return True
    if o["owner"] not in ("match", "mismatch", "unsure") or not all(isinstance(o[k], list) for k in ("items", "codes", "unreadable")):
        return True
    for it in o["items"]:
        if not isinstance(it, dict) or it.get("category") not in CATEGORIES or it.get("category") == "barcode" \
                or "line" not in it:            # codes go in "codes"; an item "barcode" is never placed (A4)
            return True
        line = as_int(it["line"])
        if line is None or line < 0:
            return True
        if "box" in it and as_box(it["box"]) is None:
            return True
        if as_text(it.get("text")) is None and not (line == 0 and as_box(it.get("box"))):
            return True
    for c in o["codes"]:
        if as_box(c.get("box") if isinstance(c, dict) else c) is None:
            return True
    return not all(isinstance(u, dict) and as_box(u.get("box")) for u in o["unreadable"])


def lines_not_supplied(text, n_lines):
    """True when an item names an OCR line beyond the n_lines the model was given (operator, 2026-11-15: such a
    detail is "not placed", a hold, not an unusable reply). The item itself stays counted (unaccounted)."""
    o = strict_object(text)
    if o is None or not isinstance(o.get("items"), list):
        return False                                   # an unusable reply holds through reply_problems
    lines = [as_int(it.get("line")) for it in o["items"] if isinstance(it, dict)]
    return any(n is not None and n > n_lines for n in lines)


def unaccounted(text, parsed, counts):
    """The page's own count: every item and code entry the reply listed ends placed or recorded as unplaced (one
    trace entry each), and every unreadable entry is kept or set aside as read. True when the counts differ."""
    o = strict_object(text)
    if o is None or not all(isinstance(o.get(k), list) for k in ("items", "codes", "unreadable")):
        return True
    listed = len(o["items"]) + len(o["codes"])
    traced = sum(1 for t in counts.get("trace", []) if t.get("mech") != "extra_listing_released")
    return not (listed == len(parsed["items"]) == traced) or len(o["unreadable"]) != counts.get("unreadable")


def model_box(box, W, H, off=(0, 0)):
    """Model box (0-1000 relative, occasionally 0-1) -> page pixels [x1, y1, x2, y2], or None.
    W, H are the size of the image the model saw, in page pixels; off is where it sits on the page."""
    try:
        b = [float(v) for v in box][:4]
    except (TypeError, ValueError, OverflowError):
        return None
    if len(b) != 4 or not all(math.isfinite(v) for v in b):     # NaN or infinity: no place on the page
        return None
    scale = 1.0 if max(b) <= 1.0 else 1000.0
    x1, y1, x2, y2 = b[0] / scale * W, b[1] / scale * H, b[2] / scale * W, b[3] / scale * H
    x1, x2 = sorted((max(0, x1), min(W, x2))); y1, y2 = sorted((max(0, y1), min(H, y2)))
    if x2 - x1 < 2 or y2 - y1 < 2:
        return None
    return [x1 + off[0], y1 + off[1], x2 + off[0], y2 + off[1]]

CROP_INK = 160       # round 3: a pixel darker than this is ink

CROP_PAD = 40        # px of paper kept around the page's ink

def ink_frame(img):
    """Round 3: (x, y, w, h) of the page's ink plus a margin — the model is sent this crop at the
    whole page's scale, so a short document's blank lower half costs no image tokens and the text
    keeps its resolution. A noisy or shadowed scan's ink spans the page: no crop."""
    W, H = img.size
    bb = img.convert("L").point(lambda v: 255 if v < CROP_INK else 0).getbbox()
    if not bb:
        return 0, 0, W, H
    x1, y1 = max(0, bb[0] - CROP_PAD), max(0, bb[1] - CROP_PAD)
    x2, y2 = min(W, bb[2] + CROP_PAD), min(H, bb[3] + CROP_PAD)
    return x1, y1, x2 - x1, y2 - y1

def strip_label(t):
    return re.sub(r"^\s*[^:\d]{1,40}:\s*", "", t).strip()

def place_digits(target, lines):
    """All occurrences of a digit string (exact, or one substitution when long) in the lines'
    digit streams, OCR look-alikes folded -> word boxes (x, y, w, h)."""
    found = []
    for line in lines:
        digs, owner = [], []
        for wi, w in enumerate(line):
            for ch in R.fuzzy_digits(w["text"]):
                digs.append(ch); owner.append(wi)
        s = "".join(digs)
        L = len(target)
        for i in range(0, len(s) - L + 1):
            win = s[i:i + L]
            miss = sum(1 for a, b in zip(win, target) if a != b)
            if miss == 0 or (L >= 9 and miss <= 1):
                found.append(wbox([line[k] for k in sorted(set(owner[i:i + L]))]))
    return found

# round 3: a name printed with a professional title is a clinician's (the prompt excludes them); on
# dev the model listed such names as personal, sometimes in a loop, holding clean pages
TITLE_RE = re.compile(r"^\s*(lek|dr|prof|mgr|piel)\b\.?", re.I)

ICD_RE = re.compile(r"^[A-TV-Z][0-9]{2}(\.[0-9A-Z]{1,4})?[,;.]?$")   # an ICD-10 code is never personal

def place_text(target, lines):
    """Consecutive words on one line whose folded concatenation matches `target` closely. A window
    made only of ICD-10-shaped codes is never masked, whatever the model called it."""
    found = []
    tn = norm(target)
    if len(tn) < 3:
        return found
    for line in lines:
        ws = [norm(w["text"]) for w in line]
        best = []
        for i in range(len(ws)):
            acc = ""
            for j in range(i, len(ws)):
                acc += ws[j]
                if len(acc) > len(tn) * 1.4 + 2:
                    break
                if all(ICD_RE.match(w["text"].strip()) for w in line[i:j + 1]):
                    continue
                r = SequenceMatcher(None, acc, tn).ratio()
                if (len(tn) <= 5 and acc == tn) or (len(tn) > 5 and r >= 0.84):
                    best.append((r, i, j))
        taken = set()
        for r, i, j in sorted(best, reverse=True):
            if not taken.intersection(range(i, j + 1)):
                taken.update(range(i, j + 1))
                found.append(wbox(line[i:j + 1]))
    return found

def locate(text, cat, lines):
    found = []
    digits = re.sub(r"\D", "", text)
    if cat in DIGITISH and len(digits) >= 4:
        found = place_digits(digits, lines)
        if not found and cat == "phone" and len(digits) > 9:
            found = place_digits(digits[-9:], lines)     # printed without the country code
    if not found:
        found = place_text(text, lines)
        if not found and "," in text:
            for part in text.split(","):
                found += place_text(part, lines)
    return found

def locate_loose(text, cat, line):
    """Within the one OCR line the model named: a shared run of five or more digits, or a text
    window at ratio 0.6 — for values the OCR read, but garbled."""
    digits = re.sub(r"\D", "", text)
    if cat in DIGITISH and len(digits) >= 5:
        digs, owner = [], []
        for wi, w in enumerate(line):
            for ch in R.fuzzy_digits(w["text"]):
                digs.append(ch); owner.append(wi)
        s = "".join(digs)
        m = SequenceMatcher(None, s, digits).find_longest_match(0, len(s), 0, len(digits))
        if m.size >= 5:
            return [wbox([line[k] for k in sorted(set(owner[m.a:m.a + m.size]))])]
        return []
    tn, best = norm(text), None
    for i in range(len(line)):
        acc = ""
        for j in range(i, len(line)):
            acc += norm(line[j]["text"])
            r = SequenceMatcher(None, acc, tn).ratio()
            if r >= 0.6 and (best is None or r > best[0]):
                best = (r, i, j)
            if len(acc) > len(tn) * 1.6 + 2:
                break
    return [wbox(line[best[1]:best[2] + 1])] if best else []

def unreadable_read(u, words, W, H, off=(0, 0)):
    """Round 3: does an 'unreadable' report's box hold only words the OCR read at or above its
    confidence floor? Then the model had that text in the OCR lines, and the report is dropped
    (on dev, such reports sat over labels and a clinician's sticker). A report with no box, over
    no OCR word, or over any low-confidence word still holds."""
    b = model_box(u.get("box"), W, H, off)
    if not b:
        return False
    inside = [w for w in words if w["text"].strip() and w["left"] < b[2] and w["left"] + w["width"] > b[0]
              and w["top"] < b[3] and w["top"] + w["height"] > b[1]]
    return bool(inside) and all(w["conf"] >= R.CONF_MIN for w in inside)

_BOX = {"type": "array", "items": {"type": "integer"}, "minItems": 4, "maxItems": 4}

REPLY_SCHEMA = {   # pilot: the prompt's reply shape, sent as Ollama's "format" when --schema is set
    "type": "object", "required": ["items", "codes", "unreadable", "owner"],
    "properties": {
        "items": {"type": "array", "items": {"type": "object", "required": ["category", "text", "line"],
                  "properties": {"category": {"type": "string", "enum": CATEGORIES}, "text": {"type": "string"},
                                 "line": {"type": "integer"}, "box": _BOX}}},
        "codes": {"type": "array", "items": _BOX},
        "unreadable": {"type": "array", "items": {"type": "object", "required": ["box", "reason"],
                       "properties": {"box": _BOX, "reason": {"type": "string"}}}},
        "owner": {"type": "string", "enum": ["match", "mismatch", "unsure"]}}}

OWN_BOX_POLICIES = ("paint", "hold")

# pilot: which extra listings of a placed value hold the page. "all" (rounds 2-4): any. "line0": only a
# copy the model says the OCR does not have (line 0); a listing naming an OCR line that lacks the value,
# for a value placed elsewhere on the page, is taken as the same occurrence listed twice.
OCC_POLICIES = ("all", "line0")   # what an unplaced line-0 item's own box does (paint: rounds 2-4)

def _boxes_meet(a, b):
    """Do two (x, y, w, h) word boxes overlap at all?"""
    return a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]


def _confident_words_under(b, words):
    """How many words the OCR read at or above its floor lie under an (x1, y1, x2, y2) box."""
    return sum(1 for w in words if w["text"].strip() and w["conf"] >= R.CONF_MIN and w["left"] < b[2]
               and w["left"] + w["width"] > b[0] and w["top"] < b[3] and w["top"] + w["height"] > b[1])

def place(parsed, words, W, H, numbered=None, frame=None, own_box="paint", occ="all", owner_hold=True, shipped=False):
    """Model items -> (boxes as x1,y1,x2,y2, holds, counts). Every occurrence on the page is
    masked. Order: an exact or fuzzy match anywhere in the OCR; then a loose match in the line
    the model named; then — only for what the model says the OCR does not have at all (line 0),
    and for barcodes — the model's own box. An item that still has no place holds the page with
    nothing painted: a guessed box lands on clinical text more often than on the detail. frame is
    the (x, y, w, h) of the page the model saw (round 3: the ink crop); the model's boxes are in it.
    own_box "hold" paints nothing from the model's own box (the page is held either way).
    counts["trace"] records, per item, which placement mechanism fired, as a category (no values).
    owner_hold False (pilot): the model's owner verdict is still reported (the page JSON's "owner") but
    does not hold the page; meant for a union whose rules arm runs the owner check."""
    if own_box not in OWN_BOX_POLICIES or occ not in OCC_POLICIES:
        raise ValueError("unknown own-box or occurrence policy")
    fx, fy, fw, fh = frame or (0, 0, W, H)
    trace = []
    lines = lines_of(words)
    boxes, holds, placed, unplaced = [], [], 0, 0
    listed, where, named = {}, {}, {}   # per value: times listed, where found, the OCR lines the model named
    cats, unread = {}, {}       # per value: its categories, and the model's boxes where it says the OCR has it not
    codes_reported = 0
    reread = []                 # regions a second read may find a value in: own boxes, named lines
    for it in parsed["items"]:
        text, cat, line = strip_label(it["text"]), it["category"], it.get("line", 0)
        if cat == "person_name" and TITLE_RE.match(text):
            trace.append(dict(cat=cat, mech="clinician_title", line0=not line))
            continue                          # a clinician: neither masked nor held (round 3)
        if cat == "barcode":
            trace.append(dict(cat=cat, mech="code_counted", line0=True))
            # Round 2: codes are the barcode reader's job (A1). On the dev corpus the model's code
            # boxes sat 200-400 px off, over the drug list. The count still matters: a code the model
            # saw but the reader did not find holds the page (see score.union_of).
            codes_reported += 1
            continue
        found, mech = [], None
        if text:
            found = locate(text, cat, lines)
            mech = "anywhere" if found else None
            if not found and numbered and 0 < line <= len(numbered):
                found = locate(text, cat, [numbered[line - 1]])
                mech = "named_line" if found else None
                if not found:
                    found = locate_loose(text, cat, numbered[line - 1])
                    mech = "named_line_loose" if found else None
            key = norm(text)
            listed[key] = listed.get(key, 0) + 1
            if numbered and 0 < line <= len(numbered):
                named.setdefault(key, []).append((text, cat, numbered[line - 1]))
            where.setdefault(key, set()).update(tuple(b) for b in found)
            cats.setdefault(key, set()).add(cat)
            if not line:
                unread.setdefault(key, []).append(model_box(it.get("box"), fw, fh, (fx, fy)))
        if found:
            placed += 1
            boxes += [pad_word_box(b, W, H, words) for b in found]
            trace.append(dict(cat=cat, mech=mech, line0=not line, n=len(found)))
            continue
        unplaced += 1
        mb = model_box(it.get("box"), fw, fh, (fx, fy)) if not line else None
        if mb:              # padded per axis, 12 % of the box's own width and height
            gx, gy = max(12, int(0.12 * (mb[2] - mb[0]))), max(12, int(0.12 * (mb[3] - mb[1])))
            ob = [max(0, mb[0] - gx), max(0, mb[1] - gy), min(W, mb[2] + gx), min(H, mb[3] + gy)]
            reread.append([int(v) for v in ob])
            if own_box == "paint":
                boxes.append(ob)
            trace.append(dict(cat=cat, mech="own_box_" + ("painted" if own_box == "paint" else "held"), line0=True,
                              box=[int(v) for v in ob], over_read_words=_confident_words_under(ob, words)))
        else:
            trace.append(dict(cat=cat, mech="unplaced_named_line" if line else "unplaced_no_box", line0=not line))
            if numbered and 0 < line <= len(numbered) and numbered[line - 1]:
                lb, lh = wbox(numbered[line - 1]), line_height(numbered[line - 1], H)
                reread.append([0, max(0, int(lb[1] - lh)), W, min(H, int(lb[1] + lb[3] + lh))])   # the whole named line (wbox: x, y, w, h)
        holds.append("unplaced_item")
    # listed more often than found: a copy the OCR could not read (a sticker, a header) is still bare
    extra = [k for k, n in listed.items() if where.get(k) and n > len(where[k])]
    if occ == "line0":          # only copies the model says the OCR never read keep the hold
        extra_all, extra = extra, [k for k in extra if unread.get(k)]
        if shipped:             # cold review A1: unless a named line holds a loose match that no found box covers
            extra += [k for k in extra_all if k not in extra and any(
                b and not any(_boxes_meet(b, f) for f in where.get(k, ())) for t, c, ln in named.get(k, ())
                for b in locate_loose(t, c, ln))]
        if len(extra) < len(extra_all):
            trace.append(dict(cat="any", mech="extra_listing_released", line0=False, n=len(extra_all) - len(extra)))
    if extra:
        holds.append("occurrence_unplaced")
        for k in extra:         # a missing copy the model boxed where it says the OCR has nothing
            for mb in unread.get(k, []):
                if mb:
                    gx, gy = max(12, int(0.12 * (mb[2] - mb[0]))), max(12, int(0.12 * (mb[3] - mb[1])))
                    reread.append([max(0, int(mb[0] - gx)), max(0, int(mb[1] - gy)),
                                   min(W, int(mb[2] + gx)), min(H, int(mb[3] + gy))])
    # round 3: the case numbers among them whose every missing copy the model says the OCR never
    # read, each with the model's own box — what a barcode's printed line holds (score.py may excuse)
    case_boxes = [[int(v) for v in b] for k in extra if cats[k] == {"case_number"}
                  and len(unread.get(k, [])) >= listed[k] - len(where[k]) and all(unread[k]) for b in unread[k]]
    unread_case = sum(1 for k in extra if cats[k] == {"case_number"}
                      and len(unread.get(k, [])) >= listed[k] - len(where[k]) and all(unread[k]))
    unread_kept = [u for u in parsed["unreadable"] if not unreadable_read(u, words, fw, fh, (fx, fy))]
    if unread_kept:
        # hold, paint nothing: the page waits for the operator anyway, and a guessed region box
        # covered clinical text on the dev corpus more often than it covered a personal detail
        holds.append("model_unreadable")
    if parsed["owner"] == "mismatch" and owner_hold:   # only a contradiction raises a question (intake rule)
        holds.append("owner_mismatch")
    return boxes, sorted(set(holds)), dict(items=len(parsed["items"]), placed=placed, unplaced=unplaced,
                                           codes_reported=codes_reported, unreadable=len(parsed["unreadable"]),
                                           unreadable_dropped=len(parsed["unreadable"]) - len(unread_kept),
                                           extra_copies=len(extra),
                                           extra_copies_unread_case=unread_case, unread_case_boxes=case_boxes,
                                           trace=trace, own_box=own_box, reread_regions=reread)


# ======================================================================================== barcodes
def zbar_version():
    exe = shutil.which("zbarimg")
    if not exe:
        return None
    r = subprocess.run([exe, "--version"], capture_output=True, text=True)
    return r.stdout.strip() or None

QUIET_PX = 24        # a run of blank columns this wide ends a code (bars' spaces are narrower)

def _extent(band_means, x0, limit=1400):
    """From column x0 inside a code's row band, walk left and right until a quiet zone."""
    def walk(step):
        x, run, last_dark = x0, 0, x0
        while 0 <= x < len(band_means) and abs(x - x0) < limit:
            if band_means[x] > 170:          # a light column
                run += 1
                if run >= QUIET_PX:
                    break
            else:
                run, last_dark = 0, x
            x += step
        return last_dark
    return walk(-1), walk(1)

BAR_ROW = 0.25       # round 3: a row this dark across the code's width is still bars

BAR_REACH = 400      # how far above and below zbar's outline the bars are looked for, in px

def _vextent(img, x1, x2, y1, y2):
    """Round 3: zbar's outline can also be a horizontal sliver (the scan lines it read, on a
    shadowed page); walk up and down from it while the rows across the code's width stay as dark
    as bars. Returns the bars' top and bottom rows."""
    from PIL import Image
    W, H = img.size
    top, bot = max(0, y1 - BAR_REACH), min(H, y2 + 1 + BAR_REACH)
    if x2 <= x1 or bot <= top:
        return y1, y2
    rows = list(img.crop((x1, top, x2 + 1, bot)).resize((1, bot - top), Image.Resampling.BOX).getdata())
    dark = lambda y: (255 - rows[y - top]) / 255.0 >= BAR_ROW
    a, b = y1, y2
    while a - 1 >= top and dark(a - 1):
        a -= 1
    while b + 1 < bot and dark(b + 1):
        b += 1
    return a, b

def _zbar_outlines(exe, png, timeout):
    r = subprocess.run([exe, "--xml", "-q", png], capture_output=True, text=True, timeout=timeout)
    if r.returncode not in (0, 4):          # 4 = scanned fine, nothing found
        raise RuntimeError("zbarimg failed")
    polys = []
    for m in re.finditer(r"<polygon points='([^']*)'", r.stdout):   # only the outline is read
        pts = [tuple(int(v) for v in p.split(",")) for p in m.group(1).split()]
        polys.append(([p[0] for p in pts], [p[1] for p in pts]))
    return polys

# Round 3: the printed line beside or below a code — its human-readable text, usually the same
# number (round 2: OCR never read 4 of the 5 leaked case numbers, most of them this line). Found by
# where the ink is, never by reading it. Distances are in bar heights (h) of the code.
INK_MIN = 3          # dark pixels in a column (or row) that count as ink

LINE_GAP = 0.35      # a blank run this wide ends a cluster of printed characters

LINE_BELOW = 0.3     # a line below must start within this distance of the bars

LINE_MAX_H = 0.6     # taller than this, what lies below is not one printed line: left alone

def _clusters(profile, max_gap):
    """(start, end) of every run of ink columns (or rows) whose inner gaps are under max_gap."""
    out, start, end, gap = [], None, None, 0
    for i, v in enumerate(profile):
        if v >= INK_MIN:
            if start is None:
                start = i
            end, gap = i, 0
        elif start is not None:
            gap += 1
            if gap >= max_gap:
                out.append((start, end))
                start, gap = None, 0
    if start is not None:
        out.append((start, end))
    return out

def _dark_counts(img, box, axis):
    """Dark-pixel counts of img's box, per column (axis 0) or per row (axis 1)."""
    from PIL import Image
    x1, y1, x2, y2 = box
    if x2 <= x1 or y2 <= y1:
        return []
    crop = img.crop(box)
    n = (y2 - y1) if axis == 0 else (x2 - x1)
    size = (x2 - x1, 1) if axis == 0 else (1, y2 - y1)
    return [(255 - m) * n / 255.0 for m in crop.resize(size, Image.Resampling.BOX).getdata()]

def _printed_line(img, x1, y1, x2, y2):
    """Boxes over the ink beside (to the right, within max(code width, 3h)) and directly below a
    code whose bars span x1..x2, y1..y2 on the sharpened black-and-white page."""
    W, H = img.size
    h, w = max(1, y2 - y1), max(1, x2 - x1)
    gap, pad = max(4, int(LINE_GAP * h)), max(8, int(0.1 * h))
    out = []
    right = (x2 + 1, y1, min(W, x2 + 1 + max(w, 3 * h)), y2 + 1)
    for a, b in _clusters(_dark_counts(img, right, 0), gap):
        cols = (right[0] + a, y1, right[0] + b + 1, y2 + 1)
        rows = [i for i, v in enumerate(_dark_counts(img, cols, 1)) if v >= 1]
        if rows:
            out.append([cols[0] - pad, y1 + rows[0] - pad, cols[2] + pad, y1 + rows[-1] + 1 + pad])
    lx1, lx2 = max(0, x1 - w // 10), min(W, x2 + w // 10)
    below = (lx1, y2 + 1, lx2, min(H, y2 + 1 + int((LINE_BELOW + LINE_MAX_H) * h)))
    runs = _clusters(_dark_counts(img, below, 1), max(4, int(0.08 * h)))
    if runs and runs[0][0] <= LINE_BELOW * h and runs[0][1] - runs[0][0] <= LINE_MAX_H * h:
        r0, r1 = below[1] + runs[0][0], below[1] + runs[0][1] + 1
        cols = [i for i, v in enumerate(_dark_counts(img, (lx1, r0, lx2, r1), 0)) if v >= 1]
        if cols:
            out.append([lx1 + cols[0] - pad, r0 - pad, lx1 + cols[-1] + 1 + pad, r1 + pad])
    return [[max(0, b[0]), max(0, b[1]), min(W, b[2]), min(H, b[3])] for b in out]

def find_codes(png, timeout=60, printed_line=False, *, tmpdir):
    """Boxes [x1, y1, x2, y2] covering every barcode zbar can locate — on the page as it is, and
    on a sharpened black-and-white copy (blur and JPEG smear thin bars; sharpening recovers them).
    zbar's outline can be a sliver (one edge of the code, at the bars' full height), so it is only
    the anchor: the code's width is measured on the sharpened copy out to the quiet zone on each
    side, then padded. Raises if zbar or ImageMagick is missing or fails (the caller holds).
    With printed_line (round 3), returns (code boxes, boxes over each code's printed line)."""
    import os, tempfile
    from PIL import Image
    exe, im = shutil.which("zbarimg"), shutil.which("magick") or shutil.which("convert")
    if not exe or not im:
        raise RuntimeError("zbarimg or ImageMagick not found")
    fd, sharp = tempfile.mkstemp(suffix=".png", dir=_work_dir(tmpdir))
    os.close(fd)
    try:
        r = subprocess.run([im, png, "-colorspace", "Gray", "-unsharp", "0x3+2.5+0", "-threshold", "50%", sharp],
                           capture_output=True, timeout=timeout)
        if r.returncode != 0:
            raise RuntimeError("sharpening failed")
        polys = _zbar_outlines(exe, png, timeout) + _zbar_outlines(exe, sharp, timeout)
        if not polys:
            return ([], []) if printed_line else []
        img = Image.open(sharp).convert("L")
        img.load()
    finally:
        os.unlink(sharp)
    W, H = img.size
    boxes, lines = [], []
    for xs, ys in polys:
        y1, y2 = max(0, min(ys)), min(H - 1, max(ys))
        band = img.crop((0, y1, W, y2 + 1)).resize((W, 1), Image.Resampling.BOX)
        means = list(band.getdata())
        left, right = _extent(means, min(xs))
        left2, right2 = _extent(means, max(xs))
        x1, x2 = min(left, left2, min(xs)), max(right, right2, max(xs))
        y1, y2 = _vextent(img, x1, x2, y1, y2)
        gy = max(16, int(0.12 * (y2 - y1)))
        box = [max(0, x1 - 12), max(0, y1 - gy), min(W, x2 + 12), min(H, y2 + gy)]
        if not any(_overlap(box, b) > 0.5 for b in boxes):      # the two passes find the same code
            boxes.append(box)
            if printed_line:
                lines += _printed_line(img, x1, y1, x2, y2)
    return (boxes, lines) if printed_line else boxes

def _overlap(a, b):
    ix = max(0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0, min(a[3], b[3]) - max(a[1], b[1]))
    small = min((a[2] - a[0]) * (a[3] - a[1]), (b[2] - b[0]) * (b[3] - b[1])) or 1
    return ix * iy / small

# Round 3: a sticker's small print beside and above its barcode is where the page OCR most often
# reads nothing (round 2: 4 of the 5 leaked case numbers; on dev, 13 of 13 sticker case numbers).
# Re-read each code's neighbourhood with the code blanked out, at twice the size, as sparse text.
REGION = dict(left=0.2, right=1.0, up=2.5, down=0.5)    # the neighbourhood, in code widths / heights

REGION_SCALE = 2

SAME_WORD = 0.3      # a re-read word overlapping a page-OCR word this much (of the smaller) is dropped

def _area_overlap(a, b):
    ix = max(0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0, min(a[3], b[3]) - max(a[1], b[1]))
    small = min((a[2] - a[0]) * (a[3] - a[1]), (b[2] - b[0]) * (b[3] - b[1])) or 1
    return ix * iy / small

def _group_lines(words, tag):
    """Sparse-text OCR puts words on lines of their own; regroup them by vertical overlap."""
    lines = []
    for w in sorted(words, key=lambda w: (w["top"], w["left"])):
        c = w["top"] + w["height"] / 2
        for ln in lines:
            if abs(ln["c"] - c) <= 0.5 * max(ln["h"], w["height"]):
                ln["ws"].append(w)
                break
        else:
            lines.append(dict(c=c, h=w["height"], ws=[w]))
    for i, ln in enumerate(lines):
        for w in ln["ws"]:
            w["line_key"] = (tag, str(i), "0")
    return words

def region_words(png, code_boxes, page_words, lang="pol", timeout=120, *, tmpdir):
    """Word dicts (as redact_ids.parse_tsv's, in page pixels) read around each code, minus any word
    the page OCR already has there. Raises if tesseract fails (the caller holds)."""
    from PIL import Image
    if not code_boxes:
        return []
    with Image.open(png) as im:
        W, H = im.size
    regions = []
    for b in code_boxes:
        w, h = b[2] - b[0], b[3] - b[1]
        regions.append((max(0, b[0] - int(REGION["left"] * w)), max(0, b[1] - int(REGION["up"] * h)),
                        min(W, b[2] + int(REGION["right"] * w)), min(H, b[3] + int(REGION["down"] * h))))
    return read_regions(png, regions, page_words, blank=code_boxes, lang=lang, timeout=timeout, tag="code", tmpdir=tmpdir)

def read_regions(png, regions, page_words, blank=(), scale=None, lang="pol", timeout=120, tag="reg", psm="11",
                 *, tmpdir):
    """Re-read each (x1, y1, x2, y2) region of a page, enlarged scale times (default REGION_SCALE),
    with the blank boxes whitened first. Word dicts in page pixels, minus any word the page OCR (or an
    earlier region) already has there. Raises if tesseract fails (the caller holds)."""
    import csv, io, os, tempfile
    from PIL import Image, ImageDraw
    scale = scale or REGION_SCALE
    img = Image.open(png).convert("L")
    W, H = img.size
    if blank:
        d = ImageDraw.Draw(img)
        for b in blank:
            d.rectangle(b, fill=255)
    known = [(w["left"], w["top"], w["left"] + w["width"], w["top"] + w["height"]) for w in page_words]
    out = []
    for i, reg in enumerate(regions):
        reg = (max(0, int(reg[0])), max(0, int(reg[1])), min(W, int(reg[2])), min(H, int(reg[3])))
        if reg[2] - reg[0] < 8 or reg[3] - reg[1] < 8:
            continue
        crop = img.crop(reg).resize(((reg[2] - reg[0]) * scale, (reg[3] - reg[1]) * scale),
                                    Image.Resampling.LANCZOS)
        fd, tmp = tempfile.mkstemp(suffix=".png", dir=_work_dir(tmpdir))
        os.close(fd)
        try:
            crop.save(tmp)
            r = subprocess.run(["tesseract", tmp, "stdout", "-l", lang, "--psm", psm, "tsv"],
                               capture_output=True, text=True, timeout=timeout)
        finally:
            os.unlink(tmp)
        if r.returncode != 0:
            raise RuntimeError("tesseract failed")
        got = []
        for row in csv.DictReader(io.StringIO(r.stdout), delimiter="\t", quoting=csv.QUOTE_NONE):
            try:
                if int(row["level"]) != 5 or not (row["text"] or "").strip():
                    continue
                x, y = reg[0] + int(row["left"]) // scale, reg[1] + int(row["top"]) // scale
                ww, hh = max(1, int(row["width"]) // scale), max(1, int(row["height"]) // scale)
            except (ValueError, KeyError, TypeError):
                continue
            box = (x, y, x + ww, y + hh)
            if any(_area_overlap(box, k) >= SAME_WORD for k in known):
                continue
            known.append(box)
            got.append(dict(text=row["text"].strip(), conf=float(row["conf"]), left=x, top=y, width=ww, height=hh))
        out += _group_lines(got, "%s%d" % (tag, i))
    return out


# ========================================================================= the local Ollama server
DEFAULT_BASE = "http://127.0.0.1:11434"

class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """Every redirect is refused: the local server's answer must come from 127.0.0.1 itself, never from where a
    redirect points."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise urllib.error.HTTPError(req.full_url, code, "redirect refused", headers, fp)


class OllamaClient:
    def __init__(self, base=DEFAULT_BASE, timeout=900):
        u = urlparse(base)
        if u.scheme != "http" or u.hostname not in ("127.0.0.1", "::1"):
            raise ValueError("refusing a non-loopback Ollama address")
        self.base = base.rstrip("/")
        self.timeout = timeout
        self._open = urllib.request.build_opener(urllib.request.ProxyHandler({}), _NoRedirect()).open

    def _req(self, method, path, body=None):
        data = None if body is None else json.dumps(body).encode("utf-8")
        req = urllib.request.Request(self.base + path, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
        with self._open(req, timeout=self.timeout) as r:
            return json.loads(r.read().decode("utf-8"))

    def version(self):
        return self._req("GET", "/api/version").get("version")

    def digest(self, model):
        """The named model's digest: the sha256 of its own manifest in the local store. Reads that
        one file only, never the list of installed models."""
        import hashlib, os
        name, _, tag = model.partition(":")
        if "/" not in name:
            name = "library/" + name
        store = os.environ.get("OLLAMA_MODELS") or os.path.expanduser("~/.ollama/models")
        p = os.path.join(store, "manifests", "registry.ollama.ai", name, tag or "latest")
        try:
            with open(p, "rb") as fh:
                return hashlib.sha256(fh.read()).hexdigest()
        except OSError:
            return None

    def chat(self, model, prompt, images_b64=(), schema=None, options=None, think=False, keep_alive="30m"):
        """One non-streaming chat turn. Returns content plus Ollama's own timing counters."""
        msg = {"role": "user", "content": prompt}
        if images_b64:
            msg["images"] = list(images_b64)
        body = {"model": model, "messages": [msg], "stream": False, "options": dict(options or {}),
                "keep_alive": keep_alive, "think": bool(think)}
        if schema is not None:
            body["format"] = schema
        t0 = time.monotonic()          # not wall-clock: a sleeping Mac must not inflate the timing
        r = self._req("POST", "/api/chat", body)
        ns = lambda k: (r.get(k) or 0) / 1e9
        return dict(content=(r.get("message") or {}).get("content", ""), wall_s=round(time.monotonic() - t0, 3),
                    load_s=round(ns("load_duration"), 3), prompt_tokens=r.get("prompt_eval_count"),
                    prompt_s=round(ns("prompt_eval_duration"), 3), gen_tokens=r.get("eval_count"),
                    gen_s=round(ns("eval_duration"), 3), done_reason=r.get("done_reason"))

# ==================================================================================== one page, per layer
def _work_dir(tmpdir):
    """Temporary copies of a page go only to the caller's work folder (the tool's --work, the benchmark's run
    folder), never the system temp folder: an existing directory is required."""
    if not tmpdir or not os.path.isdir(tmpdir) or os.path.islink(tmpdir):
        raise ValueError("private mode's masking needs an existing work folder for its temporary page copies")
    return tmpdir


def rules_page(work_png, words, W, H, known, label, prefix, lang="pol", *, tmpdir, shipped=False):
    """The rules layer on one page (the benchmark's A1). `words` are the page's first-pass OCR words in
    the frame of `work_png` (today's masking's rotated render). Returns (masks as x1,y1,x2,y2, holds,
    owner verdict, counts). Every barcode found is masked with the printed line beside or below it; the
    code's neighbourhood is re-read so the rules see a sticker's small print. Cannot look for codes:
    holds (fail closed)."""
    extra, code_fail = [], False
    try:
        code_boxes, line_boxes = find_codes(work_png, printed_line=True, tmpdir=tmpdir)
    except Exception:                                   # fail closed: cannot look for codes
        code_boxes, line_boxes, code_fail = [], [], True
    if not code_fail:
        try:                                            # the re-read failing never throws away codes found
            extra = region_words(work_png, code_boxes, words, lang=lang, tmpdir=tmpdir)
        except Exception:
            code_fail = True
    words = words + extra
    boxes, holds, owner, low = rules(words, W, H, known, label, prefix, shipped)
    if code_fail:
        holds = sorted(set(holds) | {"codes_unavailable"})
    masks = [pad_word_box(b, W, H, words) for b in boxes]
    low_bare = [b for b in low if not _inside(b, masks + code_boxes + line_boxes)]
    if low_bare:
        holds = sorted(set(holds) | {"low_conf_digits"})
    return masks + code_boxes + line_boxes, holds, owner, dict(
        n_boxes=len(boxes), n_codes=len(code_boxes), n_code_lines=len(line_boxes),
        code_lines=[[int(v) for v in b] for b in line_boxes], n_reread_words=len(extra), n_low_conf=len(low),
        n_low_conf_bare=len(low_bare))


def relatives_line(known):
    # the harness's people always have a relation and a phone; the tool's identity file has neither for a relative
    return "; ".join("%s %s" % (r["first"], r["last"]) + (" (%s)" % r["relation"] if r["relation"] else "")
                     + (", tel. %s" % r["phone"] if r["phone"] else "") for r in known["relatives"])


def model_page(work_png, words, known, client=None, *, label=None, model=MODEL, prompt=None, options=None,
               max_side=MAX_SIDE, crop=True, schema=True, own_box=OWN_BOX, occ=OCC, owner_hold=True, lang="pol",
               tmpdir, fetch=None, second_read=None, reply_check="strict", categorize=exact_category):
    """The local model on one page (the benchmark's A2). The page, cropped to its ink at the whole page's
    scale, and the numbered OCR lines (with the re-read around each code) go to the model; its reply is
    placed by `place`. A reply that cannot be read holds the page (model_failed), one cut off at the reply
    cap too (model_truncated). `fetch(prompt, image_b64, timing)` returns the reply text and may fill
    `timing` (default: one chat turn on `client`); `second_read(parsed, words, W, H, numbered, frame,
    counts)` is a benchmark-only step returning (boxes, holds, counts, seconds). Returns a dict: boxes
    (x1,y1,x2,y2), holds, counts, owner, filing, raw, timing, prep_s, sent_px."""
    from PIL import Image
    prompt = PROMPT_PL if prompt is None else prompt
    options = dict(OPTIONS) if options is None else options
    img = Image.open(work_png).convert("RGB")
    W, H = img.size
    scale = min(1.0, max_side / max(W, H))           # the whole page's scale, crop or not
    frame = ink_frame(img) if crop else (0, 0, W, H)
    img = img.crop((frame[0], frame[1], frame[0] + frame[2], frame[1] + frame[3]))
    img = img.resize((max(1, round(frame[2] * scale)), max(1, round(frame[3] * scale))), Image.Resampling.LANCZOS)
    buf = io.BytesIO(); img.save(buf, "PNG")
    t_prep, code_fail = time.monotonic(), False
    try:            # the same re-read of each code's neighbourhood as the rules layer's
        words = words + region_words(work_png, find_codes(work_png, tmpdir=tmpdir), words, lang=lang, tmpdir=tmpdir)
    except Exception:
        code_fail = True
    prep_s = round(time.monotonic() - t_prep, 3)
    numbered, ocr_text = ocr_lines(words)
    text = prompt.format(rels=relatives_line(known), ocr=ocr_text or "(none)",
                         **dict({k: known[k] for k in ("first", "last", "dob", "nid", "street", "postcode", "city", "phone", "email")},
                                nid=known["nid"] or "not on file"))    # the tool never holds the whole number
    if fetch is None:
        def fetch(text, image_b64, timing):
            r = client.chat(model, text, [image_b64], options=options, think=False,
                            schema=REPLY_SCHEMA if schema else None)
            raw = r.pop("content")
            timing.update(r)
            return raw
    timing, raw, t0 = {}, "", time.monotonic()
    try:
        raw = fetch(text, base64.b64encode(buf.getvalue()).decode(), timing)
        parsed = parse_model_json(raw, label, categorize)
    except Exception as e:                      # fail closed: no model output -> hold the page
        parsed = None
        timing = dict(timing, error=type(e).__name__)
        timing.setdefault("wall_s", round(time.monotonic() - t0, 3))   # a failure still costs time
    if parsed is None:
        boxes, holds, counts = [], ["model_failed"], {}
        owner, filing = "unsure", {}
    else:
        boxes, holds, counts = place(parsed, words, W, H, numbered, frame, own_box=own_box, occ=occ,
                                     owner_hold=owner_hold, shipped=reply_check == "strict")
        if second_read and counts["reread_regions"]:
            boxes, holds, counts, sr_s = second_read(parsed, words, W, H, numbered, frame, counts)
            prep_s += sr_s
        owner, filing = parsed["owner"], parsed["filing"]
        if timing.get("done_reason") == "length":      # cut off: what it did not list is unknown
            holds = sorted(set(holds) | {"model_truncated"})
        if reply_check == "strict" and reply_problems(raw):   # what ships; the rounds ran "lenient"
            holds = sorted(set(holds) | {"reply_malformed"})
        if reply_check == "strict" and lines_not_supplied(raw, len(numbered)):   # a line it was never given
            holds = sorted(set(holds) | {"line_not_supplied"})
        if reply_check == "strict" and ocr_left_out(words):   # operator, 2026-11-15: text it never saw may be bare
            holds = sorted(set(holds) | {"ocr_lines_left_out"})
        if reply_check == "strict" and unaccounted(raw, parsed, counts):   # anything listed and then lost holds
            holds = sorted(set(holds) | {"reply_unaccounted"})
    if code_fail:
        holds = sorted(set(holds) | {"codes_unavailable"})
    return dict(boxes=boxes, holds=holds, counts=counts, owner=owner, filing=filing, raw=raw, timing=timing,
                prep_s=prep_s, sent_px=list(img.size), failed=parsed is None)


# ========================================================================================= the union
def near_line(b, l, near=NEAR_LINE):
    return b[0] < l[2] + near and b[2] > l[0] - near and b[1] < l[3] + near and b[3] > l[1] - near


def printed_line_excuses(code_lines, model_holds, model_counts, near=NEAR_LINE):
    """Is the model's hold excused? Only when its one hold is a second copy it could not place, every
    such copy is a case number it says the OCR never read, and its own box for each touches a code's
    printed line the rules layer masked: the sticker's number beside its barcode (round 3)."""
    c = model_counts or {}
    boxes = c.get("unread_case_boxes") or []
    return bool(code_lines) and set(model_holds or []) == {"occurrence_unplaced"} \
        and bool(c.get("extra_copies")) and c.get("extra_copies") == c.get("extra_copies_unread_case") \
        and bool(boxes) and all(any(near_line(b, l, near) for l in code_lines) for b in boxes)


def code_gap(codes_reported, codes_found):
    """The model saw more codes than the barcode reader found: a code nobody masked, so the page holds."""
    return codes_reported > codes_found


# the union's holds -> the masking tool's page flags (redact_ids.HOLD_FLAGS); each holds the page
FLAG_OF = {
    "unplaced_item": "DETAIL_UNPLACED",           # a detail the model listed that nothing could place
    "occurrence_unplaced": "DETAIL_UNPLACED",     # a detail listed more often than it was found
    "code_gap": "DETAIL_UNPLACED",                # the model saw a code the reader did not find
    "line_not_supplied": "DETAIL_UNPLACED",       # an item names an OCR line the model was never given
    "ocr_lines_left_out": "DETAIL_UNPLACED",      # the page had more OCR lines than the model is given, or a longer one
    "model_unreadable": "DETAIL_UNREADABLE",      # the model reports a detail it cannot read
    "low_conf_digits": "DETAIL_UNREADABLE",       # a digit-rich word read below OCR's floor, left bare
    "model_failed": "MODEL_REPLY_UNREADABLE",     # no reply, or one that cannot be read against the schema
    "model_truncated": "MODEL_REPLY_UNREADABLE",  # the reply hit its length cap
    "reply_malformed": "MODEL_REPLY_UNREADABLE",    # the reply misses the minimum the code needs (reply_problems)
    "reply_unaccounted": "MODEL_REPLY_UNREADABLE",  # an item or report the reply listed ended neither masked nor held
    "codes_unavailable": "CODE_READER_FAILED",    # the barcode reader or the re-read failed
    "owner_mismatch": "OWNER_MISMATCH",           # the page contradicts the person: a question, never a refile
    "label_no_candidate": "LABEL_NO_CANDIDATE",   # the rules layer's own read of the ID label
}
FLAGS = frozenset(FLAG_OF.values()) - {"LABEL_NO_CANDIDATE"}   # the flags this step adds to the vocabulary


def union(rules_out, model_out):
    """The rules layer's and the model's results on one page -> (boxes x1,y1,x2,y2 as ints, holds)."""
    r_masks, r_holds, _, r_counts = rules_out
    holds = set(r_holds)
    extra_boxes = []
    if not printed_line_excuses(r_counts["code_lines"], model_out["holds"], model_out["counts"]):
        holds |= set(model_out["holds"])
    else:                       # cold review A3: an excused sticker copy is masked from the model's own box too
        extra_boxes = list((model_out["counts"] or {}).get("unread_case_boxes") or [])
    if code_gap((model_out["counts"] or {}).get("codes_reported", 0), r_counts["n_codes"]):
        holds.add("code_gap")
    boxes = [[int(v) for v in b] for b in list(r_masks) + list(model_out["boxes"]) + extra_boxes]
    return boxes, sorted(holds)


# ===================================================================================== the tool's calls
class NoKnownDetails(Exception):
    """The person keeps too little for masking to compare a page with. Category only, never a value."""


class IdentityUnreadable(Exception):
    """The person's identity file is there but cannot be used; masking never guesses round it."""


def known_from_identity(pdir):
    """The person's known details for the prompt and the rules, from their identity file, read only through
    identity.py (the one reader of it besides the other local tools). Raises NoKnownDetails (category
    only) when there is no file or it records no name or no date of birth. The values go only to the
    local model and the rules, never to a file or a printed line."""
    import identity                                  # beside this file; stdlib only
    try:
        data = identity.load(pdir)
    except identity.Unreadable as e:
        raise IdentityUnreadable(str(e)) from None
    except identity.Refused as e:
        raise NoKnownDetails(str(e)) from None
    if data is None:
        raise NoKnownDetails("this person keeps no details in an identity file")
    return known_from_identity_data(data)


def known_from_identity_data(data):
    """An identity file's data (identity.load) -> the known record. What the file does not keep is lost, and
    this input is NOT the one measured (the benchmark's record has them): the whole national number (the prompt
    says it is not on file; the rules tell another person's number by its date-of-birth prefix), relation
    words, and which phone is a relative's (every recorded phone and e-mail counts as known; the prompt names
    the first). Needs at least a name and a date of birth."""
    import identity
    names, dob = identity.values(data, "patient_names"), identity.values(data, "dob")
    if not names or not dob:
        raise NoKnownDetails("this person's identity file records no name or no date of birth")
    phones, mails = identity.values(data, "phones"), identity.values(data, "emails")
    addresses = identity.values(data, "addresses")
    others = [dict(first=n["given"], last=n["family"], relation="the person's other name", phone="") for n in names[1:]]
    others += [dict(first=n["given"], last=n["family"], relation="", phone="") for n in identity.values(data, "other_names")]
    return dict(first=names[0]["given"], last=names[0]["family"], dob=dob[0], nid="",
                street="; ".join(addresses), postcode="", city="", phone=(phones or [""])[0],
                email=(mails or [""])[0], relatives=others, phones_extra=phones[1:], emails_extra=mails[1:],
                numbers_extra=identity.values(data, "id_numbers") + identity.values(data, "case_numbers"))


class Unavailable(Exception):
    """Private mode's masking cannot run on this Mac now. The message names what is missing, never a detail.
    `installable`: False when no install or start can fix it (the tag setup would pull already holds weights
    private mode was not measured with: pulling again fetches the same ones)."""
    def __init__(self, message, installable=True):
        super().__init__(message)
        self.installable = installable


def preflight(base=DEFAULT_BASE, models=MODELS):
    """Before any page: Pillow, the barcode reader, the Ollama server on this Mac and one of the accepted models,
    the first in `models` whose manifest has its measured sha256. Returns a client whose `model` is that tag;
    raises Unavailable naming what is missing. Reads each manifest by name; downloads nothing, starts nothing."""
    new_enough, install = pillow_install()
    if not new_enough:
        raise Unavailable("this Python is %d.%d: %s" % (sys.version_info[0], sys.version_info[1], install))
    try:
        import PIL
        import PIL.Image  # noqa: F401
    except ImportError:
        raise Unavailable("Pillow %s (Python imaging) is not installed (%s)" % (PILLOW_VERSION, install)) from None
    if getattr(PIL, "__version__", None) != PILLOW_VERSION:
        raise Unavailable("the installed Pillow is not %s, the version private mode was measured with (%s)"
                          % (PILLOW_VERSION, install))
    if not shutil.which("zbarimg"):
        raise Unavailable("the barcode reader zbar (zbarimg) is not installed")
    client = OllamaClient(base)
    try:
        client.version()
    except Exception:
        raise Unavailable("Ollama is not running on this Mac, or not installed") from None
    other = []
    for model, digest in models:
        got = client.digest(model)
        if got == digest:
            client.model = model
            return client
        if got is not None:
            other.append(model)
    if models[-1][0] in other:      # the tag setup pulls: pulling it again fetches the same weights
        raise Unavailable("this Mac has weights under %s that private mode was not measured with; pulling again "
                          "does not change them" % " and ".join(other), installable=False)
    if other:
        raise Unavailable("the installed %s %s not the weights private mode was measured with"
                          % (" and ".join(other), "is" if len(other) == 1 else "are"))
    raise Unavailable("the model %s is not installed in Ollama" % models[-1][0])


def page(work_png, words, W, H, known, label, client, *, tmpdir, model, us=False):
    """Private mode's masking on one page today's number masking has done (ADR-0081): (boxes to add as
    x1,y1,x2,y2, flags to add). Never removes a mask or a hold; every flag holds the page for the operator.
    `us`: US papers, read with the measured US path (the US rules, the split numbers and prompt usc3), exactly
    as the benchmark ran it; otherwise the Polish path (prompt c3). As measured for both papers (arms.py passes
    no language and the Polish prefix): the re-reads around each code are in Polish, and the rules' check for
    another person's number beside the label uses the Polish date-of-birth prefix from the recorded date of
    birth, whatever language the run reads its pages in (cold review of be043c6f, P2-2). `model`: the
    tag preflight chose, one of MODELS."""
    global US_RULES, SPLIT_NUMBERS
    if model not in dict(MODELS):
        raise ValueError("private mode masks only with a model it was measured with")
    lang, prefix = "pol", R._pl_id_prefix(known["dob"])
    saved = US_RULES, SPLIT_NUMBERS
    US_RULES = SPLIT_NUMBERS = bool(us)
    try:
        rules_out = rules_page(work_png, words, W, H, known, label or "", prefix, lang=lang, tmpdir=tmpdir, shipped=True)
        model_out = model_page(work_png, words, known, client, label=label, lang=lang, tmpdir=tmpdir, model=model,
                               prompt=PROMPT_US if us else PROMPT_PL)
    finally:
        US_RULES, SPLIT_NUMBERS = saved
    boxes, holds = union(rules_out, model_out)
    return boxes, sorted({FLAG_OF[h] for h in holds})
