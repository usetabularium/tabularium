#!/usr/bin/env python3
"""testkit.py — the check helpers the eval harness's own self-test suites share.

Not a suite: the bite suite runs only `test_*.py`.

DISCIPLINE, borrowed wholesale from `checks/selftest.sh`: **every case has a negative control.**
A check that fires on a planted token proves nothing unless the same check stays silent on the
clean tree next to it — a scan that fires on everything is as useless as one that fires on
nothing. So the cases come in pairs, and both halves are counted.

EVERYTHING HERE IS SYNTHETIC. The registries these suites write carry invented tokens
(`Zzyzxwold`, `qwyxdrome`), never a real class value; the real registry is never read, copied or
consulted by any case. That is the point: the suites must be runnable in a DEV instance that has no
registry at all.
"""

import os
import shutil
import tempfile
from pathlib import Path

from evals.harness import containment, paths

# Invented tokens. Chosen to be unmistakably synthetic and to contain no substring of any real
# clinical or personal vocabulary. Nothing in this file is a class value, so it stays safe to read
# in any instance — including a DEV tree that holds no registry, where these cases still run.
FAKE_IDENTITY = "Zzyzxwold"
FAKE_REGISTRY = (
    "#!/bin/bash\n"
    "PII_IDENTITY='%s'\n"
    "PII_CLINICAL='qwyxdrome'\n"
    "PII_BRAND='Vvexicorp'\n"
    "PII_CONSENT='nnarcolytic'\n"
    "PII_REST=\"$PII_CLINICAL|$PII_BRAND\"\n"
    "ALLOW=(\n  CLAUDE.md\n)\n"
    "readonly ALLOW\n"
    "DENY=(\n  patients\n)\n"
    "for p in \"${ALLOW[@]}\"; do :; done\n"
) % FAKE_IDENTITY

#: The synthetic private-mode identifier (ADR-0050 point 9): its own class, its own file.
FAKE_PRIVATE = "Qwxprivtok"


def fake_private(path, value=FAKE_PRIVATE, mode=0o600, body=None):
    """A synthetic private-mode identifier file: one class line, owner-only unless told otherwise."""
    path = Path(path)
    paths.ensure_dir(path.parent)
    path.write_text(body if body is not None else "# synthetic\nPII_PRIVATE_MODE_ID='%s'\n" % value,
                    encoding="utf-8")
    os.chmod(str(path), mode)
    return path


PASS = []
FAIL = []


def check(label, ok, why=""):
    (PASS if ok else FAIL).append(label)
    print("%-5s %s%s" % ("OK" if ok else "MISS", label, ("  — " + why) if why and not ok else ""))
    return ok


def aborts(label, fn, wanted_substring=None, want_locator=None):
    """Assert `fn()` raises ContainmentAbort; optionally that the reason/locators say the right thing."""
    try:
        fn()
    except containment.ContainmentAbort as abort:
        if wanted_substring and wanted_substring not in abort.reason:
            return check(label, False, "aborted for the wrong reason: %s" % abort.reason)
        if want_locator is not None:
            joined = " ".join(abort.locators)
            if want_locator not in joined:
                return check(label, False, "locators lack %r (got %r)" % (want_locator, joined))
        return check(label, True)
    except Exception as exc:                      # noqa: BLE001
        return check(label, False, "raised %s: %s" % (type(exc).__name__, exc))
    return check(label, False, "did not abort")


def _or_none(fn):
    """Call `fn`, returning None if it aborts — so an unexpected abort is a MISS, not a crash."""
    try:
        return fn()
    except containment.ContainmentAbort:
        return None


_CRASHED = object()


def _or_crashed(fn):
    """Call `fn`, returning the `_CRASHED` sentinel on ANY exception.

    Same reason as `_or_none`, one level wider: a check whose subject raises must report a named
    MISS, never take the suite down with it. Proven necessary — deleting `regrade_run`'s
    fixture-free guard used to kill this file mid-run, so the guard had loud behaviour but no
    bite: no MISS line, no summary, nothing a reader could name.
    """
    try:
        return fn()
    except Exception as exc:                      # noqa: BLE001 — a crash IS the failure here
        print("      (raised %s: %s)" % (type(exc).__name__, exc))
        return _CRASHED


def survives(label, fn, want=None):
    """Assert `fn()` returns (does not abort); optionally that it returns `want`."""
    try:
        got = fn()
    except containment.ContainmentAbort as abort:
        return check(label, False, "aborted: %s" % abort.reason)
    except Exception as exc:                      # noqa: BLE001
        return check(label, False, "raised %s: %s" % (type(exc).__name__, exc))
    if want is not None and got != want:
        return check(label, False, "returned %r, wanted %r" % (got, want))
    return check(label, True)



def run_cases(cases, green_line):
    """Run `cases` in one scratch folder, none of them able to reach a real archive folder; 0 when green."""
    from evals.harness import archive
    del PASS[:], FAIL[:]
    tmp = Path(tempfile.mkdtemp(prefix="tab-eval-selftest-"))
    # No case may reach a real Drive folder: a case that wants an archive names its own fake one.
    real_dest = os.environ.get(archive.DEST_ENV)
    os.environ[archive.DEST_ENV] = "off"
    archive.CLOUD_STORAGE = tmp / "no-cloud-storage"
    archive.CONFIG_FILE = tmp / "no-archive-config"
    try:
        for case in cases:
            print("\n-- %s" % case.__doc__.splitlines()[0])
            case(tmp)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
        if real_dest is None:
            os.environ.pop(archive.DEST_ENV, None)
        else:
            os.environ[archive.DEST_ENV] = real_dest
    print("\n%d checks, %d passed, %d failed." % (len(PASS) + len(FAIL), len(PASS), len(FAIL)))
    if FAIL:
        print("FAILED: %s" % ", ".join(FAIL))
        return 1
    print(green_line)
    return 0
