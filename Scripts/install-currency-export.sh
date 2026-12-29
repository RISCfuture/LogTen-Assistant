#!/bin/bash
# Installs a launch agent that writes the pilot's currency to Dropbox every hour, for the iPhone
# currency widget. Run it again after updating to rebuild. To remove it:
#
#   launchctl bootout "gui/$(id -u)/codes.tim.logbook-currency"
#   rm ~/Library/LaunchAgents/codes.tim.logbook-currency.plist
#
# Usage: Scripts/install-currency-export.sh [TYPES]
#   TYPES  Type designators in the order the widget shows them, such as SF50,RV7,SR22,CJ6.
#          Default: the four most flown.
#
# Set CODESIGN_IDENTITY to a signing identity so macOS keeps the binary's Full Disk Access when
# it is rebuilt.
set -euo pipefail

label="codes.tim.logbook-currency"
package="$(cd "$(dirname "$0")/../Packages/LogbookKit" && pwd)"
support="$HOME/Library/Application Support/logbook-currency"
binary="$support/logbook-currency"
agent="$HOME/Library/LaunchAgents/$label.plist"

dropbox=""
for candidate in "$HOME/Library/CloudStorage/Dropbox" "$HOME/Dropbox"; do
  if [ -d "$candidate" ]; then dropbox="$candidate"; break; fi
done
if [ -z "$dropbox" ]; then echo "Couldn't find your Dropbox folder." >&2; exit 1; fi
output="$dropbox/Widgets/currency.txt"
# JSON, but named .txt: Dropbox's connector reads the text of plain-text files.

swift build --package-path "$package" -c release --product logbook-currency
products="$(swift build --package-path "$package" -c release --show-bin-path)"
mkdir -p "$support" "$HOME/Library/LaunchAgents"
# The localized resources of the package's modules sit in bundles beside the binary.
cp -Rf "$products"/*.bundle "$support/"
install -m 755 "$products/logbook-currency" "$binary"
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$binary"

arguments=("$binary" --output "$output")
if [ $# -gt 0 ]; then arguments+=(--types "$1"); fi

rm -f "$agent"
plutil -create xml1 "$agent"
plutil -insert Label -string "$label" "$agent"
plutil -insert ProgramArguments -array "$agent"
for argument in "${arguments[@]}"; do
  plutil -insert ProgramArguments -string "$argument" -append "$agent"
done
plutil -insert RunAtLoad -bool true "$agent"
plutil -insert StartInterval -integer 3600 "$agent"
plutil -insert StandardErrorPath -string "$support/error.log" "$agent"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$agent"

echo "Installed. It writes $output now and every hour."
echo "If that file doesn't appear, give this binary Full Disk Access in System Settings >"
echo "Privacy & Security, then run this script again:"
echo "  $binary"
echo "Errors are logged to $support/error.log"
