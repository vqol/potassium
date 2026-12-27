#!/bin/bash
# Builds build/Potassium.app. CONFIG=debug is much quicker while working on it.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(cat VERSION)
config=${CONFIG:-release}
out=build/Potassium.app
# put together away from the desktop, where icloud tags files and breaks signing
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/Potassium.app"

swift build -c "$config" --product Potassium
bin=$(swift build -c "$config" --product Potassium --show-bin-path)

mkdir -p build "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Potassium" "$app/Contents/MacOS/Potassium"
[ "$config" = debug ] || strip -x "$app/Contents/MacOS/Potassium"
cp -R Resources/art "$app/Contents/Resources/art"

# the app icon, in every size macOS asks for
if [ ! -f build/AppIcon.icns ] || [ Resources/art/icon.png -nt build/AppIcon.icns ]; then
  rm -rf build/AppIcon.iconset && mkdir -p build/AppIcon.iconset
  side=$(sips -g pixelWidth -g pixelHeight Resources/art/icon.png | awk '/pixel/ { if ($2 > m) m = $2 } END { print m }')
  sips -p "$side" "$side" Resources/art/icon.png --out build/icon.png >/dev/null
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out "build/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) build/icon.png --out "build/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
  rm -rf build/AppIcon.iconset build/icon.png
fi
cp build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Potassium</string>
<key>CFBundleDisplayName</key><string>Potassium</string>
<key>CFBundleIdentifier</key><string>com.vqol.potassium</string>
<key>CFBundleExecutable</key><string>Potassium</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoadsInWebContent</key><true/><key>NSAllowsLocalNetworking</key><true/></dict>
<key>NSHighResolutionCapable</key><true/>
<key>NSSupportsAutomaticTermination</key><false/>
<key>CFBundleURLTypes</key><array><dict>
  <key>CFBundleURLName</key><string>com.vqol.potassium</string>
  <key>CFBundleURLSchemes</key><array><string>potassium</string></array>
</dict></array>
<key>NSAppleEventsUsageDescription</key><string>Used to show and control the song you’re playing, and when you ask to empty the bin, restart, shut down or log out.</string>
<key>NSAudioCaptureUsageDescription</key><string>So the little bars in the notch move with your song. Nothing is recorded, kept or sent.</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>To show your next event in the notch, and to add one when you type it in the launcher. Nothing is sent anywhere.</string>
<key>NSDesktopFolderUsageDescription</key><string>So the launcher can find, preview and open files on your desktop.</string>
<key>NSDocumentsFolderUsageDescription</key><string>So the launcher can find, preview and open your documents.</string>
<key>NSDownloadsFolderUsageDescription</key><string>So the launcher can find, preview and open your downloads, and save new ones there.</string>
<key>NSCameraUsageDescription</key><string>For the mirror in your menu bar. The camera is only on while it’s open, and nothing is sent anywhere.</string>
<key>NSMicrophoneUsageDescription</key><string>For sound in videos you record with the mirror.</string>
<key>NSCameraUseContinuityCameraDeviceType</key><true/>
<key>NSRemovableVolumesUsageDescription</key><string>So the launcher can browse and eject your drives.</string>
</dict></plist>
PLIST

xattr -cr "$app"
# POTASSIUM_SIGN=- signs without a certificate, for github's machines
sign=${POTASSIUM_SIGN:-potassium local signing}
[ "$sign" = - ] || scripts/cert.sh
codesign --force --options runtime --timestamp=none --entitlements scripts/potassium.entitlements --sign "$sign" "$app"
codesign --verify --strict "$app"
rm -rf "$out"
ditto --noextattr --noqtn "$app" "$out"
echo "built $out ($version)"
