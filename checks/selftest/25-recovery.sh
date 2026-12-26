# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - recovery floor (`snapshot.sh`, `backup-tree.sh`): an empty or unrelated root refuses before any recovery
#   data is touched, against a real owner-only atomic capture of the canonical docs and the firewall script;
#   a scan under a nested `outputs/` directory is captured while the top-level `outputs/` stays out, against a
#   plain tree backed up complete. Stub `sync` and `perl` prove the snapshot flushes its copies before it
#   publishes and the publication before its result line. What else power loss can do, and standalone
#   topology, remain known limits.
# - off-machine mirror (`backup-offsite.sh`): an unmarked destination refuses, a marked one mirrors and
#   verifies, also through a symlink that resolves outside the repository, while one that resolves inside it
#   or onto a folder holding it refuses with nothing written; `--verify-only` with no mirror reports it and
#   creates nothing; completeness is per file: a missing file is indeterminate even when an old extra file
#   makes the count match, a file of another size refuses, and a name stored decomposed (NFD) still matches;
#   after two recorded renames the old copies are kept, counted and verify, as does an extra file, while a
#   current source changed at the same size refuses; the rsync invocation never carries `--delete`.

# snapshot.sh (the care recovery floor) — a snapshot that reports success having captured nothing is no floor.
# Test: an empty or unrelated directory is not a root; refuse before creating `.snapshots/` (the marker-only
# "success" defect). Control: a real capture of the canonical docs, owner-only, atomically published.
SNAP="$ROOT/checks/snapshot.sh"
snap_root_floor_ok=yes; snap_root_floor_diag=""
for snap_root_shape in empty unrelated; do
  d="$(mktemp -d)"
  [ "$snap_root_shape" = empty ] || printf 'synthetic unrelated file\n' > "$d/notes.txt"
  out="$(bash "$SNAP" "$d" 2>&1)"; rc=$?
  if [ "$rc" -ne 2 ] || ! grep -q 'snapshot refused.*root has no canonical files to capture' <<<"$out" \
     || [ -e "$d/.snapshots" ]; then
    snap_root_floor_ok=no; snap_root_floor_diag="$snap_root_floor_diag $snap_root_shape(rc=$rc)"
  fi
  rm -rf "$d"
done
if [ "$snap_root_floor_ok" = yes ]; then P=SNAP ok "(empty/wrong roots refuse before recovery data is touched)"
else P=SNAP miss "(empty/wrong root floor:$snap_root_floor_diag)"; fi
d="$(mktemp -d)"; valid_profile "$d/patients/sztsnap/profile.md"
# the UNTRACKED publish firewall script must be banked too (its only pre-edit recovery path)
mkdir -p "$d/checks" "$d/release"; printf '# synthetic firewall fixture (selftest SNAP)\n' > "$d/release/publish-skeleton.sh"
out="$( (umask 000; bash "$SNAP" "$d") 2>&1)"; rc=$?
snap_bad="$(find "$d/.snapshots" \( -type d ! -perm 700 -o -type f ! -perm 600 \) -print 2>/dev/null)"
if [ "$rc" -eq 0 ] && find "$d/.snapshots" -path '*patients/sztsnap/profile.md' 2>/dev/null | grep -q . \
   && find "$d/.snapshots" -path '*release/publish-skeleton.sh' 2>/dev/null | grep -q . \
   && find "$d/.snapshots" -mindepth 2 -maxdepth 2 -name '.snapshot-complete' -type f -print 2>/dev/null | grep -q . \
   && [ -z "$snap_bad" ] \
   && [ -z "$(find "$d/.snapshots" \( -name '*.part.*' -o -name '*.lock' \) -print 2>/dev/null)" ]; then P=SNAP ok "(atomic capture of canonical docs + firewall with private permissions)"
else P=SNAP miss "(snapshot floor, incl. firewall banking): rc=$rc" "$out"; fi; rm -rf "$d"
# The copies are flushed to disk before publication, and the publication before the result line. Stub `sync`
# and `perl` (on a Mac with perl, passing through to the real one, which runs the per-file full flush) go first
# on PATH and log what they were given and what `.snapshots/` held: the first `sync` must already see the copied
# profile and the completion marker in private staging and no published snapshot, the second the published one
# and no staging; on such a Mac each staged file and the snapshot folder are flushed before the first, the
# folder again before the second; elsewhere perl is not used.
d="$(mktemp -d)"; sy="$(mktemp -d)"; valid_profile "$d/patients/sztsync/profile.md"
printf '#!/bin/sh\necho stub-sync\n{ echo call; find .snapshots -print | sed "s/^/seen /"; } >> "%s/log"\n' "$sy" > "$sy/sync"; chmod +x "$sy/sync"
sy_perl=""; [ "$(uname -s)" = Darwin ] && { sy_perl="$(command -v perl 2>/dev/null)" || sy_perl=""; }
if [ -n "$sy_perl" ]; then
  printf '#!/bin/sh\n{ echo perl; for a in "$@"; do printf "arg %%s\\n" "$a"; done; } >> "%s/log"\nexec "%s" "$@"\n' "$sy" "$sy_perl" > "$sy/perl"
elif [ "$(uname -s)" != Darwin ]; then
  printf '#!/bin/sh\necho perl >> "%s/log"\n' "$sy" > "$sy/perl"
fi
[ ! -f "$sy/perl" ] || chmod +x "$sy/perl"
out="$(PATH="$sy:$PATH" bash "$SNAP" "$d" 2>&1)"; rc=$?
sy_calls="$(grep -c '^call$' "$sy/log" 2>/dev/null)"
sy_sec(){ awk -v want="$1" '/^call$/{n++; next} n==want' "$sy/log" 2>/dev/null; }
sy0="$(sy_sec 0)"; sy1="$(sy_sec 1)"; sy2="$(sy_sec 2)"
sy_part='\.snapshots/\.[0-9]\{8\}T[0-9]\{6\}Z\.part\.[0-9]*'; sy_pub='\.snapshots/[0-9]\{8\}T[0-9]\{6\}Z'
sy_bad=""
[ "$rc" -eq 0 ] && [ "${sy_calls:-0}" -eq 2 ] || sy_bad="$sy_bad rc=$rc,calls=${sy_calls:-0}"
grep -q "^seen $sy_part/\.snapshot-complete\$" <<<"$sy1" && grep -q "^seen $sy_part/patients/sztsync/profile\.md\$" <<<"$sy1" \
  && ! grep -q "^seen $sy_pub" <<<"$sy1" || sy_bad="$sy_bad first-flush-before-copies-staged"
grep -q "^seen $sy_pub/\.snapshot-complete\$" <<<"$sy2" && ! grep -q '\.part\.' <<<"$sy2" || sy_bad="$sy_bad second-flush-before-publication"
[ "$(grep -c '^stub-sync$' <<<"$out")" -eq 2 ] && tail -n 1 <<<"$out" | grep -q '^snapshot -> ' || sy_bad="$sy_bad result-line-before-flush"
if [ -n "$sy_perl" ]; then
  { grep -q "^arg $sy_part/\.snapshot-complete\$" <<<"$sy0" && grep -q "^arg $sy_part/patients/sztsync/profile\.md\$" <<<"$sy0" \
    && grep -qx 'arg .snapshots' <<<"$sy0" && grep -qx 'arg .snapshots' <<<"$sy1"; } || sy_bad="$sy_bad mac-full-flush-missing"
else
  ! grep -qx perl "$sy/log" || sy_bad="$sy_bad perl-used-where-not-expected"
fi
# The flush is best effort and never refuses a snapshot (a folder some mounts cannot flush, a drive that refuses
# the full flush): with `sync` and `perl` both failing, every platform still leaves a complete, published snapshot,
# both `sync` calls made.
d2="$(mktemp -d)"; sy2="$(mktemp -d)"; valid_profile "$d2/patients/sztsync/profile.md"
printf '#!/bin/sh\nexit 1\n' > "$sy2/perl"; printf '#!/bin/sh\necho call >> "%s/log"\nexit 1\n' "$sy2" > "$sy2/sync"
chmod +x "$sy2/perl" "$sy2/sync"
out2="$(PATH="$sy2:$PATH" bash "$SNAP" "$d2" 2>&1)"; rc2=$?
[ "$rc2" -eq 0 ] && [ "$(grep -c '^call$' "$sy2/log" 2>/dev/null)" = 2 ] && tail -n 1 <<<"$out2" | grep -q '^snapshot -> ' \
  && find "$d2/.snapshots" -mindepth 2 -maxdepth 2 -name .snapshot-complete -print 2>/dev/null | grep -q . \
  && [ -z "$(find "$d2/.snapshots" \( -name '*.part.*' -o -name '*.lock' \) -print 2>/dev/null)" ] || sy_bad="$sy_bad failed-flush-refused-snapshot(rc=$rc2)"
rm -rf "$d2" "$sy2"
if [ -z "$sy_bad" ]; then P=SNAP ok "(copies and completion marker flushed before publication, the publication before the result line$([ -n "$sy_perl" ] && echo '; each file through the full flush on this Mac'); a failing flush still leaves a complete snapshot)"
else P=SNAP miss "(snapshot flush:$sy_bad)" "$out"; fi; rm -rf "$d" "$sy"
# The files kept outside the tree: a folder this shell cannot see (a chat's VM with only the care folder
# mounted) copies the records with a note; a file gone from a folder that exists still refuses; a present
# file is banked under external/.
snap_ext_ok=yes; snap_ext_diag=""
for snap_ext_case in hidden lost present; do
  d="$(mktemp -d)"; e="$(mktemp -d)"; valid_profile "$d/patients/sztsnapx/profile.md"; mkdir -p "$d/checks"
  case "$snap_ext_case" in
    hidden)  printf '%s\n' "$e/not-mounted/registry.sh" > "$d/checks/FIREWALL-REGISTRY"
             printf '%s\n' "$e/not-mounted/id.sh" > "$d/checks/PRIVATE-MODE-ID" ;;
    lost)    printf '%s\n' "$e/registry.sh" > "$d/checks/FIREWALL-REGISTRY" ;;
    present) printf '# synthetic registry (selftest SNAP)\n' > "$e/registry.sh"
             printf '%s\n' "$e/registry.sh" > "$d/checks/FIREWALL-REGISTRY" ;;
  esac
  out="$(bash "$SNAP" "$d" 2>&1)"; rc=$?
  case "$snap_ext_case" in
    hidden)  [ "$rc" -eq 0 ] && [ "$(grep -c "folder is not visible from this shell" <<<"$out")" -eq 2 ] \
               && tail -n 1 <<<"$out" | grep -q '^snapshot -> ' \
               && find "$d/.snapshots" -path '*patients/sztsnapx/profile.md' | grep -q . \
               && [ -z "$(find "$d/.snapshots" -name external -print)" ] || snap_ext_ok=no ;;
    lost)    [ "$rc" -eq 2 ] && grep -q 'refusing an incomplete recovery point' <<<"$out" \
               && [ -z "$(find "$d/.snapshots" -mindepth 1 -maxdepth 1 ! -name '.*' -print 2>/dev/null)" ] || snap_ext_ok=no ;;
    present) [ "$rc" -eq 0 ] && ! grep -q '^note:' <<<"$out" \
               && find "$d/.snapshots" -path '*external/firewall-registry.sh' | grep -q . || snap_ext_ok=no ;;
  esac
  [ "$snap_ext_ok" = yes ] || { snap_ext_diag="$snap_ext_diag $snap_ext_case(rc=$rc)"; snap_ext_ok=yes; snap_ext_bad=1; }
  rm -rf "$d" "$e"
done
if [ -z "${snap_ext_bad:-}" ]; then P=SNAP ok "(outside files: an unseen folder copies the records with a note; a lost file refuses; a present one is banked)"
else P=SNAP miss "(outside files:$snap_ext_diag)"; fi

# snapshot.sh refuses an unknown marker before touching anything (an old `migration:` one included, ADR-0050
# point 14); the same root marked `care` captures.
snap_mk(){ local d; d="$(mktemp -d)"; valid_profile "$d/patients/sztsnapm/profile.md"; printf '%s\n' "$1" > "$d/.tabularium-instance"; echo "$d"; }
d="$(snap_mk staging)"; out="$(bash "$SNAP" "$d" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && grep -qF 'the instance marker has an unsupported value' <<<"$out" && [ ! -e "$d/.snapshots" ]; snap_m=$?
rm -rf "$d"
d="$(snap_mk care)"; out="$(bash "$SNAP" "$d" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] && find "$d/.snapshots" -mindepth 2 -maxdepth 2 -name '.snapshot-complete' -type f 2>/dev/null | grep -q .; snap_c=$?
rm -rf "$d"
# and on a git main checkout, where the instance lookup runs first and must not let the marker through
d="$(snap_mk staging)"; env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE git -C "$d" init -q >/dev/null 2>&1
: > "$d/CLAUDE.md"; mkdir -p "$d/checks"
out="$(bash "$SNAP" "$d" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && grep -qF 'the instance marker has an unsupported value' <<<"$out" && [ ! -e "$d/.snapshots" ]; snap_g=$?
rm -rf "$d"
if [ "$snap_m" -eq 0 ] && [ "$snap_c" -eq 0 ] && [ "$snap_g" -eq 0 ]; then P=SNAP ok "(an unknown marker is refused before anything is written, plain or git; its care twin captures)"
else P=SNAP miss "(unknown marker — refused=$snap_m git-root=$snap_g care-twin=$snap_c; 0 = as expected)"; fi

# backup-tree.sh — backup LAYER 2 is the SOLE backup of med/sources/, so a silently broken generator is a
# silent loss of the only raw-scan backup. Test: a scan under a NESTED dir literally named 'outputs/' must
# be captured (`tar . --exclude=./outputs` drops it at any depth — the generator must SELECT root members)
# while the TOP-LEVEL outputs/ stays out (no self-swallow of a prior tarball), archive mode 0600. Control:
# a plain tree backs up complete. Here-strings, not `tar | grep -q` (pipefail + SIGPIPE false negative).
BTREE="$ROOT/setup/backup-tree.sh"
d="$(mktemp -d)"; : > "$d/CLAUDE.md"
mkdir -p "$d/patients/sztbak/med/sources/outputs" "$d/outputs/_snapshots"
echo scan   > "$d/patients/sztbak/med/sources/2026-01-01__lab__x.pdf"
echo nested > "$d/patients/sztbak/med/sources/outputs/2026-01-01__lab__nested.pdf"   # nested 'outputs' dir — MUST be kept
echo prior  > "$d/outputs/_snapshots/PRIOR__worktree.tgz"                            # top-level outputs/ — MUST be excluded
out="$( (umask 000; bash "$BTREE" "$d") 2>&1)"; rc=$?
tb="$(ls -1 "$d"/outputs/_snapshots/*__worktree.tgz 2>/dev/null | grep -v PRIOR | head -1)"
members=""; [ -n "$tb" ] && members="$(tar tzf "$tb" 2>/dev/null)"
if [ "$rc" -eq 0 ] && [ -n "$tb" ] \
   && [ -z "$(find "$d/outputs/_snapshots" -type d ! -perm 700 -print 2>/dev/null)" ] \
   && [ -n "$(find "$tb" -type f -perm 600 -print 2>/dev/null)" ] \
   && [ -z "$(find "$d/outputs/_snapshots" -name '*.part.*' -print 2>/dev/null)" ] \
   && grep -q 'patients/sztbak/med/sources/2026-01-01__lab__x.pdf' <<<"$members" \
   && grep -q 'patients/sztbak/med/sources/outputs/2026-01-01__lab__nested.pdf' <<<"$members" \
   && ! grep -q 'PRIOR__worktree.tgz' <<<"$members"; then P=BKUP ok "(captures all source paths, excludes root outputs, archive mode 0600)"
else P=BKUP miss "(backup-tree.sh): rc=$rc" "$out"; fi; rm -rf "$d"
d="$(mktemp -d)"; : > "$d/CLAUDE.md"; mkdir -p "$d/patients/sztplain/med/sources"
echo scan > "$d/patients/sztplain/med/sources/2026-01-01__lab__x.pdf"
out="$( (umask 000; bash "$BTREE" "$d") 2>&1)"; rc=$?
tb="$(ls -1 "$d"/outputs/_snapshots/*__worktree.tgz 2>/dev/null | head -1)"
members=""; [ -n "$tb" ] && members="$(tar tzf "$tb" 2>/dev/null)"
if [ "$rc" -eq 0 ] && [ -n "$tb" ] && [ -n "$(find "$tb" -type f -perm 600 -print 2>/dev/null)" ] \
   && grep -q 'patients/sztplain/med/sources/2026-01-01__lab__x.pdf' <<<"$members"; then P=BKUP ok "(control: a plain tree with no nested outputs/ backs up complete, archive mode 0600)"
else P=BKUP miss "(backup-tree.sh plain tree): rc=$rc" "$out"; fi; rm -rf "$d"

# backup-offsite.sh (backup layer 3) — its failure mode is unique: writing to a path that LOOKS like the synced
# folder but is not (client logged out, not mounted) yields a complete, verified, entirely local copy and
# reports success. Test: an unmarked destination refuses. Control: a marked destination mirrors and verifies.
OFFSITE="$ROOT/checks/backup-offsite.sh"
if [ ! -x "$OFFSITE" ]; then
  miss "(offsite: checks/backup-offsite.sh missing or not executable)"
else
  # every destination sits in a stand-in home's cloud-app area, as a synced folder does on a Mac: a plain folder on the
  # records' own disk is refused (ADR-0067), which the bite after the first mirror proves
  OFF_HOME="$(mktemp -d)"; mkdir -p "$OFF_HOME/Library/CloudStorage"
  off_dest(){ mktemp -d "$OFF_HOME/Library/CloudStorage/sync.XXXXXX"; }
  # a synthetic data root with NO med/sources (a sources dir without a MANIFEST is L13's red, not this script's);
  # one name carries a Polish letter, written composed (NFC) as the local tree holds it
  OFF_NFC="$(printf 'za\305\274.md')"; OFF_NFD="$(printf 'zaz\314\207.md')"   # one name, two Unicode forms
  off_root(){ : > "$1/CLAUDE.md"; mkdir -p "$1/patients/example/nmed" "$1/_shared/nmed"
    printf '# Profile — Example\n_synthetic fixture; no real person._\n' > "$1/patients/example/profile.md"
    printf 'synthetic\n' > "$1/patients/example/nmed/note.md"
    printf 'synthetic\n' > "$1/patients/example/nmed/$OFF_NFC"
    printf 'synthetic\n' > "$1/_shared/nmed/note.md"; }
  od="$(mktemp -d)"; off_root "$od"
  odest="$(off_dest)"; om="$odest/tabularium"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" "$od" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'not a confirmed offsite target' <<<"$out"; then
    ok "(offsite: unmarked destination refuses — unmounted-provider case)"
  else miss "(offsite: unmarked destination was accepted, rc=$rc)" "$out"; fi
  : > "$odest/.tabularium-offsite-ok"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" "$od" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$om/patients/example/profile.md" ] && grep -q 'offsite mirror OK' <<<"$out"; then
    ok "(offsite: marked destination mirrors and verifies)"
  else miss "(offsite: clean mirror did not succeed, rc=$rc)" "$out"; fi
  if [ -f "$om/.tabularium-last-backup" ]; then ok "(offsite: a verified copy records when it was taken)"
  else rc=-; miss "(offsite: a verified copy left no record of its time, rc=$rc)" "$out"; fi
  # off this Mac's disk (ADR-0067): the marker says "this folder, on purpose", not "off this disk". A marked folder on
  # the records' own disk outside the cloud-app area is refused before anything is written; one in iCloud Drive's is not
  ops="$(mktemp -d)"; : > "$ops/.tabularium-offsite-ok"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ops" "$OFFSITE" "$od" 2>&1)"; rc=$?
  if [ "$rc" -eq 2 ] && grep -q "on this Mac's own disk" <<<"$out" && [ ! -e "$ops/tabularium" ]; then
    ok "(offsite: a marked folder beside the records, outside the cloud-app area, is refused, nothing written)"
  else miss "(offsite: a folder on the records' own disk was used, rc=$rc)" "$out"; fi
  rm -rf "$ops"
  oic="$OFF_HOME/Library/Mobile Documents/com~apple~CloudDocs/backup"; mkdir -p "$oic"; : > "$oic/.tabularium-offsite-ok"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$oic" "$OFFSITE" "$od" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q 'offsite mirror OK' <<<"$out"; then ok "(offsite: a folder in iCloud Drive's area mirrors and verifies)"
  else miss "(offsite: a folder in iCloud Drive's area was refused, rc=$rc)" "$out"; fi
  # --verify-only reads and never writes: a marked destination with no mirror yet (a first run, or a provider
  # folder not hydrated locally) is reported as such, and the destination is left exactly as it was
  odv="$(off_dest)"; : > "$odv/.tabularium-offsite-ok"; before="$(find "$odv" -print)"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odv" "$OFFSITE" --verify-only "$od" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'no mirror to verify' <<<"$out" && [ "$(find "$odv" -print)" = "$before" ]; then
    ok "(offsite: --verify-only with no mirror reports it and writes nothing)"
  else miss "(offsite: --verify-only changed the destination or did not report the missing mirror, rc=$rc)" "$out"; fi
  rm -rf "$odv"
  # a provider may hand a name back decomposed (NFD): the same file to a person, other bytes to a string
  # compare. A per-file check that false-fails it fails a good backup (the backup-tree.sh lesson).
  rm -f "$om/patients/example/nmed/$OFF_NFC"; printf 'synthetic\n' > "$om/patients/example/nmed/$OFF_NFD"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" --verify-only "$od" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q 'offsite VERIFY OK' <<<"$out"; then
    ok "(offsite: a name the provider stored decomposed (NFD) still counts as present)"
  else miss "(offsite: a Unicode-normalized name failed a complete mirror, rc=$rc)" "$out"; fi
  # … but two LOCAL names that differ only in Unicode form are one name to that comparison, so a mirror holding
  # either would count for both: the check refuses them (a Linux file system holds both; macOS cannot)
  oc="$(mktemp -d)"; off_root "$oc"; printf 'synthetic\n' > "$oc/patients/example/nmed/$OFF_NFD"
  if [ "$(ls -1 "$oc/patients/example/nmed" | wc -l | tr -d '[:space:]')" -eq 3 ]; then
    ocd="$(off_dest)"; : > "$ocd/.tabularium-offsite-ok"
    out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ocd" "$OFFSITE" "$oc" 2>&1)"; rc=$?
    if [ "$rc" -ne 0 ] && grep -q 'differ from another only in Unicode form' <<<"$out"; then
      ok "(offsite: two local names that differ only in Unicode form refuse)"
    else miss "(offsite: two local names that differ only in Unicode form were both counted present, rc=$rc)" "$out"; fi
    rm -rf "$ocd"
  else
    skip offsite-nfc-collision "this file system cannot hold two names that differ only in Unicode form — the collision bite runs on Linux"
  fi
  rm -rf "$oc"
  # genuinely absent mirror bytes: the local observation cannot tell a lost file from an unhydrated one,
  # so the safe answer is "indeterminate", never a green
  rm -f "$om/_shared/nmed/note.md"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" --verify-only "$od" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'verification is INDETERMINATE' <<<"$out" \
     && grep -q 'not hydrated locally' <<<"$out" && grep -q 'remote data may be missing' <<<"$out"; then
    ok "(offsite: genuinely missing mirror bytes also refuse as indeterminate)"
  else miss "(offsite: genuinely missing mirror bytes were not indeterminate, rc=$rc)" "$out"; fi
  # per file, not by count: an old name the append-only mirror kept (a local rename) brings the count back up,
  # and the mirror is still one file short
  printf 'synthetic\n' > "$om/patients/example/nmed/old-name.md"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" --verify-only "$od" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'lacks 1 of 4 local files' <<<"$out" && grep -q 'verification is INDETERMINATE' <<<"$out"; then
    ok "(offsite: the right number of files with one missing still refuses)"
  else miss "(offsite: a stale extra file hid a missing one, rc=$rc)" "$out"; fi
  # control: a copy run restores the missing file and keeps the extra (append-only); that mirror verifies
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" "$od" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q 'offsite mirror OK' <<<"$out" && [ -f "$om/_shared/nmed/note.md" ] \
     && [ -f "$om/patients/example/nmed/old-name.md" ]; then
    ok "(offsite: a complete mirror that also keeps an old file verifies)"
  else miss "(offsite: a complete mirror holding an extra file did not verify, rc=$rc)" "$out"; fi
  # a file edited locally since the last run: same names, same count, another size — out of date, never green
  printf 'edited\n' >> "$od/patients/example/nmed/note.md"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$odest" "$OFFSITE" --verify-only "$od" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q '1 of 4 local files have a different size in the mirror' <<<"$out"; then
    ok "(offsite: a mirror file whose size differs from the local one refuses)"
  else miss "(offsite: a mirror holding an out-of-date file passed, rc=$rc)" "$out"; fi
  rm -rf "$od" "$odest"
  # containment is judged on where a path RESOLVES: a marked destination reached through a symlinked component
  # that lands inside the repository, or on a folder holding it, refuses before anything is written; one whose
  # symlink lands outside still mirrors and verifies
  ob="$(mktemp -d)"; mkdir -p "$ob/box/repo/inner"; off_root "$ob/box/repo"
  : > "$ob/box/repo/inner/.tabularium-offsite-ok"; : > "$ob/box/.tabularium-offsite-ok"
  oo="$(off_dest)"; mkdir -p "$oo/inner"; : > "$oo/inner/.tabularium-offsite-ok"
  ol="$(mktemp -d)"; ln -s "$ob/box/repo" "$ol/in"; ln -s "$ob" "$ol/up"; ln -s "$oo" "$ol/out"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ol/in/inner" "$OFFSITE" "$ob/box/repo" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'offsite destination is inside the repository' <<<"$out" \
     && [ ! -e "$ob/box/repo/inner/tabularium" ]; then
    ok "(offsite: a destination resolving inside the repository through a symlink refuses, nothing written)"
  else miss "(offsite: a destination resolving inside the repository was used, rc=$rc)" "$out"; fi
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ol/up/box" "$OFFSITE" "$ob/box/repo" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'repository is inside the offsite destination' <<<"$out" \
     && [ ! -e "$ob/box/tabularium" ]; then
    ok "(offsite: a destination resolving onto a folder that holds the repository refuses, nothing written)"
  else miss "(offsite: a destination resolving onto a folder that holds the repository was used, rc=$rc)" "$out"; fi
  out1="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ol/out/inner" "$OFFSITE" "$ob/box/repo" 2>&1)"; rc=$?
  out2="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ol/out/inner" "$OFFSITE" --verify-only "$ob/box/repo" 2>&1)"; rc2=$?
  out="$out1
$out2"
  if [ "$rc" -eq 0 ] && [ "$rc2" -eq 0 ] && grep -q 'offsite mirror OK' <<<"$out1" \
     && grep -q 'offsite VERIFY OK' <<<"$out2" && [ -f "$oo/inner/tabularium/patients/example/profile.md" ]; then
    ok "(offsite: a destination reached through a symlink that resolves outside the repository mirrors and verifies)"
  else miss "(offsite: a destination resolving outside the repository did not mirror and verify (verify rc=$rc2), rc=$rc)" "$out"; fi
  rm -rf "$ol" "$ob" "$oo"
  # recorded renames: the append-only mirror keeps the old names of a source and of its transcription (which
  # still names the first original); its ownership check counts them and any other extra file, never failing on
  # one, so each backup after a rename stays green; a current file changed at the same size refuses
  orn="$(mktemp -d)"; : > "$orn/CLAUDE.md"; valid_profile "$orn/patients/sztren/profile.md"
  ors="$orn/patients/sztren/med/sources"; mkdir -p "$ors"; echo scan > "$ors/2026-01-01__lab__a.pdf"
  printf 'filed_as: 2026-01-01__lab__a.pdf\n\n# t\n' > "$ors/2026-01-01__lab__a.ocr.md"; mk_ownership "$orn"
  ornd="$(off_dest)"; : > "$ornd/.tabularium-offsite-ok"; orm="$ornd/tabularium/patients/sztren/med/sources"
  # each run dates the tree anew: rsync skips a same-size file whose time is unchanged, and a rename rewrites
  # the checkpoint at its old size, within the same second in a fixture
  orn_backup(){ find "$orn/patients" -type f -exec touch -t "$1" {} +; HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ornd" "$OFFSITE" "$orn" 2>&1; }
  orn_rename(){ mv "$ors/$1.pdf" "$ors/$2.pdf" && mv "$ors/$1.ocr.md" "$ors/$2.ocr.md" \
    && PYTHONPATH="$ROOT" python3 -m tools.person_ownership --root "$orn" append sztren rename \
         --from "med/sources/$1.pdf" --to "med/sources/$2.pdf" >/dev/null 2>&1; }
  out1="$(orn_backup 202601010000)"; rc1=$?
  orn_rename 2026-01-01__lab__a 2026-01-01__lab__b; rc2=$?
  out2="$(orn_backup 202601020000)"; rc3=$?
  orn_rename 2026-01-01__lab__b 2026-01-01__lab__c; rc4=$?
  out3="$(orn_backup 202601030000)"; rc=$?
  out="$out1
$out2
$out3"
  if [ "$rc1$rc2$rc3$rc4$rc" = 00000 ] && grep -q 'offsite mirror OK' <<<"$out2" && grep -q 'offsite mirror OK' <<<"$out3" \
     && [ -f "$orm/2026-01-01__lab__a.pdf" ] && [ -f "$orm/2026-01-01__lab__a.ocr.md" ] \
     && [ -f "$orm/2026-01-01__lab__b.pdf" ] && [ -f "$orm/2026-01-01__lab__b.ocr.md" ] \
     && [ -f "$orm/2026-01-01__lab__c.ocr.md" ] && grep -q ' 4 file(s) no current record binds' <<<"$out3"; then
    ok "(offsite: backups after two recorded renames keep the old copies, count them and verify)"
  else miss "(offsite: a backup after a recorded rename did not verify (rc: backup $rc1, rename $rc2, backup $rc3, rename $rc4), rc=$rc)" "$out"; fi
  echo scan > "$orm/2026-03-03__lab__stray.pdf"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ornd" "$OFFSITE" --verify-only "$orn" 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q ' 5 file(s) no current record binds' <<<"$out"; then
    ok "(offsite: an extra file in the mirror is counted, not failed)"
  else miss "(offsite: an extra file in the mirror failed it, or was not counted, rc=$rc)" "$out"; fi
  echo SCAN > "$orm/2026-01-01__lab__c.pdf"
  out="$(HOME="$OFF_HOME" TABULARIUM_OFFSITE_DEST="$ornd" "$OFFSITE" --verify-only "$orn" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -q 'source bytes do not match recorded sha256 (drift)' <<<"$out"; then
    ok "(offsite: a same-size change to a current source in the mirror refuses)"
  else miss "(offsite: a drifted current source in the mirror passed, rc=$rc)" "$out"; fi
  rm -rf "$orn" "$ornd"
  # APPEND-ONLY, statically: an rsync --delete would forward a local accident to the one copy meant to
  # outlive it, and no runtime bite can observe the absence of a future deletion. Anchored on the command.
  if grep -q '^[[:space:]]*rsync -rlt -- ' "$OFFSITE" && ! grep -qE '^[[:space:]]*rsync .*--delete' "$OFFSITE"; then ok "(offsite: mirror is append-only — no --delete in the rsync invocation)"
  else miss "(offsite: rsync invocation changed — append-only property not provable)"; fi
  # the snapshot refreshes the off-Mac copy at the pace the operator chose (ADR-0067): none chosen, never; `every session`,
  # each snapshot; `every week`, once the last verified copy is a week old. A copy that cannot run costs the snapshot one
  # note, never its result. One root per case: two snapshots of one root in the same second collide by design.
  osnap(){ # $1 = pace line (or empty) · $2 = mark the destination (yes/no) · $3 = age of a prior copy's stamp (none/new/old)
    osr="$(mktemp -d)"; off_root "$osr"; mkdir -p "$osr/checks"; osd="$(off_dest)"
    [ "$2" = yes ] && : > "$osd/.tabularium-offsite-ok"
    if [ -n "$1" ]; then printf '%s\n%s\n' "$osd" "$1" > "$osr/checks/OFFSITE-DEST"; else printf '%s\n' "$osd" > "$osr/checks/OFFSITE-DEST"; fi
    case "$3" in new) mkdir -p "$osd/tabularium"; : > "$osd/tabularium/.tabularium-last-backup" ;;
      old) mkdir -p "$osd/tabularium"; : > "$osd/tabularium/.tabularium-last-backup"; touch -t 202601010000 "$osd/tabularium/.tabularium-last-backup" ;; esac
    out="$(HOME="$OFF_HOME" bash "$SNAP" "$osr" 2>&1)"; rc=$?; }
  osnap_done(){ rm -rf "$osr" "$osd"; }
  osnap '' yes none
  if [ "$rc" -eq 0 ] && ! grep -q 'off-Mac backup' <<<"$out" && [ ! -e "$osd/tabularium" ]; then ok "(offsite: with no pace chosen, a snapshot leaves the off-Mac copy alone)"
  else miss "(offsite: a snapshot ran the off-Mac copy with no pace chosen, rc=$rc)" "$out"; fi
  osnap_done; osnap 'every session' yes none
  if [ "$rc" -eq 0 ] && grep -qxF 'off-Mac backup refreshed (every session)' <<<"$out" && [ -f "$osd/tabularium/patients/example/profile.md" ] \
     && [ "$(printf '%s\n' "$out" | tail -n 1 | cut -c1-11)" = 'snapshot ->' ]; then ok "(offsite: every session: a snapshot refreshes the off-Mac copy, its own result line still last)"
  else miss "(offsite: every session: the snapshot did not refresh the off-Mac copy, rc=$rc)" "$out"; fi
  osnap_done; osnap 'every week' yes new
  if [ "$rc" -eq 0 ] && ! grep -q 'off-Mac backup' <<<"$out" && [ ! -e "$osd/tabularium/patients" ]; then ok "(offsite: every week: a copy under a week old is left alone)"
  else miss "(offsite: every week: a fresh copy was refreshed again, rc=$rc)" "$out"; fi
  osnap_done; osnap 'every week' yes old
  if [ "$rc" -eq 0 ] && grep -qxF 'off-Mac backup refreshed (every week)' <<<"$out" && [ -f "$osd/tabularium/patients/example/profile.md" ]; then
    ok "(offsite: every week: a copy a week old or more is refreshed)"
  else miss "(offsite: every week: an old copy was not refreshed, rc=$rc)" "$out"; fi
  osnap_done; osnap 'every session' no none
  if [ "$rc" -eq 0 ] && grep -qF 'note: the off-Mac backup did not refresh (every session): destination is not a confirmed offsite target' <<<"$out" \
     && [ "$(printf '%s\n' "$out" | tail -n 1 | cut -c1-11)" = 'snapshot ->' ] && [ -d "$osr/.snapshots" ]; then
    ok "(offsite: a destination that is not there costs the snapshot one note, not its result)"
  else miss "(offsite: an absent destination broke the snapshot or went unreported, rc=$rc)" "$out"; fi
  osnap_done
  rm -rf "$OFF_HOME"
fi
