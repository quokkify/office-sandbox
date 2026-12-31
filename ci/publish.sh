#!/bin/sh
# Publishes the two images already pushed by digest as one index under the
# moving tag :office and the immutable tag :office-YYYYMMDD-rN, or leaves both
# tags untouched when nothing changed.
# Usage: sh ci/publish.sh IMAGE VERSION
# Environment (from the build-test job and the workflow):
#   MANIFEST_AMD64, MANIFEST_ARM64  manifest digests pushed by push-archive.sh
#   CHANGED_AMD64, CHANGED_ARM64    true|false|unknown from composition-diff.sh
#   FORCE                           true publishes regardless of the composition
# Needs `docker login` to the registry. Exit status: 0 published or nothing to
# publish, 1 failure (nothing tagged), 2 usage.
set -eu

if [ "$#" -ne 2 ]; then
  echo "usage: $0 IMAGE VERSION" >&2
  exit 2
fi
image=$1
version=$2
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

# not_found REFERENCE ERROR: whether ERROR is the registry's definite answer
# that REFERENCE does not exist, and not a network or permission problem.
not_found() {
  case $2 in
    *"$1: not found"* | *"manifest unknown"* | *"MANIFEST_UNKNOWN"*) return 0 ;;
  esac
  return 1
}

# The images themselves must say what the tag will say: a consumer reads the
# version label to name the image it runs and to roll back to it.
sources=
changed=false
unknown=
for arch in amd64 arm64; do
  case $arch in
    amd64) manifest=${MANIFEST_AMD64:-} state=${CHANGED_AMD64:-} ;;
    arm64) manifest=${MANIFEST_ARM64:-} state=${CHANGED_ARM64:-} ;;
  esac
  case $manifest in
    sha256:[0-9a-f]*) ;;
    *)
      echo "publish: invalid or missing manifest digest for $arch: $manifest" >&2
      exit 1
      ;;
  esac
  config=$(docker buildx imagetools inspect --format '{{json .Image}}' "$image@$manifest")
  label=$(printf '%s\n' "$config" | jq -r '.config.Labels["org.opencontainers.image.version"] // ""')
  platform=$(printf '%s\n' "$config" | jq -r '.architecture')
  if [ "$label" != "$version" ] || [ "$platform" != "$arch" ]; then
    echo "publish: $image@$manifest is $platform with version label '$label', expected $arch and $version" >&2
    exit 1
  fi
  sources="$sources $image@$manifest"
  case $state in
    true) changed=true ;;
    false) ;;
    *) unknown="$unknown $arch" ;;
  esac
done

# Whether :office exists is asked with the write credentials after this run
# pushed into the package, so a missing tag is a definite "not found" (ghcr.io
# answers "denied" only for a package that was never pushed).
if err=$(docker buildx imagetools inspect --raw "$image:office" 2>&1 >/dev/null); then
  exists=true
elif not_found "$image:office" "$err"; then
  exists=false
elif [ "${FORCE:-false}" = true ]; then
  # force is the documented way out when the registry answers something
  # unexpected; it still goes through every check above and below.
  echo "publish: warning: cannot tell whether $image:office exists, publishing because of force: $err" >&2
  exists=unknown
else
  echo "publish: cannot tell whether $image:office exists: $err" >&2
  exit 1
fi

if [ "${FORCE:-false}" = true ]; then
  reason=forced
elif [ "$exists" = false ]; then
  reason=":office does not exist yet"
elif [ -n "$unknown" ]; then
  echo "publish: $image:office exists, but build-test could not read it anonymously to compare (${unknown# }); the package must be public" >&2
  exit 1
elif [ "$changed" = true ]; then
  reason="composition changed"
else
  summary "Composition unchanged: :office and the dated tags are left untouched."
  exit 0
fi

# The dated tag is immutable. A re-run of this job finds it pointing at the same
# per-architecture images and only moves :office to it; anything else is refused,
# also with force: creating a tag that may exist could move it.
if err=$(docker buildx imagetools inspect --raw "$image:$version" 2>&1 >/dev/null); then
  raw=$(docker buildx imagetools inspect --raw "$image:$version")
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
elif ! not_found "$image:$version" "$err"; then
  echo "publish: cannot tell whether $image:$version exists: $err" >&2
  exit 1
fi

# shellcheck disable=SC2086 # one argument per source reference
docker buildx imagetools create -t "$image:office" -t "$image:$version" $sources
docker buildx imagetools inspect "$image:$version"
summary "Published $image:$version and moved :office to it ($reason)."
