#!/bin/zsh -f
set -eu
cd "${0:A:h}"
export COPYFILE_DISABLE=1
make test check-menu
mkdir -p dist
tmp=$(mktemp -d "${TMPDIR:-/tmp}/XM6Bar.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
folder="$tmp/XM6Bar"
app='build/XM6 Bar.app'
mkdir -p "$folder/payload/Contents/MacOS" "$folder/payload/Contents/_CodeSignature" "$folder/photos"
cp "$app/Contents/MacOS/XM6Bar" "$folder/payload/Contents/MacOS/"
cp "$app/Contents/Info.plist" "$folder/payload/Contents/"
cp "$app/Contents/_CodeSignature/CodeResources" "$folder/payload/Contents/_CodeSignature/"
cp xm6 install.sh uninstall.sh fetch-photos.sh LICENSE README.md DEVELOPMENT.md ASSETS.md "$folder/"
cp photos/SHA256SUMS "$folder/photos/"
shasum -a 256 < "$app/Contents/Resources/AppIcon.icns" | cut -d' ' -f1 > "$folder/icon.sha256"
# A compiled helper lets the installer render the icon without developer tools.
for arch in arm64 x86_64; do
    xcrun swiftc -target "${arch}-apple-macosx13.0" -O -module-name XM6BarIcon make_icon.swift -o "$tmp/icon-$arch"
done
lipo -create "$tmp/icon-arm64" "$tmp/icon-x86_64" -output "$folder/icon-tool"
codesign --force --sign - --identifier local.xm6.bar.icon "$folder/icon-tool"
for color in black silver blue pink olive sandstone; do
    cmp "photos/$color.png" "$app/Contents/Resources/Finishes/$color.png"
done
codesign --verify --strict "$app"
codesign --verify --strict "$folder/xm6"
codesign --verify --strict "$folder/icon-tool"
for executable in "$folder/payload/Contents/MacOS/XM6Bar" "$folder/xm6" "$folder/icon-tool"; do
    archs=" $(lipo -archs "$executable") "
    [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || { echo "Universal build required" >&2; exit 1; }
done
(cd "$folder" && shasum -a 256 payload/Contents/{MacOS/XM6Bar,Info.plist,_CodeSignature/CodeResources} \
    xm6 icon-tool icon.sha256 fetch-photos.sh photos/SHA256SUMS > PAYLOAD.sha256)
ditto -c -k --norsrc --noextattr --keepParent "$folder" "$tmp/XM6Bar.zip"
mv "$tmp/XM6Bar.zip" dist/
cd dist
shasum -a 256 XM6Bar.zip > XM6Bar.zip.sha256
version=$(plutil -extract CFBundleShortVersionString raw ../MenuInfo.plist)
echo '#!/bin/zsh -f' > get.sh
printf 'expected="%s"\n' "$(cut -d' ' -f1 XM6Bar.zip.sha256)" >> get.sh
printf 'version="%s"\n' "$version" >> get.sh
cat >> get.sh <<'END'
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
tmp=$(mktemp -d "${TMPDIR:-/tmp}/XM6Bar.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
curl -q -fLsS --proto '=https' --proto-redir '=https' "https://github.com/umrndem/XM6Bar/releases/download/v$version/XM6Bar.zip" -o XM6Bar.zip
printf '%s  XM6Bar.zip\n' "$expected" | shasum -a 256 -c -
ditto -x -k XM6Bar.zip .
./XM6Bar/install.sh
END
chmod +x get.sh
echo "Release v$version is ready in dist."
