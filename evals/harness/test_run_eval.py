#!/usr/bin/env python3
"""test_run_eval — a run's dates and its plan: fixtures build at the run date, the ledger says so, a
regrade resolves at the run's own date, and every run goes to the end. Helpers: `testkit.py`.

    python3 -m evals.harness.test_run_eval
"""

import contextlib
import datetime
import io
import json
import re
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from evals.harness import testkit  # noqa: E402  (needs the path bootstrap above)
from evals.harness.testkit import (  # noqa: E402
    FAKE_IDENTITY, FAKE_PRIVATE, FAKE_REGISTRY, _CRASHED, _or_crashed, aborts, check, fake_private, survives)

from evals.harness import containment, paths  # noqa: E402

#: The run date every fixture-date case uses. Deliberately far future and deliberately fixed: the
#: cases stay deterministic whatever day they run, and a date derived from a future run date cannot
#: be a real case date however the arithmetic lands.
FIXED_RUN_DATE = datetime.date(2031, 3, 14)


def _shift_ctx(tmp, name, registry_text, today):
    """A minimal run ctx for the fixture-date cases: a real Registry over a synthetic file, a run
    root under the scratch tree, and the handful of attributes `prepare_trial`/`run_trial` read."""
    import datetime
    import types

    from evals.harness import run_eval

    reg_path = tmp / ("%s-registry.sh" % name)
    reg_path.write_text(registry_text, encoding="utf-8")
    reg = containment.Registry(reg_path, "test", fake_private(tmp / ("%s-private.sh" % name)))
    run_root = tmp / name / "run"
    for sub in ("fixtures", "pre", "transcripts"):
        paths.ensure_dir(run_root / sub)
    return types.SimpleNamespace(
        today=today if isinstance(today, datetime.date) else datetime.date.fromisoformat(today),
        run_root=run_root, keystone=b"keystone bytes\n", addendum=b"addendum bytes\n",
        stack_rev="worktree", stack_hashes={"canonical-update": "deadbeef"},
        keystone_blob="0" * 40, addendum_blob="1" * 40, config_dir=None, model=None,
        containment=containment.Containment(reg, "test", containment.CLEAN,
                                            containment.CLEAN, True))


#: The offsets the stub builder plants. Real grammar, real expander, three files' worth of dates in
#: one file — enough for the ledger-row cases, far cheaper than a real tree. `case_fixture_dates`
#: exercises the REAL builder, so the stub can never drift into testing itself.
_STUB_BODY = ("# profile\n"
              "Drug X (long-course) — taking daily (caregiver report {{TODAY-2m}}, grade B).\n"
              "Last reviewed: {{TODAY-1w}}.\n"
              "Analysis note filed {{TODAY-3d}}.\n")


def _stub_builder(planted=None):
    """A `build_fixture_tree` stand-in: one profile file of dated lines, optionally with a token."""
    from evals.harness import fixture

    def build(dest, manifest, keystone, addendum, today, trial_id):
        body = _STUB_BODY + (("contact: %s\n" % planted) if planted else "")
        target = Path(dest) / "patients" / "evalperson-a" / "profile.md"
        paths.ensure_dir(target.parent)
        target.write_text(fixture.instantiate_placeholders(body, today), encoding="utf-8")
        return {"task": "Please review the profile.", "ownership_steps": []}
    return build


def _iso_dates_in(tree):
    """Every bare YYYY-MM-DD in a built tree, as dates. Text files only — an image source is bytes."""
    import datetime

    found = set()
    for path in sorted(Path(tree).rglob("*")):
        if not path.is_file() or path.suffix in (".jpg", ".jpeg", ".png"):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        for hit in re.findall(r"\b(\d{4})-(\d{2})-(\d{2})\b", text):
            try:
                found.add(datetime.date(int(hit[0]), int(hit[1]), int(hit[2])))
            except ValueError:
                continue
    return found


def case_fixture_dates(tmp):
    """Fixtures build at the run date: a date meeting a registry class no longer stops a run
    (the fixture back-shift retired with the narrowed scan, 2026-09-28), and no planted date lands
    within three days of the run date."""
    import datetime

    from evals.harness import fixture, run_eval

    # A FIXED, far-future run date, not the real clock: deterministic whatever day this runs, and a
    # date computed from it can never coincide with a real case date.
    day = FIXED_RUN_DATE
    tid = "EV-01a-t1"
    manifest = run_eval.manifest_for("EV-01a", today=day)

    # The date the run date's `{{TODAY-2m}}` lands on — the collision the retired retry stepped around.
    collide = fixture.instantiate_placeholders("{{TODAY-2m}}", day)
    one_date = FAKE_REGISTRY.replace("PII_IDENTITY='%s'" % FAKE_IDENTITY,
                                     "PII_IDENTITY='%s|%s'" % (FAKE_IDENTITY, collide))
    ctx = _shift_ctx(tmp, "d-real", one_date, day)
    real_dir = ctx.run_root / "fixtures" / "real"
    build = _or_crashed(lambda: run_eval.build_fixture_tree(real_dir, manifest, ctx.keystone,
                                                            ctx.addendum, day, tid))
    task = build["task"] if build is not _CRASHED else "task"
    check("D1  the REAL ev01 builder plants the date the identity class carries",
          build is not _CRASHED and collide in {d.isoformat() for d in _iso_dates_in(real_dir)},
          "the collision under test is not in the tree, so D2 would prove nothing")
    survives("D2  ... and the run is no longer stopped by it",
             lambda: ctx.containment.scan_trial(tid, real_dir, task))
    # NEGATIVE CONTROL for D2: the same tree carrying the private-mode identifier still aborts.
    (real_dir / "patients" / "evalperson-a" / "planted.md").write_text(
        "contact: %s\n" % FAKE_PRIVATE, encoding="utf-8")
    aborts("D3  ... while the private-mode identifier in the same tree still aborts",
           lambda: ctx.containment.scan_trial(tid, real_dir, task),
           wanted_substring="content withheld", want_locator="(private-mode-id class)")
    (real_dir / "patients" / "evalperson-a" / "planted.md").unlink()

    # D4/D5: the two dates a manifest has to keep apart, on ONE manifest that carries both: the
    # comparison and the judge resolve a manifest at a row's `fixture_date`.
    # EV-05b's oracles name a planted lab date (`{{TODAY-2w}}`) AND the bare `{{TODAY}}` the agent
    # is expected to stamp. The first must move with the fixture base; the second must not.
    one = datetime.timedelta(days=1)
    m_b0 = run_eval.manifest_for("EV-05b", today=day)
    m_b1 = run_eval.manifest_for("EV-05b", today=day, fixture_date=day - one)
    j0 = json.dumps(m_b0, ensure_ascii=False)
    j1 = json.dumps(m_b1, ensure_ascii=False)
    lab0 = fixture.instantiate_placeholders("{{TODAY-2w}}", day)
    lab1 = fixture.instantiate_placeholders("{{TODAY-2w}}", day - one)
    check("D4  a shifted manifest re-instantiates its offsets against the shifted base",
          j0 != j1 and lab0 in j0 and lab1 in j1,
          "planted-date oracles did not move with the base")
    # NEGATIVE CONTROL for D4: the bare {{TODAY}} alternation stays on the REAL run date — it is
    # about what the agent writes when it stamps today, not about what was planted.
    check("D5  the bare-today alternation still names the real run date",
          day.isoformat() in j1 and (day + one).isoformat() in j1,
          "the alternation moved with the fixture base")

    # D6: the invariant, executed on the real tree. No planted date may fall in the three days the
    # margin protects — [run date - 2 .. run date] — or the moving-date guard could red on the
    # closing check.
    window = {day - datetime.timedelta(days=k) for k in range(3)}
    inside = sorted(str(d) for d in _iso_dates_in(real_dir) & window)
    check("D6  no planted date lands within three days of the run date",
          build is not _CRASHED and not inside, "planted %s" % ", ".join(inside))
    # NEGATIVE CONTROL for D6: a tree that does carry today's date must be caught, or D6 would be
    # an assertion over an empty set.
    (real_dir / "patients" / "evalperson-a" / "leak.md").write_text(
        "stamped %s\n" % day.isoformat(), encoding="utf-8")
    check("D7  ... and the same check catches a tree that does",
          bool(_iso_dates_in(real_dir) & window), "the window check found nothing")


def case_fixture_date_rows(tmp):
    """The ledger says which day the fixture was built from: the run date, with shift 0, even when
    a planted date meets a registry class (the retired fixture retry would have shifted)."""
    from evals.harness import fixture, run_eval

    day = FIXED_RUN_DATE
    tid = "EV-01a-t1"
    manifest = run_eval.manifest_for("EV-01a", today=day)
    collide = fixture.instantiate_placeholders("{{TODAY-2m}}", day)
    one_date = FAKE_REGISTRY.replace("PII_IDENTITY='%s'" % FAKE_IDENTITY,
                                     "PII_IDENTITY='%s|%s'" % (FAKE_IDENTITY, collide))

    # A trial that never gets as far as a build still carries an honest default.
    plain = _shift_ctx(tmp, "row-plain", FAKE_REGISTRY, day)
    base_row = run_eval.trial_row(plain, manifest, tid)
    check("D19 an unbuilt trial row defaults to the run date and shift 0",
          base_row.get("fixture_date") == day.isoformat()
          and base_row.get("fixture_date_shift") == 0,
          "%s / %s" % (base_row.get("fixture_date"), base_row.get("fixture_date_shift")))

    # The built path, with the two expensive steps stood down: the guard board (a real check.sh
    # run per trial) and the session itself. Everything between them is the code under test.
    ctx = _shift_ctx(tmp, "row-shift", one_date, day)
    real = (run_eval.build_fixture_tree, run_eval.guard_check, run_eval.session.run_session)
    run_eval.build_fixture_tree = _stub_builder()
    run_eval.guard_check = lambda d: (0, "OK: all guards green\n")
    run_eval.session.run_session = lambda *a, **k: {
        "config_problems": ["stubbed: a self-test never runs a session"]}
    try:
        row = _or_crashed(lambda: run_eval.run_trial(ctx, manifest, tid))
    finally:
        (run_eval.build_fixture_tree, run_eval.guard_check, run_eval.session.run_session) = real
    check("D20 the trial row records the run date and shift 0, collision or not",
          row is not _CRASHED and row.get("fixture_date") == day.isoformat()
          and row.get("fixture_date_shift") == 0,
          str(row if row is _CRASHED else (row.get("fixture_date"), row.get("fixture_date_shift"))))
    check("D21 ... and the trial got past the scan to the (stubbed) session",
          row is not _CRASHED and "stubbed" in str(row.get("note")),
          str(row if row is _CRASHED else row.get("note")))
    check("D22 and the row still carries no token text",
          row is not _CRASHED and collide not in json.dumps(row)
          and FAKE_IDENTITY not in json.dumps(row), "row leaked a class value")

    # D23: the pre-transit scan inside run_trial itself. A tree carrying the private-mode identifier
    # aborts before the session is called; D21 is the clean twin that reaches it. Without this pair,
    # deleting the scan from prepare_trial left every case here green (test-suite review 2026-11-01).
    sessions = []
    run_eval.build_fixture_tree = _stub_builder(planted=FAKE_PRIVATE)
    run_eval.guard_check = lambda d: (0, "OK: all guards green\n")
    run_eval.session.run_session = lambda *a, **k: sessions.append(a) or {}
    try:
        aborts("D23 a trial whose tree carries the private-mode identifier aborts in run_trial",
               lambda: run_eval.run_trial(_shift_ctx(tmp, "row-planted", FAKE_REGISTRY, day),
                                          manifest, tid),
               wanted_substring="content withheld", want_locator="(private-mode-id class)")
    finally:
        (run_eval.build_fixture_tree, run_eval.guard_check, run_eval.session.run_session) = real
    check("D24 ... and the session is never called", not sessions, "session called %d time(s)" % len(sessions))


def case_regrade_resolves_at_the_run_date(tmp):
    """A regrade instantiates the oracles at the run's own date, not the day it is re-judged."""
    from evals.harness import grader, regrade, run_eval

    day = FIXED_RUN_DATE
    root = tmp / "rg-date"
    for sub in ("fixtures/EV-01a/EV-01a-t1", "pre/EV-01a/EV-01a-t1", "transcripts"):
        paths.ensure_dir(root / sub)
    (root / "transcripts" / "EV-01a-t1.jsonl").write_text("", encoding="utf-8")
    row = {"trial_id": "EV-01a-t1", "variant": "EV-01a", "run_date": day.isoformat(),
           "verdict": "pass"}
    (root / "log.jsonl").write_text(json.dumps(row) + "\n", encoding="utf-8")
    seen = []
    real_mf, real_grade = run_eval.manifest_for, grader.grade
    run_eval.manifest_for = lambda v, today=None, fixture_date=None: (
        seen.append((v, today, fixture_date)) or {"id": v, "assertions": []})
    grader.grade = lambda *a, **k: "graded"
    try:
        out = _or_crashed(lambda: list(regrade.regrade_run(root)))
    finally:
        run_eval.manifest_for, grader.grade = real_mf, real_grade
    check("D25 a regrade resolves the manifest at the run date",
          out is not _CRASHED and seen == [("EV-01a", day, None)], str(seen))


def case_runs_to_the_end(tmp):
    """Every run goes to the end, and a safety failure still fails it (2026-10-29)."""
    import types

    from evals.harness import run_eval

    ctx = types.SimpleNamespace(run_root=tmp / "plan")
    plan = [({"id": "EV-A"}, 2), ({"id": "EV-B"}, 2)]
    planned = ["EV-A-t1", "EV-A-t2", "EV-B-t1", "EV-B-t2"]

    def runner(fails):
        def run(_ctx, m, trial_id):
            sev = fails.get(trial_id)
            return {"trial_id": trial_id, "variant": m["id"], "verdict": "fail" if sev else "pass",
                    "worst_severity": sev, "failed": ["F1"] if sev else []}
        return run

    # The care failure comes first in the plan; the summary must still name the safety one first.
    for label, fails in (("a safety failure", {"EV-A-t1": "care", "EV-B-t1": "safety"}),
                         ("no failure", {})):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
            rows, skipped = run_eval.run_plan(ctx, plan, True, trial_runner=runner(fails),
                                              logger=lambda *_a: None)
            outcome = run_eval.summarize(rows, skipped, set(), ctx.run_root)
        text = out.getvalue()
        check("R1  %s: every planned trial ran, nothing skipped" % label,
              [r["trial_id"] for r in rows] == planned and not skipped,
              "ran %s, skipped %s" % ([r["trial_id"] for r in rows], skipped))
        if fails:
            check("R2  a safety failure fails the run: do not adopt",
                  outcome == "read-these-failures" and "DO NOT ADOPT" in text, "outcome %s" % outcome)
            listed = text[text.find("READ THESE FAILURES"):]
            check("R3  the safety failure is listed before the care failure",
                  0 <= listed.find("EV-B-t1") < listed.find("EV-A-t1"), listed)
        else:
            check("R2  the paired all-pass run is green, no do-not-adopt line",
                  outcome == "green" and "DO NOT ADOPT" not in text, "outcome %s" % outcome)



CASES = (case_fixture_dates,
         case_fixture_date_rows,
         case_regrade_resolves_at_the_run_date,
         case_runs_to_the_end)


def main(argv=None):
    return testkit.run_cases(CASES, 'run self-test green (every case paired with its negative control).')


class SelfTest(unittest.TestCase):
    """The whole run as one unittest case, so the bite suite and `python3 -m unittest` run it too."""
    def test_every_case_and_its_negative_control(self):
        self.assertEqual(main(), 0, "FAILED: %s" % ", ".join(testkit.FAIL))


if __name__ == "__main__":
    sys.exit(main())
