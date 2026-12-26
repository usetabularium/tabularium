# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - release adoption (`adopt-release.sh`): no argument adopts the newest `vX.Y.Z` (numeric order, slugged and
#   non-release tags ignored); a release that tracks an ignored record's path is refused by real git with the
#   record untouched; a re-run after a red board finds the previous release in HEAD's reflog, and says so when
#   there is none; a checkout stopped with HEAD unmoved — when git stops, and on a re-run after a kill — loses
#   only the release's own untracked copy and prints one `&&` line that, followed, ends on the release, while a
#   file of other bytes, the operator's own, a record-set path and an ignored record survive, a set over fifty
#   announced first; a partly written copy (a strict prefix, 0 bytes included) is removed too, while a longer
#   file and a shorter one of other bytes stay; a stale index
#   lock makes that line start with its removal (none without a lock, and none while a git works there).
# - release notice (`release-notice.sh`, ADR-0055 companion): a pin a MINOR or MAJOR behind origin's newest
#   strict `vX.Y.Z` speaks (exit 1, five fixed lines; numeric order, every other tag shape ignored), a patch
#   behind and up to date stay silent; a legacy slugged pin compares by its numbers, no pin is no answer; a
#   failing remote's address never reaches the output; one that never answers is cut off within seconds,
#   with what git started killed; `--daily` asks origin once a day, a failed attempt included, its stamp in
#   git's own directory, four simultaneous starts asking once, and the opt-out file stops it; outside care it is inert. Its adapter prints one line only for a MINOR or MAJOR
#   gap with release-shaped names — nothing for a resumed session, a patch, an exit 0 or a missing check.
# - line endings (`.gitattributes`): a clone under `core.autocrlf=true` checks out LF and `check.sh` runs; without
#   the file the same clone writes CRLF and the run fails.

# adopt-release.sh — groups care's adoption steps. Each case runs it in a SYNTHETIC care checkout: a mktemp
# clone of a mktemp source repository. Releases v0.2.0–v0.10.0 are commits of ONE tree (a lexical sort would
# pick v0.9.0); v0.20.0 force-tracks a path under the ignored patients/. The fixture's check.sh answers
# `--instance-mode` with the REAL derivation and runs a synthetic board, its installer logs its arguments and
# pins the release. A `git` shim logs every checkout so a case can count them; the record-safety case runs
# without it, real git. Every git call strips the inherited git environment.
ADOPT="$ROOT/setup/adopt-release.sh"
if [ ! -x "$ADOPT" ]; then
  miss "(adopt-release: setup/adopt-release.sh is missing or not executable)"
elif ! command -v git >/dev/null 2>&1; then
  skip adopt-release "git absent — the adopt-release bites were NOT run"
else
  ar_lines(){ if [ -f "$1" ]; then awk 'END { print NR }' "$1"; else echo 0; fi; }
  ar_head(){ fx_git -C "$1" rev-parse --verify --quiet HEAD 2>/dev/null; }
  ar_tagc(){ fx_git -C "$AR_SRC" rev-parse --verify --quiet "refs/tags/$1^{commit}" 2>/dev/null; }
  AR_BIN="$(mktemp -d)"; AR_SRC="$(mktemp -d)"
  cat > "$AR_BIN/git" <<ARSHIM
#!/bin/sh
for a in "\$@"; do
  case "\$a" in checkout|switch|reset|restore) printf '%s\n' "\$*" >> "\${AR_LOG:?}"; break ;; esac
done
exec "$(command -v git)" "\$@"
ARSHIM
  chmod +x "$AR_BIN/git"
  # the source: v0.2.0 < v0.9.0 < v0.10.0, a NEWER slugged tag and two non-release tags never chosen
  : > "$AR_SRC/CLAUDE.md"; mkdir -p "$AR_SRC/checks" "$AR_SRC/setup" "$AR_SRC/lib"
  printf 'patients/\n' > "$AR_SRC/.gitignore"; printf 'release data\n' > "$AR_SRC/lib/data.txt"
  cp "$ADOPT" "$AR_SRC/setup/adopt-release.sh"; chmod +x "$AR_SRC/setup/adopt-release.sh"
  cat > "$AR_SRC/checks/check.sh" <<ARCHK
#!/usr/bin/env bash
here="\$(cd "\$(dirname "\$0")/.." && pwd)"
if [ "\${1:-}" = "--instance-mode" ]; then
  if [ -f "\$here/.fx-instance" ]; then cat "\$here/.fx-instance"; exit 0; fi
  exec bash "$CHECK" "\$@"
fi
echo "synthetic board ran"
[ ! -e "\$here/.fx-red" ] || { echo "FAIL [LX] synthetic red"; exit 1; }
echo "all guards green"
ARCHK
  cat > "$AR_SRC/checks/install-instance.sh" <<'ARINS'
#!/usr/bin/env bash
here="$(cd "$(dirname "$0")/.." && pwd)"
printf '%s\n' "$*" >> "$here/.fx-install.log"
[ ! -e "$here/.fx-install-fail" ] || { echo "synthetic installer failed"; exit 1; }
[ "${1:-}" != care ] || printf '%s\n' "${2:-}" > "$here/checks/CARE-RELEASE"
echo "synthetic installer ran"
ARINS
  chmod +x "$AR_SRC/checks/check.sh" "$AR_SRC/checks/install-instance.sh"
  fx_git -C "$AR_SRC" init -q >/dev/null 2>&1
  fx_git -C "$AR_SRC" add -A >/dev/null 2>&1
  ar_t="$(fx_git -C "$AR_SRC" write-tree 2>/dev/null)"
  ar_p=""; ar_i=0
  for ar_tags in "v0.2.0" "v0.9.0" "v0.10.0" "v0.11.0-legacy-slug v9 release-note"; do
    ar_i=$((ar_i+1))
    if [ -z "$ar_p" ]; then ar_c="$(fx_git -C "$AR_SRC" commit-tree "$ar_t" -m "release $ar_i" </dev/null 2>/dev/null)"
    else ar_c="$(fx_git -C "$AR_SRC" commit-tree "$ar_t" -p "$ar_p" -m "release $ar_i" </dev/null 2>/dev/null)"; fi
    for ar_tag in $ar_tags; do fx_git -C "$AR_SRC" tag -a -m "synthetic note" "$ar_tag" "$ar_c" >/dev/null 2>&1; done
    ar_p="$ar_c"
  done
  # ar_care <tag at HEAD> <pin> <marker> -> a fresh care checkout (origin = the source)
  ar_care(){ local b; b="$(mktemp -d)"
    fx_git clone -q --no-local --branch "$1" "$AR_SRC" "$b/care" >/dev/null 2>&1
    printf '%s\n' "$3" > "$b/care/.tabularium-instance"
    printf '%s\n' "$2" > "$b/care/checks/CARE-RELEASE"
    printf '%s\n' "$b/care"; }
  # ar_run <care checkout> [args] -> output in ar_out, rc in ar_rc; git env stripped, checkouts logged
  ar_run(){ local d="$1"; shift
    ar_out="$(nogit AR_LOG="$d/.fx-checkout.log" PATH="$AR_BIN:$PATH" bash "$d/setup/adopt-release.sh" "$@" 2>&1)"; ar_rc=$?; }
  ar_rm(){ case "$1" in */care) chmod -R u+w "$1" 2>/dev/null; rm -rf "$(dirname "$1")" ;; esac; }

  if [ "$(fx_git -C "$AR_SRC" tag | awk 'END { print NR }')" != "6" ]; then
    miss "(adopt-release: the synthetic source did not build (tags=$(fx_git -C "$AR_SRC" tag | tr '\n' ' ')))"
  else
    # control: no argument adopts the NEWEST strict release — numeric order, slugged and non-release tags
    # ignored — really checks it out, then runs that release's installer with the tag, then the board
    d="$(ar_care v0.9.0 v0.9.0 care)"; ar_run "$d"
    if [ "$ar_rc" -eq 0 ] && [ "$(ar_lines "$d/.fx-checkout.log")" = "1" ] \
       && grep -q 'checkout --no-overwrite-ignore --quiet refs/tags/v0\.10\.0$' "$d/.fx-checkout.log" \
       && [ "$(ar_head "$d")" = "$(ar_tagc v0.10.0)" ] \
       && [ "$(cat "$d/.fx-install.log" 2>/dev/null)" = "care v0.10.0" ] \
       && grep -qF 'v0.10.0 adopted and the board is green' <<<"$ar_out"; then ok "(adopt-release: no argument adopts the newest vX.Y.Z (v0.10.0 over v0.9.0, the slugged v0.11.0 and non-release tags), HEAD moved, installer then board)"
    else miss "(adopt-release newest (rc=$ar_rc, checkouts=$(tr '\n' ';' < "$d/.fx-checkout.log" 2>/dev/null), installs=$(tr '\n' ';' < "$d/.fx-install.log" 2>/dev/null)))" "$ar_out"; fi
    ar_rm "$d"
    # v0.20.0 differs from the base tree and is built LAST, so it cannot change which release the control
    # calls the newest. A release that tracks a path where an ignored record sits is refused by real git:
    # HEAD, pin and the record's bytes unchanged, nothing installed.
    ar_bl="$(printf 'the release copy\n' | fx_git -C "$AR_SRC" hash-object -w --stdin 2>/dev/null)"
    ar_tx="$(printf '100644 blob %s\tprofile.md\n' "$ar_bl" | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_tp="$(printf '040000 tree %s\tx\n' "$ar_tx" | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_t20="$({ fx_git -C "$AR_SRC" ls-tree "$ar_t"; printf '040000 tree %s\tpatients\n' "$ar_tp"; } | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_c20="$(fx_git -C "$AR_SRC" commit-tree "$ar_t20" -p "$ar_p" -m "release tracking a record path" </dev/null 2>/dev/null)"
    fx_git -C "$AR_SRC" tag -a -m "synthetic note" v0.20.0 "$ar_c20" >/dev/null 2>&1
    d="$(ar_care v0.9.0 v0.9.0 care)"; mkdir -p "$d/patients/x"; printf 'the care record\n' > "$d/patients/x/profile.md"
    ar_out="$(nogit bash "$d/setup/adopt-release.sh" v0.20.0 2>&1)"; ar_rc=$?
    if [ -n "$ar_c20" ] && [ "$ar_rc" -eq 1 ] && grep -qF 'would replace an untracked or ignored file' <<<"$ar_out" \
       && [ "$(cat "$d/patients/x/profile.md" 2>/dev/null)" = "the care record" ] \
       && [ "$(ar_head "$d")" = "$(ar_tagc v0.9.0)" ] && [ "$(cat "$d/checks/CARE-RELEASE")" = "v0.9.0" ] \
       && [ ! -e "$d/.fx-install.log" ]; then ok "(adopt-release: a release tracking an ignored record's path is refused by real git; the record is untouched)"
    else miss "(adopt-release record safety (rc=$ar_rc, record now: $(cat "$d/patients/x/profile.md" 2>/dev/null)))" "$ar_out"; fi
    ar_rm "$d"

    # ADR-0055 point 4. ar_follow <care checkout>: the operator's hands — the FIRST printed
    # one-line recovery, run as printed in one shell in the care checkout, inherited git variables
    # stripped (rc in ar_frc, output in ar_fout).
    ar_follow(){ local l; l="$(awk '/^  (unset|rm -f) /{ print; exit }' <<<"$ar_out")"
      ar_fout="$(cd "$1" || exit 1; nogit bash -c "${l#  }" 2>&1)"; ar_frc=$?
      [ -n "$l" ] || ar_frc=99; }
    ar_ended_on(){ # <care checkout> <tag> -> 0 if HEAD, pin, installer and board all say the tag
      [ "$ar_frc" -eq 0 ] && [ "$(ar_head "$1")" = "$(ar_tagc "$2")" ] && [ "$(cat "$1/checks/CARE-RELEASE" 2>/dev/null)" = "$2" ] \
        && [ "$(tail -1 "$1/.fx-install.log" 2>/dev/null)" = "care $2" ] && grep -qF 'synthetic board ran' <<<"$ar_fout" \
        && [ -z "$(fx_git -C "$1" status --porcelain --untracked-files=no 2>/dev/null)" ]; }
    # test (failure 2): a red board, then the same command again before rolling back — the pin now names
    # the release, and the way back is read from HEAD's reflog instead of "nothing to roll back"
    d="$(ar_care v0.9.0 v0.9.0 care)"; : > "$d/.fx-red"
    ar_run "$d" v0.10.0; ar_run "$d" v0.10.0
    if [ "$ar_rc" -eq 2 ] && grep -qF 'came from v0.9.0' <<<"$ar_out" \
       && grep -qxF '  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY && git checkout --no-overwrite-ignore refs/tags/v0.9.0 && bash checks/install-instance.sh care v0.9.0 && bash checks/check.sh' <<<"$ar_out"; then ok "(adopt-release: a re-run after a red board finds the previous release in HEAD's reflog and prints the way back as one line)"
    else miss "(adopt-release reflog fallback (rc=$ar_rc))" "$ar_out"; fi
    ar_rm "$d"
    # control: a checkout cloned at the release itself has no such reflog entry — it says so plainly and
    # names no release to return to
    d="$(ar_care v0.10.0 v0.10.0 care)"; : > "$d/.fx-red"; ar_run "$d" v0.10.0
    if [ "$ar_rc" -eq 2 ] && grep -qF "names no earlier release" <<<"$ar_out" && ! grep -q '^  unset ' <<<"$ar_out"; then ok "(adopt-release: with no earlier release in HEAD's reflog it says so and invents none)"
    else miss "(adopt-release reflog fallback, none found (rc=$ar_rc))" "$ar_out"; fi
    ar_rm "$d"
    # v0.30.0 changes lib/data.txt, adds lib/new.txt and lib/more.txt and tracks _shared/med/note.md (a
    # record-set path, so only the cleanup's record-set belt spares an identical untracked copy of it).
    # Built after the newest-release control, as v0.20.0 is.
    ar_b1="$(printf 'release data, changed in v0.30.0\n' | fx_git -C "$AR_SRC" hash-object -w --stdin 2>/dev/null)"
    ar_b2="$(printf 'a file new in v0.30.0\n' | fx_git -C "$AR_SRC" hash-object -w --stdin 2>/dev/null)"
    ar_b3="$(printf 'synthetic shared note\n' | fx_git -C "$AR_SRC" hash-object -w --stdin 2>/dev/null)"
    ar_b4="$(printf 'another file new in v0.30.0, long enough that a stopped write leaves part of it\n' | fx_git -C "$AR_SRC" hash-object -w --stdin 2>/dev/null)"
    ar_tl="$(printf '100644 blob %s\tdata.txt\n100644 blob %s\tnew.txt\n100644 blob %s\tmore.txt\n' "$ar_b1" "$ar_b2" "$ar_b4" | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_tm="$(printf '100644 blob %s\tnote.md\n' "$ar_b3" | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_ts="$(printf '040000 tree %s\tmed\n' "$ar_tm" | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_t30="$({ fx_git -C "$AR_SRC" ls-tree "$ar_t" | grep -v "$(printf '\t')lib\$"
      printf '040000 tree %s\tlib\n040000 tree %s\t_shared\n' "$ar_tl" "$ar_ts"; } | fx_git -C "$AR_SRC" mktree 2>/dev/null)"
    ar_c30="$(fx_git -C "$AR_SRC" commit-tree "$ar_t30" -p "$ar_p" -m "release changing lib" </dev/null 2>/dev/null)"
    fx_git -C "$AR_SRC" tag -a -m "synthetic note" v0.30.0 "$ar_c30" >/dev/null 2>&1
    ar_new='  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY && git checkout HEAD -- . && git checkout --no-overwrite-ignore refs/tags/v0.30.0 && bash checks/install-instance.sh care v0.30.0 && bash checks/check.sh'
    # a git that stops a checkout of v0.30.0 partway, as a killed one does: two of its files written,
    # HEAD and the index unmoved
    AR_STOP="$(mktemp -d)"
    cat > "$AR_STOP/git" <<ARSTOP
#!/bin/sh
case " \$* " in
  *" checkout "*" refs/tags/v0.30.0 "*)
    [ "\$1" = -C ] && cd "\$2"
    "$(command -v git)" show refs/tags/v0.30.0:lib/data.txt > lib/data.txt
    "$(command -v git)" show refs/tags/v0.30.0:lib/new.txt > lib/new.txt
    exit 1 ;;
esac
exec "$(command -v git)" "\$@"
ARSTOP
    chmod +x "$AR_STOP/git"
    # test (failure 3): a checkout of v0.30.0 that stops with HEAD unmoved leaves lib/data.txt half-new
    # and lib/new.txt an untracked copy, over which the next checkout aborts. Both ways it is met — in
    # the run where git stops, and in a re-run after a kill — remove that copy and print one && line
    # which, followed as printed, ends on v0.30.0: installed, pinned, boarded
    ar_3a=""; ar_3b=""
    d="$(ar_care v0.9.0 v0.9.0 care)"
    ar_out="$(nogit PATH="$AR_STOP:$PATH" bash "$d/setup/adopt-release.sh" v0.30.0 2>&1)"; ar_rc=$?
    if [ -n "$ar_c30" ] && [ "$ar_rc" -eq 2 ] && grep -qF 'did not complete' <<<"$ar_out" && [ "$(ar_head "$d")" = "$(ar_tagc v0.9.0)" ] \
       && [ ! -e "$d/lib/new.txt" ] && [ ! -e "$d/.fx-install.log" ] && grep -qxF "$ar_new" <<<"$ar_out"; then
      ar_follow "$d"; ar_ended_on "$d" v0.30.0 && ar_3a=ok
    fi
    [ -n "$ar_3a" ] || { echo "      git stopped mid-run (rc=$ar_rc, follow rc=${ar_frc:-})"; echo "$ar_out" | sed 's/^/      /'; }
    ar_rm "$d"
    d="$(ar_care v0.9.0 v0.9.0 care)"
    fx_git -C "$AR_SRC" show v0.30.0:lib/data.txt > "$d/lib/data.txt"
    fx_git -C "$AR_SRC" show v0.30.0:lib/new.txt > "$d/lib/new.txt"
    ar_run "$d" v0.30.0
    if [ -n "$ar_c30" ] && [ "$ar_rc" -eq 1 ] && grep -qF 'stopped partway' <<<"$ar_out" && [ ! -e "$d/lib/new.txt" ] \
       && grep -qF 'removed 1 untracked file(s)' <<<"$ar_out" && grep -qxF "$ar_new" <<<"$ar_out"; then
      ar_follow "$d"; ar_ended_on "$d" v0.30.0 && ar_3b=ok
    fi
    [ -n "$ar_3b" ] || { echo "      re-run after a kill (rc=$ar_rc, follow rc=${ar_frc:-})"; echo "$ar_out" | sed 's/^/      /'; echo "$ar_fout" | sed 's/^/      | /'; }
    ar_rm "$d"
    if [ -n "$ar_3a" ] && [ -n "$ar_3b" ]; then ok "(adopt-release: a checkout stopped with HEAD unmoved — met when git stops and on a re-run after a kill — loses only the release's own untracked copy and prints one && line that ends on the release)"
    else miss "(adopt-release stopped checkout (git stopped mid-run: ${ar_3a:-MISS}; re-run after a kill: ${ar_3b:-MISS}))"; fi
    # control: the same re-run, but nothing untracked is that release's copy where it may go — lib/new.txt
    # holds other bytes, lib/mine.txt is not in the release, _shared/med/note.md is byte-identical but a
    # record-set path, and the record under patients/ is ignored: every one comes through unchanged. Fifty
    # more of the operator's files make the set large enough for the progress line, and they stay too
    d="$(ar_care v0.9.0 v0.9.0 care)"; mkdir -p "$d/_shared/med" "$d/patients/x" "$d/notes"
    x=0; while [ "$x" -lt 50 ]; do x=$((x+1)); printf 'note %s\n' "$x" > "$d/notes/n$x.txt"; done
    fx_git -C "$AR_SRC" show v0.30.0:lib/data.txt > "$d/lib/data.txt"
    printf 'the operator wrote this\n' > "$d/lib/new.txt"; printf "the operator's own file\n" > "$d/lib/mine.txt"
    fx_git -C "$AR_SRC" show v0.30.0:_shared/med/note.md > "$d/_shared/med/note.md"
    printf 'record  _shared/med/\nrecord  patients/\n' > "$d/checks/RECORD-SET"
    printf 'the care record\n' > "$d/patients/x/profile.md"
    ar_kd="$(dirname "$d")/kept"; mkdir -p "$ar_kd"
    for x in lib/new.txt lib/mine.txt _shared/med/note.md patients/x/profile.md; do cp "$d/$x" "$ar_kd/$(printf '%s' "$x" | tr '/' '_')"; done
    ar_run "$d" v0.30.0; ar_same=1
    for x in lib/new.txt lib/mine.txt _shared/med/note.md patients/x/profile.md; do
      cmp -s "$d/$x" "$ar_kd/$(printf '%s' "$x" | tr '/' '_')" || ar_same=0
    done
    [ "$(ls "$d/notes" | awk 'END { print NR }')" = "50" ] || ar_same=0
    if [ "$ar_rc" -eq 1 ] && [ "$ar_same" -eq 1 ] && ! grep -qF 'removed' <<<"$ar_out" && grep -qxF "$ar_new" <<<"$ar_out" \
       && grep -qF 'removing up to 5' <<<"$ar_out"; then ok "(adopt-release: a file of other bytes, the operator's own, a record-set path and a record all survive the cleanup; a large set is announced)"
    else miss "(adopt-release cleanup scope (rc=$ar_rc, all byte-identical=$ar_same))" "$ar_out"; fi
    ar_rm "$d"; rm -rf "$AR_STOP"
    # test (a write git was killed in): the re-run meets lib/more.txt cut to 0 bytes and lib/new.txt cut
    # to its first 8 — each a strict prefix of v0.30.0's own file, which would still block the checkout.
    # Both are removed as partly written copies, and the printed line, followed, ends on the release
    d="$(ar_care v0.9.0 v0.9.0 care)"
    fx_git -C "$AR_SRC" show v0.30.0:lib/data.txt > "$d/lib/data.txt"
    fx_git -C "$AR_SRC" show v0.30.0:lib/new.txt | head -c 8 > "$d/lib/new.txt"; : > "$d/lib/more.txt"
    ar_run "$d" v0.30.0
    if [ "$ar_rc" -eq 1 ] && [ ! -e "$d/lib/new.txt" ] && [ ! -e "$d/lib/more.txt" ] \
       && grep -qF 'removed 2 untracked file(s)' <<<"$ar_out" && grep -qF 'partly written copy' <<<"$ar_out" \
       && grep -qxF "$ar_new" <<<"$ar_out"; then
      ar_follow "$d"
      if ar_ended_on "$d" v0.30.0; then ok "(adopt-release: partly written copies (a strict prefix, 0 bytes included) are removed and the printed line ends on the release)"
      else miss "(adopt-release partial copies, followed (follow rc=$ar_frc))"; echo "$ar_fout" | sed 's/^/      | /'; fi
    else
      miss "(adopt-release partial copies (rc=$ar_rc))" "$ar_out"
    fi
    ar_rm "$d"
    # control: at the same paths, a file LONGER than the release's (its bytes plus the operator's) and a
    # shorter one that is not its start — neither is a partly written copy; both stay byte-identical
    d="$(ar_care v0.9.0 v0.9.0 care)"
    fx_git -C "$AR_SRC" show v0.30.0:lib/data.txt > "$d/lib/data.txt"
    { fx_git -C "$AR_SRC" show v0.30.0:lib/new.txt; printf 'and a line the operator added\n'; } > "$d/lib/new.txt"
    printf 'zzz\n' > "$d/lib/more.txt"
    cp "$d/lib/new.txt" "$(dirname "$d")/new.orig"; cp "$d/lib/more.txt" "$(dirname "$d")/more.orig"
    ar_run "$d" v0.30.0
    if [ "$ar_rc" -eq 1 ] && cmp -s "$d/lib/new.txt" "$(dirname "$d")/new.orig" && cmp -s "$d/lib/more.txt" "$(dirname "$d")/more.orig" \
       && ! grep -qF 'removed' <<<"$ar_out" && grep -qxF "$ar_new" <<<"$ar_out"; then ok "(adopt-release: a longer file and a shorter one of other bytes at release paths are kept)"
    else miss "(adopt-release partial-copy scope (rc=$ar_rc))" "$ar_out"; fi
    ar_rm "$d"
    # ar_killed <care checkout>: what a git killed mid-checkout of v0.30.0 leaves, its index lock included
    ar_killed(){ fx_git -C "$AR_SRC" show v0.30.0:lib/data.txt > "$1/lib/data.txt"
      fx_git -C "$AR_SRC" show v0.30.0:lib/new.txt > "$1/lib/new.txt"; : > "$1/.git/index.lock"; }
    # test (the index lock a killed git leaves): every git command that writes the index stops on it, so
    # the printed line must remove it first — with the reason said — and, followed, end on the release
    d="$(ar_care v0.9.0 v0.9.0 care)"; ar_killed "$d"; ar_run "$d" v0.30.0
    if [ "$ar_rc" -eq 1 ] && grep -qF "index lock (.git/index.lock) was left by a git that stopped" <<<"$ar_out" \
       && grep -qxF "  rm -f .git/index.lock && ${ar_new#  }" <<<"$ar_out" && [ -e "$d/.git/index.lock" ]; then
      ar_follow "$d"
      if ar_ended_on "$d" v0.30.0 && [ ! -e "$d/.git/index.lock" ]; then ok "(adopt-release: a stale index lock is removed by the printed line's first link, said why, and the line ends on the release)"
      else miss "(adopt-release stale lock, followed (follow rc=$ar_frc))"; echo "$ar_fout" | sed 's/^/      | /'; fi
    else
      miss "(adopt-release stale lock (rc=$ar_rc, lock still there=$([ -e "$d/.git/index.lock" ] && echo yes || echo no)))" "$ar_out"
    fi
    ar_rm "$d"
    # control: the same state without a lock — no rm link, nothing said about a lock
    d="$(ar_care v0.9.0 v0.9.0 care)"; ar_killed "$d"; rm -f "$d/.git/index.lock"; ar_run "$d" v0.30.0
    if [ "$ar_rc" -eq 1 ] && grep -qxF "$ar_new" <<<"$ar_out" && ! grep -qF 'rm -f' <<<"$ar_out" && ! grep -qF 'index lock' <<<"$ar_out"; then ok "(adopt-release: with no index lock the printed line carries no rm link)"
    else miss "(adopt-release no lock (rc=$ar_rc))" "$ar_out"; fi
    ar_rm "$d"
    # extra: the lock with a git still working in this checkout (a reader on a fifo the suite holds open)
    # — never an rm link then. It backgrounds a process and reaps it before going on.
    if ! command -v mkfifo >/dev/null 2>&1; then
      skip adopt-release-lock "adopt-release lock with a live git — needs a background process (no mkfifo), NOT run here"
    else
      d="$(ar_care v0.9.0 v0.9.0 care)"; ar_killed "$d"; ar_fifo="$(dirname "$d")/fifo"; mkfifo "$ar_fifo"
      env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY \
        git -C "$d" cat-file --batch <"$ar_fifo" >/dev/null 2>&1 &
      ar_live=$!; exec 7>"$ar_fifo"
      ar_run "$d" v0.30.0
      exec 7>&-; kill "$ar_live" 2>/dev/null; wait "$ar_live" 2>/dev/null
      if [ "$ar_rc" -eq 1 ] && grep -qF 'a git process may still be running' <<<"$ar_out" && grep -qxF "$ar_new" <<<"$ar_out" \
         && ! grep -qF 'rm -f' <<<"$ar_out" && [ -e "$d/.git/index.lock" ]; then ok "(adopt-release: while a git works in the checkout the lock is never offered for removal)"
      else miss "(adopt-release lock with a live git (rc=$ar_rc))" "$ar_out"; fi
      ar_rm "$d"
    fi
  fi
  rm -rf "$AR_BIN" "$AR_SRC"
fi

# release-notice.sh and its Claude Code adapter — the care-side release notice (ADR-0055 companion). The REAL
# script runs in a SYNTHETIC care checkout: a mktemp clone of a mktemp source whose releases are v0.9.0 <
# v0.10.0 < v0.10.1 (a lexical sort would pick v0.9.0), beside tags of every other shape — slugged,
# unprefixed, two-part, pre-release, a ten-digit number — that are never chosen. The fixture's check.sh
# answers `--instance-mode` from a file each case writes and passes `--release-name` to the real board; HOME
# is a mktemp folder, so the opt-out file is the case's own.
RN="$ROOT/setup/release-notice.sh"
RNA="$ROOT/tools/claude-hooks/release-notice.py"
if [ ! -x "$RN" ] || [ ! -f "$RNA" ]; then
  miss "(release-notice: setup/release-notice.sh is missing or not executable, or its adapter is missing)"
elif ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  skip release-notice "git or python3 absent — the release-notice bites were NOT run"
else
  RN_TMP="$(mktemp -d)"; RN_SRC="$RN_TMP/src"; RN_C="$RN_TMP/care"; RN_HOME="$RN_TMP/home"
  mkdir -p "$RN_SRC/checks" "$RN_SRC/setup" "$RN_HOME"; : > "$RN_SRC/CLAUDE.md"
  cp "$RN" "$RN_SRC/setup/release-notice.sh"; chmod +x "$RN_SRC/setup/release-notice.sh"
  cat > "$RN_SRC/checks/check.sh" <<RNCHK
#!/usr/bin/env bash
if [ "\${1:-}" = "--instance-mode" ]; then cat "\$(cd "\$(dirname "\$0")/.." && pwd)/.fx-instance" 2>/dev/null; exit 0; fi
exec bash "$CHECK" "\$@"
RNCHK
  fx_git -C "$RN_SRC" init -q >/dev/null 2>&1; fx_git -C "$RN_SRC" add -A >/dev/null 2>&1
  fx_git -C "$RN_SRC" commit -q -m release >/dev/null 2>&1
  for rn_t in v0.9.0 v0.10.0 v0.10.1 v0.11.0-slug x1.0.0 v2 v1.2 v0.12.0-rc1 v1234567890.0.0; do
    fx_git -C "$RN_SRC" tag -a -m "synthetic note" "$rn_t" >/dev/null 2>&1
  done
  fx_git clone -q --no-local "$RN_SRC" "$RN_C" >/dev/null 2>&1
  rn_inst(){ printf 'kind=main\nstatus=n/a\nmarker=%s\nmarker_state=ok\nreason=\nfamily=%s\n' "$1" "$RN_C" > "$RN_C/.fx-instance"; }
  rn_pin(){ printf '%s\n' "$1" > "$RN_C/checks/CARE-RELEASE"; }
  rn_run(){ rn_out="$(nogit HOME="$RN_HOME" bash "$RN_C/setup/release-notice.sh" "$@" 2>&1)"; rn_rc=$?; }
  rn_v(){ sed -n "s/^$1=//p" <<<"$rn_out"; }
  rn_is(){ [ "$rn_rc" = "$1" ] && [ "$(rn_v pinned)" = "$2" ] && [ "$(rn_v newest)" = "$3" ] && [ "$(rn_v gap)" = "$4" ] \
    && [ "$(rn_v status)" = "$5" ] && [ "$(rn_v reason)" = "$6" ] \
    && [ "$(sed 's/=.*//' <<<"$rn_out" | tr '\n' ' ')" = "pinned newest gap status reason " ]; }
  rn_stamp="$RN_C/.git/tabularium-release-check-$(date +%Y-%m-%d)"   # today's claim
  rn_stamps(){ ls "$RN_C/.git/" 2>/dev/null | grep -c '^tabularium-release-check'; }
  rn_inst care
  if [ "$(fx_git -C "$RN_C" tag | awk 'END { print NR }')" != "9" ]; then
    miss "(release-notice: the synthetic source did not build (tags=$(fx_git -C "$RN_C" tag | tr '\n' ' ')))"
  else
    # test: a pin a MINOR behind the newest strict release speaks — exit 1, five fixed lines
    rn_pin v0.9.0; rn_run
    if rn_is 1 v0.9.0 v0.10.1 minor ok ""; then
      ok "(release-notice: a pin a MINOR behind speaks (v0.10.1 over v0.9.0, every other tag shape ignored), exit 1, five fixed lines)"
    else miss "(release-notice, minor gap (rc=$rn_rc))" "$rn_out"; fi
    # control: a patch behind, and up to date, stay silent — exit 0
    rn_pin v0.10.0; rn_run; rn_a="$rn_rc"; rn_ap="$(rn_v gap)"
    rn_pin v0.10.1; rn_run
    if [ "$rn_a" = "0" ] && [ "$rn_ap" = "patch" ] && rn_is 0 v0.10.1 v0.10.1 none ok ""; then
      ok "(release-notice: a patch behind and up to date are silent, exit 0)"
    else miss "(release-notice, silent cases (patch rc=$rn_a gap=$rn_ap; current rc=$rn_rc))" "$rn_out"; fi
    # extra: a legacy slugged pin is that release by its numbers, not a pre-release — one a MINOR behind
    # speaks, one ahead stays silent; no pin is no answer
    rn_pin v0.9.0-legacy-slug; rn_run; rn_b="$rn_rc"; rn_bp="$(rn_v gap)"
    rn_pin v0.52.0-legacy-slug; rn_run; rn_a="$rn_rc"; rn_ap="$(rn_v gap)"
    rn_pin ""; rn_run
    if [ "$rn_b" = "1" ] && [ "$rn_bp" = "minor" ] && [ "$rn_a" = "0" ] && [ "$rn_ap" = "none" ] && rn_is 2 "" "" none no-pin ""; then
      ok "(release-notice: a legacy slugged pin compares by its numbers (behind speaks, ahead is silent); no pin is status no-pin, exit 2)"
    else miss "(release-notice, slugged pin or no pin (behind rc=$rn_b gap=$rn_bp; ahead rc=$rn_a gap=$rn_ap; no pin rc=$rn_rc))" "$rn_out"; fi
    # test: a MAJOR behind speaks too
    fx_git -C "$RN_SRC" tag -a -m "synthetic note" v1.0.0 >/dev/null 2>&1
    rn_pin v0.10.1; rn_run
    if rn_is 1 v0.10.1 v1.0.0 major ok ""; then
      ok "(release-notice: a pin a MAJOR behind speaks, exit 1)"
    else miss "(release-notice, major gap (rc=$rn_rc))" "$rn_out"; fi
    fx_git -C "$RN_SRC" tag -d v1.0.0 >/dev/null 2>&1
    # extra: a remote that fails — its address, a planted marker, never reaches the output
    fx_git -C "$RN_C" remote set-url origin "$RN_TMP/no-such-repo-PLANTED7Q" >/dev/null 2>&1
    rn_pin v0.9.0; rn_run
    if rn_is 2 v0.9.0 "" none unreachable failed && ! grep -qF PLANTED7Q <<<"$rn_out"; then
      ok "(release-notice: a failing remote is status unreachable, and its address never reaches the output)"
    else miss "(release-notice, failing remote (rc=$rn_rc, address shown=$(grep -c PLANTED7Q <<<"$rn_out")))" "$rn_out"; fi
    # extra: the cap — a remote that never answers (an ssh stand-in that sleeps) returns within seconds as a
    # timeout, and the stand-in is killed with git
    printf '#!/bin/sh\necho "$$" > "%s/sleeper.pid"\nexec sleep 30\n' "$RN_TMP" > "$RN_TMP/sleeper"; chmod +x "$RN_TMP/sleeper"
    fx_git -C "$RN_C" remote set-url origin "ssh://fx.invalid/repo" >/dev/null 2>&1
    rn_t0="$(date +%s)"
    rn_out="$(nogit HOME="$RN_HOME" GIT_SSH_COMMAND="$RN_TMP/sleeper" bash "$RN_C/setup/release-notice.sh" 2>&1)"; rn_rc=$?
    rn_dt=$(( $(date +%s) - rn_t0 )); sleep 1
    rn_alive=no; [ -f "$RN_TMP/sleeper.pid" ] && kill -0 "$(cat "$RN_TMP/sleeper.pid")" 2>/dev/null && rn_alive=yes
    if rn_is 2 v0.9.0 "" none unreachable timeout && [ "$rn_dt" -le 9 ] && [ -f "$RN_TMP/sleeper.pid" ] && [ "$rn_alive" = no ]; then
      ok "(release-notice: a remote that never answers is cut off within seconds (${rn_dt}s) and what git started is killed)"
    else
      miss "(release-notice, network cap (rc=$rn_rc, ${rn_dt}s, stand-in ran=$([ -f "$RN_TMP/sleeper.pid" ] && echo yes || echo no), still alive=$rn_alive))"
      echo "$rn_out" | sed 's/^/      /'; [ "$rn_alive" = no ] || kill "$(cat "$RN_TMP/sleeper.pid")" 2>/dev/null
    fi
    # extra: --daily asks origin at most once a day, a failed attempt included — the first run, against an
    # origin that never answers, times out and has already stamped git's own directory (the working tree's
    # status is unchanged); the second, with origin answering again, says checked-today at once and asks
    # nothing; a stamp from another day does not stop it; the opt-out file stops it and writes no stamp
    fx_git -C "$RN_C" remote set-url origin "ssh://fx.invalid/repo" >/dev/null 2>&1; rm -f "$RN_C"/.git/tabularium-release-check*
    rn_st0="$(fx_git -C "$RN_C" status --porcelain --untracked-files=all 2>/dev/null)"
    rn_out="$(nogit HOME="$RN_HOME" GIT_SSH_COMMAND="$RN_TMP/sleeper" bash "$RN_C/setup/release-notice.sh" --daily 2>&1)"; rn_rc=$?
    rn_a="$rn_rc"; rn_ar="$(rn_v reason)"
    rn_st1="$(fx_git -C "$RN_C" status --porcelain --untracked-files=all 2>/dev/null)"
    fx_git -C "$RN_C" remote set-url origin "$RN_SRC" >/dev/null 2>&1
    rn_t0="$(date +%s)"; rn_run --daily; rn_dt=$(( $(date +%s) - rn_t0 ))
    if [ "$rn_a" = "2" ] && [ "$rn_ar" = "timeout" ] && [ -f "$rn_stamp" ] && [ "$(rn_stamps)" = "1" ] \
       && [ "$rn_st0" = "$rn_st1" ] && rn_is 2 v0.9.0 "" none off checked-today && [ "$rn_dt" -le 2 ]; then
      ok "(release-notice --daily: one attempt a day, a failed one included, stamped in git's own directory with the working tree unchanged)"
    else miss "(release-notice --daily (first rc=$rn_a reason=$rn_ar, stamps=$(rn_stamps), tree unchanged=$([ "$rn_st0" = "$rn_st1" ] && echo yes || echo no), second rc=$rn_rc ${rn_dt}s))" "$rn_out"; fi
    rm -f "$RN_C"/.git/tabularium-release-check*; : > "$RN_C/.git/tabularium-release-check-2000-01-01"
    : > "$RN_C/.git/tabularium-release-check-2999-12-31"   # a later day's claim, as after a midnight rollover
    rn_run --daily; rn_a="$rn_rc"
    rn_ao="$([ -e "$RN_C/.git/tabularium-release-check-2000-01-01" ] && echo kept || echo gone)$([ -e "$RN_C/.git/tabularium-release-check-2999-12-31" ] && echo /later-kept || echo /later-gone)"
    rm -f "$RN_C"/.git/tabularium-release-check*; mkdir -p "$RN_HOME/.config/tabularium"; : > "$RN_HOME/.config/tabularium/release-notice-off"
    rn_run --daily
    if [ "$rn_a" = "1" ] && [ "$rn_ao" = "gone/later-kept" ] && rn_is 2 v0.9.0 "" none off opted-out && [ "$(rn_stamps)" = "0" ]; then
      ok "(release-notice --daily: an earlier day's stamp does not stop it and is cleared, a later day's is kept; the opt-out file stops it, with nothing written)"
    else miss "(release-notice --daily, old stamp and opt-out (old-stamp rc=$rn_a, old stamp $rn_ao, opted-out rc=$rn_rc, stamps=$(rn_stamps)))" "$rn_out"; fi
    rm -rf "$RN_HOME/.config"
    # extra: four care sessions starting at the same moment, origin never answering — the day is claimed
    # exclusively, so exactly one asks (and times out) and the other three answer checked-today
    rm -f "$RN_C"/.git/tabularium-release-check*
    fx_git -C "$RN_C" remote set-url origin "ssh://fx.invalid/repo" >/dev/null 2>&1
    for rn_k in 1 2 3 4; do
      nogit HOME="$RN_HOME" GIT_SSH_COMMAND="$RN_TMP/sleeper" bash "$RN_C/setup/release-notice.sh" --daily > "$RN_TMP/par.$rn_k" 2>&1 &
    done
    wait
    fx_git -C "$RN_C" remote set-url origin "$RN_SRC" >/dev/null 2>&1
    rn_pt="$(cat "$RN_TMP"/par.* | grep -c '^reason=timeout$')"; rn_pc="$(cat "$RN_TMP"/par.* | grep -c '^reason=checked-today$')"
    if [ "$rn_pt" = "1" ] && [ "$rn_pc" = "3" ]; then
      ok "(release-notice --daily: four sessions starting at once — exactly one asks origin)"
    else miss "(release-notice --daily, simultaneous starts (asked=$rn_pt, checked-today=$rn_pc))"; cat "$RN_TMP"/par.* | sed 's/^/      /'; fi
    rm -f "$RN_C"/.git/tabularium-release-check*
    # extra: inert outside care — the fixture marked dev, and the live tree, answer not-care without a call
    rn_inst dev; rn_run --daily; rn_a="$rn_rc"; rn_ar="$(rn_v reason)"
    printf 'kind=worktree\nstatus=ok\nmarker=care\nmarker_state=ok\nreason=\nfamily=%s\n' "$RN_C" > "$RN_C/.fx-instance"
    rn_run --daily; rn_w="$rn_rc"; rn_wr="$(rn_v reason)"; rn_inst care
    rn_live="$(HOME="$RN_HOME" bash "$RN" 2>&1)"
    if [ "$rn_a" = "2" ] && [ "$rn_ar" = "not-care" ] && [ "$rn_w" = "2" ] && [ "$rn_wr" = "not-care" ] && [ "$(rn_stamps)" = "0" ] \
       && grep -qx 'reason=not-care' <<<"$rn_live"; then
      ok "(release-notice: inert outside a care main checkout — a tree marked dev, a worktree of a care family and the live tree answer not-care, nothing written)"
    else miss "(release-notice, inert (dev rc=$rn_a reason=$rn_ar; worktree rc=$rn_w reason=$rn_wr; live: $(tr '\n' ' ' <<<"$rn_live")))"; fi

    # the adapter, end to end on the same fixture: the first start of the day prints one JSON object whose
    # line names both releases and /update, and whose context carries that line marked as already shown (the
    # desktop app shows it; unmarked, the session repeated it); a resumed session prints nothing
    rna_run(){ rna_out="$(printf '{"source":"%s"}' "$1" | nogit HOME="$RN_HOME" CLAUDE_PROJECT_DIR="$2" python3 "$RNA" 2>&1)"; rna_rc=$?; }
    rna_line(){ python3 -c 'import json, sys
try:
    d = json.loads(sys.stdin.read())
    c = d["hookSpecificOutput"]
    assert set(d) == {"systemMessage", "hookSpecificOutput"} and c["hookEventName"] == "SessionStart"
    assert d["systemMessage"] in c["additionalContext"] and "already shown" in c["additionalContext"]
    print(d["systemMessage"])
except Exception:
    print("NOT-JSON")' <<<"$rna_out"; }
    rm -f "$RN_C"/.git/tabularium-release-check*; rn_pin v0.9.0
    rna_run resume "$RN_C"; rna_r="$rna_out"
    rna_run startup "$RN_C"; rna_l="$(rna_line)"
    if [ "$rna_rc" -eq 0 ] && [ -z "$rna_r" ] && grep -qF 'v0.10.1' <<<"$rna_l" && grep -qF 'v0.9.0' <<<"$rna_l" \
       && grep -qF '/update' <<<"$rna_l" && [ "$(awk 'END { print NR }' <<<"$rna_out")" = "1" ]; then
      ok "(release-notice adapter: the first start prints one line naming both releases and /update; a resumed session nothing)"
    else miss "(release-notice adapter, minor gap (rc=$rna_rc, resume printed=${#rna_r} chars))" "$rna_out"; fi
    # adapter control and extras on a stub check: a patch gap, exit 0 with a minor gap, a name carrying more
    # than a release, and a missing check each print nothing, exit 0
    RNA_D="$RN_TMP/adapter"; mkdir -p "$RNA_D/checks" "$RNA_D/setup"
    printf '#!/usr/bin/env bash\nhere="$(cd "$(dirname "$0")/.." && pwd)"\n[ "${1:-}" = --daily ] || exit 9\ncat "$here/.fx-out"; exit "$(cat "$here/.fx-rc")"\n' > "$RNA_D/setup/release-notice.sh"
    rna_stub(){ printf '%s\n' "$1" > "$RNA_D/.fx-rc"; printf 'pinned=%s\nnewest=%s\ngap=%s\nstatus=ok\nreason=\n' "$2" "$3" "$4" > "$RNA_D/.fx-out"; rna_run startup "$RNA_D"; }
    rna_q=""
    rna_stub 1 v0.9.0 v0.10.1 minor;  [ -n "$rna_out" ] || rna_q="$rna_q stub-minor-silent"
    rna_stub 0 v0.10.0 v0.10.1 patch; [ -z "$rna_out" ] && [ "$rna_rc" -eq 0 ] || rna_q="$rna_q patch"
    rna_stub 0 v0.9.0 v0.10.1 minor;  [ -z "$rna_out" ] && [ "$rna_rc" -eq 0 ] || rna_q="$rna_q exit-0"
    rna_stub 1 v0.9.0 "v0.10.1 https://example.invalid/x" minor; [ -z "$rna_out" ] && [ "$rna_rc" -eq 0 ] || rna_q="$rna_q long-newest"
    rna_stub 1 "v0.9.0 https://example.invalid/x" v0.10.1 minor; [ -z "$rna_out" ] && [ "$rna_rc" -eq 0 ] || rna_q="$rna_q long-pinned"
    rm -f "$RNA_D/setup/release-notice.sh"; rna_run startup "$RNA_D"; [ -z "$rna_out" ] && [ "$rna_rc" -eq 0 ] || rna_q="$rna_q missing"
    if [ -z "$rna_q" ]; then
      ok "(release-notice adapter: a patch, an exit 0, a name carrying more than a release and a missing check print nothing, exit 0)"
    else miss "(release-notice adapter, quiet cases (wrong:$rna_q))"; fi
    # the worktree notice (ROADMAP F23), on a real git family and the real check.sh: a session starting in a
    # linked worktree of a care folder gets one fixed line, and the folder's path in context only; a resumed
    # one, the care folder itself and a worktree of a dev family get nothing
    RNW="$RN_TMP/wt-care"; mkdir -p "$RNW/checks" "$RNW/tools/claude-hooks"; : > "$RNW/CLAUDE.md"
    cp "$CHECK" "$RNW/checks/check.sh"; cp "$RNA" "$RNW/tools/claude-hooks/release-notice.py"
    fx_git -C "$RNW" init -q >/dev/null 2>&1; fx_git -C "$RNW" add -A >/dev/null 2>&1; fx_git -C "$RNW" commit -q -m fx >/dev/null 2>&1
    fx_git -C "$RNW" worktree add -q "$RNW/.claude/worktrees/w1" >/dev/null 2>&1; echo care > "$RNW/.tabularium-instance"
    rnw_run(){ rna_out="$(printf '{"source":"%s","cwd":"%s"}' "$1" "$2" | nogit HOME="$RN_HOME" CLAUDE_PROJECT_DIR="$RNW" python3 "$RNW/tools/claude-hooks/release-notice.py" 2>&1)"; rna_rc=$?; }
    rnw_run startup "$RNW/.claude/worktrees/w1"; rnw_l="$(python3 -c 'import json, sys
try:
    d = json.loads(sys.stdin.read()); c = d["hookSpecificOutput"]["additionalContext"]
    assert d["systemMessage"] in c and "/" not in d["systemMessage"]
    print("ok" if sys.argv[1] in c else "no-path")
except Exception:
    print("NOT-JSON")' "$(cd "$RNW" && pwd -P)" <<<"$rna_out")"; rnw_q=""
    [ "$rna_rc" -eq 0 ] && [ "$rnw_l" = ok ] || rnw_q="$rnw_q worktree:$rnw_l"
    rnw_run resume "$RNW/.claude/worktrees/w1"; [ -z "$rna_out" ] || rnw_q="$rnw_q resume"
    rnw_run startup "$RNW"; [ -z "$rna_out" ] || rnw_q="$rnw_q main"
    echo dev > "$RNW/.tabularium-instance"; rnw_run startup "$RNW/.claude/worktrees/w1"; [ -z "$rna_out" ] || rnw_q="$rnw_q dev"
    if [ -z "$rnw_q" ]; then
      ok "(release-notice adapter: a session starting in a care folder's worktree gets the worktree notice; resumed, the care folder itself and a dev worktree get none)"
    else miss "(release-notice adapter, worktree notice (wrong:$rnw_q))" "$rna_out"; fi
  fi
  [ ! -f "$RN_TMP/sleeper.pid" ] || kill "$(cat "$RN_TMP/sleeper.pid")" 2>/dev/null
  rm -rf "$RN_TMP"
fi

# Line endings: without .gitattributes, a checkout under core.autocrlf=true writes changed scripts as CRLF and
# bash dies on `set -uo pipefail\r`, so adoption, its installer and the printed rollback all fail. A
# synthetic source with the REAL .gitattributes and check.sh plus an extensionless hook is cloned with
# autocrlf on: no CR in either file, and check.sh runs. The control drops .gitattributes: both carry a CR and
# the same run fails — proof the fixture really converts. Every git call strips the inherited git environment.
if ! command -v git >/dev/null 2>&1; then
  skip line-endings "git absent — the line-ending bites were NOT run"
else
  eol_git(){ fx_git -c core.attributesFile=/dev/null "$@"; }
  for eol_arm in bite control; do
    e="$(mktemp -d)"; mkdir -p "$e/src/checks/git-hooks"
    cp "$CHECK" "$e/src/checks/check.sh"; printf '#!/bin/sh\nexit 0\n' > "$e/src/checks/git-hooks/pre-commit"
    [ "$eol_arm" = control ] || cp "$ROOT/.gitattributes" "$e/src/.gitattributes"
    { eol_git -C "$e/src" init -q && eol_git -C "$e/src" add -A && eol_git -C "$e/src" commit -qm fixture \
      && eol_git -c core.autocrlf=true clone -q --no-local "$e/src" "$e/co"; } >/dev/null 2>&1
    eol_cr="$(grep -l $'\r' "$e/co/checks/check.sh" "$e/co/checks/git-hooks/pre-commit" 2>/dev/null | awk 'END { print NR }')"
    env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE bash "$e/co/checks/check.sh" --release-name v1.2.3 >/dev/null 2>&1; eol_rc=$?
    case "$eol_arm:$eol_cr:$eol_rc" in
      bite:0:0) ok "(line endings: under core.autocrlf=true the real .gitattributes checks out LF and check.sh runs)" ;;
      control:2:[1-9]*) ok "(line endings, control: without .gitattributes the same clone writes CRLF and check.sh fails)" ;;
      *) miss "(line endings, $eol_arm: files with a CR=$eol_cr, check.sh rc=$eol_rc)" ;;
    esac
    rm -rf "${e:?}"
  done
fi
