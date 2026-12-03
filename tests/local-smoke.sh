#!/bin/sh
# Local smoke check of the image contract. Usage: sh tests/local-smoke.sh <image>
set -u

if [ $# -ne 1 ]; then
  echo "usage: $0 <image>" >&2
  exit 2
fi
image=$1

if ! docker image inspect "$image" >/dev/null 2>&1; then
  echo "FAIL: image not found: $image" >&2
  exit 1
fi

failures=0

# Launcher flags; uid 12345 has no passwd entry on purpose.
run() {
  docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
    --security-opt no-new-privileges --user 12345:12345 "$image" "$@"
}

check() {
  name=$1
  shift
  if "$@"; then
    echo "ok   $name"
  else
    echo "FAIL $name" >&2
    failures=$((failures + 1))
  fi
}

check "python imports" run python -c "import openpyxl, docx, pptx, pypdf"
check "python3 alias" run python3 -c "import sys"

check "soffice resolves to wrapper" sh -c \
  "[ \"\$(docker run --rm --network none --user 12345:12345 '$image' sh -c 'command -v soffice')\" = /usr/local/bin/soffice ]"

check "docx to pdf under uid without passwd entry" run sh -c '
  python -c "import docx; d = docx.Document(); d.add_paragraph(\"smoke\"); d.save(\"/tmp/in.docx\")" &&
  soffice --convert-to pdf --outdir /tmp/o /tmp/in.docx >/dev/null 2>&1 &&
  [ -f /tmp/o/in.pdf ]'

check "no java packages" sh -c \
  "[ \"\$(docker run --rm --user 12345:12345 '$image' sh -c \"dpkg -l | grep -c -i -E 'jre|jdk'\")\" = 0 ]"

check "no profile left in /tmp" run sh -c '
  python -c "import docx; d = docx.Document(); d.save(\"/tmp/in.docx\")" &&
  soffice --convert-to pdf --outdir /tmp/o /tmp/in.docx >/dev/null 2>&1 &&
  [ -z "$(find /tmp -mindepth 1 -maxdepth 1 \( -name "soffice-profile.*" -o -name .config -o -name libreoffice \))" ]'

check "soffice returns non-zero for a missing input" run sh -c '
  ! soffice --convert-to pdf --outdir /tmp/o /tmp/does-not-exist.docx >/dev/null 2>&1'

check "office-selftest" run office-selftest

if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed" >&2
  exit 1
fi
echo "all checks passed"
