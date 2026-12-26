# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - static lints: host portability (a named list of bash-4 and GNU-only constructs — each pattern caught in a
#   planted sample, a portable twin clean, an unscannable target a failure), executable documented entrypoints
#   (a failed `git ls-files` is a failure, not "untracked"), no silent self-skip in `check.sh`, the
#   tooling-shaped record list written identically in `check.sh` and the `pre-push` hook, and the three
#   consumers of `checks/config-paths.sh` refusing without it.
# - the suite's own wiring: the git environment a hook passes down is stripped at entry (an inherited GIT_DIR
#   aimed at a decoy repository never reaches a fixture's `git -C`, and does without the strip); every
#   self-skip goes through `skip`, and an id outside the expected set is reported.

# --- static lints and the suite's own wiring ---------------------------------------------------------

# PORTABILITY LINT (ADR-0020/0021) — the guard scripts must run on the macOS host (bash 3.2 / BSD userland),
# not only the Linux sandbox. A static scan, so Linux CI catches a host-only regression (a bash-4 array
# builtin, GNU `find` format flag, `head -n -N`) that the runtime cases pass on Linux and never reveal.
# Targets are AUTO-DISCOVERED (every checks/*.sh + release/*.sh + setup/*.sh + checks/git-hooks/* + tools/private-mode/*.sh); selftest.sh
# is excluded — it must name these tokens.
# PORT_PATS is the lint's WHOLE list — known traps, not a parser: a construct outside it is not caught. Constructs a
# guard legitimately uses in one arm of a BSD/GNU fallback (`stat -c`, `date -d`) are deliberately absent. Every
# pattern has a sample at the same index of PORT_SAMPLES (one line per alternative) that it must flag; the lint's
# negative control below plants each one, so a pattern added without a sample, or one that stops matching, MISSes.
PORT_PATS=(
  'mapfile|readarray'                                                     # array-reading builtins (bash 4.0)
  '(declare|local|typeset)[[:space:]]+-[[:alpha:]]*[Aglnu]'               # associative, global, nameref, case attributes (4.0-4.3)
  '[$][{][[:alnum:]_]+([[][^]]*[]])?[,^]'                                 # case-changing expansion (4.0)
  '[$][{][[:alnum:]_]+([[][^]]*[]])?@[[:alpha:]][}]'                      # transforming expansion (4.4)
  '[$][{][[:alnum:]_]+[[]-[0-9]'                                          # negative array subscript (4.3)
  '[$][{][[:alnum:]_]+:[0-9]+:-[0-9]'                                     # negative substring length (4.2)
  '(^|[[:space:];&|(])coproc([[:space:]]|$)'                              # coproc (4.0)
  '[|]&'                                                                  # |& pipe (4.0)
  '&>>'                                                                   # &>> append (4.0)
  ';;&|;&([[:space:]]|$)'                                                 # case fall-through (4.0)
  'wait[[:space:]]+-n'                                                    # wait -n (4.3)
  '([[][[]?|test)[[:space:]]+-v[[:space:]]'                               # -v set-variable test (4.2)
  'shopt[[:space:]]+-s[[:space:]]+(globstar|lastpipe|inherit_errexit)'    # bash 4 shell options
  'EPOCHSECONDS|EPOCHREALTIME|BASHPID'                                    # bash 4/5 variables
  '%[(][^)]*[)]T'                                                         # printf %(fmt)T (4.2)
  '[{][[:alnum:]]+[.][.][[:alnum:]]+[.][.]'                               # brace-expansion step (4.0)
  '-printf|-fprint'                                                       # GNU find output actions
  'find([[:space:]].*)?[[:space:]]-(regextype|readable|writable|executable|xtype|files0-from)([[:space:]]|$)'  # GNU find tests
  'head[[:space:]]+(-[[:alpha:]]+[[:space:]]+)*-[nc][[:space:]]*-[0-9]'   # GNU head negative count
  'sed([[:space:]]+-[[:alnum:]]+)*[[:space:]]+-[[:alpha:]]*i([[:space:]]|$)'  # sed -i without an attached suffix (GNU and BSD disagree)
  'grep([[:space:]]+-[[:alnum:]]+)*[[:space:]]+-[[:alpha:]]*P'            # grep -P (BSD grep has no PCRE)
)
PORT_SAMPLES=(
  $'mapfile -t lines < f\nreadarray -t lines < f'
  $'declare -A seen\nlocal -n ref=x\ndeclare -g G=1\ntypeset -l low\ndeclare -u up'
  $'y=${x,,}\ny=${x^^}\ny=${arr[1],}'
  'q=${x@Q}'
  'last=${arr[-1]}'
  't=${x:0:-1}'
  'coproc cat'
  'cmd |& tee log'
  'cmd &>> log'
  $'  a) x ;;&\n  b) y ;&'
  'wait -n'
  $'[[ -v name ]]\n[ -v name ]\ntest -v name'
  $'shopt -s globstar\nshopt -s lastpipe\nshopt -s inherit_errexit'
  $'t=$EPOCHSECONDS\nt=$EPOCHREALTIME\np=$BASHPID'
  "printf '%(%F)T' -1"
  'for i in {1..9..2}; do :; done'
  $'find . -printf \'%p\'\nfind . -fprint out'
  $'find . -regextype posix-extended -regex x\nfind . -readable\nfind . -writable\nfind . -executable\nfind . -xtype l\nfind -files0-from list'
  $'head -n -1 f\nhead -c -2 f\nhead -n-1 f'
  $'sed -i \'s/a/b/\' f\nsed -i \'\' \'s/a/b/\' f\nsed -Ei \'s/a/b/\' f\nsed -n -i \'s/a/b/p\' f'
  $'grep -P \'x\' f\ngrep -oP x f'
)
# the portable twin: the nearest bash-3.2/BSD-safe form of each sample, which must scan clean (precision)
PORT_TWIN=$'declare -a arr; local -r ro=1; typeset -i n=0; declare -x E\ny=${x:-a,b}; z=${#arr[@]}; w=${arr[@]}; u=${x:1:2}
head -n 5 f; head -c 10 f; tail -n +2 f\nsed -i.bak \'s/a/b/\' f; sed -n \'s/i/x/p\' f; sed -E \'s/a/b/\' f
grep -E \'a\' f; grep -vF x f; grep -i y f\nfind . -type f -name \'*.sh\' -print\ncase "$x" in a) : ;; esac
wait "$pid"; [ -n "$x" ] && test -z "$y"; shopt -s nullglob\nfor i in 1 2 3; do :; done; printf \'%s\\n\' "$(date +%s)"
cmd 2>&1 | tee log; cmd >> log 2>&1'
# port_scan file… — prints each hit or scan error; rc 0 clean, 1 a listed construct found, 2 a file NOT scanned
# (grep rc ≥ 2: unreadable, vanished). A grep error was once read as "portable".
port_scan(){ local f grc worst=0 hits pe=()
  [ "${#PORT_PATS[@]}" -gt 0 ] || return 2
  for f in "${PORT_PATS[@]}"; do pe+=(-e "$f"); done
  for f in "$@"; do
    hits="$(grep -nE "${pe[@]}" -- "$f" 2>/dev/null)"; grc=$?
    if [ "$grc" -eq 0 ]; then
      echo "PORT  FAIL ($(basename "$f")): bash-4/GNU-only construct — won't run on the macOS host:"
      printf '%s\n' "$hits" | sed 's/^/      /'; [ "$worst" -ge 1 ] || worst=1
    elif [ "$grc" -ge 2 ]; then
      echo "PORT  FAIL ($(basename "$f")): grep rc=$grc — the file was NOT scanned, so it is not shown portable"; worst=2
    fi
  done
  return "$worst"; }
PORT_TARGETS=()
for f in "$ROOT"/checks/*.sh "$ROOT"/release/*.sh "$ROOT"/setup/*.sh "$ROOT"/checks/git-hooks/* "$ROOT"/tools/private-mode/*.sh; do
  case "$f" in */selftest.sh) continue;; esac
  [ -f "$f" ] && PORT_TARGETS+=("$f")
done
if [ "${#PORT_TARGETS[@]}" -eq 0 ]; then
  echo "PORT  FAIL (zero guard scripts discovered — the lint examined nothing)"; fail=$((fail+1))
elif port_scan "${PORT_TARGETS[@]}"; then
  echo "PORT  OK  (${#PORT_TARGETS[@]} guard scripts free of the ${#PORT_PATS[@]} listed bash-4/GNU-only constructs)"; pass=$((pass+1))
else fail=$((fail+1)); fi
# the lint's negative control: each sample line, alone in a planted file, is matched by ITS OWN
# pattern and flagged by port_scan; the portable twin scans clean; a target that cannot be read fails closed.
port_fx="$(mktemp -d)"; port_bad=""; port_n=0; port_i=0
if [ "${#PORT_PATS[@]}" -ne "${#PORT_SAMPLES[@]}" ]; then
  port_bad=" ${#PORT_PATS[@]}-patterns-but-${#PORT_SAMPLES[@]}-samples"
else
  while [ "$port_i" -lt "${#PORT_PATS[@]}" ]; do
    while IFS= read -r port_s; do
      [ -n "$port_s" ] || continue; port_n=$((port_n+1))
      printf '%s\n' "$port_s" > "$port_fx/sample.sh"
      grep -qE -e "${PORT_PATS[$port_i]}" -- "$port_fx/sample.sh" || port_bad="$port_bad pattern-$port_i-misses:[$port_s]"
      port_scan "$port_fx/sample.sh" >/dev/null; [ "$?" -eq 1 ] || port_bad="$port_bad not-flagged:[$port_s]"
    done <<EOF
${PORT_SAMPLES[$port_i]}
EOF
    port_i=$((port_i+1))
  done
fi
printf '%s\n' "$PORT_TWIN" > "$port_fx/twin.sh"
port_scan "$port_fx/twin.sh" >/dev/null; [ "$?" -eq 0 ] || port_bad="$port_bad portable-twin-flagged"
port_scan "$port_fx/vanished.sh" >/dev/null; [ "$?" -eq 2 ] || port_bad="$port_bad unreadable-target-not-failed-closed"
rm -rf "$port_fx"
if [ -z "$port_bad" ] && [ "$port_n" -ge "${#PORT_PATS[@]}" ]; then ok "(portability lint: $port_n planted samples each caught by their own pattern, the portable twin clean, an unreadable target failed closed)"
else miss "(portability lint:$port_bad)"; fi

# ENTRYPOINT-MODE LINT (a script shipped without its executable bit, twice). `checks/README.md`'s routine block documents scripts the
# operator runs DIRECTLY (a line starting at column 0 with `checks/<name>.sh`, `release/<name>.sh` or `setup/<name>.sh`). One tracked at mode 100644
# fails "permission denied" on every clone, exactly when someone reaches for the documented recovery. The
# INDEX mode is what a clone materialises; the WORKING bit is what this machine executes. Targets are
# AUTO-DISCOVERED from the README. Fail-closed: an unreadable README, a grep error or ZERO discovered
# entrypoints is a FAIL — a lint that enumerated nothing must never print OK.
EPX_README="$ROOT/checks/README.md"
epx_bad=""; epx_n=0; epx_raw=""
if [ ! -f "$EPX_README" ]; then
  epx_bad=" checks/README.md-missing(entrypoints-unenumerable)"
else
  # rc 0 = matched, 1 = none at all, >=2 = grep error. Never `|| true` this: rc>=2 means UNSCANNED.
  epx_raw="$(grep -nE '^(checks|release|setup)/[A-Za-z0-9_.-]*\.sh' "$EPX_README")"; epx_rc=$?
  if   [ "$epx_rc" -ge 2 ]; then epx_bad=" grep-error-rc$epx_rc(entrypoints-UNSCANNED)"
  elif [ "$epx_rc" -eq 1 ]; then epx_bad=" zero-documented-entrypoints(routine-block-drifted)"
  fi
fi
epx_noidx=0
if [ -z "$epx_bad" ]; then
  # strip grep's `NN:` prefix, keep the path up to its first non-path character, dedupe (check.sh is documented twice)
  epx_paths="$(printf '%s\n' "$epx_raw" | sed -e 's/^[0-9][0-9]*://' -e 's/[^A-Za-z0-9_./-].*$//' | sort -u)"
  while IFS= read -r epx_rel; do
    [ -n "$epx_rel" ] || continue
    epx_n=$((epx_n+1))
    if [ ! -f "$ROOT/$epx_rel" ]; then epx_bad="$epx_bad $epx_rel(documented-but-absent)"; continue; fi
    [ -x "$ROOT/$epx_rel" ] || epx_bad="$epx_bad $epx_rel(working-file-not-executable)"
    if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
      # captured, THEN parsed: piped into awk, a failed `git ls-files` (an unreadable or corrupt index) printed
      # nothing, which read as "untracked" and skipped the check
      epx_ls="$(git -C "$ROOT" ls-files -s -- "$epx_rel" 2>/dev/null)"; epx_lrc=$?
      if [ "$epx_lrc" -ne 0 ]; then epx_bad="$epx_bad $epx_rel(index-unreadable:git-ls-files-rc$epx_lrc)"; continue; fi
      epx_mode="${epx_ls%% *}"
      case "$epx_mode" in
        "")     ;;   # untracked (git answered, and listed nothing)
        100755) ;;
        *)      epx_bad="$epx_bad $epx_rel(index-mode-$epx_mode)";;
      esac
    else
      epx_noidx=1
    fi
  done <<EOF
$epx_paths
EOF
fi
if [ -z "$epx_bad" ] && [ "$epx_n" -gt 0 ]; then
  echo "EPX   OK  ($epx_n documented direct entrypoints executable in $([ "$epx_noidx" -eq 1 ] && echo 'the working tree' || echo 'index + working tree'))"; pass=$((pass+1))
else
  echo "EPX   FAIL (documented entrypoint not executable):$epx_bad"; fail=$((fail+1))
fi
[ "$epx_noidx" -eq 0 ] || skip epx-index "git absent or not a git checkout — the entrypoints' INDEX mode (what a clone gets) was NOT checked"

# No guard may self-skip SILENTLY (L9/L12 once skipped silently in every worktree). Static, so it costs nothing and
# cannot self-skip.
# Every self-skip in check.sh must announce itself `SKIP (LOUD)`; finding ZERO self-skips reds too (the
# extraction stopped extracting). `grep -c` prints 0 AND exits 1 on no match, so the value is sanitised.
wire_bad=""
_skips="$(grep -c 'SKIP (LOUD)' "$ROOT/checks/check.sh" 2>/dev/null | head -1)"
case "$_skips" in ''|*[!0-9]*) _skips=0 ;; esac
# the `|| true` on the second leg is safe only because a scan error zeroes $_skips and the count leg fires
_quiet="$(grep -n 'SKIP' "$ROOT/checks/check.sh" 2>/dev/null | grep -v 'SKIP (LOUD)' \
          | grep -v 'NOT verified — see the SKIP above' || true)"
# the floor tracks the real count: a blinded-extraction detector, not a census
[ "${_skips:-0}" -ge 1 ] || wire_bad="$wire_bad only-${_skips:-0}-loud-skips-found(extraction-blinded)"
[ -z "$_quiet" ]         || wire_bad="$wire_bad silent-skip-line(s):$(printf '%s' "$_quiet" | cut -d: -f1 | tr '\n' ',')"
if [ -z "$wire_bad" ]; then ok "(every self-skip in check.sh announces itself LOUDLY — $_skips of them, none silent)"
else miss "(silent-skip wiring:$wire_bad)"; fi
# This suite's self-skips: a skip line printed by a bare `echo` would show but never be counted, so
# no line outside `skip` may echo one, and the call sites must be found (a floor, so an extraction that finds
# nothing cannot pass). The comparator: an id outside the expected set is reported, the set itself is not.
st_bad=""
# the suite is the driver plus every part in checks/selftest/; a read error counts as no site, so the floor reds
st_sites="$(cd "$ROOT" && cat checks/selftest.sh checks/selftest/*.sh | grep -cE '(^|[;&|{][[:space:]]*|^[[:space:]]+)skip [a-z0-9-]+ "')" || st_sites=0
[ "$st_sites" -ge 1 ] || st_bad="$st_bad only-$st_sites-skip-call-sites-found(extraction-blinded)"
st_bare="$(cd "$ROOT" && grep -nE 'echo[[:space:]]+"([A-Z]+[[:space:]]+)?SKIP[[:space:]]' checks/selftest.sh checks/selftest/* 2>/dev/null \
           | grep -vF 'skip(){ echo "SKIP  [$1]' | grep -vF 'echo "SKIP  UNEXPECTED' || true)"
[ -z "$st_bare" ] || st_bad="$st_bad skip-echoed-outside-skip()-at-line(s):$(printf '%s' "$st_bare" | cut -d: -f1,2 | tr '\n' ',')"
[ "$(skip_unexpected " renderer hooks board-L20" "renderer")" = " hooks board-L20" ] || st_bad="$st_bad comparator-missed-an-unexpected-id"
[ -z "$(skip_unexpected " renderer" "renderer")" ] || st_bad="$st_bad comparator-flagged-the-expected-set"
[ -z "$(skip_unexpected "" "")" ] || st_bad="$st_bad comparator-flagged-no-skips"
if [ -z "$st_bad" ]; then ok "(this suite's $st_sites self-skip sites all print through skip; an id outside the expected set is reported, the set itself is not)"
else miss "(self-skip accounting:$st_bad)"; fi
# The tooling-SHAPED record list is written TWICE — `L20_SHAPED` in check.sh and `SHAPED` in the pre-push hook —
# so a path added to one and not the other leaves a machine instance-green but push-blocked, or the reverse. A
# value that will not parse out of either file is a MISS, so the assert cannot pass by extracting nothing.
_sh_c="$(sed -n 's/^L20_SHAPED="\(.*\)"$/\1/p' "$ROOT/checks/check.sh")"
_sh_h="$(sed -n 's/^SHAPED="\(.*\)"$/\1/p' "$ROOT/checks/git-hooks/pre-push")"
if [ -n "$_sh_c" ] && [ "$_sh_c" = "$_sh_h" ]; then ok "(tooling-SHAPED record list identical in check.sh L20 and the pre-push hook)"
else miss "(SHAPED list drift: check.sh='${_sh_c:-UNPARSED}' pre-push='${_sh_h:-UNPARSED}')"; fi
# registry_path() / private_id_path() live once, in checks/config-paths.sh. Each consumer —
# snapshot.sh (banks the registry), relay-scan.sh (CARE's relay gate), install-instance.sh — copied without
# it refuses, naming the file, before writing anything; with it in checks/ that refusal is gone (the twin).
cp_bad=""
for cp_f in snapshot.sh relay-scan.sh install-instance.sh reveal-private-id.sh; do
  for cp_lib in no yes; do
    cp_dir=checks; [ "$cp_f" = relay-scan.sh ] && cp_dir=release; [ "$cp_f" = reveal-private-id.sh ] && cp_dir=setup
    cp_d="$(mktemp -d)"; mkdir -p "$cp_d/checks" "$cp_d/$cp_dir"; : > "$cp_d/CLAUDE.md"; valid_profile "$cp_d/patients/sztcfg/profile.md"
    cp "$ROOT/$cp_dir/$cp_f" "$cp_d/$cp_dir/$cp_f"
    [ "$cp_lib" = yes ] && cp "$ROOT/checks/config-paths.sh" "$cp_d/checks/config-paths.sh"
    case "$cp_f" in
      snapshot.sh)         cp_out="$(bash "$cp_d/checks/snapshot.sh" "$cp_d" 2>&1)"; cp_rc=$? ;;
      relay-scan.sh)       cp_out="$(bash "$cp_d/release/relay-scan.sh" "$cp_d/CLAUDE.md" 2>&1)"; cp_rc=$? ;;
      install-instance.sh) cp_out="$(cd "$cp_d" && bash "$cp_d/checks/install-instance.sh" dev 2>&1)"; cp_rc=$? ;;
      reveal-private-id.sh) cp_out="$(bash "$cp_d/setup/reveal-private-id.sh" 2>&1)"; cp_rc=$? ;;
    esac
    if [ "$cp_lib" = no ]; then
      { [ "$cp_rc" -ne 0 ] && grep -qF 'config-paths.sh is missing or unreadable' <<<"$cp_out" && [ ! -e "$cp_d/.snapshots" ]; } \
        || cp_bad="$cp_bad $cp_f(no refusal without it: rc=$cp_rc)"
    else
      grep -qF 'config-paths.sh is missing or unreadable' <<<"$cp_out" && cp_bad="$cp_bad $cp_f(refused with it present)"
    fi
    rm -rf "$cp_d"
  done
done
if [ -z "$cp_bad" ]; then ok "(snapshot, relay-scan, install-instance and reveal-private-id refuse without checks/config-paths.sh, and only then)"
else miss "(shared path helpers:$cp_bad)"; fi
# reveal-private-id.sh (a number page's setup, tools/private-mode/numbers/) hands the identifier file to `open -R` and prints fixed
# words only: never the path the pointer names, never the file's content. No pointer: Finder is not asked.
rp_d="$(mktemp -d)"; rp_x="$(mktemp -d)"; mkdir -p "$rp_d/checks" "$rp_d/setup" "$rp_d/bin"
cp "$ROOT/setup/reveal-private-id.sh" "$rp_d/setup/"; cp "$ROOT/checks/config-paths.sh" "$rp_d/checks/"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/open.args"\n' "$rp_d" > "$rp_d/bin/open"; chmod +x "$rp_d/bin/open"
rp_out0="$(PATH="$rp_d/bin:$PATH" bash "$rp_d/setup/reveal-private-id.sh" 2>&1)"; rp_rc0=$?
rp_called0=no; [ -e "$rp_d/open.args" ] && rp_called0=yes
printf "PII_PRIVATE_MODE_ID='zqx9zz'\n" > "$rp_x/private-mode-id.sh"; chmod 600 "$rp_x/private-mode-id.sh"
printf '%s\n' "$rp_x/private-mode-id.sh" > "$rp_d/checks/PRIVATE-MODE-ID"
rp_out="$(PATH="$rp_d/bin:$PATH" bash "$rp_d/setup/reveal-private-id.sh" 2>&1)"; rp_rc=$?
rp_args="$(cat "$rp_d/open.args" 2>/dev/null)"
if [ "$rp_rc0" -eq 1 ] && [ "$rp_called0" = no ] && [ "$rp_rc" -eq 0 ] \
   && [ "$rp_args" = "$(printf -- '-R\n%s' "$rp_x/private-mode-id.sh")" ] \
   && ! grep -qF "$rp_x" <<<"$rp_out$rp_out0" && ! grep -qF zqx9zz <<<"$rp_out$rp_out0"; then ok "(reveal-private-id: shows the identifier file in Finder, prints neither its path nor its content; no pointer, no Finder)"
else miss "(reveal-private-id: rc0=$rp_rc0 called0=$rp_called0 rc=$rp_rc args=$(printf '%s' "$rp_args" | tr '\n' ' '))"; fi
rm -rf "$rp_d" "$rp_x"
