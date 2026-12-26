#!/usr/bin/env bash
# Bite-tests: a guard is only real once it's proven to catch a KNOWN defect.
# One test plus one negative control per guard and per kept tool: the
# test injects the incident into a MINIMAL SYNTHETIC fixture (ADR-0038 — never a copy of the working
# tree, one --export walk of the tracked files aside; no real patient names, so this script is PII-free and portable to the public skeleton) and
# asserts the guard fires; the control is the same fixture without the defect, or the real-world
# false red, and must stay green. Extras cover a second incident class the pair cannot see; a few
# static lints guard the suite's own wiring. The retired guards' and one-shot tools' bites and the
# wider kept-details bites live in git history. The export gate's wider matrix
# runs only with --export (about a hundred synthetic exports): required before any export; CI runs it.
#
# What the suite bites beyond the board guards (checks/README.md → Guards owns those):
# each part's opening comment says it. The parts live in checks/selftest/ and are sourced into this shell
# in glob order (their NN- prefix sets it); a family is a part's name without NN- and .sh. lib.sh (the
# helpers and the live tree's own board) comes first; 55-export.sh sources export-matrix.sh under --export.
#
# Self-skips: every case that cannot run here prints one line, `SKIP  [<id>] (LOUD): <reason>`, and the closing
# summary lists the ids (a self-skip of the live board joins as `board-<guard>`). With `--expect-skips "<id> …"`
# any id outside that set fails the run; CI names its set in `.github/workflows/skeleton-check.yml`, the one
# home of that list. A local run may legitimately skip other things, so without the flag it only lists them.
#
# Usage: checks/selftest.sh [--export] [--expect-skips "<id> …"] [--only <family>]
set -uo pipefail
# A git hook exports GIT_DIR / GIT_INDEX_FILE (an absolute GIT_DIR in a linked worktree), and they override
# `git -C`: a fixture's `git init` or `git -C "$d" config` then writes into the CALLER's repository — the class
# that once flipped `core.bare` in the real one. Stripped once, here, before any case; the
# per-call `env -u` wrappers below stay as belts for code copied out of this file. Bitten in the git-env case.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY
EXPORT_MATRIX=0; EXPECT_SET=0; EXPECT_SKIPS=""
ST_ONLY=""
st_usage(){ echo 'usage: checks/selftest.sh [--export] [--expect-skips "<id> …"] [--only <family>]' >&2; exit 2; }
while [ $# -gt 0 ]; do
  case "$1" in
    --export) EXPORT_MATRIX=1 ;;
    --expect-skips) [ $# -ge 2 ] || st_usage; EXPECT_SET=1; EXPECT_SKIPS="$2"; shift ;;
    --only) [ $# -ge 2 ] && [ -n "$2" ] || st_usage; ST_ONLY="$2"; shift ;;
    # an unknown argument (a typo of --export) must not quietly run without the matrix
    *) st_usage ;;
  esac
  shift
done
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/checks/check.sh"
CONFIRMS="$ROOT/checks/confirms.sh"
pass=0; fail=0; unset P   # P names a report's column (ok/miss below); never inherited from the caller
echo "selftest env: $(uname -s) / bash ${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"
# the parts (header above); every name this driver adds is st_/ST_, so a part's short globals cannot clash
ST_PARTS="$ROOT/checks/selftest"
st_stop(){ echo "selftest: $1 — no bite was run" >&2; exit 2; }
[ "$EXPORT_MATRIX" -eq 0 ] || [ -z "$ST_ONLY" ] || [ "$ST_ONLY" = export ] \
  || st_stop "--export runs the export family's matrix, which --only $ST_ONLY leaves out"
for st_part in lib.sh export-matrix.sh; do   # the two parts sourced by name, not found by the glob
  [ -f "$ST_PARTS/$st_part" ] || st_stop "checks/selftest/$st_part is missing"
done
# `.` skips the rest of a part that does not parse, and all of one it cannot read, and the run would still end
# green: as one file, either stopped the whole suite
for st_part in "$ST_PARTS"/*.sh; do
  "$BASH" -n "$st_part" 2>/dev/null || st_stop "checks/selftest/${st_part##*/} does not parse or cannot be read"
done
st_fams=""; st_hit=0
for st_part in "$ST_PARTS"/[0-9][0-9]-*.sh; do
  [ -f "$st_part" ] || continue
  st_fam="${st_part##*/}"; st_fam="${st_fam#[0-9][0-9]-}"; st_fam="${st_fam%.sh}"
  st_fams="$st_fams $st_fam"; [ "$st_fam" != "$ST_ONLY" ] || st_hit=1
done
[ -n "$st_fams" ] || st_stop "no checks/selftest/NN-*.sh part found"
[ -z "$ST_ONLY" ] || [ "$st_hit" -eq 1 ] || st_stop "--only $ST_ONLY names no family; the families are:$st_fams"
. "$ST_PARTS/lib.sh"
for st_part in "$ST_PARTS"/[0-9][0-9]-*.sh; do
  st_fam="${st_part##*/}"; st_fam="${st_fam#[0-9][0-9]-}"; st_fam="${st_fam%.sh}"
  [ -z "$ST_ONLY" ] || [ "$st_fam" = "$ST_ONLY" ] || continue
  . "$st_part"
done

echo "--------"
# self-skips: listed on every run; with --expect-skips, an id outside the named set fails it
if [ "$EXPECT_SET" -eq 1 ]; then
  st_unexp="$(skip_unexpected "$SKIPPED" "$EXPECT_SKIPS")"
  if [ -n "$st_unexp" ]; then
    echo "SKIP  UNEXPECTED (outside --expect-skips \"$EXPECT_SKIPS\"):$st_unexp — make the case run here, or add its id to the set that caller names"
    fail=$((fail+1))
  fi
fi
echo "selftest: self-skipped:${SKIPPED:- none}"
echo "selftest: $pass passed, $fail failed$([ "$EXPORT_MATRIX" -eq 1 ] && echo ' (with the export gate matrix)')$([ -z "$ST_ONLY" ] || echo " (only: $ST_ONLY)")"
[ "$fail" -eq 0 ]
