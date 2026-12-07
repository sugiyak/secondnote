#!/bin/sh
# Builds SecondNote.app. To sign it for other people's Macs, set IDENTITY to the name of
# a "Developer ID Application" certificate. Without it, the app only opens easily on this Mac.
set -e
cd "$(dirname "$0")/.."

# Not inside the project: iCloud marks files in synced folders like the Desktop, and then signing fails.
export WORK="${WORK:-$HOME/Library/Caches/SecondNote-build}"

./scripts/get-speaker-model.sh
swift build -c release --product SecondNote --scratch-path "$WORK/swift"
app="$WORK/SecondNote.app"
if [ -d "$app" ]; then rm -r "$app"; fi
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --scratch-path "$WORK/swift" --show-bin-path)/SecondNote" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R "$WORK/speakers" "$app/Contents/Resources/speakers"
cp Resources/Nemotron-LICENSE.txt "$app/Contents/Resources/speakers/"

# Sign from the inside out: first the speaker program and its libraries, then the app.
identity="${IDENTITY:--}"
extra=""
[ "$identity" = "-" ] || extra="--timestamp"
find "$app/Contents/Resources/speakers/bin" "$app/Contents/Resources/speakers/lib" -type f \
  -exec codesign --force --options runtime $extra --sign "$identity" --entitlements Resources/Speakers.entitlements {} +
codesign --force --options runtime $extra --sign "$identity" --entitlements Resources/SecondNote.entitlements "$app"
codesign --verify --deep --strict "$app"
echo "Built $app ($(du -sh "$app" | cut -f1 | tr -d ' '))"
