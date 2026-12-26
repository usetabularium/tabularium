# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - publish firewall (`publish-skeleton.sh`, on a synthetic registry the fixture writes): a planted
#   identity-class token ABORTs and the clean twin passes; a scan whose grep errors (rc≥2) aborts rather than
#   printing clean; the entrypoint is executable and the script carries only the `PII_REST` composition line.
#   The wider matrix runs only with `selftest.sh --export` (about a hundred synthetic exports, about a minute): the other
#   classes, consent marker, locale pin (an accented token under an inherited C locale), private-mode split,
#   deny-list belts, contract preflight, NOTICE and CITATION carve-outs, registry fail-closed arms, filename lane, binary and
#   symlink guards, inherited git env, the export commit's fixed identity, the hold, the release path (the
#   tag's refusals, tree and note, the append, no force, and the whole route from a tag to a stranger's green
#   first care session), the wrapped-brand lane (an accented pair included) and the eval-case classification. Run it before any export and after changing
#   the export script; CI runs it on the events its workflow selects (not on pull requests). The hold is bitten in all three directions: a dry build under
#   it still runs; a held `--push` with `REMOTE` aborts before any git call; `--push` without `REMOTE` refuses.
#   The `--push` bites run the fixture's copy of the publisher with the hold present, `REMOTE` a missing path
#   inside the fixture and network transport off for every git call; the held bite has a negative control (its
#   check made a no-op).

# publish-skeleton.sh — the release export gate, the ONLY firewall scan left running: a miss publishes
# patient data. Every case runs against a SYNTHETIC registry the fixture writes for itself (mode 0600, four
# opaque `zqx…` classes) named by the fixture's OWN checks/FIREWALL-REGISTRY — the real registry is never
# read, copied or pointed at. The REAL script is copied into a synthetic mini-repo and run there (its SRC
# resolves to dirname/.. = the temp root), so it firewalls the FIXTURE, never real data.
PUB="$ROOT/release/publish-skeleton.sh"
FW_ID="zqx1aa"; FW_CLIN="zqx3cc"; FW_BRAND="zqx4dd"; FW_CONSENT="zqx5ee"
# Synthetic accented clinical atom, used only to prove the publisher pins a UTF-8 locale. Under the
# inherited C locale BSD grep misses the uppercase token against the lowercase word-anchored atom.
FW_ACCENT="ŻÓŁĆ"; FW_ACCENT_ATOM="żółć"
# the wrapped-brand adjacency pairs the script's registry must carry (it aborts without them): ordinary
# words, plus a synthetic pair with Polish diacritics (the lane keeps accented letters as word letters)
FW_PAIR_L="alpha"; FW_PAIR_R="beta"; FW_APAIR_L="gęślą"; FW_APAIR_R="jaźń"
# under the pre-commit hook git exports GIT_INDEX_FILE (and an absolute GIT_DIR in a linked worktree), which
# would re-target the publisher's own `git init/add/commit` at the REAL repo: stripped for every run
pubrun(){ env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY bash "$@"; }
fw_regfile(){ printf '%s\n' "$1/checks/registry.sh"; }
# ALLOW-array reader: the array holds multi-entry lines and trailing comments, so read it as the shell does
# (one entry per line); rc=1 when the block cannot be parsed or parses empty. Entries are bare words.
allow_entries(){ # $1 = a publish-skeleton.sh path -> one ALLOW entry per line on stdout
  local _ae
  [ -f "$1" ] || return 1
  _ae="$(awk '/^ALLOW=\(/{f=1;next} f&&/^\)/{exit} f{sub(/#.*/,""); for(i=1;i<=NF;i++) print $i}' "$1")" || return 1
  [ -n "$_ae" ] || return 1
  printf '%s\n' "$_ae"; }
seed_publish_contract(){ # $1 = synthetic repo root; create every required ALLOW entry, patient-free
  local r="$1"
  mkdir -p "$r/.github/workflows" "$r/.github/ISSUE_TEMPLATE" "$r/checks/git-hooks" "$r/checks/topics" "$r/release" "$r/setup" "$r/adr" "$r/contributing" "$r/_templates" \
           "$r/tools/private-mode" "$r/tools/person_ownership" "$r/tools/handout_attest" "$r/tools/claude-hooks" \
           "$r/tools/interview_capture" "$r/tools/original_view" \
           "$r/tools/claude-skills/architect" "$r/tools/claude-skills/private" \
           "$r/tools/claude-skills/guard-admission" "$r/tools/claude-skills/update" \
           "$r/tools/claude-plugin/.claude-plugin" "$r/tools/claude-plugin/hooks" "$r/tools/claude-plugin/agents" \
           "$r/.claude-plugin" "$r/reference-library" "$r/_shared"
  printf 'synthetic contract file\n' > "$r/README.md"; printf 'synthetic contract file\n' > "$r/NOTICE.md"; printf 'synthetic contract file\n' > "$r/CONTRIBUTING.md"
  printf 'synthetic contract file\n' > "$r/CLAUDE.md"; printf 'synthetic contract file\n' > "$r/SETUP.md"
  printf 'synthetic contract file\n' > "$r/LICENSE"; printf 'synthetic contract file\n' > "$r/TRADEMARKS.md"; printf 'authors:\n  - given-names: Synthetic\n    family-names: Maintainer\n' > "$r/CITATION.cff"
  printf 'synthetic contract file\n' > "$r/AGENTS.md"; printf 'synthetic contract file\n' > "$r/.gitignore"
  printf '* text=auto eol=lf\n' > "$r/.gitattributes"
  printf 'synthetic contract file\n' > "$r/.github/workflows/skeleton-check.yml"
  printf 'synthetic contract file\n' > "$r/.github/ISSUE_TEMPLATE/report.md"
  printf 'synthetic contract file\n' > "$r/.github/readme-banner.svg"
  printf 'synthetic contract file\n' > "$r/checks/check.sh"; printf 'synthetic contract file\n' > "$r/checks/snapshot.sh"
  printf 'synthetic contract file\n' > "$r/setup/backup-tree.sh"; printf 'synthetic contract file\n' > "$r/checks/selftest.sh"
  mkdir -p "$r/checks/selftest"; printf 'synthetic directory sentinel\n' > "$r/checks/selftest/lib.sh"
  printf 'synthetic contract file\n' > "$r/checks/confirms.sh"; printf 'synthetic contract file\n' > "$r/checks/README.md"
  printf 'synthetic contract file\n' > "$r/reference-library/README.md"
  printf 'synthetic contract file\n' > "$r/setup/retire-worktree.sh"
  printf 'synthetic contract file\n' > "$r/checks/backup-offsite.sh"
  printf 'synthetic contract file\n' > "$r/checks/RECORD-SET"
  printf 'synthetic contract file\n' > "$r/checks/PYTHON-SUITES"
  printf 'synthetic contract file\n' > "$r/checks/install-instance.sh"
  printf 'synthetic contract file\n' > "$r/release/relay-scan.sh"
  printf 'synthetic contract file\n' > "$r/checks/config-paths.sh"
  printf 'synthetic contract file\n' > "$r/setup/reveal-private-id.sh"
  printf 'synthetic contract file\n' > "$r/setup/setup-mac.sh"
  printf 'synthetic contract file\n' > "$r/setup/adopt-release.sh"
  printf 'synthetic contract file\n' > "$r/setup/release-notice.sh"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/README.md"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/registry-read-guard.py"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/test_registry_guard.py"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/context-health.py"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/test_context_health.py"
  printf 'synthetic contract file\n' > "$r/tools/claude-hooks/release-notice.py"
  printf 'synthetic contract file\n' > "$r/tools/claude-skills/architect/SKILL.md"
  printf 'synthetic contract file\n' > "$r/tools/claude-skills/private/SKILL.md"
  printf 'synthetic contract file\n' > "$r/tools/claude-skills/guard-admission/SKILL.md"
  printf 'synthetic contract file\n' > "$r/tools/claude-skills/update/SKILL.md"
  printf 'synthetic contract file\n' > "$r/tools/claude-skills/README.md"
  local _pf
  for _pf in .claude-plugin/marketplace.json tools/claude-plugin/README.md tools/claude-plugin/essence.md \
             tools/claude-plugin/.claude-plugin/plugin.json tools/claude-plugin/hooks/hooks.json \
             tools/claude-plugin/hooks/essence.sh tools/claude-plugin/agents/fact-checker.md \
             tools/claude-plugin/test_claude_plugin.py; do
    printf 'synthetic contract file\n' > "$r/$_pf"
  done
  printf 'synthetic contract file\n' > "$r/_shared/README.md"
  printf 'synthetic directory sentinel\n' > "$r/checks/git-hooks/pre-commit"
  printf 'synthetic directory sentinel\n' > "$r/checks/topics/relay-and-export.md"
  printf 'synthetic directory sentinel\n' > "$r/adr/README.md"
  printf 'synthetic directory sentinel\n' > "$r/contributing/releases.md"
  printf 'synthetic directory sentinel\n' > "$r/_templates/README.md"
  printf 'synthetic directory sentinel\n' > "$r/tools/private-mode/README.md"
  printf 'synthetic directory sentinel\n' > "$r/tools/person_ownership/README.md"
  printf 'synthetic directory sentinel\n' > "$r/tools/handout_attest/README.md"
  printf 'synthetic directory sentinel\n' > "$r/tools/interview_capture/README.md"
  printf 'synthetic directory sentinel\n' > "$r/tools/original_view/README.md"
  # the behavioural suite is in the export contract too. The evals/cases entries are read back out of the
  # ALLOW array, not restated (a seeder with its own copy would drift the day a case is promoted); with none
  # parsed, the preflight aborts on a missing entry and every case here MISSes carrying that abort line.
  mkdir -p "$r/evals/profiles" "$r/evals/harness" "$r/evals/topics" "$r/evals/cases" "$r/evals/results"
  printf 'synthetic contract file\n' > "$r/evals/README.md"
  printf 'synthetic directory sentinel\n' > "$r/evals/profiles/eval-mode-addendum.md"
  printf 'synthetic directory sentinel\n' > "$r/evals/harness/README.md"
  printf 'synthetic directory sentinel\n' > "$r/evals/topics/how-a-run-works.md"
  local _cse _seeded=0
  for _cse in $(allow_entries "$PUB" | grep '^evals/cases/'); do
    mkdir -p "$r/$(dirname "$_cse")"
    printf 'synthetic case spec\n' > "$r/$_cse"; _seeded=$((_seeded+1))
  done
  if [ "$_seeded" -eq 0 ]; then
    echo "seed_publish_contract: no evals/cases entry parsed out of the ALLOW array" >&2
  fi
  # a local run ledger: deny-listed and not an ALLOW entry, so it must never reach the export
  printf '{"synthetic":"run ledger row"}\n' > "$r/evals/results/ledger.jsonl"
  cp "$PUB" "$r/release/publish-skeleton.sh"
  # the SYNTHETIC registry + the config naming it. Owner-only (the sourcing block refuses a group/world-
  # readable one); neither file is an ALLOW entry, so neither reaches the export the firewall scans.
  {
    echo '# SYNTHETIC export-gate registry (selftest) — no real token anywhere.'
    echo "PII_IDENTITY='$FW_ID'"
    printf "PII_CLINICAL='%s|%s%s%s'\n" "$FW_CLIN" '\b' "$FW_ACCENT_ATOM" '\b'
    echo "PII_BRAND='$FW_BRAND'"
    echo "PII_CONSENT='$FW_CONSENT'"
    echo "BRAND_ADJ_PAIRS='$FW_PAIR_L $FW_PAIR_R|$FW_APAIR_L $FW_APAIR_R'"
  } > "$r/checks/registry.sh"
  chmod 600 "$r/checks/registry.sh"
  printf '%s\n' "$r/checks/registry.sh" > "$r/checks/FIREWALL-REGISTRY"
  return 0
}
mk_pubrepo(){ # $1 = token to plant in README.md ("" = none); $2 (optional) = token to plant in
  #             NOTICE.md (the identity-class carve-out file) -> synthetic repo
  local d; d="$(mktemp -d)"
  seed_publish_contract "$d"
  if [ -n "$1" ]; then printf 'synthetic skeleton readme — %s\n' "$1" > "$d/README.md"
  else               printf 'synthetic skeleton readme — nothing sensitive\n' > "$d/README.md"; fi
  if [ -n "${2:-}" ]; then printf 'preview note — © 2026 %s. All rights reserved.\n' "$2" > "$d/NOTICE.md"
  else printf 'synthetic preview note\n' > "$d/NOTICE.md"; fi
  echo "$d"; }
# a release build reads a tag, so its fixture is a real source repository: everything planted so far is
# committed, and the tag annotated on it (ADR-0066). No git call inherits the hook environment or a global hook.
# pub_git is the only way in: `git -C ""` means the current directory, so a fixture that failed to build would
# put these commits, tags and config on the real repository.
pub_git(){ # $1 = fixture, an absolute path that is not this repository · rest = git arguments
  local _f="${1:-}"; shift
  case "$_f" in
    "$ROOT"|"$ROOT"/*) echo "pub_git: refusing git on this repository" >&2; return 97 ;;
    /*) [ -d "$_f" ] || { echo "pub_git: no fixture at $_f" >&2; return 97; } ;;
    *) echo "pub_git: refusing git on '${_f:-<empty>}': not a fixture path" >&2; return 97 ;;
  esac
  inst_git -C "$_f" "$@"; }
# Once pub_tag has given a fixture its origin (a bare repository inside it), commits reach origin's main and
# tags reach origin, as a release is pushed before it is exported.
pub_has_origin(){ pub_git "$1" remote get-url origin >/dev/null 2>&1; }
pub_commit(){ # $1 = fixture · $2 = subject
  pub_git "$1" add -A; pub_git "$1" commit -q -m "$2" || return 1
  ! pub_has_origin "$1" || pub_git "$1" push -q origin HEAD:refs/heads/main; }
pub_annotate(){ # $1 = fixture · $2 = tag · $3 = its note
  pub_git "$1" tag -a "$2" -m "$3" || return 1
  ! pub_has_origin "$1" || pub_git "$1" push -q origin "refs/tags/$2"; }
pub_tag(){ # $1 = fixture · $2 = tag (default v1.0.0) · $3 = its note
  pub_git "$1" init -q || return 97; pub_git "$1" symbolic-ref HEAD refs/heads/main
  pub_git "$1" config user.email t@t.test; pub_git "$1" config user.name tester
  pub_git "$1" config commit.gpgsign false; pub_git "$1" config tag.gpgSign false; pub_git "$1" config tag.forceSignAnnotated false
  pub_git "$1" config core.hooksPath "$1/.git/hooks"
  printf '/export/\n/public.git/\n/.gitshim/\n/.origin.git/\n' >> "$1/.git/info/exclude"
  inst_git init -q --bare "$1/.origin.git" && pub_git "$1" remote add origin "$1/.origin.git" || return 97
  pub_commit "$1" "synthetic source history"; pub_annotate "$1" "${2:-v1.0.0}" "${3:-synthetic note}"; }
# PUBLISH_DEST pins the export INSIDE the fixture so the single `rm -rf "$d"` reaps it (the clean path
# deliberately keeps its build for inspection)
assert_firewall_abort(){ # $1=label $2=token
  local d out rc; d="$(mk_pubrepo "$2")"
  out="$(PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -qi 'PII tokens found' <<<"$out"; then P=FIRE ok "($1): firewall aborted on the planted token"
  else P=FIRE miss "($1): expected an abort, rc=$rc" "$out"; fi; rm -rf "$d"; }
assert_firewall_clean(){ # $1=label; $2 (optional) = token planted in NOTICE.md (carve-out cases)
  local d out; d="$(mk_pubrepo "" "${2:-}")"
  # later git steps may exit on a bare host; assert ONLY on the firewall verdict, printed before any git op
  out="$(PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)" || true
  if grep -qi 'firewall: clean' <<<"$out" && ! grep -qi 'PII tokens found' <<<"$out"; then P=FIRE ok "($1): firewall passed a clean tree (no false positive)"
  else P=FIRE miss "($1): firewall did not report clean" "$out"; fi; rm -rf "$d"; }
if [ -f "$PUB" ]; then
  # the documented entrypoint is executable (the EPX lint cannot see it: its README line is indented)
  if [ -x "$PUB" ]; then P=FIRE ok "(the documented export entrypoint is executable)"
  else P=FIRE miss "(the documented export entrypoint is not executable)"; fi
  # the A1 read-guard classes an in-tree script as a legacy registry the moment it carries a `PII_*=` line
  # other than the PII_REST composition; a class line re-entering this tracked, shipped file would leak
  _wb_pii="$(grep -cE '^[[:space:]]*PII_[A-Z_]+=' "$PUB" || true)"
  _wb_rest="$(grep -cE '^[[:space:]]*PII_REST=' "$PUB" || true)"
  if [ "$_wb_pii" = "1" ] && [ "$_wb_rest" = "1" ]; then P=FIRE ok "(export script carries exactly one PII_* line, the PII_REST composition — the read-guard's legacy-registry rule stays off)"
  else P=FIRE miss "(export script PII_* lines=$_wb_pii of which PII_REST=$_wb_rest; expected 1 and 1)"; fi
  # test: an identity-class token in a shipped file aborts the export. Control: the clean twin passes.
  assert_firewall_abort "identity-class token caught" "$FW_ID"
  assert_firewall_clean "clean export passes the firewall"
  # extra: a scan whose grep ERRORS (rc>=2) must abort loudly, never print "firewall: clean" with a class
  # unscanned (the old `|| true` swallow was fail-OPEN at the highest-stakes gate). Trigger: the pattern line
  # is sed-replaced with an unbalanced '(' — an invalid ERE that exits rc=2 on BOTH BSD and GNU grep.
  d="$(mk_pubrepo "")"
  sed 's|^PII_REST=.*|PII_REST="("|' "$d/release/publish-skeleton.sh" > "$d/checks/.fwtmp" && mv "$d/checks/.fwtmp" "$d/release/publish-skeleton.sh"
  out="$(PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -qi 'firewall scan errored' <<<"$out" && ! grep -qi 'firewall: clean' <<<"$out" && ! grep -qi 'PII tokens found' <<<"$out"; then P=FIRE ok "(rest-scan grep error fails closed (rc>=2)): scan error aborted the export (fail closed)"
  else P=FIRE miss "(rest-scan grep error fails closed (rc>=2)): expected a loud scan-error abort, rc=$rc" "$out"; fi; rm -rf "$d"

  # --- THE WIDER MATRIX (opt-in: --export) ----------------------------------------------------------
  if [ "$EXPORT_MATRIX" -eq 1 ]; then
    . "$ST_PARTS/export-matrix.sh"
  fi
elif [ "$EXPORT_MATRIX" -eq 1 ]; then
  P=FIRE miss "(--export asked for the export gate matrix, but publish-skeleton.sh is not present)"
else
  skip export-gate "publish-skeleton.sh not present — the export gate cannot be bitten here"
fi
