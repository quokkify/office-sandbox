#!/bin/sh
# Prints the composition of an image: Debian packages (dpkg-query -W), Python
# packages (pip freeze), the image settings that belong to the contract, and the
# sha256 of every file this repository puts in through rootfs/ plus every file
# under /usr/local. Two images with the same output carry the same content.
# Usage: sh ci/composition.sh IMAGE   (the image must be present locally)
# Exit status: 0 printed, 1 the image could not be inspected or run, 2 usage.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P)

# Image paths of the rootfs/ files, e.g. /usr/local/bin/soffice.
paths=$(cd "$root/rootfs" && find . -type f | sed 's|^\.||' | LC_ALL=C sort)

config=$(docker image inspect --format '{{json .Config}}' "$image")
echo '## config'
# The org.opencontainers.image.* labels change on every build by design.
printf '%s\n' "$config" | jq -S '{
  User, WorkingDir, Env, Entrypoint, Cmd, ExposedPorts, Volumes,
  Labels: ((.Labels // {}) | with_entries(select(.key | startswith("org.opencontainers.image.") | not)))
}'

# shellcheck disable=SC2086 # one argument per path; the paths have no spaces
docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
  --security-opt no-new-privileges "$image" sh -euc '
    # Each listing goes through a file so that a failing command fails the run.
    echo "## dpkg"
    dpkg-query -W >/tmp/dpkg
    LC_ALL=C sort /tmp/dpkg
    echo "## pip"
    pip freeze --all >/tmp/pip
    LC_ALL=C sort /tmp/pip
    echo "## files"
    { printf "%s\n" "$@"; find /usr/local -type f; } >/tmp/files
    LC_ALL=C sort -u /tmp/files >/tmp/files.sorted
    while IFS= read -r f; do
      if [ -f "$f" ]; then sha256sum "$f"; else echo "absent  $f"; fi
    done </tmp/files.sorted
  ' sh $paths
