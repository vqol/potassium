#!/bin/bash
# swift test, but it also works when only the Command Line Tools are installed
set -euo pipefail
cd "$(dirname "$0")/.."
dev="$(xcode-select -p)"
extra=()
if [[ -d "$dev/Library/Developer/Frameworks/Testing.framework" ]]; then
  f="$dev/Library/Developer/Frameworks"; l="$dev/Library/Developer/usr/lib"
  extra=(-Xswiftc -F -Xswiftc "$f" -Xlinker -F -Xlinker "$f" -Xlinker -rpath -Xlinker "$f" -Xlinker -rpath -Xlinker "$l")
fi
exec swift test --build-path .build/tests ${extra[@]+"${extra[@]}"} "$@"
