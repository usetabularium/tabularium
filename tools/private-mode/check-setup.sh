#!/usr/bin/env bash
# tools/private-mode/check-setup.sh — is this machine ready for private mode? Read-only.
#
# Private mode masks the designated identifier on each page on this machine, before any AI pass
# (tools/private-mode/README.md), so it needs a few local tools. This names each one that is missing
# with the Homebrew command that installs it. It installs nothing, changes nothing and reads no record.
# Tabularium supports macOS only: on any other system it says so and still names what is missing,
# without install commands, with the same exit codes (CI runs it on Linux through the installer).
#
# Usage:  bash tools/private-mode/check-setup.sh [--summary]
#         --summary prints the last line only; checks/install-instance.sh runs it that way.
# Exit:   0 = everything private mode needs in this release is here · 1 = something is missing ·
#         64 = bad usage.
#
# Needed now: Python 3.9 or newer that runs (macOS ships a placeholder that only offers to install
# Apple's command line tools); poppler's pdftoppm; tesseract with its orientation data (osd) and
# English (eng); ImageMagick (magick, or convert + identify).
# Polish (pol) is needed too: masking re-reads around each code in Polish on every page, as measured.
# Reported, not needed: the language data of each other scheme in the private-mode number list
# (id-schemes.tsv beside this script). Only the person whose number needs one needs it, and
# redact_ids.py names a missing one when it starts, so a machine is never told to install them all.
# Needed too, since private mode is one level (ADR-0081; tools/private-mode/topics/masking.md): Ollama with one of
# the two models masking was measured with, qwen3.5:9b or qwen3.5:9b-q4_K_M (checked by reading each one's manifest
# by name, never by listing the models; the install line names the second, by its exact tag), zbar, and Pillow for a Python 3.10 or newer at the version the rounds measured
# (fuller_masking.PILLOW_VERSION, read from the module, its one home). Whether Ollama is running is reported,
# not counted, and only without --summary: the installer never calls Ollama.
#
# Portable: bash 3.2 / BSD userland; bite-tested in checks/selftest.sh.
set -uo pipefail

usage(){ echo "usage: bash tools/private-mode/check-setup.sh [--summary]" >&2; exit 64; }
SUMMARY=0
[ "$#" -le 1 ] || usage
case "${1:-}" in
  '') ;;
  --summary) SUMMARY=1 ;;
  *) usage ;;
esac

OS="$(uname -s 2>/dev/null)"
# the two models masking was measured with, in preflight's order, each with its manifest's sha256
# (fuller_masking.MODELS); the bites stand in their own manifests' hashes; masking's own preflight checks the real
# pins before any page
QWEN_A="qwen3.5:9b";        TESTED_QWEN="${PMS_TEST_QWEN:-6488c96fa5faab64bb65cbd30d4289e20e6130ef535a93ef9a49f42eda893ea7}"
QWEN_B="qwen3.5:9b-q4_K_M"; TESTED_QWEN_Q4="${PMS_TEST_QWEN_Q4:-7dd7bb310c1f18ad132c7fd72e73d4f6cff2e916c596a818701d2a1269037c7f}"
QWEN_SIZE="about 6.6 GB"

# Tabularium supports macOS only: there, a command prints as given; on any other system it prints
# nothing, so a missing tool is still named, without an install command.
mac(){ [ "$OS" != Darwin ] || printf '%s' "$1"; }
how(){ mac "brew install $1"; }   # $1 = Homebrew formula(s)

report=""; missing=""; uses_brew=0
row(){ report="$report$(printf '  %-8s %s' "$1" "$2")
"; }
need(){ # $1 = what is missing, as the last line names it · $2 = install command (none off macOS) · $3 = detail (optional)
  row MISSING "$1${3:+ ($3)}${2:+ — install: $2}"
  missing="${missing:+$missing, }$1"
  case "$2" in "brew "*) uses_brew=1 ;; esac
}
[ "$OS" = Darwin ] || row NOTE "Tabularium supports macOS only; this system (${OS:-unknown}) gets no install commands"

# Python: run it, never just find it — on a Mac without Apple's command line tools, /usr/bin/python3
# is a placeholder that only opens Apple's install prompt and fails. Every instance needs Python (the
# installer and the guards run it), so the last line says so when it is missing.
PY="Python 3.9 or newer"; py_missing=0
py_fix="$(mac "xcode-select --install")"; py_old="$(how python)"
if ! command -v python3 >/dev/null 2>&1; then
  need "$PY" "$py_fix"; py_missing=1
else
  pv="$(python3 -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null)" || pv=""
  case "$pv" in
    [0-2].*|3.[0-8].*) need "$PY" "$py_old" "this one is $pv"; py_missing=1 ;;
    [0-9]*.[0-9]*.[0-9]*) row ok "Python $pv" ;;
    *) need "$PY" "$py_fix" "python3 is on PATH but does not run; on a Mac, Apple's command line tools are missing"
       py_missing=1 ;;
  esac
fi

if command -v pdftoppm >/dev/null 2>&1; then row ok "poppler (pdftoppm)"
else need "poppler" "$(how poppler)"; fi

# The language data each scheme's pages are read with: the second field of every row of the number
# list, one or more codes joined with +. A list that cannot be read is named like a missing tool.
case "$0" in */*) SCHEME_LIST="${0%/*}/id-schemes.tsv" ;; *) SCHEME_LIST="id-schemes.tsv" ;; esac   # no dirname: the bites run on a bare PATH
SCHEME_LANGS=""
if [ -f "$SCHEME_LIST" ] && [ -r "$SCHEME_LIST" ]; then
  for l in $(awk -F'\t' '!/^#/ && NF == 4 { gsub(/\+/, " ", $2); print $2 }' "$SCHEME_LIST"); do
    case " $SCHEME_LANGS " in *" $l "*) ;; *) SCHEME_LANGS="${SCHEME_LANGS:+$SCHEME_LANGS }$l" ;; esac
  done
fi
[ -n "$SCHEME_LANGS" ] || need "private mode's number list (tools/private-mode/id-schemes.tsv)" "a fresh copy of this folder from the release"

if command -v tesseract >/dev/null 2>&1; then
  row ok "tesseract"
  langs="$(tesseract --list-langs 2>&1)"   # older versions print the list on stderr
  if grep -qx 'osd' <<<"$langs"; then row ok "tesseract's orientation data (osd)"
  else need "tesseract's orientation data (osd)" "$(mac "brew reinstall tesseract")"; fi
  if grep -qx 'eng' <<<"$langs"; then row ok "tesseract's language data (eng)"
  else need "tesseract's language data (eng)" "$(mac "brew reinstall tesseract")"; fi
  # masking re-reads around each code in Polish on every page, US papers included, as measured (ADR-0081)
  if grep -qx 'pol' <<<"$langs"; then row ok "tesseract's language data (pol)"
  else need "tesseract's language data (pol)" "$(mac "brew install tesseract-lang")" "masking reads in it on every page"; fi
  for l in $SCHEME_LANGS; do
    case "$l" in eng|osd|pol) continue ;; esac
    if grep -qx "$l" <<<"$langs"; then row ok "tesseract's language data ($l)"
    else row absent "tesseract's language data ($l), needed for a person whose number row or documents are in that language$(mac " — install: brew install tesseract-lang")"; fi
  done
else
  need "tesseract" "$(how tesseract)"
fi

if command -v magick >/dev/null 2>&1; then row ok "ImageMagick (magick)"
elif command -v convert >/dev/null 2>&1 && command -v identify >/dev/null 2>&1; then row ok "ImageMagick (convert, identify)"
else need "ImageMagick" "$(how imagemagick)"; fi

# private mode's masking (ADR-0081): counted like the tools above
store="${OLLAMA_MODELS:-$HOME/.ollama/models}/manifests/registry.ollama.ai/library/qwen3.5"
if command -v ollama >/dev/null 2>&1; then
  row ok "Ollama"
  found=""; other=""; unchecked=0
  for m in "$QWEN_A|$TESTED_QWEN" "$QWEN_B|$TESTED_QWEN_Q4"; do
    tag="${m%%|*}"; pin="${m#*|}"; f="$store/${tag#*:}"
    [ -f "$f" ] || continue
    qid="$(shasum -a 256 "$f" 2>/dev/null)"; qid="${qid%% *}"
    if [ -z "$qid" ]; then unchecked=1
    elif [ "$qid" = "$pin" ]; then found="$tag"; break
    else other="${other:+$other and }$tag"; fi
  done
  if [ -n "$found" ]; then row ok "the $found model, the weights masking was measured with"
  elif [ "$unchecked" -eq 1 ]; then need "the local model, checked" "" "shasum is missing, so its weights cannot be checked"
  elif [ -f "$store/${QWEN_B#*:}" ]; then   # pulling the same tag again fetches the same weights: no install line
    need "the weights masking was measured with" "" "this Mac has weights under $other that private mode was not measured with; pulling again does not change them; private mode cannot mask on this Mac until a measured model is installed"
  elif [ -n "$other" ]; then
    need "the weights masking was measured with" "$(mac "ollama pull $QWEN_B")" "this Mac has other weights under $other; masking refuses to run with them; $QWEN_SIZE"
  else
    need "the $QWEN_B model" "$(mac "ollama pull $QWEN_B")" "$QWEN_SIZE"
  fi
elif [ -f "$store/${QWEN_A#*:}" ] || [ -f "$store/${QWEN_B#*:}" ]; then   # a model is in the store already: no pull
  need "Ollama" "$(how ollama)" "a model is already in Ollama's store; run this check again once Ollama is installed"
else
  need "Ollama and its model" "$(mac "brew install ollama; then: ollama pull $QWEN_B")" "$QWEN_SIZE"
fi
if command -v zbarimg >/dev/null 2>&1; then row ok "zbar (zbarimg)"
else need "zbar" "$(how zbar)"; fi
case "$0" in */*) PM_DIR="${0%/*}" ;; *) PM_DIR="." ;; esac
pil=""; [ "$py_missing" -eq 0 ] && pil="$(python3 - "$PM_DIR" 2>/dev/null <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import fuller_masking as F                      # the pinned version and its install line live there
try:
    import PIL
    have = PIL.__version__
except ImportError:
    have = "ABSENT"
ok, line = F.pillow_install()                   # the line for this interpreter: its version and whether it is managed
print("PILLOW", have, F.PILLOW_VERSION, "PYOK" if ok else "PYOLD", line)
PY
)"
set -- $pil
if [ "${1:-}" = PILLOW ] && [ "$#" -ge 5 ]; then
  pil_have="$2"; pil_want="$3"; pil_py="$4"; shift 4
  if [ "$pil_py" = PYOLD ]; then need "Python 3.10 or newer" "$(how python)" "masking's Pillow $pil_want needs it; this one is ${pv:-older}"
  elif [ "$pil_have" = "$pil_want" ]; then row ok "Pillow $pil_want (Python imaging), the version masking was measured with"
  elif [ "$pil_have" = ABSENT ]; then need "Pillow $pil_want (Python imaging)" "$(mac "$*")"
  else need "Pillow $pil_want (Python imaging)" "$(mac "$*")" "this Python has $pil_have, and masking refuses another version"; fi
elif [ "$py_missing" -eq 0 ]; then
  need "Pillow (Python imaging), checked" "" "python3 could not read the version masking needs"
fi

if [ "$uses_brew" -eq 1 ] && ! command -v brew >/dev/null 2>&1; then   # first, since the rest need it
  report="$(printf '  %-8s %s' MISSING "Homebrew, which the brew commands below need — install it first: https://brew.sh")
$report"
fi

if [ "$OS" = Darwin ]; then
  sum_how="install commands: bash tools/private-mode/check-setup.sh (tools/private-mode/topics/setup.md)"
  full_how="install commands above"
else
  sum_how="Tabularium supports macOS only"; full_how="$sum_how"
fi
if [ -z "$missing" ]; then
  last="private mode setup: complete"
elif [ "$SUMMARY" -eq 1 ]; then
  if [ "$py_missing" -eq 0 ]; then who="Needed only for a person in private mode"
  elif [ "$missing" = "$PY" ]; then who="Every instance needs Python"
  else who="Every instance needs Python, the rest only a person in private mode"; fi
  last="private mode setup: incomplete — missing $missing. $who; $sum_how"
else
  last="private mode setup: incomplete — missing $missing ($full_how)"
fi

if [ "$SUMMARY" -eq 1 ]; then
  printf '%s\n' "$last"
  [ -z "$missing" ]; exit $?
fi

if command -v ollama >/dev/null 2>&1; then
  if command -v curl >/dev/null 2>&1 && curl --noproxy '*' -fsS -m 3 http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
    row ok "Ollama is running on this Mac"
  else
    row NOTE "Ollama is not running — open the Ollama app, or run: ollama serve (masking starts nothing itself)"
  fi
fi
printf 'Private mode setup on this machine (read-only: nothing is installed or changed)\n%s' "$report"
printf '%s\n' "$last"
[ -z "$missing" ]
