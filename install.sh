#!/bin/bash
# Installs potassium, or updates it if you already have it.
#
#   curl -fsSL https://raw.githubusercontent.com/vqol/potassium/main/install.sh | bash
#
# What it does, in order:
#   1. checks for macOS 26 or later on Apple silicon
#   2. checks for Apple's developer tools, and offers to install them
#   3. downloads the source of the latest release and builds it on this Mac
#   4. signs it with a certificate it makes once, so macOS remembers your permissions
#   5. moves it to Applications and opens it
#
# It never asks for sudo. To build the copy you already have: ./install.sh --here
set -euo pipefail

repo="vqol/potassium"
say() { printf '%s\n' "$*"; }
stop() { printf '\n%s\n' "$*" >&2; exit 1; }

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
  local info tag
  info=$(curl -fsSL --max-time 30 "https://api.github.com/repos/$repo/releases/latest" 2>/dev/null) \
    || stop "couldn't find a release at github.com/$repo. check your internet connection and try again."
  tag=$(printf '%s' "$info" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -1)
  printf '%s' "$tag" | grep -Eq '^v?[0-9][0-9A-Za-z.-]*$' || stop "couldn't read the latest version from github. try again later."
  say "downloading $tag"
  mkdir "$work/source"
  curl -fsSL --max-time 300 "https://github.com/$repo/archive/refs/tags/$tag.tar.gz" | tar -xz -C "$work/source" --strip-components 1 \
    || stop "the download didn't finish. try again."
  source="$work/source"
}

main() {
  check_mac
  check_tools
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  if [ "${1:-}" = --here ]; then source=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); else get_source; fi
  [ -x "$source/scripts/build.sh" ] || stop "this doesn't look like potassium's source: $source"

  say "building. this takes a minute or two"
  if ! "$source/scripts/build.sh" >"$work/log" 2>&1; then
    tail -20 "$work/log" >&2
    stop "the build didn't work. please open an issue with the lines above: github.com/$repo/issues"
  fi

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
  say "installed potassium $(cat "$source/VERSION") in $folder"
  [ -n "${POTASSIUM_QUIET:-}" ] || open "$app"
}

# at the very end, so a download that's cut short runs nothing
main "$@"
