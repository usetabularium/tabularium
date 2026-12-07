#!/usr/bin/env python3
"""Deterministic inventory for a person's first ledger (ADR-0037, Option B): the record builder and
helpers `init` and the append writer use. No LLM inference, no clinical-content reads, NO source-byte
changes. Legacy evidence defaults to `legacy-folder-only`.

stdout is aggregate/category only — never a patient handle, path, hash, person id, or count that
would fingerprint a family."""
import datetime
import fcntl
import os
import secrets
import stat
import unicodedata

from . import schema
from .fsverify import (_read_person_id_state, _sha256_file, _BOILERPLATE,
                       _OCR_SUFFIX, _is_cruft_name)


class MigrationStop(Exception):
    """A stop condition (ADR-0037 / HO-10): an ambiguous derivative, an existing manifest to
    overwrite, a byte-integrity failure, or anything that would invent certainty. Category only."""


def _walk_stop(err):
    """os.walk onerror hook: an unlistable directory under med/sources must STOP the inventory, not
    silently shrink the inventory (os.walk's default swallows the error; 2026-08-23 audit)."""
    raise MigrationStop('unreadable directory under med/sources (fail closed)')


def _today():
    return datetime.date.today().isoformat()


def _acquired_date_from_name(name):
    """L6 source names lead with YYYY-MM-DD. Use that as the (provisional) acquisition date; None if
    the name is not L6-dated."""
    if len(name) >= 10 and name[4] == '-' and name[7] == '-' and name[:4].isdigit() \
            and name[5:7].isdigit() and name[8:10].isdigit():
        try:
            datetime.date(int(name[:4]), int(name[5:7]), int(name[8:10]))
            return name[:10]
        except ValueError:
            return None
    return None


def _patient_source_files(sources_dir):
    """(primary, ocr) lists of (abspath, name, rel_from_patient_root). Excludes boilerplate/hidden.
    Rejects symlinks and non-regular files by raising MigrationStop (migration never records through
    a symlink or opens a FIFO/device/socket while hashing)."""
    pdir = os.path.dirname(os.path.dirname(sources_dir))
    med = os.path.dirname(sources_dir)
    profile = os.path.join(pdir, 'profile.md')
    if any(os.path.islink(p) for p in (pdir, med, sources_dir, profile)):
        raise MigrationStop('symlinked patient/profile/med/sources path')
    if not (os.path.isdir(pdir) and os.path.isdir(med) and os.path.isdir(sources_dir)):
        raise MigrationStop('patient/med/sources path is not a directory')
    if not os.path.isfile(profile):
        raise MigrationStop('profile.md is missing or is not a regular file')
    primary, ocr = [], []
    for dirpath, dirnames, filenames in os.walk(sources_dir, onerror=_walk_stop):
        for dn in dirnames:
            if os.path.islink(os.path.join(dirpath, dn)):
                raise MigrationStop('symlinked directory under med/sources')
        for fn in filenames:
            full = os.path.join(dirpath, fn)
            try:
                mode = os.lstat(full).st_mode
            except OSError:
                raise MigrationStop('source file type could not be inspected')
            if stat.S_ISLNK(mode):
                raise MigrationStop('symlinked source file')
            if not stat.S_ISREG(mode):
                raise MigrationStop('non-regular source file')
            if _is_cruft_name(fn):
                continue
            rel = 'med/sources/' + os.path.relpath(full, sources_dir).replace(os.sep, '/')
            if rel == 'med/sources/' + fn and fn in _BOILERPLATE:
                continue
            (ocr if fn.endswith(_OCR_SUFFIX) else primary).append((full, fn, rel))
    return primary, ocr


def _evidence_inventory(sources_dir):
    """Sorted list of (NFC relpath, sha256) over primary + ocr evidence. Content-only integrity
    basis (ADR-0037 migration integrity = sorted relpath+sha256)."""
    primary, ocr = _patient_source_files(sources_dir)
    inv = []
    for full, name, rel in primary + ocr:
        inv.append((unicodedata.normalize('NFC', rel), _sha256_file(full)))
    return sorted(inv)


def build_records(root, handle, person_id, today=None):
    """Build the legacy-folder-only manifest records for a patient (pure of writes; caller persists).
    Binds each `.ocr.md` 1:1 to the primary source sharing its stem; a derivative with no unambiguous
    single primary -> MigrationStop (never invent a parent)."""
    today = today or _today()
    sources_dir = os.path.join(root, 'patients', handle, 'med', 'sources')
    primary, ocr = _patient_source_files(sources_dir)
    # record NFC relpaths (the on-disk name may be NFD on macOS; `full` stays the real path for
    # hashing). The verifier NFC-normalizes on-disk names to match — no on-disk rename needed.
    primary = [(full, name, unicodedata.normalize('NFC', rel)) for full, name, rel in primary]
    ocr = [(full, name, unicodedata.normalize('NFC', rel)) for full, name, rel in ocr]

    # index primary by stem (name without final extension) within its directory-relative key
    prim_by_stem = {}
    for full, name, rel in primary:
        stem = os.path.splitext(rel)[0]  # rel without final ext; unique per file
        prim_by_stem.setdefault(stem, []).append((full, name, rel))
    # bind ocr derivatives
    derivs_for = {}  # primary rel -> [ {derivative_relpath, derivative_sha256} ]
    for full, name, rel in ocr:
        stem = rel[:-len(_OCR_SUFFIX)]  # strip '.ocr.md'
        matches = prim_by_stem.get(stem)
        if not matches or len(matches) != 1:
            raise MigrationStop('ambiguous or orphan .ocr.md derivative')
        prel = matches[0][2]
        derivs_for.setdefault(prel, []).append(
            {'derivative_relpath': rel, 'derivative_sha256': _sha256_file(full)})

    records = []
    used_ids = set()
    for full, name, rel in sorted(primary, key=lambda t: t[2]):
        rid = secrets.token_hex(8)
        while rid in used_ids:
            rid = secrets.token_hex(8)
        used_ids.add(rid)
        acquired = _acquired_date_from_name(name) or today
        # nominal capture_method for legacy metadata: a text source (a transcription filed as the
        # source-of-record when the original was lost) is 'transcript'; everything else 'scan'.
        capture = 'transcript' if name.lower().endswith(('.md', '.txt')) else 'scan'
        records.append({
            'schema_version': schema.SCHEMA_VERSION, 'record_id': rid, 'person_record_id': person_id,
            'source_relpath': rel, 'sha256': _sha256_file(full), 'acquired_date': acquired,
            'capture_method': capture, 'identity_status': 'legacy-folder-only',
            'identity_reviewer': 'intake-pipeline',
            'identity_source': 'legacy migration ' + today + ' — folder position only, unverified',
            'review_date': today, 'derivatives': derivs_for.get(rel, []),
            'supersedes': '', 'supersede_reason': '', 'supersede_date': ''})
    return records


def _fsync_dir(path):
    """Durably persist a directory's entries so a rename INTO it is ordered. Used to ORDER the two-file
    commit: `os.replace` makes each rename atomic for its target but does NOT order the two directory-
    entry updates across a crash on a filesystem that doesn't order metadata implicitly (macOS/APFS — a
    first-class substrate). An unordered crash could persist the checkpoint rename before the manifest
    rename → OLD manifest + NEW checkpoint = the unrecoverable checkpoint-ahead wedge (ADR-0037 §11.1).

    On macOS `os.fsync` (fsync(2)) does NOT flush the drive's volatile cache to stable media — only
    F_FULLFSYNC does — so under POWER LOSS (not just a process crash) plain fsync would not guarantee the
    manifest rename reached the platter before the checkpoint rename. Prefer F_FULLFSYNC where present
    (macOS), fall back to fsync (Linux, where fsync reaches stable media and the journal orders metadata).
    (Distinct from losing an append, which is benign: this barrier orders the two renames, so the
    crash/power-loss window stays forward-recoverable.)"""
    fd = os.open(path, os.O_RDONLY)
    try:
        if hasattr(fcntl, 'F_FULLFSYNC'):
            try:
                fcntl.fcntl(fd, fcntl.F_FULLFSYNC)  # true barrier to stable media on macOS
                return
            except OSError:
                pass  # unsupported on this fd/fs → fall back to fsync
        os.fsync(fd)
    except OSError:
        pass  # directory fsync unsupported on some filesystems; best-effort ordering barrier
    finally:
        os.close(fd)


def _is_pristine_initial_manifest(manifest_path):
    """True iff the manifest is exactly what a first ledger write produces: parseable, non-empty, and
    every record is `legacy-folder-only` with no supersession (`supersedes == ''`). Anything else — an
    operator-confirmed record, or any rename/rehash/confirm/wrong-owner supersession row — is later
    work that deleting the ledger would silently destroy, so it must be surfaced, never deleted."""
    try:
        with open(manifest_path, 'rb') as f:
            records = schema.parse_manifest_bytes(f.read())
    except (OSError, schema.ManifestError):
        return False
    if not records:
        return False
    # Full per-row schema validation, not just the two pristine fields: a pristine-SHAPED row with a
    # malformed field (e.g. `"derivatives": null`) would otherwise reach _recorded_inventory and die
    # with a raw TypeError instead of the fail-closed surfaced skip (merge red-team 2026-07-19).
    if any(schema.validate_record(r) for r in records):
        return False
    return all(r.get('identity_status') == 'legacy-folder-only' and r.get('supersedes', '') == ''
               for r in records)


def _recorded_inventory(manifest_path):
    """The manifest's own recorded evidence inventory — sorted (relpath, sha256) over every record's
    primary + derivatives — or None if unreadable. Comparison basis against `_evidence_inventory`:
    rebuilding a checkpointless ledger is safe ONLY when the two agree byte-for-byte (then the rebuild
    is deterministic and can only discard an L13-unchecked metadata hand-edit). Any disagreement — a
    recorded source missing on disk, drifted bytes, an extra file — is an L13-CHECKED signal the
    recorded ledger is carrying; rebuilding would silently re-bless it (drop the missing record /
    adopt the drifted hash), erasing the exact RED the checkpoint-lost restore scenario most needs.
    Surface those instead."""
    try:
        with open(manifest_path, 'rb') as f:
            records = schema.parse_manifest_bytes(f.read())
    except (OSError, schema.ManifestError):
        return None
    inv = []
    for r in records:
        inv.append((unicodedata.normalize('NFC', r.get('source_relpath', '')), r.get('sha256', '')))
        for d in r.get('derivatives', []):
            inv.append((unicodedata.normalize('NFC', d.get('derivative_relpath', '')),
                        d.get('derivative_sha256', '')))
    return sorted(inv)


def _write_person_id(root, handle, person_id):
    """Insert the canonical Person record ID into profile.md -> Identity if absent (first-ledger output;
    local-only, never staged). Idempotent: refuses to add a second one. Inserts right after the first
    `## Identity` header so it lands in the Identity section (not under Change log); creates that
    section before the first H2 when an older profile lacks it."""
    profile = os.path.join(root, 'patients', handle, 'profile.md')
    ids, misplaced = _read_person_id_state(profile)
    if len(ids) == 1 and not misplaced:
        return
    if ids or misplaced:
        raise MigrationStop('profile person record id field is ambiguous or misplaced')
    line = ('- **Person record ID (local-only integrity key — never prints, never ships; ADR-0037):** '
            '`%s`\n' % person_id)
    with open(profile, encoding='utf-8') as f:
        lines = f.readlines()
    idx = None
    for i, ln in enumerate(lines):
        if ln.lstrip().startswith('## Identity'):
            idx = i + 1
            break
    if idx is None:
        # Older profiles did not have an Identity section. Create it before the first H2 instead of
        # appending the field under Change log, which is structurally misleading.
        idx = next((i for i, ln in enumerate(lines) if ln.startswith('## ')), len(lines))
        lines[idx:idx] = ['## Identity\n', line, '\n']
    else:
        lines.insert(idx, line)
    tmp = profile + '.tmp-%s' % secrets.token_hex(4)
    with open(tmp, 'w', encoding='utf-8') as f:
        f.writelines(lines)
    os.replace(tmp, profile)
