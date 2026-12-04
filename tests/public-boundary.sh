#!/bin/sh
# Public boundary: fails when a tracked file contains an IPv4 address outside
# the documentation ranges (192.0.2.0/24, 198.51.100.0/24, 203.0.113.0/24), a
# home directory path under /home or /Users, or a Telegram chat id (-100 and
# ten digits). gitleaks finds keys; this finds addresses, paths and ids.
# Usage: sh tests/public-boundary.sh   (from anywhere inside the repository)
# Exit status: 0 clean, 1 at least one finding, 2 the search itself failed.
# Findings are reported as FILE:LINE and a kind, never with the matched value.
set -u

root=$(git rev-parse --show-toplevel 2>/dev/null) || {
  echo "public-boundary: not inside a git repository" >&2
  exit 2
}
cd "$root" || exit 2

documentation='^(192\.0\.2|198\.51\.100|203\.0\.113)\.'
findings=0

# search PATTERN: sets hits to FILE:LINE:TEXT for every tracked text line that
# matches. git grep exits 1 when nothing matches and above 1 on an error.
search() {
  hits=$(git grep -I -n -E -e "$1" -- .)
  rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "public-boundary: git grep failed with $rc" >&2
    exit 2
  fi
}

report() {
  printf '%s: %s\n' "$1" "$2"
  findings=$((findings + 1))
}

# IPv4: every run of digits and dots on a candidate line that has exactly the
# shape of an address. Longer dotted runs such as 1.2.3.4.5 are versions.
search '[0-9]{1,3}(\.[0-9]{1,3}){3}'
while IFS= read -r hit; do
  [ -n "$hit" ] || continue
  rest=${hit#*:}
  where=${hit%%:*}:${rest%%:*}
  for token in $(printf '%s\n' "${rest#*:}" | grep -oE '[0-9][0-9.]*[0-9]'); do
    printf '%s\n' "$token" | grep -qE '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' || continue
    printf '%s\n' "$token" | grep -qE "$documentation" && continue
    report "$where" "IPv4 address outside the documentation ranges"
  done
done <<EOF
$hits
EOF

for check in '/home/[A-Za-z0-9._-]+|home directory path' \
  '/Users/[A-Za-z0-9._-]+|home directory path' \
  '-100[0-9]{10}|chat id'; do
  search "${check%%|*}"
  while IFS= read -r hit; do
    [ -n "$hit" ] || continue
    rest=${hit#*:}
    report "${hit%%:*}:${rest%%:*}" "${check#*|}"
  done <<EOF
$hits
EOF
done

if [ "$findings" -gt 0 ]; then
  printf 'public-boundary: %s finding(s)\n' "$findings" >&2
  exit 1
fi
echo "public-boundary: clean"
