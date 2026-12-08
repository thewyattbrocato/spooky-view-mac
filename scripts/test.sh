#!/bin/bash
# Runs the unit tests. The Command Line Tools ship swift-testing outside the
# default search paths, so point the compiler and the test runner at it.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV="$(xcode-select -p)"
FLAGS=()
for FW in "$DEV/Library/Developer/Frameworks" "$DEV/Platforms/MacOSX.platform/Developer/Library/Frameworks"; do
  if [ -d "$FW/Testing.framework" ]; then
    FLAGS+=(-Xswiftc -F -Xswiftc "$FW" -Xlinker -F -Xlinker "$FW" -Xlinker -rpath -Xlinker "$FW")
  fi
done
for LIB in "$DEV/Library/Developer/usr/lib" "$DEV/Platforms/MacOSX.platform/Developer/usr/lib"; do
  if [ -d "$LIB" ]; then
    FLAGS+=(-Xlinker -rpath -Xlinker "$LIB")
  fi
done
cd "$ROOT"
exec swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
