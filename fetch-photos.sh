#!/bin/zsh -f
# Only a digest-matched image may enter the app.
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
base="${0:A:h}"
dest="${1:?Specify a destination folder}"
mkdir -p "$dest"
scratch=$(mktemp -d "$dest/.fetch.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
typeset -A names
names=(black Black silver Platinum_Silver blue Midnight_Blue pink Sand-pink olive Olive_Gray)
fetch() {
    local color=$1 filename="$1.png" url expected tmp="$scratch/$1.png"
    expected=$(awk -v file="photos/$filename" '$2 == file {print $1}' "$base/photos/SHA256SUMS")
    [[ ${#expected} == 64 ]] || return 1
    if [[ -f "$dest/$filename" && ! -L "$dest/$filename" &&
          "$(shasum -a 256 < "$dest/$filename" | cut -d' ' -f1)" == "$expected" ]]; then
        return 0
    fi
    if [[ "$color" == sandstone ]]; then
        url='https://sony.scene7.com/is/image/sonyglobalsolutions/WH-1000XM6_Primary_image_Sandstone?fmt=png-alpha&wid=800'
    else
        url="https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_${names[$color]}?fmt=png-alpha&wid=800"
    fi
    curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 8 --max-time 25 --retry 1 "$url" -o "$tmp" || return 1
    if [[ "$(shasum -a 256 < "$tmp" | cut -d' ' -f1)" != "$expected" ]]; then
        print -ru2 -- "XM6 Bar: The Sony image for $color has changed."
        return 1
    fi
    mv "$tmp" "$dest/$filename"
}
typeset -a children
for color in black silver blue pink olive sandstone; do
    fetch "$color" &
    children+=($!)
done
failed=0
for child in "${children[@]}"; do
    wait "$child" || failed=1
done
if (( failed )); then
    print -ru2 -- 'XM6 Bar could not download and verify the Sony photos. Check your connection and try again.'
    exit 1
fi
