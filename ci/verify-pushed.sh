#!/bin/sh
# Proves that the image pushed by digest is the image that was tested: both
# must have the same layers (the uncompressed layer digests, rootfs.diff_ids).
# Usage: sh ci/verify-pushed.sh LOCAL_IMAGE REMOTE_REF
#   REMOTE_REF is a single-platform manifest, e.g. ghcr.io/owner/name@sha256:...
# Exit status: 0 same layers, 1 different or not readable, 2 usage.
set -eu

if [ "$#" -ne 2 ]; then
  echo "usage: $0 LOCAL_IMAGE REMOTE_REF" >&2
  exit 2
fi

local_layers=$(docker image inspect --format '{{json .RootFS.Layers}}' "$1" | jq -c .)
remote_layers=$(docker buildx imagetools inspect --format '{{json .Image}}' "$2" | jq -c .rootfs.diff_ids)
if [ -z "$local_layers" ] || [ "$local_layers" = null ] || [ "$local_layers" != "$remote_layers" ]; then
  echo "verify-pushed: $2 does not have the layers of the tested image $1" >&2
  exit 1
fi
echo "verify-pushed: $2 has the layers of the tested image"
