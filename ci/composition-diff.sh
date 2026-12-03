#!/bin/sh
# Compares the composition of a candidate image with the published image for
# one platform. Writes candidate.txt, published.txt and composition.diff to
# OUTDIR and prints two lines for $GITHUB_OUTPUT:
#   published=true|false|unknown   whether PUBLISHED exists in the registry
#   changed=true|false|unknown     whether the compositions differ
# Usage: sh ci/composition-diff.sh CANDIDATE PUBLISHED PLATFORM OUTDIR
# A missing tag is a state, not an error: the registry answers "not found"
# (ghcr.io: "<ref>: not found"; the distribution spec: MANIFEST_UNKNOWN) and the
# result is published=false. ghcr.io answers "denied" instead when the package
# itself has never been pushed, so the workflow pushes this run's image by digest
# before calling this script. Any other error is a failure when STRICT=true;
# otherwise (pull requests, possibly without registry access) it gives unknown.
# Exit status: 0 compared or skipped, 1 failure, 2 usage.
set -eu

if [ "$#" -ne 4 ]; then
  echo "usage: $0 CANDIDATE PUBLISHED PLATFORM OUTDIR" >&2
  exit 2
fi
candidate=$1
published=$2
platform=$3
outdir=$4
here=$(cd -P -- "$(dirname -- "$0")" && pwd -P)

mkdir -p "$outdir"
sh "$here/composition.sh" "$candidate" >"$outdir/candidate.txt"

if ! err=$(docker pull -q --platform "$platform" "$published" 2>&1 >/dev/null); then
  case $err in
    *"$published: not found"* | *"manifest unknown"* | *"MANIFEST_UNKNOWN"* | *"NAME_UNKNOWN"* | *"name unknown"*)
      echo "composition-diff: $published does not exist yet" >&2
      echo published=false
      echo changed=true
      exit 0
      ;;
  esac
  echo "composition-diff: cannot pull $published: $err" >&2
  if [ "${STRICT:-false}" = true ]; then exit 1; fi
  echo published=unknown
  echo changed=unknown
  exit 0
fi

sh "$here/composition.sh" "$published" >"$outdir/published.txt"
echo published=true
if diff -u "$outdir/published.txt" "$outdir/candidate.txt" >"$outdir/composition.diff"; then
  echo "composition-diff: composition unchanged" >&2
  echo changed=false
else
  echo "composition-diff: composition changed:" >&2
  cat "$outdir/composition.diff" >&2
  echo changed=true
fi
