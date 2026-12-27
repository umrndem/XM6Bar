#!/bin/zsh -f
# XM6 Bar uninstaller for local.xm6.wear.menu
emulate -R zsh
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

fail() { print -ru2 -- "XM6 Bar: $*"; exit 1; }
(( EUID != 0 )) || fail 'Run as the signed-in user without sudo.'
[[ "$HOME" == /* && "$HOME" != / && -d "$HOME" && -O "$HOME" ]] || fail 'Invalid home folder.'
label=local.xm6.wear.menu
service="gui/$EUID/$label"
app="$HOME/Applications/XM6 Bar.app"
exe="$app/Contents/MacOS/XM6Bar"
agent="$HOME/Library/LaunchAgents/$label.plist"
cli="$HOME/.local/bin/xm6"
remover="$HOME/.local/bin/uninstall-XM6Bar"
lock="$HOME/.xm6bar.install-lock"

# The installer invokes its own packaged copy for the very same ownership
# checks while it holds the lock. This mode never changes files or services.
check=0
if (( $# )); then
    [[ $# == 1 && "$1" == --check-only ]] || fail 'Usage: uninstall-XM6Bar'
    check=1
else
    mkdir "$lock" 2>/dev/null || fail "Another operation is in progress. Check $lock."
    trap 'rmdir "$lock"' EXIT
fi

for file in "$app" "$cli" "$remover" "$agent"; do
    [[ ! -L "$file" && ( ! -e "$file" || -O "$file" ) ]] || fail "Unsafe destination: $file"
done
if [[ -e "$app" ]]; then
    [[ -d "$app" && -f "$exe" && ! -L "$exe" &&
       "$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")" == XM6Bar ]] &&
       codesign --verify --strict -R '=identifier "local.xm6.wear.menu"' "$app" ||
       fail "Unrecognized or modified app: $app"
fi
if [[ -e "$cli" ]]; then
    [[ -f "$cli" ]] && codesign --verify --strict -R '=identifier "local.xm6.wearmonitor"' "$cli" ||
        fail "Unrecognized command: $cli"
fi
if [[ -e "$remover" ]]; then
    [[ -f "$remover" && "$(head -n 2 "$remover")" == $'#!/bin/zsh -f\n# XM6 Bar uninstaller for local.xm6.wear.menu' ]] ||
        fail "Unrecognized command: $remover"
fi
if [[ -e "$agent" ]]; then
    [[ -f "$agent" && "$(plutil -extract Label raw "$agent")" == "$label" &&
       "$(plutil -extract ProgramArguments raw -expect array "$agent")" == 1 &&
       "$(plutil -extract ProgramArguments.0 raw "$agent")" == "$exe" ]] ||
        fail "A different startup item uses $agent"
    if plutil -type Program "$agent" >/dev/null 2>&1; then
        fail "Unexpected Program override in $agent"
    fi
fi
loaded=0
if job="$(launchctl print "$service" 2>/dev/null)"; then
    program="$(print -r -- "$job" | sed -nE 's/^[[:space:]]*program = //p' | head -n 1)"
    origin="$(print -r -- "$job" | sed -nE 's/^[[:space:]]*path = //p' | head -n 1)"
    [[ -f "$agent" && "$program" == "$exe" && "$origin" == "$agent" ]] ||
        fail "A different startup item is using $label."
    loaded=1
fi
if (( check )); then
    print -r -- "$loaded"
    exit 0
fi
if (( loaded )); then
    launchctl bootout "$service" || fail 'Could not stop the menu bar app. No files removed.'
fi
rm -f "$agent" "$cli"
rm -rf "$app"
rm -f "$remover"
print -r -- 'XM6 Bar removed. Saved profiles, preferences and cached headphone photos were kept.'
