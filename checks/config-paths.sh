#!/usr/bin/env bash
# checks/config-paths.sh — where the two out-of-tree files live. Sourced, never run: snapshot.sh,
# release/relay-scan.sh and install-instance.sh load it from checks/ and refuse to run without it.
#   registry_path   — the file holding the firewall's PII_* class lines (ADR-0050 Part A2): the absolute
#                     path named by <checks>/FIREWALL-REGISTRY, else the in-tree release/publish-skeleton.sh.
#   private_id_path — the private-mode identifier file named by <checks>/PRIVATE-MODE-ID (ADR-0050
#                     point 9).
# Both take the checks/ directory whose pointer is read, which need not be the one this file sits in
# (snapshot.sh passes the snapshotted root's). They read the pointer and print a path; they never open
# the file it names.
file_mode(){ # $1 = a file -> its octal permission bits, BSD or GNU stat (rc 1 = unreadable)
  local m
  for m in "$(stat -f '%Lp' "$1" 2>/dev/null)" "$(stat -c '%a' "$1" 2>/dev/null)"; do
    case "$m" in [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) printf '%s\n' "$m"; return 0 ;; esac
  done
  return 1
}
pointer_path(){ # $1 = a pointer file -> the path it names (rc 1 = unusable, 2 = no pointer)
  local c="$1" p
  { [ -e "$c" ] || [ -L "$c" ]; } || return 2
  [ -f "$c" ] && [ ! -L "$c" ] && [ -r "$c" ] || return 1
  p="$(awk '{ sub(/[[:space:]]*$/, ""); sub(/^[[:space:]]*/, "") } /^#/ { next } /^$/ { next } { print; exit }' "$c" 2>/dev/null)" || return 1
  case "$p" in '~') p="$HOME" ;; '~/'*) p="$HOME/${p#\~/}" ;; esac
  case "$p" in /*) ;; *) return 1 ;; esac   # ABSOLUTE only: this pointer is resolved from any cwd
  printf '%s\n' "$p"
}
registry_path(){ # $1 = the checks/ directory -> path holding the PII_* class lines (rc 1 = unusable)
  local rc=0; pointer_path "$1/FIREWALL-REGISTRY" || rc=$?
  [ "$rc" -ne 2 ] || { printf '%s\n' "$1/../release/publish-skeleton.sh"; return 0; }
  return "$rc"
}
private_id_path(){ pointer_path "$1/PRIVATE-MODE-ID"; }   # $1 = the checks/ directory (rc as pointer_path)
