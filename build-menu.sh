#!/bin/zsh -f
set -eu
cd "${0:A:h}"
# Always start with a clean bundle. Older builds stored Sony photos inside it.
[[ ! -L build ]] || { echo "Expected a local build directory" >&2; exit 1; }
mkdir -p build
tmp=$(mktemp -d build/.menu.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/XM6 Bar.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ ! -f build/AppIcon.icns || make_icon.swift -nt build/AppIcon.icns || -d "build/XM6 Bar.app/Contents/Resources/Finishes" ]]; then
    swift make_icon.swift "$tmp/AppIcon.iconset"
    iconutil -c icns "$tmp/AppIcon.iconset" -o "$tmp/AppIcon.icns"
    mv "$tmp/AppIcon.icns" build/AppIcon.icns
fi
cp build/AppIcon.icns photos/SHA256SUMS "$app/Contents/Resources/"
cp MenuInfo.plist "$app/Contents/Info.plist"
clang -arch arm64 -arch x86_64 -O2 -Wall -Wextra -fobjc-arc -fblocks -mmacosx-version-min=13.0 menu.m -framework AppKit -framework CoreBluetooth -framework IOBluetooth -framework QuartzCore -o "$app/Contents/MacOS/XM6Bar"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
rm -rf 'build/XM6 Bar.app'
mv "$app" build/
