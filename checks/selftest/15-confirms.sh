# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - `confirms.sh`: an overdue tag or open-items row exits nonzero; future-only tags and rows stay green. A
#   deadline it cannot read after the exact opening (month 13, a short month, no closing bracket) is MALFORMED,
#   exit 1, while prose, the undated tag, the templates' placeholders, another letter case and a missing opening
#   bracket are not read and stay green; an unreadable file, a folder `find` cannot
#   list or a ROOT outside the repo is exit 2, and a NUL byte hides nothing; analysis notes are scanned,
#   sealed handouts are not, and a private-mode person's note name is withheld.

# confirms.sh — an OVERDUE dated tag or open-items row exits nonzero; future-only ones (and a dateless
# row) stay green
conf_rows(){ # $@ = "by when" cells -> an open-items block with one example row per cell
  local c; printf '<!-- OPEN-ITEMS:BEGIN -->\n| what | who | by when | state |\n|------|-----|---------|-------|\n'
  for c in "$@"; do printf '| example item | example clinic | %s | booked |\n' "$c"; done
  printf '<!-- OPEN-ITEMS:END -->\n'; }
d="$(mk)"; mkdir -p "$d/patients/sztconf"
printf '# Profile — t\n⟨confirm by 2000-01: obtain the missing record⟩\n' > "$d/patients/sztconf/profile.md"
assert_confirms "$d" 1 "overdue confirm tag fires"
d="$(mk)"; mkdir -p "$d/patients/sztconf"
{ printf '# Profile — t\n⟨confirm by 2999-12: obtain the missing record⟩\n'; conf_rows 2999-12-31 2999-12 —; } > "$d/patients/sztconf/profile.md"
assert_confirms "$d" 0 "future-only confirm tag and open-items rows are green"
d="$(mk)"; mkdir -p "$d/patients/sztconf"
{ printf '# Profile — t\n'; conf_rows 2999-12-31 2000-01-05; } > "$d/patients/sztconf/profile.md"
assert_confirms "$d" 1 "overdue open-items row fires"
# a scan it could not make is never "no tags", a deadline it cannot read is
# flagged, and a person's analysis notes are in the queue while sealed handouts stay out
conf_fx(){ local d; d="$(mk)"; mkdir -p "$d/patients/sztconf"; echo "$d"; }
CONF_P='patients/sztconf/profile.md'; CONF_TAG='⟨confirm by 2000-01: obtain the missing record⟩'
# A45 — exit 2 and named (the suite runs unprivileged: as root, chmod 000 hides nothing)
d="$(conf_fx)"; printf '# Medications — t\n%s\n' "$CONF_TAG" > "$d/patients/sztconf/medications.md"; chmod 000 "$d/patients/sztconf/medications.md"
assert_confirms "$d" 2 "A45 an unreadable medications.md is an incomplete scan, never 'no tags'" "UNREADABLE patients/sztconf/medications.md"
d="$(conf_fx)"; printf '# Profile — t\n%s\n' "$CONF_TAG" > "$d/$CONF_P"; chmod 000 "$d/patients/sztconf"
assert_confirms "$d" 2 "A45 a person folder find cannot list is an incomplete scan" "find could not list"
assert_confirms "$(mktemp -d)" 2 "A45 a ROOT that is not the repo refuses, never an empty queue" "not at repo root"
assert_confirms "$(mk)" 0 "A45 twin: a repo root with no patients/ is an empty queue" "0 file(s) scanned"
d="$(conf_fx)"; printf '# Profile — t\n\000\n%s\n' "$CONF_TAG" > "$d/$CONF_P"
assert_confirms "$d" 1 "A45 a stray NUL byte does not hide the file's tags" "OVERDUE  2000-01  $CONF_P:3"
# A49 — MALFORMED, exit 1, file:line named; prose, the undated tag and the templates' YYYY-MM placeholders
# are not tags. One malformed tag alone, so its exit 1 is the tag's own (the agreement bite below holds the
# other shapes, and compares verdicts, not the exit status)
d="$(conf_fx)"; printf '# Profile — t\n%s\n' '⟨confirm by 2999-13: x⟩' > "$d/$CONF_P"
assert_confirms "$d" 1 "A49 a tag with a month 13 is MALFORMED" "MALFORMED $CONF_P:2"
# the accepted cost: only the exact opening is read, so another letter case or a missing bracket is not listed
for c in "capital letter|⟨Confirm by 2999-12: x⟩" "no opening bracket|confirm by 2999-12: x⟩"; do
  d="$(conf_fx)"; printf '# Profile — t\n%s\n' "${c#*|}" > "$d/$CONF_P"
  assert_confirms "$d" 0 "A49 twin: a tag with a ${c%%|*} is not read" "0 malformed" "MALFORMED"
done
d="$(conf_fx)"; { printf '# Profile — t\n'; conf_rows 2999-13-01; } > "$d/$CONF_P"
assert_confirms "$d" 1 "A49 an open-items row dated month 13 is MALFORMED" "MALFORMED $CONF_P:5"
d="$(conf_fx)"
printf '# Profile — t\nAsk the clinic to confirm by phone; they confirm by 10 June.\n%s\n%s\n' \
  '⟨confirm current use of example drug⟩ ⟨confirm by YYYY-MM: placeholder⟩' \
  '⟨confirm by 2999-12: x⟩ ⟨confirm by 2999-11: y⟩' > "$d/$CONF_P"
assert_confirms "$d" 0 "A49 twin: prose, the undated tag and a placeholder are not tags; well-formed ones are" "2 future, 0 malformed"
d="$(conf_fx)"; cp "$ROOT/_templates/profile.md" "$d/$CONF_P"; cp "$ROOT/_templates/medications.md" "$d/patients/sztconf/medications.md"
assert_confirms "$d" 0 "A49 twin: a person scaffolded from the templates queues nothing" "0 malformed — 2 file(s) scanned"
d="$(conf_fx)"; printf '# Profile — t\n%s\n%s\n' '⟨confirm by 2999-12: ask the GP — the patient’s own list⟩' \
  '⟨confirm by 2999-11: ask ⟨withheld:other-name⟩ for the letter⟩' > "$d/$CONF_P"
assert_confirms "$d" 0 "A49 twin: an em dash, a curly apostrophe or a placeholder in a tag's text is still one tag" "2 future, 0 malformed"
d="$(conf_fx)"; printf '# Profile — t\n%s\n' '⟨confirm by 2999-12: reconcile medicines; ⟨confirm by 2000-01: obtain the test⟩' > "$d/$CONF_P"
assert_confirms "$d" 1 "A49 a tag left unclosed is MALFORMED and never hides the overdue tag after it" "OVERDUE  2000-01  $CONF_P:2"
d="$(conf_fx)"; printf '# Profile — t\n%s\n' '⟨confirm by 2999-12: reconcile medicines; ⟨confirm by 2000-01: obtain the test⟩' > "$d/$CONF_P"
assert_confirms "$d" 1 "A49 twin: ... and the unclosed one is reported" "MALFORMED $CONF_P:2"
# A49d — the grader's date check reads the form on the file's raw lines, before it splits sentences or
# normalises spaces: a tag whose text has several sentences passes, a non-breaking space in the fixed part fails
gd="$(cd "$ROOT" && python3 -c '
from datetime import date
from evals.harness.grader import GradeResult, _check_date
da = {"id": "D1", "kind": "confirm_by_future", "file": "p.md", "context_regex": "Medication"}
for text in ("Medication use unverified ⟨confirm by 2999-12: Ask the GP. Obtain the discharge list⟩",
             "Medication use unverified ⟨confirm by"+chr(0xa0)+"2999-12: obtain the list⟩",
             "Medication use unverified ⟨confirm by 2999-12:"+chr(0xa0)+"obtain the list⟩",
             "Medication use unverified ⟨confirm by 2999-12: reconcile; ⟨confirm by 2999-11: obtain it⟩"):
    r = GradeResult(); _check_date(r, da, "core", {"p.md": ("# P\n" + text + "\n").encode()}, date(2026, 11, 16))
    print(r.verdict)
da = dict(da, section="Current status")
r = GradeResult()
_check_date(r, da, "core", {"p.md": ("# P\n## Current"+chr(0xa0)+"status\nMedication use unverified ⟨confirm by 2026-13: obtain the list⟩\n").encode()}, date(2026, 11, 16))
print(r.verdict)
' 2>&1 | tr '\n' ' ')"
if [ "$gd" = "pass fail fail fail fail " ]; then echo "CONF  OK  (A49d the grader's date check reads the raw form: several sentences pass; a non-breaking space in the fixed part, an unclosed tag, or a section found only once normalised fails)"; pass=$((pass+1))
else echo "CONF  FAIL (A49d the grader's date check): expected 'pass fail fail fail fail', got '$gd'"; fail=$((fail+1)); fi
# A49c — the private-mode line reader (tools/private-mode/id_schemes.py, BRACKET_FORMS['confirm']) takes the same
# exact form: every bracketed tag shape with the exact opening, one per line, gets the same verdict from the queue,
# the grader and the reader. Only lines holding bracketed tags alone: the reader reads nothing outside brackets and
# refuses its whole line where the queue still reads a later tag, so a second tag after an unclosed one is left to A49.
d="$(conf_fx)"
{ printf '# Profile — t\n'
  printf '%s\n' '⟨confirm by 2999-12: x⟩' '⟨confirm by 2999-13: x⟩' '⟨confirm by 2999-00: x⟩' '⟨confirm by 2999-1: x⟩' \
    '⟨confirm by 2999-12-31: x⟩' '⟨confirm by 2999-12 x⟩' '⟨confirm by 2999-12⟩' \
    '⟨confirm by 2999-12:x⟩' '⟨confirm by 2999-12: ⟩' '⟨confirm by 2999-12:  x⟩' '⟨confirm by 2999-12: x' \
    '⟨confirm by 2999-12: x⟩ ⟨confirm by 2999-11: y⟩' \
    '⟨confirm by 2999-12: ask the GP — the patient’s own list⟩' '⟨confirm by 2999-11: ask ⟨withheld:other-name⟩ again⟩' \
    '⟨confirm by 2999-12: ask ⟨foo⟩ again⟩' '⟨confirm by 2999-12: a ⟨withheld:other-name⟩' \
    '⟨confirm by 2999-12: Ask the GP. Obtain the discharge list⟩' \
    '⟨confirm by 2999-12:'$'\xc2\xa0''x⟩' '⟨confirm by 2999-12: x'$'\xc2\xa0''y⟩'
} > "$d/$CONF_P"
q="$(bash "$CONFIRMS" "$d" 2>&1 | sed -nE 's/^(future|due|OVERDUE) +([0-9]{4}-[0-9]{2})  [^:]*:([0-9]+)$/\3 \2/p; s/^MALFORMED [^:]*:([0-9]+) .*/\1 M/p' | sort)"
gr="$(cd "$ROOT" && python3 -c '
import re, sys
sys.path.insert(0, "tools/private-mode")
from evals.harness.grader import DATED_CONFIRM_RE as E, MALFORMED_CONFIRM_RE as L
import id_schemes as I
g, r = [], []
for n, line in enumerate(open(sys.argv[1], encoding="utf-8").read().split("\n"), 1):
    if not line.startswith("⟨"):
        continue
    spans = []
    for m in E.finditer(line):
        spans.append(m.span()); g.append("%d %s" % (n, "%s-%s" % m.groups() if 1 <= int(m.group(2)) <= 12 else "M"))
    g += ["%d M" % n for m in L.finditer(line) if not any(a <= m.start() <= b for a, b in spans)]
    try:
        r += ["%d %s" % (n, re.match("⟨confirm by ([0-9]{4}-[0-9]{2})", t).group(1)) for t in I.marker_tokens(line, n)]
    except I.SchemeError:
        r.append("%d M" % n)
print("\n".join(sorted(g))); print("--"); print("\n".join(sorted(r)))
' "$d/$CONF_P" 2>&1)"
g="${gr%%$'\n'--*}"; r="${gr#*--$'\n'}"
if [ -n "$q" ] && [ "$q" = "$g" ] && [ "$q" = "$r" ]; then echo "CONF  OK  (A49c the queue, the eval grader and the private-mode line reader give every bracketed tag the same verdict)"; pass=$((pass+1))
else echo "CONF  FAIL (A49c the queue, the grader and the line reader differ on a bracketed tag)"; { echo "queue / grader:"; diff <(echo "$q") <(echo "$g"); echo "queue / reader:"; diff <(echo "$q") <(echo "$r"); } | sed 's/^/      /'; fail=$((fail+1)); fi
chmod -R u+rwX "$d" 2>/dev/null; rm -rf "$d"
# A50 — analysis notes at any depth (drafts included) are scanned; a sealed handout is not (immutable: an
# overdue tag there has no fix); a private-mode person's note name is withheld
d="$(conf_fx)"; printf '# Profile — t\n' > "$d/$CONF_P"; mkdir -p "$d/patients/sztconf/med/analysis/notes"
printf '# Note\n%s\n' "$CONF_TAG" > "$d/patients/sztconf/med/analysis/notes/2026-01-01__example-note.md"
assert_confirms "$d" 1 "A50 an overdue tag in an analysis note is listed" "OVERDUE  2000-01  patients/sztconf/med/analysis/notes/2026-01-01__example-note.md:2"
d="$(conf_fx)"; printf '# Profile — t\n' > "$d/$CONF_P"; mkdir -p "$d/patients/sztconf/med/handouts/clinician/2026-01-01-example"
printf '# Handout\n%s\n' "$CONF_TAG" > "$d/patients/sztconf/med/handouts/clinician/2026-01-01-example/2026-01-01__handout-clinician__example.md"
assert_confirms "$d" 0 "A50 twin: a sealed handout is not scanned" "1 file(s) scanned"
d="$(conf_fx)"; printf '# Profile — t\n' > "$d/$CONF_P"; pm_mark "$d/$CONF_P"; mkdir -p "$d/patients/sztconf/med/analysis"
printf '# Note\n%s\n' "$CONF_TAG" > "$d/patients/sztconf/med/analysis/2026-01-01__zqexample.md"
assert_confirms "$d" 1 "A50 a private-mode person's note is listed with its name withheld" \
  "OVERDUE  2000-01  patients/sztconf/med/analysis/<name withheld" "zqexample"
