#!/bin/sh
# Tests ci/composition.sh: a content change must show up in its output, because
# a change it misses is never published, and a new version label must not.
# Usage: sh tests/composition.sh IMAGE   (the image must be present locally)
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
derived=$(basename "$work" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9\n' '-')-composition-test
trap 'rm -r "$work"; docker rmi --force "$derived" >/dev/null 2>&1 || true' EXIT
failures=0

# compose OUTPUT INSTRUCTIONS [BUILD OPTION...]: the composition of the image plus INSTRUCTIONS.
compose() {
  output=$1 instructions=$2
  shift 2
  printf 'FROM %s\n%s\n' "$image" "$instructions" | docker build --quiet --tag "$derived" "$@" - >/dev/null
  sh "$root/ci/composition.sh" "$derived" >"$output"
}

# as_root COMMAND: instructions that change nothing in the image but what COMMAND does.
as_root() {
  printf 'USER root\nRUN %s\nUSER 65534:65534\n' "$1"
}

# content COMPOSITION: everything but the Dockerfile instructions, which would
# hide a gap in the listing of the image itself.
content() {
  awk '/^## /{ skip = ($0 == "## instructions") } !skip' "$1"
}

check() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    failures=$((failures + 1))
  fi
}

sh "$root/ci/composition.sh" "$image" >"$work/original"
content "$work/original" >"$work/original.content"

# A file in rootfs/ outside the listed directories would change unseen.
(cd "$root/rootfs" && find . ! -type d) | sed 's|^\.||' | LC_ALL=C sort >"$work/rootfs"
sed -n '/^## files$/,$p' "$work/original" | awk '$2 ~ /^[0-9]+:[0-9]+$/ { print $3 }' | LC_ALL=C sort >"$work/listed"
check "every rootfs/ file is listed" "$(LC_ALL=C comm -23 "$work/rootfs" "$work/listed")" ""

compose "$work/label" "" --label org.opencontainers.image.version=other
cmp -s "$work/original" "$work/label" && same=true || same=false
check "a new version label is not a change" "$same" true

compose "$work/run" "$(as_root 'chmod 0700 /srv')"
cmp -s "$work/original" "$work/run" && same=true || same=false
check "a RUN instruction outside /usr/local is a change" "$same" false

while IFS='|' read -r name command; do
  compose "$work/changed" "$(as_root "$command")"
  content "$work/changed" | cmp -s "$work/original.content" - && same=true || same=false
  check "$name is a change" "$same" false
done <<'CASES'
a removed file|rm /usr/local/bin/soffice
an added file|touch /usr/local/bin/extra
other content|echo "# comment" >>/usr/local/bin/soffice
another mode|chmod 0775 /usr/local/bin/soffice
another owner|chown 65534 /usr/local/bin/soffice
another link target|ln -sfn share /usr/local/man
an added directory|mkdir /usr/local/extra
CASES

if [ "$failures" -gt 0 ]; then
  echo "composition: $failures failure(s)" >&2
  exit 1
fi
echo "composition: all passed"
