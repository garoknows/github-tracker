#!/bin/bash
# Checks that the Release build of the iPhone and iPad app (what the App Store gets) carries the same
# identity as the Debug build everyone runs: bundle ID, name under the icon, bundle name, icon name,
# version, and the same for the widget inside it. Also that each really contains its icon pictures.
#
#   scripts/check-ios-builds-match.sh <Debug Tracker.app> <Release Tracker.app>
set -euo pipefail
DEBUG_APP="${1:?path to the Debug build of Tracker.app}"
RELEASE_APP="${2:?path to the Release build of Tracker.app}"
[ -d "$DEBUG_APP" ] || { echo "FAIL: no Debug app at $DEBUG_APP"; exit 1; }
[ -d "$RELEASE_APP" ] || { echo "FAIL: no Release app at $RELEASE_APP"; exit 1; }
[ "$DEBUG_APP" != "$RELEASE_APP" ] || { echo "FAIL: the same app was given twice"; exit 1; }

value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Info.plist" 2>/dev/null || echo "(missing)"; }
status=0
expect() { # what, value, wanted
  if [ "$2" != "$3" ]; then echo "FAIL: $1 is \"$2\", expected \"$3\""; status=1; fi
}
compare() { # bundle path inside the app ("" for the app itself), key
  local d r
  d=$(value "$DEBUG_APP/$1" "$2"); r=$(value "$RELEASE_APP/$1" "$2")
  echo "${1:-app} $2: Debug \"$d\", Release \"$r\""
  if [ "$d" != "$r" ] || [ "$d" = "(missing)" ]; then echo "FAIL: ${1:-app} $2 differs or is missing"; status=1; fi
}
for key in CFBundleIdentifier CFBundleDisplayName CFBundleName CFBundleShortVersionString CFBundleVersion CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName; do
  compare "" "$key"
done
WIDGET="PlugIns/TrackerWidgetsiOS.appex"
for key in CFBundleIdentifier CFBundleDisplayName CFBundleShortVersionString; do
  compare "$WIDGET" "$key"
done
# The values themselves, not only that the two agree.
expect "the Release bundle ID" "$(value "$RELEASE_APP" CFBundleIdentifier)" "io.github.garoknows.tracker"
expect "the Release name under the icon" "$(value "$RELEASE_APP" CFBundleDisplayName)" "Tracker"
expect "the Release icon name" "$(value "$RELEASE_APP" CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName)" "AppIcon"
expect "the Release widget's bundle ID" "$(value "$RELEASE_APP/$WIDGET" CFBundleIdentifier)" "io.github.garoknows.tracker.widgets"
# What the App Store reads at upload: this app uses only the encryption built into iOS (HTTPS, the
# Keychain), so it answers "no non-exempt encryption" in its Info.plist.
expect "the Release app's ITSAppUsesNonExemptEncryption" "$(value "$RELEASE_APP" ITSAppUsesNonExemptEncryption)" "false"
for app in "$DEBUG_APP" "$RELEASE_APP"; do
  [ -s "$app/Assets.car" ] || { echo "FAIL: no icon pictures (Assets.car) in $app"; status=1; }
done
[ "$status" -eq 0 ] && echo "PASS: the Release build has the same bundle ID, name, icon and version as the Debug build"
exit "$status"
