#!/bin/zsh -f
set -eu
cd "${0:A:h}"
export COPYFILE_DISABLE=1
make test check-menu
mkdir -p dist
tmp=$(mktemp -d "${TMPDIR:-/tmp}/XM6Bar.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
folder="$tmp/XM6Bar"
app="$folder/XM6 Bar.app"
mkdir -p "$folder/photos"
ditto 'build/XM6 Bar.app' "$app"
cp xm6 install.sh uninstall.sh fetch-photos.sh LICENSE DEVELOPMENT.md ASSETS.md "$folder/"
printf '%s\n' 'XM6 Bar • macOS 13 or later' 'In Terminal, run ./install.sh from this folder. No sudo is needed.' 'See https://github.com/umrndem/XM6Bar for setup and removal.' > "$folder/README.txt"
cp photos/SHA256SUMS "$folder/photos/"
cmp photos/SHA256SUMS "$app/Contents/Resources/SHA256SUMS"
codesign --verify --all-architectures --strict -R '=identifier "local.xm6.wear.menu"' "$app"
codesign --verify --all-architectures --strict -R '=identifier "local.xm6.wearmonitor"' "$folder/xm6"
for executable in "$app/Contents/MacOS/XM6Bar" "$folder/xm6"; do
    archs=" $(lipo -archs "$executable") "
    [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || { echo "Universal build required" >&2; exit 1; }
done
(cd "$folder" && shasum -a 256 'XM6 Bar.app'/Contents/**/*(.) \
    xm6 install.sh uninstall.sh fetch-photos.sh photos/SHA256SUMS > PAYLOAD.sha256)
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
curl -q -fLsS --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 120 \
    "https://github.com/umrndem/XM6Bar/releases/download/v$version/XM6Bar.zip" -o XM6Bar.zip
printf '%s  XM6Bar.zip\n' "$expected" | shasum -a 256 -c -
ditto -x -k XM6Bar.zip .
./XM6Bar/install.sh
END
chmod +x get.sh
echo "Release v$version is ready in dist."
