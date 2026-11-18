"""
The national ID numbers private mode knows (ADR-0062) — the Python reader of `id-schemes.tsv`.
STDLIB ONLY. Guard L10 reads a profile with this module (`python3 id_schemes.py PROFILE`, which prints
an outcome code and the person's shape, never a line of the profile) and searches with `grep -E`, so
the residue shapes stay plain POSIX extended regular expressions; a tab is written `\\t`.

A profile names a private-mode person's schemes on the line that carries the private-mode marker:
`⟨id-scheme KEY⟩`, or `⟨id-scheme KEY,KEY⟩` for a person with more than one number. The reserved key
`unlisted` names a number not on the list, which the operator covers by hand (ADR-0076): it has no
residue shape. Only exact tokens decide (ADR-0077): with no exact tag read, every row of the list is
searched. One structural rule reads the marker line for every tag (ADR-0079): each ⟨…⟩ token is read
by its head, the text up to its first space or colon; a known head (BRACKET_FORMS) must be exactly its
own form, and an unknown head, a token not in its exact form, or a bracket that does not close on the
line is refused. Words outside brackets carry no machine meaning and are never refused.
- in the Identity section, the exact opening `⟨id-scheme` on any other line is refused as misplaced;
- elsewhere (a change-log quote, a note) a tag is plain text.
A tag that is repeated, malformed or names an unknown key raises SchemeError. Messages are category only.
"""
import datetime
import json
import os
import re
import stat
import sys

TABLE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'id-schemes.tsv')
MARK = '⟨never-API⟩'
TAG_OPEN = '⟨id-scheme'
UNLISTED = 'unlisted'      # reserved: a number not on the list, covered by hand (ADR-0076, ADR-0077)
TAG_RE = re.compile(r'⟨id-scheme ([a-z0-9-]+(?:,[a-z0-9-]+)*)⟩')
EXACT_RE = re.compile(TAG_RE.pattern.encode('utf-8'))
KEY_RE = re.compile(r'[a-z0-9-]+')


class SchemeError(ValueError):
    """The table or a profile's tag cannot be read. The message names the category, never a value; `code`
    names it for guard L10."""
    def __init__(self, message, code='LIST', line=None):
        super().__init__(message)
        self.code = code
        self.line = line          # the profile line it is about, by number (never its text), when there is one


def load(path=TABLE):
    """key -> {'lang', 'shape', 'words'}, in the table's order (no exact tag searches every row: ADR-0077)."""
    try:
        with open(path, encoding='utf-8') as fh:
            lines = fh.read().splitlines()
    except (OSError, UnicodeDecodeError):
        raise SchemeError('the private-mode number list is missing or unreadable')
    table = {}
    for line in lines:
        if not line.strip() or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) != 4 or not all(p.strip() == p and p for p in parts):
            raise SchemeError('a row of the private-mode number list does not have four tab-separated fields')
        key, lang, shape, words = parts
        if not KEY_RE.fullmatch(key) or key in table or key == UNLISTED:
            raise SchemeError('the private-mode number list has a malformed or repeated key')
        try:
            compiled = re.compile(shape)
        except re.error:
            raise SchemeError('a residue shape in the private-mode number list does not compile')
        if compiled.search(''):
            raise SchemeError('a residue shape in the private-mode number list matches an empty line')
        table[key] = {'lang': lang, 'shape': shape, 'words': words}
    if not table:
        raise SchemeError('the private-mode number list has no rows')
    return table


# Every token the tools write or read on the marker line, by head, with its one exact form (ADR-0079).
# The withheld tokens are exactly those identity.py writes (its kept-details sign and placeholders; a test holds
# the two lists together). A confirm or consent tag may carry such a placeholder inside its text, since the
# identity tool swaps a kept value wherever it stands; nothing else nests.
WITHHELD_TOKENS = frozenset('⟨withheld:%s⟩' % k for k in (
    'details-kept', 'patient-name', 'date-of-birth', 'other-name', 'id-number', 'address', 'phone', 'email',
    'case-number', 'national-number'))
NESTS = ('confirm', 'consent')
BRACKET_FORMS = {
    'never-API': re.compile(r'⟨never-API⟩'),
    'id-scheme': TAG_RE,
    'withheld': re.compile('|'.join(re.escape(t) for t in sorted(WITHHELD_TOKENS))),
    'masking': re.compile(r'⟨masking:fuller⟩'),   # retired (ADR-0081): still read, so a leftover never reds
    'private-mode-off': re.compile(r'⟨private-mode-off⟩'),
    'confirm': re.compile(r'⟨confirm by [0-9]{4}-(0[1-9]|1[0-2]): [^⟨⟩]+⟩'),   # as checks/confirms.sh (selftest A49c)
    'not-an-id': re.compile(r'⟨not-an-id: verified [0-9]{4}-[0-9]{2}-[0-9]{2}⟩'),   # guard L10's waiver
    'consent': re.compile(r'⟨consent: [^⟨⟩]+⟩'),                         # the export's consent marker
}
HEAD_RE = re.compile(r'⟨([^ :⟨⟩]*)')
# The fixed part of each known tag, which a substitution must never touch (identity.py's swap): the whole token
# where it has no free text, and for a confirm or consent tag everything up to its colon and its closing ⟩. Only
# free text in a tag's body may take a placeholder (codex, 2026-11-15: a kept case number 2026/12 rewrote a
# confirm tag's own date, and the reader then refused the line).
FIXED_PARTS = re.compile(r'⟨never-API⟩|⟨private-mode-off⟩|⟨withheld:[a-z-]+⟩|⟨masking:fuller⟩|⟨id-scheme [^⟨⟩]*⟩'
                         r'|⟨not-an-id: verified [0-9]{4}-[0-9]{2}-[0-9]{2}⟩'
                         r'|⟨confirm by [0-9]{4}-[0-9]{2}:|⟨consent:|⟩')


def _bracket_error(lineno):
    return SchemeError('line %d of the profile, the private-mode line, has a ⟨ or ⟩ that does not open and close '
                       'one known tag on the line, or a tag that is not in its exact form; fix the line' % lineno,
                       'BRACKET', lineno)


def marker_tokens(line, lineno):
    """The ⟨…⟩ tokens of one marker line (text), each checked by its head; raises SchemeError naming the line by
    number when one is unknown, not exactly its form, or a bracket does not close (or open) on the line. Inside a
    confirm or consent tag only a withheld placeholder may stand, and the tag is checked with it read as a word."""
    out, i = [], 0
    while True:
        a, z = line.find('⟨', i), line.find('⟩', i)
        if a < 0 and z < 0:
            return out
        if a < 0 or z < a:
            raise _bracket_error(lineno)
        head = HEAD_RE.match(line, a).group(1)
        k, flat = a + 1, '⟨'
        while True:                              # to this token's own ⟩, past any placeholder nested in it
            b, nxt = line.find('⟩', k), line.find('⟨', k)
            if b < 0:
                raise _bracket_error(lineno)
            if 0 <= nxt < b:
                inner_end = line.find('⟩', nxt)
                if head not in NESTS or line[nxt:inner_end + 1] not in WITHHELD_TOKENS:
                    raise _bracket_error(lineno)
                flat += line[k:nxt] + 'withheld'
                k = inner_end + 1
                continue
            flat += line[k:b + 1]
            break
        tok = line[a:b + 1]
        form = BRACKET_FORMS.get(head)
        if form is None or not form.fullmatch(flat):
            if head == 'id-scheme':
                raise SchemeError('line %d of the profile: the private-mode number tag is malformed; the form is '
                                  '⟨id-scheme KEY⟩ or ⟨id-scheme KEY,KEY⟩' % lineno, 'MALFORMED', lineno)
            raise _bracket_error(lineno)
        out.append(tok)
        i = b + 1
H2_RE = re.compile(rb'^##[ \t]+(.*?)[ \t]*$')


def _identity_heading(title):
    title = title.lower()
    return title == b'identity' or title.startswith(b'identity &')


def profile_schemes(profile_text, table):
    """What to search: the keys the exact tag names (`tag_keys`), or every row of the list when no tag is
    read, never fewer. Pass the file's bytes (str is encoded back)."""
    return tag_keys(profile_text, table) or list(table)


def tag_keys(profile_text, table):
    """The scheme keys a marked profile's exact tag names, in tag order, `unlisted` included; [] when no tag
    is read. A step that acts on one named number (reading it from a page) uses this, never the default."""
    mark, off, opening = MARK.encode('utf-8'), OFF.encode('utf-8'), TAG_OPEN.encode('utf-8')
    tagged, misplaced, in_identity = [], None, False
    data = profile_text if isinstance(profile_text, bytes) else profile_text.encode('utf-8', 'surrogateescape')
    for n, line in enumerate(data.split(b'\n'), 1):
        if line.endswith(b'\r'):
            line = line[:-1]
        heading = H2_RE.match(line)
        if heading:
            in_identity = _identity_heading(heading.group(1))
        if mark in line or off in line:      # the off line keeps the number tag (ADR-0081: identity.py off)
            tagged += [(t, n) for t in marker_tokens(line.decode('utf-8', 'surrogateescape'), n) if t.startswith(TAG_OPEN + ' ')]
        elif in_identity and opening in line and misplaced is None:
            misplaced = n
    if misplaced is not None:
        raise SchemeError('line %d of the profile: the private-mode number tag is in the Identity section but not on '
                          'the line carrying the private-mode marker; move it onto that line and describe it in words '
                          'elsewhere' % misplaced, 'MISPLACED', misplaced)
    if not tagged:
        return []
    if len(tagged) != 1:
        n = tagged[1][1]
        raise SchemeError('line %d of the profile: the private-mode number tag appears more than once on the '
                          'private-mode line; keep one' % n, 'REPEATED', n)
    m, n = TAG_RE.fullmatch(tagged[0][0]), tagged[0][1]
    keys = []
    for key in m.group(1).split(','):
        if key not in table and key != UNLISTED:
            raise SchemeError('line %d of the profile: the private-mode number tag names a scheme the number list does '
                              'not know; choose the intended key from the number list; if the number is not on it, '
                              'use the key unlisted, name its issuing country in words, and cover it by hand '
                              'before scanning' % n, 'UNKNOWN', n)
        if key not in keys:
            keys.append(key)
    return keys


# ADR-0081: switching off puts this exact token in the marker's place (identity.py off).
OFF = '⟨private-mode-off⟩'


def switched_off(profile_text):
    """Does the profile carry the exact off token and no marker? Exact tokens only; a damaged token is not off.
    The profile alone: whether private mode is off for a person is private_state's answer."""
    data = profile_text if isinstance(profile_text, bytes) else profile_text.encode('utf-8', 'surrogateescape')
    return OFF.encode('utf-8') in data and MARK.encode('utf-8') not in data


# ADR-0081: whether private mode is on for one person. The one rule the board's locators, the read guard,
# original_view, identity.py status, setup's removal and the masking pipeline all read.
IDENTITY_NAME = '.never-api-identity.json'     # the identity file in the person's folder (identity.py writes it)
IDENTITY_MAX_BYTES = 64 * 1024
_DAY_RE = re.compile(r'[0-9]{4}-[0-9]{2}-[0-9]{2}')


class UnsafeFile(ValueError):
    """A file read_regular will not read: `kind` 'open' (a link, or it cannot be opened) or 'shape' (not a regular
    file of a sane size)."""
    def __init__(self, kind):
        super().__init__(kind)
        self.kind = kind


def read_regular(path, limit=IDENTITY_MAX_BYTES):
    """The bytes of a regular file of at most `limit` bytes, or None when there is none. Never follows a link;
    anything else raises UnsafeFile. identity.load reads the identity file through this too."""
    try:
        fd = os.open(path, os.O_RDONLY | getattr(os, 'O_NOFOLLOW', 0) | getattr(os, 'O_NONBLOCK', 0))
    except FileNotFoundError:
        return None
    except OSError:
        raise UnsafeFile('open')
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_size > limit:
            raise UnsafeFile('shape')
        raw = b''
        while len(raw) <= limit:
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            raw += chunk
    finally:
        os.close(fd)
    if len(raw) > limit:
        raise UnsafeFile('shape')
    return raw


def real_day(text):
    """The date when `text` is a real calendar day written YYYY-MM-DD, else None."""
    if not isinstance(text, str) or not _DAY_RE.fullmatch(text):
        return None
    try:
        return datetime.date.fromisoformat(text)
    except ValueError:
        return None


def private_state(person_dir, profile=None):
    """'on', 'off' or 'none' for one person's folder. On: the profile carries the marker, or the identity file
    is there and no switch-off is recorded. Off (identity.py off): the exact off token, no marker, and a real
    calendar day in the identity file's `off` field. None: neither marker nor identity file. Pass the profile's
    bytes when already read. Anything unreadable beside an identity file, or an unreadable profile, is on."""
    if profile is None:
        try:
            with open(os.path.join(person_dir, 'profile.md'), 'rb') as fh:
                profile = fh.read()
        except (FileNotFoundError, NotADirectoryError):
            profile = b''
        except (OSError, ValueError):
            return 'on'
    data = profile if isinstance(profile, bytes) else profile.encode('utf-8', 'surrogateescape')
    if MARK.encode('utf-8') in data:
        return 'on'
    path = os.path.join(person_dir, IDENTITY_NAME)
    try:
        if not os.path.lexists(path):
            return 'none'
    except (OSError, ValueError):
        return 'on'
    if OFF.encode('utf-8') not in data:
        return 'on'
    try:
        raw = read_regular(path)                 # a link or an odd file is never read: on
        record = json.loads(raw.decode('utf-8')) if raw is not None else None
    except (OSError, ValueError):
        return 'on'
    return 'off' if isinstance(record, dict) and real_day(record.get('off')) else 'on'


def residue_re(keys, table):
    """One pattern matching any of these schemes' residue shapes (`unlisted` has none); one that never
    matches for none."""
    keys = [k for k in keys if k != UNLISTED]
    if not keys:
        return re.compile(r'(?!)')
    return re.compile('|'.join('(?:%s)' % table[k]['shape'] for k in keys))


def board_shape(keys, table):
    """The union of these schemes' shapes as grep -E reads it, each `\\t` a real tab."""
    return '|'.join('(%s)' % table[k]['shape'] for k in keys if k != UNLISTED).replace('\\t', '\t')


def main(argv):
    """`id_schemes.py --state PERSON_FOLDER` prints `on`, `off` or `none` (private_state), nothing else.
    Guard L10's reader: `id_schemes.py PROFILE` prints `TAG KEY[,KEY]` and `SHAPE <the union shape>`,
    `NOTLISTED` (a tag of `unlisted` alone: no shape), or the code of the refusal — never a line or a value of the profile. An unreadable
    profile exits 1 with nothing printed."""
    if len(argv) == 3 and argv[1] == '--state':
        print(private_state(argv[2]))
        return 0
    try:
        with open(argv[1], 'rb') as fh:
            data = fh.read()
    except (OSError, IndexError):
        return 1
    try:
        table = load()
        keys = profile_schemes(data, table)
    except SchemeError as e:
        print(e.code if e.line is None else '%s %d' % (e.code, e.line))     # a line number, never its text
        return 0
    shape = board_shape(keys, table)
    out = 'TAG %s\nSHAPE %s\n' % (','.join(keys), shape) if shape else 'NOTLISTED\n'
    sys.stdout.buffer.write(out.encode('utf-8'))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
