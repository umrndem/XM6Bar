#!/bin/zsh -f
# Optional artwork lives outside the signed app. Keep every verified finish
# even if another is unavailable. The installer handles a partial result.
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
base="${0:A:h}"
dest="${1:?Specify a destination folder}"
previous="${2:-}"
[[ ! -L "$dest" ]] || exit 1
mkdir -p "$dest"
[[ -O "$dest" && -d "$dest" ]] || exit 1
scratch=$(mktemp -d "$dest/.fetch.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
typeset -A names
names=(black Black silver Platinum_Silver blue Midnight_Blue pink Sand-pink olive Olive_Gray)
verified() {
    [[ -f "$1" && ! -L "$1" && "$(shasum -a 256 < "$1" | cut -d' ' -f1)" == "$2" ]]
}
fetch() {
    local color=$1 filename="$1.png" url expected tmp="$scratch/$1.png" source
    expected=$(awk -v file="photos/$filename" '$2 == file {print $1}' "$base/photos/SHA256SUMS") || return 1
    [[ ${#expected} == 64 ]] || return 1
    [[ ! -L "$dest/$filename" && ! -d "$dest/$filename" ]] || return 1
    verified "$dest/$filename" "$expected" && return 0
    for source in "$previous" "$base/photos"; do
        if [[ -n "$source" ]] && verified "$source/$filename" "$expected"; then
            cp "$source/$filename" "$tmp" && verified "$tmp" "$expected" &&
                mv "$tmp" "$dest/$filename" && return 0
        fi
    done
    if [[ "$color" == sandstone ]]; then
        url='https://sony.scene7.com/is/image/sonyglobalsolutions/WH-1000XM6_Primary_image_Sandstone?fmt=png-alpha&wid=800'
    else
        url="https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_${names[$color]}?fmt=png-alpha&wid=800"
    fi
    curl -q -fsL --proto '=https' --proto-redir '=https' --connect-timeout 5 --max-time 10 --max-filesize 4194304 "$url" -o "$tmp" || return 1
    if ! verified "$tmp" "$expected"; then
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
exit "$failed"
