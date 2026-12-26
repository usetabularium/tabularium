#!/usr/bin/env bash
# Rebuild the pinned render virtualenv (.venv-render) for render_handout.py from the tracked,
# shipped requirements-render.txt — one command, on macOS OR Linux (ADR-0039 §7 / A2).
#
# The pin (requirements-render.txt) is a full transitive freeze captured on Darwin;
# it reproduces the SAME package versions on Linux (only the compiled wheels differ). weasyprint also
# needs native libraries that pip does NOT install — this script prints the platform's install line
# and fails closed with a clear message if the import check can't pass.
#
# Usage:   _templates/handout-assets/rebuild-render-env.sh [--force]
#   --force   rebuild even if the existing venv imports cleanly at the pinned versions (default: skip = idempotent)
# Env:     VENV_DIR   override the venv path (default <repo>/.venv-render)
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"                       # _templates/handout-assets → repo root
REQ="$HERE/requirements-render.txt"
VENV="${VENV_DIR:-$ROOT/.venv-render}"
while [ "${VENV%/}" != "$VENV" ]; do VENV="${VENV%/}"; done   # with a trailing slash, "$VENV.new" would lie inside $VENV
PY="${PYTHON:-python3}"
FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1

native_hint() {
  case "$(uname -s)" in
    Linux)  echo "  Debian/Ubuntu:  sudo apt-get install -y libpango-1.0-0 libpangocairo-1.0-0 \\";
            echo "                    libcairo2 libgdk-pixbuf-2.0-0 libffi-dev libglib2.0-0 poppler-utils" ;;
    Darwin) echo "  macOS (brew):   brew install pango cairo gdk-pixbuf glib poppler" ;;
    *)      echo "  (unknown platform — install pango, cairo, gdk-pixbuf, glib, and poppler for your OS)" ;;
  esac
}

verify() { "$1" -c 'import markdown, weasyprint, fontTools, pypdf' >/dev/null 2>&1; }
# Every pinned package is installed at its pinned version: the renderer may need what a newer pin brought.
at_pin() { "$1" - "$REQ" >/dev/null 2>&1 <<'PY'
import sys
from importlib.metadata import version
for line in open(sys.argv[1], encoding="utf-8"):
    if not line.startswith("#") and "==" in line:
        name, want = line.strip().split("==")
        if version(name) != want:
            sys.exit(1)
PY
}

if [ ! -f "$REQ" ]; then
  echo "FATAL: pin not found: $REQ" >&2; exit 2
fi

# Defense-in-depth for the rm -rf below: refuse to manage a path that doesn't look like a venv, so a
# fat-fingered VENV_DIR (e.g. "/", "$HOME") can never become an rm -rf target.
case "$(basename "$VENV")" in
  *venv*) : ;;
  *) echo "FATAL: refusing to manage '$VENV' — its basename must contain 'venv' (rm -rf safety guard)." >&2
     exit 2 ;;
esac

# Idempotent: a venv that imports cleanly at the pinned versions is left alone unless --force.
if [ "$FORCE" -eq 0 ] && [ -x "$VENV/bin/python" ] && verify "$VENV/bin/python" && at_pin "$VENV/bin/python"; then
  echo "render env already good: $VENV  (--force to rebuild)"; exit 0
fi

# Stage-then-swap (the same temp → verify → promote discipline render_handout.py uses for a PDF):
# build into a sibling .new, verify it imports, and replace the live venv ONLY once the new one is
# known good. A failed or offline rebuild then leaves the previously-working venv untouched instead
# of stranding the render pipeline — exactly the constrained moment (ADR-0039 A2) this script is for.
NEW="$VENV.new"
# A rebuild that stopped inside the swap below left the old environment in here: take it back first.
if [ ! -e "$VENV" ] && [ -e "$NEW/.old" ]; then mv "$NEW/.old" "$VENV"; fi
# Any exit before the promote below (set -e included: a venv or pip step that fails offline) removes the
# staged venv, so a failed rebuild leaves nothing untracked behind.
trap 'rm -rf "$NEW"' EXIT
echo "rebuilding render env: $VENV"
echo "  pin:    $REQ"
echo "  python: $("$PY" --version 2>&1)"
rm -rf "$NEW"
"$PY" -m venv "$NEW"
"$NEW/bin/pip" install --quiet --upgrade pip
if ! "$NEW/bin/pip" install --quiet -r "$REQ"; then
  echo "FATAL: pip install failed (offline? or the pin's wheels don't match this interpreter)." >&2
  echo "The freeze targets Python 3.15 — a very different interpreter may need a deliberate re-pin." >&2
  echo "The previous $VENV (if any) is untouched." >&2
  rm -rf "$NEW"; exit 3
fi
if ! verify "$NEW/bin/python"; then
  echo "FATAL: packages installed but weasyprint won't import — a native library is missing." >&2
  echo "Install the platform prerequisites, then re-run:" >&2
  native_hint >&2
  echo "The previous $VENV (if any) is untouched." >&2
  rm -rf "$NEW"; exit 4
fi
# The staged venv's launchers (pip, weasyprint, …) and activate scripts carry the staging path, which the
# promote below renames away: point them at the live path first. Only bin/ is rewritten: pyvenv.cfg also
# names the base interpreter, which never moves.
"$NEW/bin/python" - "$NEW" "$VENV" <<'PY'
import os, pathlib, sys
staged, live = (os.path.abspath(p).encode() for p in sys.argv[1:3])
for path in pathlib.Path(os.fsdecode(staged), "bin").iterdir():
    if path.is_file() and not path.is_symlink():
        data = path.read_bytes()
        if staged in data:
            path.write_bytes(data.replace(staged, live))  # the same file, so it keeps its mode
PY
# Promote: the staged venv is verified good — swap it in for the old one. The old one moves inside it and is
# deleted last, so a stop or a file that will not delete never costs both.
trap - EXIT
if [ -e "$VENV" ] || [ -L "$VENV" ]; then mv "$VENV" "$NEW/.old" || { rm -rf "$NEW"; exit 5; }; fi
mv "$NEW" "$VENV"
rm -rf "$VENV/.old" || true
echo "OK: $VENV — markdown / weasyprint / fontTools / pypdf import cleanly."
echo "Note: build-QA also needs poppler (pdftotext/pdftoppm) on PATH. If a real render errors on a"
echo "missing native lib (pango/cairo/glib/gdk-pixbuf), install it for your platform:"
native_hint
