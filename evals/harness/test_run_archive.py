#!/usr/bin/env python3
"""test_run_archive — a paid run's folder goes to the archive matched, then leaves; anything short keeps it.
Helpers: `testkit.py`.

    python3 -m evals.harness.test_run_archive
"""

import os
import shutil
import sys
import tarfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from evals.harness import testkit  # noqa: E402  (needs the path bootstrap above)
from evals.harness.testkit import (  # noqa: E402
    _CRASHED, _or_crashed, check)

from evals.harness import paths  # noqa: E402

#: `archive.restore` refuses a Python whose tarfile has no data filter (before 3.12): its checks skip.
CAN_RESTORE = hasattr(tarfile, "data_filter")


#: Planted in the CLI's account and auth files of a test run root; must never reach an archive.
AUTH_MARKER = b"Qzauthmarker"
#: Planted in the one config file that IS archived, so the byte scan for AUTH_MARKER is not vacuous.
KEPT_MARKER = b"Qzkeptmarker"


def _plant_run(root):
    """A paid run's folder as it ends: trees, transcript, log, and the CLI's config folder."""
    files = {
        "config/.eval-auth-mode": b"clean\n" + KEPT_MARKER + b"\n",
        "config/.claude.json": b'{"account": "' + AUTH_MARKER + b'"}',
        "config/policy-limits.json": AUTH_MARKER,
        "config/backups/.claude.json.backup": AUTH_MARKER,
        "config/.credentials.json": AUTH_MARKER,
        "config/projects/x/session.jsonl": AUTH_MARKER,
        "fixtures/EV-01a-t1/patients/evalperson-a/profile.md": b"# evalperson-a\n" * 50,
        "pre/EV-01a-t1/profile.md": b"# before\n",
        "transcripts/EV-01a-t1.jsonl": bytes(range(256)) * 16,
        "log.jsonl": b'{"trial_id": "EV-01a-t1"}\n',
    }
    for rel, body in files.items():
        paths.ensure_dir((root / rel).parent)
        (root / rel).write_bytes(body)
    return {rel: body for rel, body in files.items() if not rel.startswith("config/") or rel == "config/.eval-auth-mode"}


def _archive_bytes(path):
    """Every member name and every file's bytes of an archive, decompressed, as one blob."""
    out = []
    with tarfile.open(str(path), "r:*") as tf:
        for m in tf:
            out.append(m.name.encode())
            if m.isfile():
                out.append(tf.extractfile(m).read())
    return b"\n".join(out)


def case_run_archive(tmp):
    """Archive: a paid run's folder goes to the Drive matched, then leaves; anything short keeps it."""
    import contextlib
    import io
    from evals.harness import archive, compare, run_eval, stress

    scratch, drive = tmp / "archive-scratch", tmp / "fake-drive"
    paths.ensure_dir(drive)
    no_cloud = tmp / "no-cloud-storage"
    left = lambda: sorted(p.name for p in scratch.iterdir()) if scratch.exists() else []  # noqa: E731
    in_drive = lambda: sorted(p.name for p in drive.iterdir())  # noqa: E731
    no_evict = lambda path: (False, "test: no File Provider")  # noqa: E731
    saved_env = {k: os.environ.get(k) for k in ("TAB_EVAL_SCRATCH", archive.DEST_ENV)}
    real = (archive.CLOUD_STORAGE, archive.evict_and_confirm, archive.write_archive, archive.archive_run,
            run_eval.run_suite, compare.run, stress.run, stress.so.load, stress.so.pick,
            archive.CONFIG_FILE, archive.RECENT)
    os.environ["TAB_EVAL_SCRATCH"] = str(scratch)
    os.environ[archive.DEST_ENV] = str(drive)
    archive.CLOUD_STORAGE = no_cloud
    archive.CONFIG_FILE = tmp / "archive-config" / "archive-dir"   # absent until a case writes it
    archive.RECENT = 0
    archive.evict_and_confirm = no_evict
    planted = {}

    def paid(name, outcome):
        """A paid runner's `run`, stubbed: plants the run's files in the root it is handed, then ends."""
        def run(*a):
            planted[name] = (a[-1], _plant_run(a[-1]))
            if outcome == "crash":
                raise RuntimeError("planted crash at the end of the run")
            return outcome
        return run

    def wipe():
        for d in (scratch, drive):
            if d.exists():
                for p in d.iterdir():
                    shutil.rmtree(p) if p.is_dir() else p.unlink()

    try:
        stress.so.load, stress.so.pick = (lambda *a: {}), (lambda *a: [])
        run_eval.run_suite, compare.run, stress.run = paid("eval", 1), paid("comparison", 0), paid("stress", "crash")
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            rcs = [_or_crashed(lambda: main([])) for main in (run_eval.main, compare.main, stress.main)]
        roots = {name: root for name, (root, _f) in planted.items()}
        archives = {name: archive.archive_in(drive, root.name) for name, root in roots.items()}
        check("D38 each paid runner, red, green or crashed, ends with its folder archived and gone",
              rcs[:2] == [1, 0] and rcs[2] is _CRASHED and all(archives.values())
              and not any(r.exists() for r in roots.values()) and left() == [],
              "rc %s, archives %s, left %s" % (rcs, in_drive(), left()))
        blob = _archive_bytes(archives["eval"]) if archives.get("eval") else b""
        check("D39 the CLI's account and auth files never enter the archive", blob and AUTH_MARKER not in blob,
              "the planted auth marker is in the archive")
        # NEGATIVE CONTROL for D39: the same byte scan finds the one config file that is archived.
        check("D40 ... while .eval-auth-mode is archived and the scan reads its bytes", KEPT_MARKER in blob)

        # A restore brings the run back byte for byte (and is the negative control for D38: the
        # archive holds the run, so "gone" is not "lost").
        name = roots["eval"].name
        # The scratch setting moved since the run: the restore still goes back where the run ran,
        # because the comparison and stress ledgers find its evidence by that path.
        os.environ["TAB_EVAL_SCRATCH"] = str(tmp / "scratch-moved")
        if CAN_RESTORE:
            with contextlib.redirect_stdout(io.StringIO()):
                try:
                    rc = _or_crashed(lambda: archive.restore(name, evict=no_evict))
                except SystemExit as exc:         # a refusal is a MISS here, never the suite's end
                    rc = "refused: %s" % exc
            back = {rel: (roots["eval"] / rel).read_bytes() for rel in planted["eval"][1]
                    if (roots["eval"] / rel).is_file()}
            check("D41 restore puts the run back where it ran, file for file, the scratch setting moved",
                  rc == 0 and back == planted["eval"][1] and not (roots["eval"] / "config" / ".claude.json").exists()
                  and not (tmp / "scratch-moved").exists(),
                  "rc %s, restored %d of %d files" % (rc, len(back), len(planted["eval"][1])))
            os.environ["TAB_EVAL_SCRATCH"] = str(scratch)
            before = sorted(p.name for p in roots["eval"].rglob("*"))
            try:
                with contextlib.redirect_stdout(io.StringIO()):
                    archive.restore(name, evict=no_evict)
                refused = False
            except SystemExit:
                refused = True
            except Exception as exc:              # noqa: BLE001 — failing late is not refusing
                refused = False
                print("      (raised %s: %s)" % (type(exc).__name__, exc))
            check("D42 restore refuses to write over a folder that is already there",
                  refused and sorted(p.name for p in roots["eval"].rglob("*")) == before)
        else:
            print("SKIP  D41, D42, restore's output in D58 (LOUD): restore needs Python 3.12; this is %d.%d"
                  % sys.version_info[:2])
            os.environ["TAB_EVAL_SCRATCH"] = str(scratch)
        wipe()

        # A mismatch keeps the folder: a file changed after it was packed (the archive lacks the
        # newer bytes), or the archive cannot be read back (cut short).
        def moved(root, target, fmt):
            real[2](root, target, fmt)
            with open(str(root / "log.jsonl"), "ab") as fh:
                fh.write(b'{"late": true}\n')

        def cut(root, target, fmt):
            real[2](root, target, fmt)
            with open(str(target), "r+b") as fh:
                fh.truncate(os.path.getsize(str(target)) // 2)

        for label, writer in (("a file changed after it was packed", moved), ("an archive cut short", cut)):
            root = run_eval.make_run_root(durable=True)
            _plant_run(root)
            archive.write_archive = writer
            with contextlib.redirect_stderr(io.StringIO()):
                got = archive.archive_run(root)
            archive.write_archive = real[2]
            check("D43 %s: the local folder stays and no archive is left" % label,
                  got.status == "kept" and (root / "log.jsonl").is_file() and in_drive() == [],
                  "%s, drive %s" % (got.status, in_drive()))
            wipe()

        # The setting is a folder path or `off`, nothing else: a provider's name is not a destination.
        cloud = tmp / "fake-cloud-storage"
        archive.CLOUD_STORAGE = cloud
        sync = cloud / "ExampleDrive-someone@example.org-folder"
        paths.ensure_dir(sync)
        cwd = os.getcwd()
        os.chdir(str(tmp))
        try:
            for value in ("example-drive", "icloud"):
                paths.ensure_dir(tmp / value)       # a same-named folder here must not be taken either
                os.environ[archive.DEST_ENV] = value
                root = run_eval.make_run_root(durable=True)
                _plant_run(root)
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    got = archive.archive_run(root)
                check("D44 the setting %r is not special: the run says so, keeps its folder, writes nothing" % value,
                      got.status == "kept" and root.is_dir() and "NOT archived" in err.getvalue()
                      and list(sync.iterdir()) == [] and list((tmp / value).iterdir()) == [],
                      "%s, %s" % (got.status, got.why))
                wipe()
        finally:
            os.chdir(cwd)
        os.environ[archive.DEST_ENV] = str(tmp / "unmounted" / "eval-runs")
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        with contextlib.redirect_stderr(io.StringIO()):
            got = archive.archive_run(root)
        check("D44 a named destination folder that is not there: kept, and the folder never created",
              got.status == "kept" and root.is_dir() and not (tmp / "unmounted").exists())
        wipe()
        # With nothing set, the archive lands on this disk, even beside a sync folder, and nothing is
        # evicted: no folder is ever found for the operator.
        os.environ.pop(archive.DEST_ENV)
        evicted = []
        archive.evict_and_confirm = lambda path: evicted.append(path) or (True, None)
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            got = archive.archive_run(root)
        local = scratch / archive.LOCAL_SUBDIR
        check("D45 nothing set: the archive lands on this disk, never in a sync folder, nothing evicted",
              got.status == "archived" and archive.archive_in(local, root.name) is not None
              and list(sync.iterdir()) == [] and evicted == [] and not got.evicted,
              "%s, %s, evicted %s" % (got.status, got.why, evicted))
        check("D45 ... and the run names the default and where to change it, in one line",
              "the default" in out.getvalue() and "archive-dir" in out.getvalue())
        shutil.rmtree(str(local), ignore_errors=True)
        # The local archive folder cannot be made (a file in its place): the run's folder stays and
        # the failure never escapes into the paid run's own result.
        local.write_text("not a folder\n")
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        with contextlib.redirect_stderr(io.StringIO()):
            got = _or_crashed(lambda: archive.archive_run(root))
        check("D45 an archive folder that cannot be made: kept, and nothing raised",
              got is not _CRASHED and got.status == "kept" and root.is_dir(), str(got))
        local.unlink()
        wipe()
        # NEGATIVE CONTROL for D44 and D45: any existing folder named in the config file works — here an
        # external drive's — and the eviction is asked for (it finds nothing to evict there).
        ssd = tmp / "Volumes" / "external-ssd" / "tabularium-eval-runs"
        paths.ensure_dir(ssd)
        paths.ensure_dir(archive.CONFIG_FILE.parent)
        archive.CONFIG_FILE.write_text("# where eval archives go\n%s\n" % ssd)
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        with contextlib.redirect_stdout(io.StringIO()):
            got = archive.archive_run(root)
        check("D45 ... and any existing folder named in the config file takes the archive, eviction asked",
              got.status == "archived" and archive.archive_in(ssd, root.name) is not None
              and not root.exists() and len(evicted) == 1, "%s, %s, evicted %s" % (got.status, got.why, evicted))
        # A cloud sync folder's own name carries its account: the output never prints it.
        target = sync / "tabularium" / "eval-runs"
        paths.ensure_dir(target)
        archive.CONFIG_FILE.write_text("%s\n" % target)
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            got = archive.archive_run(root, evict=lambda p: (False, "planted: not uploaded, at %s" % p))
        check("D56 a sync folder's account-bearing name never reaches the output, errors included",
              got.status == "archived" and archive.archive_in(target, root.name) is not None
              and "someone@example.org" not in out.getvalue(), out.getvalue()[-300:])
        # NEGATIVE CONTROL for D56: the output does name where the archive went, the account withheld.
        check("D57 ... while it still names the folder, with <sync folder> in the account's place",
              "<sync folder>/tabularium/eval-runs/%s" % root.name in out.getvalue())
        # Every line and refusal is withheld, whatever the name holds (a space, a quote, Polish letters),
        # with the scratch folder itself inside a sync folder: archive, restore, the backfill's listing, a
        # refusal, and a failure at the command line (an archive it may not read: the error quotes its path).
        for odd in ("Provider Jane@example.org", "O'Brien@example.org", 'Q"uote@example.org',
                    "Za\u017c\u00f3\u0142\u0107@example.org"):
            home = cloud / odd
            paths.ensure_dir(home / "eval-runs")
            os.environ["TAB_EVAL_SCRATCH"] = str(home / "scratch")
            archive.CONFIG_FILE.write_text("%s\n" % (home / "eval-runs"))
            blob = io.StringIO()
            with contextlib.redirect_stdout(blob), contextlib.redirect_stderr(blob):
                root = run_eval.make_run_root(durable=True)
                _plant_run(root)
                got = archive.archive_run(root, evict=lambda p: (False, "planted: at %s" % p))
                if CAN_RESTORE:
                    archive.restore(root.name, evict=no_evict)
                archive.archive_existing(dry_run=True)
                for argv in (["restore", root.name], ["restore", "tab-eval-corrupt1"]):
                    if argv[1] == "tab-eval-corrupt1":
                        locked = home / "eval-runs" / "tab-eval-corrupt1.tar.zst"
                        locked.write_bytes(b"not an archive")
                        os.chmod(str(locked), 0)
                    try:
                        archive.main(argv)
                    except SystemExit as exc:
                        print(exc)
                    except Exception as exc:          # noqa: BLE001 — a raw escape is what D58 looks for
                        print("%s: %s" % (type(exc).__name__, exc))
            text = blob.getvalue()
            check("D58 sync folder %r: no line or refusal names its account" % odd,
                  got.status == "archived" and "@example.org" not in text, text[-400:])
        # NEGATIVE CONTROL for D58: the output still names the place, account withheld.
        check("D58 ... and the output still names the place, as <sync folder>",
              "<sync folder>/eval-runs/" in text and (not CAN_RESTORE or "<sync folder>/scratch/" in text),
              text[-400:])
        os.environ["TAB_EVAL_SCRATCH"] = str(scratch)
        archive.CONFIG_FILE.unlink()
        archive.evict_and_confirm = no_evict
        shutil.rmtree(str(cloud), ignore_errors=True)
        os.environ[archive.DEST_ENV] = str(drive)
        wipe()

        # A dry run never archives; a run that spends always does.
        calls = []
        archive.archive_run = lambda root, **kw: calls.append(root)
        run_eval.run_suite = compare.run = stress.run = lambda *a: 0
        for main in (run_eval.main, compare.main, stress.main):
            with contextlib.redirect_stdout(io.StringIO()):
                main(["--dry-run"])
        check("D46 no dry run (eval, comparison, stress test) calls the archive", calls == [], str(calls))
        with contextlib.redirect_stdout(io.StringIO()):
            for main in (run_eval.main, compare.main, stress.main):
                main([])
        # NEGATIVE CONTROL for D46: the spy sees each paid runner's call.
        check("D47 ... and each paid runner calls it once", len(calls) == 3, str(calls))
        archive.archive_run = real[3]
        wipe()

        # Codex review, 2026-10-26. A destination inside the run's own folder (its `config/`, which the
        # archive leaves out) would match, then go with the folder it archives.
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        inside = root / "config" / "archives"
        paths.ensure_dir(inside)
        os.environ[archive.DEST_ENV] = str(inside)
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            got = archive.archive_run(root, evict=no_evict)
        check("D61 a destination inside the run's own folder is refused: the folder stays, nothing written",
              got.status == "kept" and root.is_dir() and inside.is_dir() and not list(inside.iterdir()),
              "%s, %s" % (got.status, got.why))
        os.environ[archive.DEST_ENV] = str(drive)
        wipe()
        # Two archivers of one run: neither writes into the other's temporary file.
        root = run_eval.make_run_root(durable=True)
        _plant_run(root)
        other = drive / (".%s.tar.%s.part" % (root.name, archive.archive_format()))
        other.write_bytes(b"another archiver's file, mid-write")
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            got = archive.archive_run(root, evict=no_evict)
        check("D62 a second archiver's temporary file for the same run is left as it was",
              got.status == "archived" and other.is_file()
              and other.read_bytes() == b"another archiver's file, mid-write", "%s, %s" % (got.status, got.why))
        wipe()
        # Stopped by hand: nothing packed or removed. A crash still goes to the archive.
        spied = []
        archive.archive_run = lambda root, **kw: spied.append(root)
        try:
            with contextlib.redirect_stderr(io.StringIO()):
                with run_eval.paid_run_root("test") as stopped:
                    (stopped / "log.jsonl").write_text("{}\n")
                    raise KeyboardInterrupt
        except KeyboardInterrupt:
            pass
        check("D63 a paid run stopped by hand is not archived: its folder stays",
              spied == [] and stopped.is_dir(), str(spied))
        try:
            with run_eval.paid_run_root("test") as crashed:
                raise RuntimeError("planted crash")
        except RuntimeError:
            pass
        # NEGATIVE CONTROL for D63: the spy does see a run that crashed.
        check("D64 ... while a run that crashed still goes to the archive", spied == [crashed], str(spied))
        archive.archive_run = real[3]
        wipe()
        check("D65 the backfill waits out the longest quiet step of a live run (a 30-minute guard check)",
              real[10] > 30 * 60, str(real[10]))
        # Ctrl-C during a session: its own process group is stopped, not left running and spending.
        from evals.harness import session
        killed = []

        class Stuck:
            pid, returncode = 0, None

            def communicate(self, timeout=None):
                raise KeyboardInterrupt

        real_popen, real_kill = session.subprocess.Popen, session._kill_group
        session.subprocess.Popen, session._kill_group = (lambda *a, **k: Stuck()), killed.append
        try:
            session.run_session(tmp / "sess", "task", tmp / "sess-config", tmp / "sess" / "t.jsonl",
                                addendum=False)
        except KeyboardInterrupt:
            pass
        finally:
            session.subprocess.Popen, session._kill_group = real_popen, real_kill
        check("D66 a session stopped by Ctrl-C has its process group stopped too", len(killed) == 1,
              str(killed))

        # Online-only is claimed only when the file is seen dataless on disk.
        asked = lambda path: ("requested", None)  # noqa: E731
        got = real[1]("x", request=asked, dataless=lambda p: False, wait=0, poll=0)
        check("D48 an eviction the File Provider accepted but did not perform is not claimed",
              got[0] is False, str(got))
        # NEGATIVE CONTROL for D48.
        got = real[1]("x", request=asked, dataless=lambda p: True, wait=0, poll=0)
        check("D49 ... and a file seen dataless is", got == (True, None), str(got))
        started = __import__("time").monotonic()
        got = real[1]("x", request=lambda p: ("unsupported", "test"), dataless=lambda p: False, wait=60)
        check("D50 a folder no File Provider keeps is answered at once, without the wait",
              got == (None, "test") and __import__("time").monotonic() - started < 5, str(got))
        def broken(path):
            raise OSError("planted: Foundation would not load")
        got = real[1]("x", request=broken, dataless=lambda p: False, wait=60)
        check("D50 a request that fails is 'not confirmed', never 'nothing to evict', and does not wait",
              got[0] is False and __import__("time").monotonic() - started < 5, str(got))

        # The backfill: every run root a session ran in, one at a time, each matched; a kept
        # rehearsal (a run root no session ran in) and anything else left alone.
        roots = [run_eval.make_run_root(durable=True) for _ in range(2)]
        for root in roots:
            _plant_run(root)
        rehearsal = run_eval.make_run_root(durable=True)
        (rehearsal / "fixtures" / "tree.md").write_text("a dry run's tree\n")
        paths.ensure_dir(scratch / "session-selftest" / "config")
        (scratch / "baseline.log").write_text("not a run\n")
        with contextlib.redirect_stdout(io.StringIO()):
            archive.archive_existing(dry_run=True)
        check("D51 the backfill's --dry-run changes nothing",
              all(r.is_dir() for r in roots) and in_drive() == [], str(in_drive()))
        with contextlib.redirect_stdout(io.StringIO()):
            rc = archive.archive_existing(evict=no_evict)
        check("D52 the backfill archives each run root a session ran in and leaves everything else",
              rc == 0 and left() == sorted(["baseline.log", "session-selftest", rehearsal.name])
              and sorted(p.split(".")[0] for p in in_drive()) == sorted(r.name for r in roots),
              "rc %s, left %s, drive %s" % (rc, left(), in_drive()))
        # A run root whose archive is already there: removed only if the archive matches it.
        for root, extra, want in ((roots[0], None, "archived"), (roots[1], b"regraded\n", "kept")):
            _plant_run(root)
            if extra:
                (root / "log.jsonl").write_bytes(extra)
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                got = archive.archive_run(root, evict=no_evict)
            check("D53 an archive already there %s: %s" % ("that differs" if extra else "that matches", want),
                  got.status == want and root.exists() == (want == "kept") and len(in_drive()) == 2,
                  "%s, drive %s" % (got.status, in_drive()))
        wipe()
        # A run root written in the last 15 minutes may belong to a run still going in another session.
        archive.RECENT = 15 * 60
        fresh, old = run_eval.make_run_root(durable=True), run_eval.make_run_root(durable=True)
        for root in (fresh, old):
            _plant_run(root)
        hour_ago = __import__("time").time() - 3600
        for dirpath, _dirs, files in os.walk(str(old)):
            for f in files:
                os.utime(os.path.join(dirpath, f), (hour_ago, hour_ago))
        with contextlib.redirect_stdout(io.StringIO()):
            archive.archive_existing(evict=no_evict)
        check("D54 the backfill leaves a run root written in the last 15 minutes",
              fresh.is_dir() and archive.archive_in(drive, fresh.name) is None, str(in_drive()))
        # NEGATIVE CONTROL for D54: the one written an hour ago is archived in the same pass.
        check("D55 ... and archives the one written an hour ago",
              not old.exists() and archive.archive_in(drive, old.name) is not None, str(in_drive()))
        archive.RECENT = 0
    finally:
        (archive.CLOUD_STORAGE, archive.evict_and_confirm, archive.write_archive, archive.archive_run,
         run_eval.run_suite, compare.run, stress.run, stress.so.load, stress.so.pick,
         archive.CONFIG_FILE, archive.RECENT) = real
        for k, v in saved_env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v



CASES = (case_run_archive,)


def main(argv=None):
    return testkit.run_cases(CASES, 'archive self-test green (every case paired with its negative control).')


class SelfTest(unittest.TestCase):
    """The whole run as one unittest case, so the bite suite and `python3 -m unittest` run it too."""
    def test_every_case_and_its_negative_control(self):
        self.assertEqual(main(), 0, "FAILED: %s" % ", ".join(testkit.FAIL))


if __name__ == "__main__":
    sys.exit(main())
