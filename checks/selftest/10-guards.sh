# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - `check.sh` over the live tree stays clean, and a zero-patient repo and a person scaffolded as
#   intake does (profile, medications and handout register from `_templates/`) are green — the
#   empty-array and template↔guard drift classes.

# --- the guards: one test, one control each ---------------------------------------------------------

# L0 — a guard must refuse to run outside the repo, not pass vacuously over an empty tree
d="$(mktemp -d)"
assert_fail "$d" L0 "precondition refuses a non-repo dir"
assert_pass "$(mk)" "skeleton-safe: zero-patient repo passes green (no empty-CANON crash on bash 3.2)"

# L1 — the 38-line truncation: a profile that stops at its conditions table
d="$(mk)"; mkdir -p "$d/patients/sztest1"
printf '# Profile — t\n## Active conditions\n| a | b |\n|---|---|\n| x | y |\n' > "$d/patients/sztest1/profile.md"
assert_fail "$d" L1 "truncated profile (the real incident)"
# control: a person scaffolded FROM the shipped templates (profile, medications, handout register — the
# intake scaffold) passes (template↔guard drift)
d="$(mk)"; mkdir -p "$d/patients/szttemplate/med/handouts" "$d/patients/szttemplate/med/sources" "$d/patients/szttemplate/med/_inbox"
cp "$ROOT/_templates/profile.md"     "$d/patients/szttemplate/profile.md"
cp "$ROOT/_templates/medications.md" "$d/patients/szttemplate/medications.md"
cp "$ROOT/_templates/person/med/handouts/INDEX.md" "$d/patients/szttemplate/med/handouts/INDEX.md"
assert_pass "$d" "template-scaffolded person passes green (template↔guard drift)"

# L4 (warns) — an unvetted Candidate id cited in a clinician handout. The draft sits in its encounter dir
# (depth 3), which is green on its own, so the WARN is the finding.
L4_DRAFT="patients/sztgamma/med/handouts/clinician/2026-07-06-x/2026-07-06__handout-clinician__x.md"
mk_l4v(){ # $1=full index.md content  $2=handout citation line -> dir
  local d; d="$(mk)"; valid_profile "$d/patients/sztgamma/profile.md"
  mkdir -p "$d/reference-library" "$(dirname "$d/$L4_DRAFT")"
  printf '%s\n' "$1" > "$d/reference-library/index.md"
  printf 'id: TAB-AAA-0015\ndate: 2026-07-06\nlang: pl\nfactcheck: required\n\n# Karta\n\n%s\n' "$2" > "$d/$L4_DRAFT"
  echo "$d"; }
SYNVET='## Vetted — synthetic topic
- Synthetic Author, et al. A synthetic paper. *Synth J.* 2026. PMID 55555555 · DOI 10.5555/synthetic.vetted.
  *Systematic review.*

## Candidates — PENDING VERIFICATION
- Synthetic pending candidate. PMID 66666666. *Verify.*'
assert_warn "$(mk_l4v "$SYNVET" 'Evidence: PMID 66666666 supports the synthetic claim (the pending Candidate).')" \
  L4 "" "" "unvetted Candidate citation in a clinician handout"
assert_quiet "$(mk_l4v "$SYNVET" 'Evidence: PMID 55555555 supports the synthetic claim (correctly Vetted).')" \
  L4 "L4 clean synthetic corpus: a genuinely Vetted citation passes"
# extra: the Vetted DOI closed by an autolink's ">", a backtick or a quote resolves; an
# uncatalogued DOI in the same position still warns, named without the closing character.
A11D="10.5555/synthetic.vetted"
assert_quiet "$(mk_l4v "$SYNVET" "$(printf 'Evidence: <https://doi.org/%s>, `%s`, "%s" and '\''%s'\''.' "$A11D" "$A11D" "$A11D" "$A11D")")" \
  L4 "L4: a Vetted DOI closed by an autolink >, a backtick or a quote resolves"
assert_warn "$(mk_l4v "$SYNVET" 'Evidence: <https://doi.org/10.5555/synthetic.invented>.')" \
  L4 "citation '10.5555/synthetic.invented' in" "" "L4: an uncatalogued DOI in an autolink still warns, named without the >"
# extra: decimal prose such as 10.5/day is a quantity, not a DOI. Since 2026-11-01 L4 checks
# well-formed ids only; a label with no clean id is the fact-check's to catch. A citation-shaped label
# with no clean id beside an uncatalogued one: the uncatalogued id still warns.
assert_quiet "$(mk_l4v "$SYNVET" 'Dose 10.5/day, then 10.25/day; evidence PMID 55555555.')" \
  L4 "L4: decimal prose (10.5/day) is not read as a broken DOI"
assert_warn "$(mk_l4v "$SYNVET" 'Evidence: PMID: (missing); DOI 10.5555/synthetic.invented.')" \
  L4 "citation '10.5555/synthetic.invented' in" "" "L4: beside a label with no clean id, an uncatalogued DOI still warns"

# L5 — one person's handle written into another person's record
d="$(mk)"; valid_profile "$d/patients/sztalpha/profile.md"; valid_profile "$d/patients/sztbeta/profile.md"
printf '\nNote: see sztbeta.\n' >> "$d/patients/sztalpha/profile.md"
assert_fail "$d" L5 "cross-person reference"
# control (the real false red, ADR-0028): another handle as a third-party name inside an immutable scan
# transcript stays green
d="$(mk)"; valid_profile "$d/patients/sztalpha/profile.md"; valid_profile "$d/patients/sztbeta/profile.md"
mkdir -p "$d/patients/sztalpha/med/sources/labs"
printf 'primary scan bytes (fixture)\n' > "$d/patients/sztalpha/med/sources/labs/2026-01-01__lab__example.pdf"
printf 'Lekarz: sztbeta Example (third-party name inside an immutable scan transcript)\n' \
  > "$d/patients/sztalpha/med/sources/labs/2026-01-01__lab__example.ocr.md"
mk_ownership "$d"
assert_pass "$d" "L5 evidence-layer exemption: other handle as third-party name in med/sources/ stays green (ADR-0028)"
# extra: the shared reference library is read in every person's session, so a handle there reds;
# _shared/, the roster and a longer word stay green
d="$(mk)"; valid_profile "$d/patients/sztalpha/profile.md"; valid_profile "$d/patients/sztbeta/profile.md"
mkdir -p "$d/reference-library"
printf '## Candidates — PENDING VERIFICATION\n- Synthetic candidate (relevant to sztbeta).\n' > "$d/reference-library/index.md"
assert_fail "$d" L5 "L5 reds a person's handle in the shared reference library"
d="$(mk)"; valid_profile "$d/patients/sztalpha/profile.md"; valid_profile "$d/patients/sztbeta/profile.md"
mkdir -p "$d/reference-library" "$d/_shared/med"
printf '## Candidates — PENDING VERIFICATION\n- Synthetic candidate (see sztbetaxyz, not a handle).\n' > "$d/reference-library/index.md"
printf '# Roster\n- sztalpha\n- sztbeta\n' > "$d/patients/README.md"
printf '# Joint note\nA household fact for sztalpha and sztbeta, at pointer level.\n' > "$d/_shared/med/joint.md"
assert_pass "$d" "L5 leaves _shared/, the roster and a longer word in the library green"

# L6 (warns) — a mis-named scan only WARNS: a naming slip must not block care. The extra is the locator
# rule: a scan saved under the identifier itself must not print it for a private-mode person.
l6_fx(){ # -> a person with one mis-named scan, inventoried so L13 is quiet
  local d; d="$(mk)"; valid_profile "$d/patients/sztloc/profile.md"
  mkdir -p "$d/patients/sztloc/med/sources"; printf 'x\n' > "$d/patients/sztloc/med/sources/scanner-default-name.pdf"
  echo "$d"; }
d="$(l6_fx)"; mk_ownership "$d"
assert_warn "$d" L6 "patients/sztloc/med/sources/scanner-default-name.pdf" "" "undated source filename warns, never reds"
d="$(mk)"; valid_profile "$d/patients/sztcruft/profile.md"
mkdir -p "$d/patients/sztcruft/med/sources/other"
printf 'x\n' > "$d/patients/sztcruft/med/sources/other/2026-01-01__lab__x.pdf"; : > "$d/patients/sztcruft/med/sources/other/.DS_Store"
mk_ownership "$d"
assert_quiet "$d" L6 "L6 stays quiet on a conforming source name and ignores .DS_Store cruft"
d="$(l6_fx)"; pm_mark "$d/patients/sztloc/profile.md"; mk_ownership "$d"
assert_warn "$d" L6 "$LOC_PRIV" "scanner-default-name" "L6 warning withholds a private-mode person's mis-named source"
# the marker edited away, the identity file still there: private mode stays on (id_schemes.private_state), so the
# board withholds the name though it reds for the lost marker; switched off with a real day, the name prints
d="$(l6_fx)"; mk_ownership "$d"; printf '{}\n' > "$d/patients/sztloc/.never-api-identity.json"
l6_out="$(bash "$CHECK" "$d" 2>&1)"
printf -- '- Private mode: ⟨private-mode-off⟩ off since 2026-11-17\n' >> "$d/patients/sztloc/profile.md"
printf '{"off": "2026-11-17"}\n' > "$d/patients/sztloc/.never-api-identity.json"
l6_off="$(bash "$CHECK" "$d" 2>&1)"; rm -rf "$d"
# no profile at all beside the identity file: private too, so no roster scan lets a file name print
d="$(l6_fx)"; mk_ownership "$d"; printf '{}\n' > "$d/patients/sztloc/.never-api-identity.json"
rm -f "$d/patients/sztloc/profile.md"; l6_noprof="$(bash "$CHECK" "$d" 2>&1)"; rm -rf "$d"
if grep -q "^WARN \[L6\].*$LOC_PRIV" <<<"$l6_out" && ! grep -qF "scanner-default-name" <<<"$l6_out" \
   && grep -q "^WARN \[L6\]" <<<"$l6_noprof" && ! grep -qF "scanner-default-name" <<<"$l6_noprof" \
   && grep -q "^WARN \[L6\].*patients/sztloc/med/sources/scanner-default-name.pdf" <<<"$l6_off"; then
  ok "(the board withholds a person's file names while their identity file keeps private mode on, and prints them once switched off)"
else miss "(board locator by the one on/off rule)" "$l6_out"$'\n--- off:\n'"$l6_off"; fi

# L7 — the moving-date incident (ADR-0025): a doc that adopts the open-items table but restates a FUTURE
# date in the live body. Far-future date, so the case is clock-stable. mk_l7ok = the correct shape.
mk_l7ok(){ # -> dir with a CORRECT open-items table under patients/sztl7/profile.md
  local d; d="$(mk)"; mkdir -p "$d/patients/sztl7"
  cat > "$d/patients/sztl7/profile.md" <<'EOF'
# Profile — t
_synthetic; a correct open-items table._

## Active conditions
| Condition (PL) | Status | Evidence |
|---|---|---|
| example a | stable | analysis |
| example b | booked — see the open items | analysis |

## Current status
A correct shape: a future date lives only in the open-items table; the body
refers to the item in words. Padding to clear the L1 minimum-length floor.
One more padding line to stay above the L1 minimum-length floor.
A last padding line, so the floor holds with a margin.

## Next steps
- Planned: procedure b — booked; see its row in the open-items table.
- Recommended: nothing (fixture).

## Open items
<!-- OPEN-ITEMS:BEGIN -->
| what | who | by when | state |
|------|-----|---------|-------|
| procedure b (example) | example clinic | 2099-07-14 | booked |
<!-- OPEN-ITEMS:END -->

## Change log
- created (synthetic L7 fixture)
- padded to clear the L1 min-length floor
EOF
  echo "$d"; }
d="$(mk_l7ok)"; sed -e 's/example a | stable/example a | re-test; the 2099-07-14 slot covers this/' \
  "$d/patients/sztl7/profile.md" > "$d/patients/sztl7/profile.tmp" && mv "$d/patients/sztl7/profile.tmp" "$d/patients/sztl7/profile.md"
assert_fail "$d" L7 "open-items table adopted but a future date restated in the body (the incident)"
d="$(mk_l7ok)"; printf -- '- historical event 2001-03-18 stated as fact (past — L7 must ignore it)\n' >> "$d/patients/sztl7/profile.md"
assert_pass "$d" "L7 passes a correct open-items table (the future date only in it; a past date in the body ignored)"
# L7's today is the later of the UTC and local dates: east of UTC, the operator's own today in the body is
# not future. A stub `date` fixes both answers (UTC one day behind local) and hands every other call to
# the real one, so the case is clock-stable; a date past local today still fires.
L7STUB="$(mktemp -d)"; L7REAL="$(command -v date)"
printf '#!/bin/sh\ncase "$*" in\n  "-u +%%F") echo 2098-05-01 ;;\n  "+%%F") echo 2098-05-02 ;;\n  *) exec "%s" "$@" ;;\nesac\n' "$L7REAL" > "$L7STUB/date"
chmod +x "$L7STUB/date"
l7_body(){ # fixture-dir line -> the line inserted into the live body, just above the change log
  awk -v l="$2" '/^## Change log/{print l; print ""} {print}' "$1/patients/sztl7/profile.md" > "$1/patients/sztl7/profile.tmp" \
    && mv "$1/patients/sztl7/profile.tmp" "$1/patients/sztl7/profile.md"; }
d="$(mk_l7ok)"; l7_body "$d" '- reviewed 2098-05-02 (the local today, a day ahead of UTC)'
PATH="$L7STUB:$PATH" assert_pass "$d" "L7 passes the local today in the body when local is a day ahead of UTC"
d="$(mk_l7ok)"; l7_body "$d" '- planned 2098-05-03 (past the local today)'
PATH="$L7STUB:$PATH" assert_fail "$d" L7 "L7 still fires on a date past the local today"
rm -rf "$L7STUB"

# L8 — a handout file that breaks the canonical name (the pre-ADR-0026 drift class)
d="$(mk)"; valid_profile "$d/patients/sztgamma/profile.md"
mkdir -p "$d/patients/sztgamma/med/handouts/patient"
echo x > "$d/patients/sztgamma/med/handouts/patient/2026-06-22__notes.md"
assert_fail "$d" L8 "non-canonical handout filename"
# control: INDEX.md/README.md are ignored and a conforming handout passes as .md and .pdf
d="$(mk)"; valid_profile "$d/patients/sztgamma/profile.md"
mkdir -p "$d/patients/sztgamma/med/handouts/clinician/archive"
echo x > "$d/patients/sztgamma/med/handouts/INDEX.md"
echo x > "$d/patients/sztgamma/med/handouts/clinician/archive/README.md"
echo x > "$d/patients/sztgamma/med/handouts/clinician/2026-06-08__handout-clinician__example.md"
echo x > "$d/patients/sztgamma/med/handouts/clinician/2026-06-08__handout-clinician__example.pdf"
mk_pass_sidecar "$d/patients/sztgamma/med/handouts/clinician/2026-06-08__handout-clinician__example.md"
mk_legacy_freeze "$d" sztgamma
assert_pass "$d" "L8 ignores INDEX/README and passes a conforming handout (.md + .pdf)"

# L10 — private-mode identifier residue (ADR-0029): a contiguous 11-digit run in a marked person's text
# layer. SYNTHETIC token only (the textbook check number); the guard reports file:line, never the run.
pm_profile(){ # path -> a VALID profile carrying the ⟨never-API⟩ private-mode marker
  valid_profile "$1"
  printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩, not recorded.\n' >> "$1"; }
L10TOK="44051401359"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/analysis"
printf 'Working note: %s stray token (synthetic fixture).\n' "$L10TOK" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
assert_fail "$d" L10 "private-mode residue: 11-digit run in an analysis file"
# control (the real false red, about 1 in 9 digests): digits inside a 64-hex integrity digest are not residue
L10HEX="abcdef${L10TOK}abcdef0123456789abcdef0123456789abcdef012345678"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/analysis"
printf 'handout_sha256: %s\nverdict: PASS\n' "$L10HEX" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
assert_pass "$d" "L10: digits inside a 64-hex digest are not identifier residue"
# L10's read-guard notice: a person in private mode, or holding masked output, in a tree whose settings do not
# name the read-guard hook is a WARN (never red), by category only; the hook wired, or nobody in private mode, is quiet
RGHOOK='{"hooks":{"PreToolUse":[{"matcher":"Read","hooks":[{"type":"command","command":"python3 \"$CLAUDE_PROJECT_DIR/tools/claude-hooks/registry-read-guard.py\""}]}]}}'
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
assert_warn "$d" L10 'session read-guard is not wired' 'sztpm' "L10: a private-mode person and no read-guard settings warns, naming no one"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"; mkdir -p "$d/.claude"; printf '{"hooks":{}}\n' > "$d/.claude/settings.local.json"
assert_warn "$d" L10 'session read-guard is not wired' '' "L10: settings that name no read-guard hook warn"
d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"; mkdir -p "$d/patients/sztpm/_redacted/doc-abcdefabcdefabcd"
assert_warn "$d" L10 'session read-guard is not wired' '' "L10: a person holding masked output, with no marker, and no read-guard settings warns"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"; mkdir -p "$d/.claude"; printf '%s\n' "$RGHOOK" > "$d/.claude/settings.local.json"
assert_quiet "$d" L10 "L10: the read-guard hook wired in settings is quiet (control)"
d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"
assert_quiet "$d" L10 "L10: nobody in private mode, no read-guard settings, is quiet (control)"
# L10 extras: every text file a model may read is scanned, not only Markdown …
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/analysis"
printf 'exported table, synthetic: %s\n' "$L10TOK" > "$d/patients/sztpm/med/analysis/2026-01-01__export.txt"
assert_fail "$d" L10 "private-mode residue: 11-digit run in a non-Markdown text file"
# … control: an original in the intake tray (the read guard keeps it from a model), a binary and the
# redaction tool's opaque document id are not residue
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/_inbox" "$d/patients/sztpm/med/analysis" "$d/patients/sztpm/_redacted/doc-abcdefabcdefabcd"
printf 'original letter, synthetic: %s\n' "$L10TOK" > "$d/patients/sztpm/med/_inbox/letter.txt"
printf 'BIN\000%s\000\n' "$L10TOK" > "$d/patients/sztpm/med/analysis/2026-01-01__chart.png"
printf '{"doc": "doc-0%s0123"}\n' "$L10TOK" > "$d/patients/sztpm/_redacted/doc-abcdefabcdefabcd/manifest.json"
assert_pass "$d" "L10: intake-tray originals, binaries and opaque document ids are not residue"
# … and the joint non-medical lane's Markdown while any person is private-mode
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/_shared/nmed"
printf 'joint note, synthetic: %s\n' "$L10TOK" > "$d/_shared/nmed/2026-01-01__note.md"
assert_fail "$d" L10 "private-mode residue: 11-digit run in _shared/nmed prose"
# … control: with no private-mode person, or with the dated waiver, the same note is green
d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/_shared/nmed"
printf 'joint note, synthetic: %s\n' "$L10TOK" > "$d/_shared/nmed/2026-01-01__note.md"
printf 'waived, synthetic: %s ⟨not-an-id: verified 2026-01-01⟩\n' "$L10TOK" > "$d/_shared/nmed/2026-01-02__note.md"
assert_pass "$d" "L10: _shared/nmed prose is out of scope without a private-mode person"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/_shared/nmed"
printf 'waived, synthetic: %s ⟨not-an-id: verified 2026-01-01⟩\n' "$L10TOK" > "$d/_shared/nmed/2026-01-02__note.md"
printf 'joint letter original, synthetic: %s\n' "$L10TOK" > "$d/_shared/nmed/2026-01-03__letter.txt"
assert_pass "$d" "L10: a waived _shared/nmed line and a non-Markdown original there stay green"
# … names fold the way the read guard folds them, and only the ownership ledger's own files are left out
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/_inbox"
printf 'note, synthetic: %s\n' "$L10TOK" > "$d/patients/sztpm/med/_inbox/note.MD"
assert_fail "$d" L10 "private-mode residue: an upper-case .MD file in the intake tray (a model may read it)"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/_inbox/_REDACTED/doc"
printf '{"note": "synthetic %s"}\n' "$L10TOK" > "$d/patients/sztpm/med/_inbox/_REDACTED/doc/meta.json"
assert_fail "$d" L10 "private-mode residue: a file under an upper-case _REDACTED folder"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med"
printf 'synthetic: %s\n' "$L10TOK" > "$d/patients/sztpm/med/MANIFEST.md"
assert_fail "$d" L10 "private-mode residue: a MANIFEST.md beside the ownership ledger is not the ledger"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med"
printf 'synthetic: %s\n' "$L10TOK" > "$d/patients/sztpm/med/MANIFEST.lock"
assert_pass "$d" "L10: the ownership ledger's own files are left to L13"
# … and a listing it cannot complete is blinded, never clean (the suite runs unprivileged: as root, chmod 000 hides nothing)
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/analysis/locked"; chmod 000 "$d/patients/sztpm/med/analysis/locked"
assert_fail "$d" L10 "L10: a private-mode tree it cannot list fails closed"
d="$(mk)"; pm_profile "$d/patients/sztpm/profile.md"
mkdir -p "$d/_shared/nmed/locked"; chmod 000 "$d/_shared/nmed/locked"
assert_fail "$d" L10 "L10: a _shared/nmed it cannot list fails closed"
# extra: the profile template's private-mode line holds no marker, so a person scaffolded from it and
# left unedited is out of private-mode scope; the same scaffold with its private-mode line filled in is in.
c4_fx(){ # $1 = a private-mode line written over the template's placeholder, or '' to leave it -> dir
  local d p; d="$(mk)"; p="$d/patients/sztc4/profile.md"; mkdir -p "$d/patients/sztc4/med/analysis"
  cp "$ROOT/_templates/profile.md" "$p"
  if [ -n "$1" ]; then
    awk -v line="$1" '/^- Private mode \(experimental/ { print line; next } { print }' "$p" > "$p.tmp" && mv "$p.tmp" "$p"
  fi
  printf 'Working note: %s stray token (synthetic fixture).\n' "$L10TOK" > "$d/patients/sztc4/med/analysis/2026-01-01__note.md"
  echo "$d"; }
assert_pass "$(c4_fx '')" "L10: a person scaffolded from the unedited profile template is out of private-mode scope"
assert_fail "$(c4_fx '- Private mode (experimental, ADR-0029): synthetic identifier class ⟨never-API⟩ — operator decision 2026-01-01')" \
  L10 "L10: the same scaffold with the marker on its private-mode line is in scope"
# L10 reads each person's shape from the number list their tag names (ADR-0082), through the Python reader
# tools/private-mode/id_schemes.py (only the exact tag decides, no tag searches every row). Its rules, the list's own
# validation and its union are bitten in tools/private-mode/test_identity.py; here, a selection and each
# kind of refusal reaching the board with its own message, and the union the board searches below.
tag_fx(){ # $1 = the private-mode line's tail after the marker, $2 = extra profile line or '', $3 = note -> dir
  local d p; d="$(mk)"; p="$d/patients/sztpm/profile.md"; valid_profile "$p"
  printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩%s\n' "$1" >> "$p"
  [ -z "$2" ] || printf '%s\n' "$2" >> "$p"
  mkdir -p "$d/patients/sztpm/med/analysis"
  printf 'Working note: %s (synthetic fixture).\n' "$3" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
  echo "$d"; }
l10_says(){ # dir · the start of the L10 message the board must print · label
  local out; out="$(bash "$CHECK" "$1" 2>&1)"; rm -rf "$1"
  if grep -qF "FAIL [L10] $2" <<<"$out"; then ok "($3)"
  else miss "($3)" "$out"; fi; }
L10KEY="$(awk -F'\t' '!/^#/ && NF { print $1; exit }' "$ROOT/tools/private-mode/id-schemes.tsv")"
L10_RES='identifier-shaped residue'
l10_says "$(tag_fx " ⟨id-scheme ${L10KEY}⟩" '' "$L10TOK")" "$L10_RES" "L10: a named scheme reds its residue shape"
assert_pass "$(tag_fx " ⟨id-scheme ${L10KEY}⟩" '' 'nothing shaped like a number')" "L10: a named scheme with clean notes stays green"
l10_says "$(tag_fx ' ⟨id-scheme zz-none⟩' '' 'clean')" "the private-mode number tag in one profile names a scheme the number list does not know" "L10: a tag naming an unknown scheme reds"
l10_says "$(tag_fx " ⟨id-scheme ${L10KEY}⟩ ⟨id-scheme ${L10KEY}⟩" '' 'clean')" "the private-mode number tag appears more than once" "L10: a repeated tag reds"
L10_BR="the private-mode line in one profile holds a ⟨…⟩ token that is not a known tag in its exact form"
l10_says "$(tag_fx " ⟨id scheme ${L10KEY}⟩" '' 'clean')" "$L10_BR" "L10: a mistyped tag on the marker line reds (an unknown head)"
l10_says "$(tag_fx " ⟨id-scheme ${L10KEY}:x⟩" '' 'clean')" "the private-mode number tag is malformed" "L10: the number tag's head in another form reds as malformed"
l10_says "$(tag_fx " ⟨id-scheme ${L10KEY}⟩ ⟨private-mode-of⟩" '' 'clean')" "$L10_BR" "L10: a damaged off token beside the marker reds"
assert_pass "$(tag_fx " ⟨id-scheme ${L10KEY}⟩ ⟨confirm by 2026-12: the card⟩ — id scheme in words" '' 'clean')" "L10: known tags in their exact form, and words outside brackets, stay green"
id_fx(){ # $1 = line after the marker line in an Identity section, $2 = note -> dir
  local d p; d="$(mk)"; p="$d/patients/sztpm/profile.md"; valid_profile "$p"
  printf -- '\n## Identity & basics\n- Private mode (synthetic): the designated identifier is ⟨never-API⟩\n%s\n' "$1" >> "$p"
  mkdir -p "$d/patients/sztpm/med/analysis"
  printf 'Working note: %s (synthetic fixture).\n' "$2" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
  echo "$d"; }
l10_says "$(id_fx "  ⟨id-scheme ${L10KEY}⟩" 'clean')" "the private-mode number tag is in one profile's Identity section" "L10: a tag wrapped off the marker line in the Identity section reds"
assert_pass "$(tag_fx ' ⟨id-scheme unlisted⟩ — synthetic country' '' "$L10TOK")" "L10: a number not on the list (the key unlisted) is searched with no shape"
l10_says "$(tag_fx " ⟨id-scheme ${L10KEY},unlisted⟩" '' "$L10TOK")" "$L10_RES" "L10: beside the key unlisted, a listed scheme is still searched"
l10_says "$(tag_fx ' — number not on the list (synthetic country)' '' "$L10TOK")" "$L10_RES" "L10: the words \"number not on the list\" never narrow the search (ADR-0082)"
l10_says "$(tag_fx ' — number not on the list; ⟨id-' "scheme ${L10KEY}⟩" "$L10TOK")" "the private-mode line in one profile holds a ⟨…⟩ token that is not a known tag in its exact form, or a bracket that does not close" "L10: a tag cut over two lines leaves a bracket open and reds (ADR-0082)"
# The shipped second row (the US number, separated forms only; 987-65-432N is never a person's number):
# its tag reds it, a Polish tag narrows the search away from it, and no tag searches it too (ADR-0082)
L10US='987-65-4321'
l10_says "$(tag_fx ' ⟨id-scheme us-ssn⟩' '' "$L10US")" "$L10_RES" "L10: the US row reds its separated form"
l10_says "$(tag_fx ' ⟨id-scheme us-ssn⟩' '' "987 – 65 – 4321")" "$L10_RES" "L10: the US row reds a spaced dash form"
assert_pass "$(tag_fx ' ⟨id-scheme us-ssn⟩' '' '987654321, 555-123-4567 and 2026-11-11')" "L10: the US row leaves a bare run, a phone and a date alone"
assert_pass "$(tag_fx " ⟨id-scheme ${L10KEY}⟩" '' "$L10US")" "L10: a Polish tag does not search the US row"
l10_says "$(tag_fx '' '' "$L10US")" "$L10_RES" "L10: no tag searches the US row too"
# A byte that is not UTF-8 must not make a parser print the line, nor lose the tag or the hit. These run
# under a UTF-8 locale, where the parser fails; both output streams are searched for the number.
L10_UTF8="$(locale -a 2>/dev/null | grep -iE '^(en_US|C)\.utf-?8$' | head -n 1)"
L10_BAD="$(printf 'caf\351')"
# The search itself reads bytes: under a UTF-8 locale, grep can miss a number after such a byte, which is
# exactly what a leak looks like. The control below proves a leak counts as shown under this suite's locale.
bad_byte_shown(){ LC_ALL=C grep -aqF "$L10TOK" <<<"$1"; }
if bad_byte_shown "$(printf "awk: towc: multibyte conversion failure on: '\351 after=%s'" "$L10TOK")"; then
  ok "(byte not UTF-8: a number printed after such a byte counts as shown)"
else miss "(byte not UTF-8: a number printed after such a byte did not count as shown)"; fi
bad_byte_case(){ # guard dir yes|no label — run under UTF-8: must the guard fire? the number must never show
  local out got=no shown=no; out="$(LC_ALL="${L10_UTF8:-C}" bash "$CHECK" "$2" 2>&1)"; rm -rf "$2"
  LC_ALL=C grep -aq "FAIL \\[$1\\]" <<<"$out" && got=yes
  bad_byte_shown "$out" && shown=yes
  if [ "$got" = "$3" ] && [ "$shown" = no ]; then ok "($1, byte not UTF-8: $4)"
  else miss "($1, byte not UTF-8: $4 — expected $1 fired=$3, got fired=$got, number shown=$shown)"; fi
}
[ -n "$L10_UTF8" ] || echo "NOTE (L10, byte not UTF-8: no UTF-8 locale on this machine, so these ran under C)"
bad_byte_case L10 "$(tag_fx " ⟨id-scheme ${L10KEY}⟩ $L10_BAD number=$L10TOK" '' 'clean')" yes "a number after it on the tag's line reds and is not printed"
# A number beside such a byte reds in every kind of file the scan reads, wherever it stands on the line;
# the number must never show.
residue_fx(){ # kind of file, its text -> dir with a private-mode person
  local d m; d="$(tag_fx '' '' 'clean')"; m="$d/patients/sztpm"
  case "$1" in
    profile) printf '%s\n' "$2" >> "$m/profile.md" ;;
    medications) printf '%s\n' "$2" > "$m/medications.md" ;;
    note) printf '%s\n' "$2" > "$m/med/analysis/2026-01-01__note.md" ;;
    shared) mkdir -p "$d/_shared/nmed"; printf '%s\n' "$2" > "$d/_shared/nmed/2026-01-01__note.md" ;;
  esac
  echo "$d"; }
for k in profile medications note shared; do
  bad_byte_case L10 "$(residue_fx "$k" "$L10_BAD after=$L10TOK")" yes "a number after it reds, in a $k file"
done
bad_byte_case L10 "$(residue_fx note "$L10TOK before $L10_BAD")" yes "a number before it reds"
bad_byte_case L10 "$(residue_fx note "$L10TOK $L10_BAD after=$L10TOK")" yes "a number on both sides of it reds"
bad_byte_case L10 "$(residue_fx note "$(printf '%s\nnext line %s' "$L10_BAD" "$L10TOK")")" yes "a number on the line after it reds"
bad_byte_case L10 "$(residue_fx note "$L10_BAD after=$L10TOK ⟨not-an-id: verified 2026-01-01⟩")" no "a waived number after it stays green"
d="$(tag_fx '' '' 'clean')"; printf 'a\000b %s after=%s\n' "$L10_BAD" "$L10TOK" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
bad_byte_case L10 "$d" no "a file with a NUL byte stays out of the scan"
d="$(mk)"; valid_profile "$d/patients/sztpub/profile.md"; mkdir -p "$d/patients/sztpub/med/analysis"
printf '%s after=%s\n' "$L10_BAD" "$L10TOK" > "$d/patients/sztpub/med/analysis/2026-01-01__note.md"
bad_byte_case L10 "$d" no "a person without the marker stays out of the scan"
# The marker reads the same after such a byte and after a NUL, wherever it is searched: scope, the
# locator, a tree with no profile, and a kept-detail placeholder.
hidden_mark(){ printf -- '- %s %s\n' "$L10_BAD" "$1" >> "$2"; } # text, file
scoped_fx(){ local d; d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"
  mkdir -p "$d/patients/sztpm/med/analysis"; printf 'note %s\n' "$L10TOK" > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
  echo "$d"; }
d="$(scoped_fx)"; hidden_mark '⟨never-API⟩' "$d/patients/sztpm/profile.md"
bad_byte_case L10 "$d" yes "the marker after it still brings the person in scope"
d="$(scoped_fx)"; printf -- '- \000 ⟨never-API⟩\n' >> "$d/patients/sztpm/profile.md"
bad_byte_case L10 "$d" yes "the marker after a NUL byte still brings the person in scope"
d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"; hidden_mark '⟨never-API⟩' "$d/patients/sztpm/profile.md"
mkdir -p "$d/patients/sztpm/med/handouts"; : > "$d/patients/sztpm/med/handouts/$L10TOK.md"
bad_byte_case L8 "$d" yes "the marker after it still withholds a file's name"
d="$(mk)"; mkdir -p "$d/patients/sztpm/med/analysis"; hidden_mark '⟨never-API⟩' "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
bad_byte_case L10 "$d" yes "the marker after it still reds a tree with no profile"
d="$(mk)"; valid_profile "$d/patients/sztpm/profile.md"; hidden_mark '⟨withheld:patient-name⟩ ⟨never-API⟩' "$d/patients/sztpm/profile.md"
bad_byte_case L10 "$d" yes "a placeholder after it still wakes the kept-details scan"
# The open-items lint reads the whole of a profile with a block, so the byte goes on every kind of line of a
# private-mode profile: never printed, no false red, and a future date after it is still seen.
l7_bad_fx(){ # the line to add it after, the line to add (default: byte + number) -> dir
  local d p; d="$(mk_l7ok)"; p="$d/patients/sztl7/profile.md"
  LC_ALL=C awk -v a="$1" -v t="${2:-$L10_BAD after=$L10TOK}" '{ print } $0 == a { print t }' "$p" > "$p.tmp" && mv "$p.tmp" "$p"
  printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩\n' >> "$p"
  echo "$d"; }
bad_byte_case L7 "$(l7_bad_fx '# Profile — t')" no "under the title"
bad_byte_case L7 "$(l7_bad_fx '## Current status')" no "in the body before the block"
bad_byte_case L7 "$(l7_bad_fx '|------|-----|---------|-------|')" no "as a line in the block"
bad_byte_case L7 "$(l7_bad_fx '<!-- OPEN-ITEMS:END -->')" no "right after the block"
bad_byte_case L7 "$(l7_bad_fx '## Change log')" no "in the change log"
d="$(l7_bad_fx 'no such line')"; p="$d/patients/sztl7/profile.md"; LC_ALL=C sed "s/^| what |/| what $L10_BAD after=$L10TOK |/" "$p" > "$p.tmp" && mv "$p.tmp" "$p"
bad_byte_case L7 "$d" no "in the block's header"
bad_byte_case L7 "$(l7_bad_fx '## Next steps' "$L10_BAD after=$L10TOK re-test 2099-07-14")" yes "a future date after it in the body still reds"
# L5 reads a line the locale cannot decode as bytes, and keeps the locale's word boundaries on every other line.
l5_bad_fx(){ # file under the fixture, line to write -> dir, two people
  local d; d="$(mk)"; valid_profile "$d/patients/sztalpha/profile.md"; valid_profile "$d/patients/sztbeta/profile.md"
  mkdir -p "$(dirname "$d/$1")"; printf '%s\n' "$2" >> "$d/$1"; echo "$d"; }
L5_NOTE=patients/sztalpha/med/analysis/note.md
bad_byte_case L5 "$(l5_bad_fx "$L5_NOTE" "$L10_BAD then sztbeta here")" yes "a handle after it in a person's note reds"
bad_byte_case L5 "$(l5_bad_fx "$L5_NOTE" "$L10_BAD then SZTBETA here")" yes "a capitalised handle after it in a note reds"
bad_byte_case L5 "$(l5_bad_fx reference-library/index.md "$L10_BAD then sztbeta here")" yes "a handle after it in the library reds"
bad_byte_case L5 "$(l5_bad_fx reference-library/index.md "$L10_BAD then SZTBETA here")" no "a capitalised handle after it in the library stays green"
d="$(l5_bad_fx patients/sztalpha/med/sources/labs/2026-01-01__lab__example.ocr.md "Lekarz $L10_BAD sztbeta")"
printf 'primary scan bytes (fixture)\n' > "$d/patients/sztalpha/med/sources/labs/2026-01-01__lab__example.pdf"; mk_ownership "$d"
bad_byte_case L5 "$d" no "a handle after it in med/sources stays green"
d="$(l5_bad_fx "$L5_NOTE" 'plain line')"; printf 'a\000b\n%s then sztbeta here\n' "$L10_BAD" >> "$d/$L5_NOTE"
bad_byte_case L5 "$d" yes "a handle after it in a file with a NUL byte reds"
L5_SRC=patients/sztalpha/med/sources/labs/2026-01-01__lab__example
d="$(l5_bad_fx "$L5_SRC.ocr.md" 'plain line')"; printf 'a\000b\nLekarz sztbeta\nLekarz %s sztbeta\n' "$L10_BAD" >> "$d/$L5_SRC.ocr.md"
printf 'primary scan bytes (fixture)\n' > "$d/$L5_SRC.pdf"; mk_ownership "$d"
bad_byte_case L5 "$d" no "the same file in med/sources stays green"
if [ -n "$L10_UTF8" ]; then
  bad_byte_case L5 "$(l5_bad_fx "$L5_NOTE" "$(printf 'sztbeta\303\263w and \305\274sztbeta')")" no "a handle inside a longer word in valid text stays green"
fi
d="$(l5_bad_fx patients/sztalpha/profile.md "sztbeta $L10_BAD id=$L10TOK")"; pm_mark "$d/patients/sztalpha/profile.md"
out="$(LC_ALL="${L10_UTF8:-C}" bash "$CHECK" "$d" 2>&1)"; rm -rf "$d"
if LC_ALL=C grep -aq 'FAIL \[L5\].* in 1 line(s)' <<<"$out" && ! bad_byte_shown "$out"; then
  ok "(L5, byte not UTF-8: a private-mode hit before it counts once)"
else echo "BITE  MISS (L5, byte not UTF-8: a private-mode hit before it counts once)"; LC_ALL=C grep -a 'L5' <<<"$out" | LC_ALL=C sed 's/^/      /'; fail=$((fail+1)); fi
sr="$(mktemp -d)"; L5_GREP="$(command -v grep)"
printf '#!/bin/bash\ncase "$LC_ALL:$1" in C:-rn*) exit 2;; esac\nexec "%s" "$@"\n' "$L5_GREP" > "$sr/grep"; chmod +x "$sr/grep"
d="$(l5_bad_fx patients/sztalpha/med/analysis/note.md 'nothing to find')"; out="$(PATH="$sr:$PATH" LC_ALL="${L10_UTF8:-en_US.UTF-8}" bash "$CHECK" "$d" 2>&1)"; rm -rf "$d" "$sr"
if LC_ALL=C grep -aq 'FAIL \[L5\] grep failed' <<<"$out"; then
  ok "(L5, byte not UTF-8: a failed byte search reds)"
else echo "BITE  MISS (L5, byte not UTF-8: a failed byte search reds)"; LC_ALL=C grep -a 'L5' <<<"$out" | LC_ALL=C sed 's/^/      /'; fail=$((fail+1)); fi
# … and a number list it cannot read blinds L10 for a private-mode person: a copy of this check.sh beside
# a list with a three-field row (check.sh reads the list from its own repo, so the copy carries one)
sr="$(mktemp -d)"; mkdir -p "$sr/checks" "$sr/tools/private-mode"
cp "$ROOT/checks/check.sh" "$sr/checks/"; cp -R "$ROOT/tools/person_ownership" "$sr/tools/"
cp "$ROOT/tools/private-mode/id_schemes.py" "$sr/tools/private-mode/"
printf 'pl-id\tpol\tonly three fields\n' > "$sr/tools/private-mode/id-schemes.tsv"
d="$(tag_fx '' '' 'clean')"; out="$(bash "$sr/checks/check.sh" "$d" 2>&1)"; rc=$?; rm -rf "$d"
if [ "$rc" -ne 0 ] && grep -qF "FAIL [L10] the private-mode number list is missing, malformed or unreadable" <<<"$out"; then
  ok "(L10: a malformed number list blinds L10 for a private-mode person)"
else miss "(L10: a malformed number list did not red L10), rc=$rc" "$out"; fi
# … the union the board searches: the same copy beside a three-row list — several schemes for one person, an
# anchored shape, and a joint note against every private-mode person's shapes
{ awk -F'\t' '!/^#/ && NF { print; exit }' "$ROOT/tools/private-mode/id-schemes.tsv"
  printf 'zz-two\tpol\tX[0-9]{5}Y\tsynthetic\nzz-top\tpol\t^Q[0-9]{4}\tsynthetic\n'; } > "$sr/tools/private-mode/id-schemes.tsv"
union_case(){ # dir yes|no label — does L10 fire under the three-row list?
  local out got=no; out="$(bash "$sr/checks/check.sh" "$1" 2>&1)"; grep -q 'FAIL \[L10\]' <<<"$out" && got=yes
  if [ "$got" = "$2" ]; then ok "(L10 union: $3)"
  else miss "(L10 union: $3 — expected L10 fired=$2)" "$out"; fi
  rm -rf "$1"; }
union_case "$(tag_fx " ⟨id-scheme $L10KEY,zz-two⟩" '' 'X12345Y')" yes "a tag naming two schemes reds the second's shape"
union_case "$(tag_fx " ⟨id-scheme $L10KEY,zz-two⟩" '' "$L10TOK")" yes "a tag naming two schemes reds the first's shape"
union_case "$(tag_fx " ⟨id-scheme $L10KEY,zz-two⟩" '' 'nothing shaped like one')" no "clean notes stay free of L10"
d="$(tag_fx ' ⟨id-scheme zz-top⟩' '' 'clean')"; printf 'Q1234 starts this line.\n' > "$d/patients/sztpm/med/analysis/2026-01-02__note.md"
union_case "$d" yes "an anchored shape at the start of a line"
# a NUL byte in the profile: the board reads the tag after it as Python reads the file's bytes
d="$(tag_fx '' '' 'clean')"; printf -- '- \000 ⟨never-API⟩ ⟨id-scheme zz-two⟩\n' >> "$d/patients/sztpm/profile.md"
union_case "$d" no "a tag after a NUL byte is read (a clean note stays green)"
d="$(tag_fx '' '' 'clean')"; printf -- '- \000 ⟨never-API⟩ ⟨id-scheme zz-two⟩\n' >> "$d/patients/sztpm/profile.md"
printf 'synthetic X12345Y\n' > "$d/patients/sztpm/med/analysis/2026-01-01__note.md"
union_case "$d" yes "a tag after a NUL byte selects its scheme's shape"
union_fx(){ # $1 = joint note's text -> two private-mode people on different schemes, and the joint note
  local d; d="$(tag_fx " ⟨id-scheme ${L10KEY}⟩" '' 'clean')"; valid_profile "$d/patients/sztpn/profile.md"
  printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩ ⟨id-scheme zz-two⟩\n' >> "$d/patients/sztpn/profile.md"
  mkdir -p "$d/patients/sztpn/med/analysis" "$d/_shared/nmed"
  printf 'Working note: clean (synthetic fixture).\n' > "$d/patients/sztpn/med/analysis/2026-01-01__note.md"
  printf 'joint note, synthetic: %s\n' "$1" > "$d/_shared/nmed/2026-01-01__note.md"
  echo "$d"; }
union_case "$(union_fx 'X12345Y')" yes "a joint note reds one person's shape"
union_case "$(union_fx "$L10TOK")" yes "a joint note reds the other person's shape"
union_case "$(union_fx 'nothing shaped like one')" no "a clean joint note stays free of L10"
rm -rf "$sr"
# L10, kept details (control C2, ADR-0082): a kept value left in a private-mode person's working record
# reds, by category and never by value; the twin with the placeholder in its place stays green, and reds
# again once its identity file is lost. The matcher's forms and dating are bitten in
# tools/private-mode/test_identity.py.
v2_fx(){ # $1 = the name line's value -> dir with a synthetic person keeping their name and date of birth
  local d p; d="$(mk)"; p="$d/patients/sztv2/profile.md"; valid_profile "$p"
  printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩ · ⟨withheld:details-kept⟩\n' >> "$p"
  printf -- '- Name / role: %s (synthetic)\n' "$1" >> "$p"
  ( umask 077; printf '%s\n' '{"schema": "tabularium.never-api-identity", "version": 2, "classes": {"patient_names": [{"value": {"given": "Synthia", "family": "Testperson"}, "since": "2026-10-01"}], "dob": [{"value": "1901-02-23", "since": "2026-10-01"}], "other_names": [], "id_numbers": [], "addresses": [], "phones": [], "emails": [], "case_numbers": []}}' > "$d/patients/sztv2/.never-api-identity.json" )
  echo "$d"; }
d="$(v2_fx 'Synthia Testperson')"; out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?; rm -rf "$d"
if [ "$rc" -ne 0 ] && grep -qF "kept detail (the person's name) in the profile" <<<"$out" && ! grep -qF Testperson <<<"$out"; then
  ok "(kept details: a kept name in the profile reds L10, value withheld)"
else miss "(kept details: a kept name in the profile did not red L10 by category), rc=$rc" "$out"; fi
assert_pass "$(v2_fx '⟨withheld:patient-name⟩')" "kept details: the same person with the placeholder stays green"
d="$(v2_fx '⟨withheld:patient-name⟩')"; rm -f "$d/patients/sztv2/.never-api-identity.json"
assert_fail "$d" L10 "kept details: a placeholder whose identity file is lost reds, never switches the scan off"
# A care-only install (ADR-0082): no token registry, no identifier file, no pointer to either. The
# masking tool's folder, named by a document id that holds an 11-digit run (about one in sixty), stays
# green where the tool made it and reds where only the name's shape matches; a fresh person keeping their
# name and date of birth reaches
# green through the form alone, with no typed value in anything a session runs or reads. The deep
# cases: test_ownership.py and test_identity.py.
for made in 1 0; do
  d="$(mk)"; p="$d/patients/sztcare/profile.md"; valid_profile "$p"; pm_mark "$p"
  x="$d/patients/sztcare/_redacted/doc-1234567890123456"; mkdir -p "$x"; printf x > "$x/page-01.png"
  if [ "$made" = 1 ]; then printf '{}' > "$x/manifest.json"
    assert_pass "$d" "care-only: a folder the masking tool made, named by its document id, stays green"
  else assert_fail "$d" L13 "care-only: the tool's name shape on a folder it did not make still reds"; fi
done
d="$(mk)"; p="$d/patients/sztcare/profile.md"; valid_profile "$p"
printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩\n- Name / role: Synthia Testperson\n' >> "$p"
IDT="$ROOT/tools/private-mode/identity.py"; f="$d/patients/sztcare/fill-in-form.never-api-identity.json"
seen="$(python3 "$IDT" --root "$d" form sztcare --no-open 2>&1)"; rc1=$?
sed -e 's|^name: .*|name: Synthia / Testperson|' -e 's|^date of birth: .*|date of birth: 23.02.1901|' \
    "$f" > "$d/filled.tmp" && cat "$d/filled.tmp" > "$f"; rm -f "$d/filled.tmp"
seen="$seen
$(python3 "$IDT" --root "$d" take-form sztcare 2>&1)"; rc2=$?
seen="$seen
$(bash "$CHECK" "$d" 2>&1)"; rc3=$?
if [ "$rc1$rc2$rc3" = 000 ] && [ ! -e "$f" ] && [ -f "$d/patients/sztcare/.never-api-identity.json" ] \
   && grep -qF 'Name / role: ⟨withheld:patient-name⟩' "$p" && grep -qF '⟨never-API⟩ · ⟨withheld:details-kept⟩' "$p" \
   && ! grep -qE 'Testperson|Synthia|1901' <<<"$seen"; then
  ok "(care-only: a fresh person keeping details reaches green through the form in one step, no value printed)"
else miss "(care-only: the kept-details form walk, rc=$rc1/$rc2/$rc3)" "$seen"; fi
rm -rf "$d"

# L13 — person-ownership binding (ADR-0037): these cases prove the check.sh WIRING; the deep logic is
# tools/person_ownership/test_ownership.py (run in the SUITE case below).
d="$(mk)"; valid_profile "$d/patients/sztown/profile.md"
mkdir -p "$d/patients/sztown/med/sources"; echo scan > "$d/patients/sztown/med/sources/2026-01-01__lab__x.pdf"
mk_ownership "$d"; echo TAMPERED > "$d/patients/sztown/med/sources/2026-01-01__lab__x.pdf"
assert_fail "$d" L13 "source byte drift after inventory fires L13"
d="$(mk)"; valid_profile "$d/patients/sztown/profile.md"
mkdir -p "$d/patients/sztown/med/sources"; echo scan > "$d/patients/sztown/med/sources/2026-01-01__lab__x.pdf"
mk_ownership "$d"
assert_pass "$d" "L13 green after the first ledger (valid manifest + checkpoint)"
# tools/person_ownership wiring: a crash between the MANIFEST and checkpoint writes fires L13; the same
# steps without the crash (the append writer adds a later source) stay green
d="$(mk)"; valid_profile "$d/patients/sztown/profile.md"
mkdir -p "$d/patients/sztown/med/sources"; echo scan > "$d/patients/sztown/med/sources/2026-01-01__lab__x.pdf"
mk_ownership "$d"; cp "$d/patients/sztown/med/MANIFEST.checkpoint" "$d/ckpt.bak"
echo scan2 > "$d/patients/sztown/med/sources/2026-02-02__lab__y.pdf"
mk_append "$d" sztown med/sources/2026-02-02__lab__y.pdf
cp "$d/ckpt.bak" "$d/patients/sztown/med/MANIFEST.checkpoint"; rm -f "$d/ckpt.bak"
assert_fail "$d" L13 "a crash between the MANIFEST and checkpoint writes fires L13"
d="$(mk)"; valid_profile "$d/patients/sztown/profile.md"
mkdir -p "$d/patients/sztown/med/sources"; echo scan > "$d/patients/sztown/med/sources/2026-01-01__lab__x.pdf"
mk_ownership "$d"
echo scan2 > "$d/patients/sztown/med/sources/2026-02-02__lab__y.pdf"
mk_append "$d" sztown med/sources/2026-02-02__lab__y.pdf
assert_pass "$d" "L13 green after the append writer adds a later source"

# L15 — sealed-handout byte binding (ADR-0039): the wiring; deep logic is tools/handout_attest/test_attest.py.
# mk_sealed builds one CONSISTENT sealed unit (md + PASS factcheck + output + attest, real hashes) plus its
# INDEX row; the attest schema constant comes from THE package. $3 = kind (pdf|txt).
mk_sealed(){ # fixture-dir audience kind
  local fx="$1" aud="$2" kind="${3:-pdf}"
  valid_profile "$fx/patients/sztseal/profile.md"
  ( cd "$ROOT" && python3 - "$fx" "$aud" "$kind" <<'PYEOF'
import hashlib, json, os, sys
from tools.handout_attest.verify import ATTEST_SCHEMA
fx, aud, kind = sys.argv[1], sys.argv[2], sys.argv[3]
hid = "TAB-ZZZ-999A"
enc, stem = "2026-07-16-bite", "2026-07-16__handout-%s__bite" % aud
d = os.path.join(fx, "patients", "sztseal", "med", "handouts", aud, enc)
os.makedirs(d, exist_ok=True)
sha = lambda b: hashlib.sha256(b).hexdigest()
md = b"id: " + hid.encode() + b"\ndate: 2026-07-16\nlang: pl\n\n# Karta testowa\n\ntresc syntetyczna\n"
fc = b"handout_sha256: " + sha(md).encode() + b"\nverdict: PASS\nmust_fix_open: 0\n\n# ledger\n- ok\n"
out = b"%PDF-synthetic" if kind == "pdf" else b"plain fallback\n"
open(os.path.join(d, stem + ".md"), "wb").write(md)
open(os.path.join(d, stem + ".factcheck.md"), "wb").write(fc)
open(os.path.join(d, stem + "." + kind), "wb").write(out)
attest = {"schema": ATTEST_SCHEMA, "tool": "selftest-fixture",
          "md_file": stem + ".md", "md_sha256": sha(md), "factcheck_sha256": sha(fc),
          "output_kind": kind, "output_file": stem + "." + kind, "output_sha256": sha(out),
          "audience": aud, "lang": "pl", "id": hid,
          "person": "sztseal", "encounter": enc,
          "build_qa": "PASS" if kind == "pdf" else "FALLBACK",
          "timestamp": "2026-07-16T00:00:00Z"}
open(os.path.join(d, stem + ".attest.json"), "w").write(json.dumps(attest))
idx = os.path.join(fx, "patients", "sztseal", "med", "handouts", "INDEX.md")
with open(idx, "a") as f:
    f.write("| %s | current |\n" % enc)
PYEOF
  )
}
SB="patients/sztseal/med/handouts/patient/2026-07-16-bite/2026-07-16__handout-patient__bite"
# the md re-fact-checked after an edit but the PDF never re-rendered (the gap L15 exists to close)
d="$(mk)"; mk_sealed "$d" patient
printf '\nedycja po zapieczetowaniu\n' >> "$d/$SB.md"; mk_pass_sidecar "$d/$SB.md"
assert_fail "$d" L15 "fresh factcheck but stale render fires L15"
# The control also carries the SOP's draft home (HANDOUT-SOP step 1): a draft, its preview and empty
# folders under med/analysis/ sit beside sealed units with the board green — L15 reads med/handouts/ only.
mk_draft_home(){ # fixture-dir (person sztseal)
  local a="$1/patients/sztseal/med/analysis"
  mkdir -p "$a/drafts/patient/2026-10-05-next" "$a/drafts/scratch" "$a/previews"
  printf 'id: TAB-ZZZ-999B\ndate: 2026-10-05\nlang: pl\n\n# Szkic\n' > "$a/drafts/2026-10-05__handout-patient__next.md"
  printf 'draft pdf' > "$a/drafts/2026-10-05__handout-patient__next.draft.pdf"
  printf '<html></html>\n' > "$a/previews/2026-10-05__handout-patient__next.draft-1.html"
}
d="$(mk)"; mk_sealed "$d" patient; mk_sealed "$d" clinician; mk_draft_home "$d"
assert_pass "$d" "L15 green: sealed units, audiences independent, drafts and empty folders in the draft home"
# its twin: the same kind of empty folder under med/handouts/ reds, and the red names the draft home
d="$(mk)"; mk_sealed "$d" patient; mkdir -p "$d/patients/sztseal/med/handouts/patient/2026-10-05-next"
out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
if [ "$rc" -ne 0 ] && grep -q "\[phantom-encounter-dir\]" <<<"$out" && grep -qF "med/analysis/drafts/" <<<"$out"; then ok "(an empty folder in the handouts lane fires L15 and names the draft home)"
else miss "(an empty folder in the handouts lane: expected L15 [phantom-encounter-dir] and the draft-home pointer, rc=$rc)" "$out"; fi; rm -rf "$d"
# tools/handout_attest wiring: an inventoried legacy deliverable's BYTES change after the freeze
# (names still match — a names-only inventory would pass it); unchanged it stays queued, green
mk_legacy(){ # fixture-dir — flat md+sidecar and an archived pdf under synthetic patient sztown
  valid_profile "$1/patients/sztown/profile.md"
  mkdir -p "$1/patients/sztown/med/handouts/patient/archive"
  printf 'legacy pdf' > "$1/patients/sztown/med/handouts/patient/archive/2026-04-01__handout-patient__old.pdf"
  printf 'id: x\ndate: 2026-06-08\n\n# Karta\ntresc\n' > "$1/patients/sztown/med/handouts/patient/2026-06-08__handout-patient__flat.md"
  mk_pass_sidecar "$1/patients/sztown/med/handouts/patient/2026-06-08__handout-patient__flat.md"
}
d="$(mk)"; mk_legacy "$d"; mk_legacy_freeze "$d" sztown
printf 'EDITED after the freeze' > "$d/patients/sztown/med/handouts/patient/archive/2026-04-01__handout-patient__old.pdf"
assert_fail "$d" L15 "inventoried legacy deliverable's bytes changed after the freeze"
d="$(mk)"; mk_legacy "$d"; mk_legacy_freeze "$d" sztown
assert_pass "$d" "L15 queues INVENTORIED legacy flat+archive handouts green (deferred migration)"

# L13 / L15 without python3 (TABULARIUM_TEST_NO_PYTHON=1 hides it): a scaffolded person, documents or not,
# reds both, once each; an original in _shared/med alone reds L13 only; a person-free tree stays green.
np_run(){ out="$(TABULARIUM_TEST_NO_PYTHON=1 bash "$CHECK" "$1" 2>&1)"; rc=$?; chmod -R u+rwX "$1" 2>/dev/null; rm -rf "$1"; }
np_n(){ grep -c "^FAIL \[$1\] python3 not on PATH" <<<"$out"; }
d="$(mk)"; valid_profile "$d/patients/sztnopy/profile.md"; np_run "$d"
if [ "$rc" -ne 0 ] && [ "$(np_n L13)" = 1 ] && [ "$(np_n L15)" = 1 ]; then
  ok "(no python3: a scaffolded person reds L13 and L15, once each)"
else miss "(no python3, scaffolded person: rc=$rc L13=$(np_n L13) L15=$(np_n L15))" "$(tail -8 <<<"$out")"; fi
d="$(mk)"; mkdir -p "$d/_shared/med"; echo scan > "$d/_shared/med/2026-01-01__lab__x.pdf"; np_run "$d"
if [ "$rc" -ne 0 ] && [ "$(np_n L13)" = 1 ] && [ "$(np_n L15)" = 0 ]; then
  ok "(no python3: an original in _shared/med with no person folder reds L13, not L15)"
else miss "(no python3, _shared/med only: rc=$rc L13=$(np_n L13) L15=$(np_n L15))" "$(tail -8 <<<"$out")"; fi
d="$(mk)"; mkdir -p "$d/patients" "$d/_shared/med"; : > "$d/patients/README.md"; np_run "$d"
if [ "$rc" -eq 0 ]; then echo "CLEAN OK  (no python3: a person-free tree, roster and empty _shared/med, stays green)"; pass=$((pass+1))
else echo "CLEAN FAIL (no python3, person-free tree: rc=$rc)"; echo "$out" | sed 's/^/      /' | tail -8; fail=$((fail+1)); fi
