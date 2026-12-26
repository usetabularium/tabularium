# Sourced by checks/selftest.sh, in its shell (never run on its own).
# L19 / L20 — the instance model (ADR-0050): DEV never holds a record; CARE is a pull-only checkout of a
# release tag plus the records. L20 derives the mode from which RECORD-SET paths exist (the marker only
# asserts it); L19 holds CARE's "never edits a tracked file". Fixtures are synthetic; the git ones build a
# BARE origin, push tagged releases, clone and detach at the fetched tag. Every git call strips the
# inherited git environment: under the pre-commit hook GIT_DIR/GIT_INDEX_FILE override `git -C` and once
# wrote into the REAL repository (core.bare flipped). Every fixture clone in this suite passes --no-local: it
# goes through git's transport, as a clone from a real remote does, instead of copying object files, and a
# repository just committed or pushed to may be packing itself in a detached maintenance process that a
# file copy can race into a clone missing objects.
# a record-free product tree: CLAUDE.md + checks/ + the real RECORD-SET and .gitignore (not mk(): the
# ignore-mirror check needs them)
inst_mk(){ local d; d="$(mktemp -d)"; : > "$d/CLAUDE.md"; mkdir -p "$d/checks"
  cp "$ROOT/checks/RECORD-SET" "$d/checks/RECORD-SET"; cp "$ROOT/.gitignore" "$d/.gitignore"; echo "$d"; }
inst_mkgit(){ local d; d="$(inst_mk)"
  inst_git -C "$d" init -q >/dev/null 2>&1
  inst_git -C "$d" config user.email t@t.test; inst_git -C "$d" config user.name tester
  inst_git -C "$d" config commit.gpgsign false
  inst_git -C "$d" config core.hooksPath "$d/.git/hooks"   # never inherit a global hooksPath
  echo "$d"; }
# a CARE instance built the way a real one is: bare origin ← two tagged releases ← clone ← detach at the
# fetched tag, plus the untracked checks/CARE-RELEASE pin. Returns the CLONE; its parent temp dir holds
# origin+seed and is what inst_rm reaps.
inst_mkcare(){ local d o s w; d="$(mktemp -d)"; o="$d/origin.git"; s="$d/seed"; w="$d/care"
  inst_git init -q --bare "$o" >/dev/null 2>&1; inst_git -C "$o" symbolic-ref HEAD refs/heads/main
  mkdir -p "$s/checks"; : > "$s/CLAUDE.md"
  cp "$ROOT/checks/RECORD-SET" "$s/checks/RECORD-SET"; cp "$ROOT/.gitignore" "$s/.gitignore"
  inst_git -C "$s" init -q >/dev/null 2>&1; inst_git -C "$s" symbolic-ref HEAD refs/heads/main
  inst_git -C "$s" config user.email t@t.test; inst_git -C "$s" config user.name tester
  inst_git -C "$s" config commit.gpgsign false; inst_git -C "$s" config core.hooksPath "$s/.git/hooks"
  inst_git -C "$s" add -A >/dev/null 2>&1; inst_git -C "$s" commit -q -m "release v0" >/dev/null 2>&1
  inst_git -C "$s" tag v1.0.0 >/dev/null 2>&1
  printf 'synthetic second release\n' > "$s/RELEASE-NOTES.md"
  inst_git -C "$s" add -A >/dev/null 2>&1; inst_git -C "$s" commit -q -m "release v1" >/dev/null 2>&1
  inst_git -C "$s" tag v1.1.0 >/dev/null 2>&1
  inst_git -C "$s" push -q "$o" main --tags >/dev/null 2>&1
  inst_git clone -q --no-local "$o" "$w" >/dev/null 2>&1
  inst_git -C "$w" config user.email t@t.test; inst_git -C "$w" config user.name tester
  inst_git -C "$w" config commit.gpgsign false; inst_git -C "$w" config core.hooksPath "$w/.git/hooks"
  inst_git -C "$w" checkout -q --detach v1.1.0 >/dev/null 2>&1
  valid_profile "$w/patients/szinst/profile.md"
  echo care > "$w/.tabularium-instance"
  echo v1.1.0 > "$w/checks/CARE-RELEASE"
  echo "$w"; }
# teardown climbs one level, and `dirname` of an empty string is `.` (the REAL repository under this
# script's cwd): refuse anything that is not the absolute `<mktemp -d>/care` shape built above
inst_rm(){
  case "${1:-}" in
    /*/care) rm -rf "$(dirname "$1")" ;;
    *) miss "(instance fixtures: refusing to remove '${1:-<empty>}' — not a fixture path)" ;;
  esac; }
# green AND says so: a mode that passes must announce what it derived (a silent green is a guard that
# examined nothing)
inst_pass_says(){ # dir pattern label
  local d="$1" pat="$2" label="$3" out rc
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q "$pat" <<<"$out"; then ok "($label): green and announced"
  else miss "($label): expected rc=0 + /$pat/, got rc=$rc" "$out"; fi; }

if command -v git >/dev/null 2>&1; then
  # L20: a DEV tree holding a record category reds (the mis-marked direction the derived mode exists for);
  # the clean twin is the same tree record-free
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"; valid_profile "$d/patients/szinst/profile.md"
  assert_fail "$d" L20 "L20: dev tree holding patients/"
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"
  inst_pass_says "$d" 'L20 instance: dev — record-free.*ignore-mirror verified' "L20: dev, record-free (clean twin)"; rm -rf "$d"
  # L20's record-shape scan reads the INDEX as well as the disk, because the index is what a commit
  # carries. Each of its blind spots reds: a record-shaped path staged and then deleted from disk, one
  # staged under a NESTED .claude/ that the disk scan prunes, and a handle holding a `"`, which git C-quotes
  # unless the index is read with -z. The clean twin keeps the nested path on disk but unstaged, beside a
  # staged template scaffold, one of its names holding a `"` (a quoted path must not slip out of the exemption).
  l20_idx_fx(){ # case -> a dev fixture
    local d; d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"
    case "$1" in
      staged-gone) valid_profile "$d/x/patients/szinst/profile.md"; inst_git -C "$d" add -A >/dev/null 2>&1; rm -rf "$d/x" ;;
      quoted)      valid_profile "$d/x/patients/sz\"inst/profile.md"; inst_git -C "$d" add -A >/dev/null 2>&1; rm -rf "$d/x" ;;
      nested)      valid_profile "$d/x/.claude/patients/szinst/profile.md"; inst_git -C "$d" add -A >/dev/null 2>&1 ;;
      twin)        mkdir -p "$d/_templates/person/med/sources"; : > "$d/_templates/person/med/sources/README.md"; : > "$d/_templates/person/med/sources/a\"b.md"
                   inst_git -C "$d" add -A >/dev/null 2>&1; valid_profile "$d/x/.claude/patients/szinst/profile.md" ;;
    esac; echo "$d"; }
  l20_idx_red(){ # dir -> 0 when the record-shape red fired (a here-string: the board exits red, and pipefail)
    local out; out="$(bash "$CHECK" "$1" 2>&1)"
    grep -q 'FAIL \[L20\] marked dev but [0-9]* path(s) match a record shape' <<<"$out"; }
  for _c in staged-gone nested quoted; do
    d="$(l20_idx_fx "$_c")"
    if l20_idx_red "$d"; then ok "(L20: dev, record shape in the index only — $_c)"
    else miss "(L20: dev, record shape in the index only — $_c: no record-shape red)" "$(bash "$CHECK" "$d" 2>&1)"; fi
    rm -rf "$d"
  done
  d="$(l20_idx_fx twin)"
  inst_pass_says "$d" 'L20 instance: dev — record-free (record-shape scan clean, disk and index' "L20: dev, nested .claude record shape unstaged, template scaffold staged (clean twin)"; rm -rf "$d"
  # Four more, each with its twin:
  #  (a) the hook's own index: a record staged only in an alternate index (GIT_INDEX_FILE) and gone
  #      from disk blocks that commit through a real pre-commit hook; twin — the same alternate index,
  #      but the commit uses the default one, which goes through;
  #  (b) a hit only the index has is counted, never named: a private-mode profile staged, then deleted,
  #      reds without its handle; twin — a hit on disk (the nested case) is still named;
  #  (c) a name holding a line break, staged then deleted, still reds as one hit;
  #  (d) a checkout git calls bare (core.bare true) reds once with the fix; twin — the record-free clean
  #      twin above.
  l20_altgit(){ local i="$1"; shift; env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY GIT_INDEX_FILE="$i" git "$@"; }
  l20_alt_fx(){ # -> a dev fixture whose pre-commit hook runs the board; record staged only in .git/alt
    local d; d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"
    printf '#!/bin/sh\nexec bash "%s" "$(git rev-parse --show-toplevel)"\n' "$CHECK" > "$d/.git/hooks/pre-commit"; chmod +x "$d/.git/hooks/pre-commit"
    inst_git -C "$d" add CLAUDE.md >/dev/null 2>&1
    valid_profile "$d/x/patients/szinst/profile.md"; l20_altgit "$d/.git/alt" -C "$d" add -A >/dev/null 2>&1; rm -rf "$d/x"
    echo "$d"; }
  l20_alt_commit(){ # dir [alt|default] -> rc of the commit
    if [ "$2" = alt ]; then l20_altgit "$1/.git/alt" -C "$1" commit -q -m t >/dev/null 2>&1; else inst_git -C "$1" commit -q -m t >/dev/null 2>&1; fi; }
  d="$(l20_alt_fx)"
  if ! l20_alt_commit "$d" alt && ! inst_git -C "$d" rev-parse -q --verify HEAD >/dev/null 2>&1; then ok "(L20: record staged only in the commit's own index blocks it at the hook)"
  else miss "(L20: a commit from an alternate index carrying a record went through)"; fi; rm -rf "$d"
  d="$(l20_alt_fx)"
  if l20_alt_commit "$d" default; then echo "CLEAN OK  (L20: the same alternate index, committing from the default one goes through)"; pass=$((pass+1))
  else echo "CLEAN FAIL (L20: a commit from a clean default index was blocked by a record in another index)"; fail=$((fail+1)); fi; rm -rf "$d"
  l20_priv_fx(){ local d; d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"
    valid_profile "$d/x/patients/szprivx/profile.md"; pm_mark "$d/x/patients/szprivx/profile.md"
    inst_git -C "$d" add -A >/dev/null 2>&1; rm -rf "$d/x"; echo "$d"; }
  d="$(l20_priv_fx)"; out="$(bash "$CHECK" "$d" 2>&1)"
  if grep -q 'match a record shape.*1 staged but gone from disk (names withheld' <<<"$out" && ! grep -q szprivx <<<"$out"; then ok "(L20: a private profile staged then deleted reds, counted, its handle withheld)"
  else miss "(L20: staged-then-deleted private profile — expected a counted red with no handle)" "$out"; fi; rm -rf "$d"
  d="$(l20_idx_fx nested)"; out="$(bash "$CHECK" "$d" 2>&1)"
  if grep -q 'match a record shape.*x/\.claude/patients/szinst/profile\.md' <<<"$out" && ! grep -q 'names withheld' <<<"$out"; then echo "CLEAN OK  (L20: a hit on disk is still named)"; pass=$((pass+1))
  else echo "CLEAN FAIL (L20: a hit on disk was not named)"; echo "$out" | sed 's/^/      /'; fail=$((fail+1)); fi; rm -rf "$d"
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"; valid_profile "$d/x/patients/sz
inst/profile.md"
  inst_git -C "$d" add -A >/dev/null 2>&1; rm -rf "$d/x"
  if l20_idx_red "$d"; then ok "(L20: a staged name holding a line break reds)"
  else miss "(L20: a staged name holding a line break passed)" "$(bash "$CHECK" "$d" 2>&1)"; fi; rm -rf "$d"
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"; inst_git -C "$d" config core.bare true
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'FAIL \[L20\] git reports this checkout as bare.*git config core.bare false' <<<"$out"; then ok "(L20: a checkout git calls bare reds once, with the fix)"
  else miss "(L20: core.bare true — expected the bare red, rc=$rc)" "$out"; fi; rm -rf "$d"
  # L19: a modified tracked file in CARE reds; the clean twin is a clone at its adopted release, records only
  w="$(inst_mkcare)"; echo x >> "$w/CLAUDE.md"; assert_fail "$w" L19 "L19: CARE modified a tracked file"; inst_rm "$w"
  # L19's two remedies: an edited tracked file is told to revert; a path not in the
  # adopted release — untracked, staged new, intent-to-add, the new side of a rename — may be a misfiled
  # record and is told never to delete it; when one path shows both ways (`git rm --cached`) only that remedy
  # prints; a name holding " -> " is one path, never split (a split could pass it green). The clean
  # twin is the CARE clone above, green.
  l19_has(){ grep -qF "$1" <<<"$2"; }
  l19_nd="never delete it: ask the operator whose it is"
  w="$(inst_mkcare)"
  echo x >> "$w/CLAUDE.md"
  mkdir -p "$w/stray" "$w/tools"; printf 'synthetic\n' > "$w/stray/scan.pdf"
  printf 'synthetic\n' > "$w/tools/staged-new.md"; inst_git -C "$w" add tools/staged-new.md
  printf 'synthetic\n' > "$w/tools/ita.md"; inst_git -C "$w" add -N tools/ita.md
  inst_git -C "$w" mv RELEASE-NOTES.md notes-renamed.md
  printf 'synthetic\n' > "$w/tools/.DS_Store -> .DS_Store"
  printf 'synthetic\n' > "$w/stray/line"$'\n'"break.txt"
  printf 'synthetic\n' > "$w/stray/\"quoted\" name.pdf"; printf 'synthetic\n' > "$w/-leading.pdf"
  mkdir -p "$w/newdir/sub"; printf 'synthetic\n' > "$w/newdir/sub/file.pdf"
  printf 'synthetic\n' > "$w/stray/ctl"$'\001'"byte.pdf"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  l19_ok=1
  l19_has "not in the adopted release: stray/line?break.txt — $l19_nd" "$out" || { l19_ok=0; echo "      missing never-delete line: a name with a line break"; }
  for _q in stray/scan.pdf tools/staged-new.md tools/ita.md notes-renamed.md "tools/.DS_Store -> .DS_Store" \
            'stray/"quoted" name.pdf' -leading.pdf newdir/sub/file.pdf 'stray/ctl?byte.pdf'; do
    l19_has "FAIL [L19] new path outside the record set, not in the adopted release: $_q — $l19_nd" "$out" || { l19_ok=0; echo "      missing never-delete line: $_q"; }
    l19_has "change outside the record set: $_q —" "$out" && { l19_ok=0; echo "      revert remedy on a new path: $_q"; }
  done
  for _q in CLAUDE.md RELEASE-NOTES.md; do
    l19_has "FAIL [L19] working-tree change outside the record set: $_q — CARE never edits a tracked file (ADR-0050); revert it here" "$out" || { l19_ok=0; echo "      missing revert line: $_q"; }
    l19_has "not in the adopted release: $_q —" "$out" && { l19_ok=0; echo "      never-delete remedy on a tracked edit: $_q"; }
  done
  if [ "$rc" -ne 0 ] && [ "$l19_ok" -eq 1 ]; then
    ok "(L19: tracked edits are told to revert; untracked, staged-new, intent-to-add, renamed-to, nested, quoted, dash-led, control-byte and \" -> \"-named paths are told never to delete)"
  else miss "(L19 remedy split, rc=$rc)" "$(grep 'L19' <<<"$out")"; fi; inst_rm "$w"
  w="$(inst_mkcare)"; inst_git -C "$w" rm -q --cached RELEASE-NOTES.md
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && l19_has "not in the adopted release: RELEASE-NOTES.md — $l19_nd" "$out" \
     && ! l19_has "change outside the record set: RELEASE-NOTES.md" "$out"; then
    ok "(L19: a path both removed from the index and on disk gets only the never-delete remedy)"
  else miss "(L19 git rm --cached, rc=$rc)" "$(grep 'L19' <<<"$out")"; fi; inst_rm "$w"
  # While a person is in private mode, a new path's NAME is withheld and counted — a stray file name can carry
  # the identifier, and a product path has no owner for the locator rule to withhold by. Clean twin: the same
  # stray with no private-mode person is named, in the remedy-split bite above.
  # An intent-to-add file then moved away (status ` D`, not in HEAD) stays withheld too, and a tracked edit's
  # product name still prints.
  w="$(inst_mkcare)"; valid_profile "$w/patients/szpriv/profile.md"; printf -- '- Private mode: on ⟨never-API⟩\n' >> "$w/patients/szpriv/profile.md"
  mkdir -p "$w/stray"; printf 'synthetic\n' > "$w/stray/Qqzyx 99887766554 discharge.pdf"
  printf 'synthetic\n' > "$w/stray/Qqzyx 11223344556 letter.pdf"; inst_git -C "$w" add -N "stray/Qqzyx 11223344556 letter.pdf"
  mkdir -p "$w/patients/szpriv/med/_inbox"; mv "$w/stray/Qqzyx 11223344556 letter.pdf" "$w/patients/szpriv/med/_inbox/"
  echo x >> "$w/CLAUDE.md"
  # another guard must not disclose it either: a library file whose name carries the identifier and whose
  # text names a person reaches L5's library scan
  mkdir -p "$w/reference-library"; printf 'note about szinst here\n' > "$w/reference-library/Qqzyx-77665544332.md"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && l19_has "FAIL [L19] 2 new path(s) outside the record set, not in the adopted release — names withheld while private mode is in use" "$out" \
     && l19_has "referenced inside the shared reference-library/ in 1 line(s) — file names and lines withheld while private mode is in use" "$out" \
     && ! l19_has "77665544332" "$out" \
     && l19_has "FAIL [L19] 1 new path(s) still listed by git but gone from disk — names withheld" "$out" \
     && l19_has "FAIL [L19] working-tree change outside the record set: CLAUDE.md" "$out" \
     && ! l19_has "99887766554" "$out" && ! l19_has "11223344556" "$out" && ! l19_has "Qqzyx" "$out"; then
    ok "(L19/L5: with a private-mode person present, new paths' names are withheld and counted, a moved intent-to-add one too, and L5's library hits too; a tracked edit is still named)"
  else miss "(L19 private-mode withholding, rc=$rc)" "$(grep -E 'L19|L5|99887766554|11223344556|77665544332|Qqzyx' <<<"$out")"; fi; inst_rm "$w"
  # clean twin for L5: with no private-mode person the library hit is printed whole, file name included
  w="$(inst_mkcare)"; mkdir -p "$w/reference-library"; printf 'note about szinst here\n' > "$w/reference-library/Qqzyx-77665544332.md"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && l19_has "reference-library/Qqzyx-77665544332.md:1:note about szinst here" "$out"; then
    ok "(L5: with no private-mode person a library hit prints whole — the twin the withholding is measured against)"
  else miss "(L5 library twin, rc=$rc)" "$(grep L5 <<<"$out")"; fi; inst_rm "$w"
  # a private-mode person whose folder name holds a line break is still seen (the people are enumerated with
  # a quoted glob, as L10 does, not by splitting find output on line breaks)
  w="$(inst_mkcare)"; valid_profile "$w/patients/szp"$'\n'"riv/profile.md"; printf -- '- Private mode: on ⟨never-API⟩\n' >> "$w/patients/szp"$'\n'"riv/profile.md"
  mkdir -p "$w/stray"; printf 'synthetic\n' > "$w/stray/Qqzyx 55443322110 scan.pdf"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && ! l19_has "55443322110" "$out" && l19_has "names withheld while private mode is in use" "$out"; then
    ok "(locator rule: a private-mode person whose folder name holds a line break still turns withholding on)"
  else miss "(private-mode folder with a line break, rc=$rc)" "$(grep -E 'L19|55443322110' <<<"$out")"; fi; inst_rm "$w"
  # A staged new file then moved away as the remedy says (`AD`) is told how to unstage it, and once unstaged
  # the board is green again — a care session has a way back.
  w="$(inst_mkcare)"; mkdir -p "$w/stray"; printf 'synthetic\n' > "$w/stray/scan2.pdf"; inst_git -C "$w" add stray/scan2.pdf
  mkdir -p "$w/_archive"; mv "$w/stray/scan2.pdf" "$w/_archive/"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  inst_git -C "$w" rm -q --cached stray/scan2.pdf
  out2="$(bash "$CHECK" "$w" 2>&1)"; rc2=$?
  if [ "$rc" -ne 0 ] && l19_has "FAIL [L19] new path still listed by git but gone from disk: stray/scan2.pdf — unstage it with git rm --cached" "$out" \
     && [ "$rc2" -eq 0 ] && [ -f "$w/_archive/scan2.pdf" ]; then
    ok "(L19: a staged file moved away is told how to unstage it, and the board is green once it is)"
  else miss "(L19 staged-then-moved, rc=$rc then rc=$rc2)" "$({ echo "$out"; echo "$out2"; } | grep L19)"; fi; inst_rm "$w"
  # git status failing is a red, never a clean working tree (the status code rides through a pipe and a parse)
  w="$(inst_mkcare)"; printf 'not an index\n' > "$w/.git/index"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && l19_has "FAIL [L19] git status failed (rc=" "$out" && ! l19_has "working tree carries only record-set paths" "$out"; then
    ok "(L19: a failing git status reds, never reads as a clean working tree)"
  else miss "(L19 git status failure, rc=$rc)" "$(grep -E 'L19|L20' <<<"$out")"; fi; inst_rm "$w"
  w="$(inst_mkcare)"; inst_pass_says "$w" 'L19 CARE anchor: HEAD = pinned release v1\.1\.0, reachable from origin' "L19/L20: CARE clone at its adopted release, records only"; inst_rm "$w"
  # L19 break-glass (`checks/CARE-EXCEPTION`): a valid ticket turns a tracked edit into a LOUD yellow and says
  # the hatch is open; the same ticket expired reds. Its window arithmetic shares L20's date helper, so a
  # change that drops that helper reds here.
  ce_day(){ date -u -v"$1"d +%F 2>/dev/null || date -u -d "$1 days" +%F 2>/dev/null; }
  ce_t="$(ce_day +0)"; ce_p3="$(ce_day +3)"; ce_m5="$(ce_day -5)"; ce_m1="$(ce_day -1)"
  w="$(inst_mkcare)"; echo x >> "$w/CLAUDE.md"
  printf 'reason: synthetic renderer fault\ndate: %s\nexpires: %s\n' "$ce_t" "$ce_p3" > "$w/checks/CARE-EXCEPTION"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  printf 'reason: synthetic renderer fault\ndate: %s\nexpires: %s\n' "$ce_m5" "$ce_m1" > "$w/checks/CARE-EXCEPTION"
  out2="$(bash "$CHECK" "$w" 2>&1)"; rc2=$?
  if [ -n "$ce_p3" ] && [ "$rc" -eq 0 ] && grep -qF 'L19 EXCEPTION OPEN (LOUD)' <<<"$out" && ! grep -q 'command not found' <<<"$out" \
     && [ "$rc2" -ne 0 ] && grep -qF "FAIL [L19] checks/CARE-EXCEPTION EXPIRED on $ce_m1" <<<"$out2"; then
    ok "(L19: a valid break-glass ticket opens the hatch on a tracked edit; the same ticket expired reds)"
  else miss "(L19 break-glass — valid rc=$rc, expired rc=$rc2)" "$({ echo "$out"; echo "$out2"; } | tail -8)"; fi; inst_rm "$w"
  # L20: a linked worktree of a CARE checkout reds, and its refusal leads with the care remedy — the
  # client can open care sessions there by default, and "do the work in DEV" alone strands one
  w="$(inst_mkcare)"; inst_git -C "$w" worktree add -q --detach "$w/.claude/worktrees/wt" >/dev/null 2>&1
  out="$(bash "$CHECK" "$w/.claude/worktrees/wt" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'FAIL \[L20\] linked worktree of a CARE instance' <<<"$out" \
     && grep -q 'Record work: stop, and ask the operator to start a new session in the main care folder' <<<"$out"; then ok "(L20: CARE worktree refused, care remedy named)"
  else miss "(L20: CARE worktree — expected L20 red naming the care remedy, rc=$rc)" "$out"; fi; inst_rm "$w"
  # L20: an unknown marker reds, naming dev | care (an old `migration:` one included, ADR-0050 point 14)
  # — on a records-bearing CARE clone, so a marker read as `care` whenever records exist fails here;
  # the record-free case is the pre-push agreement bite.
  w="$(inst_mkcare)"; echo 'staging' > "$w/.tabularium-instance"
  out="$(bash "$CHECK" "$w" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -qF "FAIL [L20] unknown instance marker 'staging' — expected dev | care" <<<"$out"; then
    ok "(L20: an unknown marker reds on a records-bearing CARE clone)"
  else miss "(L20: unknown marker on a CARE clone — rc=$rc)" "$(tail -6 <<<"$out")"; fi; inst_rm "$w"
  # L20, DEV: the top-level `_inbox/` left the record set but stays ignored by its root rule
  # (ADR-0030 point 7). Ordinary staging ignores a stray file there and the board stays green;
  # a record-shaped path still reds L20's shape scan. NEGATIVE CONTROL: restoring the old
  # `tooling _inbox/` line in the fixture makes the same record-shaped path go green — the blind
  # spot that line made.
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"; mkdir -p "$d/_inbox"; printf 'synthetic scan\n' > "$d/_inbox/scan.pdf"
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  st="$(inst_git -C "$d" status --porcelain -uall 2>/dev/null)"
  if [ "$rc" -eq 0 ] && grep -q 'L20 instance: dev — record-free' <<<"$out" && inst_git -C "$d" check-ignore -q _inbox/scan.pdf \
     && ! grep -qF '_inbox' <<<"$st"; then ok "(L20: a stray _inbox/scan.pdf in DEV is ignored — never staged — and the board stays green)"
  else miss "(L20: DEV stray under _inbox/ — rc=$rc, status='$st')" "$out"; fi; rm -rf "$d"
  d="$(inst_mkgit)"; echo dev > "$d/.tabularium-instance"; valid_profile "$d/_inbox/patients/szinbox/profile.md"
  out="$(bash "$CHECK" "$d" 2>&1)"; rc=$?
  printf 'tooling _inbox/\n' >> "$d/checks/RECORD-SET"
  mout="$(bash "$CHECK" "$d" 2>&1)"; mrc=$?
  if [ "$rc" -ne 0 ] && grep -q 'FAIL \[L20\].*_inbox/patients/szinbox/profile.md' <<<"$out" && [ "$mrc" -eq 0 ]; then
    ok "(L20: a record-shaped path under an ignored DEV _inbox/ still reds; with the old tooling line back it hides — the control)"
  else miss "(L20: record-shaped DEV stray under _inbox/ — rc=$rc, with tooling line rc=$mrc)" "$({ echo "$out"; echo "$mout"; } | tail -8)"; fi; rm -rf "$d"
else
  skip instance-model "git absent — the L19/L20 instance-model bites were NOT run"
fi
