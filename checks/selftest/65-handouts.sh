# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - handout renderer (needs `.venv-render`, loudly skipped without it; CI has none): the seal gate refuses an
#   unverified seal and writes nothing; a real sealed render satisfies L15; each print font file covers
#   printable ASCII, Latin-1 and Latin Extended-A, and a body font without ą is caught.
#   Source text reaches the PDF as written (a dose's `*`, a threshold's `>`, a list's own numbers and levels);
#   a table that would lose a cell or run off the page, and each named authoring fault, halts. A kept detail
#   that wraps still seals.
# - print font names: every font stack in `handout.css` and the renderer's footer starts with a family an
#   `@font-face` declares, and a stale footer or body name is caught.
# - fact-check bundle (`make_verify_bundle.sh`): a wrong-person entry is refused with the person-scope fault
#   named; the happy path's digest matches its file and omits the handout body; a relied-on name carrying a
#   newline is refused as a control character, not by a later refusal.

# Handout renderer (ADR-0039): runs ONLY when the pinned venv exists (weasyprint is a host install, not a repo
# file) and is loudly SKIPPED otherwise — CI has none, so only a local pre-PR run exercises it. Strict sealing
# anchors to the repository that OWNS the renderer, so each fixture gets a local runtime copy.
RVENV="$ROOT/.venv-render/bin/python"
if [ -x "$RVENV" ] && "$RVENV" -c 'import markdown, weasyprint' >/dev/null 2>&1; then
  run_fixture_renderer(){ # fixture-root renderer-args...
    local fx="$1" assets
    shift
    assets="$fx/_templates/handout-assets"
    if [ ! -f "$assets/render_handout.py" ]; then
      mkdir -p "$assets" "$fx/tools/private-mode"
      cp "$ROOT/_templates/handout-assets/render_handout.py" "$assets/render_handout.py"
      cp "$ROOT/_templates/handout-assets/handout.css" "$assets/handout.css"
      cp "$ROOT/_templates/handout-assets/preview.css" "$assets/preview.css"
      cp -R "$ROOT/_templates/handout-assets/fonts" "$assets/fonts"
      cp "$ROOT/tools/private-mode/identity.py" "$fx/tools/private-mode/identity.py"
      mkdir -p "$fx/tools/handout_attest"
      cp "$ROOT/tools/handout_attest/handout_id.py" "$fx/tools/handout_attest/handout_id.py"
    fi
    "$RVENV" "$assets/render_handout.py" "$@"
  }
  d="$(mk)"; valid_profile "$d/patients/sztseal/profile.md"
  RB="$d/patients/sztseal/med/handouts/patient/2026-07-16-render"
  mkdir -p "$RB"
  RMD="$RB/2026-07-16__handout-patient__render-bite.md"
  printf 'id: TAB-ZZZ-999A\ndate: 2026-07-16\nlang: pl\n\n# Karta testowa\n\nTresc syntetyczna do proby renderowania.\n' > "$RMD"
  printf '| %s | current |\n' "2026-07-16-render" >> "$d/patients/sztseal/med/handouts/INDEX.md"
  # test: a seal without a factcheck sidecar → the gate refuses with rc=4 and writes NOTHING
  run_fixture_renderer "$d" "$RMD" >/dev/null 2>&1; rc=$?
  if [ "$rc" -eq 4 ] && [ ! -f "${RMD%.md}.pdf" ] && [ ! -f "${RMD%.md}.attest.json" ]; then ok "(renderer gate refuses an unverified seal, rc=4, no artifacts)"
  else miss "(renderer gate: expected rc=4 + no artifacts, got rc=$rc)"; fi
  # test (ADR-0070): a five-line PASS sidecar binds the record; the medications list changed after the
  # verify → the real seal refuses with rc=4, says so and writes NOTHING (the person folder is wired in)
  RP="$d/patients/sztseal"
  printf '# Leki\n- syntetyczny\n' > "$RP/medications.md"
  printf 'handout_sha256: %s\nverdict: PASS\nmust_fix_open: 0\nprofile_sha256: %s\nmedications_sha256: %s\n\n# Fact-check ledger\n- ok\n' \
    "$(sha_file "$RMD")" "$(sha_file "$RP/profile.md")" "$(sha_file "$RP/medications.md")" > "${RMD%.md}.factcheck.md"
  printf -- '- zmiana po weryfikacji\n' >> "$RP/medications.md"
  rb_err="$(run_fixture_renderer "$d" "$RMD" 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" -eq 4 ] && [ ! -f "${RMD%.md}.pdf" ] && [ ! -f "${RMD%.md}.attest.json" ] \
     && printf '%s' "$rb_err" | grep -q 'changed since verification'; then ok "(renderer gate refuses a seal whose medications list changed since the verify, rc=4, no artifacts)"
  else miss "(renderer record binding: expected rc=4 + the record message + no artifacts, got rc=$rc)"; fi
  rm -f "$RP/medications.md" "${RMD%.md}.factcheck.md"
  # control: with a fresh PASS sidecar the seal renders + attests, and the WHOLE fixture passes check.sh —
  # the renderer↔L15 schema-drift tripwire (a real attestation must verify)
  mk_pass_sidecar "$RMD"
  run_fixture_renderer "$d" "$RMD" >/dev/null 2>&1; rc=$?
  if [ "$rc" -eq 0 ] && [ -f "${RMD%.md}.pdf" ] && [ -f "${RMD%.md}.attest.json" ]; then
    assert_pass "$d" "renderer round-trip: a real sealed render satisfies L15 (schema sync)"
  else
    miss "(renderer seal: expected rc=0 + pdf + attest, got rc=$rc)"; rm -rf "$d"
  fi
  # What the fact-check read is what the PDF prints. Test: doses and flagged results written with `*` (after a
  # digit, a percent sign and a bracket) keep every asterisk, `*word*` and an evidence mark `**[A]**` in brackets
  # or right after a citation still read as emphasis, a list written 3, 4, 7 prints 3, 4, 7, and one written 1, 1, 3 counts up.
  # Halts (rc=3, no PDF and no fallback): a row with more cells than its header (B11), and a table wider than
  # the page (B12). Control: the first source holds a seven-date table and an empty extra cell, both fine.
  ct="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-content.XXXXXX")"
  ct_draft(){ # name, body on stdin - renders a draft; prints stderr, returns the renderer's exit code
    { printf 'id: TAB-ZZZ-999A\ndate: 2026-07-16\nlang: en\n\n# Sample\n\n'; cat; } > "$ct/$1.md"
    "$RVENV" "$ROOT/_templates/handout-assets/render_handout.py" "$ct/$1.md" --draft --out "$ct/$1.draft.pdf" 2>&1 >/dev/null
  }
  ct_dates(){ # n - a table with n date columns
    printf '| Test |'; printf ' %02d.11.2026 |' $(seq "$1"); printf '\n|---|'; printf -- '---|%.0s' $(seq "$1")
    printf '\n| Creatinine |'; printf ' %d |' $(seq 101 $((100 + $1))); printf '\n'
  }
  { printf 'Drug A 2*500 mg, drug B 1*5 mg.\n\nHb 7.8*, creatinine 208*.\n\nHbA1c 8.1%%*, WBC 12.1 (H)*.\n\nPLT 90 (*), 2 \\*500 mg, CRP 40*.\n\nThis is *stressed* text (**[A]**), cited [1]**[B]**.\n\n'
    printf '3. Third source\n4. Fourth source\n7. Seventh source\n\nText.\n\n1. Alpha\n1. Beta\n3. Gamma\n\n| Drug | Dose |\n|---|---|\n| Drug A | 5 mg | |\n\n'; ct_dates 7; } | ct_draft kept >/dev/null; rc=$?
  ct_txt="$(pdftotext -layout "$ct/kept.draft.pdf" - 2>/dev/null)"
  if [ "$rc" -eq 0 ] && grep -qF 'Drug A 2*500 mg, drug B 1*5 mg.' <<<"$ct_txt" && grep -qF 'Hb 7.8*, creatinine 208*.' <<<"$ct_txt" \
     && grep -qF 'HbA1c 8.1%*, WBC 12.1 (H)*.' <<<"$ct_txt" && grep -qF 'PLT 90 (*), 2 *500 mg, CRP 40*.' <<<"$ct_txt" && grep -qF 'This is stressed text ([A]), cited [1][B].' <<<"$ct_txt" && grep -qE '3\. +Third source' <<<"$ct_txt" \
     && grep -qE '4\. +Fourth source' <<<"$ct_txt" && grep -qE '7\. +Seventh source' <<<"$ct_txt" && grep -qE '2\. +Beta' <<<"$ct_txt" && grep -qF '107' <<<"$ct_txt"; then ok "(renderer prints a dose's asterisks and a list's own numbers as written)"
  else miss "(renderer content: rc=$rc; text: $ct_txt)"; fi
  ct_err="$(printf '| Drug | Dose |\n|---|---|\n| Drug A | 5 mg | stopped |\n' | ct_draft cells)"; rc=$?
  if [ "$rc" -eq 3 ] && grep -qF -- '- B11:' <<<"$ct_err" && [ ! -e "$ct/cells.draft.pdf" ] && [ ! -e "$ct/cells.draft.txt" ]; then ok "(renderer halts on a table row with more cells than its header, B11)"
  else miss "(renderer extra cell: rc=$rc, $ct_err)"; fi
  ct_err="$(ct_dates 10 | ct_draft wide)"; rc=$?
  if [ "$rc" -eq 3 ] && grep -qF -- '- B12:' <<<"$ct_err" && [ ! -e "$ct/wide.draft.pdf" ] && [ ! -e "$ct/wide.draft.txt" ]; then ok "(renderer halts on a table wider than the page, B12)"
  else miss "(renderer wide table: rc=$rc, $ct_err)"; fi
  # Text that Markdown would drop or reshape prints as written: a threshold's ">" (while a quote stays a quote),
  # "<" before a word, a source line "[1]: …", a bracket or brace that is no link or marker, a flag inside bold
  # and before a comma, a blank to fill in, numbers that go down, a sub-list indented by two or three spaces, a
  # line indented like code, a character only a system font has, and the word "todo".
  # Harmless markup ({#id}, <mark>) works and does not print.
  cat > "$ct/want" <<'EOF'
Marked text.
• > 180/110 at rest
• >= 39 C
Key: [A] letter
TSH <LOD, CRP >5 mg/l, <4 and <name>.
[1]: https://example.org/a
TSH 5.2 [A](letter 2026-05-14) {with food}
Low TSH 7.8*, CRP 5 now. Hb 11.2 *, Ht 33 *, CRP 12*
Pressure ___/___ mmHg, 10⁹/l, β-blocker, Приймайте todo.
25. Alpha
3. Beta
LINE-END
EOF
  { printf -- '## Key {#key}\n\n<mark>Marked</mark> [text](tel:112).\n\n- > 180/110 at rest\n- >= 39 C\n\n> Key: [A] letter\n\nTSH <LOD, CRP >5 mg/l, \\<4 and <name>.\n\n[1]: https://example.org/a\n\n'
    printf 'TSH 5.2 [A](letter 2026-05-14) {with food}\n\nLow **TSH 7.8*, CRP 5** now. Hb 11.2 *, Ht 33 *, CRP 12*\n\n'
    printf 'Pressure ___/___ mmHg, 10⁹/l, β-blocker, Приймайте todo.\n\n25. Alpha\n3. Beta\n\nText:\n\n    %s LINE-END\n\n' "$(printf 'word %.0s' $(seq 40))"
    printf -- '- Do not take:\n  - ibuprofen\n- Paracetamol\n\n1. Take:\n   - 500 mg\n'; } | ct_draft meaning >/dev/null; rc=$?
  ct_txt="$(pdftotext -layout "$ct/meaning.draft.pdf" - 2>/dev/null | sed 's/  */ /g; s/^ //')"
  ct_miss="$(while IFS= read -r l; do grep -qF -- "$l" <<<"$ct_txt" || printf '[%s] ' "$l"; done < "$ct/want")"
  # a nested item stands further right than the item it belongs to
  ct_in="$(pdftotext -layout "$ct/meaning.draft.pdf" - 2>/dev/null | awk '/Do not take/{a=match($0,/Do/)} /ibuprofen/{b=match($0,/ibu/)} /Paracetamol/{c=match($0,/Para/)} /Take:/{e=match($0,/Take/)} /500 mg/{f=match($0,/500/)} END{print (b>a && c==a && f>e)}')"
  if [ "$rc" -eq 0 ] && [ -z "$ct_miss" ] && [ "$ct_in" = 1 ] && ! grep -qF -e '> Key' -e '{#key}' <<<"$ct_txt"; then ok "(renderer prints as written what Markdown would drop, and nests a list indented by two or three spaces)"
  else miss "(renderer text as written: rc=$rc; missing: $ct_miss; nested: $ct_in)"; fi
  # A sub-list or an item's second paragraph after a blank line keeps its owner: the item after it steps back out.
  # So does a sub-list with an author's comment in it, and one inside a quote.
  printf -- '- Do not take:\n\n  - ibuprofen\n  - aspirin\n- Paracetamol\n\nText.\n\n- May take:\n  - codeine\n\n    at most 3 a day\n\n  - loperamide\n  <!-- one more\n- item -->\n  - bisacodyl\n- Zinc\n\n  after food\n- Iron\n\nIn a box:\n\n> - Avoid these:\n>   - grapefruit\n> - Water\n' | ct_draft owner >/dev/null; rc=$?
  ct_in="$(pdftotext -bbox "$ct/owner.draft.pdf" - 2>/dev/null | awk -F'[<>"]' '/<word /{at[$(NF-2)]=int($3)} END{print (at["ibuprofen"]>at["Do"] && at["aspirin"]==at["ibuprofen"] && at["Paracetamol"]==at["Do"] && at["codeine"]>at["May"] && at["at"]==at["codeine"] && at["loperamide"]==at["codeine"] && at["Zinc"]==at["May"] && at["after"]==at["Zinc"] && at["Iron"]==at["Zinc"] && at["bisacodyl"]==at["codeine"] && at["grapefruit"]>at["Avoid"] && at["Water"]==at["Avoid"] && at["Avoid"]>0)}')"
  if [ "$rc" -eq 0 ] && [ "$ct_in" = 1 ]; then ok "(renderer keeps each list item and its paragraph under their own parent after a blank line)"
  else miss "(renderer list owners: rc=$rc; $(pdftotext -layout "$ct/owner.draft.pdf" - 2>&1))"; fi
  # Halts that name their fault: a table with no blank line above it beside a good one (B1), a list run into a list
  # item (B8), a leaked marker (B7), a character no font can draw (B4, named), body text read as front matter (B0).
  ct_halts(){ # label, code and words the refusal must hold; body on stdin
    local e r; e="$(ct_draft "halt$1")"; r=$?
    if [ "$r" -eq 3 ] && grep -qE -- "- $1: .*$2" <<<"$e" && [ ! -e "$ct/halt$1.draft.pdf" ] && { [ "$1" = B4 ] || [ ! -e "$ct/halt$1.draft.txt" ]; }; then ok "(renderer halts on $3, $1)"
    else miss "(renderer $1: rc=$r, $e)"; fi
  }
  ct_halts B1 'blank line above' "a table that prints as raw text beside a good one" < <(printf '| A | B |\n|---|---|\n| 1 | 2 |\n\n**Drugs**\n| Drug | Dose |\n|---|---|\n| X | 5 mg |\n')
  ct_halts B8 'blank line before' "a list run into a list item" < <(printf -- '1. Take:\n- 500 mg\n')
  ct_halts B7 'marker leaked' "an unfinished-text marker" < <(printf 'Dose: TODO\n')
  ct_halts B4 'U\+1FBFA' "a character no font can draw, named" < <(printf 'Dose \xf0\x9f\xaf\xba\n')
  ct_halts B3 'directly under its paragraph' "a style marker with a blank line above it" < <(printf 'Closing note.\n\n{: .provenance}\n')
  ct_halts B2 'numbered 1\., 2\.' "a reference list without numbers" < <(printf '## References\n\n- One\n')
  mv "$ct/haltB4.draft.txt" "$ct/first.txt" 2>/dev/null; ct_halts B4 'U\+F0B3' "a private-use character, whose picture depends on the font" < <(printf 'Pressure \xef\x82\xb3 180\n')
  printf 'Text.\n\n<!-- For the author:\n- check the dose\n\n| A | B |\n|---|---|\n\n## References\n\n1. One\n-->\n\nMore.\n' | ct_draft note >/dev/null; rc=$?
  if [ "$rc" -eq 0 ]; then ok "(renderer ignores a list and a table inside a comment)"; else miss "(renderer comment: rc=$rc)"; fi
  printf 'id: TAB-ZZZ-999A\ndate: 2026-07-16\nlang: en\nAllergies: penicillin\n\n# Sample\n' > "$ct/front.md"
  ct_err="$("$RVENV" "$ROOT/_templates/handout-assets/render_handout.py" "$ct/front.md" --draft 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" -eq 3 ] && grep -qF 'put a blank line above it' <<<"$ct_err"; then ok "(renderer halts on body text read as front matter, B0)"
  else miss "(renderer front matter: rc=$rc, $ct_err)"; fi
  printf '![x](file:///etc/hosts)\n' | ct_draft fetch >/dev/null; rc=$?
  if [ "$rc" -eq 5 ] && [ ! -e "$ct/fetch.draft.pdf" ]; then ok "(renderer refuses a file outside the bundled assets)"; else miss "(renderer fetch: rc=$rc)"; fi
  # A pdftotext that is installed but does not start: the text check falls back to pypdf.
  mkdir "$ct/bin"; printf '#!/bin/sh\nexit 134\n' > "$ct/bin/pdftotext"; chmod +x "$ct/bin/pdftotext"
  ct_err="$(printf 'Text.\n' | PATH="$ct/bin:$PATH" ct_draft broken)"; rc=$?
  if [ "$rc" -eq 0 ]; then ok "(renderer checks the text through pypdf when pdftotext does not start)"; else miss "(renderer with a broken pdftotext: rc=$rc, $ct_err)"; fi
  # A render environment from before Markdown 3.11 (its converter has no `delimiters`) is named, with the setup step.
  ct_err="$("$RVENV" -c 'import runpy, sys, markdown
init = markdown.Markdown.__init__
def old(self, **kw):
    init(self, **kw)
    del self.delimiters
markdown.Markdown.__init__ = old
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")' "$ROOT/_templates/handout-assets/render_handout.py" "$ct/kept.md" --draft --out "$ct/old/kept.draft.pdf" 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && grep -qF 'bash setup/setup-mac.sh handouts' <<<"$ct_err"; then ok "(renderer names the setup step when its environment is older than it)"
  else miss "(renderer in an old environment: rc=$rc, $ct_err)"; fi
  rm -rf "$ct"
  # Kept details at the seal (B9): an address that wraps inside a table cell beside a long one seals; the same
  # address inside code, where its escaped "#" prints a backslash, halts.
  d="$(mk)"; mkdir -p "$d/tools"; cp -R "$ROOT/tools/private-mode" "$d/tools/private-mode"
  valid_profile "$d/patients/sztkept/profile.md"
  ( umask 077; printf '%s\n' '{"schema": "tabularium.never-api-identity", "version": 2, "classes": {"patient_names": [{"value": {"given": "Synthia", "family": "Testperson"}, "since": "2026-10-01"}], "dob": [], "other_names": [], "id_numbers": [], "addresses": [{"value": "12 Example Street #4, 00-001 Sampletown", "since": "2026-10-01"}], "phones": [], "emails": [], "case_numbers": []}}' > "$d/patients/sztkept/.never-api-identity.json" )
  kd_seal(){ # slug, body - seals a handout holding it; prints the renderer's output, returns its exit code
    local e="$d/patients/sztkept/med/handouts/patient/2026-07-16-$1" m
    mkdir -p "$e"; m="$e/2026-07-16__handout-patient__$1.md"
    printf 'id: TAB-ZZZ-999A\ndate: 2026-07-16\nlang: en\n\n# Sample\n\n%s\n' "$2" > "$m"
    mk_pass_sidecar "$m"; run_fixture_renderer "$d" "$m" 2>&1
  }
  kd_long="bring every document, the full list of medicines and all earlier results to this visit, please"
  kd_out="$(kd_seal wrapped "$(printf '| Clinic | Address | Note |\n|---|---|---|\n| Cardiology outpatient clinic | ⟨withheld:address⟩ | %s |' "$kd_long")")"; rc=$?
  kd_bad="$(kd_seal mangled 'Address: `⟨withheld:address⟩`')"; rc2=$?
  if [ "$rc" -eq 0 ] && [ "$rc2" -eq 3 ] && grep -qF -- '- B9:' <<<"$kd_bad"; then ok "(renderer seals a kept address that wraps in a table cell, and halts on one that code mangles, B9)"
  else miss "(renderer kept details: wrapped rc=$rc $kd_out; mangled rc=$rc2 $kd_bad)"; fi
  rm -rf "$d"
  # Print-font coverage: WeasyPrint ignores unicode-range, so each print font is one merged latin + latin-ext
  # file, and a re-merge that drops the extended half prints Polish letters in a system font with build-QA
  # clean (B4 halts only on what no font can draw). Test: a copy whose regular body font
  # lost ą fails, naming that file. Control: the shipped fonts pass.
  font_cov(){ "$RVENV" - "$1" <<'PY'
import os, re, sys
from fontTools.ttLib import TTFont
assets = sys.argv[1]
css = re.sub(r"(?s)/\*.*?\*/", "", open(os.path.join(assets, "handout.css"), encoding="utf-8").read())
files = [u for b in re.findall(r"@font-face\s*\{([^}]*)\}", css)
         for u in re.findall(r"url\(\s*['\"]?([^'\")]+\.woff2?)(?=['\")\s])", b)]
# printable ASCII, Latin-1 Supplement and Latin Extended-A, less the soft hyphen (never drawn) and the
# deprecated ŉ, which Spectral has never carried
need = (set(range(0x20, 0x7F)) | set(range(0xA0, 0x180))) - {0xAD, 0x149}
bad = [] if files else ["no font file in an @font-face of handout.css"]
for f in files:
    gap = sorted(need - set(TTFont(os.path.join(assets, f)).getBestCmap()))
    if gap:
        bad.append("%s lacks %d, first U+%04X" % (os.path.basename(f), len(gap), gap[0]))
print("; ".join(bad) or "%d font files" % len(files))
sys.exit(1 if bad else 0)
PY
  }
  fc="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-fontcov.XXXXXX")"
  cp "$ROOT/_templates/handout-assets/handout.css" "$fc/"; cp -R "$ROOT/_templates/handout-assets/fonts" "$fc/fonts"
  "$RVENV" - "$fc/fonts/handout-sans-400.woff2" >/dev/null 2>&1 <<'PY'
import sys
from fontTools.ttLib import TTFont
t = TTFont(sys.argv[1])
for sub in t["cmap"].tables:
    sub.cmap.pop(0x105, None)
t.save(sys.argv[1])
PY
  fc_ok="$(font_cov "$ROOT/_templates/handout-assets" 2>&1 | tail -n 1)"; fc_ok_rc=$?
  fc_bad="$(font_cov "$fc" 2>&1 | tail -n 1)"; fc_bad_rc=$?
  if [ "$fc_ok_rc" -eq 0 ] && [ "$fc_bad_rc" -eq 1 ] && [ "$fc_bad" = "handout-sans-400.woff2 lacks 1, first U+0105" ]; then ok "(print fonts each cover ASCII, Latin-1 and Latin Extended-A, $fc_ok; a body font without ą is caught)"
  else miss "(print-font coverage: shipped rc=$fc_ok_rc '$fc_ok'; body font without ą rc=$fc_bad_rc '$fc_bad')"; fi
  rm -rf "$fc"
else
  skip renderer "renderer round-trip and print-font coverage bites: .venv-render absent or weasyprint missing (rebuild via _templates/handout-assets/rebuild-render-env.sh) — L15's own bites above still ran"
fi

# Print font names (handout.css + the renderer's footer): a stack whose first family no @font-face declares
# renders in a substituted system font with build-QA clean — a name left stale by a font rename. Test: the
# footer and, separately, the body stack renamed to a stale family each fail, naming it. Control: the shipped
# pair passes. A monospace stack is exempt: no print mono font is bundled, code takes the system one by design.
if command -v python3 >/dev/null 2>&1; then
  font_names(){ python3 - "$1" "$2" <<'PY'
import re, sys
css = re.sub(r"(?s)/\*.*?\*/", "", open(sys.argv[1], encoding="utf-8").read())
src = re.sub(r"(?m)^\s*#.*$", "", open(sys.argv[2], encoding="utf-8").read())  # a comment quoting an old name
fam = lambda v: [f.strip().strip("'\"").lower() for f in v.replace("!important", "").split(",")]
faces = re.findall(r"@font-face\s*\{([^}]*)\}", css)
declared = {fam(v)[0] for b in faces for v in re.findall(r"font-family\s*:\s*([^;}]+)", b)}
rules = re.sub(r"@font-face\s*\{[^}]*\}", "", css) + "\n" + src
stacks = [fam(v) for v in re.findall(r"font-family\s*:\s*([^;}]+)", rules)]
for v in re.findall(r"\bfont\s*:\s*([^;}]+)", rules):  # shorthand: the family list follows the size
    m = re.search(r"[\d.]+(?:pt|px|r?em|%|mm|cm|in|ex|ch)(?:\s*/\s*\S+)?\s+(.+)", v)
    if m:
        stacks.append(fam(m.group(1)))
generic = {"serif", "sans-serif", "monospace", "cursive", "fantasy", "system-ui", "ui-serif", "ui-sans-serif",
           "ui-monospace", "ui-rounded", "math", "emoji", "fangsong", "inherit", "initial", "unset", "revert"}
bad = sorted({s[0] for s in stacks if s[-1] != "monospace"} - declared - generic)
bad += [] if declared and stacks else ["nothing parsed"]
print(", ".join(bad) or "%d stacks" % len(stacks))
sys.exit(1 if bad else 0)
PY
  }
  HA="$ROOT/_templates/handout-assets"
  fn="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-fontnames.XXXXXX")"
  sed 's/"Handout Sans",sans-serif/"Source Sans 3",sans-serif/' "$HA/render_handout.py" > "$fn/footer.py"
  sed "s/font-family:'Handout Sans',/font-family:'Source Sans 3',/" "$HA/handout.css" > "$fn/body.css"
  fn_ok="$(font_names "$HA/handout.css" "$HA/render_handout.py" 2>&1 | tail -n 1)"; fn_ok_rc=$?
  fn_f="$(font_names "$HA/handout.css" "$fn/footer.py" 2>&1 | tail -n 1)"; fn_f_rc=$?
  fn_b="$(font_names "$fn/body.css" "$HA/render_handout.py" 2>&1 | tail -n 1)"; fn_b_rc=$?
  if [ "$fn_ok_rc" -eq 0 ] && [ "$fn_f_rc" -eq 1 ] && [ "$fn_f" = "source sans 3" ] \
     && [ "$fn_b_rc" -eq 1 ] && [ "$fn_b" = "source sans 3" ]; then ok "(print font names: every stack starts with a family @font-face declares, $fn_ok; a stale footer or body name is caught)"
  else miss "(print font names: shipped rc=$fn_ok_rc '$fn_ok'; stale footer rc=$fn_f_rc '$fn_f'; stale body rc=$fn_b_rc '$fn_b')"; fi
  rm -rf "$fn"
else
  skip font-names "python3 absent — print font-name check not run"
fi

# make_verify_bundle.sh (ADR-0034 point 6) — the assembler is REPO-BOUND, so each case runs a COPY of
# the script inside its own synthetic fixture repo. Test: a wrong-person entry is refused with the PERSON-SCOPE
# fault named (the person mix-up). Control: the happy path — the stdout digest matches the file and the handout
# body is omitted. Pure bash + python3.
MVB="$ROOT/_templates/handout-assets/make_verify_bundle.sh"
if [ -f "$MVB" ]; then
  bd="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-mvb.XXXXXX")"
  mkdir -p "$bd/A/_templates/handout-assets" "$bd/A/patients/szbun/med/handouts/patient/2026-07-26-t" \
           "$bd/A/patients/szbun/med/sources" "$bd/A/patients/szob2/med/sources" "$bd/A/reference-library"
  cp "$MVB" "$bd/A/_templates/handout-assets/make_verify_bundle.sh"
  printf '# CLAUDE.md (synthetic fixture)\n' > "$bd/A/CLAUDE.md"
  printf '# Karta\n\nTresc probna.\n' > "$bd/A/patients/szbun/med/handouts/patient/2026-07-26-t/2026-07-26__handout-patient__t.md"
  printf '# Profil\n' > "$bd/A/patients/szbun/profile.md"; printf '# Leki\n' > "$bd/A/patients/szbun/medications.md"
  printf 'wynik badania\n' > "$bd/A/patients/szbun/med/sources/lab.ocr.md"
  printf 'obcy\n' > "$bd/A/patients/szob2/med/sources/x.md"
  SA="$bd/A/_templates/handout-assets/make_verify_bundle.sh"
  bh="$bd/A/patients/szbun/med/handouts/patient/2026-07-26-t/2026-07-26__handout-patient__t.md"
  err="$(bash "$SA" --out "$bd/oa.md" "$bh" "$bd/A/patients/szob2/med/sources/x.md" 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" -eq 2 ] && printf '%s' "$err" | grep -q 'PERSON-SCOPE'; then ok "(verify-bundle: wrong-person entry rc=2, PERSON-SCOPE named)"
  else miss "(verify-bundle: wrong-person entry — rc=$rc or wrong refusal)"; fi
  out="$(bash "$SA" --out "$bd/oj.md" "$bh" "$bd/A/patients/szbun/med/sources/lab.ocr.md" 2>/dev/null)"; rc=$?
  bs="$(printf '%s\n' "$out" | sed -n 's/^bundle_sha256=//p')"
  fs="$(sha_file "$bd/oj.md" 2>/dev/null)"
  bodyhits="$(grep -c 'Tresc probna' "$bd/oj.md" 2>/dev/null || true)"
  if [ "$rc" -eq 0 ] && [ -n "$bs" ] && [ "$bs" = "$fs" ] && [ "$bodyhits" -eq 0 ]; then ok "(verify-bundle: happy path — digest matches file, handout body omitted)"
  else miss "(verify-bundle: happy path rc=$rc digest-match=$([ "$bs" = "$fs" ] && echo yes || echo no) body-hits=$bodyhits)"; fi
  # extra: a relied-on file whose NAME carries a newline is refused AS a control
  # character. The file exists and is text, so no later refusal can stand in for that one; unrefused, the name
  # split into two manifest entries and the repository's own CLAUDE.md was bundled from outside the evidence lane.
  bnl="$bd/A/patients/szbun/med/sources/lab.ocr.md
CLAUDE.md"
  printf 'synthetic text under a newline-bearing name\n' > "$bnl"
  err="$(bash "$SA" --out "$bd/on.md" "$bh" "$bnl" 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" -eq 2 ] && grep -q 'control character in path' <<<"$err" && [ ! -e "$bd/on.md" ]; then ok "(verify-bundle: a relied-on name carrying a newline is refused as a control character)"
  else miss "(verify-bundle: newline-bearing name — rc=$rc, bundle written=$([ -e "$bd/on.md" ] && echo yes || echo no), refusal: ${err:-none})"; fi
  rm -rf "$bd"
else
  miss "(make_verify_bundle.sh absent — ADR-0034 point 6 artifact missing)"
fi
