#!/bin/zsh -f
# Run from the extracted release or after building the application locally.
emulate -R zsh
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077

fail() { print -ru2 -- "XM6 Bar: $*"; exit 1; }
(( $# == 0 )) || fail 'Usage: ./install.sh'
(( EUID != 0 )) || fail 'Run as the signed-in user without sudo.'
(( $(sw_vers -productVersion | cut -d . -f 1) >= 13 )) || fail 'XM6 Bar requires macOS 13 or later.'
[[ "$HOME" == /* && "$HOME" != / && -d "$HOME" && -O "$HOME" ]] || fail 'Invalid home folder.'
base="${0:A:h}"
if [[ -e "$base/PAYLOAD.sha256" || -d "$base/XM6 Bar.app" ]]; then
    (cd "$base" && shasum -a 256 -c PAYLOAD.sha256) || fail 'Release checksum verification failed.'
    sourceApp="$base/XM6 Bar.app"
else
    sourceApp="$base/build/XM6 Bar.app"
fi
label=local.xm6.wear.menu
domain="gui/$EUID"
service="$domain/$label"
app="$HOME/Applications/XM6 Bar.app"
exe="$app/Contents/MacOS/XM6Bar"
agent="$HOME/Library/LaunchAgents/$label.plist"
cli="$HOME/.local/bin/xm6"
remover="$HOME/.local/bin/uninstall-XM6Bar"
lock="$HOME/.xm6bar.install-lock"
[[ -d "$sourceApp" && ! -L "$sourceApp" && -f "$base/xm6" && ! -L "$base/xm6" &&
   -f "$base/uninstall.sh" && ! -L "$base/uninstall.sh" ]] ||
    fail 'Extract the entire release, or run make menu in the source directory first.'
[[ "$(head -n 2 "$base/uninstall.sh")" == $'#!/bin/zsh -f\n# XM6 Bar uninstaller for local.xm6.wear.menu' ]] ||
    fail 'The matching uninstall.sh is missing.'
launchctl print "$domain" >/dev/null 2>&1 || fail 'Sign in to macOS and run this from your own session.'

verifyCode() {
    [[ -f "$1/Contents/MacOS/XM6Bar" && -x "$1/Contents/MacOS/XM6Bar" &&
       ! -L "$1/Contents/MacOS/XM6Bar" &&
       "$(plutil -extract CFBundleExecutable raw "$1/Contents/Info.plist")" == XM6Bar ]] &&
    codesign --verify --all-architectures --strict -R '=identifier "local.xm6.wear.menu"' "$1" &&
    codesign --verify --all-architectures --strict -R '=identifier "local.xm6.wearmonitor"' "$2" ||
        fail 'Application or command signature check failed.'
}

work=''
swapping=0
stopped=0
starting=0
committed=0
targets=("$app" "$cli" "$remover" "$agent")
finishInstall() {
    local rc=$1 i recovery=0
    trap - EXIT
    trap '' INT TERM HUP
    set +e
    if (( ! committed )); then
        if (( starting )) && launchctl print "$service" >/dev/null 2>&1; then
            launchctl bootout "$service" || recovery=1
        fi
        if (( swapping )); then
            # A missing staged file was moved into place. Undo replacements
            # in reverse order and retain all backups on any restore failure.
            for i in 4 3 2 1; do
                if [[ ! -e "${staged[i]}" && -e "${targets[i]}" ]]; then
                    mv "${targets[i]}" "${staged[i]}" || recovery=1
                fi
                if [[ -e "$work/old-$i" ]]; then
                    [[ ! -e "${targets[i]}" && ! -L "${targets[i]}" ]] &&
                        mv "$work/old-$i" "${targets[i]}" || recovery=1
                fi
            done
        fi
        if (( stopped && ! recovery )); then
            launchctl bootstrap "$domain" "$agent" || recovery=1
        fi
    fi
    if (( recovery )); then
        print -ru2 -- "Manual recovery needed. Kept the installation backup at $work"
        rc=1
    elif [[ -n "$work" ]]; then
        rm -rf "$work"
    fi
    rmdir "$lock"
    exit "$rc"
}

mkdir "$lock" 2>/dev/null || fail "Another operation is in progress. Check $lock."
trap 'finishInstall "$?"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
work="$(mktemp -d "$HOME/.xm6bar.XXXXXXXX")"
staged=("$work/XM6 Bar.app" "$work/xm6" "$work/uninstall-XM6Bar" "$work/$label.plist")
ditto "$sourceApp" "${staged[1]}"
install -m 700 "$base/xm6" "${staged[2]}"
install -m 700 "$base/uninstall.sh" "${staged[3]}"
verifyCode "${staged[1]}" "${staged[2]}"
plist="${staged[4]}"
plutil -create xml1 "$plist"
plutil -insert Label -string "$label" "$plist"
plutil -insert ProgramArguments -array "$plist"
plutil -insert ProgramArguments.0 -string "$exe" "$plist"
plutil -insert RunAtLoad -bool YES "$plist"
plutil -insert KeepAlive -dictionary "$plist"
plutil -insert KeepAlive.SuccessfulExit -bool NO "$plist"
plutil -insert ThrottleInterval -integer 8 "$plist"
plutil -insert LimitLoadToSessionType -string Aqua "$plist"
plutil -insert ProcessType -string Interactive "$plist"
plutil -lint -s "$plist"
chmod 600 "$plist"

mkdir -p "${app:h}" "${cli:h}" "${agent:h}"
loaded="$(/bin/zsh -f "${staged[3]}" --check-only)"
[[ "$loaded" == 0 || "$loaded" == 1 ]] || fail 'Destination check failed.'
# Keep the app sealed. Reuse verified artwork from an older installation before
# replacing it and let the app use its built-in artwork if the CDN is offline.
artwork="$HOME/Library/Application Support/XM6 Bar/Finishes"
if [[ -L "${artwork:h}" || -L "$artwork" ]] ||
   ! "$base/fetch-photos.sh" "$artwork" "$app/Contents/Resources/Finishes"; then
    print -ru2 -- 'XM6 Bar: Some optional Sony photos are unavailable. Installation will continue.'
fi
if [[ "$loaded" == 1 ]]; then
    launchctl bootout "$service" || fail 'Could not stop the existing app.'
    stopped=1
fi
swapping=1
for i in 1 2 3 4; do
    if [[ -e "${targets[i]}" ]]; then
        mv "${targets[i]}" "$work/old-$i"
    fi
    mv "${staged[i]}" "${targets[i]}"
done
verifyCode "$app" "$cli"
starting=1
launchctl bootstrap "$domain" "$agent" || fail 'Could not register XM6 Bar. Rolling back.'
previousPID=''
for i in {1..25}; do
    sleep .2
    pid="$(launchctl print "$service" 2>/dev/null | sed -nE 's/^[[:space:]]*pid = ([0-9]+)$/\1/p' | head -n 1)"
    if [[ -n "$pid" && "$pid" == "$previousPID" ]]; then
        committed=1
        break
    fi
    previousPID="$pid"
done
(( committed )) || fail 'XM6 Bar did not start. Rolling back.'
print -r -- "Installed $app. It starts at login and appears when your headphones connect."
print -r -- 'Terminal: ~/.local/bin/xm6'
print -r -- 'Uninstall: ~/.local/bin/uninstall-XM6Bar'
