# Sourced by checks/selftest.sh, in its shell (never run on its own).
# skip id reason — EVERY self-skip in this suite goes through here: one greppable line, and the id
# joins SKIPPED for the closing summary and the --expect-skips comparison. Ids are lower-case words and dashes.
SKIPPED=""
skip(){ echo "SKIP  [$1] (LOUD): $2"; SKIPPED="$SKIPPED $1"; }
# skip_unexpected skipped expected -> the skipped ids absent from the expected set, each with a leading space
skip_unexpected(){ local s e hit out=""
  for s in $1; do hit=0; for e in $2; do [ "$s" = "$e" ] && hit=1; done; [ "$hit" -eq 1 ] || out="$out $s"; done
  printf '%s' "$out"; }
# ok "(label)" · miss "(label)" [shown] — the shared pass-or-miss report: the text prints as given, parentheses
# included, in the BITE column unless P names another (`P=FIRE ok …`); a miss indents what it is shown under it.
ok(){ echo "${P:-BITE}  OK  $1"; pass=$((pass+1)); }
miss(){ echo "${P:-BITE}  MISS $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/      /'; fail=$((fail+1)); }

# mk — a MINIMAL SYNTHETIC fixture (ADR-0038): what the L0 precondition needs to RUN (CLAUDE.md plus a
# checks/ directory). Every case builds its own synthetic patients/.
mk(){ local d; d="$(mktemp -d)"
  : > "$d/CLAUDE.md"; mkdir -p "$d/checks"
  echo "$d"; }

# write a VALID profile (passes the FULL L1 lint — all headers, ≥25 lines, no trailing table row)
# for a synthetic patient. Used by most cases AND the HOOK cases (where a green tree must commit).
valid_profile(){ # path
  mkdir -p "$(dirname "$1")"
  cat > "$1" <<'EOF'
# Profile — Example
_synthetic fixture; no real person._

## Active conditions
| Condition (PL) | Status | Evidence |
|---|---|---|
| example one (przyklad jeden) | stable | analysis |
| example two (przyklad dwa) | watch | analysis |

## Current status
Synthetic record used only by the bite-tests. Nothing here is real.
Two example conditions, both stable enough for this fixture.
This profile exists solely to give check.sh a fully-valid tree to pass,
so the HOOK bite-tests can prove a green commit is allowed through.

## Next steps
- Planned: nothing (fixture).
- Recommended: nothing (fixture).

## Notes
- No medications, sources, or handouts: this fixture only needs to clear L1.
- Padded past the L1 minimum-length floor on purpose.
- One more padding line, so the floor holds with a margin.

## Change log
- created (synthetic fixture for checks/selftest.sh)
- padded to clear the L1 min-length floor
EOF
}

sha_file(){ if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1; else sha256sum "$1" | cut -d' ' -f1; fi; }

# a FRESH PASS/0 fact-check sidecar for a handout — the file the renderer's seal gate demands and L15 binds
mk_pass_sidecar(){ # handout-path
  printf 'handout_sha256: %s\nverdict: PASS\nmust_fix_open: 0\n\n# Fact-check ledger\n- ok\n' "$(sha_file "$1")" > "${1%.md}.factcheck.md"
}

# L15: flat handout files need a .legacy-frozen inventory (the real freeze-legacy CLI) or L15 reds them
mk_legacy_freeze(){ # fixture-dir handle
  ( cd "$ROOT" && python3 -m tools.handout_attest --root "$1" freeze-legacy "$2" >/dev/null )
}

# L13: evidence under med/sources needs an ownership MANIFEST or L13 reds it. mk_ownership writes each
# person's first ledger (`init`, in handle order) wherever a med/sources folder exists; mk_append adds a
# later source through the append writer. The verifier package loads from $ROOT (this repo), not the fixture.
mk_ownership(){ # fixture-dir
  local p
  for p in "$1"/patients/*/; do
    [ -d "$p/med/sources" ] || continue
    PYTHONPATH="$ROOT" python3 -m tools.person_ownership --root "$1" init "$(basename "$p")" >/dev/null 2>&1
  done
}
mk_append(){ # fixture-dir handle relpath
  PYTHONPATH="$ROOT" python3 -m tools.person_ownership --root "$1" append "$2" add --relpath "$3" >/dev/null 2>&1
}

assert_fail(){ # dir tag label
  local d="$1" tag="$2" label="$3" out rc
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q "\[$tag\]" <<<"$out"; then ok "($label): $tag fired"
  else miss "($label): expected $tag, rc=$rc" "$out"; fi; chmod -R u+rwX "$d" 2>/dev/null; rm -rf "$d"; }   # permissions back first: some bites chmod 000

# assert_warn dir tag want avoid label — a warning-only guard (L4, L6): the board stays GREEN (rc 0), prints
# `WARN [tag]` with `want` and never `avoid` (fixed strings; empty = no check), and no `FAIL [tag]`.
assert_warn(){
  local d="$1" tag="$2" want="$3" avoid="$4" label="$5" out rc
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q "^WARN \[$tag\]" <<<"$out" && ! grep -q "^FAIL \[$tag\]" <<<"$out" \
     && { [ -z "$want" ] || grep -qF -- "$want" <<<"$out"; } \
     && { [ -z "$avoid" ] || ! grep -qF -- "$avoid" <<<"$out"; }; then ok "($label): WARN $tag, board green"
  else miss "($label): expected rc=0 and WARN $tag with '$want' and without '$avoid', rc=$rc" "$out"; fi; rm -rf "$d"; }

# assert_quiet dir tag label — the control twin of a warning-only guard: rc 0 and neither `WARN [tag]` nor `FAIL [tag]`.
assert_quiet(){
  local d="$1" tag="$2" label="$3" out rc
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && ! grep -qE "(WARN|FAIL) \[$tag\]" <<<"$out"; then ok "($label): $tag quiet"
  else miss "($label): expected rc=0 and no WARN/FAIL $tag, rc=$rc" "$out"; fi; rm -rf "$d"; }

LOC_PRIV='<locator withheld: private-mode person>'
pm_mark(){ printf -- '- Private mode (synthetic): the designated identifier is ⟨never-API⟩.\n' >> "$1"; }

assert_pass(){ # dir label
  local d="$1" label="$2" out rc
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ]; then echo "CLEAN OK  ($label)"; pass=$((pass+1))
  else echo "CLEAN FAIL ($label): rc=$rc"; echo "$out" | sed 's/^/      /'; fail=$((fail+1)); fi; rm -rf "$d"; }

# confirms.sh queue monitor: assert its exit code (0 = nothing overdue or malformed, 1 = something is,
# 2 = setup error or an incomplete scan) and, optionally, a fixed string the output must carry (want)
# and one it must not (avoid). The fixtures hold only the injected tag, so the result depends on nothing
# else and not on the wall clock. Permissions are restored before the reap (some bites chmod 000).
assert_confirms(){ # dir expected_rc label [want] [avoid]
  local d="$1" exp="$2" label="$3" want="${4:-}" avoid="${5:-}" out rc
  out="$(bash "$CONFIRMS" "$d" 2>&1)"; rc=$?
  if [ "$rc" -eq "$exp" ] && { [ -z "$want" ] || grep -qF -- "$want" <<<"$out"; } \
     && { [ -z "$avoid" ] || ! grep -qF -- "$avoid" <<<"$out"; }; then
    echo "CONF  OK  ($label): rc=$rc"; pass=$((pass+1))
  else echo "CONF  FAIL ($label): expected rc=$exp${want:+ with '$want'}${avoid:+ without '$avoid'}, got rc=$rc"; echo "$out" | sed 's/^/      /'; fail=$((fail+1)); fi
  chmod -R u+rwX "$d" 2>/dev/null; rm -rf "$d"; }

nogit(){ env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY "$@"; }
inst_git(){ nogit git "$@"; }
# a fixture's own git: a fixed identity, no signing, no detached-HEAD advice
fx_git(){ inst_git -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false \
  -c tag.gpgsign=false -c advice.detachedHead=false "$@"; }

# 0. the real repo is clean — asserted against the LIVE tree (no copy): the one case that sees the real
# canonical docs, reference library and instance shape. Inline, never via assert_pass (which reaps its dir).
if out="$(bash "$CHECK" "$ROOT" 2>&1)"; then echo "CLEAN OK  (unmodified repo)"; pass=$((pass+1))
else echo "CLEAN FAIL (unmodified repo)"; echo "$out" | sed 's/^/      /'; fail=$((fail+1)); fi
# a guard that skipped itself on the live tree (it prints `SKIP (LOUD)`, linted below) is a self-skip of this run
while IFS= read -r st_line; do
  case "$st_line" in
    *'SKIP (LOUD)'*) st_g="${st_line%% *}"; case "$st_g" in L[0-9]*) ;; *) st_g=unnamed ;; esac
      skip "board-$st_g" "the live board: ${st_line#*SKIP (LOUD): }" ;;
  esac
done <<EOF
$out
EOF
