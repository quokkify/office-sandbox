#!/bin/sh
# Prints the composition of an image: the image settings that belong to the
# contract, the Dockerfile instructions that built it, Debian packages
# (dpkg-query -W), Python packages (pip freeze), and the mode, owner and sha256
# of everything under /usr/local, where rootfs/ puts its files. Two images with
# the same output carry the same content.
# Usage: sh ci/composition.sh IMAGE   (the image must be present locally)
# Exit status: 0 printed, 1 the image could not be inspected or run, 2 usage.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1

config=$(docker image inspect --format '{{json .Config}}' "$image")
echo '## config'
# The org.opencontainers.image.* labels change on every build by design.
printf '%s\n' "$config" | jq -S '{
  User, WorkingDir, Env, Entrypoint, Cmd, ExposedPorts, Volumes,
  Labels: ((.Labels // {}) | with_entries(select(.key | startswith("org.opencontainers.image.") | not)))
}'

# A RUN instruction can change any path, so the instructions count as content.
echo '## instructions'
docker history --no-trunc --format '{{.CreatedBy}}' "$image"

# Everything is listed from the image, not from the checkout: a file that a
# commit removed must be missing from one of the two compositions.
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
    find /usr/local -printf "%M %U:%G %p %l\n" >/tmp/tree
    LC_ALL=C sort -k 3 /tmp/tree
    find /usr/local -type f -exec sha256sum {} + >/tmp/files
    LC_ALL=C sort -k 2 /tmp/files
  '
