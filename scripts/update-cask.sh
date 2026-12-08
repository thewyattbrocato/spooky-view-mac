#!/bin/bash
# Sets the version and sha256 in packaging/homebrew/spooky-view.rb.
#
#   scripts/update-cask.sh 1.0.1 <sha256 of SpookyView-1.0.1.dmg>
#
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

[ $# -eq 2 ] || { echo "usage: $0 <version> <sha256>" >&2; exit 2; }
VERSION="$1"
SHA="$2"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "update-cask.sh: bad version: $VERSION" >&2; exit 2; }
[[ "$SHA" =~ ^[0-9a-f]{64}$ ]] || { echo "update-cask.sh: sha256 must be 64 lowercase hex digits" >&2; exit 2; }

CASK="$(cd "$(dirname "$0")/.." && pwd)/packaging/homebrew/spooky-view.rb"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
sed -e "s/^  version \".*\"$/  version \"$VERSION\"/" \
    -e "s/^  sha256 \".*\"$/  sha256 \"$SHA\"/" "$CASK" > "$TMP"
grep -q "^  version \"$VERSION\"$" "$TMP" && grep -q "^  sha256 \"$SHA\"$" "$TMP" \
  || { echo "update-cask.sh: version/sha256 lines not found in $CASK" >&2; exit 1; }
cat "$TMP" > "$CASK"
echo "Updated $CASK to $VERSION"
