#!/bin/sh
# SessionStart hook of the essence plugin: prints `essence.md`, which Claude Code adds to the session's
# context as plain standard output.
#
# It stays silent inside a full Tabularium folder, where the care contract already applies: the folder
# the hook runs in (links resolved), or one above it, holds a `CLAUDE.md` whose first line is exactly
# CONTRACT (a trailing carriage return allowed). A text it cannot print shows the user one line saying
# so, rather than leaving the session without its rules unnoticed. The 10,000-character cap on hook
# output is kept by this folder's test, not here.
#
# POSIX sh, for macOS /bin/sh and dash. The one external tool is `cat`; the rest is builtins.

CONTRACT='# CLAUDE.md — Tabularium care contract'
CR=$(printf '\r')

dir=$(pwd -P)
[ "$dir" = / ] && dir=
while :; do
  if [ -f "$dir/CLAUDE.md" ] && [ -r "$dir/CLAUDE.md" ]; then
    first=
    IFS= read -r first 2>/dev/null < "$dir/CLAUDE.md"
    [ "${first%"$CR"}" = "$CONTRACT" ] && exit 0
  fi
  [ -z "$dir" ] && break
  dir=${dir%/*}
done

case $0 in
  */*) hooks=${0%/*} ;;
  *) hooks=. ;;
esac
cat "$hooks/../essence.md" 2>/dev/null && exit 0
printf '%s\n' '{"systemMessage": "Tabularium essence: its rules could not be loaded; reinstall the plugin before asking about care."}'
