# Sourced by checks/selftest.sh, in its shell (never run on its own).
# - Mac setup (`setup-mac.sh`): on a stubbed Mac without Apple's tools, the tools are named with their Terminal line,
#   exit 1, and neither placeholder (git, python3) is run; with them, base is complete and the AI-service line
#   prints once; a folder in Documents draws its note; another system is refused. `pre-approve` keeps existing
#   settings, adds only the checks, snapshots and filing tools, says so once, and refuses a settings file it
#   cannot read with the file untouched. Private mode with no Homebrew stops for the person (exit 2) with
#   nothing installed; with Homebrew it installs what is missing, the language pack only when needed, and
#   ends on the read-only check's word; a Homebrew found only in its standard home is added to the shell's
#   path once; a bad language code exits 64. Handouts installs the pinned Python and the renderer's libraries,
#   hands that Python to the rebuild script, and a failed rebuild exits 1.
# - private mode's setup check (`tools/private-mode/check-setup.sh`): on a stubbed Mac, a too-old Python, missing
#   English language data and no ImageMagick are each named with their install command, Homebrew first, exit 1;
#   another row's missing language is reported, not needed; on a stubbed Linux machine it says macOS only
#   and gives no install command: with every tool needed now it is complete, exit 0, and one missing exits 1;
#   a python3 that does not run and missing orientation data are caught, and --summary exits 1.

# setup/setup-mac.sh — what a caregiver's Mac needs, and getting it there. Each case runs a copy in a synthetic root
# with PATH reduced to a stub directory, so it sees exactly the machine the case describes; stubs are shell scripts,
# the few real tools it uses linked in. Test: a Mac without Apple's tools, whose placeholder git and python3 leave a
# trace if run. Control: the same stubs with the tools present.
SM_SRC="$ROOT/setup/setup-mac.sh"
if [ ! -f "$SM_SRC" ]; then
  miss "(Mac setup: setup/setup-mac.sh is missing)"
else
  sm_stub(){ printf '#!/bin/sh\n%s\n' "$2" > "$1"; chmod +x "$1"; }   # $1 = path · $2 = its body
  sm_box(){ # $1 = uname answer · $2 = xcode-select's exit code -> a directory holding root/ (a copy of the script), bin/ and home/
    local b u
    b="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-sm.XXXXXX")"
    mkdir -p "$b/root/setup" "$b/root/tools/private-mode" "$b/root/_templates/handout-assets" "$b/bin" "$b/home"
    cp "$SM_SRC" "$b/root/setup/setup-mac.sh"
    for u in grep dirname mkdir chmod touch cat; do ln -s "$(command -v "$u")" "$b/bin/$u"; done
    ln -s "$(command -v python3)" "$b/bin/python3-real"
    sm_stub "$b/bin/uname" "echo $1"
    sm_stub "$b/bin/xcode-select" "exit $2"
    sm_stub "$b/bin/git" "echo run >> '$b/placeholder-run'; echo 'git version 2.50.1'"
    sm_stub "$b/bin/python3" "echo run >> '$b/placeholder-run'; echo 3.9.6"
    printf '%s\n' "$b"; }
  sm_run(){ # $1 = box · the rest = the script's arguments -> out, rc
    local b="$1"; shift
    out="$(cd "$b/root" && HOME="$b/home" PATH="$b/bin" SHELL="${SM_SHELL:-/bin/zsh}" SETUP_APPLE_BIN="$b/bin" SETUP_BREW_DIRS="$b/brewhome" "$BASH" setup/setup-mac.sh "$@" 2>&1)"; rc=$?; }

  # --- inspect ---
  b="$(sm_box Darwin 2)"; sm_run "$b"
  if [ "$rc" -eq 1 ] && grep -qF "MISSING Apple's command line tools — why: git and Python come with them" <<<"$out" \
     && grep -qxF "in Terminal: xcode-select --install" <<<"$out" \
     && grep -qxF "setup: base incomplete — missing Apple's command line tools" <<<"$out" && [ ! -e "$b/placeholder-run" ]; then
    ok "(Mac setup: a Mac without Apple's tools is told what and why, with its Terminal line, and neither placeholder is run)"
  else miss "(Mac setup: no Apple tools (rc=$rc, placeholder run: $([ -e "$b/placeholder-run" ] && echo yes || echo no)))" "$out"; fi
  rm -rf "$b"

  # a git and a Python of Homebrew's are real ones, with or without Apple's tools
  b="$(sm_box Darwin 2)"; out="$(cd "$b/root" && HOME="$b/home" PATH="$b/bin" SETUP_APPLE_BIN=/nonexistent "$BASH" setup/setup-mac.sh 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -qxF "setup: base complete (git and Python)" <<<"$out"; then ok "(Mac setup: a git and Python outside Apple's folder need no Apple tools)"
  else miss "(Mac setup: non-Apple git and Python (rc=$rc))" "$out"; fi
  rm -rf "$b"

  b="$(sm_box Darwin 0)"; sm_run "$b"
  if [ "$rc" -eq 0 ] && grep -qxF "ok      git" <<<"$out" && grep -qxF "ok      Python 3.9.6" <<<"$out" \
     && grep -qxF "setup: base complete (git and Python)" <<<"$out" \
     && [ "$(grep -c 'send what they read to the AI service; check your plan' <<<"$out")" = "1" ] \
     && ! grep -q 'iCloud' <<<"$out"; then
    ok "(Mac setup: with Apple's tools, base is complete, the AI-service line prints once and no folder note appears)"
  else miss "(Mac setup: complete Mac (rc=$rc))" "$out"; fi
  sm_stub "$b/bin/python3" "echo 3.8.10"; sm_run "$b"
  if [ "$rc" -eq 1 ] && grep -qF "MISSING Python 3.9 or newer (this one is 3.8.10, at $b/bin/python3)" <<<"$out" \
     && ! grep -q '^in Terminal:' <<<"$out"; then ok "(Mac setup: a too-old Python ahead of Apple's is named, with no installer line that cannot fix it)"
  else miss "(Mac setup: old Python (rc=$rc))" "$out"; fi
  rm -rf "$b"

  # Apple's tools in and git still not running: Apple's installer fixes neither, so it is not offered; an Xcode licence
  # not yet accepted (git exits 69) is the one case with a step for the person
  b="$(sm_box Darwin 0)"; sm_stub "$b/bin/git" "exit 1"; sm_run "$b"
  if [ "$rc" -eq 1 ] && grep -qF "Apple's command line tools are in, but the git at $b/bin/git does not run" <<<"$out" \
     && ! grep -q '^in Terminal:' <<<"$out"; then ok "(Mac setup: a git that fails with Apple's tools in is named, with no installer line)"
  else miss "(Mac setup: failing git with Apple's tools (rc=$rc))" "$out"; fi
  sm_stub "$b/bin/git" "exit 69"; sm_run "$b"
  if [ "$rc" -eq 1 ] && grep -qxF "in Terminal: sudo xcodebuild -license" <<<"$out" && ! grep -qF 'xcode-select --install' <<<"$out"; then
    ok "(Mac setup: an Xcode licence not accepted gives the licence step in the Terminal panel)"
  else miss "(Mac setup: licence not accepted (rc=$rc))" "$out"; fi
  rm -rf "$b"

  b="$(sm_box Darwin 0)"; mkdir -p "$b/home/Documents"; mv "$b/root" "$b/home/Documents/Tabularium"
  out="$(cd "$b/home/Documents/Tabularium" && HOME="$b/home" PATH="$b/bin" "$BASH" setup/setup-mac.sh 2>&1)"; rc=$?
  if [ "$rc" -eq 0 ] && grep -q "note: this folder sits where iCloud's Desktop & Documents sync" <<<"$out"; then ok "(Mac setup: a folder in Documents draws its note and still completes)"
  else miss "(Mac setup: folder note (rc=$rc))" "$out"; fi
  rm -rf "$b"

  b="$(sm_box Linux 0)"; sm_run "$b"
  if [ "$rc" -eq 1 ] && grep -qF "macOS is the only system" <<<"$out" && [ ! -e "$b/placeholder-run" ]; then ok "(Mac setup: another system is refused)"
  else miss "(Mac setup: not a Mac (rc=$rc))" "$out"; fi
  rm -rf "$b"

  # --- pre-approve ---
  b="$(sm_box Darwin 0)"; mv "$b/bin/python3-real" "$b/bin/python3"; mkdir -p "$b/root/.claude"
  printf '{"permissions":{"allow":["Read(./x)"],"deny":["Read(./secret)"]},"hooks":{"Stop":[]}}\n' > "$b/root/.claude/settings.local.json"
  sm_run "$b" pre-approve; first_rc=$rc; first="$out"
  sm_rules="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print("\n".join(d["permissions"]["allow"])); print("deny="+d["permissions"]["deny"][0]); print("hooks="+",".join(d["hooks"]))' "$b/root/.claude/settings.local.json" 2>&1)"
  sm_run "$b" pre-approve
  # every added rule is one of the three families; nothing that installs, moves records off the Mac or runs git
  sm_extra="$(grep -E '^Bash' <<<"$sm_rules" | grep -vE '^Bash\((bash )?checks/(check|snapshot|confirms)\.sh( \*)?\)$|^Bash\(python3 -m tools\.person_ownership --root \. (init|append|verify) \*\)$|^Bash\(python3 -m tools\.interview_capture \*\)$|^Bash\(\.venv-render/bin/python -m tools\.original_view \*\)$')"
  if [ "$first_rc" -eq 0 ] && grep -qxF 'Read(./x)' <<<"$sm_rules" && grep -qxF 'deny=Read(./secret)' <<<"$sm_rules" && grep -qxF 'hooks=Stop' <<<"$sm_rules" \
     && grep -qxF 'Bash(bash checks/check.sh)' <<<"$sm_rules" && grep -qxF 'Bash(python3 -m tools.person_ownership --root . append *)' <<<"$sm_rules" \
     && grep -qxF 'Bash(.venv-render/bin/python -m tools.original_view *)' <<<"$sm_rules" && ! grep -qF 'migrate' <<<"$sm_rules" \
     && [ -z "$sm_extra" ] && [ "$rc" -eq 0 ] && grep -qF 'already pre-approved' <<<"$out"; then
    ok "(Mac setup: pre-approve keeps existing settings, adds only the checks, snapshots and filing tools, and says so once)"
  else miss "(Mac setup: pre-approve (first rc=$first_rc, second rc=$rc; outside the list: ${sm_extra:-none}))" "$first"; fi
  printf 'not json\n' > "$b/root/.claude/settings.local.json"; sm_run "$b" pre-approve
  if [ "$rc" -eq 1 ] && [ "$(cat "$b/root/.claude/settings.local.json")" = "not json" ]; then ok "(Mac setup: pre-approve refuses a settings file it cannot read, untouched)"
  else miss "(Mac setup: pre-approve over unreadable settings (rc=$rc))" "$out"; fi
  rm -rf "$b"

  # --- private mode: a stub Homebrew whose `install` puts the named tools on PATH and records its arguments ---
  sm_pm(){ # $1 = box: a read-only check that passes once tesseract-lang is in, and the stub Homebrew
    local b="$1"
    sm_stub "$b/root/tools/private-mode/check-setup.sh" "[ -e '$b/pack-in' ] && { echo 'private mode setup: complete'; exit 0; }; echo 'private mode setup: incomplete — missing language data'; exit 1"
    sm_stub "$b/bin/bash" "exec '$BASH' \"\$@\""
    sm_brew "$b" "$b/bin/brew"; }
  sm_brew(){ # $1 = box · $2 = where the stub goes
    local b="$1"
    sm_stub "$2" "[ \"\$1\" = install ] || exit 0; shift; echo \"\$*\" >> '$b/brew-args'; for f in \"\$@\"; do case \"\$f\" in
      poppler) printf '#!/bin/sh\nexit 0\n' > '$b/bin/pdftoppm'; chmod +x '$b/bin/pdftoppm' ;;
      imagemagick) printf '#!/bin/sh\nexit 0\n' > '$b/bin/magick'; chmod +x '$b/bin/magick' ;;
      tesseract) printf '#!/bin/sh\nprintf \"List:\\\\neng\\\\nosd\\\\n\"; [ -e %s/pack-in ] && printf \"pol\\\\ndeu\\\\n\"; exit 0\n' '$b' > '$b/bin/tesseract'; chmod +x '$b/bin/tesseract' ;;
      tesseract-lang) touch '$b/pack-in' ;;
      zbar) printf '#!/bin/sh\nexit 0\n' > '$b/bin/zbarimg'; chmod +x '$b/bin/zbarimg' ;;
      ollama) printf '#!/bin/sh\necho \"\$*\" >> %s/ollama-args; exit 0\n' '$b' > '$b/bin/ollama'; chmod +x '$b/bin/ollama' ;;
    esac; done; exit 0"; }

  b="$(sm_box Darwin 0)"; sm_run "$b" private-mode pol
  if [ "$rc" -eq 2 ] && grep -qF 'in Terminal: /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"' <<<"$out" \
     && grep -qF 'MISSING Homebrew' <<<"$out" && [ ! -e "$b/brew-args" ]; then ok "(Mac setup: private mode with no Homebrew stops for the person, nothing installed)"
  else miss "(Mac setup: private mode without Homebrew (rc=$rc))" "$out"; fi
  rm -rf "$b"

  b="$(sm_box Darwin 0)"; sm_pm "$b"; sm_run "$b" private-mode deu
  if [ "$rc" -eq 0 ] && [ "$(sed -n 1p "$b/brew-args" 2>/dev/null)" = "poppler tesseract imagemagick zbar ollama" ] && [ "$(sed -n 2p "$b/brew-args" 2>/dev/null)" = "tesseract-lang" ] \
     && grep -qxF 'ok      text recognition (deu)' <<<"$out" && grep -qxF 'ok      text recognition (eng)' <<<"$out" \
     && grep -qxF 'private mode setup: complete' <<<"$out" && grep -qxF "setup: private mode's tools complete" <<<"$out"; then
    ok "(Mac setup: private mode installs what is missing, masking's barcode reader and Ollama included (ADR-0082), plus the language pack, and ends on the read-only check's word)"
  else miss "(Mac setup: private mode install (rc=$rc; brew: $(tr '\n' '|' < "$b/brew-args" 2>/dev/null)))" "$out"; fi
  : > "$b/brew-args"; sm_run "$b" private-mode deu
  if [ "$rc" -eq 0 ] && [ ! -s "$b/brew-args" ]; then ok "(Mac setup: a second private mode run installs nothing)"
  else miss "(Mac setup: private mode second run (rc=$rc))" "$out"; fi
  rm -rf "$b"

  # masking's model: the step hands it to fetch_model.py (its own tests in test_fuller_masking.py), whose line reaches
  # the person; a fetch that fails does not stop the step, whose verdict stays the read-only check's
  b="$(sm_box Darwin 0)"; sm_pm "$b"
  sm_stub "$b/bin/python3" "case \"\$1\" in */tools/private-mode/fetch_model.py) echo \"\$#\" >> '$b/fetch-args'; echo 'note: fetch stub'; exit 1 ;; esac; echo 3.9.6"
  sm_run "$b" private-mode deu
  if [ "$rc" -eq 0 ] && [ "$(cat "$b/fetch-args" 2>/dev/null)" = "1" ] && grep -qxF 'note: fetch stub' <<<"$out" \
     && grep -qxF "setup: private mode's tools complete" <<<"$out"; then
    ok "(Mac setup: private mode installs masking's model through the fetch by digest, whose line it passes on, and ends on the read-only check's word)"
  else miss "(Mac setup: masking's model fetch (rc=$rc; runs: $(cat "$b/fetch-args" 2>/dev/null)))" "$out"; fi
  # an accepted model already here: masking's own reading (stdin, the script naming MODELS) runs for real on a store
  # holding the measured manifest, and nothing is fetched; the Pillow reading answers as content
  mkdir -p "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"
  cp "$ROOT"/tools/private-mode/*.py "$b/root/tools/private-mode/"
  "$b/bin/python3-real" -c 'import sys; sys.path.insert(0, sys.argv[1]); import fetch_model as M; sys.stdout.buffer.write(M.manifest())' \
    "$ROOT/tools/private-mode" > "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
  sm_stub "$b/bin/python3" "case \"\$1\" in */tools/private-mode/fetch_model.py) echo \"\$#\" >> '$b/fetch-args'; exit 1 ;; -) t=\"\$(cat)\"; case \"\$t\" in *MODELS*) printf '%s\\n' \"\$t\" | '$b/bin/python3-real' \"\$@\"; exit ;; esac; echo OK; exit 0 ;; esac; echo 3.9.6"
  : > "$b/fetch-args"; OLLAMA_MODELS="$b/home/.ollama/models" sm_run "$b" private-mode deu
  if [ "$rc" -eq 0 ] && [ ! -s "$b/fetch-args" ] && grep -qxF "ok      masking's model qwen3.5:9b, the weights masking was measured with" <<<"$out"; then
    ok "(Mac setup: an accepted model already on this Mac is kept, and nothing is fetched)"
  else miss "(Mac setup: accepted model present (rc=$rc; runs: $(cat "$b/fetch-args" 2>/dev/null)))" "$out"; fi
  rm -rf "$b"

  # English chosen, and the number list's language still needed: the pack comes anyway, because the check says so
  b="$(sm_box Darwin 0)"; sm_pm "$b"; sm_run "$b" private-mode eng
  if [ "$rc" -eq 0 ] && grep -qx 'tesseract-lang' "$b/brew-args"; then ok "(Mac setup: choosing English does not drop what the read-only check requires)"
  else miss "(Mac setup: English chosen (rc=$rc))" "$out"; fi
  rm -rf "$b"
  # the chosen language missing while the read-only check names no language data: the pack comes for it alone
  b="$(sm_box Darwin 0)"; sm_pm "$b"
  sm_stub "$b/root/tools/private-mode/check-setup.sh" "echo 'private mode setup: complete'; exit 0"
  sm_run "$b" private-mode deu
  if [ "$rc" -eq 0 ] && grep -qx 'tesseract-lang' "$b/brew-args" && grep -qxF 'ok      text recognition (deu)' <<<"$out"; then
    ok "(Mac setup: a chosen language that is missing brings the pack, though the read-only check asks for none)"
  else miss "(Mac setup: chosen language missing (rc=$rc; brew: $(tr '\n' '|' < "$b/brew-args" 2>/dev/null)))" "$out"; fi
  rm -rf "$b"

  # masking's tools come out only once no person here has private mode on (ADR-0082)
  b="$(sm_box Darwin 0)"; sm_pm "$b"; mkdir -p "$b/root/patients/pa"
  # the one on/off rule answers for each person folder (id_schemes.py --state); only its reader runs real Python
  cp "$ROOT/tools/private-mode/id_schemes.py" "$b/root/tools/private-mode/id_schemes.py"
  # masking's own reading of which tags hold measured weights (stdin) answers from a file; no file, no answer
  sm_stub "$b/bin/python3" "case \"\$1\" in */id_schemes.py) exec '$b/bin/python3-real' \"\$@\" ;; -) exec cat '$b/measured' ;; esac; echo 3.9.6"
  printf -- '- Private mode: national ID ⟨never-API⟩\n' > "$b/root/patients/pa/profile.md"
  sm_run "$b" private-mode-remove; rc1=$rc; out1="$out"
  printf -- '- Private mode: ⟨private-mode-off⟩ off since 2026-11-17\n' > "$b/root/patients/pa/profile.md"
  : > "$b/brew-args"; sm_run "$b" private-mode-remove
  if [ "$rc1" -eq 0 ] && grep -qxF "kept: private mode's tools (another person on this install has private mode on)" <<<"$out1" \
     && [ "$rc" -eq 0 ] && grep -q "^removed: zbar, .*Ollama's login service (stopped; Ollama itself stays)$" <<<"$out" \
     && grep -qF "kept: text recognition (the intake uses it); the local model (not on this Mac)" <<<"$out"; then
    ok "(Mac setup: private-mode-remove keeps the tools while anyone has private mode on, and after says per tool what it removed or kept)"
  else miss "(Mac setup: private-mode-remove (rc=$rc1, $rc))" "$out1 / $out"; fi
  # the one on/off rule (id_schemes.private_state): the marker edited away while the identity file stands keeps
  # the tools, and so does a folder with the identity file and no profile, and an answer that cannot be had;
  # switched off with a real day recorded, they come out
  printf -- '- Private mode — none\n' > "$b/root/patients/pa/profile.md"
  printf '{}\n' > "$b/root/patients/pa/.never-api-identity.json"
  : > "$b/brew-args"; sm_run "$b" private-mode-remove; rc1=$rc; out1="$out"
  mkdir -p "$b/root/patients/pb"; printf '{}\n' > "$b/root/patients/pb/.never-api-identity.json"
  printf -- '- Private mode: ⟨private-mode-off⟩ off since 2026-11-17\n' > "$b/root/patients/pa/profile.md"
  printf '{"off": "2026-11-17"}\n' > "$b/root/patients/pa/.never-api-identity.json"
  sm_run "$b" private-mode-remove; rc3=$rc; out3="$out"; rm -rf "$b/root/patients/pb"
  mv "$b/root/tools/private-mode/id_schemes.py" "$b/id_schemes.py"
  sm_run "$b" private-mode-remove; rc4=$rc; out4="$out"; mv "$b/id_schemes.py" "$b/root/tools/private-mode/id_schemes.py"
  printf -- '- Private mode: ⟨private-mode-off⟩ off since 2026-11-17\n' > "$b/root/patients/pa/profile.md"
  printf '{"off": "2026-02-30"}\n' > "$b/root/patients/pa/.never-api-identity.json"
  sm_run "$b" private-mode-remove; rc2=$rc; out2="$out"
  printf '{"off": "2026-11-17"}\n' > "$b/root/patients/pa/.never-api-identity.json"
  sm_run "$b" private-mode-remove
  if grep -qxF "kept: private mode's tools (another person on this install has private mode on)" <<<"$out1" \
     && grep -qxF "kept: private mode's tools (another person on this install has private mode on)" <<<"$out2" \
     && grep -qxF "kept: private mode's tools (another person on this install has private mode on)" <<<"$out3" \
     && grep -qxF "kept: private mode's tools (another person on this install has private mode on)" <<<"$out4" \
     && [ "$rc" -eq 0 ] && grep -q "^removed: zbar, " <<<"$out"; then
    ok "(Mac setup: private-mode-remove keeps the tools while the identity file stands without a recorded switch-off (a real day))"
  else miss "(Mac setup: private-mode-remove by the one rule (rc=$rc1, $rc2, $rc3, $rc4, $rc))" "$out1 / $out2 / $out3 / $out4 / $out"; fi
  # a removal that fails is named, and the step fails
  mkdir -p "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"; echo x > "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
  echo qwen3.5:9b > "$b/measured"; sm_run "$b" private-mode-remove
  if [ "$rc" -eq 1 ] && grep -qF "the local model qwen3.5:9b (Ollama could not remove it" <<<"$out" && grep -qF "partly removed" <<<"$out"; then
    ok "(Mac setup: private-mode-remove names a removal that failed and exits 1)"
  else miss "(Mac setup: private-mode-remove failing (rc=$rc))" "$out"; fi
  # both measured models on this Mac: each is removed by its own tag
  echo y > "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b-q4_K_M"
  echo "qwen3.5:9b qwen3.5:9b-q4_K_M" > "$b/measured"
  sm_stub "$b/bin/ollama" "echo \"\$*\" >> '$b/ollama-args'; exit 0"; sm_run "$b" private-mode-remove
  if grep -q "^removed: the local model qwen3.5:9b, the local model qwen3.5:9b-q4_K_M, " <<<"$out" && ! grep -q '^note:' <<<"$out" \
     && [ "$(tr '\n' '|' < "$b/ollama-args" 2>/dev/null)" = "rm qwen3.5:9b|rm qwen3.5:9b-q4_K_M|" ]; then
    ok "(Mac setup: private-mode-remove removes each measured model by its tag)"
  else miss "(Mac setup: private-mode-remove, two models (rc=$rc; ollama: $(tr '\n' '|' < "$b/ollama-args" 2>/dev/null)))" "$out"; fi
  # removal matches by fingerprint, never by tag alone: other weights under an accepted tag stay, and so does every
  # model when masking's own reading of them cannot run. Masking's real reading runs here, on a store holding the
  # measured manifest under qwen3.5:9b and other bytes under q4_K_M; without fuller_masking.py it cannot run
  cp "$ROOT"/tools/private-mode/*.py "$b/root/tools/private-mode/"
  "$b/bin/python3-real" -c 'import sys; sys.path.insert(0, sys.argv[1]); import fetch_model as M; sys.stdout.buffer.write(M.manifest())' \
    "$ROOT/tools/private-mode" > "$b/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
  sm_stub "$b/bin/python3" "case \"\$1\" in */id_schemes.py|-) exec '$b/bin/python3-real' \"\$@\" ;; esac; echo 3.9.6"
  : > "$b/ollama-args"; OLLAMA_MODELS="$b/home/.ollama/models" sm_run "$b" private-mode-remove; rc1=$rc; out1="$out"; o1="$(tr '\n' '|' < "$b/ollama-args")"
  rm "$b/root/tools/private-mode/fuller_masking.py"; : > "$b/ollama-args"; OLLAMA_MODELS="$b/home/.ollama/models" sm_run "$b" private-mode-remove
  if [ "$rc1" -eq 0 ] && [ "$o1" = "rm qwen3.5:9b|" ] && grep -qF "the local model qwen3.5:9b-q4_K_M (not the weights private mode installs)" <<<"$out1" \
     && [ "$rc" -eq 1 ] && [ ! -s "$b/ollama-args" ] && grep -qF "the local model qwen3.5:9b (its weights could not be checked)" <<<"$out" \
     && grep -qF "the local model qwen3.5:9b-q4_K_M (its weights could not be checked)" <<<"$out"; then
    ok "(Mac setup: private-mode-remove removes only weights it installed, matched by their manifest's sha256)"
  else miss "(Mac setup: private-mode-remove by fingerprint (rc=$rc1, $rc; ollama: $o1))" "$out1 / $out"; fi
  rm -rf "$b"

  # a check that stays unhappy after the install fails the step
  b="$(sm_box Darwin 0)"; sm_pm "$b"; sm_stub "$b/root/tools/private-mode/check-setup.sh" "echo 'private mode setup: incomplete — missing poppler'; exit 1"; sm_run "$b" private-mode eng
  if [ "$rc" -eq 1 ] && grep -qF "setup: private mode's tools incomplete" <<<"$out"; then ok "(Mac setup: the read-only check's no fails the step)"
  else miss "(Mac setup: unhappy check (rc=$rc))" "$out"; fi
  rm -rf "$b"

  # Homebrew only in its standard home: found, added to the shell's path once
  b="$(sm_box Darwin 0)"; sm_pm "$b"; rm -f "$b/bin/brew"; mkdir -p "$b/brewhome"; sm_brew "$b" "$b/brewhome/brew"; sm_run "$b" private-mode deu; rc1=$rc
  sm_run "$b" private-mode deu
  # the Claude app reads that path only when it starts, so a step that had to add Homebrew ends on the restart line
  if [ "$rc1" -eq 2 ] && [ "$rc" -eq 2 ] && [ "$(grep -c 'brew shellenv' "$b/home/.zprofile" 2>/dev/null)" = "1" ] \
     && grep -qxF "[ -x $b/brewhome/brew ] && eval \"\$($b/brewhome/brew shellenv)\"" "$b/home/.zprofile" \
     && grep -q '^restart: quit the Claude app completely and open it again' <<<"$out" \
     && [ "$(printf '%s\n' "$out" | tail -n 1)" = "setup: private mode's tools complete, once the Claude app has been reopened" ]; then
    ok "(Mac setup: a Homebrew off the app's path is added once, by a line harmless once it is gone, and the step asks for a restart)"
  else miss "(Mac setup: Homebrew path (rc=$rc1, $rc; lines: $(grep -c 'brew shellenv' "$b/home/.zprofile" 2>/dev/null)))" "$out"; fi
  # a profile whose only Homebrew line is commented out, or names another Homebrew home, gets a live line for this one,
  # or every later run would ask for a restart again
  b2="$(sm_box Darwin 0)"; sm_pm "$b2"; rm -f "$b2/bin/brew"; mkdir -p "$b2/brewhome"; sm_brew "$b2" "$b2/brewhome/brew"
  printf '# eval "$(%s/brew shellenv)"\neval "$(/elsewhere/bin/brew shellenv)"\n' "$b2/brewhome" > "$b2/home/.zprofile"
  sm_run "$b2" private-mode deu
  if [ "$rc" -eq 2 ] && [ "$(grep -v '^#' "$b2/home/.zprofile" | grep -cF "$b2/brewhome/brew shellenv")" = "1" ]; then
    ok "(Mac setup: a commented-out or foreign Homebrew line in the profile still gets a live line for this Homebrew)"
  else miss "(Mac setup: stale profile line (rc=$rc))" "$(cat "$b2/home/.zprofile")"; fi
  rm -rf "$b2"
  # a bash account: the line joins the first of bash's login files that exists, so an existing .profile is never hidden
  # behind a new .bash_profile; with none, .bash_profile is made. A zsh account's .zprofile is left alone.
  sm_bashbox(){ b2="$(sm_box Darwin 0)"; sm_pm "$b2"; rm -f "$b2/bin/brew"; mkdir -p "$b2/brewhome"; sm_brew "$b2" "$b2/brewhome/brew"; }
  sm_bashbox; SM_SHELL=/bin/bash; sm_run "$b2" private-mode deu; SM_SHELL=""
  if [ "$rc" -eq 2 ] && [ ! -e "$b2/home/.zprofile" ] && grep -qF "$b2/brewhome/brew shellenv" "$b2/home/.bash_profile" 2>/dev/null; then sm_b1=ok; else sm_b1="no login file (rc=$rc)"; fi
  rm -rf "$b2"
  sm_bashbox; printf 'export EDITOR=vi\n' > "$b2/home/.profile"; SM_SHELL=/bin/bash; sm_run "$b2" private-mode deu; SM_SHELL=""
  if [ "$sm_b1" = ok ] && [ "$rc" -eq 2 ] && [ ! -e "$b2/home/.bash_profile" ] && [ ! -e "$b2/home/.zprofile" ] \
     && grep -qxF 'export EDITOR=vi' "$b2/home/.profile" && grep -qF "$b2/brewhome/brew shellenv" "$b2/home/.profile"; then
    ok "(Mac setup: a bash account gets the line in the login file bash reads, an existing .profile kept and never hidden)"
  else miss "(Mac setup: bash account ($sm_b1; with .profile rc=$rc))" "$out"; fi
  rm -rf "$b2"
  sm_run "$b" private-mode 'P0L'; sm_c1=$rc; sm_run "$b" private-mode osd; sm_c2=$rc; sm_run "$b" private-mode; sm_c3=$rc
  # capitals under a UTF-8 locale, where bash 3.2's a-z range takes them too; nothing may reach Homebrew first
  : > "$b/brew-args"; out="$(cd "$b/root" && LC_ALL=en_US.UTF-8 HOME="$b/home" PATH="$b/bin" SETUP_APPLE_BIN="$b/bin" SETUP_BREW_DIRS="$b/brewhome" "$BASH" setup/setup-mac.sh private-mode POL 2>&1)"; sm_c4=$?
  if [ "$sm_c1" -eq 64 ] && [ "$sm_c2" -eq 64 ] && [ "$sm_c3" -eq 64 ] && [ "$sm_c4" -eq 64 ] && [ ! -s "$b/brew-args" ]; then
    ok "(Mac setup: a bad language code exits 64, capitals under a UTF-8 locale included, before any install)"
  else miss "(Mac setup: bad language code (rc=$sm_c1, $sm_c2, $sm_c3, $sm_c4))" "$out"; fi
  rm -rf "$b"

  # --- handouts: the pinned Python's path reaches the rebuild script ---
  b="$(sm_box Darwin 0)"; sm_stub "$b/bin/bash" "exec '$BASH' \"\$@\""
  sm_stub "$b/bin/brew" "case \"\$1\" in list) exit 1 ;; --prefix) echo /stub/opt/\$2 ;; install) shift; echo \"\$*\" >> '$b/brew-args' ;; esac; exit 0"
  sm_stub "$b/root/_templates/handout-assets/rebuild-render-env.sh" "echo \"\$PYTHON\" > '$b/python-given'; exit \$(cat '$b/rebuild-rc' 2>/dev/null || echo 0)"
  sm_run "$b" handouts
  if [ "$rc" -eq 0 ] && [ "$(cat "$b/brew-args" 2>/dev/null)" = "python@3.15 pango cairo glib poppler" ] \
     && [ "$(cat "$b/python-given" 2>/dev/null)" = "/stub/opt/python@3.15/bin/python3.15" ] && grep -qxF "setup: handout tools complete" <<<"$out"; then
    ok "(Mac setup: handouts installs the pinned Python and libraries and gives the rebuild that Python)"
  else miss "(Mac setup: handouts (rc=$rc; python: $(cat "$b/python-given" 2>/dev/null)))" "$out"; fi
  mkdir -p "$b/brewhome"; mv "$b/bin/brew" "$b/brewhome/brew"; sm_run "$b" handouts
  if [ "$rc" -eq 2 ] && grep -q '^restart: ' <<<"$out" && [ "$(printf '%s\n' "$out" | tail -n 1)" = "setup: handout tools complete, once the Claude app has been reopened" ]; then
    ok "(Mac setup: handouts through a Homebrew off the app's path ends on the restart line)"
  else miss "(Mac setup: handouts off the app's path (rc=$rc))" "$out"; fi
  mv "$b/brewhome/brew" "$b/bin/brew"
  echo 3 > "$b/rebuild-rc"; sm_run "$b" handouts
  if [ "$rc" -eq 1 ] && grep -qF "the handout renderer did not build" <<<"$out"; then ok "(Mac setup: a failed rebuild exits 1)"
  else miss "(Mac setup: failed rebuild (rc=$rc))" "$out"; fi
  rm -rf "$b"
  # the rebuild itself, failing offline at its pip step: no staged venv is left behind for the board to find
  b="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-sm.XXXXXX")"
  sm_stub "$b/py" "case \"\$1\" in --version) echo 'Python 3.14.0' ;; -m) mkdir -p \"\$3/bin\"; printf '#!/bin/sh\\nexit 1\\n' > \"\$3/bin/pip\"; chmod +x \"\$3/bin/pip\" ;; esac; exit 0"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -ne 0 ] && [ ! -e "$b/.venv-render.new" ] && [ ! -e "$b/.venv-render" ]; then ok "(Mac setup: a rebuild that fails offline leaves no staged venv behind)"
  else miss "(Mac setup: rebuild failing offline (rc=$rr_rc; staged venv left: $([ -e "$b/.venv-render.new" ] && echo yes || echo no)))" "$out"; fi
  # an environment that imports is left alone only at the pinned versions; one version behind, it is rebuilt.
  # The environment here is a stub: empty modules, and one version record per pin.
  mkdir -p "$b/.venv-render/bin" "$b/site"
  for f in markdown weasyprint fontTools pypdf; do : > "$b/site/$f.py"; done
  sed -n 's/^\([A-Za-z0-9]*\)==\(.*\)$/\1 \2/p' "$ROOT/_templates/handout-assets/requirements-render.txt" | while read -r f v; do
    mkdir -p "$b/site/$f-$v.dist-info"; printf 'Metadata-Version: 2.1\nName: %s\nVersion: %s\n' "$f" "$v" > "$b/site/$f-$v.dist-info/METADATA"
  done
  sm_stub "$b/.venv-render/bin/python" "PYTHONPATH='$b/site' exec '$(command -v python3)' \"\$@\""
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -eq 0 ] && grep -qF "render env already good" <<<"$out"; then ok "(Mac setup: a render environment at the pinned versions is left alone)"
  else miss "(Mac setup: render environment at the pins (rc=$rr_rc))" "$out"; fi
  sed 's/^Version: .*/Version: 3.10.2/' "$b"/site/Markdown-*.dist-info/METADATA > "$b/old" && mv "$b/old" "$(echo "$b"/site/Markdown-*.dist-info)/METADATA"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -ne 0 ] && grep -qF "rebuilding render env" <<<"$out" && [ -x "$b/.venv-render/bin/python" ]; then ok "(Mac setup: a render environment behind the pins is rebuilt, and a failed rebuild keeps it)"
  else miss "(Mac setup: render environment behind the pins (rc=$rr_rc))" "$out"; fi
  # a rebuild that succeeds, given the path with a trailing slash: the new environment stands in the old one's place
  sm_stub "$b/py" "case \"\$1\" in --version) echo 'Python 3.15.3' ;; -m) mkdir -p \"\$3/bin\"; cp '$b/.venv-render/bin/python' \"\$3/bin/python\"; printf '#!/bin/sh\\nexit 0\\n' > \"\$3/bin/pip\"; chmod +x \"\$3/bin/pip\" ;; esac"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render/" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -eq 0 ] && [ -x "$b/.venv-render/bin/pip" ]; then ok "(Mac setup: a rebuild given a trailing slash replaces the environment and never deletes it)"
  else miss "(Mac setup: rebuild with a trailing slash (rc=$rr_rc))" "$out"; fi
  if [ ! -e "$b/.venv-render/.old" ]; then ok "(Mac setup: the replaced environment is deleted)"; else miss "(Mac setup: the old environment is left inside the new one)"; fi
  # an old environment that will not delete costs neither: the new one stands
  mkdir "$b/.venv-render/locked"; : > "$b/.venv-render/locked/f"; chmod 500 "$b/.venv-render/locked"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" --force 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -eq 0 ] && [ -x "$b/.venv-render/bin/python" ] && [ ! -e "$b/.venv-render/locked" ]; then ok "(Mac setup: an old environment that will not delete still gives way to the new one)"
  else miss "(Mac setup: undeletable old environment (rc=$rr_rc))" "$out"; fi
  chmod -R u+w "$b/.venv-render"; rm -rf "$b/.venv-render/.old"
  # a rebuild stopped inside the swap left the old environment in the staging folder: a failed next one restores it
  mkdir "$b/.venv-render.new"; mv "$b/.venv-render" "$b/.venv-render.new/.old"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON=/usr/bin/false "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" --force 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -ne 0 ] && [ -x "$b/.venv-render/bin/python" ]; then ok "(Mac setup: an environment left by a stopped rebuild is taken back)"
  else miss "(Mac setup: stopped rebuild (rc=$rr_rc))" "$out"; fi
  # the new environment does not import: the old one stays, --force included
  sm_stub "$b/py" "case \"\$1\" in --version) echo 'Python 3.15.3' ;; -m) mkdir -p \"\$3/bin\"; printf '#!/bin/sh\\nexit 1\\n' > \"\$3/bin/python\"; printf '#!/bin/sh\\nexit 0\\n' > \"\$3/bin/pip\"; chmod +x \"\$3/bin/python\" \"\$3/bin/pip\" ;; esac"
  rr_rc=0; out="$(VENV_DIR="$b/.venv-render" PYTHON="$b/py" "$BASH" "$ROOT/_templates/handout-assets/rebuild-render-env.sh" --force 2>&1)" || rr_rc=$?
  if [ "$rr_rc" -eq 4 ] && "$b/.venv-render/bin/python" -c 'import markdown' && [ ! -e "$b/.venv-render.new" ]; then ok "(Mac setup: a forced rebuild whose packages do not import keeps the old environment)"
  else miss "(Mac setup: rebuild that does not import (rc=$rr_rc))" "$out"; fi
  rm -rf "$b"

  sm_run_rc=0; out="$("$BASH" "$SM_SRC" nonsense 2>&1)" || sm_run_rc=$?
  if [ "$sm_run_rc" -eq 64 ]; then ok "(Mac setup: an unknown word exits 64)"; else miss "(Mac setup: unknown word (rc=$sm_run_rc))"; fi
fi

# tools/private-mode/check-setup.sh — private mode's first-time setup check. Each case runs it with PATH reduced to
# a stub directory (uname and the tools as stubs, grep and awk linked in), so it sees exactly the machine the case
# describes. An Ollama holding other weights and a missing zbar are named with the rest (ADR-0082: masking's
# tools are private mode's own).
PMS_SRC="$ROOT/tools/private-mode/check-setup.sh"
if [ ! -f "$PMS_SRC" ]; then
  miss "(private-mode setup check: tools/private-mode/check-setup.sh is missing)"
else
  pms_stub(){ printf '#!/bin/sh\n%s\n' "$2" > "$1"; chmod +x "$1"; }   # $1 = path · $2 = its body
  pms_dir(){ # $1 = uname answer · $2 = python3 version · $3 = tesseract's languages -> a stub directory
    local b u
    b="$(mktemp -d "${TMPDIR:-/tmp}/tabularium-pms.XXXXXX")"
    for u in grep awk; do ln -s "$(command -v "$u")" "$b/$u"; done
    pms_stub "$b/uname" "echo $1"
    pms_stub "$b/python3" "echo $2"
    pms_stub "$b/pdftoppm" "exit 0"
    pms_stub "$b/tesseract" "printf 'List of available languages (n):\\n$3\\n'"
    printf '%s\n' "$b"; }
  # pms_has out lead [cmd] — a line of out starts with lead; given cmd, it ends "— install: cmd". The words
  # between (why a tool is missing) are not asserted.
  pms_has(){ awk -v p="$2" -v s="${3:+— install: $3}" \
    'index($0, p) == 1 && (s == "" || substr($0, length($0) - length(s) + 1) == s) { f = 1 } END { exit !f }' <<<"$1"; }
  pms_inc="private mode setup: incomplete — missing"
  pb="$(pms_dir Darwin 3.8.10 'osd')"
  pms_stub "$pb/ollama" "exit 0"; ln -s "$(command -v shasum)" "$pb/shasum"
  mkdir -p "$pb/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"; echo other > "$pb/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
  out="$(HOME="$pb/home" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && pms_has "$(sed -n 2p <<<"$out")" "  MISSING  Homebrew" \
     && pms_has "$out" "  MISSING  Python 3.9 or newer" "brew install python" \
     && pms_has "$out" "  MISSING  tesseract's language data (eng)" "brew reinstall tesseract" \
     && pms_has "$out" "  MISSING  tesseract's language data (pol)" "brew install tesseract-lang" \
     && pms_has "$out" "  MISSING  ImageMagick" "brew install imagemagick" \
     && pms_has "$out" "  MISSING  the weights masking was measured with" "python3 tools/private-mode/fetch_model.py" \
     && pms_has "$out" "  MISSING  zbar" "brew install zbar" \
     && pms_has "$(tail -n 1 <<<"$out")" "$pms_inc"; then ok "(private-mode setup check: a missing or too-old tool is named with its install command, exit 1)"
  else miss "(private-mode setup check, missing tools — rc=$rc)" "$out"; fi
  rm -rf "$pb"
  # extra: a fresh Mac's python3 is a placeholder that fails, and a tesseract may lack its orientation data — the
  # check must run Python, not just find it, and the installer's --summary line must name Python
  pb="$(pms_dir Darwin 3.9.6 'eng\npol')"
  pms_stub "$pb/python3" "echo 'xcrun: error: invalid active developer path' >&2; exit 1"
  pms_stub "$pb/magick" "exit 0"
  out="$(HOME="$pb/home" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; rc=$?
  sum="$(HOME="$pb/home" PATH="$pb" "$BASH" "$PMS_SRC" --summary 2>&1)"; src=$?
  if [ "$rc" -eq 1 ] && [ "$src" -eq 1 ] \
     && pms_has "$out" "  MISSING  Python 3.9 or newer" "xcode-select --install" \
     && pms_has "$out" "  MISSING  tesseract's orientation data (osd)" "brew reinstall tesseract" \
     && pms_has "$out" "  MISSING  Ollama and its model" "brew install ollama; then: python3 tools/private-mode/fetch_model.py" \
     && pms_has "$(tail -n 1 <<<"$sum")" "$pms_inc Python 3.9 or newer,"; then ok "(private-mode setup check: a python3 that does not run and missing osd are caught, and --summary exits 1 naming Python)"
  else miss "(private-mode setup check, placeholder Python — rc=$rc, summary rc=$src: $sum)" "$out"; fi
  rm -rf "$pb"
  # masking's tools as stubs: Ollama with a manifest standing for the measured weights, zbar, and a python3 that
  # answers the Pillow probe with the measured version
  pms_masking(){ # $1 = stub directory
    pms_stub "$1/ollama" "exit 0"; pms_stub "$1/zbarimg" "exit 0"; ln -s "$(command -v shasum)" "$1/shasum"
    mkdir -p "$1/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"
    echo measured > "$1/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
    pms_stub "$1/python3" "if [ \"\$1\" = - ]; then echo PILLOW 12.3.0 12.3.0 PYOK pip install; else echo 3.10.4; fi"; }
  pms_qwen="$(printf 'measured\n' | shasum -a 256)"; pms_qwen="${pms_qwen%% *}"
  pms_q4="$(printf 'q4\n' | shasum -a 256)"; pms_q4="${pms_q4%% *}"
  pb="$(pms_dir Linux 3.10.4 'eng\nosd\npol')"; pms_masking "$pb"
  pms_stub "$pb/convert" "exit 0"; pms_stub "$pb/identify" "exit 0"
  out="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; rc=$?
  sum="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PATH="$pb" "$BASH" "$PMS_SRC" --summary 2>&1)"; src=$?
  pms_done="private mode setup: complete"
  pms_mac="  NOTE     Tabularium supports macOS only"
  if [ "$rc" -eq 0 ] && ! grep -qF 'MISSING' <<<"$out" && [ "$(tail -n 1 <<<"$out")" = "$pms_done" ] \
     && pms_has "$(sed -n 2p <<<"$out")" "$pms_mac" \
     && pms_has "$out" "  ok       zbar" && pms_has "$out" "  ok       the qwen3.5:9b model" \
     && pms_has "$out" "  ok       Pillow 12.3.0" && pms_has "$out" "  ok       tesseract's language data (pol)" \
     && ! grep -qiE 'apt-get|brew|install:' <<<"$out" \
     && [ "$src" -eq 0 ] && [ "$sum" = "$pms_done" ]; then ok "(private-mode setup check: on Linux with every tool needed now, it says macOS only, gives no install command, and is complete, exit 0, one summary line)"
  else miss "(private-mode setup check, complete Linux machine — rc=$rc, summary rc=$src)" "$out"; fi
  rm -rf "$pb"
  # the second measured model: accepted alone, and when the first tag holds other weights; neither on this Mac, or
  # other weights under both tags, names the fetch of the first
  pb="$(pms_dir Darwin 3.10.4 'eng\nosd\npol')"; pms_masking "$pb"; pms_stub "$pb/magick" "exit 0"; pms_stub "$pb/brew" "exit 0"
  q="$pb/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"
  rm -f "$q/9b"; echo q4 > "$q/9b-q4_K_M"
  o1="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PMS_TEST_QWEN_Q4="$pms_q4" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; r1=$?
  echo other > "$q/9b"
  o2="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PMS_TEST_QWEN_Q4="$pms_q4" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; r2=$?
  echo moved > "$q/9b-q4_K_M"
  o4="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PMS_TEST_QWEN_Q4="$pms_q4" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; r4=$?
  rm -f "$q/9b" "$q/9b-q4_K_M"
  o3="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PMS_TEST_QWEN_Q4="$pms_q4" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; r3=$?
  pms_q4ok="  ok       the qwen3.5:9b-q4_K_M model"
  pms_fetch="python3 tools/private-mode/fetch_model.py"
  if [ "$r1" -eq 0 ] && pms_has "$o1" "$pms_q4ok" && [ "$r2" -eq 0 ] && pms_has "$o2" "$pms_q4ok" \
     && [ "$r3" -eq 1 ] && pms_has "$o3" "  MISSING  the qwen3.5:9b model" "$pms_fetch" \
     && [ "$r4" -eq 1 ] && pms_has "$o4" "  MISSING  the weights masking was measured with" "$pms_fetch"; then
    ok "(private-mode setup check: the q4_K_M build is accepted alone or beside other weights; with neither model, or other weights under both tags, the measured model is fetched by digest)"
  else
    miss "(private-mode setup check, second model — rc=$r1, $r2, $r3, $r4)" "$(printf '%s\n---\n%s\n---\n%s\n---\n%s' "$o1" "$o2" "$o3" "$o4")"
  fi
  rm -rf "$pb"
  # Ollama missing while a model is already in its store: install Ollama only, never offer a fetch
  pb="$(pms_dir Darwin 3.10.4 'eng\nosd\npol')"; pms_stub "$pb/magick" "exit 0"; pms_stub "$pb/brew" "exit 0"; pms_stub "$pb/zbarimg" "exit 0"
  mkdir -p "$pb/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5"; echo a > "$pb/home/.ollama/models/manifests/registry.ollama.ai/library/qwen3.5/9b"
  out="$(HOME="$pb/home" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; rc=$?
  if [ "$rc" -eq 1 ] && pms_has "$out" "  MISSING  Ollama" "brew install ollama" \
     && ! grep -qF "fetch_model" <<<"$out"; then ok "(private-mode setup check: Ollama missing with a model already in its store names Ollama only, no fetch)"
  else miss "(private-mode setup check, Ollama missing over a stored model — rc=$rc)" "$out"; fi
  rm -rf "$pb"
  # off macOS a missing tool is still named, without an install command, and still exits 1
  pb="$(pms_dir Linux 3.10.4 'eng\nosd\npol')"; pms_masking "$pb"; rm -f "$pb/pdftoppm"
  out="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PATH="$pb" "$BASH" "$PMS_SRC" 2>&1)"; rc=$?
  sum="$(HOME="$pb/home" PMS_TEST_QWEN="$pms_qwen" PATH="$pb" "$BASH" "$PMS_SRC" --summary 2>&1)"; src=$?
  if [ "$rc" -eq 1 ] && [ "$src" -eq 1 ] && pms_has "$(sed -n 2p <<<"$out")" "$pms_mac" \
     && grep -qxF "  MISSING  poppler" <<<"$out" && grep -qxF "  MISSING  ImageMagick" <<<"$out" \
     && ! grep -qiE 'apt-get|brew|install:' <<<"$out" \
     && pms_has "$(tail -n 1 <<<"$out")" "$pms_inc poppler, ImageMagick" \
     && pms_has "$(tail -n 1 <<<"$sum")" "$pms_inc poppler, ImageMagick"; then ok "(private-mode setup check: on Linux a missing tool is named without an install command, exit 1, as are both last lines)"
  else miss "(private-mode setup check, Linux missing tools — rc=$rc, summary rc=$src: $sum)" "$out"; fi
  rm -rf "$pb"
fi
