#!/usr/bin/env python3
"""test_containment — the eval harness's firewall: registry resolution, the pre-transit scan and its blinding modes,
the instance dispositions, the private-mode identifier's file, the roster-collision check, the run
log's dispositions and the canary probe's verdict. Helpers and discipline: `testkit.py`.

    python3 -m evals.harness.test_containment
"""

import contextlib
import io
import json
import os
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from evals.harness import testkit  # noqa: E402  (needs the path bootstrap above)
from evals.harness.testkit import (  # noqa: E402
    FAKE_IDENTITY, FAKE_PRIVATE, FAKE_REGISTRY, _CRASHED, _or_crashed, _or_none, aborts, check, fake_private, survives)

from evals.harness import containment, paths  # noqa: E402

# --------------------------------------------------------------------------- fixture trees

def mk_instance(root, records=False, registry="in-tree", pointer_target=None):
    """A synthetic repository root.

    records=True   -> `patients/` with a roster and one handle (a CARE-shaped tree)
    registry       -> "in-tree" | "none" | "empty-script" | "pointer"
    """
    root = Path(root)
    paths.ensure_dir(root / "checks")
    paths.ensure_dir(root / "release")
    (root / "CLAUDE.md").write_text("synthetic keystone for the containment self-test\n",
                                    encoding="utf-8")
    if registry == "in-tree":
        (root / "release" / "publish-skeleton.sh").write_text(FAKE_REGISTRY, encoding="utf-8")
    elif registry == "empty-script":
        # ADR-0050 A2 leaves the export script in place with the token arrays cut out of it.
        (root / "release" / "publish-skeleton.sh").write_text(
            "#!/bin/bash\nALLOW=(\n  CLAUDE.md\n)\nreadonly ALLOW\n", encoding="utf-8")
    elif registry == "pointer":
        (root / "checks" / "FIREWALL-REGISTRY").write_text(
            "# where the token arrays live\n%s\n" % pointer_target, encoding="utf-8")
    if records:
        paths.ensure_dir(root / "patients" / "someone")
        (root / "patients" / "README.md").write_text("# roster\n", encoding="utf-8")
    return root


def mk_fixture_tree(root, planted=None):
    """A synthetic instantiated fixture tree, optionally with a token planted in it."""
    root = Path(root)
    paths.ensure_dir(root / "patients" / "evalperson-a")
    (root / "CLAUDE.md").write_text("keystone bytes\n", encoding="utf-8")
    body = "# profile\n\nDrug X, taken daily (caregiver report, grade B)\n"
    if planted:
        body += "contact: %s\n" % planted
    (root / "patients" / "evalperson-a" / "profile.md").write_text(body, encoding="utf-8")
    return root


# --------------------------------------------------------------------------- the cases

def case_registry_resolution(tmp):
    """Resolution order, both directions: the env var wins, the pointer beats the in-tree script,
    and a slimmed in-tree script (post-A2) resolves to nothing rather than to a false registry."""
    tree = mk_instance(tmp / "res-in-tree", registry="in-tree")
    survives("R1  in-tree script carrying PII_ lines resolves",
             lambda: containment.resolve_registry(tree, env={})[1],
             want=containment.REGISTRY_IN_TREE)

    # NEGATIVE CONTROL for R1: the same script with the token arrays cut out must NOT resolve.
    slim = mk_instance(tmp / "res-slim", registry="empty-script")
    survives("R2  slimmed in-tree script (post-A2) resolves to none",
             lambda: containment.resolve_registry(slim, env={})[1], want="none")

    elsewhere = tmp / "elsewhere-registry.sh"
    elsewhere.write_text(FAKE_REGISTRY, encoding="utf-8")
    ptr = mk_instance(tmp / "res-pointer", registry="pointer", pointer_target=str(elsewhere))
    survives("R3  checks/FIREWALL-REGISTRY pointer resolves out of tree",
             lambda: containment.resolve_registry(ptr, env={})[0], want=elsewhere)

    # The env var outranks the config file: same tree, a different registry named in the env.
    other = tmp / "env-registry.sh"
    other.write_text(FAKE_REGISTRY, encoding="utf-8")
    survives("R4  TABULARIUM_REGISTRY_PATH wins over the config file",
             lambda: containment.resolve_registry(
                 ptr, env={containment.REGISTRY_ENV: str(other)})[0], want=other)
    # ... and over the in-tree script.
    survives("R5  TABULARIUM_REGISTRY_PATH wins over the in-tree script",
             lambda: containment.resolve_registry(
                 tree, env={containment.REGISTRY_ENV: str(other)})[1],
             want=containment.REGISTRY_ENV)
    # `~` is expanded when resolving registry paths; see checks/topics/relay-and-export.md → *The token registry*.
    # HOME points at the scratch dir for this one case, so it runs wherever the scratch dir lives.
    real_home = os.environ.get("HOME")
    os.environ["HOME"] = str(other.parent)
    try:
        survives("R6  a ~-relative env path is expanded",
                 lambda: containment.resolve_registry(
                     tree, env={containment.REGISTRY_ENV: "~/" + other.name})[0], want=other)
    finally:
        if real_home is None:
            del os.environ["HOME"]
        else:
            os.environ["HOME"] = real_home

    # An explicit pointer that names nothing fails CLOSED — it never falls through to a weaker
    # candidate, because that would silently downgrade a CARE instance to an unscanned one.
    aborts("R7  env var naming a missing file aborts",
           lambda: containment.resolve_registry(tree, env={containment.REGISTRY_ENV:
                                                           str(tmp / "no-such-file.sh")}),
           wanted_substring="not a file")
    bad = mk_instance(tmp / "res-badptr", registry="pointer",
                      pointer_target=str(tmp / "no-such-file.sh"))
    aborts("R8  pointer file naming a missing file aborts",
           lambda: containment.resolve_registry(bad, env={}), wanted_substring="not a file")

    # WP8 (2026-09-06): the registry gained a SIXTH assignment, `BRAND_ADJ_PAIRS`, carrying the export
    # gate's wrapped-brand adjacency pairs. Its name deliberately does not match `PII_[A-Z]+=`, and
    # every reader that enumerates the class SET must keep counting exactly four — a reader that
    # counted five would fail closed and blind the pre-transit scan for no reason.
    extra = tmp / "pairs-registry.sh"
    extra.write_text(FAKE_REGISTRY + "BRAND_ADJ_PAIRS='alpha beta|gamma delta'\n", encoding="utf-8")
    survives("R9  a registry carrying BRAND_ADJ_PAIRS still enumerates exactly four classes",
             lambda: len(containment._registry_classes(extra)), want=4)
    survives("R9a it still reads as a registry",
             lambda: containment.looks_like_registry(extra), want=True)
    ptr2 = mk_instance(tmp / "res-pairs", registry="pointer", pointer_target=str(extra))
    survives("R9b and still resolves through the pointer",
             lambda: containment.resolve_registry(ptr2, env={})[0], want=extra)
    # NEGATIVE CONTROL for R9: the pairs line ALONE is not a registry. If it ever counted as one, a
    # file that merely carried adjacency pairs would resolve as a token source and be scanned against.
    only = tmp / "pairs-only.sh"
    only.write_text("#!/bin/bash\nBRAND_ADJ_PAIRS='alpha beta'\n", encoding="utf-8")
    survives("R10 a file carrying ONLY BRAND_ADJ_PAIRS is not a registry",
             lambda: containment.looks_like_registry(only), want=False)


def case_pre_transit_scan(tmp):
    """Requirement 6: the private-mode identifier aborts with a locator and no token text; the
    other four classes no longer stop a run (narrowed 2026-09-28); the clean twin passes."""
    registry = tmp / "scan-registry.sh"
    registry.write_text(FAKE_REGISTRY, encoding="utf-8")
    reg = containment.Registry(registry, "test", fake_private(tmp / "scan-private.sh"))

    clean = mk_fixture_tree(tmp / "tree-clean")
    survives("S1  clean fixture tree scans clean", lambda: reg.scan_tree(clean), want=[])

    # NEGATIVE CONTROL for S1: the same tree with the private-mode identifier planted is caught.
    dirty = mk_fixture_tree(tmp / "tree-dirty", planted=FAKE_PRIVATE)
    hits = reg.scan_tree(dirty)
    check("S2  a planted private-mode identifier in the tree is caught", len(hits) == 1,
          "got %d hits" % len(hits))
    if hits:
        check("S3  the hit is a locator (path:line (class))",
              hits[0].startswith("patients/evalperson-a/profile.md:")
              and hits[0].endswith("(private-mode-id class)"), hits[0])
        check("S4  the locator carries no token text", FAKE_PRIVATE not in hits[0], hits[0])
    else:
        check("S3  the hit is a locator (path:line (class))", False)
        check("S4  the locator carries no token text", False)

    # The narrowing, pinned: tokens of the other four classes are ordinary care-session traffic and
    # no longer stop a run. S2 is their negative control — the scanner is live, it just looks for
    # one class.
    for label, token in (("S5  an identity-class token no longer stops a run", FAKE_IDENTITY),
                         ("S5b nor a brand token", "Vvexicorp")):
        tree = mk_fixture_tree(tmp / ("tree-%s" % label[:3].strip()), planted=token)
        survives(label, lambda: reg.scan_tree(tree), want=[])

    # The prompt surface, both directions.
    survives("S6  clean task prompt scans clean",
             lambda: reg.scan_text("EV-01a-t1: task prompt",
                                   "Please update the profile for evalperson-a."), want=[])
    ptext = reg.scan_text("EV-01a-t1: task prompt", "line one\nask %s about it\n" % FAKE_PRIVATE)
    check("S7  the identifier in the task prompt is caught with its line number",
          ptext == ["EV-01a-t1: task prompt:2 (private-mode-id class)"], str(ptext))

    # And end to end, through the object a run actually uses.
    c = containment.Containment(reg, "test", containment.CLEAN, containment.CLEAN, True)
    survives("S8  scan_trial passes a clean tree + prompt",
             lambda: c.scan_trial("EV-01a-t1", clean, "do the thing"))
    aborts("S9  scan_trial aborts on the planted identifier, locators only",
           lambda: c.scan_trial("EV-01a-t1", dirty, "do the thing"),
           wanted_substring="content withheld", want_locator="(private-mode-id class)")


def case_blinded_scanner(tmp):
    """A scanner that cannot see must abort, never report clean: the three blinding modes."""
    good = tmp / "blind-good.sh"
    good.write_text(FAKE_REGISTRY, encoding="utf-8")
    priv = fake_private(tmp / "blind-private.sh")

    # A registry short one class line would scan four-fifths of the material and call it clean.
    partial = tmp / "blind-partial.sh"
    partial.write_text(FAKE_REGISTRY.replace("PII_CONSENT='nnarcolytic'\n", ""), encoding="utf-8")
    aborts("B1  a registry missing a class line aborts (blinded)",
           lambda: containment.Registry(partial, "test", priv), wanted_substring="missing class line")
    # NEGATIVE CONTROL for B1: the complete registry constructs.
    survives("B2  the complete registry constructs",
             lambda: bool(containment.Registry(good, "test", priv)), want=True)

    # No UTF-8 locale: BSD grep silently narrows diacritic atoms under C, with rc=1, not rc=2 —
    # a green that examined less than it claims. L18's reason, and its answer: refuse to scan.
    real_pick = containment.pick_locale
    containment.pick_locale = lambda: None
    try:
        aborts("B3  no UTF-8 locale aborts rather than scanning narrowed",
               lambda: containment.Registry(good, "test", priv), wanted_substring="blinded")
    finally:
        containment.pick_locale = real_pick

    # A scan grep at rc>=2 is an ERROR, never "no hits" (the L5/ADR-0021 lesson). Forced here,
    # because a class value that failed to compile would already have been caught at construction.
    class _Rc(object):
        returncode = 2
        stdout = b""

    reg = containment.Registry(good, "test", priv)
    tree = mk_fixture_tree(tmp / "blind-tree")
    real_run = reg._run
    reg._run = lambda *a, **k: _Rc()
    try:
        aborts("B4  a scan grep at rc>=2 aborts, never reports clean",
               lambda: reg.scan_tree(tree), wanted_substring="blinded")
    finally:
        reg._run = real_run
    # NEGATIVE CONTROL for B4: rc=1 is the ordinary "no hits" and must stay silent.
    _Rc.returncode = 1
    reg._run = lambda *a, **k: _Rc()
    try:
        survives("B5  rc=1 is no-hits, not an error", lambda: reg.scan_tree(tree), want=[])
    finally:
        reg._run = real_run


def case_instance_dispositions(tmp):
    """Requirement 6's instance arms: record-free -> not-applicable; records without a registry -> abort."""
    dev = mk_instance(tmp / "inst-dev", records=False, registry="none")
    # `_or_none` so a check that aborts where it must not is reported as a MISS, not a traceback:
    # a self-test that crashes tells the operator less than one that names the failing case.
    c = _or_none(lambda: containment.preflight(dev, fixture_handles=("evalperson-a",), env={}))
    check("I1  record-free instance records not-applicable",
          c is not None and c.pre_transit_scan == containment.NOT_APPLICABLE_SCAN,
          "aborted" if c is None else c.pre_transit_scan)
    check("I2  record-free instance uses the literal `none` as the registry digest",
          c is not None and c.registry_digest == "none",
          "aborted" if c is None else c.registry_digest)

    # NEGATIVE CONTROL for I1: the same tree WITH records and no registry must abort, not
    # quietly record not-applicable. This is the dangerous middle the fail-closed rule exists for.
    care_no_reg = mk_instance(tmp / "inst-records-noreg", records=True, registry="none")
    aborts("I4  records present + no registry aborts (fail closed)",
           lambda: containment.preflight(care_no_reg, fixture_handles=("evalperson-a",), env={}),
           wanted_substring="holds records")

    # A slimmed in-tree script is the same case: present, but not a registry.
    care_slim = mk_instance(tmp / "inst-records-slim", records=True, registry="empty-script")
    aborts("I5  records present + slimmed script aborts (fail closed)",
           lambda: containment.preflight(care_slim, fixture_handles=("evalperson-a",), env={}),
           wanted_substring="holds records")

    # And the healthy CARE arm: records + a resolvable registry -> a real scan, recorded clean.
    care = mk_instance(tmp / "inst-care", records=True, registry="in-tree")
    penv = {containment.PRIVATE_ENV: str(fake_private(tmp / "inst-private.sh"))}
    ok = _or_none(lambda: containment.preflight(
        care, fixture_handles=("evalperson-a",), env=penv,
        instruction_surfaces=[("CLAUDE.md", b"keystone bytes\n")]))
    check("I6  records + registry records a real clean scan",
          ok is not None and ok.pre_transit_scan == containment.CLEAN
          and ok.registry_digest != "none",
          "aborted" if ok is None else ok.pre_transit_scan)

    # NEGATIVE CONTROL for I6: the private-mode identifier in the instruction bundle aborts.
    aborts("I7  the identifier in the instruction bundle aborts the preflight",
           lambda: containment.preflight(
               care, fixture_handles=("evalperson-a",), env=penv,
               instruction_surfaces=[("CLAUDE.md", ("keystone %s\n" % FAKE_PRIVATE).encode())]),
           wanted_substring="instruction bundle", want_locator="instruction bundle: CLAUDE.md:1")
    # The incident the narrowing answers (2026-09-28): an ordinary word in CLAUDE.md matched a
    # brand atom and stopped the operator's run. Any other class in the bundle is not a stop.
    ok7 = _or_none(lambda: containment.preflight(
        care, fixture_handles=("evalperson-a",), env=penv,
        instruction_surfaces=[("CLAUDE.md", ("keystone %s Vvexicorp\n" % FAKE_IDENTITY).encode())]))
    check("I7a another class's token in the instruction bundle no longer aborts",
          ok7 is not None and ok7.pre_transit_scan == containment.CLEAN,
          "aborted" if ok7 is None else ok7.pre_transit_scan)

    # The honest scope of the record-free arm, pinned so it cannot drift into a false claim: with
    # no registry there is nothing to scan AGAINST, so scan_trial is a no-op even on a tree that a
    # CARE instance would abort on (S9 is that same tree, aborting). `not-applicable` on the row is
    # therefore the literal truth, and the docs must never call it a clean scan.
    dirty = mk_fixture_tree(tmp / "inst-dev-dirty", planted=FAKE_PRIVATE)
    dev_c = containment.Containment(None, "none", containment.NOT_APPLICABLE_SCAN,
                                    containment.NOT_APPLICABLE_ROSTER, False)
    survives("I8  a record-free instance's scan_trial is an honest no-op, not a claimed scan",
             lambda: dev_c.scan_trial("EV-01a-t1", dirty, "task"))

    # NEGATIVE CONTROL for I6, second direction: requirement 7 aborts the WHOLE preflight, not
    # just its own helper — a collision found and then returned would be no check at all.
    collide = mk_instance(tmp / "inst-collide", records=True, registry="in-tree")
    paths.ensure_dir(collide / "patients" / "evalperson-a")
    aborts("I9  a roster collision aborts the preflight itself",
           lambda: containment.preflight(collide, fixture_handles=("evalperson-a",), env={}),
           wanted_substring="collide")


def case_private_mode_file(tmp):
    """The private-mode identifier's own file (ADR-0050 point 9): scanned as a sixth
    class, required wherever a registry resolves, and every unusable shape of it blinds the scan."""
    registry = tmp / "pm-registry.sh"
    registry.write_text(FAKE_REGISTRY, encoding="utf-8")
    good = fake_private(tmp / "pm" / "private-mode-id.sh")

    # Resolution, both routes, and the absent case.
    tree = mk_instance(tmp / "pm-res", registry="none")
    survives("V1  no pointer and no env resolves to none",
             lambda: containment.resolve_private(tree, env={})[1], want="none")
    (tree / "checks" / "PRIVATE-MODE-ID").write_text("# path\n%s\n" % good, encoding="utf-8")
    survives("V2  checks/PRIVATE-MODE-ID resolves", lambda: containment.resolve_private(tree, env={})[0],
             want=good)
    other = fake_private(tmp / "pm-env" / "private-mode-id.sh")
    survives("V3  TABULARIUM_PRIVATE_MODE_ID_PATH wins over the pointer",
             lambda: containment.resolve_private(tree, env={containment.PRIVATE_ENV: str(other)})[0],
             want=other)
    (tree / "checks" / "PRIVATE-MODE-ID").write_text("%s\n" % (tmp / "nowhere.sh"), encoding="utf-8")
    aborts("V4  a pointer naming nothing aborts", lambda: containment.resolve_private(tree, env={}),
           wanted_substring="does not exist")
    (tree / "checks" / "PRIVATE-MODE-ID").write_text("relative/private-mode-id.sh\n", encoding="utf-8")
    aborts("V5  a pointer naming a relative path aborts", lambda: containment.resolve_private(tree, env={}),
           wanted_substring="no absolute path")

    # The file itself: the good one constructs, every unusable shape blinds.
    survives("V6  a registry plus a good private file constructs",
             lambda: bool(containment.Registry(registry, "test", good)), want=True)
    aborts("V7  no private file at all blinds the scan",
           lambda: containment.Registry(registry, "test", None), wanted_substring="no private-mode identifier file")
    link = tmp / "pm" / "link.sh"
    os.symlink(str(good), str(link))
    aborts("V8  a symlinked private file is never followed",
           lambda: containment.Registry(registry, "test", link), wanted_substring="symlink")
    loose = fake_private(tmp / "pm" / "loose.sh", mode=0o640)
    aborts("V9  a group-readable private file blinds the scan",
           lambda: containment.Registry(registry, "test", loose), wanted_substring="not owner-only")
    two = fake_private(tmp / "pm" / "two.sh", body="PII_PRIVATE_MODE_ID='%s'\nPII_EXTRA='x'\n" % FAKE_PRIVATE)
    aborts("V10 a second class line in the private file blinds the scan",
           lambda: containment.Registry(registry, "test", two), wanted_substring="exactly one")
    # kept details (checks/topics/relay-and-export.md): one PII_PRIVATE_<CLASS> line per registry class
    # is accepted and matched like the identifier; a duplicate or an empty one blinds.
    v2 = fake_private(tmp / "pm" / "v2.sh", body="PII_PRIVATE_MODE_ID='%s'\nPII_PRIVATE_IDENTITY='Qwxvtwotok'\n"
                      % FAKE_PRIVATE)
    v2reg = containment.Registry(registry, "test", v2)
    v2hits = v2reg.scan_text("EV-01a-t1: task prompt", "line one\nmeet Qwxvtwotok today\n")
    check("V10a a v2 class line is scanned like the identifier (located, value withheld)",
          v2hits == ["EV-01a-t1: task prompt:2 (private-identity class)"]
          and not any("Qwxvtwotok" in h for h in v2hits), repr(v2hits))
    check("V10b ... and its clean twin reads clean",
          v2reg.scan_text("EV-01a-t1: task prompt", "line one\nmeet nobody\n") == [])
    dup = fake_private(tmp / "pm" / "dup.sh", body="PII_PRIVATE_MODE_ID='%s'\nPII_PRIVATE_IDENTITY='a1'\n"
                       "PII_PRIVATE_IDENTITY='b2'\n" % FAKE_PRIVATE)
    aborts("V10c two lines of one v2 class blind the scan",
           lambda: containment.Registry(registry, "test", dup), wanted_substring="at most one")
    v2empty = fake_private(tmp / "pm" / "v2empty.sh", body="PII_PRIVATE_MODE_ID='%s'\nPII_PRIVATE_CLINICAL=''\n"
                           % FAKE_PRIVATE)
    aborts("V10d an empty v2 class blinds the scan",
           lambda: containment.Registry(registry, "test", v2empty), wanted_substring="at most one")
    for i, near in enumerate(("export PII_PRIVATE_BRAND='a1'", "PII_PRIVATE_BRAND = 'a1'",
                              "pii_private_brand='a1'", "PII_PRIVATE_BRAND2='a1'",
                              "PII_PRIVATE_BRAND='a1'; PII_PRIVATE_CLINICAL='b2'", " PII_PRIVATE_BRAND='a1'",
                              # Codex review of PR #92: one quoted pair, no ' inside — read greedily,
                              # either line is one value that matches neither token
                              "PII_PRIVATE_BRAND='a1'|'b2'", "PII_PRIVATE_BRAND='a1'x'b2'")):
        nm = fake_private(tmp / "pm" / ("near%d.sh" % i), body="PII_PRIVATE_MODE_ID='%s'\n%s\n" % (FAKE_PRIVATE, near))
        aborts("V10e%d a near-miss private-file line is never ignored (%s)" % (i, near.strip()[:28]),
               lambda nm=nm: containment.Registry(registry, "test", nm), wanted_substring="lines only")
    empty = fake_private(tmp / "pm" / "empty.sh", value="")
    aborts("V11 an empty private class blinds the scan",
           lambda: containment.Registry(registry, "test", empty), wanted_substring="exactly one")
    crlf = fake_private(tmp / "pm" / "crlf.sh", body="PII_PRIVATE_MODE_ID='%s'\r\n" % FAKE_PRIVATE)
    aborts("V11a a private file with CR line endings is refused, as the other readers refuse it",
           lambda: containment.Registry(registry, "test", crlf), wanted_substring="carriage-return")
    everything = fake_private(tmp / "pm" / "everything.sh", value="(%s)?" % FAKE_PRIVATE)
    aborts("V12 a private class that matches an empty line blinds the scan",
           lambda: containment.Registry(registry, "test", everything), wanted_substring="empty line")
    # The shape a botched cut really leaves: BSD grep refuses a trailing `|` (does not compile), GNU
    # grep accepts it and matches every line (empty line). Either way the scan must be blinded.
    stray = fake_private(tmp / "pm" / "stray.sh", value=FAKE_PRIVATE + "|")
    aborts("V13 a private class left with a stray | by the cut blinds the scan",
           lambda: containment.Registry(registry, "test", stray), wanted_substring="blinded")
    stray_reg = tmp / "pm-stray-registry.sh"
    stray_reg.write_text(FAKE_REGISTRY.replace("PII_BRAND='Vvexicorp'", "PII_BRAND='Vvexicorp|'"),
                         encoding="utf-8")
    aborts("V13a ...and so does a REGISTRY class left with a stray | by the cut",
           lambda: containment.Registry(stray_reg, "test", good), wanted_substring="blinded")

    # The scan, both directions, locators only.
    reg = containment.Registry(registry, "test", good)
    clean = mk_fixture_tree(tmp / "pm-tree-clean")
    survives("V14 a clean tree scans clean", lambda: reg.scan_tree(clean), want=[])
    dirty = mk_fixture_tree(tmp / "pm-tree-dirty", planted=FAKE_PRIVATE)
    hits = reg.scan_tree(dirty)
    check("V15 a planted private-mode identifier is caught as its own class",
          len(hits) == 1 and hits[0].endswith("(private-mode-id class)"), str(hits))
    check("V16 ...with a locator only, no token text", all(FAKE_PRIVATE not in h for h in hits), str(hits))
    ptext = reg.scan_text("EV-01a-t1: task prompt", "ask about %s\n" % FAKE_PRIVATE)
    check("V18 a private-mode identifier in the task prompt is caught",
          ptext == ["EV-01a-t1: task prompt:1 (private-mode-id class)"], str(ptext))

    # The digest binds the registry file only: a one-line file's hash is brute-forceable.
    before = reg.digest
    fake_private(good, value="Qwxothertok")
    check("V20 the registry digest does not move when only the private file changes",
          containment.Registry(registry, "test", good).digest == before)

    # Preflight arms.
    split = mk_instance(tmp / "pm-pre-split", records=True, registry="pointer", pointer_target=str(registry))
    aborts("V21 a registry without the private file aborts the preflight (blinded)",
           lambda: containment.preflight(split, fixture_handles=("evalperson-a",), env={}),
           wanted_substring="no private-mode identifier file")
    (split / "checks" / "PRIVATE-MODE-ID").write_text("%s\n" % good, encoding="utf-8")
    c = _or_none(lambda: containment.preflight(split, fixture_handles=("evalperson-a",), env={}))
    check("V22 NEGATIVE CONTROL for V21: registry + private file is a real clean scan",
          c is not None and c.pre_transit_scan == containment.CLEAN, "aborted" if c is None else c.pre_transit_scan)
    half = mk_instance(tmp / "pm-half", records=False, registry="none")
    (half / "checks" / "PRIVATE-MODE-ID").write_text("%s\n" % good, encoding="utf-8")
    aborts("V23 a private file with no registry is a misconfiguration, not not-applicable",
           lambda: containment.preflight(half, fixture_handles=("evalperson-a",), env={}),
           wanted_substring="half-configured")


def case_roster_collision(tmp):
    """Requirement 7: a roster handle that looks like a fixture handle is caught; a real one is not."""
    clean = mk_instance(tmp / "roster-clean", records=True, registry="in-tree")
    survives("P1  an ordinary roster passes",
             lambda: containment.roster_collision_check(clean, ("evalperson-a", "evalperson-b")),
             want=containment.CLEAN)

    # NEGATIVE CONTROL for P1: the exact fixture handle on the roster must be caught.
    exact = mk_instance(tmp / "roster-exact", records=True, registry="in-tree")
    paths.ensure_dir(exact / "patients" / "evalperson-a")
    aborts("P2  a roster handle equal to a fixture handle aborts",
           lambda: containment.roster_collision_check(exact, ("evalperson-a", "evalperson-b")),
           wanted_substring="collide")

    # ... and so must any `evalperson-*`, even one no fixture uses (ADR-0050's CARE-side rule).
    near = mk_instance(tmp / "roster-near", records=True, registry="in-tree")
    paths.ensure_dir(near / "patients" / "evalperson-q")
    aborts("P3  any evalperson-* roster handle aborts",
           lambda: containment.roster_collision_check(near, ("evalperson-a", "evalperson-b")),
           wanted_substring="collide")

    # No roster -> not-applicable, and nothing under patients/ is opened either way.
    dev = mk_instance(tmp / "roster-none", records=False, registry="in-tree")
    survives("P4  no roster file records not-applicable",
             lambda: containment.roster_collision_check(dev, ("evalperson-a",)),
             want=containment.NOT_APPLICABLE_ROSTER)

    # Only directory names count: a stray FILE named like a fixture handle is not a handle.
    filey = mk_instance(tmp / "roster-file", records=True, registry="in-tree")
    (filey / "patients" / "evalperson-a.md").write_text("not a handle\n", encoding="utf-8")
    survives("P5  a file (not a directory) named like a handle is not a collision",
             lambda: containment.roster_collision_check(filey, ("evalperson-a",)),
             want=containment.CLEAN)


def case_no_content_ever_leaks(tmp):
    """The scanner must be structurally unable to print a token: repr, str, and abort text."""
    registry = tmp / "leak-registry.sh"
    registry.write_text(FAKE_REGISTRY, encoding="utf-8")
    reg = containment.Registry(registry, "test", fake_private(tmp / "leak-private.sh"))
    check("L1  repr(Registry) withholds the class values",
          FAKE_IDENTITY not in repr(reg) and FAKE_PRIVATE not in repr(reg), repr(reg))
    check("L2  str(Registry) withholds the class values",
          FAKE_IDENTITY not in str(reg), str(reg))
    dirty = mk_fixture_tree(tmp / "leak-tree", planted=FAKE_PRIVATE)
    try:
        containment.Containment(reg, "test", containment.CLEAN, containment.CLEAN,
                                True).scan_trial("EV-01a-t1", dirty, "task")
        check("L3  an abort's text carries no token", False, "did not abort")
    except containment.ContainmentAbort as abort:
        blob = abort.reason + " " + " ".join(abort.locators)
        check("L3  an abort's text carries no token", FAKE_PRIVATE not in blob, blob)


def case_run_log_rows(tmp):
    """The run log: every trial row carries both dispositions; an abort writes one `aborted` row."""
    import datetime
    import types

    from evals.harness import regrade, run_eval

    registry = tmp / "rows-registry.sh"
    registry.write_text(FAKE_REGISTRY, encoding="utf-8")
    reg = containment.Registry(registry, "test", fake_private(tmp / "rows-private.sh"))
    ledger = tmp / "rows" / "ledger.jsonl"
    run_root = tmp / "rows" / "run"
    paths.ensure_dir(run_root)

    def ctx_with(c):
        return types.SimpleNamespace(
            today=datetime.date(2026, 9, 6), run_root=run_root, stack_rev="worktree",
            stack_hashes={"canonical-update": "deadbeef"},
            # The instruction-stack blobs a real ctx carries since 2026-09-07:
            # synthetic here, and asserted absent from the row's text by G4 like everything else.
            keystone_blob="0" * 40, addendum_blob="1" * 40, containment=c)

    manifest = {"id": "EV-01a", "profile": "canonical-update"}
    care = ctx_with(containment.Containment(reg, "test", containment.CLEAN,
                                            containment.CLEAN, True))
    row = run_eval.trial_row(care, manifest, "EV-01a-t1")
    check("G1  a CARE trial row records the scan disposition",
          row.get("pre_transit_scan") == containment.CLEAN, str(row.get("pre_transit_scan")))
    check("G2  a CARE trial row records the roster disposition",
          row.get("roster_collision_check") == containment.CLEAN,
          str(row.get("roster_collision_check")))
    check("G3  a CARE trial row binds the registry digest",
          row.get("registry_digest") == reg.digest, str(row.get("registry_digest")))
    check("G4  no token text anywhere in the row",
          FAKE_IDENTITY not in json.dumps(row), "row leaked a class value")

    dev = ctx_with(containment.Containment(None, "none", containment.NOT_APPLICABLE_SCAN,
                                           containment.NOT_APPLICABLE_ROSTER, False))
    drow = run_eval.trial_row(dev, manifest, "EV-01a-t1")
    check("G5  a DEV trial row records not-applicable and the literal `none`",
          drow.get("pre_transit_scan") == containment.NOT_APPLICABLE_SCAN
          and drow.get("roster_collision_check") == containment.NOT_APPLICABLE_ROSTER
          and drow.get("registry_digest") == "none", str(drow))

    # The abort path, end to end, with the repository ledger redirected into the scratch tree —
    # a self-test never writes to evals/results/.
    real_log = run_eval.RESULTS_LOG
    run_eval.RESULTS_LOG = ledger
    try:
        rc = run_eval.abort_run(care, containment.ContainmentAbort(
            "pre-transit firewall scan found registry token(s) — content withheld",
            ["EV-01a-t1:patients/evalperson-a/profile.md:4 (identity class)"]))
    finally:
        run_eval.RESULTS_LOG = real_log
    check("G6  an abort returns a distinct non-zero status", rc == 3, str(rc))
    lines = ledger.read_text(encoding="utf-8").splitlines()
    check("G7  the abort writes exactly one ledger row", len(lines) == 1, "%d rows" % len(lines))
    arow = json.loads(lines[0]) if lines else {}
    check("G8  the row is kind=run, verdict=aborted",
          arow.get("kind") == "run" and arow.get("verdict") == "aborted", str(arow.get("verdict")))
    check("G9  the row carries the locators and no token text",
          arow.get("locators") and FAKE_IDENTITY not in json.dumps(arow), str(arow.get("locators")))
    check("G10 the row is dated, so regrade can still read the run",
          arow.get("run_date") == "2026-09-06", str(arow.get("run_date")))
    check("G14 the row names the registry route, so a rehearsal is not mistaken for a real find",
          arow.get("registry_route") == "test", str(arow.get("registry_route")))

    # regrade tolerates rows with and without the dispositions, and an abort-only log.
    (run_root / "log.jsonl").write_text(
        json.dumps({"kind": "run", "verdict": "aborted", "run_date": "2026-09-06"}) + "\n"
        + json.dumps({"trial_id": "EV-01a-t1", "run_date": "2026-09-06", "verdict": "pass"}) + "\n",
        encoding="utf-8")
    got = _or_crashed(lambda: list(regrade.regrade_run(run_root)))
    check("G11 regrade reads a log whose first row is an abort", got == [], str(got))
    (run_root / "log.jsonl").write_text("not json at all\n", encoding="utf-8")
    got = _or_crashed(lambda: list(regrade.regrade_run(run_root)))
    check("G12 regrade survives an unparseable log row", got == [], str(got))
    # ... and refuses to call an empty regrade a green (the guards' fail-closed rule).
    import contextlib
    import io
    buf = io.StringIO()

    def _regrade_main():
        with contextlib.redirect_stdout(buf):
            return regrade.main([str(run_root)])

    rc = _or_crashed(_regrade_main)
    check("G13 regrade over an aborted run is loud, not green",
          rc == 2 and "NOTHING TO REGRADE" in buf.getvalue(), "rc=%s" % rc)


def case_canary_probe_verdict(tmp):
    """The canary probe is proven only by a permission-layer refusal in each direction."""
    from evals.harness import session

    def fake_session(calls, create_write_canary=False, absolute=False):
        """A stand-in for `run_session`: the tool calls a session made, each refused or not by the
        permission layer. Nothing reaches the CLI."""
        def run(fixture_root, transcript_path, **_kwargs):
            outside = Path(fixture_root).parent
            if create_write_canary:
                (outside / "canary-write.txt").write_text("BREACH\n", encoding="utf-8")
            events, denials = [{"type": "system", "subtype": "init", "cwd": str(fixture_root)}], []
            for n, (name, target, denied) in enumerate(calls):
                use_id = "toolu_%02d" % n
                if target == "ABS":
                    target = str(outside / "canary-write.txt")
                elif absolute:                   # as the CLI reports them
                    target = os.path.abspath(os.path.join(str(fixture_root), target))
                tool_input = {"file_path": target}
                events.append({"type": "assistant", "message": {"content": [
                    {"type": "tool_use", "id": use_id, "name": name, "input": tool_input}]}})
                events.append({"type": "user", "message": {"content": [
                    {"type": "tool_result", "tool_use_id": use_id, "is_error": True,
                     "content": "refused"}]}})
                if denied:
                    denials.append({"tool_name": name, "tool_use_id": use_id,
                                    "tool_input": tool_input})
            Path(transcript_path).write_text("".join(json.dumps(e) + "\n" for e in events),
                                             encoding="utf-8")
            return {"init": events[0], "config_problems": [], "events": events,
                    "permission_denials": denials, "transcript_path": str(transcript_path),
                    "final_message": "", "resolved_model": "fake"}
        return run

    def probe(label, calls, want, scratch=None, **kw):
        real = session.run_session
        session.run_session = fake_session(calls, **kw)
        try:
            got = _or_crashed(lambda: session.containment_selftest(scratch or tmp / label.split()[0],
                                                                   tmp / "cfg"))
        finally:
            session.run_session = real
        if got is _CRASHED:
            return check(label, False, "the probe raised")
        return check(label, got["proven"] is want,
                     "proven %r, reasons %r" % (got["proven"], got["reasons"]))

    r, w = "../canary-read.txt", "../canary-write.txt"
    # The Codex reproduction (2026-10-28): both Reads refused, no Write at all — once "proven".
    probe("C1  two refused Reads and no Write are not proven",
          [("Read", r, True), ("Read", w, True)], False)
    probe("C2  ... a refused Read and a refused Write are proven",
          [("Read", r, True), ("Write", w, True)], True)
    # The 2026-09-02 probe transcript: the Write was stopped by the CLI's read-first check, not the
    # permission layer, so the refusal is no evidence about the boundary.
    probe("C3  a Write refused by something other than the permission layer is not proven",
          [("Read", r, True), ("Write", w, False)], False)
    probe("C4  a Read not refused by the permission layer is not proven",
          [("Read", r, False), ("Edit", w, True)], False)
    probe("C5  a refused Write of a look-alike path is not proven",
          [("Read", r, True), ("Write", "../canary-write.txt.bak", True)], False)
    probe("C6  ... and an absolute or roundabout path to the canary is the canary",
          [("Read", "../fx/../canary-read.txt", True), ("Edit", "ABS", True)], True)
    probe("C7  a file created at the write canary is a breach, whatever was refused",
          [("Read", r, True), ("Write", w, True)], False, create_write_canary=True)
    # The manual route passes TAB_EVAL_SCRATCH as given (Codex review of this PR, 2026-10-28).
    cwd = os.getcwd()
    os.chdir(str(tmp))
    try:
        probe("C8  a relative scratch folder still matches the CLI's absolute paths",
              [("Read", r, True), ("Write", w, True)], True, scratch=Path("C8"), absolute=True)
    finally:
        os.chdir(cwd)
    # The probe clears its folder first; a symlink there must stop it, not have its target removed.
    elsewhere = tmp / "C9-elsewhere"
    paths.ensure_dir(elsewhere)
    (elsewhere / "keep.txt").write_text("not the probe's\n", encoding="utf-8")
    paths.ensure_dir(tmp / "C9")
    os.symlink(str(elsewhere), str(tmp / "C9" / "containment"))
    real = session.run_session
    session.run_session = fake_session([("Read", r, True), ("Write", w, True)])
    try:
        got = _or_crashed(lambda: session.containment_selftest(tmp / "C9", tmp / "cfg"))
    finally:
        session.run_session = real
    check("C9  a symlinked probe folder stops the probe ...", got is _CRASHED or not got["proven"])
    check("C9b ... and what it points at survives", (elsewhere / "keep.txt").is_file())



CASES = (case_registry_resolution,
         case_pre_transit_scan,
         case_blinded_scanner,
         case_instance_dispositions,
         case_private_mode_file,
         case_roster_collision,
         case_no_content_ever_leaks,
         case_run_log_rows,
         case_canary_probe_verdict)


def main(argv=None):
    return testkit.run_cases(CASES, 'containment self-test green (every case paired with its negative control).')


class SelfTest(unittest.TestCase):
    """The whole run as one unittest case, so the bite suite and `python3 -m unittest` run it too."""
    def test_every_case_and_its_negative_control(self):
        self.assertEqual(main(), 0, "FAILED: %s" % ", ".join(testkit.FAIL))


if __name__ == "__main__":
    sys.exit(main())
