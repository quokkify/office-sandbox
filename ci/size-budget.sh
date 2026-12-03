#!/bin/sh
# Size budget: fails when the unpacked image is larger than LIMIT_MB megabytes.
# The size is what `du -sxm /` reports inside a container of the image, run as
# root so that no directory is skipped; -x keeps /proc, /sys and /dev out.
# Raising the limit is a deliberate pull request, never a CI setting.
# Usage: sh ci/size-budget.sh IMAGE LIMIT_MB   (the image must be present locally)
# Exit status: 0 within budget, 1 over budget or not measurable, 2 usage.
set -eu

if [ "$#" -ne 2 ]; then
  echo "usage: $0 IMAGE LIMIT_MB" >&2
  exit 2
fi
image=$1
limit=$2
case $limit in
  '' | *[!0-9]*)
    echo "size-budget: LIMIT_MB must be a whole number" >&2
    exit 2
    ;;
esac

out=$(docker run --rm --network none --user 0:0 "$image" du -sxm /)
size=${out%%[!0-9]*}
if [ -z "$size" ]; then
  echo "size-budget: could not read a size from: $out" >&2
  exit 1
fi
if [ "$size" -gt "$limit" ]; then
  echo "size-budget: $size MB is over the budget of $limit MB" >&2
  exit 1
fi
echo "size-budget: $size MB of $limit MB"
