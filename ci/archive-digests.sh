#!/bin/sh
# Prints the manifest and config digests of the single image in an archive
# written by the BuildKit docker exporter (a tar that is both a `docker load`
# archive and an OCI image layout), after checking the manifest blob against
# its digest. The config digest covers the image settings and the layer list.
# Usage: sh ci/archive-digests.sh ARCHIVE
# Output: two lines, manifest=sha256:... and config=sha256:...
# Exit status: 0 printed, 1 not a single-image archive or a digest mismatch, 2 usage.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 ARCHIVE" >&2
  exit 2
fi
archive=$1

count=$(tar -xOf "$archive" index.json | jq '.manifests | length')
if [ "$count" != 1 ]; then
  echo "archive-digests: expected one image in $archive, found $count" >&2
  exit 1
fi
manifest=$(tar -xOf "$archive" index.json | jq -r '.manifests[0].digest')
case $manifest in
  sha256:[0-9a-f]*) ;;
  *)
    echo "archive-digests: invalid manifest digest: $manifest" >&2
    exit 1
    ;;
esac
blob=blobs/sha256/${manifest#sha256:}
actual=sha256:$(tar -xOf "$archive" "$blob" | sha256sum | cut -d' ' -f1)
if [ "$actual" != "$manifest" ]; then
  echo "archive-digests: manifest blob does not match $manifest" >&2
  exit 1
fi
config=$(tar -xOf "$archive" "$blob" | jq -r '.config.digest')
case $config in
  sha256:[0-9a-f]*) ;;
  *)
    echo "archive-digests: invalid config digest: $config" >&2
    exit 1
    ;;
esac
echo "manifest=$manifest"
echo "config=$config"
