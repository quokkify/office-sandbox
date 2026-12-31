#!/bin/sh
# Tests ci/publish.sh against a fake `docker` that answers registry questions
# from FAKE_* variables and records every `imagetools create` call.
# Usage: sh tests/ci-publish.sh
set -u

root=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
mkdir "$work/bin"

cat >"$work/bin/docker" <<'FAKE'
#!/bin/sh
# buildx imagetools <inspect|create> ...
shift 2
verb=$1
shift
case $verb in
  create)
    echo "create $*" >>"$FAKE_LOG"
    ;;
  inspect)
    case $1 in
      --format)
        ref=$3
        case $2 in
          *Image*)
            case $ref in
              *"$MANIFEST_AMD64") arch=amd64 ;;
              *) arch=$FAKE_SECOND_ARCH ;;
            esac
            printf '{"architecture":"%s","config":{"Labels":{"org.opencontainers.image.version":"%s"}}}\n' "$arch" "$FAKE_LABEL" ;;
        esac
        ;;
      --raw)
        case $2 in
          *:office) ;;
          *) case ${FAKE_DATED:-} in
               "") echo "ERROR: $2: not found" >&2; exit 1 ;;
               error) echo "ERROR: i/o timeout" >&2; exit 1 ;;
             esac
             printf '{"manifests":[{"digest":"%s"},{"digest":"%s"}]}\n' "$MANIFEST_AMD64" "$FAKE_DATED"
             exit 0 ;;
        esac
        case ${FAKE_OFFICE:-exists} in
          exists) echo '{}' ;;
          missing) echo "ERROR: $2: not found" >&2; exit 1 ;;
          *) echo "ERROR: i/o timeout" >&2; exit 1 ;;
        esac
        ;;
      *) echo "inspected $1" ;;
    esac
    ;;
esac
FAKE
chmod +x "$work/bin/docker"

image=ghcr.io/example/office
amd=sha256:1111111111111111111111111111111111111111111111111111111111111111
arm=sha256:2222222222222222222222222222222222222222222222222222222222222222
other=sha256:3333333333333333333333333333333333333333333333333333333333333333
version=office-20261220-r7
failures=0

# run NAME EXPECTED_STATUS EXPECTED_CREATES STDERR_OR_LOG_PATTERN VERSION [VAR=VALUE...]
# Every case starts from the same defaults; the trailing assignments override them.
run() {
  name=$1 want_status=$2 want_creates=$3 pattern=$4 case_version=$5
  shift 5
  : >"$work/log"
  env PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FAKE_SECOND_ARCH=arm64 FAKE_LABEL="$version" \
    FAKE_OFFICE=exists FAKE_DATED= MANIFEST_AMD64="$amd" MANIFEST_ARM64="$arm" \
    CHANGED_AMD64=true CHANGED_ARM64=true FORCE=false "$@" \
    sh "$root/ci/publish.sh" "$image" "$case_version" >"$work/out" 2>"$work/err"
  status=$?
  creates=$(grep -c '^create' "$work/log")
  if [ "$status" != "$want_status" ] || [ "$creates" != "$want_creates" ]; then
    echo "FAIL $name: status $status (want $want_status), creates $creates (want $want_creates)"
    sed 's/^/    /' "$work/err"
    failures=$((failures + 1))
    return
  fi
  if [ -n "$pattern" ] && ! grep -q -- "$pattern" "$work/err" "$work/log"; then
    echo "FAIL $name: '$pattern' not found"
    failures=$((failures + 1))
    return
  fi
  echo "ok   $name"
}

unchanged="CHANGED_AMD64=false CHANGED_ARM64=false"
# shellcheck disable=SC2086 # $unchanged is two assignments
{
  run "changed composition publishes both tags" 0 1 "create -t $image:office -t $image:$version $image@$amd $image@$arm" "$version"
  run "a change on one architecture publishes" 0 1 "" "$version" CHANGED_AMD64=false
  run "unchanged composition leaves the tags" 0 0 "" "$version" $unchanged
  run "first publication" 0 1 "" "$version" $unchanged FAKE_OFFICE=missing
  run "first publication that build-test could not compare" 0 1 "" "$version" CHANGED_AMD64=unknown CHANGED_ARM64=unknown FAKE_OFFICE=missing
  run "private package is refused" 1 0 "the package must be public" "$version" CHANGED_ARM64=unknown
  run "force publishes" 0 1 "" "$version" $unchanged FORCE=true
  run "unreadable registry is refused" 1 0 "cannot tell whether" "$version" FAKE_OFFICE=error
  run "force publishes past an unreadable registry" 0 1 "" "$version" FAKE_OFFICE=error FORCE=true
  run "foreign version is refused" 1 0 "unexpected version" "${version#office-}"
  run "version label mismatch is refused" 1 0 "expected amd64 and $version" "$version" FAKE_LABEL=office-20261219-r6
  run "wrong architecture is refused" 1 0 "expected arm64 and $version" "$version" FAKE_SECOND_ARCH=amd64
  run "invalid digest is refused" 1 0 "invalid or missing manifest digest for arm64" "$version" MANIFEST_ARM64=latest
  run "re-run moves only the moving tag" 0 1 "create -t $image:office $image:$version" "$version" FAKE_DATED="$arm"
  run "unreadable dated tag is refused" 1 0 "cannot tell whether $image:$version exists" "$version" FAKE_DATED=error
  run "force does not publish over an unreadable dated tag" 1 0 "cannot tell whether $image:$version exists" "$version" FAKE_DATED=error FORCE=true
  run "dated tag with other images is refused" 1 0 "refusing to move it" "$version" FAKE_DATED="$other"
  run "force does not move a dated tag with other images" 1 0 "refusing to move it" "$version" FAKE_DATED="$other" FORCE=true
}

if [ "$failures" -gt 0 ]; then
  echo "ci-publish: $failures failure(s)" >&2
  exit 1
fi
echo "ci-publish: all passed"
