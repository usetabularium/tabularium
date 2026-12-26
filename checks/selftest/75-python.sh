# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - every `tools/*/` and `evals/*/` `test_*.py` suite runs inside the suite, one process each, and a module that
#   runs no test, or skips them all, fails (bitten on a synthetic tree); CI runs this suite and keeps no list of
#   its own. The suites found must match `checks/PYTHON-SUITES` plus `-DEV`: one missing or one listed in neither
#   is red (bitten in a scratch tree with lists of its own, an export-shaped one staying green). The two hook matrices carry their own negative controls (a stub that allows everything, one that
#   never speaks).

# Python suites: every tools/*/ and evals/*/ test_*.py, each in its own process so one module's patches never
# reach another. The deep verifier logic for L13 and L15 lives there. A module that runs no test, or skips all of
# them, fails: a runner unittest cannot see once read as green. A passing module's own SKIP lines still print, so
# a check it could not run stays visible; -q keeps unittest's progress dots from gluing onto a notice. Colour stays
# off: coloured unittest output hides the skip count from the pattern. CI runs this suite and keeps no list of its own.
# The modules run at the same time, each its own process writing to its own file, and are then judged one by one
# in glob order, so the report reads as a serial run's would; the wall time is the slowest module's, not the sum.
# A background job starts with Ctrl-C ignored, which a hung module would keep: each module's Python takes Ctrl-C
# back itself (`python3 -m unittest` otherwise, with its import path pinned to the launch folder, as -m pins it),
# so a Ctrl-C still stops every module and runs its cleanup.
py_unittest='import os, signal, sys, unittest; sys.path[0] = os.getcwd(); signal.signal(signal.SIGINT, signal.default_int_handler); sys.argv[0] = "python3 -m unittest"; unittest.main(module=None)'
# py_suites root -> one SUITE line per module, py_ok and py_bad counted.
py_suites(){ local root="$1" s d mod ran skipped out rc n=0 i pids="" pd; py_ok=0; py_bad=0
  pd="$(mktemp -d)"
  for s in "$root"/tools/*/test_*.py "$root"/evals/*/test_*.py; do
    [ -e "$s" ] || continue
    n=$((n+1)); d="$(dirname "$s")"
    mod="$(basename "$(dirname "$d")").$(basename "$d").$(basename "$s" .py)"
    printf '%s\n' "$mod" > "$pd/$n.mod"
    ( cd "$root" && PYTHON_COLORS=0 python3 -c "$py_unittest" -q "$mod" > "$pd/$n.out" 2>&1; echo $? > "$pd/$n.rc" ) &
    pids="$pids $!"
  done
  for i in $pids; do wait "$i"; done
  i=0
  while [ "$i" -lt "$n" ]; do
    i=$((i+1)); mod="$(cat "$pd/$i.mod")"; out="$(cat "$pd/$i.out")"; rc="$(cat "$pd/$i.rc" 2>/dev/null)"; rc="${rc:-1}"
    ran="$(sed -n 's/^Ran \([0-9]*\) tests\{0,1\} in .*/\1/p' <<<"$out" | tail -1)"
    skipped="$(sed -n 's/^OK (.*skipped=\([0-9]*\).*/\1/p' <<<"$out" | tail -1)"
    if [ "$rc" -eq 0 ] && [ "${ran:-0}" -gt "${skipped:-0}" ]; then
      echo "SUITE OK  ($mod: $ran tests${skipped:+, $skipped skipped})"; py_ok=$((py_ok+1))
      sed -n 's/^SKIP[[:space:]]/      &/p' <<<"$out"
    else
      echo "SUITE FAIL ($mod: rc=$rc, ${ran:-0} tests ran, ${skipped:-0} skipped)"; sed 's/^/      /' <<<"$out"; py_bad=$((py_bad+1))
    fi
  done
  rm -rf "$pd"
  if [ "$n" -eq 0 ]; then echo "SUITE FAIL (no tools/*/ or evals/*/ test_*.py under $root)"; py_bad=$((py_bad+1)); fi
}
# The runner finds suites by glob, so a deleted, renamed or moved test file once meant one suite fewer and every
# line green. checks/PYTHON-SUITES names the suites that ship, checks/PYTHON-SUITES-DEV the development tree's own
# (absent from an export, whose folders are absent too): a listed suite not found is red, and so is a found one
# listed in neither, so the lists cannot fall behind. Plain bash, so it runs where python3 does not.
# py_suite_list root -> SUITE lines, psl_bad counted.
py_suite_list(){ local root="$1" listed found m; psl_bad=0
  if [ ! -f "$root/checks/PYTHON-SUITES" ]; then
    echo "SUITE FAIL (checks/PYTHON-SUITES is missing: restore it — it names the Python suites this run must find)"; psl_bad=1; return
  fi
  listed="$(cat "$root/checks/PYTHON-SUITES" "$root/checks/PYTHON-SUITES-DEV" 2>/dev/null \
    | sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' | LC_ALL=C sort -u)"
  found="$(cd "$root" && for m in tools/*/test_*.py evals/*/test_*.py; do [ -e "$m" ] && printf '%s\n' "$m"; done | LC_ALL=C sort -u)"
  for m in $(LC_ALL=C comm -23 <(printf '%s\n' "$listed") <(printf '%s\n' "$found")); do
    echo "SUITE FAIL (listed but not found: $m — restore it, or drop its line from the suite list in the same change)"; psl_bad=$((psl_bad+1))
  done
  for m in $(LC_ALL=C comm -13 <(printf '%s\n' "$listed") <(printf '%s\n' "$found")); do
    echo "SUITE FAIL (found but not listed: $m — add it to checks/PYTHON-SUITES, or to checks/PYTHON-SUITES-DEV if its folder does not ship)"; psl_bad=$((psl_bad+1))
  done
  [ "$psl_bad" -eq 0 ] && echo "SUITE OK  (every listed Python suite found, none unlisted: $(printf '%s\n' "$found" | sed '/^$/d' | wc -l | tr -d ' ') suites)"
  return 0
}
# … its bite, in a scratch tree with lists of its own (so it bites the same in a public copy, which has no DEV list)
# and an empty stand-in for each listed suite: the tree is green; one expected suite removed from either list's set,
# one unlisted added, or the list itself gone turns it red, naming the file; an export-shaped tree (no DEV list, no
# DEV-only folder) stays green.
psl_d="$(mktemp -d)"; mkdir -p "$psl_d/checks"
printf '# synthetic shipped list\ntools/shipped/test_one.py\n\nevals/harness/test_two.py  # trailing note\n' > "$psl_d/checks/PYTHON-SUITES"
printf '# synthetic dev list\ntools/devonly/test_three.py\n' > "$psl_d/checks/PYTHON-SUITES-DEV"
for psl_f in tools/shipped/test_one.py evals/harness/test_two.py tools/devonly/test_three.py; do
  mkdir -p "$psl_d/$(dirname "$psl_f")"; : > "$psl_d/$psl_f"
done
psl_bad_cases=""
py_suite_list "$psl_d" >/dev/null; [ "$psl_bad" -eq 0 ] || psl_bad_cases="$psl_bad_cases intact-tree-red"
for psl_gone in evals/harness/test_two.py tools/devonly/test_three.py; do
  mv "$psl_d/$psl_gone" "$psl_d/$psl_gone.moved"
  psl_out="$(py_suite_list "$psl_d"; echo "psl_bad=$psl_bad")"
  { grep -qxF "SUITE FAIL (listed but not found: $psl_gone — restore it, or drop its line from the suite list in the same change)" <<<"$psl_out" \
    && grep -qx 'psl_bad=1' <<<"$psl_out"; } || psl_bad_cases="$psl_bad_cases removed:$psl_gone"
  mv "$psl_d/$psl_gone.moved" "$psl_d/$psl_gone"
done
mkdir -p "$psl_d/tools/newtool"; : > "$psl_d/tools/newtool/test_new.py"
psl_out="$(py_suite_list "$psl_d"; echo "psl_bad=$psl_bad")"
{ grep -qF 'SUITE FAIL (found but not listed: tools/newtool/test_new.py' <<<"$psl_out" && grep -qx 'psl_bad=1' <<<"$psl_out"; } \
  || psl_bad_cases="$psl_bad_cases unlisted-not-red"
rm -rf "$psl_d/tools/newtool"
mv "$psl_d/checks/PYTHON-SUITES" "$psl_d/checks/PYTHON-SUITES.gone"
psl_out="$(py_suite_list "$psl_d"; echo "psl_bad=$psl_bad")"
grep -qF 'SUITE FAIL (checks/PYTHON-SUITES is missing' <<<"$psl_out" || psl_bad_cases="$psl_bad_cases no-list-not-red"
mv "$psl_d/checks/PYTHON-SUITES.gone" "$psl_d/checks/PYTHON-SUITES"
rm -rf "$psl_d/checks/PYTHON-SUITES-DEV" "$psl_d/tools/devonly"
py_suite_list "$psl_d" >/dev/null; [ "$psl_bad" -eq 0 ] || psl_bad_cases="$psl_bad_cases export-shape-red"
rm -rf "$psl_d"
if [ -z "$psl_bad_cases" ]; then ok "(expected Python suites: a suite removed from either list's set, an unlisted one or a missing list turns the runner red; an intact or export-shaped tree stays green)"
else miss "(expected Python suites:$psl_bad_cases)"; fi
py_suite_list "$ROOT"; [ "$psl_bad" -eq 0 ] && pass=$((pass+1)) || fail=$((fail+psl_bad))
if command -v python3 >/dev/null 2>&1; then
  # … its bite, on a synthetic tree: one good module passes, its SKIP notices shown (one flushed right after a passing
  # test's progress dot) and its other output not, while each kind of bad one fails, naming the test that failed
  # however much the test printed; a tree with no suites fails too. The same tree runs again with colours forced on,
  # which can only bite on a Python that colours (3.14).
  py_d="$(mktemp -d)"; mkdir -p "$py_d/tools/good" "$py_d/tools/empty" "$py_d/tools/skips" "$py_d/tools/broken" "$py_d/evals/red"
  printf 'import unittest\nclass T(unittest.TestCase):\n    def test_a_passes(self): pass\n    def test_b_flushes(self): print("SKIP  D1 (LOUD): flushed", flush=True)\n    def test_ok(self): print("chatter"); print("SKIPPED_DUPLICATE is expected"); print("SKIP  D0 (LOUD): notice")\n    def test_skip(self): self.skipTest("x")\n' > "$py_d/tools/good/test_good.py"
  printf 'print("a runner of its own")\n' > "$py_d/tools/empty/test_empty.py"
  printf 'import unittest\nclass T(unittest.TestCase):\n    def test_skip(self): self.skipTest("x")\n' > "$py_d/tools/skips/test_skips.py"
  printf 'import no_such_module_here\n' > "$py_d/tools/broken/test_broken.py"
  printf 'import unittest\nclass T(unittest.TestCase):\n    def test_named_in_the_report(self):\n        for i in range(99): print(i)\n        self.fail("x")\n' > "$py_d/evals/red/test_red.py"
  py_log="$(py_suites "$py_d"; echo "py_ok=$py_ok py_bad=$py_bad")"
  py_colour="$(export PYTHON_COLORS=1; py_suites "$py_d"; echo "py_ok=$py_ok py_bad=$py_bad")"
  py_none="$(py_suites "$py_d/nothing-here"; echo "py_ok=$py_ok py_bad=$py_bad")"
  if grep -qF 'SUITE OK  (tools.good.test_good: 4 tests, 1 skipped)' <<<"$py_log" \
     && grep -qx 'py_ok=1 py_bad=4' <<<"$py_log" && grep -qx 'py_ok=0 py_bad=1' <<<"$py_none" \
     && grep -qx '      SKIP  D0 (LOUD): notice' <<<"$py_log" && grep -qx '      SKIP  D1 (LOUD): flushed' <<<"$py_log" \
     && ! grep -qE 'chatter|SKIPPED_DUPLICATE' <<<"$py_log" \
     && grep -q '^ *FAIL: test_named_in_the_report' <<<"$py_log" \
     && grep -qF 'SUITE OK  (tools.good.test_good: 4 tests, 1 skipped)' <<<"$py_colour" \
     && grep -qx 'py_ok=1 py_bad=4' <<<"$py_colour"; then
    ok "(Python suite runner: a good module passes and shows its SKIP notice; no tests, all skipped, an import error and a red test fail, the red test named, colours on or off; no suites at all fails)"
  else
    echo "BITE  MISS (Python suite runner)"; echo "$py_log" | tail -20 | sed 's/^/      /'; echo "$py_colour" | tail -20 | sed 's/^/      /'; echo "$py_none" | sed 's/^/      /'; fail=$((fail+1))
  fi
  rm -rf "$py_d"
  py_suites "$ROOT"; pass=$((pass+py_ok)); fail=$((fail+py_bad))
else
  skip python-suites "python3 absent — the tools/ and evals/ unit suites were NOT run"
fi
