#!/bin/bash
# This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
# Mac contributors. This program is free software under the GNU GPL v3.0 or
# later, WITHOUT ANY WARRANTY; see the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds build/SpookyView.app (ad-hoc signed, not notarized) and
# build/SpookyView-<version>.dmg with only the Command Line Tools (no Xcode).
#
#   scripts/build.sh            # universal (arm64 + x86_64) when possible
#   ARCHS=arm64 scripts/build.sh          # only these; fails if one cannot be built
#   BUNDLE_ID=org.example.SpookyView scripts/build.sh
#   SKIP_TESTS=1 scripts/build.sh
#
# The app name and version come from Sources/SpookyCore/AppInfo.swift.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APPINFO="Sources/SpookyCore/AppInfo.swift"
NAME="$(sed -n 's/^ *public static let name = "\(.*\)"$/\1/p' "$APPINFO")"
VERSION="$(sed -n 's/^ *public static let version = "\(.*\)"$/\1/p' "$APPINFO")"
[ -n "$NAME" ] && [ -n "$VERSION" ] || { echo "build.sh: cannot read name/version from $APPINFO" >&2; exit 1; }
BUNDLE_ID="${BUNDLE_ID:-org.spookyviewformac.SpookyView}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
ARCHS_REQUESTED="${ARCHS:+1}"
ARCHS="${ARCHS:-arm64 x86_64}"
MIN_MACOS="14.0"

OUT="$ROOT/build"
APP="$OUT/SpookyView.app"
DMG="$OUT/SpookyView-$VERSION.dmg"
WORK="$OUT/work"

echo "==> $NAME $VERSION ($BUNDLE_ID), archs: $ARCHS"
rm -rf "$APP" "$DMG" "$WORK"
mkdir -p "$WORK"

if [ "${SKIP_TESTS:-0}" != "1" ]; then
  echo "==> Running unit tests"
  "$ROOT/scripts/test.sh"
fi

# 1. Compile one slice per architecture, then merge with lipo. Each architecture has
# its own scratch folder: newer Swift versions put every architecture's product at the
# same path, so in a shared folder the second build would overwrite the first. It also
# lets the slices compile at the same time.
SCRATCH="$ROOT/.build/slices"
PIDS=()
for ARCH in $ARCHS; do
  echo "==> Compiling for $ARCH"
  swift build -c release --arch "$ARCH" --product SpookyView --scratch-path "$SCRATCH/$ARCH" \
    > "$WORK/build-$ARCH.log" 2>&1 &
  PIDS+=($!)
done
SLICES=()
I=0
for ARCH in $ARCHS; do
  if wait "${PIDS[$I]}"; then
    SLICE="$WORK/SpookyView-$ARCH"
    cp "$(swift build -c release --arch "$ARCH" --scratch-path "$SCRATCH/$ARCH" --show-bin-path)/SpookyView" "$SLICE"
    [ "$(lipo -archs "$SLICE")" = "$ARCH" ] || { echo "build.sh: expected a $ARCH binary, got: $(lipo -archs "$SLICE")" >&2; exit 1; }
    SLICES+=("$SLICE")
  else
    cat "$WORK/build-$ARCH.log" >&2
    # An architecture that was asked for by name must not go missing silently.
    if [ "$ARCHS_REQUESTED" = "1" ]; then
      echo "build.sh: $ARCH build failed" >&2
      exit 1
    fi
    echo "build.sh: warning: $ARCH build failed; continuing without it" >&2
  fi
  I=$((I + 1))
done
[ ${#SLICES[@]} -gt 0 ] || { echo "build.sh: no architecture built" >&2; exit 1; }

# 2. Icons from the original Spooky View art.
echo "==> Generating icons"
swift "$ROOT/scripts/make-icons.swift" "$ROOT/Assets/spookyview.ico" "$ROOT/Assets/spooky-view-logo.svg" "$WORK"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$WORK/AppIcon.icns"

# 3. Assemble the bundle.
echo "==> Assembling $APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/nl.lproj"
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/SpookyView"
echo "    Architectures: $(lipo -archs "$APP/Contents/MacOS/SpookyView")"
cp "$WORK/AppIcon.icns" "$WORK/MenuBarIcon.png" "$APP/Contents/Resources/"
cp "$ROOT/LICENSE" "$ROOT/NOTICE" "$APP/Contents/Resources/"

xml_escape() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
NAME_XML="$(printf '%s' "$NAME" | xml_escape)"
COPYRIGHT="Spooky View (c) 2022 Martijn van Antwerpen. macOS port (c) 2026 Spooky View for Mac contributors. GPL-3.0-or-later."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>nl</string></array>
  <key>CFBundleExecutable</key><string>SpookyView</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>$NAME_XML</string>
  <key>CFBundleDisplayName</key><string>$NAME_XML</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>$COPYRIGHT</string>
</dict>
</plist>
PLIST
for LANG_DIR in en nl; do
  printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$NAME" "$NAME" \
    > "$APP/Contents/Resources/$LANG_DIR.lproj/InfoPlist.strings"
done
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# 4. Ad-hoc signature (no Developer ID; users approve it with "Open Anyway").
echo "==> Signing ad hoc"
codesign --force --sign - --timestamp=none --options runtime "$APP"
codesign --verify --strict --verbose=1 "$APP"

# 5. Disk image: app, Applications link, license, notice, readme and full source.
echo "==> Creating $DMG"
STAGE="$WORK/dmg"
mkdir -p "$STAGE/Source"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/LICENSE" "$STAGE/LICENSE.txt"
cp "$ROOT/NOTICE" "$STAGE/NOTICE.txt"
cp "$ROOT/README.md" "$STAGE/README.md"
# Corresponding source (GPL-3.0 section 6): every tracked or new, non-ignored
# file of this checkout, including these build scripts.
SRC_NAME="SpookyView-$VERSION-source"
mkdir -p "$WORK/$SRC_NAME"
git -C "$ROOT" ls-files -z --cached --others --exclude-standard \
  | while IFS= read -r -d '' FILE; do
      [ -e "$ROOT/$FILE" ] || continue
      mkdir -p "$WORK/$SRC_NAME/$(dirname "$FILE")"
      cp -p "$ROOT/$FILE" "$WORK/$SRC_NAME/$FILE"
    done
tar -C "$WORK" -czf "$STAGE/Source/$SRC_NAME.tar.gz" "$SRC_NAME"
hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
hdiutil verify -quiet "$DMG"

rm -rf "$WORK"
echo "==> Done"
echo "    App: $APP"
echo "    DMG: $DMG"
