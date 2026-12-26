# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - worktree retirement (`retire-worktree.sh`, ADR-0040): unique dirty bytes refuse and the worktree
#   survives; a clean merged tree moves atomically into owner-only `retired-worktrees/` inside the common
#   git dir (no record path in any work tree), git-locked, rechecked and retained, not deleted, its
#   branch kept.

# retire-worktree.sh (ADR-0040) — retirement must refuse to destroy unverified bytes (the 2026-07-19
# near-loss) and move a clean merged worktree into locked, retained quarantine while keeping its branch.
# Synthetic mini-repos; the fixtures install no hooks, so the suite cannot recurse through them. Under the
# pre-commit hook git exports GIT_INDEX_FILE etc., which would point these at the real repository: stripped.
if command -v git >/dev/null 2>&1; then
  RETIRE="$ROOT/setup/retire-worktree.sh"
  retgit(){ env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_COMMON_DIR -u GIT_PREFIX -u GIT_OBJECT_DIRECTORY git "$@"; }
  mk_retirerepo(){ # -> minimal repo: main + one clean worktree .claude/worktrees/wt1 (branch wip)
    local d; d="$(mktemp -d)"
    retgit -C "$d" init -q
    retgit -C "$d" symbolic-ref HEAD refs/heads/main
    retgit -C "$d" config user.email t@t.test; retgit -C "$d" config user.name tester
    retgit -C "$d" config commit.gpgsign false
    : > "$d/CLAUDE.md"; mkdir -p "$d/checks" "$d/setup"
    cp "$RETIRE" "$d/setup/retire-worktree.sh"
    retgit -C "$d" add -A >/dev/null 2>&1; retgit -C "$d" commit -q -m base >/dev/null 2>&1
    retgit -C "$d" worktree add "$d/.claude/worktrees/wt1" -b wip >/dev/null 2>&1
    echo "$d"
  }
  # unique dirty bytes → REFUSED and the worktree SURVIVES (the incident)
  d="$(mk_retirerepo)"; echo unique >> "$d/.claude/worktrees/wt1/CLAUDE.md"
  bash "$d/setup/retire-worktree.sh" wt1 >/dev/null 2>&1; rrc=$?
  if [ "$rrc" -ne 0 ] && [ -d "$d/.claude/worktrees/wt1" ]; then
    echo "RETIRE OK  (unique dirty bytes refused, worktree survives)"; pass=$((pass+1))
  else echo "RETIRE MISS (unique dirty bytes: rc=$rrc, survived=$([ -d "$d/.claude/worktrees/wt1" ] && echo yes || echo no))"; fail=$((fail+1)); fi
  rm -rf "$d"
  # control: clean + merged → locked retained quarantine, branch KEPT
  d="$(mk_retirerepo)"
  bash "$d/setup/retire-worktree.sh" wt1 >/dev/null 2>&1; rrc=$?
  reg="$(retgit -C "$d" worktree list --porcelain)"
  if [ "$rrc" -eq 0 ] && [ ! -d "$d/.claude/worktrees/wt1" ] \
     && [ -d "$d/.git/retired-worktrees/wt1" ] && [ ! -e "$d/_archive" ] \
     && printf '%s\n' "$reg" | grep -q '^locked' \
     && retgit -C "$d" rev-parse --verify -q wip >/dev/null 2>&1; then
    echo "RETIRE OK  (clean merged worktree locked in retained quarantine; branch kept)"; pass=$((pass+1))
  else
    echo "RETIRE MISS (clean retire: rc=$rrc)"; fail=$((fail+1))
  fi
  rm -rf "$d"
else
  skip retire-worktree "git absent — the worktree-retirement bites were NOT run"
fi
