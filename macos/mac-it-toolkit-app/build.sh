#!/bin/bash
# Builds "Mac IT Toolkit.app" from the AppleScript and bundles the macOS scripts inside it.
# Run on a Mac (GitHub Actions does this for every release):  ./macos/mac-it-toolkit-app/build.sh [output-dir]
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:-$here/build}"
app="$out/Mac IT Toolkit.app"
mkdir -p "$out"
rm -rf "$app"
osacompile -o "$app" "$here/Mac IT Toolkit.applescript"
mkdir -p "$app/Contents/Resources/scripts"
cp "$here/../defender-removal/uninstall_defender.sh" \
   "$here/../anydesk-removal/uninstall_anydesk.sh" \
   "$here/../cache-cleaner/clear_caches.sh" "$app/Contents/Resources/scripts/"
chmod 755 "$app/Contents/Resources/scripts/"*.sh
/usr/libexec/PlistBuddy -c "Set :CFBundleName Mac IT Toolkit" "$app/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.mozalattar.macittoolkit" "$app/Contents/Info.plist" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.mozalattar.macittoolkit" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string ${APP_VERSION:-3.0.0}" "$app/Contents/Info.plist" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${APP_VERSION:-3.0.0}" "$app/Contents/Info.plist"
# Ad-hoc signature so macOS accepts the bundle as unchanged; it is not notarised (see README for first launch)
codesign --force --deep --sign - "$app"
(cd "$out" && ditto -c -k --keepParent "Mac IT Toolkit.app" "Mac-IT-Toolkit.zip")
echo "Built: $out/Mac-IT-Toolkit.zip"
