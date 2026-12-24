#!/bin/bash
# Installs potassium, or updates it if you already have it.
#
#   curl -fsSL https://raw.githubusercontent.com/vqol/potassium/main/install.sh | bash
#
# What it does, in order:
#   1. checks for macOS 26 or later on Apple silicon
#   2. checks for Apple's developer tools, and offers to install them
#   3. downloads the source (the latest release, or the newest if there isn't one) and builds it on this Mac
#   4. signs it with a certificate it makes once, so macOS remembers your permissions
#   5. moves it to Applications and opens it
#
# It never asks for sudo. To build the copy you already have: ./install.sh --here
# For plain text with nothing moving: --plain
set -euo pipefail

repo="vqol/potassium"
work="" job="" live="" frame=0 rows=0 now=0 note="" began=$SECONDS
names=("your mac" "developer tools" "getting the source" "building" "moving in")
facts=("" "" "" "" "")

say() { [ -n "$live" ] || printf '%s\n' "$*"; }
stop() {
  # in the background there's no screen to draw on, so leave a note for the part that has one
  if [ -n "${behind:-}" ]; then printf '%s\n' "$*" >"$work/why"; exit 1; fi
  curtain; printf '\n%s\n' "$*" >&2; exit 1
}

# ---- the moving part. only on a real terminal, and --plain or NO_COLOR turns it off

can_draw() {
  [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ] || return 1
  case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *UTF-8*|*utf8*) ;; *) return 1 ;; esac
  local size; size=$(stty size </dev/tty 2>/dev/null) || return 1
  [ "${size##* }" -ge 62 ] && [ "${size%% *}" -ge 16 ]
}
raise() { if can_draw; then live=1; printf '\033[?25l\033[?7l'; fi; }
curtain() { if [ -n "$live" ]; then live=""; printf '\033[0m\033[?7h\033[?25h'; fi; }

# a line with light running along it
wave() {
  local i d g out="   "
  for ((i = 0; i < 54; i++)); do
    d=$(( (i * 2 - frame * 3 + 6000 + $1) % 108 )); [ "$d" -le 54 ] || d=$((108 - d))
    g=$((236 + (54 - d) * 19 / 54)); [ "$d" -gt 34 ] && g=236
    out+=$'\033[38;5;'"${g}m─"
  done
  printf '%s\033[0m\033[K\n' "$out"
}

draw() {
  [ -n "$live" ] || return 0
  local i b=$((frame % 46)) dim=$'\033[38;5;242m' mid=$'\033[38;5;248m' hi=$'\033[1;38;5;255m' off=$'\033[0m' spin=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
  [ "$rows" -eq 0 ] || printf '\033[%dA\r' "$rows"
  printf '\033[K\n'
  if [ "$b" -eq 20 ] || [ "$b" -eq 21 ] || [ "$b" -eq 25 ]; then
    printf '\033[K\n   %s▀▀▀▀▀▀ ▀▀▀▀▀▀%s    %spotassium%s\033[K\n                    %s%s%s\033[K\n' "$hi" "$off" "$hi" "$off" "$dim" "$note" "$off"
  else
    printf '   %s▀█▀▀█▀ ▀█▀▀█▀%s\033[K\n   %s █  █   █  █ %s    %spotassium%s\033[K\n   %s  ▀▀     ▀▀  %s    %s%s%s\033[K\n' "$hi" "$off" "$hi" "$off" "$hi" "$off" "$hi" "$off" "$dim" "$note" "$off"
  fi
  printf '\033[K\n'; wave 0; printf '\033[K\n'
  for i in 0 1 2 3 4; do
    if [ "$i" -lt "$now" ]; then printf '   %s✓%s  %s%-20s%s%s%s\033[K\n' "$hi" "$off" "$mid" "${names[i]}" "$dim" "${facts[i]}" "$off"
    elif [ "$i" -eq "$now" ]; then printf '   %s%s%s  %s%-20s%s%s%s\033[K\n' "$hi" "${spin[$((frame % 10))]}" "$off" "$hi" "${names[i]}" "$off$mid" "${facts[i]}" "$off"
    else printf '   %s·  %-20s%s\033[K\n' "$dim" "${names[i]}" "$off"; fi
  done
  printf '\033[K\n'; wave 54
  rows=13; frame=$((frame + 1))
}

# how far the compiler says it is: "[41/96] compiling ..."
progress() {
  local last n of i bar="" part
  last=$(grep -oE '^\[[0-9]+/[0-9]+\]' "$work/log" 2>/dev/null | tail -1) || last=""
  if [ -n "$last" ]; then
    last=${last#\[}; last=${last%\]}; n=${last%/*}; of=${last#*/}
    part=$((of > 0 ? n * 20 / of : 0))
    for ((i = 0; i < 20; i++)); do if [ "$i" -lt "$part" ]; then bar+="━"; else bar+="╌"; fi; done
    facts[3]="$bar  $((of > 0 ? n * 100 / of : 0))%"
  else facts[3]="warming up"; fi
  facts[3]+="  $((SECONDS - since))s"
}

lines=("a launcher, a notch, a lock screen" "it builds itself, right here on your mac" "no account. no tracking." "no sudo either" "try typing 20 min nap later" "she's waking up")
# runs something slow behind the drawing. "during 3 build_it"
during() {
  local since=$SECONDS
  now=$1; shift
  # in a group of its own, so stopping it also stops every compiler it started
  set -m; ( behind=1; "$@" ) </dev/null 2>/dev/null & job=$!; set +m
  while [ -n "$live" ] && kill -0 "$job" 2>/dev/null; do
    note=${lines[$(( (SECONDS - began) / 5 % 6 ))]}
    [ "$now" -ne 3 ] || [ $((frame % 4)) -ne 0 ] || progress
    draw; sleep 0.07
  done
  if ! wait "$job" 2>/dev/null; then
    curtain
    printf '\n%s\n' "$(cat "$work/why" 2>/dev/null || echo "that didn't work.")" >&2; exit 1
  fi
  job=""
}
beat() { [ -n "$live" ] || return 0; local i; now=$1; for ((i = 0; i < 6; i++)); do draw; sleep 0.05; done; }
finish() {
  trap '' INT TERM HUP PIPE; set +e          # tidying up can't be cut short
  [ -z "$job" ] || kill -- "-$job" 2>/dev/null
  curtain
  [ -z "$work" ] || rm -rf "$work"
}

check_mac() {
  [ "$(uname -s)" = Darwin ] || stop "potassium is a mac app, so it needs a mac."
  local version; version=$(sw_vers -productVersion)
  [ "${version%%.*}" -ge 26 ] || stop "potassium needs macos 26 or later. this mac has $version."
  # sysctl still says so when the terminal itself runs under rosetta
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || stop "potassium needs a mac with apple silicon (m1 or later)."
}

have_tools() { xcode-select -p >/dev/null 2>&1 && xcrun --find swift >/dev/null 2>&1; }

check_tools() {
  if ! have_tools; then
    say "potassium is built on your mac, which needs apple's free developer tools."
    local answer=n
    if [ -r /dev/tty ]; then printf 'install them now? [y/n] ' >/dev/tty; read -r answer </dev/tty || answer=n; fi
    case "$answer" in y|Y|yes) ;; *) stop "nothing was installed. to do it yourself, run: xcode-select --install" ;; esac
    xcode-select --install >/dev/null 2>&1 || true
    say "follow the window that just opened. this carries on by itself when it's done."
    local waited=0
    until have_tools; do
      sleep 10
      waited=$((waited + 10))
      [ "$waited" -lt 3600 ] || stop "the tools still aren't there. run this again once they are."
    done
  fi
  local sdk; sdk=$(xcrun --show-sdk-version 2>/dev/null || echo 0)
  [ "${sdk%%.*}" -ge 26 ] || stop "your developer tools are too old (sdk $sdk). update them in system settings, general, software update, then run this again."
}

get_source() {
  local info tag="" from
  mkdir "$work/source"
  info=$(curl -fsSL --max-time 30 "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null) || info=""
  tag=$(printf '%s' "$info" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)
  if [ -n "$tag" ]; then
    printf '%s' "$tag" | grep -Eq '^v?[0-9][0-9A-Za-z.-]*$' || stop "couldn't read the latest version from github. try again later."
    from="refs/tags/$tag"
  else from="refs/heads/main"; fi          # nothing released yet, so the newest source
  say "downloading ${tag:-the newest source}"
  if curl -fsSL --max-time 300 "https://github.com/$repo/archive/$from.tar.gz" 2>/dev/null | tar -xz -C "$work/source" --strip-components 1 2>/dev/null; then return 0; fi
  # while the repo is private, github's own tool can still get it if you're signed in and allowed
  if command -v gh >/dev/null 2>&1 && gh api "repos/$repo/tarball/${tag:-main}" 2>/dev/null | tar -xz -C "$work/source" --strip-components 1 2>/dev/null; then return 0; fi
  stop "couldn't download potassium from github.com/$repo. check your internet connection and try again."
}

build_it() {
  say "building. this takes two or three minutes"
  if ! "$source/scripts/build.sh" >"$work/log" 2>&1; then
    stop "$(tail -20 "$work/log")

the build didn't work. please open an issue with the lines above: github.com/$repo/issues"
  fi
}

move_in() {
  local folder=${POTASSIUM_APPS:-/Applications}
  if [ ! -w "$folder" ]; then folder="$HOME/Applications"; mkdir -p "$folder"; fi
  local app="$folder/Potassium.app"
  if [ -e "$app" ]; then
    # never replace something that only shares the name
    local id; id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || true)
    [ "$id" = com.vqol.potassium ] || stop "there's a different app at $app. move it and run this again."
  fi

  # copy next to the old one first, so a full disk can't leave you with half an app
  local fresh="$folder/.Potassium.new.app"
  rm -rf "$fresh"
  ditto --noextattr --noqtn "$source/build/Potassium.app" "$fresh"
  # finder can tag a new app a moment after it lands, and a tagged app fails the check
  local try
  for try in 1 2 3; do
    xattr -cr "$fresh"
    codesign --verify --strict "$fresh" 2>/dev/null && break
    sleep 0.5
  done
  codesign --verify --strict "$fresh" || { rm -rf "$fresh"; stop "the copy didn't check out, so nothing was changed."; }
  if pgrep -f "^$app/Contents/MacOS/Potassium" >/dev/null 2>&1; then
    pkill -f "^$app/Contents/MacOS/Potassium" || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "^$app/Contents/MacOS/Potassium" >/dev/null 2>&1 || break; sleep 0.3; done
  fi
  rm -rf "$app"
  mv "$fresh" "$app"
  printf '%s' "$folder" >"$work/folder"
}

main() {
  local here="" plain="" a
  for a in "$@"; do case "$a" in --here) here=1 ;; --plain) plain=1 ;; esac; done
  check_mac
  check_tools
  work=$(mktemp -d)
  trap finish EXIT
  trap 'exit 130' INT TERM HUP
  source="$work/source"
  [ -z "$here" ] || source=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  [ -n "$plain" ] || raise
  facts[0]="macos $(sw_vers -productVersion), apple silicon"
  note=${lines[0]}
  beat 0; facts[1]="ready"; beat 1
  if [ -z "$here" ]; then during 2 get_source; facts[2]="from github"; else facts[2]="already here"; beat 2; fi
  [ -x "$source/scripts/build.sh" ] || stop "this doesn't look like potassium's source: $source"
  local t=$SECONDS
  during 3 build_it; facts[3]="took $((SECONDS - t)) seconds"
  during 4 move_in
  local folder; folder=$(cat "$work/folder"); facts[4]=${folder/#$HOME/\~}
  local version; version=$(cat "$source/VERSION")
  if [ -n "$live" ]; then
    now=5; note="version $version. press ⌥ space"
    for a in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do draw; sleep 0.06; done
    frame=1; draw; printf '\n'
    curtain
  else say "installed potassium $version in $folder"; fi
  [ -n "${POTASSIUM_QUIET:-}" ] || open "$folder/Potassium.app"
}

# at the very end, so a download that's cut short runs nothing
main "$@"
