# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - git hooks: `pre-commit` blocks a red tree and commits a green one; `commit-msg` blocks an override not
#   named in the message and allows it named; `pre-merge-commit` blocks a red auto-committed merge and passes a
#   green one; `pre-push` blocks a tree marked `dev` that holds records and allows a record-free one; on one
#   fixture, an unknown marker reds guard L20 and blocks the push, the `dev` twin passing both.

# git environment — the strip at this file's entry is what keeps a hook's GIT_DIR out of every fixture.
# Test: that line, read from this file, then the first git calls of a fixture as mk_hookrepo makes them, with
# GIT_DIR and GIT_INDEX_FILE aimed at a DECOY repository: the decoy's config stays byte-identical and the fixture is
# a repository of its own. Control: the same calls without the strip write into the decoy, so the inherited
# variable really redirects `git -C` here and the test is not vacuous. Never a hook case: no commit, no hook runs.
if command -v git >/dev/null 2>&1; then
  ge_line="$(grep -m1 '^unset GIT_DIR ' "$ROOT/checks/selftest.sh")"
  ge_run(){ # $1 = code run first ('' = none) -> "<decoy untouched: yes|no> <fixture has .git: yes|no>"
    local base same own; base="$(mktemp -d)"
    git init -q "$base/decoy" >/dev/null 2>&1; cp "$base/decoy/.git/config" "$base/config.orig"; mkdir "$base/fx"
    ( export GIT_DIR="$base/decoy/.git" GIT_INDEX_FILE="$base/decoy/.git/index"; eval "$1"
      git -C "$base/fx" init -q; git -C "$base/fx" config user.name tester
      git -C "$base/fx" config core.hooksPath "$base/fx/.git/hooks"
      : > "$base/fx/staged"; git -C "$base/fx" add staged ) >/dev/null 2>&1
    # untouched = its config byte-identical AND no index written (the fresh decoy has none; GIT_INDEX_FILE would make one)
    cmp -s "$base/decoy/.git/config" "$base/config.orig" && [ ! -e "$base/decoy/.git/index" ] && same=yes || same=no
    [ -d "$base/fx/.git" ] && own=yes || own=no
    rm -rf "$base"; echo "$same $own"; }
  ge_with="$([ -n "$ge_line" ] && ge_run "$ge_line")"; ge_without="$(ge_run '')"
  if [ -n "$ge_line" ] && [ "$ge_with" = "yes yes" ]; then ok "(git env: after the entry strip, a hook's GIT_DIR aimed at a decoy never reaches a fixture's git -C)"
  else miss "(git env: entry strip line ${ge_line:+found}${ge_line:-NOT found}; decoy identical / fixture own repo = ${ge_with:-not run})"; fi
  if [ "$ge_without" = "no no" ]; then ok "(git env control: without the strip the same calls write into the decoy)"
  else miss "(git env control: without the strip the decoy was not reached — '$ge_without'; the test proves nothing)"; fi
else
  skip git-env "git absent — the inherited-git-environment bite was NOT run"
fi

# Git hooks (ADR-0022): pre-commit blocks a red tree and allows a green one; commit-msg holds the audit half of
# the two-factor override; pre-merge-commit gates the auto-committed merge git routes past pre-commit; pre-push
# is instance-aware (ADR-0050). Built on MINIMAL SYNTHETIC git repos (no real patient data).
if command -v git >/dev/null 2>&1; then
  PRE="$ROOT/checks/git-hooks/pre-commit"; CMSG="$ROOT/checks/git-hooks/commit-msg"

  mk_hookrepo(){ # -> path to a fresh minimal repo (VALID profile, real check.sh, hooks installed)
    local d; d="$(mktemp -d)"
    git -C "$d" init -q
    git -C "$d" config user.email t@t.test; git -C "$d" config user.name tester
    git -C "$d" config commit.gpgsign false                 # don't trip a globally-enabled signer
    git -C "$d" config core.hooksPath "$d/.git/hooks"        # force per-repo hooks (ignore any global hooksPath)
    mkdir -p "$d/checks"
    : > "$d/CLAUDE.md"
    cp "$ROOT/checks/check.sh" "$d/checks/check.sh"
    printf '#!/bin/sh\nexit 0\n' > "$d/checks/selftest.sh"
    chmod +x "$d/checks/selftest.sh"
    # the copied check.sh loads its L13/L15 verifier packages from ITS OWN root, so the fixture carries them
    mkdir -p "$d/tools/person_ownership" "$d/tools/handout_attest"
    cp "$ROOT/tools/__init__.py" "$d/tools/__init__.py" 2>/dev/null || :
    cp "$ROOT/tools/person_ownership/"*.py "$d/tools/person_ownership/"
    cp "$ROOT/tools/handout_attest/"*.py "$d/tools/handout_attest/"
    mkdir -p "$d/_templates/handout-assets"
    printf 'synthetic renderer baseline\n' > "$d/_templates/handout-assets/render_handout.py"
    cp "$PRE"  "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
    cp "$CMSG" "$d/.git/hooks/commit-msg"; chmod +x "$d/.git/hooks/commit-msg"
    valid_profile "$d/patients/szthook/profile.md"
    echo "$d"
  }
  break_profile(){ printf '# Profile — t\n## Active conditions\n| a | b |\n|---|---|\n| x | y |\n' > "$1/patients/szthook/profile.md"; }
  try_commit(){ # dir msg [VAR=val] -> returns git commit rc (0 = committed)
    local d="$1" msg="$2" envassign="${3:-}"
    git -C "$d" add -A >/dev/null 2>&1
    env $envassign git -C "$d" commit -q -m "$msg" >/dev/null 2>&1
  }
  hook_assert(){ # label expected(ok|block) actual_rc
    if   [ "$2" = ok    ] && [ "$3" -eq 0 ]; then P=HOOK ok "($1)"
    elif [ "$2" = block ] && [ "$3" -ne 0 ]; then P=HOOK ok "($1)"
    else P=HOOK miss "($1): expected $2, commit rc=$3"; fi; }

  # pre-commit: a red tree (the truncated profile, the L1 incident) is BLOCKED; a green tree commits
  d="$(mk_hookrepo)"; break_profile "$d"; try_commit "$d" "broken tree"; hook_assert "red tree blocked" block $?; rm -rf "$d"
  d="$(mk_hookrepo)"; try_commit "$d" "valid synthetic tree"; hook_assert "green tree commits" ok $?; rm -rf "$d"
  # commit-msg: the override engaged but NOT named in the message is BLOCKED; named, it is allowed
  d="$(mk_hookrepo)"; break_profile "$d"; try_commit "$d" "quick fix" "TABULARIUM_SKIP_GUARD=1"; hook_assert "override unnamed in msg -> blocked" block $?; rm -rf "$d"
  d="$(mk_hookrepo)"; break_profile "$d"; try_commit "$d" "emergency: TABULARIUM_SKIP_GUARD - reason" "TABULARIUM_SKIP_GUARD=1"; hook_assert "override named in msg -> allowed" ok $?; rm -rf "$d"

  # pre-merge-commit: git runs it, never pre-commit, for an auto-committed merge — a red lane once landed on
  # main through `git merge --no-ff` with check.sh never executed. Green baseline, a side branch committed
  # --no-verify, merged back.
  PMC="$ROOT/checks/git-hooks/pre-merge-commit"
  mk_mergerepo(){ # $1 = side kind (red|green) -> repo on its base branch with branch `side` ready to merge
    local d; d="$(mk_hookrepo)"
    git -C "$d" add -A >/dev/null 2>&1
    git -C "$d" commit -q --no-verify -m "fixture baseline" >/dev/null 2>&1
    git -C "$d" checkout -q -b side >/dev/null 2>&1
    if [ "$1" = red ]; then break_profile "$d"; else printf 'benign lane file\n' > "$d/lane.txt"; fi
    git -C "$d" add -A >/dev/null 2>&1
    git -C "$d" commit -q --no-verify -m "side work" >/dev/null 2>&1
    git -C "$d" checkout -q - >/dev/null 2>&1
    echo "$d"
  }
  try_merge(){ git -C "$1" merge -q --no-ff -m "merge side" side >/dev/null 2>&1; }
  d="$(mk_mergerepo red)"; cp "$PMC" "$d/.git/hooks/pre-merge-commit"; chmod +x "$d/.git/hooks/pre-merge-commit"
  try_merge "$d"; hook_assert "auto-committed red merge blocked by pre-merge-commit" block $?; rm -rf "$d"
  d="$(mk_mergerepo green)"; cp "$PMC" "$d/.git/hooks/pre-merge-commit"; chmod +x "$d/.git/hooks/pre-merge-commit"
  try_merge "$d"; hook_assert "auto-committed green merge allowed through pre-merge-commit" ok $?; rm -rf "$d"

  # pre-push: ADR-0017's unconditional block became "DEV and record-free". The marker alone never authorises —
  # the hook re-derives the observable exactly as L20 does — so a tree marked `dev` with records on disk is the
  # case that fails the moment the observable check is removed. Fixtures push FOR REAL into a local bare
  # origin, so they exercise git's own hook invocation. Every git call strips the inherited git environment.
  PPUSH="$ROOT/checks/git-hooks/pre-push"
  ppgit(){ env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY git "$@"; }
  mk_pushrepo(){ # -> "<tmp>/dev"; the parent temp dir also holds origin.git and is what pp_rm reaps
    local d o w; d="$(mktemp -d)"; o="$d/origin.git"; w="$d/dev"
    ppgit init -q --bare "$o" >/dev/null 2>&1; ppgit -C "$o" symbolic-ref HEAD refs/heads/main
    mkdir -p "$w/checks"; : > "$w/CLAUDE.md"
    cp "$ROOT/checks/RECORD-SET" "$w/checks/RECORD-SET"; cp "$ROOT/.gitignore" "$w/.gitignore"
    # the hook asks `checks/check.sh --instance-mode` for the checkout family: the fixture must carry it
    cp "$ROOT/checks/check.sh" "$w/checks/check.sh"; chmod +x "$w/checks/check.sh"
    ppgit -C "$w" init -q >/dev/null 2>&1; ppgit -C "$w" symbolic-ref HEAD refs/heads/main
    ppgit -C "$w" config user.email t@t.test; ppgit -C "$w" config user.name tester
    ppgit -C "$w" config commit.gpgsign false; ppgit -C "$w" config core.hooksPath "$w/.git/hooks"
    ppgit -C "$w" add -A >/dev/null 2>&1; ppgit -C "$w" commit -q -m "product" >/dev/null 2>&1
    ppgit -C "$w" remote add origin "$o"
    cp "$PPUSH" "$w/.git/hooks/pre-push"; chmod +x "$w/.git/hooks/pre-push"
    printf '%s\n' "$w"; }
  # teardown climbs one level, so it refuses anything that is not the absolute `<mktemp -d>/dev` shape
  pp_rm(){ case "${1:-}" in
      /*/dev) rm -rf "$(dirname "$1")" ;;
      *) P=HOOK miss "(pre-push fixtures: refusing to remove '${1:-<empty>}' — not a fixture path)" ;;
    esac; }
  pp_case(){ # label expected(ok|block) want-substring [marker] [record-dir]
    local lbl="$1" exp="$2" want="$3" mark="${4:-}" rec="${5:-}" w out rc want_rc=0
    w="$(mk_pushrepo)"
    [ -n "$mark" ] && printf '%s\n' "$mark" > "$w/.tabularium-instance"
    [ -n "$rec" ] && mkdir -p "$w/$rec"
    out="$(ppgit -C "$w" push origin main 2>&1)"; rc=$?
    if [ "$exp" = ok ]; then [ "$rc" -eq 0 ] && want_rc=1; else [ "$rc" -ne 0 ] && want_rc=1; fi
    if [ "$want_rc" -eq 1 ] && grep -qF "$want" <<<"$out"; then P=HOOK ok "($lbl)"
    else P=HOOK miss "($lbl): expected $exp + '$want', push rc=$rc"; fi
    pp_rm "$w"; }
  pp_case "pre-push: marked dev but records present -> blocked" block "reason: records present" dev patients/evalperson-a
  pp_case "pre-push: dev + no records -> push allowed" ok "pre-push: DEV instance, no records — push allowed" dev
  # An unknown marker (an old `migration:` one included, ADR-0050 point 14). Two consumers read one
  # derivation, so both run on ONE fixture and must agree: guard L20 reds it as an unknown marker naming
  # dev | care, and the push hook blocks it. The clean twin is the same fixture marked `dev`, where both pass.
  pp_agree(){ # label marker expected(ok|block)
    local lbl="$1" mark="$2" exp="$3" w bout brc pout prc
    w="$(mk_pushrepo)"; printf '%s\n' "$mark" > "$w/.tabularium-instance"
    bout="$(bash "$CHECK" "$w" 2>&1)"; brc=$?
    pout="$(ppgit -C "$w" push origin main 2>&1)"; prc=$?
    if [ "$exp" = block ] && [ "$brc" -ne 0 ] && [ "$prc" -ne 0 ] \
       && grep -qF "FAIL [L20] unknown instance marker '$mark' — expected dev | care" <<<"$bout" \
       && grep -qF "marker is $mark" <<<"$pout"; then
      P=HOOK ok "($lbl)"
    elif [ "$exp" = ok ] && [ "$brc" -eq 0 ] && [ "$prc" -eq 0 ] \
       && grep -q 'L20 instance: dev — record-free' <<<"$bout" \
       && grep -qF 'pre-push: DEV instance, no records — push allowed' <<<"$pout"; then
      P=HOOK ok "($lbl)"
    else
      echo "HOOK  MISS ($lbl): expected both to $exp — board rc=$brc, push rc=$prc"
      { echo "$bout"; echo "$pout"; } | sed 's/^/      /' | tail -8; fail=$((fail+1))
    fi
    pp_rm "$w"; }
  pp_agree "L20 + pre-push agree: an unknown marker -> board red, push blocked" staging block
  pp_agree "L20 + pre-push agree: the same fixture marked dev -> board green, push allowed (clean twin)" dev ok
  # A pushed ref that is NOT the checked-out one (ADR-0022 point 6): what leaves is that ref's own
  # tree, so one that tracks a record path is refused though HEAD and the disk are record-free. The pair above
  # cannot see this — both push `main`, and the disk probe already decides them, so they pass with the per-ref
  # check removed. `side` is built in a scratch clone and fetched in, so no checkout touches the fixture.
  w="$(mk_pushrepo)"; echo dev > "$w/.tabularium-instance"; pps="$(dirname "$w")/side"
  ppgit clone -q --no-local "$w" "$pps" >/dev/null 2>&1
  ppgit -C "$pps" config user.email t@t.test; ppgit -C "$pps" config user.name tester
  ppgit -C "$pps" config commit.gpgsign false
  mkdir -p "$pps/patients/evalperson-a"; printf 'synthetic\n' > "$pps/patients/evalperson-a/profile.md"
  ppgit -C "$pps" add -f patients >/dev/null 2>&1
  ppgit -C "$pps" -c core.hooksPath=/dev/null commit -q -m "side tracks a record path" >/dev/null 2>&1
  ppgit -C "$w" fetch -q "$pps" HEAD:refs/heads/side >/dev/null 2>&1
  pptip="$(ppgit -C "$w" rev-parse --verify --quiet refs/heads/side 2>/dev/null)"
  pphead="$(ppgit -C "$w" rev-parse HEAD 2>/dev/null)"
  out="$(ppgit -C "$w" push origin side 2>&1)"; rc=$?
  if [ -z "$pptip" ] || [ "$pptip" = "$pphead" ] || [ -e "$w/patients" ] \
     || ! ppgit -C "$w" cat-file -e "refs/heads/side:patients/evalperson-a/profile.md" 2>/dev/null; then
    # fixture-setup guard: without a distinct, un-checked-out `side` that tracks the record, nothing is under test
    P=HOOK miss "(pre-push: a non-HEAD ref whose tree tracks a record path): fixture setup — side=${pptip:-<none>}"
  elif [ "$rc" -ne 0 ] && grep -qF "reason: records in a pushed ref — refs/heads/side tracks" <<<"$out"; then
    P=HOOK ok "(pre-push: a non-HEAD ref whose tree tracks a record path -> blocked)"
  else P=HOOK miss "(pre-push: a non-HEAD ref whose tree tracks a record path), push rc=$rc" "$(tail -4 <<<"$out")"
  fi
  pp_rm "$w"
else
  skip hooks "git absent — the git-hook bites were NOT run"
fi
