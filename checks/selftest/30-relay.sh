# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - CARE→DEV relay scan (`relay-scan.sh`): a planted token of the identity class reds with a locator only
#   and its text absent from the output, abstract prose scans clean and states its coverage; a kept-details
#   line of any class reds, clinical, brand and consent tokens scan clean, and a fifth or renamed registry class blinds; no registry exits 2; a ledger newer than the registry makes the scan name the registry's last-change date from its mtime —
#   no path, handle or token — and with no filing since it prints no reminder.

# relay-scan.sh — the CARE→DEV relay gate: incidents cross as abstract prose, and this proves the prose carries
# no personal detail — identity and the private-mode lines (ADR-0072). Everything runs against a SYNTHETIC registry the fixture writes for
# itself (mode 0600, opaque `zqx…` tokens — never an ordinary word, which could collide with a live class)
# through the fixture's OWN checks/FIREWALL-REGISTRY; the real registry is never read, copied or pointed at.
RSCAN="$ROOT/release/relay-scan.sh"
if [ ! -x "$RSCAN" ]; then
  miss "(relay: release/relay-scan.sh is missing or not executable)"
else
  # a fixture: its own 0600 registry, its own config naming it, the private-mode identifier's own file (a
  # fifth class) and its own copy of the scanner (the config resolves from the checks/ beside $0's directory)
  rs_mk(){ local d; d="$(mktemp -d)"; mkdir -p "$d/checks" "$d/release"
    {
      echo '# SYNTHETIC relay-scan registry (selftest) — no real token anywhere.'
      echo "PII_IDENTITY='zqx1aa'"
      echo "PII_CLINICAL='zqx3cc'"
      echo "PII_BRAND='zqx4dd'"
      echo "PII_CONSENT='zqx5ee'"
    } > "$d/checks/registry.sh"
    chmod 600 "$d/checks/registry.sh"
    printf '%s\n' "$d/checks/registry.sh" > "$d/checks/FIREWALL-REGISTRY"
    printf "PII_PRIVATE_MODE_ID='zqx9zz'\n" > "$d/checks/private-mode-id.sh"
    chmod 600 "$d/checks/private-mode-id.sh"
    printf '%s\n' "$d/checks/private-mode-id.sh" > "$d/checks/PRIVATE-MODE-ID"
    cp "$RSCAN" "$d/release/relay-scan.sh"; chmod +x "$d/release/relay-scan.sh"; cp "$ROOT/checks/config-paths.sh" "$d/checks/"
    printf '%s\n' "$d"; }
  rs_reg(){ printf '%s\n' "$1/checks/registry.sh"; }
  # rs_bite label rc text… — scan the fixture in $d, judge one bite, remove $d. It passes when the scan exits rc,
  # each text begins an output line ("=text": is a whole line, as a locator is; "!text": appears nowhere), and no
  # synthetic token is printed anywhere: a scan that echoed a match would be the leak it exists to stop. Against the clean-prose control,
  # each bite's fixture differs by one change, so an exit-2 bite needs only the BLINDED token, not its reason.
  rs_bite(){ local label="$1" want="$2" t bad="" out rc; shift 2
    out="$(bash "$d/release/relay-scan.sh" "$d/relay.md" 2>&1)"; rc=$?
    [ "$rc" -eq "$want" ] || bad="$bad rc=$rc"
    for t in "$@"; do
      case "$t" in
        '!'*) ! grep -qF -- "${t#!}" <<<"$out" || bad="$bad printed:${t#!}" ;;
        '='*) grep -qxF -- "${t#=}" <<<"$out" || bad="$bad no-line:${t#=}" ;;
        *) awk -v p="$t" 'index($0, p) == 1 { f = 1 } END { exit !f }' <<<"$out" || bad="$bad no-line:$t" ;;
      esac
    done
    ! grep -qE 'zqx[0-9][a-z]{2}' <<<"$out" || bad="$bad token-printed"
    if [ -z "$bad" ]; then ok "(relay: $label)"; else miss "(relay: $label —$bad)" "$out"; fi
    rm -rf "$d"; }
  rs_blind='relay-scan: BLINDED (fail closed)'

  # test: a planted token reds with the right class and a file:line locator
  d="$(rs_mk)"; printf 'first line is clean\nsecond line carries zqx1aa inline\nthird line is clean\n' > "$d/relay.md"
  rs_bite "a planted PII_IDENTITY token reds with a locator only (token text withheld)" 1 "=PII_IDENTITY $d/relay.md:2"
  # control: abstract prose scans clean and says what it covered
  d="$(rs_mk)"; printf 'A guard self-skipped where the untracked script is absent.\nWrite it up abstractly.\n' > "$d/relay.md"
  rs_bite "abstract prose scans clean and says what it covered" 0 'relay-scan: clean (1 files, 2 classes)'
  # scope (ADR-0072): tokens of the clinical, brand
  # and consent classes — words that on their own fit anybody — scan clean; a kept-details line of any
  # other class still reds; and a fifth or renamed registry class blinds the scan until it is ruled in or out
  d="$(rs_mk)"; printf "PII_PRIVATE_CASEREF='zqx7qq'\n" >> "$d/checks/private-mode-id.sh"; printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "a kept-details line of an unknown class, the retired case-reference one included, blinds the scan (exit 2)" 2 "$rs_blind"
  d="$(rs_mk)"; printf 'zqx3cc\nzqx4dd\nzqx5ee\n' > "$d/relay.md"
  rs_bite "clinical, brand and consent tokens are not matched at the relay" 0 'relay-scan: clean'
  d="$(rs_mk)"; printf "PII_PRIVATE_BRAND='zqx8yy'\n" >> "$d/checks/private-mode-id.sh"; printf 'a v2 detail zqx8yy\n' > "$d/relay.md"
  rs_bite "a kept-details line reds whatever its class" 1 "=PII_PRIVATE_BRAND $d/relay.md:1" 'relay-scan: 1 hit(s) in 1 file(s), 3 classes'
  d="$(rs_mk)"; printf "PII_EXTRA='zqx6ff'\n" >> "$(rs_reg "$d")"; printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "a fifth registry class blinds the scan (exit 2)" 2 "$rs_blind"
  d="$(rs_mk)"; printf "PII_EXTRA_V2='zqx6ff'\n" >> "$(rs_reg "$d")"; printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "an unknown class whose name carries a digit blinds the scan (exit 2)" 2 "$rs_blind"
  d="$(rs_mk)"; sed -i.bak 's/^PII_CONSENT=/PII_EXTRA=/' "$(rs_reg "$d")"; rm -f "$(rs_reg "$d").bak"; printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "a renamed class (four lines, one unknown) blinds the scan (exit 2)" 2 "$rs_blind"
  # extra: a scan that cannot load its registry exits 2, never reads clean
  d="$(rs_mk)"; rm -f "$d/checks/FIREWALL-REGISTRY" "$(rs_reg "$d")"; printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "no registry at all (exit 2)" 2 "$rs_blind"
  # extra: registry upkeep (ADR-0013 point 5). A ledger NEWER than the registry file makes the
  # scan name the registry's last-change date — from its mtime, set to a past day so a printed run date would
  # MISS — and say it cannot see tokens added since; the scan still ends clean (a notice, never a refusal),
  # with no path, handle or class value.
  d="$(rs_mk)"; mkdir -p "$d/patients/hdl7q/med"; : > "$d/patients/hdl7q/med/MANIFEST"
  touch -t 199912311200 "$(rs_reg "$d")"; touch -t 200001011200 "$d/patients/hdl7q/med/MANIFEST"
  printf 'abstract prose\n' > "$d/relay.md"
  rs_bite "a ledger newer than the registry names the registry's last-change date (mtime only, no path, handle or token)" 0 \
    'relay-scan: documents were filed after the token registry last changed (1999-12-31) — this scan cannot see tokens added since' 'relay-scan: clean' "!$d" '!hdl7q'
  # its control: silent when there is nothing to do — no patients/ at all; the registry newer than every
  # ledger; a symlinked ledger, however new its target, never counts
  rs_silent(){ # dir -> 0 when the scan ends clean AND prints no filed-since reminder
    local o r; o="$(bash "$1/release/relay-scan.sh" "$1/relay.md" 2>&1)"; r=$?
    [ "$r" -eq 0 ] && grep -qF 'relay-scan: clean (1 files, 2 classes)' <<<"$o" && ! grep -qF 'documents were filed' <<<"$o"; }
  rs_q=""
  d="$(rs_mk)"; printf 'abstract prose\n' > "$d/relay.md"
  rs_silent "$d" || rs_q="$rs_q no-patients"; rm -rf "$d"
  d="$(rs_mk)"; printf 'abstract prose\n' > "$d/relay.md"; mkdir -p "$d/patients/hdl7q/med" "$d/patients/hdl8r/med"
  : > "$d/patients/hdl7q/med/MANIFEST"; : > "$d/patients/hdl8r/med/MANIFEST"
  touch -t 199912311200 "$d/patients/hdl7q/med/MANIFEST" "$d/patients/hdl8r/med/MANIFEST"; touch -t 200001011200 "$(rs_reg "$d")"
  rs_silent "$d" || rs_q="$rs_q registry-newer"; rm -rf "$d"
  d="$(rs_mk)"; printf 'abstract prose\n' > "$d/relay.md"; mkdir -p "$d/patients/hdl7q/med"
  : > "$d/newer.txt"; ln -s "$d/newer.txt" "$d/patients/hdl7q/med/MANIFEST"
  touch -t 199912311200 "$(rs_reg "$d")"; touch -t 200001011200 "$d/newer.txt"
  rs_silent "$d" || rs_q="$rs_q symlinked-ledger"; rm -rf "$d"
  if [ -z "$rs_q" ]; then ok "(relay: with no filing since (no patients/, registry newer than every ledger, a symlinked ledger) the scan prints no reminder and ends clean)"
  else miss "(relay: the filed-since reminder fired with nothing to do ($rs_q))"; fi
fi
