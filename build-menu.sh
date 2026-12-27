#!/bin/zsh -f
set -eu
cd "${0:A:h}"
app='build/XM6 Bar.app'
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
./fetch-photos.sh "$PWD/photos"
shasum -a 256 -c photos/SHA256SUMS
if [[ ! -f build/AppIcon.icns || make_icon.swift -nt build/AppIcon.icns || photos/black.png -nt build/AppIcon.icns ]]; then
    swift make_icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
mkdir -p "$app/Contents/Resources/Finishes"
for color in black silver blue pink olive sandstone; do
    cp "photos/$color.png" "$app/Contents/Resources/Finishes/$color.png"
done
cp MenuInfo.plist "$app/Contents/Info.plist"
clang -arch arm64 -arch x86_64 -O2 -Wall -Wextra -fobjc-arc -fblocks -mmacosx-version-min=13.0 menu.m -framework AppKit -framework IOBluetooth -framework QuartzCore -o "$app/Contents/MacOS/XM6Bar"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
