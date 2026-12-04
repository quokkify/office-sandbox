#!/bin/sh
# Pushes the image in ARCHIVE to IMAGE by digest, without a tag, and proves that
# the registry now holds exactly the recorded image: the archive must carry
# MANIFEST and CONFIG (recorded by build-test before any other code ran), the
# copy must keep every digest (skopeo --preserve-digests), and the registry must
# serve a manifest whose digest is MANIFEST and whose config digest is CONFIG.
# Uses skopeo (preinstalled on the GitHub Ubuntu 24.04 runners) with the
# credentials from `docker login`.
# Usage: sh ci/push-archive.sh ARCHIVE IMAGE MANIFEST CONFIG
# Exit status: 0 pushed and verified, 1 failure, 2 usage.
set -eu

if [ "$#" -ne 4 ]; then
  echo "usage: $0 ARCHIVE IMAGE MANIFEST CONFIG" >&2
  exit 2
fi
archive=$1
image=$2
manifest=$3
config=$4
here=$(cd -P -- "$(dirname -- "$0")" && pwd -P)

recorded=$(printf 'manifest=%s\nconfig=%s' "$manifest" "$config")
found=$(sh "$here/archive-digests.sh" "$archive")
if [ "$found" != "$recorded" ]; then
  echo "push-archive: $archive is not the tested image ($manifest, $config)" >&2
  exit 1
fi

skopeo copy --preserve-digests "oci-archive:$archive" "docker://$image@$manifest"

raw=$(mktemp)
trap 'rm -f "$raw"' EXIT
skopeo inspect --raw "docker://$image@$manifest" >"$raw"
served=sha256:$(sha256sum "$raw" | cut -d' ' -f1)
served_config=$(jq -r '.config.digest' "$raw")
if [ "$served" != "$manifest" ] || [ "$served_config" != "$config" ]; then
  echo "push-archive: the registry serves $served with config $served_config, expected $manifest with $config" >&2
  exit 1
fi
echo "push-archive: $image@$manifest pushed, config $config"
