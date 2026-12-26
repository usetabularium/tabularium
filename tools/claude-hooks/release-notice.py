#!/usr/bin/env python3
"""release-notice.py — the Claude Code adapter of the care-side release notice (ADR-0055 point 5,
accepted 2026-10-25; ROADMAP F7).

A SessionStart hook, matcher `startup`, wired by `checks/install-instance.sh care` only. It runs the
host-neutral check, `setup/release-notice.sh --daily`, and speaks only when a release raising MINOR or
MAJOR waits: one fixed line naming the newer release, the release in use and `/update`. Everything
else — no newer release, a patch only, an opted-out machine, a check already made today, a failure of
any kind — prints nothing and exits 0. What it prints is fixed words around two release names checked
against the release shape here again; never the remote address, git's messages or a tag's message.

It first asks whether the session itself starts in a linked worktree of the care folder (ROADMAP F23):
the desktop app runs this hook from the main care folder even then, with the session's own folder in
the input's `cwd`. If so, it prints the worktree notice instead (`worktree_notice`), and no release
notice: the new session in the care folder gets that one.

Exit status is always 0: a SessionStart hook cannot block anything, and a notice never reds.
"""
import json
import os
import re
import subprocess
import sys

STRICT = re.compile(r"^v[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$")
NAME = re.compile(r"^v[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}(-[A-Za-z0-9][A-Za-z0-9.-]{0,63})?$")
TIMEOUT = 12  # seconds; the check caps its one network call at a few, the rest is local


def notice(newest, pinned, gap):
    """The operator's line and the session's context, both fixed text."""
    major = ", a major release," if gap == "major" else ""
    line = ("Tabularium %s%s is out; this folder runs %s. To update, type /update "
            "before you start care work." % (newest, major, pinned))
    # The desktop app shows systemMessage on screen (host test 2026-10-26); without this sentence the
    # session repeated the line in its first reply.
    context = ("Tabularium release notice, already shown to the operator on screen at session start: "
               + line + " Do not repeat it unless they ask about it. Adopting a release is the "
               "operator's choice, made by typing /update; never start it yourself.")
    return line, context


def ask(root, folder, name, *args):
    """(exit status, {key: value}) of one of the tree's own scripts; (None, {}) if it cannot run."""
    script = os.path.join(root, folder, name)
    if not os.path.isfile(script) or os.path.islink(script):
        return None, {}
    try:
        run = subprocess.run(["bash", script, *args], cwd=root, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=TIMEOUT)
    except Exception:
        return None, {}
    lines = run.stdout.decode("utf-8", "replace").splitlines()
    return run.returncode, dict(raw.split("=", 1) for raw in lines if "=" in raw)


def speak(line, context):
    print(json.dumps({
        "systemMessage": line,
        "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": context},
    }))


def care_worktree(root, cwd):
    """The care folder's absolute path when `cwd` is a linked worktree of a care checkout family, else
    None. The one instance derivation decides (`check.sh --instance-mode`: git dir against common dir,
    the family verified, its marker); only its exact keys are read."""
    _, answer = ask(root, "checks", "check.sh", "--instance-mode", cwd)
    family = answer.get("family", "")
    if (answer.get("kind"), answer.get("status"), answer.get("marker"), answer.get("marker_state")) != (
            "worktree", "ok", "care", "ok") or not family.isprintable():
        return None
    return family


def worktree_notice(family):
    """ROADMAP F23: a care session started in a worktree sees no records (they are never in git), and the
    app may delete the worktree once the session is archived. Fixed text; the path only in context."""
    line = ("This session runs in a worktree: a copy of the Tabularium folder without the records. "
            "For care work, start a new session on the Tabularium folder with Worktree turned off.")
    context = ("Tabularium worktree notice, already shown to the operator on screen, in English: " + line
               + " The Tabularium folder is " + family + ". No record is in this folder, so nothing here "
               "says anything about a person. Open your first reply (after an emergency line, if one is "
               "needed) with one line in the operator's language: start a new session on that folder with "
               "Worktree off. Do not start it for them: a session started from here opens in a worktree "
               "too.")
    return line, context


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        payload = {}
    if not isinstance(payload, dict):
        payload = {}
    if payload.get("source") not in (None, "startup"):
        return 0
    root = os.environ.get("CLAUDE_PROJECT_DIR") or os.path.dirname(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    cwd = payload.get("cwd")
    family = care_worktree(root, cwd if isinstance(cwd, str) and cwd else os.getcwd())
    if family:
        speak(*worktree_notice(family))
        return 0
    status, result = ask(root, "setup", "release-notice.sh", "--daily")
    newest, pinned, gap = result.get("newest", ""), result.get("pinned", ""), result.get("gap", "")
    if (status != 1 or result.get("status") != "ok" or gap not in ("minor", "major")
            or not STRICT.match(newest) or not NAME.match(pinned)):
        return 0
    speak(*notice(newest, pinned, gap))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        sys.exit(0)
