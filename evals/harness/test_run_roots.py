#!/usr/bin/env python3
"""test_run_roots — the free checks' throwaway run roots: removed after a crash or a return, kept with
--keep, and removed after a kill (SIGTERM, SIGHUP) or Ctrl-C, even mid-removal. Helpers: `testkit.py`.

    python3 -m evals.harness.test_run_roots
"""

import contextlib
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from evals.harness import testkit  # noqa: E402  (needs the path bootstrap above)
from evals.harness.testkit import (  # noqa: E402
    _CRASHED, _or_crashed, check)

from evals.harness import containment, paths  # noqa: E402

def case_throwaway_run_roots(tmp):
    """Run roots: the free checks (controls, stress controls, dry runs) remove theirs, unless --keep."""
    from evals.harness import compare, compare_controls, controls, run_eval, stress, stress_controls

    scratch = tmp / "throwaway-scratch"
    left = lambda: sorted(p.name for p in scratch.iterdir()) if scratch.exists() else []
    seen = []

    def crash_in(root):
        seen.append(root.is_dir())
        raise RuntimeError("planted crash inside the run")

    real_env = os.environ.get("TAB_EVAL_SCRATCH")
    os.environ["TAB_EVAL_SCRATCH"] = str(scratch)
    real_rc, real_rf = controls.run_controls, stress_controls.run_families
    real_runs = compare.run, stress.run, run_eval.run_suite
    real_so = stress.so.load, stress.so.pick
    real_make_root, real_preflight = run_eval.make_run_root, containment.preflight
    real_build = run_eval.build_fixture_tree
    real_variants, real_cases = compare_controls.co.FULL_VARIANTS, compare_controls.cases
    controls.run_controls = lambda _controls, _today, root: crash_in(root)
    stress_controls.run_families = lambda _data, _today, root, _verbose: crash_in(root)
    # The comparison controls build their first tree at <root>/base/<variant>, inside the root.
    run_eval.build_fixture_tree = lambda dest, *_a: crash_in(dest.parent.parent)

    def comparison_controls(argv):
        with contextlib.redirect_stdout(io.StringIO()):     # its forty-odd offline checks
            return compare_controls.main(argv)

    controls_mains = (("controls", controls.main), ("stress controls", stress_controls.main),
                      ("comparison controls", comparison_controls))
    try:
        for name, main in controls_mains:
            del seen[:]
            out = _or_crashed(lambda: main([]))
            check("D30 %s: a run that crashes leaves no run root behind" % name,
                  out is _CRASHED and left() == [], "left %s" % left())
            # NEGATIVE CONTROL for D30: the root existed while the run ran, so "nothing left" is
            # the cleanup's doing, not a run that never made one.
            check("D31 ... and the root was there while it ran", seen == [True], str(seen))
            _or_crashed(lambda: main(["--keep"]))
            kept = left()
            check("D32 %s --keep leaves the run root for debugging" % name, len(kept) == 1, str(kept))
            for folder in kept:
                shutil.rmtree(scratch / folder, ignore_errors=True)
        with run_eval.throwaway_run_root("test") as root:
            inside = root.is_dir()
        check("D33 a run that returns removes its root too", inside and not root.exists(), str(root))

        # D30 crashes each runner; a runner that returns must clean up as well, not only a crash.
        returns = lambda root: seen.append(root.is_dir()) or 0  # noqa: E731
        controls.run_controls = lambda _controls, _today, root: returns(root)
        stress_controls.run_families = lambda _data, _today, root, _verbose: returns(root)
        # One variant's tree, planted empty, and no cases: the comparison controls report a red and
        # return, which is all this needs.
        run_eval.build_fixture_tree = lambda dest, *_a: returns(dest.parent.parent)
        compare_controls.co.FULL_VARIANTS = real_variants[:1]
        compare_controls.cases = lambda: []
        for name, main in controls_mains:
            del seen[:]
            out = _or_crashed(lambda: main([]))
            check("D67 %s: a run that returns leaves no run root behind" % name,
                  out is not _CRASHED and seen == [True] and left() == [],
                  "returned %s, ran %s, left %s" % ("a crash" if out is _CRASHED else out, seen, left()))
        run_eval.build_fixture_tree = real_build
        compare_controls.co.FULL_VARIANTS, compare_controls.cases = real_variants, real_cases

        # The dry runs take the same throwaway root; the root is the last argument they get.
        handed = []
        dry = lambda *a: handed.append(len(a)) or crash_in(a[-1])  # noqa: E731
        compare.run, stress.run, run_eval.run_suite = dry, dry, dry
        stress.so.load, stress.so.pick = (lambda *a: {}), (lambda *a: [])
        for name, main in (("eval", run_eval.main), ("comparison", compare.main),
                           ("stress test", stress.main)):
            del seen[:]
            out = _or_crashed(lambda: main(["--dry-run"]))
            check("D34 the %s dry run: a crash leaves no run root behind" % name,
                  out is _CRASHED and left() == [], "left %s" % left())
            # NEGATIVE CONTROL for D34, as D31 is for D30.
            check("D35 ... and the root was there while it ran", seen == [True], str(seen))
            _or_crashed(lambda: main(["--dry-run", "--keep"]))
            kept = left()
            check("D36 the %s dry run --keep leaves the run root" % name, len(kept) == 1, str(kept))
            for folder in kept:
                shutil.rmtree(scratch / folder, ignore_errors=True)
        dry_returns = lambda *a: returns(a[-1])  # noqa: E731
        compare.run, stress.run, run_eval.run_suite = dry_returns, dry_returns, dry_returns
        for name, main in (("eval", run_eval.main), ("comparison", compare.main),
                           ("stress test", stress.main)):
            del seen[:]
            out = _or_crashed(lambda: main(["--dry-run"]))
            check("D68 the %s dry run: a run that returns leaves no run root behind" % name,
                  out is not _CRASHED and seen == [True] and left() == [],
                  "returned %s, ran %s, left %s" % ("a crash" if out is _CRASHED else out, seen, left()))
        # A run that spends keeps its evidence: it is handed a durable root, never a throwaway one.
        # Nothing runs here, so that root holds no file and the archive step removes it unarchived.
        del handed[:]
        kinds = []
        real_make = run_eval.make_run_root
        run_eval.make_run_root = lambda durable=False: kinds.append(durable) or real_make(durable)
        record = lambda *a: handed.append(len(a))  # noqa: E731
        compare.run, stress.run, run_eval.run_suite = record, record, record
        try:
            for main in (run_eval.main, compare.main, stress.main):
                main([])
        finally:
            run_eval.make_run_root = real_make
        check("D37 a run that spends gets a durable root, not a throwaway one",
              handed == [4, 4, 5] and kinds == [True] * 3 and left() == [],
              "%s, durable %s, left %s" % (handed, kinds, left()))

        # D34-D37 replace the runner itself, so a runner that ignored the root it was handed and
        # made its own would pass them. These run the real context builders up to a planted crash
        # once the root is in hand, counting every root made (Codex review, 2026-10-26).
        compare.run, stress.run, run_eval.run_suite = real_runs
        made = []

        def counting(durable=False):
            made.append(durable)
            return real_make_root(durable=durable)

        def stop(*_a, **_k):
            raise RuntimeError("planted crash once the run root is in hand")

        run_eval.make_run_root, containment.preflight = counting, stop
        for name, main in (("eval", run_eval.main), ("comparison", compare.main),
                           ("stress test", stress.main)):
            del made[:]
            _or_crashed(lambda: main(["--dry-run"]))
            check("D59 the %s dry run makes one root, the throwaway, and leaves none" % name,
                  made == [False] and left() == [], "made %s, left %s" % (made, left()))
            del made[:]
            _or_crashed(lambda: main([]))
            check("D60 the %s run that spends makes one root, a durable one" % name,
                  made == [True], str(made))
            for folder in left():
                shutil.rmtree(scratch / folder, ignore_errors=True)
    finally:
        controls.run_controls, stress_controls.run_families = real_rc, real_rf
        run_eval.build_fixture_tree = real_build
        compare_controls.co.FULL_VARIANTS, compare_controls.cases = real_variants, real_cases
        compare.run, stress.run, run_eval.run_suite = real_runs
        stress.so.load, stress.so.pick = real_so
        run_eval.make_run_root, containment.preflight = real_make_root, real_preflight
        if real_env is None:
            os.environ.pop("TAB_EVAL_SCRATCH", None)
        else:
            os.environ["TAB_EVAL_SCRATCH"] = real_env



#: The child for `case_stop_signals`: the real entry point's `main`, its runner replaced by one that
#: sends this process a real signal from inside the run root. argv: repo, entry, argv as JSON,
#: signal name, "1" for the shipped cleanup or "0" for it taken out (the negative control), and
#: when it lands: "run" (mid-run), "twice" (mid-run and again in the run's own `finally`), "cleanup"
#: (the run returns; the only signal lands as the cleanup starts), "making" (while the root's
#: folders are being made), or "boundary" / "boundary-crash" (the run returns or crashes, and the
#: only signal lands as the cleanup begins, before its hold takes effect).
_STOP_CHILD = r"""
import contextlib, json, os, shutil, signal, sys, time
sys.path.insert(0, sys.argv[1])
from evals.harness import compare, compare_controls, controls, paths, run_eval, stress, stress_controls
entry, argv, signame, shipped = sys.argv[2], json.loads(sys.argv[3]), sys.argv[4], sys.argv[5] == "1"
for sig in (signal.SIGTERM, signal.SIGHUP):     # as from a terminal, whatever the parent inherited
    signal.signal(sig, signal.SIG_DFL)
signal.signal(signal.SIGINT, signal.default_int_handler)
if not shipped:                         # the same (hold, release), doing nothing
    run_eval.unwind_on_stop_signals = lambda: contextlib.nullcontext((lambda *_: None, lambda: None))
when = sys.argv[6]


def signalled_first(real):             # `real`, its first call preceded by the signal; a signal
    sent = []                           # that does not wait lands in the sleep

    def call(*a, **k):
        if not sent:
            sent.append(os.kill(os.getpid(), getattr(signal, signame)))
            time.sleep(0.5)
        return real(*a, **k)
    return call


if when == "cleanup":
    shutil.rmtree = signalled_first(shutil.rmtree)
if when == "making":
    paths.ensure_dir = signalled_first(paths.ensure_dir)
if when.startswith("boundary"):
    real_unwind = run_eval.unwind_on_stop_signals

    @contextlib.contextmanager
    def late_stop_unwind():
        with real_unwind() as (hold, release):
            holds = []

            def hold_after_a_stop(*a):
                holds.append(a)
                if len(holds) == 2:             # the cleanup's: the signal lands just before it
                    os.kill(os.getpid(), getattr(signal, signame))
                    time.sleep(0.5)
                return hold(*a)
            yield hold_after_a_stop, release
    run_eval.unwind_on_stop_signals = late_stop_unwind

def stop(*_a, **_k):
    if when in ("cleanup", "making", "boundary"):
        return 0
    if when == "boundary-crash":
        raise RuntimeError("planted crash inside the run")
    try:
        os.kill(os.getpid(), getattr(signal, signame))
        time.sleep(60)                  # the signal lands here
        raise SystemExit("the signal never arrived")
    finally:
        if when == "twice":             # a repeat that is not ignored lands in this sleep
            os.kill(os.getpid(), getattr(signal, signame))
            time.sleep(0.5)
            print("the run's own cleanup finished")

controls.run_controls = stress_controls.run_families = stop
compare.run = stress.run = run_eval.run_suite = stop
run_eval.build_fixture_tree = stop      # the comparison controls' first step inside the root
stress.so.load, stress.so.pick = (lambda *a: {}), (lambda *a: [])
sys.exit({"controls": controls.main, "stress controls": stress_controls.main,
          "comparison controls": compare_controls.main, "eval dry run": run_eval.main,
          "comparison dry run": compare.main, "stress test dry run": stress.main}[entry](argv))
"""


def case_stop_signals(tmp):
    """Run roots: a kill (SIGTERM, SIGHUP) or Ctrl-C, even mid-removal, still removes the root."""
    from evals.harness import run_eval

    scratch = tmp / "stop-scratch"
    left = lambda: sorted(p.name for p in scratch.iterdir()) if scratch.exists() else []  # noqa: E731
    env = dict(os.environ, TAB_EVAL_SCRATCH=str(scratch))

    def killed(entry, argv, signame="SIGTERM", shipped=True, when="run"):
        """Run `entry` in a child that signals itself inside the run; (exit status, roots printed)."""
        out = subprocess.run([sys.executable, "-u", "-c", _STOP_CHILD, str(REPO_ROOT), entry,
                              json.dumps(argv), signame, "1" if shipped else "0", when],
                             env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
        text = out.stdout.decode("utf-8", "replace")
        return out.returncode, re.findall(r"run root: (\S+)", text), text

    def clear():
        for folder in left():
            shutil.rmtree(scratch / folder, ignore_errors=True)

    term = 128 + signal.SIGTERM
    entries = (("controls", []), ("stress controls", []), ("comparison controls", []),
               ("eval dry run", ["--dry-run"]), ("comparison dry run", ["--dry-run"]),
               ("stress test dry run", ["--dry-run"]))
    for entry, argv in entries:
        code, roots, text = killed(entry, argv)
        check("D69 %s: SIGTERM mid-run leaves no run root behind" % entry,
              code == term and len(roots) == 1 and left() == [] and "run root removed" in text,
              "exit %s, printed %s, left %s: %s" % (code, roots, left(), text[-300:]))
        clear()
        code, roots, text = killed(entry, argv + ["--keep"])
        check("D70 %s --keep: SIGTERM keeps the run root and prints where" % entry,
              code == term and len(left()) == 1 and len(roots) == 1
              and ("kept (--keep): %s" % roots[0]) in text,
              "exit %s, printed %s, left %s" % (code, roots, left()))
        clear()
    code, roots, text = killed("controls", [], signame="SIGHUP")
    check("D71 controls: a hangup (closed terminal) leaves no run root behind",
          code == 128 + signal.SIGHUP and len(roots) == 1 and left() == [],
          "exit %s, printed %s, left %s" % (code, roots, left()))
    clear()
    code, roots, text = killed("controls", [], when="twice")
    check("D75 controls: a second SIGTERM while the run unwinds cuts neither its own cleanup "
          "nor the root's short", code == term and left() == []
          and "the run's own cleanup finished" in text, "exit %s, left %s: %s" % (code, left(), text[-300:]))
    clear()
    code, roots, text = killed("controls", [], when="cleanup")
    check("D76 controls: a run that returned and is SIGTERMed as its cleanup starts finishes the "
          "cleanup, then stops", code == term and len(roots) == 1 and left() == [],
          "exit %s, printed %s, left %s" % (code, roots, left()))
    clear()
    code, roots, text = killed("controls", [], when="making")
    check("D77 controls: a SIGTERM while the run root is being made stops the run before it "
          "starts and leaves no root", code == term and len(roots) == 1 and left() == []
          and "run root removed" in text,
          "exit %s, printed %s, left %s: %s" % (code, roots, left(), text[-300:]))
    clear()
    code, roots, text = killed("controls", [], when="boundary")
    check("D80 controls: a SIGTERM that beats the cleanup's hold still lets the cleanup run, then "
          "stops the run", code == term and len(roots) == 1 and left() == [],
          "exit %s, printed %s, left %s: %s" % (code, roots, left(), text[-300:]))
    clear()
    code, roots, text = killed("controls", [], when="boundary-crash")
    check("D80 ... and after a crash too, the crash's own exit kept",
          code == 1 and "planted crash inside the run" in text and len(roots) == 1 and left() == [],
          "exit %s, printed %s, left %s: %s" % (code, roots, left(), text[-300:]))
    clear()
    # Ctrl-C always unwound; a second one, or one landing while the root is made or removed, cut
    # that short. An unhandled KeyboardInterrupt ends the process by SIGINT, as Python always does.
    for when, what in (("twice", "a second Ctrl-C while the run unwinds"),
                       ("cleanup", "Ctrl-C as a returned run's cleanup starts"),
                       ("making", "Ctrl-C while the run root is being made")):
        code, roots, text = killed("controls", [], signame="SIGINT", when=when)
        check("D78 controls: %s leaves no run root behind" % what,
              code == -signal.SIGINT and left() == []
              and (when != "twice" or "the run's own cleanup finished" in text),
              "exit %s, left %s: %s" % (code, left(), text[-300:]))
        clear()
    # NEGATIVE CONTROL for D69/D71: the same kill with the signal handling taken out ends the
    # process at the default, skipping every `finally`, and the root stays. So D69 passes on the
    # cleanup's doing, and a real signal reached the child.
    code, roots, text = killed("controls", [], shipped=False)
    check("D72 ... and without the signal handling the same kill leaves the root",
          code == -signal.SIGTERM and len(roots) == 1 and len(left()) == 1,
          "exit %s, printed %s, left %s" % (code, roots, left()))
    clear()

    # A signal someone already ignores (`nohup`) or handles is theirs: it is not taken over.
    before = {sig: signal.getsignal(sig) for sig in run_eval.UNWIND_SIGNALS}
    signal.signal(signal.SIGHUP, signal.SIG_IGN)
    signal.signal(signal.SIGTERM, signal.SIG_DFL)
    signal.signal(signal.SIGINT, signal.default_int_handler)
    watched = (signal.SIGHUP, signal.SIGTERM, signal.SIGINT)
    try:
        with run_eval.unwind_on_stop_signals():
            inside = tuple(signal.getsignal(sig) for sig in watched)
        after = tuple(signal.getsignal(sig) for sig in watched)
    finally:
        for sig, handler in before.items():
            signal.signal(sig, handler)
    check("D73 an ignored hangup (nohup) stays ignored; SIGTERM and Ctrl-C are taken over, then "
          "handed back", inside[0] is signal.SIG_IGN and callable(inside[1])
          and inside[2] not in (signal.default_int_handler, signal.SIG_IGN, signal.SIG_DFL)
          and after == (signal.SIG_IGN, signal.SIG_DFL, signal.default_int_handler),
          "inside %s, after %s" % (inside, after))

    # A root that fails while its folders are being made (a full disk, say) is not left half made.
    real_ensure, calls = paths.ensure_dir, []

    def full_disk(path):
        calls.append(path)
        if len(calls) == 2:
            raise OSError(28, "planted: no space left on device")
        return real_ensure(path)

    os.environ["TAB_EVAL_SCRATCH"], saved_env = str(scratch), os.environ.get("TAB_EVAL_SCRATCH")
    paths.ensure_dir = full_disk
    try:
        out = _or_crashed(lambda: run_eval.throwaway_run_root("test").__enter__())
    finally:
        paths.ensure_dir = real_ensure
        if saved_env is None:
            os.environ.pop("TAB_EVAL_SCRATCH", None)
        else:
            os.environ["TAB_EVAL_SCRATCH"] = saved_env
    check("D79 a run root that fails half made is removed, not left", out is _CRASHED
          and len(calls) == 2 and left() == [], "calls %d, left %s" % (len(calls), left()))
    clear()

    # A root that cannot be fully removed says so instead of printing "removed".
    if hasattr(os, "geteuid") and os.geteuid() == 0:
        print("SKIP  D74 (running as root: a read-only folder does not stop the removal)")
        return
    err, out = io.StringIO(), io.StringIO()
    os.environ["TAB_EVAL_SCRATCH"], real_env = str(scratch), os.environ.get("TAB_EVAL_SCRATCH")
    try:
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(out):
            with run_eval.throwaway_run_root("test") as root:
                locked = root / "locked"
                locked.mkdir()
                (locked / "file").write_text("x")
                locked.chmod(0o500)
        check("D74 a root that could not be removed says so, and never claims it was",
              root.exists() and "could not be fully removed: %s" % root in err.getvalue()
              and "removed: %s" % root not in out.getvalue(), err.getvalue() + out.getvalue())
    finally:
        if real_env is None:
            os.environ.pop("TAB_EVAL_SCRATCH", None)
        else:
            os.environ["TAB_EVAL_SCRATCH"] = real_env
        for folder in scratch.glob("*/locked"):
            folder.chmod(0o700)
        clear()


CASES = (case_throwaway_run_roots,
         case_stop_signals)


def main(argv=None):
    return testkit.run_cases(CASES, 'run-root self-test green (every case paired with its negative control).')


class SelfTest(unittest.TestCase):
    """The whole run as one unittest case, so the bite suite and `python3 -m unittest` run it too."""
    def test_every_case_and_its_negative_control(self):
        self.assertEqual(main(), 0, "FAILED: %s" % ", ".join(testkit.FAIL))


if __name__ == "__main__":
    sys.exit(main())
