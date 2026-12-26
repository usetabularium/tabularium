# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - instance installer (`install-instance.sh`): existing settings keys and deny rules survive the merge; a
#   fresh `dev` install writes the marker, four executable hooks and the read-guard settings, and a second run
#   is `unchanged` with no duplicate hook; the context-health hook is wired in `dev` and removed by a `care`
#   run, which keeps the operator's own hooks; a Tabularium hook sharing an entry with the operator's own
#   moves to an entry of its own, the operator's matcher untouched; a correct private-mode identifier split
#   verifies, and a copy of the identifier left beside the registry un-verifies it and restores the registry's
#   protection; private mode's setup costs the install one line and never its exit code; an unknown mode
#   is refused with nothing written. In care: an install that fails late (a missing
#   skill source) leaves the previous pin, while a complete one writes it last; a tag that is not checked out is refused with nothing written, the one at HEAD
#   accepted; a skill, Tabularium git hook and settings hooks of its own that the release does not ship are
#   removed, each printed — a hook sharing an entry leaves it alone, the operator's hook and matcher in place —
#   while what the release ships and the operator's own skill, hook and entry come through intact; below a
#   newer release, its skill and a hook outside the four known names, each byte for byte a release tag's own,
#   are removed, while an edited released skill and a headed hook of other bytes stay with a warning and the
#   operator's own skill and an unmarked hook stay without one. The release notice's start hook (matcher
#   `startup`) and `/update` are installed once in care, never in dev, and a release without the hook's
#   script removes it.

# install-instance.sh — ADR-0050's per-instance untracked inventory, executable. Its load-bearing properties
# are IDEMPOTENCE and MERGE-NOT-REPLACE (an operator's own settings survive). Fixtures are synthetic minimal
# repos built with the inherited git environment STRIPPED; nothing touches this repository's own hooks or
# .claude/settings.local.json.
INSTINST="$ROOT/checks/install-instance.sh"
if [ ! -x "$INSTINST" ]; then
  miss "(install-instance: checks/install-instance.sh is missing or not executable)"
elif ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  skip install-instance "git or python3 absent — the install-instance bites were NOT run"
else
  # the installer refuses a tree whose skill sources or check.sh are missing, so the fixture carries them
  # (copied, never synthesised); check.sh answers `--instance-mode` for the checkout family
  ii_mk(){ local d s; d="$(mktemp -d)"; mkdir -p "$d/checks/git-hooks"
    : > "$d/CLAUDE.md"
    cp "$ROOT"/checks/git-hooks/* "$d/checks/git-hooks/"; chmod +x "$d/checks/git-hooks/"*
    cp "$INSTINST" "$d/checks/install-instance.sh"; chmod +x "$d/checks/install-instance.sh"; cp "$ROOT/checks/config-paths.sh" "$d/checks/"
    for s in architect private guard-admission update; do
      mkdir -p "$d/tools/claude-skills/$s"
      cp "$ROOT/tools/claude-skills/$s/SKILL.md" "$d/tools/claude-skills/$s/SKILL.md"
    done
    cp "$ROOT/checks/check.sh" "$d/checks/check.sh"; chmod +x "$d/checks/check.sh"
    mkdir -p "$d/tools/private-mode"; cp "$ROOT/tools/private-mode/check-setup.sh" "$ROOT/tools/private-mode/id-schemes.tsv" "$d/tools/private-mode/"
    # present, so a care run removes a context-health hook because care never runs it, not because the
    # script is missing
    mkdir -p "$d/tools/claude-hooks"; cp "$ROOT/tools/claude-hooks/context-health.py" "$ROOT/tools/claude-hooks/release-notice.py" "$d/tools/claude-hooks/"
    inst_git -C "$d" init -q >/dev/null 2>&1
    inst_git -C "$d" config core.hooksPath "$d/.git/hooks"
    printf '%s\n' "$d"; }
  # ii_n settings event needle: how many hooks of that event run the needle (-1 = unreadable); ii_hookn counts
  # the read guard (1 = wired; 2 = a duplicate was added), ii_chn context-health (1 = wired)
  ii_n(){ python3 - "$@" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    print("-1"); raise SystemExit(0)
print(sum(1 for e in d.get("hooks", {}).get(sys.argv[2], []) or [] for h in (e.get("hooks") or [])
          if isinstance(h, dict) and sys.argv[3] in (h.get("command") or "")))
PY
  }
  ii_hookn(){ ii_n "$1" PreToolUse registry-read-guard.py; }; ii_chn(){ ii_n "$1" PostToolUse context-health.py; }
  # a dotted probe: prints the value at a path, or NONE
  ii_val(){ python3 - "$1" "$2" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    print("NONE"); raise SystemExit(0)
cur = d
for part in sys.argv[2].split("."):
    if isinstance(cur, dict) and part in cur:
        cur = cur[part]
    else:
        print("NONE"); raise SystemExit(0)
print(json.dumps(cur, sort_keys=True))
PY
  }

  # MERGE, never replace: an operator's own settings keys survive untouched and the deny belt is appended
  # to the existing list rather than overwriting it
  d="$(ii_mk)"; mkdir -p "$d/.claude"
  printf '{\n  "model": "opus",\n  "permissions": { "allow": ["Bash(ls:*)"], "deny": ["Read(./secret)"] }\n}\n' > "$d/.claude/settings.local.json"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  ii_model="$(ii_val "$d/.claude/settings.local.json" model)"
  ii_allow="$(ii_val "$d/.claude/settings.local.json" permissions.allow)"
  ii_deny="$(ii_val "$d/.claude/settings.local.json" permissions.deny)"
  if [ "$rc" -eq 0 ] && [ "$ii_model" = '"opus"' ] && [ "$ii_allow" = '["Bash(ls:*)"]' ] \
     && grep -qF 'Read(./secret)' <<<"$ii_deny" && grep -qF 'Read(./checks/PRIVATE-MODE-ID)' <<<"$ii_deny" \
     && [ "$(ii_hookn "$d/.claude/settings.local.json")" = "1" ]; then ok "(install-instance: pre-existing settings keys and deny rules survive the merge)"
  else miss "(install-instance merge (rc=$rc, model=$ii_model, allow=$ii_allow))"; fi
  rm -rf "$d"
  # control: a fresh DEV instance — marker written, all four commit-path hooks installed and executable,
  # settings created with exactly one read-guard hook — and a second run reports unchanged everywhere
  d="$(ii_mk)"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  ii_exec=0; for h in pre-commit commit-msg pre-merge-commit pre-push; do [ -x "$d/.git/hooks/$h" ] && ii_exec=$((ii_exec+1)); done
  if [ "$rc" -eq 0 ] && grep -qF 'marker: written' <<<"$out" && [ "$(cat "$d/.tabularium-instance")" = "dev" ] \
     && [ "$ii_exec" -eq 4 ] && [ "$(ii_hookn "$d/.claude/settings.local.json")" = "1" ] \
     && [ "$(ii_chn "$d/.claude/settings.local.json")" = "1" ]; then ok "(install-instance dev: marker written, 4/4 hooks installed executable, settings created with the read-guard and context-health hooks)"
  else miss "(install-instance dev (rc=$rc, hooks=$ii_exec/4, read-guard entries=$(ii_hookn "$d/.claude/settings.local.json"), context-health entries=$(ii_chn "$d/.claude/settings.local.json")))"; fi
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -qF 'marker: unchanged' <<<"$out" && grep -qF 'hooks: unchanged' <<<"$out" \
     && grep -qF 'settings: unchanged' <<<"$out" && [ "$(ii_hookn "$d/.claude/settings.local.json")" = "1" ] \
     && [ "$(ii_chn "$d/.claude/settings.local.json")" = "1" ]; then ok "(install-instance: a second run reports unchanged everywhere and adds no duplicate hook)"
  else miss "(install-instance idempotence (rc=$rc, read-guard entries=$(ii_hookn "$d/.claude/settings.local.json"), context-health entries=$(ii_chn "$d/.claude/settings.local.json")))"; fi
  rm -rf "$d"
  # private mode's local tools: a setup check that finds something missing (exit 1) costs the install exactly
  # one line, its own last line, and never the exit code; the planted check answers only to --summary (the full
  # report would call Ollama and point at install commands the installer never prints)
  d="$(ii_mk)"
  printf '#!/bin/sh\n[ "$1" = --summary ] || { echo "private mode setup: run without --summary"; exit 1; }\necho "a report line"\necho "private mode setup: incomplete — missing poppler. Planted."\nexit 1\n' \
    > "$d/tools/private-mode/check-setup.sh"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ "$(grep -c '^private mode setup: ' <<<"$out")" = "1" ] \
     && grep -qx 'private mode setup: incomplete — missing poppler. Planted.' <<<"$out" && ! grep -qF 'a report line' <<<"$out"; then ok "(install-instance: private mode's setup is reported in one line, and a missing tool never fails the install)"
  else miss "(install-instance, private mode setup line (rc=$rc, lines=$(grep -c '^private mode setup: ' <<<"$out")))"; fi
  rm -rf "$d"
  # an unknown mode is refused before anything is written — no marker, no hook (the retired
  # `migration:<date>` included, ADR-0050 point 14). The clean twin is the fresh `dev` install
  # above, on the same fixture shape.
  d="$(ii_mk)"
  out="$(bash "$d/checks/install-instance.sh" staging 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && grep -qF "mode must be dev | care (got 'staging')" <<<"$out" \
     && [ ! -e "$d/.tabularium-instance" ] && [ ! -e "$d/.git/hooks/pre-commit" ] && [ ! -e "$d/.git/hooks/pre-push" ]; then ok "(install-instance: an unknown mode is refused, nothing written)"
  else miss "(install-instance, unknown mode (rc=$rc))" "$out"; fi
  rm -rf "$d"
  # the context-health notice is a development-tree hook: a CARE run wires the read-guard, removes an entry
  # an earlier development install left, and keeps the operator's own PostToolUse hook
  d="$(ii_mk)"; mkdir -p "$d/.claude"
  printf '{"hooks":{"PostToolUse":[{"matcher":"Write|Edit","hooks":[{"type":"command","command":"python3 \\"$CLAUDE_PROJECT_DIR/tools/claude-hooks/context-health.py\\""}]},{"matcher":"Bash","hooks":[{"type":"command","command":"true # operator-own"}]}]}}\n' > "$d/.claude/settings.local.json"
  out="$(bash "$d/checks/install-instance.sh" care 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ "$(ii_hookn "$d/.claude/settings.local.json")" = "1" ] \
     && [ "$(ii_chn "$d/.claude/settings.local.json")" = "0" ] && grep -qF 'removed (care)' <<<"$out" \
     && grep -qF 'operator-own' "$d/.claude/settings.local.json"; then ok "(install-instance care: read-guard wired, a leftover context-health hook removed, the operator's own hook kept)"
  else miss "(install-instance care (rc=$rc, read-guard entries=$(ii_hookn "$d/.claude/settings.local.json"), context-health entries=$(ii_chn "$d/.claude/settings.local.json")))"; fi
  rm -rf "$d"
  # the release notice (ADR-0055 companion): a CARE install wires its SessionStart hook, one entry under
  # matcher `startup`, and the /update skill, and a second run is unchanged; a DEV install gets neither.
  # A release that does not ship the adapter (a rollback) loses the hook, printed.
  ii_rn(){ python3 - "$1/.claude/settings.local.json" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    print("none"); raise SystemExit(0)
hits = [e.get("matcher") for e in d.get("hooks", {}).get("SessionStart", []) or []
        for h in (e.get("hooks") or []) if "release-notice.py" in (h.get("command") or "")]
print(" ".join(hits) if hits else "none")
PY
  }
  d="$(ii_mk)"
  out="$(bash "$d/checks/install-instance.sh" care 2>&1)"; rc=$?
  out2="$(bash "$d/checks/install-instance.sh" care 2>&1)"; rc2=$?
  dv="$(ii_mk)"; outd="$(bash "$dv/checks/install-instance.sh" dev 2>&1)"; rcd=$?
  if [ "$rc" -eq 0 ] && [ "$(ii_rn "$d")" = "startup" ] && cmp -s "$ROOT/tools/claude-skills/update/SKILL.md" "$d/.claude/skills/update/SKILL.md" \
     && [ "$rc2" -eq 0 ] && grep -qF 'settings: unchanged (read-guard hook, release-notice hook' <<<"$out2" && [ "$(ii_rn "$d")" = "startup" ] \
     && [ "$rcd" -eq 0 ] && [ "$(ii_rn "$dv")" = "none" ] && [ ! -e "$dv/.claude/skills/update" ]; then ok "(install-instance care: the release-notice hook (matcher startup) and /update are installed once; dev gets neither)"
  else miss "(install-instance, release notice (care rc=$rc/$rc2, hook=$(ii_rn "$d"); dev rc=$rcd, hook=$(ii_rn "$dv")))" "$out2"; fi
  rm -rf "$dv"
  rm -f "$d/tools/claude-hooks/release-notice.py"
  out="$(bash "$d/checks/install-instance.sh" care 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ "$(ii_rn "$d")" = "none" ] && grep -qF 'runs tools/claude-hooks/release-notice.py, which this release does not ship' <<<"$out"; then ok "(install-instance care: a release without the notice's adapter removes its hook, printed)"
  else miss "(install-instance care, release notice rollback (rc=$rc, hook=$(ii_rn "$d")))" "$out"; fi
  rm -rf "$d"
  # a Tabularium hook found in an entry it shares with the operator's own hook moves to an entry of its
  # own: the operator's hook keeps its matcher (a rewritten shared matcher silently re-scoped it), and a
  # second run is unchanged
  ii_shared(){ python3 - "$1" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))["hooks"]
def home(event, needle):
    hits = [e for e in d.get(event, []) if any(needle in (h.get("command") or "") for h in e.get("hooks", []))]
    return hits[0] if len(hits) == 1 else None
op_pre, rg = home("PreToolUse", "operator-pre"), home("PreToolUse", "registry-read-guard.py")
op_post, ch = home("PostToolUse", "operator-post"), home("PostToolUse", "context-health.py")
ok = (op_pre and op_pre["matcher"] == "Bash" and len(op_pre["hooks"]) == 1
      and rg and len(rg["hooks"]) == 1 and "Read" in rg["matcher"].split("|")
      and op_post and op_post["matcher"] == "Bash|Write|Edit" and len(op_post["hooks"]) == 1
      and ch and len(ch["hooks"]) == 1 and ch["matcher"] == "Write|Edit")
print("ok" if ok else "bad")
PY
  }
  d="$(ii_mk)"; mkdir -p "$d/.claude"
  printf '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"true # operator-pre"},{"type":"command","command":"python3 \\"$CLAUDE_PROJECT_DIR/tools/claude-hooks/registry-read-guard.py\\""}]}],"PostToolUse":[{"matcher":"Bash|Write|Edit","hooks":[{"type":"command","command":"true # operator-post"},{"type":"command","command":"python3 \\"$CLAUDE_PROJECT_DIR/tools/claude-hooks/context-health.py\\""}]}]}}\n' > "$d/.claude/settings.local.json"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  ii_s1="$(ii_shared "$d/.claude/settings.local.json")"
  out2="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc2=$?
  if [ "$rc" -eq 0 ] && [ "$ii_s1" = "ok" ] && [ "$rc2" -eq 0 ] && grep -qF 'settings: unchanged' <<<"$out2" \
     && [ "$(ii_shared "$d/.claude/settings.local.json")" = "ok" ]; then ok "(install-instance: hooks sharing an entry with the operator's own move out; the operator's matchers survive, a second run is unchanged)"
  else miss "(install-instance shared entry (rc=$rc/$rc2, layout=$ii_s1))"; fi
  rm -rf "$d"
  # the read-guard's matcher covers every tool the hook handles, in a care and in a development install: every
  # tool name the hook compares its `tool` with (the file tools and Grep, found in its source), its SHELL_TOOLS and
  # PM_UPLOAD_TOOLS, and the connector wildcard (the hook's source is read, never run). A tool the matcher drops is
  # a tool the hook never sees. ii_rgmiss prints the handled tools the installed matcher lacks, "NONE", or "ERROR"
  # when it cannot tell (the file tools and Grep must be among the names found, or the reading itself is broken).
  ii_rgmiss(){ python3 - "$1" "$ROOT/tools/claude-hooks/registry-read-guard.py" <<'PY'
import ast, json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    tree = ast.parse(open(sys.argv[2], encoding="utf-8").read())
    sets = {}
    for n in ast.walk(tree):
        if isinstance(n, ast.Assign) and len(n.targets) == 1 and isinstance(n.targets[0], ast.Name) \
           and n.targets[0].id in ("SHELL_TOOLS", "PM_UPLOAD_TOOLS"):
            sets[n.targets[0].id] = set(ast.literal_eval(n.value))
    if len(sets) != 2 or not all(sets.values()):
        raise ValueError("hook tool sets not read")
    named = set()
    for n in ast.walk(tree):
        if isinstance(n, ast.Compare) and isinstance(n.left, ast.Name) and n.left.id == "tool":
            for c in n.comparators:
                for v in (c.elts if isinstance(c, (ast.Tuple, ast.Set, ast.List)) else [c]):
                    if isinstance(v, ast.Constant) and isinstance(v.value, str):
                        named.add(v.value)
    if not {"Read", "Edit", "Write", "MultiEdit", "NotebookEdit", "Grep"} <= named:
        raise ValueError("hook file tools not read")
    want = named | {"mcp__.*"} | sets["SHELL_TOOLS"] | sets["PM_UPLOAD_TOOLS"]
    have = set()
    for e in d["hooks"]["PreToolUse"]:
        if any("registry-read-guard.py" in (h.get("command") or "") for h in e.get("hooks", [])):
            have |= set((e.get("matcher") or "").split("|"))
    print(" ".join(sorted(want - have)) or "NONE")
except Exception:
    print("ERROR")
PY
  }
  # drop one tool from the installed matcher (the control: the bite must see it go)
  ii_rgdrop(){ python3 - "$1" "$2" <<'PY'
import json, sys
p, tool = sys.argv[1], sys.argv[2]
d = json.load(open(p, encoding="utf-8"))
for e in d["hooks"]["PreToolUse"]:
    if any("registry-read-guard.py" in (h.get("command") or "") for h in e.get("hooks", [])):
        e["matcher"] = "|".join(t for t in e["matcher"].split("|") if t != tool)
json.dump(d, open(p, "w", encoding="utf-8"))
PY
  }
  for ii_m in dev care; do
    d="$(ii_mk)"
    out="$(bash "$d/checks/install-instance.sh" $ii_m 2>&1)"; rc=$?
    ii_rgs="$d/.claude/settings.local.json"
    ii_r0="$(ii_rgmiss "$ii_rgs")"
    ii_rb=""; for ii_t in Bash Grep SendUserFile 'mcp__.*'; do ii_rgdrop "$ii_rgs" "$ii_t"; ii_rb="$ii_rb [$(ii_rgmiss "$ii_rgs")]"; done
    if [ "$rc" -eq 0 ] && [ "$ii_r0" = "NONE" ] && [ "$ii_rb" = " [Bash] [Bash Grep] [Bash Grep SendUserFile] [Bash Grep SendUserFile mcp__.*]" ]; then ok "(install-instance $ii_m: the read-guard matcher covers every tool the hook handles; each tool dropped from it is reported (control))"
    else miss "(install-instance $ii_m, read-guard matcher (rc=$rc, missing='$ii_r0', after drops:$ii_rb))"; fi
    rm -rf "$d"
  done
  # extra: the private-mode identifier split check. The installer verifies the split
  # content-blind and only then drops the registry's deny rules, so a false "split verified" would let a
  # session read the registry. Synthetic registry carrying the documented fold-in block (extracted from
  # checks/topics/relay-and-export.md, the text the operator copies) and a private file, both OUTSIDE the fixture repository.
  ii_pmblock="$(awk '/<!-- private-mode-id-block:begin -->/{f=1; next} /<!-- private-mode-id-block:end -->/{f=0} f' "$ROOT/checks/topics/relay-and-export.md" | sed '/^```/d')"
  ii_split(){ # $1 = fixture repo · $2 = external dir -> a correctly split synthetic registry + private file + pointers
    printf "PII_IDENTITY='zqx1aa'\nPII_CLINICAL='zqx3cc'\nPII_BRAND='zqx4dd'\nPII_CONSENT='zqx5ee'\n" > "$2/firewall-registry.sh"
    printf '%s\n' "$ii_pmblock" | sed "s#/ABSOLUTE/PATH/OF/private-mode-id.sh#$2/private-mode-id.sh#" >> "$2/firewall-registry.sh"
    printf "PII_PRIVATE_MODE_ID='zqx9zz'\n" > "$2/private-mode-id.sh"
    chmod 600 "$2/firewall-registry.sh" "$2/private-mode-id.sh"
    printf '%s\n' "$2/firewall-registry.sh" > "$1/checks/FIREWALL-REGISTRY"
    printf '%s\n' "$2/private-mode-id.sh" > "$1/checks/PRIVATE-MODE-ID"; }
  ii_has(){ grep -qF -- "$2" <<<"$(ii_val "$1/.claude/settings.local.json" permissions.deny)"; }
  ii_cmd(){ python3 - "$1/.claude/settings.local.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print("\n".join(h.get("command", "") for e in d["hooks"]["PreToolUse"] for h in e.get("hooks", [])
                if "registry-read-guard.py" in h.get("command", "")))
PY
  }
  # control: a correct split verifies — paths on the hook's command line, the private file's rules added,
  # the registry's rules REMOVED, no path and no token printed
  d="$(ii_mk)"; x="$(mktemp -d)"; ii_split "$d" "$x"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  ii_c="$(ii_cmd "$d")"
  if [ "$rc" -eq 0 ] && grep -qF 'private-mode identifier: split verified' <<<"$out" \
     && grep -qF -- '--split-verified' <<<"$ii_c" && grep -qF -- "--private $x/private-mode-id.sh" <<<"$ii_c" \
     && ii_has "$d" "Read(/$x/private-mode-id.sh)" && ii_has "$d" "Read(./checks/PRIVATE-MODE-ID)" \
     && ! ii_has "$d" "Read(/$x/firewall-registry.sh)" && ! ii_has "$d" "Read(./checks/FIREWALL-REGISTRY)" \
     && ! grep -qF "$x" <<<"$out" && ! grep -qF 'zqx9zz' <<<"$out"; then ok "(install-instance: a correct split verifies — paths on the hook line, registry rules dropped, nothing printed)"
  else miss "(install-instance, verified split (rc=$rc, verified=$(grep -c 'split verified' <<<"$out"), path-leak=$(grep -cF "$x" <<<"$out")))"; fi
  # test, on that same verified state: a copy of the identifier left beside the registry (an editor
  # backup) un-verifies the split and restores the registry's protection
  cp "$x/private-mode-id.sh" "$x/firewall-registry.sh~"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"; rc=$?
  if grep -qF 'split NOT verified' <<<"$out" && grep -qF 'copied, not cut' <<<"$out" \
     && ! grep -qF -- '--split-verified' <<<"$(ii_cmd "$d")" && ii_has "$d" "Read(/$x/firewall-registry.sh)"; then ok "(install-instance: a copy of the identifier left beside the registry (an editor backup) un-verifies the split and restores the registry's protection)"
  else miss "(install-instance, editor backup (rc=$rc))"; fi
  rm -rf "$d" "$x"
  # a kept-details line of an unknown class, the retired case-reference one included, does not verify
  d="$(ii_mk)"; x="$(mktemp -d)"; ii_split "$d" "$x"; printf "PII_PRIVATE_CASEREF='zqx7qq'\n" >> "$x/private-mode-id.sh"
  out="$(bash "$d/checks/install-instance.sh" dev 2>&1)"
  if grep -qF 'split NOT verified' <<<"$out" && grep -qF 'PII_PRIVATE_<CLASS> lines only' <<<"$out"; then ok "(install-instance: a kept-details line of an unknown class, the retired case-reference one included, does not verify)"
  else miss "(install-instance, unknown kept-details class verified)"; fi
  rm -rf "$d" "$x"

  # CARE (ADR-0055 point 4). ii_mkcare <tag at HEAD>: ii_mk's tree, plus a synthetic
  # tools/claude-hooks/session-notice.py, committed as release v1.0.0; v1.1.0 drops that script and the
  # guard-admission skill's source; v1.2.0 adds a `notice` skill and a `post-merge` git hook. HEAD
  # detached at the tag given; the pin reads v1.0.0, adopted before.
  ii_mkcare(){ local d; d="$(ii_mk)"; mkdir -p "$d/tools/claude-hooks"
    printf 'print("synthetic")\n' > "$d/tools/claude-hooks/session-notice.py"
    fx_git -C "$d" add -A >/dev/null 2>&1; fx_git -C "$d" commit -q -m "release 1" >/dev/null 2>&1
    fx_git -C "$d" tag -a -m n v1.0.0 >/dev/null 2>&1
    fx_git -C "$d" rm -r -q tools/claude-skills/guard-admission tools/claude-hooks/session-notice.py >/dev/null 2>&1
    fx_git -C "$d" commit -q -m "release 2" >/dev/null 2>&1; fx_git -C "$d" tag -a -m n v1.1.0 >/dev/null 2>&1
    mkdir -p "$d/tools/claude-skills/notice"; printf 'a skill a newer release added\n' > "$d/tools/claude-skills/notice/SKILL.md"
    printf '#!/bin/sh\n# Tabularium post-merge guard — synthetic, a hook a newer release added\nexit 0\n' > "$d/checks/git-hooks/post-merge"
    fx_git -C "$d" add -A >/dev/null 2>&1; fx_git -C "$d" commit -q -m "release 3" >/dev/null 2>&1
    fx_git -C "$d" tag -a -m n v1.2.0 >/dev/null 2>&1
    fx_git -C "$d" checkout -q --detach "$1" >/dev/null 2>&1
    printf 'v1.0.0\n' > "$d/checks/CARE-RELEASE"
    printf '%s\n' "$d"; }
  ii_pin(){ cat "$1/checks/CARE-RELEASE" 2>/dev/null; }
  # leftovers of an earlier release, and the operator's own beside them: a managed skill, the Tabularium
  # pre-commit hook and a settings hook entry running a tools/claude-hooks/ script; the operator's skill,
  # git hook and settings hook entry
  ii_leftovers(){ mkdir -p "$1/.claude/skills/guard-admission" "$1/.claude/skills/my-notes" "$1/.git/hooks"
    cp "$ROOT/tools/claude-skills/guard-admission/SKILL.md" "$1/.claude/skills/guard-admission/SKILL.md"
    printf "the operator's own skill\n" > "$1/.claude/skills/my-notes/SKILL.md"
    cp "$ROOT/checks/git-hooks/pre-commit" "$1/.git/hooks/pre-commit"; chmod +x "$1/.git/hooks/pre-commit"
    printf "#!/bin/sh\n# the operator's own hook\n" > "$1/.git/hooks/post-checkout"
    cat > "$1/.claude/settings.local.json" <<'IIJSON'
{
  "hooks": {
    "SessionStart": [ { "hooks": [ { "type": "command", "command": "python3 \"$CLAUDE_PROJECT_DIR/tools/claude-hooks/session-notice.py\"" } ] } ],
    "PreToolUse": [ { "matcher": "Bash", "hooks": [ { "type": "command", "command": "echo operator-own" },
      { "type": "command", "command": "python3 \"$CLAUDE_PROJECT_DIR/tools/claude-hooks/session-notice.py\" --pre" } ] } ]
  }
}
IIJSON
  }
  # the entry holding the operator's hook: its matcher and how many hooks it holds ("Bash 1" = intact)
  ii_opentry(){ python3 - "$1/.claude/settings.local.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
hits = [e for es in d.get("hooks", {}).values() for e in es
        if any(h.get("command") == "echo operator-own" for h in e.get("hooks", []))]
print("%s %d" % (hits[0].get("matcher"), len(hits[0]["hooks"])) if len(hits) == 1 else "none")
PY
  }
  ii_cmds(){ python3 - "$1/.claude/settings.local.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print("\n".join(h.get("command", "") for es in d.get("hooks", {}).values() for e in es for h in e.get("hooks", [])))
PY
  }
  # test (failure 1): an install that fails late — a care skill's source missing — must not write the pin;
  # a pin written before the skills leaves L19 green over a stale skill
  d="$(ii_mkcare v1.1.0)"; rm -f "$d/tools/claude-skills/private/SKILL.md"
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && [ "$(ii_pin "$d")" = "v1.0.0" ] && grep -qF 'release: NOT written' <<<"$out"; then ok "(install-instance care: an install that fails late (a missing skill source) leaves the previous pin)"
  else miss "(install-instance care, late failure (rc=$rc, pin=$(ii_pin "$d")))" "$out"; fi
  rm -rf "$d"
  # control: every source present — the pin is written, and as the last action
  d="$(ii_mkcare v1.1.0)"
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ "$(ii_pin "$d")" = "v1.1.0" ] \
     && [ "$(grep -v '^install-instance: done' <<<"$out" | tail -1)" = "release: written (checks/CARE-RELEASE = v1.1.0)" ]; then ok "(install-instance care: a complete install writes the pin, last)"
  else miss "(install-instance care, pin last (rc=$rc, pin=$(ii_pin "$d")))" "$out"; fi
  rm -rf "$d"
  # test (failure 3, installer leg): a tag that is not checked out is refused before anything is written —
  # the unchained recovery re-pinned a release whose checkout had aborted
  d="$(ii_mkcare v1.0.0)"
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && grep -qF "HEAD is not the release 'v1.1.0'" <<<"$out" && [ "$(ii_pin "$d")" = "v1.0.0" ] \
     && [ ! -e "$d/.tabularium-instance" ] && [ ! -e "$d/.git/hooks/pre-push" ] && [ ! -e "$d/.claude/settings.local.json" ]; then ok "(install-instance care: a release that is not checked out is refused with nothing written)"
  else miss "(install-instance care, HEAD not the tag (rc=$rc, pin=$(ii_pin "$d")))" "$out"; fi
  rm -rf "$d"
  # control: the release at HEAD (a re-install of the one in use) is accepted and the pin is unchanged
  d="$(ii_mkcare v1.0.0)"
  out="$(bash "$d/checks/install-instance.sh" care v1.0.0 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ "$(ii_pin "$d")" = "v1.0.0" ] && grep -qF 'release: unchanged' <<<"$out"; then ok "(install-instance care: the release at HEAD is accepted)"
  else miss "(install-instance care, release at HEAD (rc=$rc, pin=$(ii_pin "$d")))" "$out"; fi
  rm -rf "$d"
  # test (failure 4): v1.1.0 ships neither the guard-admission skill nor session-notice.py — the
  # installer removes that skill, the Tabularium pre-commit hook care never installs and both settings
  # hooks whose script is gone (python3 on it exits 2, a blocking PreToolUse answer), printing each — the
  # one sharing an entry with the operator's hook leaves it alone; the operator's own skill, hook, entry
  # and matcher stay
  d="$(ii_mkcare v1.1.0)"; ii_leftovers "$d"
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  ii_c="$(ii_cmds "$d")"
  if [ "$rc" -eq 0 ] && [ ! -e "$d/.claude/skills/guard-admission" ] && [ ! -e "$d/.git/hooks/pre-commit" ] \
     && ! grep -qF 'session-notice.py' <<<"$ii_c" \
     && [ "$(grep -c '^removed: ' <<<"$out")" = "4" ] && grep -qF 'removed: the guard-admission skill' <<<"$out" \
     && grep -qF 'removed: the pre-commit git hook' <<<"$out" && grep -qF 'runs tools/claude-hooks/session-notice.py' <<<"$out" \
     && [ -f "$d/.claude/skills/my-notes/SKILL.md" ] && [ -f "$d/.git/hooks/post-checkout" ] \
     && [ "$(ii_opentry "$d")" = "Bash 1" ] && [ "$(ii_pin "$d")" = "v1.1.0" ]; then ok "(install-instance care: tooling of its own the release does not ship is removed, each removal printed, a shared entry keeping the operator's hook and matcher)"
  else miss "(install-instance care, leftovers (rc=$rc, removed lines=$(grep -c '^removed: ' <<<"$out")))" "$out"; fi
  rm -rf "$d"
  # control: v1.0.0 ships that skill and that script, and the pre-commit hook is the operator's own (no
  # Tabularium header) — nothing is removed and every one of them comes through byte-identical
  d="$(ii_mkcare v1.0.0)"; ii_leftovers "$d"
  printf "#!/bin/sh\n# the operator's own pre-commit\n" > "$d/.git/hooks/pre-commit"
  for x in .claude/skills/guard-admission/SKILL.md .claude/skills/my-notes/SKILL.md .git/hooks/pre-commit .git/hooks/post-checkout; do
    cp "$d/$x" "$d/.fx-$(basename "$(dirname "$x")")-$(basename "$x").orig"
  done
  out="$(bash "$d/checks/install-instance.sh" care v1.0.0 2>&1)"; rc=$?
  ii_c="$(ii_cmds "$d")"; ii_same=1
  for x in .claude/skills/guard-admission/SKILL.md .claude/skills/my-notes/SKILL.md .git/hooks/pre-commit .git/hooks/post-checkout; do
    cmp -s "$d/$x" "$d/.fx-$(basename "$(dirname "$x")")-$(basename "$x").orig" || ii_same=0
  done
  if [ "$rc" -eq 0 ] && [ "$ii_same" -eq 1 ] && ! grep -q '^removed: ' <<<"$out" \
     && [ "$(grep -c 'tools/claude-hooks/session-notice.py' <<<"$ii_c")" = "2" ] && [ "$(ii_opentry "$d")" = "Bash 2" ]; then ok "(install-instance care: what the release ships and what is the operator's own is never removed)"
  else miss "(install-instance care, nothing to remove (rc=$rc, byte-identical=$ii_same))" "$out"; fi
  rm -rf "$d"
  # tests (a rollback below a NEWER release): v1.1.0 is installed over what v1.2.0 left — its `notice`
  # skill and its `post-merge` hook, each byte for byte v1.2.0's own. No name list knows either; the
  # release tags' bytes do, and both go, each printed
  d="$(ii_mkcare v1.1.0)"; mkdir -p "$d/.claude/skills/notice"
  fx_git -C "$d" show v1.2.0:tools/claude-skills/notice/SKILL.md > "$d/.claude/skills/notice/SKILL.md"
  fx_git -C "$d" show v1.2.0:checks/git-hooks/post-merge > "$d/.git/hooks/post-merge"
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && [ ! -e "$d/.claude/skills/notice" ] && grep -qF "removed: the notice skill — v1.2.0's own copy" <<<"$out"; then ok "(install-instance care: a skill whose bytes are a release tag's own, not shipped here, is removed)"
  else miss "(install-instance care, newer release's skill (rc=$rc))" "$out"; fi
  if [ "$rc" -eq 0 ] && [ ! -e "$d/.git/hooks/post-merge" ] && grep -qF "removed: the post-merge git hook — v1.2.0's own" <<<"$out"; then ok "(install-instance care: a git hook outside the four known names whose bytes are a release's own hook is removed)"
  else miss "(install-instance care, newer release's hook (rc=$rc))" "$out"; fi
  rm -rf "$d"
  # controls: the same names with other bytes — the `notice` skill and the headed `post-merge` hook
  # edited by hand — beside the operator's own skill and an unmarked hook. All kept byte-identical,
  # nothing removed; the edited released skill and the headed hook each get a warning, the operator's
  # own skill and unmarked hook none
  d="$(ii_mkcare v1.1.0)"; mkdir -p "$d/.claude/skills/notice" "$d/.claude/skills/my-notes"
  printf 'the operator rewrote this notice\n' > "$d/.claude/skills/notice/SKILL.md"
  printf "the operator's own skill\n" > "$d/.claude/skills/my-notes/SKILL.md"
  { fx_git -C "$d" show v1.2.0:checks/git-hooks/post-merge; printf '# a line the operator added\n'; } > "$d/.git/hooks/post-merge"
  printf "#!/bin/sh\n# the operator's own post-checkout\n" > "$d/.git/hooks/post-checkout"
  for x in .claude/skills/notice/SKILL.md .claude/skills/my-notes/SKILL.md .git/hooks/post-merge .git/hooks/post-checkout; do
    cp "$d/$x" "$d/.fx-$(basename "$(dirname "$x")")-$(basename "$x").orig"
  done
  out="$(bash "$d/checks/install-instance.sh" care v1.1.0 2>&1)"; rc=$?
  ii_same=1
  for x in .claude/skills/notice/SKILL.md .claude/skills/my-notes/SKILL.md .git/hooks/post-merge .git/hooks/post-checkout; do
    cmp -s "$d/$x" "$d/.fx-$(basename "$(dirname "$x")")-$(basename "$x").orig" || ii_same=0
  done
  ii_w="$(grep '^warn: ' <<<"$out")"
  if [ "$rc" -eq 0 ] && [ "$ii_same" -eq 1 ] && ! grep -q '^removed: ' <<<"$out" \
     && grep -qF "kept .claude/skills/notice as the operator's: v1.2.0 shipped a skill of that name" <<<"$ii_w" \
     && ! grep -qF 'my-notes' <<<"$ii_w"; then ok "(install-instance care: an edited released skill is kept with a warning, the operator's own skill without one)"
  else miss "(install-instance care, skills of other bytes (rc=$rc, byte-identical=$ii_same))" "$out"; fi
  if [ "$rc" -eq 0 ] && [ "$ii_same" -eq 1 ] && ! grep -q '^removed: ' <<<"$out" \
     && grep -qF "kept the post-merge git hook as the operator's" <<<"$ii_w" && ! grep -qF 'post-checkout' <<<"$ii_w"; then ok "(install-instance care: a headed hook of other bytes is kept with a warning, an unmarked one without)"
  else miss "(install-instance care, hooks of other bytes (rc=$rc, byte-identical=$ii_same))" "$out"; fi
  rm -rf "$d"
fi
