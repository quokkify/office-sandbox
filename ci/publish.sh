#!/bin/sh
# Publishes the tested per-architecture images as one index under the moving
# tag :office and the immutable tag :office-YYYYMMDD-rN, or leaves both tags
# untouched when the composition did not change.
# Usage: FORCE=true|false sh ci/publish.sh IMAGE VERSION RESULTS_DIR
# VERSION is the run's immutable tag, office-YYYYMMDD-rN, decided once per run.
# RESULTS_DIR holds one result-<arch> directory per architecture, each with the
# files digest, version, published and changed written by the build-test job.
# Exit status: 0 published or nothing to publish, 1 failure, 2 usage.
set -eu

archs='amd64 arm64'

if [ "$#" -ne 3 ]; then
  echo "usage: $0 IMAGE VERSION RESULTS_DIR" >&2
  exit 2
fi
image=$1
version=$2
results=$3
case $version in
  office-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-r[0-9]*) ;;
  *)
    echo "publish: unexpected version: $version" >&2
    exit 1
    ;;
esac

summary() {
  echo "$1"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >>"$GITHUB_STEP_SUMMARY"; fi
}

sources=
reason=
for arch in $archs; do
  dir=$results/result-$arch
  for f in digest version published changed; do
    if [ ! -s "$dir/$f" ]; then
      echo "publish: missing $f for $arch" >&2
      exit 1
    fi
  done
  digest=$(cat "$dir/digest")
  case $digest in
    sha256:*) ;;
    *)
      echo "publish: invalid digest for $arch: $digest" >&2
      exit 1
      ;;
  esac
  # Sanity check: the image was labelled with this run's version.
  if [ "$(cat "$dir/version")" != "$version" ]; then
    echo "publish: the $arch result is not from version $version" >&2
    exit 1
  fi
  sources="$sources $image@$digest"
  if [ "$(cat "$dir/published")" = false ]; then reason=${reason:-":office does not exist yet"}; fi
  if [ "$(cat "$dir/changed")" = true ]; then reason=${reason:-"composition changed on $arch"}; fi
done
if [ "${FORCE:-false}" = true ]; then reason="forced"; fi

if [ -z "$reason" ]; then
  summary "Composition unchanged: :office and the dated tags are left untouched."
  exit 0
fi

# The dated tag is immutable. A re-run of this job finds it pointing at the same
# per-architecture images and only moves :office to it; anything else is refused.
if raw=$(docker buildx imagetools inspect --raw "$image:$version" 2>/dev/null); then
  existing=$(printf '%s\n' "$raw" | jq -r '[.manifests[].digest] | sort | join(" ")')
  # shellcheck disable=SC2086 # split the list of references on purpose
  wanted=$(for s in $sources; do echo "${s#*@}"; done | LC_ALL=C sort | tr '\n' ' ')
  if [ "$existing " != "$wanted" ]; then
    echo "publish: $image:$version already exists with other images; refusing to move it" >&2
    exit 1
  fi
  docker buildx imagetools create -t "$image:office" "$image:$version"
  summary "Re-run: $image:$version already existed; :office now points to it ($reason)."
  exit 0
fi

# shellcheck disable=SC2086 # one argument per source reference
docker buildx imagetools create -t "$image:office" -t "$image:$version" $sources
docker buildx imagetools inspect "$image:$version"
summary "Published $image:$version and moved :office to it ($reason)."
