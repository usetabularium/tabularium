# Sourced by checks/selftest.sh, in its shell (never run on its own), from 55-export.sh under --export.
    # one fixture, one expected verdict. abort = nonzero exit with the abort's OWN marker and no firewall
    # verdict printed; belt = the same, for the deny belts, which run after `firewall: clean` and must not be
    # a content hit; clean = the firewall verdict with no hit. Reaps the fixture.
    fw_expect(){ # $1=label $2=fixture dir $3=abort|belt|clean $4=marker ("" for clean)
      local _l="$1" _d="$2" _w="$3" _m="$4" _o _r
      _o="$(PUBLISH_DEST="$_d/export" pubrun "$_d/release/publish-skeleton.sh" 2>&1)"; _r=$?
      if { [ "$_w" = abort ] && [ "$_r" -ne 0 ] && grep -qi -- "$_m" <<<"$_o" && ! grep -qi 'firewall: clean' <<<"$_o"; } \
         || { [ "$_w" = belt ] && [ "$_r" -ne 0 ] && grep -qi -- "$_m" <<<"$_o" && ! grep -qi 'PII tokens found' <<<"$_o"; } \
         || { [ "$_w" = clean ] && grep -qi 'firewall: clean' <<<"$_o" && ! grep -qi 'PII tokens found' <<<"$_o"; }; then P=FIRE ok "($_l)"
      else P=FIRE miss "($_l): expected $_w, rc=$_r" "$_o"; fi; rm -rf "$_d"; }

    # the publisher ignores inherited GIT_* env: GIT_DIR and GIT_INDEX_FILE aim at DECOY
    # paths inside the fixture (every other git variable stripped) and the real script runs WITHOUT pubrun. A
    # publisher that inherited them would `git init` the decoy and stage the export into the decoy index.
    d="$(mk_pubrepo "")"
    out="$(env -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY \
      GIT_DIR="$d/decoy-gitdir" GIT_INDEX_FILE="$d/decoy-index" PUBLISH_DEST="$d/export" bash "$d/release/publish-skeleton.sh" 2>&1)" || true
    if [ ! -e "$d/decoy-gitdir" ] && [ ! -e "$d/decoy-index" ] && [ -d "$d/export/.git" ] && grep -qi 'firewall: clean' <<<"$out"; then
      P=FIRE ok "(publisher ignores inherited GIT_* env: decoy gitdir/index untouched, export has its own .git)"
    else
      echo "FIRE  MISS (publisher followed inherited GIT_* env — decoy gitdir=$([ -e "$d/decoy-gitdir" ] && echo present || echo absent), export/.git=$([ -d "$d/export/.git" ] && echo present || echo absent))"; echo "$out" | tail -3 | sed 's/^/      /'; fail=$((fail+1))
    fi; rm -rf "$d"

    # the export commit and tag name no person. Three decoys ride in, each above
    # every git config file: an inherited identity, a commit-msg hook that appends a decoy sign-off, and signing
    # on with a missing signer (a publisher that signs makes no commit or tag). Both must exist, carry the fixed
    # identity and hold no decoy anywhere in the object. Negative control: a copied publisher with its identity
    # and hook overrides stripped must show both decoys, proving the reader sees each leak. A MISS prints no
    # identity value, since a regression could surface the host's real one.
    fw_ident_hooks="$(mktemp -d)"
    printf '%s\n' '#!/bin/sh' 'printf "\nSigned-off-by: decoy-person <decoy@example.invalid>\n" >> "$1"' > "$fw_ident_hooks/commit-msg"
    chmod +x "$fw_ident_hooks/commit-msg"
    fw_export_commit(){ # $1 = fixture -> its export commit object, raw ("" if none was made); fw_tag_obj = its tag object
      pub_tag "$1"
      GIT_AUTHOR_NAME=decoy-person GIT_AUTHOR_EMAIL=decoy@example.invalid \
        GIT_COMMITTER_NAME=decoy-person GIT_COMMITTER_EMAIL=decoy@example.invalid \
        GIT_CONFIG_COUNT=4 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$fw_ident_hooks" \
        GIT_CONFIG_KEY_1=commit.gpgsign GIT_CONFIG_VALUE_1=true \
        GIT_CONFIG_KEY_2=gpg.program GIT_CONFIG_VALUE_2=/nonexistent-signer \
        GIT_CONFIG_KEY_3=tag.gpgSign GIT_CONFIG_VALUE_3=true \
        PUBLISH_DEST="$1/export" pubrun "$1/release/publish-skeleton.sh" v1.0.0 >/dev/null 2>&1 || true
      fw_tag_obj="$(inst_git -C "$1/export" cat-file tag refs/tags/v1.0.0 2>/dev/null)" || fw_tag_obj=""
      inst_git -C "$1/export" cat-file commit HEAD 2>/dev/null || true; }
    fw_ident="Synthetic Maintainer <142178223+mtrzes@users.noreply.github.com> "
    d="$(mk_pubrepo "")"; fw_export_commit "$d" > "$d/.fw-co"; _co="$(cat "$d/.fw-co")"
    if grep -qF "author $fw_ident" <<<"$_co" && grep -qF "committer $fw_ident" <<<"$_co" && ! grep -q decoy <<<"$_co" \
       && grep -qF "tagger $fw_ident" <<<"$fw_tag_obj" && ! grep -q decoy <<<"$fw_tag_obj" && ! grep -q 'BEGIN PGP' <<<"$fw_tag_obj"; then
      P=FIRE ok "(export commit and tag carry the fixed export identity; no inherited identity, hook sign-off or signature reached them)"
    else
      echo "FIRE  MISS (export commit: $([ -n "$_co" ] && echo made || echo 'not made — a publisher that signs fails here'), fixed author and committer: $(grep -qF "author $fw_ident" <<<"$_co" && grep -qF "committer $fw_ident" <<<"$_co" && echo yes || echo no), decoy lines: $(grep -c decoy <<<"$_co"))"
      grep decoy <<<"$_co" | sed 's/^/      /'; fail=$((fail+1))
    fi; rm -rf "$d"
    d="$(mk_pubrepo "")"
    grep -v -e '^GIT_AUTHOR_NAME="\$EXPORT_IDENT_NAME"' -e '^GIT_COMMITTER_NAME="\$EXPORT_IDENT_NAME"' "$d/release/publish-skeleton.sh" \
      | sed 's|git -c core\.hooksPath=/dev/null |git |' > "$d/checks/.fw-ident" && mv "$d/checks/.fw-ident" "$d/release/publish-skeleton.sh"
    fw_export_commit "$d" > "$d/.fw-co"; _co="$(cat "$d/.fw-co")"
    if grep -q '^author decoy-person ' <<<"$_co" && grep -q '^Signed-off-by: decoy-person ' <<<"$_co" && grep -q '^tagger decoy-person ' <<<"$fw_tag_obj"; then P=FIRE ok "(negative control: with the identity and hook overrides stripped, the decoys reach the export commit and tag)"
    else P=FIRE miss "(negative control: decoy author $(grep -q '^author decoy-person ' <<<"$_co" && echo seen || echo missing), decoy sign-off $(grep -q '^Signed-off-by: decoy-person ' <<<"$_co" && echo seen || echo missing) — the bite cannot see that leak)"; fi; rm -rf "$d" "$fw_ident_hooks"

    # --- the other three content classes, one bite each, and the precision control --------------------
    assert_firewall_abort      "clinical-class token caught"        "$FW_CLIN"
    assert_firewall_abort      "brand-class token caught"           "$FW_BRAND"
    assert_firewall_abort      "consent-class token caught (no marker; ADR-0027)" "$FW_CONSENT"
    # a near-miss passes clean, so each abort above comes from its token, not from the fixture's shape
    d="$(mk_pubrepo "zqx1a")"
    fw_expect "near-miss string is not a class member (precision control)" "$d" clean ""
    # the consent class is the ONE class a marker on the line lifts
    d="$(mk_pubrepo "")"
    printf 'synthetic note — %s discussed ⟨consent: example-disclosure — patient, 2026-07⟩\n' "$FW_CONSENT" > "$d/README.md"
    fw_expect "a ⟨consent: …⟩ marker on the line lifts the consent gate" "$d" clean ""

    # --- the locale pin (A59): inherited C must not narrow a diacritic atom, a clean tree under the same
    # inherited locale must still pass, and a host with no usable UTF-8 locale must refuse. A git shim stops
    # the clean-path probes after the firewall verdict, so these directions build no export repository.
    fw_nogit="$(mktemp -d)"
    printf '%s\n' '#!/bin/sh' 'exit 97' > "$fw_nogit/git"; chmod +x "$fw_nogit/git"
    d="$(mk_pubrepo "$FW_ACCENT")"
    out="$(LC_ALL=C PATH="$fw_nogit:$PATH" PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
    if [ "$rc" -ne 0 ] && grep -qi 'PII tokens found' <<<"$out" && ! grep -qi 'firewall: clean' <<<"$out"; then P=FIRE ok "(UTF-8 locale pin catches an uppercase accented token despite inherited C)"
    else P=FIRE miss "(accented token escaped under inherited C): rc=$rc" "$out"; fi
    rm -rf "$d"
    # negative control: remove only the LC_ALL pin from the copied publisher. Under C the same fixture
    # reaches `firewall: clean`, so the bite above depends on the pin.
    d="$(mk_pubrepo "$FW_ACCENT")"
    if [ "$(grep -cF 'export LC_ALL="$FW_LC"' "$d/release/publish-skeleton.sh")" = "1" ]; then
      grep -vF 'export LC_ALL="$FW_LC"' "$d/release/publish-skeleton.sh" > "$d/checks/.fw-locale" \
        && mv "$d/checks/.fw-locale" "$d/release/publish-skeleton.sh"
      out="$(LC_ALL=C PATH="$fw_nogit:$PATH" PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
      if grep -qi 'firewall: clean' <<<"$out" && ! grep -qi 'PII tokens found' <<<"$out"; then P=FIRE ok "(locale-pin NEGATIVE CONTROL: without the LC_ALL pin the accented token passes under C)"
      else P=FIRE miss "(locale-pin negative control: the accented token did not pass without the pin): rc=$rc" "$out"; fi
    else
      P=FIRE miss "(locale-pin negative control could not identify exactly one LC_ALL pin)"
    fi
    rm -rf "$d"
    d="$(mk_pubrepo "")"
    out="$(LC_ALL=C PATH="$fw_nogit:$PATH" PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
    if grep -qi 'firewall: clean' <<<"$out" && ! grep -qi 'PII tokens found' <<<"$out"; then P=FIRE ok "(clean export remains clean when the caller inherits C)"
    else P=FIRE miss "(clean export under inherited C): rc=$rc" "$out"; fi
    rm -rf "$d"
    fw_nolocale="$(mktemp -d)"
    printf '%s\n' '#!/bin/sh' 'printf "%s\n" C POSIX' > "$fw_nolocale/locale"; chmod +x "$fw_nolocale/locale"
    d="$(mk_pubrepo "")"
    out="$(PATH="$fw_nolocale:$fw_nogit:$PATH" PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
    if [ "$rc" -eq 2 ] && grep -qi 'no working UTF-8 locale available' <<<"$out" && ! grep -qi 'firewall: clean' <<<"$out"; then P=FIRE ok "(no usable UTF-8 locale refuses the export fail closed)"
    else P=FIRE miss "(no-UTF-8-locale refusal): rc=$rc" "$out"; fi
    rm -rf "$d" "$fw_nolocale"
    # a locale name in `locale -a` is only a candidate: if grep cannot do the exact accented, case-insensitive
    # word match the firewall needs, the publisher must reject it as unusable
    fw_badlocale="$(mktemp -d)"; real_grep="$(command -v grep)"
    printf '%s\n' '#!/bin/sh' 'printf "%s\n" en_US.UTF-8' > "$fw_badlocale/locale"
    printf '%s\n' '#!/bin/sh' 'case "$*" in *żółw*) exit 1 ;; esac' "exec \"$real_grep\" \"\$@\"" > "$fw_badlocale/grep"
    chmod +x "$fw_badlocale/locale" "$fw_badlocale/grep"
    d="$(mk_pubrepo "")"
    out="$(PATH="$fw_badlocale:$fw_nogit:$PATH" PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rc=$?
    if [ "$rc" -eq 2 ] && grep -qi 'no working UTF-8 locale available' <<<"$out" && ! grep -qi 'firewall: clean' <<<"$out"; then P=FIRE ok "(listed locale whose accented grep probe fails refuses the export)"
    else P=FIRE miss "(broken-listed-locale refusal): rc=$rc" "$out"; fi
    rm -rf "$d" "$fw_nogit" "$fw_badlocale"

    # --- the private-mode identifier split (ADR-0050 point 9). The export gate SOURCES the
    # registry; the registry folds the identifier's own file back into its class with the block the
    # operator pastes. These bites run THAT block, extracted from checks/topics/relay-and-export.md, against a synthetic
    # private file, so the recipe and the bite cannot drift apart. Negative control: the same cut WITHOUT
    # the block lets the planted identifier through.
    pm_block="$(awk '/<!-- private-mode-id-block:begin -->/{f=1; next} /<!-- private-mode-id-block:end -->/{f=0} f' "$ROOT/checks/topics/relay-and-export.md" | sed '/^```/d')"
    if [ -n "$pm_block" ] && grep -qF "tab_pmid_file='/ABSOLUTE/PATH/OF/private-mode-id.sh'" <<<"$pm_block" \
       && [ "$(grep -cE '^[[:space:]]*PII_[A-Z_]+=' <<<"$pm_block")" = "0" ]; then P=FIRE ok "(the documented private-mode block extracts from checks/topics/relay-and-export.md and adds no class line a reader would count)"
    else P=FIRE miss "(private-mode block: not extractable from checks/topics/relay-and-export.md, placeholder missing, or it adds a PII_* class line)"; fi
    mk_splitrepo(){ # $1 = token planted in README ("" = none) · $2 = with-block | no-block · $3 = mode | missing
      local d; d="$(mk_pubrepo "$1")"
      printf "PII_PRIVATE_MODE_ID='zqx9zz'\n" > "$d/private-mode-id.sh"
      if [ "$3" = "missing" ]; then rm -f "$d/private-mode-id.sh"; else chmod "$3" "$d/private-mode-id.sh"; fi
      if [ "$2" = "with-block" ]; then
        printf '%s\n' "$pm_block" | sed "s#/ABSOLUTE/PATH/OF/private-mode-id.sh#$d/private-mode-id.sh#" >> "$(fw_regfile "$d")"
      fi
      printf '%s\n' "$d"; }
    for pm_case in "split: the folded identifier is caught|zqx9zz|with-block|600|abort" \
                   "split: a clean tree still passes|-|with-block|600|clean" \
                   "split: private file missing aborts (fail closed)|-|with-block|missing|five" \
                   "split: private file not owner-only aborts (fail closed)|-|with-block|644|five" \
                   "split NEGATIVE CONTROL: the same cut without the block misses the identifier|zqx9zz|no-block|600|clean"; do
      IFS='|' read -r pm_lbl pm_tok pm_blk pm_mode pm_want <<<"$pm_case"
      [ "$pm_tok" = "-" ] && pm_tok=""
      d="$(mk_splitrepo "$pm_tok" "$pm_blk" "$pm_mode")"
      case "$pm_want" in
        abort) fw_expect "$pm_lbl" "$d" abort 'PII tokens found' ;;
        clean) fw_expect "$pm_lbl" "$d" clean "" ;;
        five)  fw_expect "$pm_lbl" "$d" abort 'did not define all four' ;;
      esac
    done
    # kept details (checks/topics/relay-and-export.md): a PII_PRIVATE_<CLASS> line in the private file is
    # folded back into its class by the same block, so its token stops the export. Negative control: the
    # same planted token with no kept-details line passes. Malformed or duplicate lines unset identity (fail closed).
    for pm_case in "split kept-details: a folded kept-details token is caught|with-v2|abort" \
                   "split kept-details: a folded kept-details token of another class (clinical) is caught|with-v2-clinical|abort" \
                   "split kept-details NEGATIVE CONTROL: without the kept-details line the same token passes|no-v2|clean" \
                   "split kept-details: a second line of one kept-details class aborts (fail closed)|dup-v2|five" \
                   "split kept-details: a near-miss line (export ...) aborts (fail closed)|nearmiss-v2|five" \
                   "split kept-details: a line of two quoted parts joined by a bar aborts (fail closed)|quotepair-v2|five" \
                   "split kept-details: a line with text between two quoted parts aborts (fail closed)|quotetext-v2|five"; do
      IFS='|' read -r pm_lbl pm_v2 pm_want <<<"$pm_case"
      d="$(mk_splitrepo "zqx8yy" with-block 600)"
      case "$pm_v2" in
        with-v2) printf "PII_PRIVATE_IDENTITY='zqx8yy'\n" >> "$d/private-mode-id.sh" ;;
        with-v2-clinical) printf "PII_PRIVATE_CLINICAL='zqx7qq|zqx8yy'\n" >> "$d/private-mode-id.sh" ;;
        dup-v2)  printf "PII_PRIVATE_IDENTITY='zqx8yy'\nPII_PRIVATE_IDENTITY='zqx6ww'\n" >> "$d/private-mode-id.sh" ;;
        nearmiss-v2) printf "export PII_PRIVATE_IDENTITY='zqx8yy'\n" >> "$d/private-mode-id.sh" ;;
        quotepair-v2) printf '%s\n' "PII_PRIVATE_IDENTITY='zqx8yy'|'zqx6ww'" >> "$d/private-mode-id.sh" ;;
        quotetext-v2) printf '%s\n' "PII_PRIVATE_IDENTITY='zqx8yy'x'zqx6ww'" >> "$d/private-mode-id.sh" ;;
      esac
      case "$pm_want" in
        abort) fw_expect "$pm_lbl" "$d" abort 'PII tokens found' ;;
        clean) fw_expect "$pm_lbl" "$d" clean "" ;;
        five)  fw_expect "$pm_lbl" "$d" abort 'did not define all four' ;;
      esac
    done

    # --- the deny-list belts: the literal DENY loop, then the STRUCTURAL belt (a record-shaped directory
    # nested under an allow-listed one, invisible to the loop and to the filename scan). The second nested
    # name proves the export root's own `_shared/` is exempt by EXACT path only.
    # an empty denied folder is put inside PUBLISH_DEST: no PII, so only the belt's own abort can stop it
    d="$(mk_pubrepo "")"; mkdir -p "$d/export/patients"
    fw_expect "deny-list belt catches a PII-free denied path" "$d" belt 'denied path present in export'
    # the eval run ledgers and score file are tracked in DEV: the belt stops them, and a clean export of a
    # tree holding them ships none (the harness beside them does ship, so the manifest read is not vacuous)
    d="$(mk_pubrepo "")"; mkdir -p "$d/export/evals/results"
    fw_expect "deny-list belt catches the tracked eval run ledgers" "$d" belt 'denied path present in export'
    d="$(mk_pubrepo "")"; printf 'run,date\n' > "$d/evals/results/scores.csv"
    out="$(PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)" || true
    _man="$(sed -n '/^== export manifest ==/,$p' <<<"$out")"
    if grep -q '^  \./evals/harness/' <<<"$_man" && ! grep -q '^  \./evals/results' <<<"$_man"; then P=FIRE ok "(a clean export leaves the eval ledgers and score file behind)"
    else P=FIRE miss "(eval ledgers in the export manifest, or no manifest)" "$out"; fi; rm -rf "$d"
    for _nest in _templates/person/patients adr/_shared; do
      d="$(mk_pubrepo "")"; mkdir -p "$d/$_nest"
      printf 'benign body, nothing sensitive\n' > "$d/$_nest/notes.md"
      fw_expect "deny belt: a record-shaped directory nested at $_nest aborts" "$d" belt 'record-shaped directory in export'
    done

    # --- the export CONTRACT preflight: an incomplete ALLOW surface must abort, never ship short ---------
    d="$(mk_pubrepo "")"; rm -f "$d/CLAUDE.md"
    fw_expect "missing required export contract file aborts fail closed" "$d" abort 'required allow-listed path missing'
    d="$(mk_pubrepo "")"; : > "$d/CLAUDE.md"
    fw_expect "empty/truncated required contract file aborts fail closed" "$d" abort 'allow-listed file is empty'
    d="$(mk_pubrepo "")"; rm -rf "$d/tools/person_ownership"; mkdir -p "$d/tools/person_ownership"
    fw_expect "empty required contract directory aborts fail closed" "$d" abort 'directory has no nonempty regular file'
    d="$(mk_pubrepo "")"; rm -rf "$d/tools/person_ownership"; mkdir -p "$d/tools/person_ownership/nested-empty"
    fw_expect "nested-empty required contract directory aborts fail closed" "$d" abort 'directory has no nonempty regular file'
    d="$(mk_pubrepo "")"; rm -rf "$d/tools/person_ownership"; mkdir -p "$d/tools/person_ownership"
    printf 'pruned cruft\n' > "$d/tools/person_ownership/.DS_Store"
    fw_expect "prune-only required contract directory aborts fail closed" "$d" abort 'directory has no nonempty regular file'

    # --- the identity CARVE-OUT, the most dangerous code in the script: both directions. The operator's
    # self-disclosure in the TOP-LEVEL NOTICE.md and CITATION.cff is exempt, and ONLY there: a nested file
    # merely sharing a name inherits nothing (the exemption is anchored to the exact export-root paths).
    assert_firewall_clean "identity token in the top-level NOTICE.md is exempt (self-disclosure carve-out)" "$FW_ID"
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"
    printf 'preview note — © 2026 %s. All rights reserved.\n' "$FW_ID" > "$d/adr/NOTICE.md"
    fw_expect "nested NOTICE.md is NOT exempt: identity token in adr/NOTICE.md still aborts" "$d" abort 'PII tokens found'
    d="$(mk_pubrepo "")"; printf 'family-names: %s\n' "$FW_ID" > "$d/CITATION.cff"
    fw_expect "identity token in the top-level CITATION.cff is exempt (self-disclosure carve-out)" "$d" clean ""
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf 'family-names: %s\n' "$FW_ID" > "$d/adr/CITATION.cff"
    fw_expect "nested CITATION.cff is NOT exempt: identity token in adr/CITATION.cff still aborts" "$d" abort 'PII tokens found'
    d="$(mk_pubrepo "")"; printf 'abstract: %s\n' "$FW_CLIN" > "$d/CITATION.cff"
    fw_expect "the top-level CITATION.cff is still scanned for every other class: a clinical token aborts" "$d" abort 'PII tokens found'

    # --- SCAN-ERROR and REGISTRY fail-closed arms: a scan grep that ERRORS (rc>=2) or a registry that cannot
    # be sourced must abort before any scan verdict. The class lines live in the fixture's registry, so the
    # sed that breaks one (an unbalanced '(' — rc=2 on BSD and GNU grep) is applied there, owner-only kept.
    assert_firewall_scanerr(){ # $1=label $2=sed program breaking one registry line $3=abort marker
      local d rf; d="$(mk_pubrepo "")"; rf="$(fw_regfile "$d")"
      sed "$2" "$rf" > "$d/checks/.fwtmp" && mv "$d/checks/.fwtmp" "$rf" && chmod 600 "$rf"
      fw_expect "$1" "$d" abort "$3"; }
    assert_firewall_scanerr "identity-scan grep error fails closed (rc>=2)" 's|^PII_IDENTITY=.*|PII_IDENTITY="("|' 'identity scan errored'
    assert_firewall_scanerr "consent-scan grep error fails closed (rc>=2)"  's|^PII_CONSENT=.*|PII_CONSENT="("|'   'consent scan errored'
    d="$(mk_pubrepo "")"; rm -f "$(fw_regfile "$d")"
    fw_expect "config names a registry that is gone: aborts before any scan verdict" "$d" abort 'token registry missing/unreadable/symlinked'
    d="$(mk_pubrepo "")"; chmod 644 "$(fw_regfile "$d")"
    fw_expect "a group/world-readable registry is refused, not sourced" "$d" abort 'group- or world-readable'

    # --- FILENAME LANE: a token in a file NAME aborts through the dedicated scan, asserted by its OWN marker
    # (not 'PII tokens found'); the identity and consent legs of the same OR-ed pattern; a near-miss name passes.
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf 'benign body, nothing sensitive\n' > "$d/adr/note-$FW_BRAND.md"
    fw_expect "filename scan: registry token in a file NAME aborts" "$d" abort 'file/dir name'
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf 'benign body, nothing sensitive\n' > "$d/adr/$FW_ID-note.md"
    fw_expect "filename scan: identity token in a file NAME aborts" "$d" abort 'file/dir name'
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf 'benign body, nothing sensitive\n' > "$d/adr/$FW_CONSENT-note.md"
    fw_expect "filename scan: consent token in a file NAME aborts" "$d" abort 'file/dir name'
    d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf 'benign body, nothing sensitive\n' > "$d/adr/zqx1a-notes.md"
    fw_expect "filename scan: benign look-alike file name passes clean" "$d" clean ""

    # --- BINARY ALLOWLIST: token-shaped bytes inside a vetted font binary do not abort (ADR-0032) … but any
    # OTHER binary does: the -I scans would skip a container that can carry readable text.
    d="$(mktemp -d)"; seed_publish_contract "$d"; mkdir -p "$d/_templates/handout-assets/fonts"
    printf 'synthetic readme, nothing sensitive\n' > "$d/README.md"
    printf '%s\000\000binary\000data' "$FW_CLIN" > "$d/_templates/handout-assets/fonts/x.woff2"
    fw_expect "-I binary-skip: token bytes in a vetted font do not abort" "$d" clean ""
    d="$(mk_pubrepo "")"; printf 'PK\003\004\000\000not-a-real-doc\000' > "$d/_templates/x.pdf"
    fw_expect "binary allowlist: non-font binary in the export aborts" "$d" abort 'unvetted binary'

    # --- SYMLINK GUARD: every scan layer is blind to a link's TARGET, yet git would commit that string — so
    # ANY symlink aborts. Benign target on purpose: the guard fires on the link TYPE, not on a token.
    d="$(mk_pubrepo "")"; ln -s /nonexistent-benign-target "$d/_templates/asset-link"
    fw_expect "symlink guard: a symlink in the export aborts" "$d" abort 'symlink(s) in export'

    # --- PUBLISH-HOLD gates PUSHING only: a dry build under a live hold still runs, for inspection.
    d="$(mk_pubrepo "")"; printf 'held\n' > "$d/release/PUBLISH-HOLD"
    fw_expect "the hold gates pushing only: a dry build under a live hold still runs" "$d" clean ""
    # --- and the two --push directions. Each runs the fixture's COPY of the publisher with the hold
    # sentinel present; REMOTE, where set, is a path inside the fixture that does not exist. Every git call
    # runs with network transport off (GIT_ALLOW_PROTOCOL=file, no prompt, no inherited GIT_* env or
    # REMOTE), so even a broken hold can reach no remote but that missing local path. A PATH shim logs each
    # git call before running the real git, so a hold that aborts late (after git init/add) still MISSes.
    # Negative control: make the hold check a no-op in the fixture's copy and the hold bite's verdict flips.
    hold_run(){ # $1 = fixture · $2 = REMOTE ("" = unset) · $3 = tag (optional) -> sets hr_out, hr_rc, hr_gc (git calls logged)
      local _s="$1/.gitshim"
      mkdir -p "$_s"; : > "$_s/calls"
      printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/calls"\nexec "%s" "$@"\n' "$_s" "$(command -v git)" > "$_s/git"
      chmod +x "$_s/git"
      if [ -n "$2" ]; then
        hr_out="$(nogit GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 PATH="$_s:$PATH" REMOTE="$2" PUBLISH_DEST="$1/export" \
          bash "$1/release/publish-skeleton.sh" ${3:+"$3"} --push 2>&1)"; hr_rc=$?
      else
        hr_out="$(nogit -u REMOTE GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 PATH="$_s:$PATH" PUBLISH_DEST="$1/export" \
          bash "$1/release/publish-skeleton.sh" --push 2>&1)"; hr_rc=$?
      fi
      hr_gc="$(grep -c . "$_s/calls")"; }
    # the held bite's verdict, shared by the bite and its negative control
    hold_bites(){ [ "$hr_rc" -ne 0 ] && grep -q 'publishing is HELD' <<<"$hr_out" && [ "$hr_gc" = "0" ] && [ ! -e "$1/export" ]; }
    noremote_bites(){ [ "$hr_rc" -ne 0 ] && grep -q 'requires an explicit REMOTE' <<<"$hr_out" && [ "$hr_gc" = "0" ] && [ ! -e "$1/export" ]; }
    hold_line='if [ "$PUSH" = "yes" ] && [ -f "$SRC/release/PUBLISH-HOLD" ]; then'
    hold_noop(){ # $1 = fixture, $2 = the exact check line to make a no-op -> rc 1 unless exactly one replaced
      [ "$(grep -cxF -- "$2" "$1/release/publish-skeleton.sh")" = "1" ] || return 1
      awk -v t="$2" '$0 == t { print "if false; then"; next } { print }' "$1/release/publish-skeleton.sh" > "$1/checks/.holdtmp" \
        && mv "$1/checks/.holdtmp" "$1/release/publish-skeleton.sh"; }
    d="$(mk_pubrepo "")"; printf 'held\n' > "$d/release/PUBLISH-HOLD"; hold_run "$d" "$d/no-such-remote.git"
    if hold_bites "$d" && [ ! -e "$d/no-such-remote.git" ]; then P=FIRE ok "(held --push with REMOTE aborts before any git call; nothing built, nothing at the remote path)"
    else P=FIRE miss "(held --push with REMOTE: rc=$hr_rc git-calls=$hr_gc remote-path=$([ -e "$d/no-such-remote.git" ] && echo created || echo absent))" "$hr_out"; fi; rm -rf "$d"
    # the ceremony's own shape: a tagged release under the hold. The hold still comes before any git call.
    d="$(mk_pubrepo "")"; pub_tag "$d"; printf 'held\n' > "$d/release/PUBLISH-HOLD"; hold_run "$d" "$d/no-such-remote.git" v1.0.0
    if hold_bites "$d" && [ ! -e "$d/no-such-remote.git" ]; then P=FIRE ok "(held --push of a tagged release aborts before any git call; nothing built, nothing at the remote path)"
    else P=FIRE miss "(held tagged --push: rc=$hr_rc git-calls=$hr_gc)" "$hr_out"; fi; rm -rf "$d"
    d="$(mk_pubrepo "")"; printf 'held\n' > "$d/release/PUBLISH-HOLD"; hold_run "$d" ""
    if noremote_bites "$d"; then P=FIRE ok "(--push without REMOTE refuses before any git call — there is no default remote)"
    else P=FIRE miss "(--push without REMOTE: rc=$hr_rc git-calls=$hr_gc)" "$hr_out"; fi; rm -rf "$d"
    # NEGATIVE CONTROL, hold: the check made a no-op, the same run gets past it to a release build. The bite must
    # MISS, the public copy must have been read at the missing local path only and failed, and nothing may exist there.
    d="$(mk_pubrepo "")"; printf 'held\n' > "$d/release/PUBLISH-HOLD"
    if hold_noop "$d" "$hold_line" && pub_tag "$d"; then
      hold_run "$d" "$d/no-such-remote.git" v1.0.0
      _hr_url="$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE git -C "$d/export" config --get remote.origin.url 2>/dev/null)" || _hr_url=""
      if ! hold_bites "$d" && [ "$hr_rc" -ne 0 ] && grep -q 'ls-remote ' <<<" $(tr '\n' ' ' < "$d/.gitshim/calls")" \
         && [ "$_hr_url" = "$d/no-such-remote.git" ] && [ ! -e "$d/no-such-remote.git" ]; then P=FIRE ok "(hold NEGATIVE CONTROL: with the check a no-op the bite MISSes; the run read only the missing local path, and failed)"
      else P=FIRE miss "(hold negative control: rc=$hr_rc git-calls=$hr_gc remote-path=$([ -e "$d/no-such-remote.git" ] && echo created || echo absent))" "$hr_out"; fi
    else
      P=FIRE miss "(hold negative control could not identify exactly one hold check line)"
    fi; rm -rf "$d"

    # --- A RELEASE IS BUILT FROM ITS TAG (ADR-0066). These fixtures are real source repositories (pub_tag): the
    # refusals, the tag's own tree and note, the append, and the push path. Each --push runs the fixture's COPY
    # of the publisher with no sentinel in the fixture, against a bare repository inside it, network off.
    rel_run(){ # $1 = fixture · $2 = REMOTE ("" = none) · rest = arguments -> rl_out, rl_rc. A fresh build each time.
      local _f="$1" _r="$2"; shift 2; rm -rf "$_f/export"
      rl_out="$(GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 REMOTE="$_r" PUBLISH_DEST="$_f/export" \
        pubrun "$_f/release/publish-skeleton.sh" "$@" 2>&1)"; rl_rc=$?; }
    rel_bite(){ # $1 = status of the bite's condition · $2 = label · $3 = shown on a miss
      if [ "$1" -eq 0 ]; then P=FIRE ok "($2)"
      else P=FIRE miss "($2)" "${3:-}"; fi; }
    rel_refused(){ # $1 = fixture · $2 = label · $3 = the refusal's marker · $4 = expected rc · rest = arguments, no remote
      local _f="$1" _l="$2" _m="$3" _x="$4"; shift 4
      rel_run "$_f" "" "$@"
      { [ "$rl_rc" -eq "$_x" ] && grep -qF -- "$_m" <<<"$rl_out" && ! grep -q 'firewall: clean' <<<"$rl_out" && [ ! -e "$_f/export" ]; }
      rel_bite $? "$_l" "rc=$rl_rc: $rl_out"; }
    rel_mkbare(){ inst_git init -q --bare "$1" && pub_git "$1" symbolic-ref HEAD refs/heads/main; }
    rel_refs(){ inst_git -C "$1" for-each-ref --format='%(refname) %(objectname)'; }

    # the fixture helpers refuse what is not a fixture: empty, relative, this repository
    pub_git "" status >/dev/null 2>&1; a=$?; pub_git checks status >/dev/null 2>&1; b=$?; pub_git "$ROOT" status >/dev/null 2>&1; c=$?
    { [ "$a" -eq 97 ] && [ "$b" -eq 97 ] && [ "$c" -eq 97 ]; }
    rel_bite $? "the fixture git helper refuses an empty path, a relative one and this repository" "rc: $a $b $c"
    # untagged --push: refused before any git call, whatever the hold says
    d="$(mk_pubrepo "")"; hold_run "$d" "$d/no-such-remote.git"
    { [ "$hr_rc" -ne 0 ] && grep -q 'needs a release tag' <<<"$hr_out" && [ "$hr_gc" = "0" ] && [ ! -e "$d/export" ] && [ ! -e "$d/no-such-remote.git" ]; }
    rel_bite $? "an untagged --push is refused before any git call: nothing built, nothing at the remote path" "rc=$hr_rc git-calls=$hr_gc: $hr_out"
    rm -rf "$d"
    # no tag named: the scan runs, on the working tree, and leaves nothing that could be published
    d="$(mk_pubrepo "")"; pub_tag "$d"; printf 'uncommitted — %s\n' "$FW_CLIN" > "$d/README.md"
    rel_run "$d" ""
    { [ "$rl_rc" -ne 0 ] && grep -q 'PII tokens found' <<<"$rl_out"; }
    rel_bite $? "with no tag named the scan reads the working tree, even at a tagged commit" "rc=$rl_rc: $rl_out"
    printf 'synthetic skeleton readme\n' > "$d/README.md"; rel_run "$d" ""
    { [ "$rl_rc" -eq 0 ] && grep -q 'firewall: clean' <<<"$rl_out" && grep -q 'No commit and no tag' <<<"$rl_out" \
      && ! inst_git -C "$d/export" rev-parse --verify --quiet HEAD >/dev/null && [ -z "$(inst_git -C "$d/export" tag)" ]; }
    rel_bite $? "a scan with no tag named makes no commit and no tag" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # what may be named
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "synthetic note"; pub_git "$d" tag v1.0.1
    rel_refused "$d" "a name without three numbers is refused" 'not a release name' 1 v1.2
    rel_refused "$d" "a legacy slugged name is refused" 'not a release name' 1 v1.0.0-slug
    rel_refused "$d" "a name with a leading zero is refused: one number, two names" 'not a release name' 1 v1.02.0
    rel_refused "$d" "a revision of a tag is refused" 'not a release name' 1 'v1.0.0~1'
    rel_refused "$d" "a tag this checkout lacks is refused" 'no tag v7.7.7' 1 v7.7.7
    rel_refused "$d" "a lightweight tag is refused" 'not an annotated tag' 1 v1.0.1
    rel_refused "$d" "an unknown option is a usage error, not a quiet dry run" 'usage:' 2 --psuh
    printf '# edited after the tag\n' >> "$d/release/publish-skeleton.sh"
    rel_refused "$d" "an export script that is not the tag's own is refused: its ALLOW list decides what ships" "not v1.0.0's own" 1 v1.0.0
    rm -rf "$d"
    # a release is a tag on main, pushed: a tag cut on a branch, a tag origin lacks, a tag moved here
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "on main"
    pub_git "$d" switch -q -c side; printf 'side\n' >> "$d/README.md"; pub_git "$d" commit -q -am side
    pub_git "$d" tag -a v1.1.0 -m "cut on a branch"; pub_git "$d" push -q origin refs/tags/v1.1.0
    rel_refused "$d" "a tag whose commit is not on origin's main is refused" "not on origin's main" 1 v1.1.0
    pub_git "$d" tag -a v1.2.0 -m "never pushed"
    rel_refused "$d" "a tag origin does not carry is refused" "not on origin as it is here" 1 v1.2.0
    pub_git "$d" update-ref refs/remotes/origin/main side
    rel_refused "$d" "a tag on a branch is refused though a stale remote-tracking main names its commit" "not on origin's main" 1 v1.1.0
    pub_git "$d" switch -q main; pub_git "$d" tag -f -a v1.0.0 -m "moved here" >/dev/null 2>&1
    rel_refused "$d" "a tag moved here, unlike origin's, is refused" "not on origin as it is here" 1 v1.0.0
    rm -rf "$d"
    # a release build goes into an empty folder; the scan alone may reuse one
    d="$(mk_pubrepo "")"; pub_tag "$d"; mkdir -p "$d/keep"; printf 'stale\n' > "$d/keep/stale.md"
    rl_out="$(GIT_ALLOW_PROTOCOL=file REMOTE="" PUBLISH_DEST="$d/keep" pubrun "$d/release/publish-skeleton.sh" v1.0.0 2>&1)"; rl_rc=$?
    { [ "$rl_rc" -ne 0 ] && grep -q 'PUBLISH_DEST is not empty' <<<"$rl_out" && [ -f "$d/keep/stale.md" ] && [ ! -e "$d/keep/.git" ]; }
    rel_bite $? "a release build into a folder that is not empty is refused, and the folder is left as it was" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # git archive applies attributes; an export-subst set in this checkout's untracked info/attributes must abort
    d="$(mk_pubrepo "")"; printf 'synthetic readme $Format:%%an$\n' > "$d/README.md"; pub_tag "$d"
    printf 'README.md export-subst\n' >> "$d/.git/info/attributes"
    rel_run "$d" "" v1.0.0
    { [ "$rl_rc" -ne 0 ] && grep -q 'did not arrive byte for byte' <<<"$rl_out" && [ ! -e "$d/export/.git" ]; }
    rel_bite $? "an attribute that changes the archived bytes aborts the build" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # a clean filter from this machine's global attributes applies at `git add`, after every scan: it must abort
    d="$(mk_pubrepo "")"; printf 'README.md filter=zqxclean\n' > "$d/.attrs"
    rl_out="$(GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=core.attributesFile GIT_CONFIG_VALUE_0="$d/.attrs" \
      GIT_CONFIG_KEY_1=filter.zqxclean.clean GIT_CONFIG_VALUE_1="sed 's/readme/readme $FW_ID/'" \
      PUBLISH_DEST="$d/export" pubrun "$d/release/publish-skeleton.sh" 2>&1)"; rl_rc=$?
    { [ "$rl_rc" -ne 0 ] && grep -q 'staging changed bytes after the scan' <<<"$rl_out" && grep -q 'firewall: clean' <<<"$rl_out"; }
    rel_bite $? "a clean filter that changes bytes at staging, after the scan, aborts" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # the tag's committed tree, both directions: a token only in the working tree cannot abort the build or
    # reach it, and a token committed at the tag aborts it though the working tree has lost it
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "synthetic note"; printf 'uncommitted — %s\n' "$FW_CLIN" > "$d/README.md"; printf 'x\n' > "$d/adr/untracked.md"
    rel_run "$d" "" v1.0.0
    { [ "$rl_rc" -eq 0 ] && grep -q 'firewall: clean' <<<"$rl_out" && ! grep -q "$FW_CLIN" "$d/export/README.md" && [ ! -e "$d/export/adr/untracked.md" ]; }
    rel_bite $? "the build reads the tag's committed tree, never the working tree" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    d="$(mk_pubrepo "$FW_CLIN")"; pub_tag "$d" v1.0.0 "synthetic note"; printf 'cleaned afterwards\n' > "$d/README.md"
    rel_run "$d" "" v1.0.0
    { [ "$rl_rc" -ne 0 ] && grep -q 'PII tokens found' <<<"$rl_out"; }
    rel_bite $? "a token committed at the tag aborts the build though the working tree no longer has it" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # a public copy that cannot be read is not an empty one
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "synthetic note"
    rel_run "$d" "$d/no-such-remote.git" v1.0.0
    { [ "$rl_rc" -ne 0 ] && grep -q 'cannot read the public copy' <<<"$rl_out" && [ ! -e "$d/no-such-remote.git" ]; }
    rel_bite $? "a REMOTE that cannot be read aborts the release build rather than reading as an empty public copy" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # the tag travels: one commit of no source history, the annotated tag on it, the note word for word
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "$(printf 'v1.0.0 — synthetic\n\nAdoption: routine\nRollback: v0.9.0')"
    rel_run "$d" "" v1.0.0; x="$d/export"
    { [ "$rl_rc" -eq 0 ] && [ "$(inst_git -C "$x" rev-list --count HEAD)" = "1" ] && [ "$(inst_git -C "$x" symbolic-ref --short HEAD)" = "main" ] \
      && [ "$(inst_git -C "$x" cat-file -t refs/tags/v1.0.0)" = "tag" ] && [ "$(inst_git -C "$x" rev-parse 'refs/tags/v1.0.0^{commit}')" = "$(inst_git -C "$x" rev-parse HEAD)" ] \
      && [ "$(inst_git -C "$x" for-each-ref --format='%(contents)' refs/tags/v1.0.0)" = "$(pub_git "$d" for-each-ref --format='%(contents)' refs/tags/v1.0.0)" ] \
      && [ "$(inst_git -C "$x" log -1 --format=%s)" = "Tabularium v1.0.0" ]; }
    rel_bite $? "a release build carries the annotated tag and its note on one new commit" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    d="$(mk_pubrepo "")"; pub_tag "$d" v0.0.1 "first"; printf 'v1.0.0 kept as written\n\n  indented line\n\n\n' > "$d/.note-in"
    pub_git "$d" tag -a --cleanup=verbatim -F "$d/.note-in" v1.0.0; pub_git "$d" push -q origin refs/tags/v1.0.0
    rel_run "$d" "" v1.0.0
    inst_git -C "$d/export" cat-file tag refs/tags/v1.0.0 | sed '1,/^$/d' > "$d/.note-pub"
    { [ "$rl_rc" -eq 0 ] && cmp -s "$d/.note-in" "$d/.note-pub"; }
    rel_bite $? "a note written verbatim, trailing blank lines and all, arrives byte for byte" "rc=$rl_rc: $(od -c "$d/.note-pub" | tail -3)"
    rm -rf "$d"
    # a signed tag's signature stays behind: it carries the signer's key. The fixture's signature is a fake
    # block git recognises by its marker, so no key is needed.
    d="$(mk_pubrepo "")"; pub_tag "$d" v0.0.1 "unsigned"
    rel_sig="$(printf 'object %s\ntype commit\ntag v1.0.0\ntagger tester <t@t.test> 1700000000 +0000\n\nv1.0.0 signed note\n-----BEGIN PGP SIGNATURE-----\n\nzqxsigblock\n-----END PGP SIGNATURE-----\n' \
      "$(pub_git "$d" rev-parse HEAD)" | pub_git "$d" mktag)" && pub_git "$d" tag v1.0.0 "$rel_sig" && pub_git "$d" push -q origin refs/tags/v1.0.0
    rel_run "$d" "" v1.0.0; x="$d/export"
    { [ "$rl_rc" -eq 0 ] && ! inst_git -C "$x" cat-file tag refs/tags/v1.0.0 | grep -q -e 'BEGIN PGP' -e zqxsigblock \
      && [ "$(inst_git -C "$x" for-each-ref --format='%(contents)' refs/tags/v1.0.0)" = "v1.0.0 signed note" ]; }
    rel_bite $? "a signed tag's signature is not carried to the public tag; its note is" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # the note is scanned for every class: it reaches the public copy and sits in no file. A hit prints no
    # content. The note has no consent carve-out, so a consent marker on the line does not lift a hit.
    for rel_nc in "a token in the tag's note aborts the build and prints no content|$FW_ID|note naming $FW_ID" \
                  "a brand-class token in the tag's note aborts the build and prints no content|$FW_BRAND|note naming $FW_BRAND" \
                  "a consent-class token in the tag's note aborts though its line carries a consent marker|$FW_CONSENT|$FW_CONSENT discussed ⟨consent: example-disclosure — patient, 2026-07⟩"; do
      IFS='|' read -r rel_nl rel_nt rel_nn <<<"$rel_nc"
      d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "$rel_nn"
      rel_run "$d" "" v1.0.0
      { [ "$rl_rc" -ne 0 ] && grep -q "PII tokens found in v1.0.0's note" <<<"$rl_out" && ! grep -q "$rel_nt" <<<"$rl_out" && [ ! -e "$d/export" ]; }
      rel_bite $? "$rel_nl" "rc=$rl_rc: $rl_out"
      rm -rf "$d"
    done
    d="$(mk_pubrepo "")"; pub_tag "$d" v1.0.0 "$(printf 'a line that ends in %s\n%s opens the next one' "$FW_PAIR_L" "$FW_PAIR_R")"
    rel_run "$d" "" v1.0.0
    { [ "$rl_rc" -ne 0 ] && grep -q 'wrapped brand phrase' <<<"$rl_out" && [ ! -e "$d/export" ]; }
    rel_bite $? "a registry pair split across a hard wrap in the note aborts too" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    # the append: first a root commit, then one commit on top, with what left the tree gone from it
    d="$(mk_pubrepo "")"; b="$d/public.git"; rel_mkbare "$b"; printf 'leaves later\n' > "$d/adr/gone.md"; pub_tag "$d" v1.0.0 "first"
    rel_run "$d" "$b" v1.0.0 --push; first="$(inst_git -C "$b" rev-parse --verify --quiet refs/heads/main)"
    { [ "$rl_rc" -eq 0 ] && [ "$(inst_git -C "$b" rev-list --count main)" = "1" ] && [ "$(inst_git -C "$b" rev-parse 'refs/tags/v1.0.0^{commit}')" = "$first" ]; }
    rel_bite $? "the first release pushes a root commit and its tag" "rc=$rl_rc: $rl_out"
    # a public main no release names (an old display copy, a hosting site's starter README) is not built on
    d2="$(mk_pubrepo "")"; b2="$d2/public.git"; rel_mkbare "$b2"; pub_tag "$d2" v1.0.0 "first"
    pub_git "$d2" push -q "$b2" HEAD:refs/heads/main; rel_before="$(rel_refs "$b2")"
    rel_run "$d2" "$b2" v1.0.0 --push
    { [ "$rl_rc" -ne 0 ] && grep -q 'public main is not a release' <<<"$rl_out" && [ "$(rel_refs "$b2")" = "$rel_before" ]; }
    rel_bite $? "a public main that no release names is refused, not built on" "rc=$rl_rc: $rl_out"
    rm -rf "$d2"
    # a release tag on top of commits the export did not make (a starter commit, a private history)
    d2="$(mk_pubrepo "")"; b2="$d2/public.git"; rel_mkbare "$b2"; pub_tag "$d2" v1.0.0 "first"
    pub_git "$d2" push -q "$b2" HEAD:refs/heads/main refs/tags/v1.0.0; pub_annotate "$d2" v1.1.0 "second"
    rel_before="$(rel_refs "$b2")"
    rel_run "$d2" "$b2" v1.1.0 --push
    { [ "$rl_rc" -ne 0 ] && grep -q 'holds commits this export did not make' <<<"$rl_out" && [ "$(rel_refs "$b2")" = "$rel_before" ]; }
    rel_bite $? "a public main under a release tag but made by someone else is refused" "rc=$rl_rc: $rl_out"
    rm -rf "$d2"
    # a first push whose destination names another default branch: pushed, then flagged, since a plain
    # clone would check out nothing
    d2="$(mk_pubrepo "")"; b2="$d2/public.git"; inst_git init -q --bare "$b2"; pub_git "$b2" symbolic-ref HEAD refs/heads/master; pub_tag "$d2" v1.0.0 "first"
    rel_run "$d2" "$b2" v1.0.0 --push
    { [ "$rl_rc" -eq 3 ] && grep -q 'default branch is not main' <<<"$rl_out" && inst_git -C "$b2" rev-parse --verify --quiet refs/tags/v1.0.0 >/dev/null; }
    rel_bite $? "a first push to a copy whose default branch is not main says so and exits 3" "rc=$rl_rc: $rl_out"
    rm -rf "$d2"
    # the push lands but the lookup after it fails: still said, never a silent exit
    d2="$(mk_pubrepo "")"; b2="$d2/public.git"; rel_mkbare "$b2"; pub_tag "$d2" v1.0.0 "first"
    mkdir -p "$d2/.lookshim"; printf '#!/bin/sh\ncase "$*" in *--symref*) exit 2 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" > "$d2/.lookshim/git"; chmod +x "$d2/.lookshim/git"
    rl_out="$(PATH="$d2/.lookshim:$PATH" GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 REMOTE="$b2" PUBLISH_DEST="$d2/export" \
      pubrun "$d2/release/publish-skeleton.sh" v1.0.0 --push 2>&1)"; rl_rc=$?
    { [ "$rl_rc" -eq 3 ] && grep -q 'default branch could not be read' <<<"$rl_out" && inst_git -C "$b2" rev-parse --verify --quiet refs/tags/v1.0.0 >/dev/null; }
    rel_bite $? "a push that lands while the default-branch lookup fails says it was pushed and exits 3" "rc=$rl_rc: $rl_out"
    rm -rf "$d2"
    # a public copy with refs but no main is not empty: a starter branch, or release tags whose main is gone
    for rel_shape in starter tags; do
      d2="$(mk_pubrepo "")"; b2="$d2/public.git"; rel_mkbare "$b2"; pub_tag "$d2" v1.0.0 "first"
      case "$rel_shape" in
        starter) pub_git "$d2" push -q "$b2" HEAD:refs/heads/master ;;
        tags)    pub_git "$d2" push -q "$b2" refs/tags/v1.0.0; pub_annotate "$d2" v1.1.0 "second" ;;
      esac
      rel_before="$(rel_refs "$b2")"
      rel_run "$d2" "$b2" "$([ "$rel_shape" = tags ] && echo v1.1.0 || echo v1.0.0)" --push
      { [ "$rl_rc" -ne 0 ] && grep -q 'holds refs but no main' <<<"$rl_out" && [ "$(rel_refs "$b2")" = "$rel_before" ]; }
      rel_bite $? "a public copy with refs but no main ($rel_shape) is refused, not treated as empty" "rc=$rl_rc: $rl_out"
      rm -rf "$d2"
    done
    printf 'second release\n' >> "$d/README.md"; rm -f "$d/adr/gone.md"; pub_commit "$d" "second release"; pub_annotate "$d" v1.1.0 "second"
    rel_run "$d" "$b" v1.1.0 --push
    { [ "$rl_rc" -eq 0 ] && [ "$(inst_git -C "$b" rev-parse main~1)" = "$first" ] && [ "$(inst_git -C "$b" rev-list --count main)" = "2" ] \
      && [ "$(inst_git -C "$b" rev-parse 'refs/tags/v1.1.0^{commit}')" = "$(inst_git -C "$b" rev-parse main)" ] && [ "$(inst_git -C "$b" rev-parse 'refs/tags/v1.0.0^{commit}')" = "$first" ] \
      && ! inst_git -C "$b" cat-file -e 'main:adr/gone.md' 2>/dev/null && inst_git -C "$b" cat-file -e 'v1.0.0:adr/gone.md' 2>/dev/null \
      && ! inst_git -C "$b" log --format=%s main | grep -q 'source history'; }
    rel_bite $? "the next release appends one commit: the first and its tag stay, a removed file leaves, no source history enters" "rc=$rl_rc: $rl_out"
    # what the public copy's tags refuse. Nothing moves at the remote.
    rel_before="$(rel_refs "$b")"
    rel_run "$d" "$b" v1.1.0 --push
    { [ "$rl_rc" -ne 0 ] && grep -q 'already on the public copy' <<<"$rl_out" && [ "$(rel_refs "$b")" = "$rel_before" ]; }
    rel_bite $? "a tag already on the public copy is refused" "rc=$rl_rc: $rl_out"
    pub_annotate "$d" v1.1.1 "nothing exported changed"
    rel_run "$d" "$b" v1.1.1 --push
    { [ "$rl_rc" -ne 0 ] && grep -q 'changes no exported file' <<<"$rl_out" && [ "$(rel_refs "$b")" = "$rel_before" ]; }
    rel_bite $? "a release that changes no exported file is refused, not pushed as an empty commit" "rc=$rl_rc: $rl_out"
    printf 'tenth\n' >> "$d/README.md"; pub_commit "$d" "tenth"; pub_annotate "$d" v1.10.0 "tenth"
    rel_run "$d" "$b" v1.10.0 --push; [ "$rl_rc" -eq 0 ]; rel_bite $? "v1.10.0 follows v1.1.0: release numbers compare as numbers" "rc=$rl_rc: $rl_out"
    rel_before="$(rel_refs "$b")"; pub_annotate "$d" v1.9.0 "older by number"
    rel_run "$d" "$b" v1.9.0 --push
    { [ "$rl_rc" -ne 0 ] && grep -q 'older than the public copy' <<<"$rl_out" && [ "$(rel_refs "$b")" = "$rel_before" ]; }
    rel_bite $? "a release older than the public copy's newest is refused" "rc=$rl_rc: $rl_out"
    # no force, both refs or neither: the public main moves after the script read it. The push must be rejected
    # and the moved main stay.
    rel_race(){ # $1 = fixture · $2 = bare · $3 = tag · $4 = the git call the race comes before (default push)
      # -> rl_out, rl_rc; $rel_moved = the commit the race put on main
      local _s="$1/.raceshim" _real _when="${4:-push}"; _real="$(command -v git)"; mkdir -p "$_s"
      rel_moved="$(GIT_AUTHOR_NAME=race GIT_AUTHOR_EMAIL=r@t.test GIT_COMMITTER_NAME=race GIT_COMMITTER_EMAIL=r@t.test \
        inst_git -c commit.gpgsign=false -C "$2" commit-tree 'main^{tree}' -p main -m 'moved by someone else')"
      printf '#!/bin/sh\ncase "$1" in %s) "%s" -C "%s" update-ref refs/heads/main %s ;; esac\nexec "%s" "$@"\n' "$_when" "$_real" "$2" "$rel_moved" "$_real" > "$_s/git"
      chmod +x "$_s/git"; rm -rf "$1/export"
      rl_out="$(PATH="$_s:$PATH" GIT_ALLOW_PROTOCOL=file GIT_TERMINAL_PROMPT=0 REMOTE="$2" PUBLISH_DEST="$1/export" \
        pubrun "$1/release/publish-skeleton.sh" "$3" --push 2>&1)"; rl_rc=$?; rm -rf "$_s"; }
    # a main that moves between the read and the fetch is not built on
    printf 'raced early\n' >> "$d/README.md"; pub_commit "$d" "raced early"; pub_annotate "$d" v1.10.1 "raced early"
    rel_race "$d" "$b" v1.10.1 fetch
    { [ "$rl_rc" -ne 0 ] && grep -q 'moved while this build read it' <<<"$rl_out" && [ "$(inst_git -C "$b" rev-parse main)" = "$rel_moved" ]; }
    rel_bite $? "a public main that moves between its read and its fetch is not built on" "rc=$rl_rc: $rl_out"
    pub_git "$b" update-ref refs/heads/main "$(pub_git "$b" rev-parse 'refs/tags/v1.10.0^{commit}')"
    printf 'raced\n' >> "$d/README.md"; pub_commit "$d" "raced"; pub_annotate "$d" v1.11.0 "raced"
    rel_race "$d" "$b" v1.11.0
    { [ "$rl_rc" -ne 0 ] && [ "$(inst_git -C "$b" rev-parse main)" = "$rel_moved" ] && ! inst_git -C "$b" rev-parse --verify --quiet refs/tags/v1.11.0 >/dev/null; }
    rel_bite $? "the push never forces: a public main that moved after the read rejects it, and the tag does not land alone" "rc=$rl_rc: $rl_out"
    rm -rf "$d"
    unset -f rel_race

    # --- THE WHOLE ROUTE ON THE REAL TREE: this tree's tracked files as the source, a release cut and exported,
    # a stranger's clone of it, a first person set up by the intake procedure, the care installer, the board:
    # green, and only because of the tag (NEGATIVE CONTROL: the tag gone, the release check reds). Then a second
    # release appended: the notice sees it on the public copy's tags, and adopting it stays green. The registry
    # is synthetic, its tokens made up at run time so no tracked file can hold them. The one fixture that copies
    # the tree (ADR-0038's objection was records and gigabytes, per case): tracked files only, once, here only.
    e2e="$(mktemp -d)" || e2e=""; e2e_tok="zqxr$$x$RANDOM"
    e2e_note(){ printf '%s — synthetic\n\nBump: MINOR — synthetic\nAdoption: routine\nWithdrawn protections: none\nGuards changed: none\nRollback: none\n\nsynthetic\n' "$1"; }
    e2e_git(){ pub_git "$e2e/dev" "$@"; }
    if [ -n "$e2e" ] && mkdir -p "$e2e/dev" "$e2e/home" && ( cd "$ROOT" && inst_git ls-files -z | tar -c --null -T - -f - ) | tar -xf - -C "$e2e/dev"; then
      {
        printf "PII_IDENTITY='%sa'\nPII_CLINICAL='%sc'\nPII_BRAND='%sd'\nPII_CONSENT='%se'\n" "$e2e_tok" "$e2e_tok" "$e2e_tok" "$e2e_tok"
        printf "BRAND_ADJ_PAIRS='%sf %sg'\n" "$e2e_tok" "$e2e_tok"
      } > "$e2e/registry.sh"; chmod 600 "$e2e/registry.sh"
      e2e_git init -q; e2e_git symbolic-ref HEAD refs/heads/main
      e2e_git config user.email t@t.test; e2e_git config user.name tester; e2e_git config commit.gpgsign false; e2e_git config core.hooksPath "$e2e/dev/.git/hooks"
      e2e_git config tag.gpgSign false; e2e_git config tag.forceSignAnnotated false
      e2e_git add -A; e2e_git commit -q -m "synthetic source"
      e2e_git tag -a v9.9.9 -m "$(e2e_note v9.9.9)"
      inst_git init -q --bare "$e2e/dev-origin.git"; e2e_git remote add origin "$e2e/dev-origin.git"
      e2e_git push -q origin HEAD:refs/heads/main refs/tags/v9.9.9
      printf '%s\n' "$e2e/registry.sh" > "$e2e/dev/checks/FIREWALL-REGISTRY"
      e2e_out="$(REMOTE="" PUBLISH_DEST="$e2e/x1" pubrun "$e2e/dev/release/publish-skeleton.sh" v9.9.9 2>&1)"; e2e_rc=$?
      rel_bite "$e2e_rc" "the whole route: this tree exports at a tag" "$(printf '%s\n' "$e2e_out" | tail -5)"
      # --no-local: through git's transport, as a stranger's clone goes, not by copying object files, which
      # races a repository that packs itself in the background
      inst_git clone -q --no-local --bare "$e2e/x1" "$e2e/public.git"; inst_git -C "$e2e/public.git" symbolic-ref HEAD refs/heads/main
      inst_git clone -q --no-local "$e2e/public.git" "$e2e/care" 2>/dev/null
      [ -d "$e2e/care/.git" ]; rel_bite $? "the whole route: a stranger's full clone of the public copy" ""
      e2e_cgit(){ [ -d "$e2e/care/.git" ] && pub_git "$e2e/care" "$@"; }
      e2e_care(){ ( cd "$e2e/care" || exit 97; env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY -u REMOTE HOME="$e2e/home" "$@" ); }
      e2e_cgit config core.hooksPath "$e2e/care/.git/hooks"
      # the intake procedure, _templates/INTAKE.md section 1, for one person who declines private mode
      e2e_p="$e2e/care/patients/szroute"; mkdir -p "$e2e_p/med/handouts" "$e2e_p/med/sources" "$e2e_p/med/_inbox"
      sed -e 's/{{NAME}}/Synthetic Route/g' -e 's/{{DATE}}/2026-01-01/g' "$e2e/care/_templates/profile.md" > "$e2e_p/profile.md"
      sed -e 's/{{NAME}}/Synthetic Route/g' -e 's/{{DATE}}/2026-01-01/g' "$e2e/care/_templates/medications.md" > "$e2e_p/medications.md"
      sed -e 's/{{NAME}}/Synthetic Route/g' -e 's/{{DATE}}/2026-01-01/g' "$e2e/care/_templates/person/med/handouts/INDEX.md" > "$e2e_p/med/handouts/INDEX.md"
      printf '# Roster\n\n- szroute — self\n' > "$e2e/care/patients/README.md"
      e2e_out="$(e2e_care python3 -m tools.person_ownership --root . init szroute 2>&1)"; e2e_rc=$?
      rel_bite "$e2e_rc" "the whole route: the first person's ledger is initialised" "$e2e_out"
      e2e_out="$(e2e_care bash checks/install-instance.sh care v9.9.9 2>&1)"; e2e_rc=$?
      rel_bite "$e2e_rc" "the whole route: the care installer pins the tag" "$(printf '%s\n' "$e2e_out" | tail -5)"
      e2e_out="$(e2e_care bash checks/check.sh 2>&1)"; e2e_rc=$?
      { [ "$e2e_rc" -eq 0 ] && grep -q 'L19 CARE anchor: HEAD = pinned release v9.9.9, reachable from origin' <<<"$e2e_out"; }
      rel_bite $? "the whole route: a first care session on a public clone ends green" "rc=$e2e_rc: $(printf '%s\n' "$e2e_out" | grep -E '^FAIL|^OK')"
      e2e_cgit tag -d v9.9.9 >/dev/null 2>&1
      e2e_out="$(e2e_care bash checks/check.sh 2>&1)"; e2e_rc=$?
      { [ "$e2e_rc" -ne 0 ] && grep -q 'FAIL \[L19\].*does not exist in this checkout' <<<"$e2e_out"; }
      rel_bite $? "the whole route NEGATIVE CONTROL: the same clone without its tag reds on the release check" "rc=$e2e_rc: $(printf '%s\n' "$e2e_out" | grep -E '^FAIL|^OK')"
      e2e_cgit fetch -q --tags origin 2>/dev/null
      # the second release: the same script builds it on the public main; this bite's own push stands in for the
      # ceremony, since a copy of this tree can carry the hold
      printf '\nsynthetic second release\n' >> "$e2e/dev/README.md"; e2e_git add README.md; e2e_git commit -q -m "synthetic second"
      e2e_git tag -a v9.10.0 -m "$(e2e_note v9.10.0)"; e2e_git push -q origin HEAD:refs/heads/main refs/tags/v9.10.0
      e2e_out="$(REMOTE="$e2e/public.git" PUBLISH_DEST="$e2e/x2" pubrun "$e2e/dev/release/publish-skeleton.sh" v9.10.0 2>&1)"; e2e_rc=$?
      inst_git -C "$e2e/x2" push -q origin refs/heads/main refs/tags/v9.10.0 2>/dev/null
      { [ "$e2e_rc" -eq 0 ] && [ "$(inst_git -C "$e2e/public.git" rev-list --count main)" = "2" ]; }
      rel_bite $? "the whole route: the second release appends on the public main" "rc=$e2e_rc: $(printf '%s\n' "$e2e_out" | tail -5)"
      e2e_out="$(e2e_care bash setup/release-notice.sh 2>&1)"; e2e_rc=$?
      { [ "$e2e_rc" -eq 1 ] && grep -qx 'pinned=v9.9.9' <<<"$e2e_out" && grep -qx 'newest=v9.10.0' <<<"$e2e_out" && grep -qx 'gap=minor' <<<"$e2e_out"; }
      rel_bite $? "the whole route: the release notice sees the public copy's tags" "rc=$e2e_rc: $e2e_out"
      e2e_out="$(e2e_care bash setup/adopt-release.sh 2>&1)"; e2e_rc=$?
      rel_bite "$e2e_rc" "the whole route: adopting the appended release ends green" "$(printf '%s\n' "$e2e_out" | tail -5)"
      e2e_out="$(e2e_care bash setup/release-notice.sh 2>&1)"; e2e_rc=$?
      { [ "$e2e_rc" -eq 0 ] && grep -qx 'pinned=v9.10.0' <<<"$e2e_out" && grep -qx 'gap=none' <<<"$e2e_out"; }
      rel_bite $? "the whole route: after adopting, the notice has nothing to say" "rc=$e2e_rc: $e2e_out"
    else
      rel_bite 1 "the whole route: could not copy this tree's tracked files" ""
    fi
    [ -z "$e2e" ] || rm -rf "$e2e"
    unset -f e2e_note e2e_git e2e_care e2e_cgit 2>/dev/null

    # --- THE WRAPPED-BRAND ADJACENCY LANE: the main ERE is line-oriented, so a guarded two-word phrase broken
    # by a hard wrap, Markdown emphasis, a link or an inline tag would cross it. Pairs come from the registry
    # (BRAND_ADJ_PAIRS); the fixture's brand CLASS is an opaque token, so only this lane can produce these
    # aborts. The lane lowercases and keeps ASCII and accented Latin letters as word letters.
    wb_split(){ # $1=label $2=first word $3=second word $4=shape  -> expect ABORT
      local d; d="$(mk_pubrepo "")"; mkdir -p "$d/adr"
      case "$4" in
        wrap)   printf 'a line that ends in %s\n%s opens the next one\n' "$2" "$3" > "$d/adr/wb.md" ;;
        emph)   printf 'inline *%s*, %s and on we go\n' "$2" "$3" > "$d/adr/wb.md" ;;
        link)   printf 'see [%s](http://example.invalid/x) %s below\n' "$2" "$3" > "$d/adr/wb.md" ;;
        markup) printf '%s<br/>%s\n' "$2" "$3" > "$d/adr/wb.md" ;;
      esac
      fw_expect "wrapped-brand: $1" "$d" abort 'wrapped brand phrase'; }
    wb_clean(){ # $1=label $2=file body  -> expect CLEAN
      local d; d="$(mk_pubrepo "")"; mkdir -p "$d/adr"; printf '%s' "$2" > "$d/adr/wb.md"
      fw_expect "wrapped-brand precision: $1 passes clean" "$d" clean ""; }
    wb_split "a registry pair split across a hard wrap aborts"  "$FW_PAIR_L" "$FW_PAIR_R" wrap
    wb_split "the same pair split by Markdown emphasis aborts"  "$FW_PAIR_L" "$FW_PAIR_R" emph
    wb_split "the same pair split by a Markdown link aborts"    "$FW_PAIR_L" "$FW_PAIR_R" link
    wb_split "the same pair split by an inline HTML tag aborts" "$FW_PAIR_L" "$FW_PAIR_R" markup
    # PRECISION three ways: the pair is ORDERED, each side is a WHOLE word, a blank line resets adjacency
    wb_clean "the same two words in the wrong order"   "$(printf 'a line that ends in %s\n%s opens the next one\n' "$FW_PAIR_R" "$FW_PAIR_L")"
    wb_clean "a longer word merely starting with the left side" "$(printf 'a line that ends in %sbet\n%s opens the next one\n' "$FW_PAIR_L" "$FW_PAIR_R")"
    wb_clean "the pair separated by a blank line (paragraph reset)" "$(printf 'a line that ends in %s\n\n%s opens the next one\n' "$FW_PAIR_L" "$FW_PAIR_R")"
    # ACCENTED LETTERS: a pair word with a diacritic matches — capitals in the text, lower case in the
    # registry. Precision: the same words spelled without their diacritics are different words.
    wb_split "an accented pair in capitals split across a hard wrap aborts" "GĘŚLĄ" "Jaźń" wrap
    wb_clean "the accented pair spelled without its diacritics" "$(printf 'a line that ends in gesla\njazn opens the next one\n')"
    # FAIL CLOSED on the variable itself: absent and empty are the same answer, before any scan verdict; a
    # pair that is not two sides is an UNSCANNED lane and aborts as a scan error
    d="$(mk_pubrepo "")"; rf="$(fw_regfile "$d")"
    grep -v '^BRAND_ADJ_PAIRS=' "$rf" > "$d/checks/.wbreg" && mv "$d/checks/.wbreg" "$rf" && chmod 600 "$rf"
    fw_expect "a registry with no BRAND_ADJ_PAIRS aborts before any scan verdict" "$d" abort 'BRAND_ADJ_PAIRS missing'
    d="$(mk_pubrepo "")"; rf="$(fw_regfile "$d")"
    sed "s|^BRAND_ADJ_PAIRS=.*|BRAND_ADJ_PAIRS=''|" "$rf" > "$d/checks/.wbreg" && mv "$d/checks/.wbreg" "$rf" && chmod 600 "$rf"
    fw_expect "an EMPTY BRAND_ADJ_PAIRS aborts too" "$d" abort 'BRAND_ADJ_PAIRS missing'
    d="$(mk_pubrepo "")"; rf="$(fw_regfile "$d")"
    sed "s|^BRAND_ADJ_PAIRS=.*|BRAND_ADJ_PAIRS='oneword'|" "$rf" > "$d/checks/.wbreg" && mv "$d/checks/.wbreg" "$rf" && chmod 600 "$rf"
    fw_expect "a malformed pair fails the lane CLOSED as a scan error" "$d" abort 'wrapped-brand scan errored'

    # --- THE EVAL-CASE CLASSIFICATION (ADR-0049 publish posture): `evals/cases` is not a directory ALLOW
    # entry, so a case file that merely appears in the tree is private. That default is safe only while
    # "private" is a decision: every evals/cases/*.md must be an ALLOW entry OR a line in evals/cases/HOLDOUT.
    # Static (no export run) and fail closed — an unreadable ALLOW block is rc=2, no case examined rc=3.
    holdout_unclassified(){ # $1 = tree root -> unclassified paths on stdout; rc=2 = could not classify
      local _r="$1" _pub="$1/release/publish-skeleton.sh" _hold="$1/evals/cases/HOLDOUT"
      local _allow _list _c _rel _bad="" _grc _n=0
      _allow="$(allow_entries "$_pub")" || return 2
      _list=""
      # a MISSING HOLDOUT means the holdout set is empty, which can only make this stricter
      if [ -f "$_hold" ]; then
        _list="$(sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$_hold" | grep -v '^$')" || _list=""
      fi
      for _c in "$_r"/evals/cases/*.md; do
        [ -f "$_c" ] || continue
        _n=$((_n+1))
        _rel="evals/cases/$(basename "$_c")"
        # here-strings, never a pipe: under pipefail a `printf | grep -q` reports printf's SIGPIPE
        grep -qxF -- "$_rel" <<<"$_allow"; _grc=$?
        [ "$_grc" -eq 0 ] && continue
        [ "$_grc" -ge 2 ] && return 2
        grep -qxF -- "$_rel" <<<"$_list"; _grc=$?
        [ "$_grc" -eq 0 ] && continue
        [ "$_grc" -ge 2 ] && return 2
        _bad="$_bad $_rel"
      done
      [ "$_n" -ge 1 ] || return 3
      printf '%s' "$_bad"; return 0; }
    hu="$(holdout_unclassified "$ROOT")"; rc=$?
    if [ "$rc" -eq 0 ] && [ -z "$hu" ]; then ok "(every evals/cases/*.md is classified — ALLOW-listed or named in evals/cases/HOLDOUT)"
    else miss "(eval-case classification: rc=$rc — 2 = ALLOW block unparseable, 3 = no evals/cases/*.md examined, else unclassified:$hu)"; fi
    # the fixture directions; EV-99 is synthetic and matches no real case
    hd="$(mktemp -d)"; mkdir -p "$hd/checks" "$hd/release" "$hd/evals/cases"
    cp "$PUB" "$hd/release/publish-skeleton.sh"
    printf 'synthetic case spec\n' > "$hd/evals/cases/EV-99-holdout-bite.md"
    hu="$(holdout_unclassified "$hd")"; rc=$?
    if [ "$rc" -eq 0 ] && [ "$hu" = " evals/cases/EV-99-holdout-bite.md" ]; then ok "(an eval case in neither list is caught — the classification is fail-closed)"
    else miss "(an unclassified eval case went unnoticed, rc=$rc):$hu"; fi
    printf '# synthetic holdout list\nevals/cases/EV-99-holdout-bite.md\n' > "$hd/evals/cases/HOLDOUT"
    hu="$(holdout_unclassified "$hd")"; rc=$?
    if [ "$rc" -eq 0 ] && [ -z "$hu" ]; then ok "(naming the case in HOLDOUT classifies it — held back is an accepted answer)"
    else miss "(a HOLDOUT-listed case still read as unclassified, rc=$rc):$hu"; fi
    rm -f "$hd/evals/cases/HOLDOUT"
    awk '/^ALLOW=\(/{print; print "  evals/cases/EV-99-holdout-bite.md"; next} {print}' \
      "$PUB" > "$hd/release/publish-skeleton.sh"
    hu="$(holdout_unclassified "$hd")"; rc=$?
    if [ "$rc" -eq 0 ] && [ -z "$hu" ]; then ok "(an ALLOW entry classifies it too — promotion is the other accepted answer)"
    else miss "(an ALLOW-listed case still read as unclassified, rc=$rc):$hu"; fi
    rm -f "$hd/release/publish-skeleton.sh"
    hu="$(holdout_unclassified "$hd")"; rc=$?
    if [ "$rc" -eq 2 ]; then ok "(an unreadable ALLOW block fails the classification CLOSED, not clean)"
    else miss "(missing ALLOW block should be rc=2, got rc=$rc):$hu"; fi
    rm -rf "$hd"
