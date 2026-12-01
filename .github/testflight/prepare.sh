#!/bin/bash
# Gets the Bruut iOS project ready for an App Store Connect upload.
# Runs before `xcodegen generate`, from the app checkout's ios/ folder.
# Usage: prepare.sh <folder holding AppIcon-1024.png>
set -euo pipefail
ASSETS="$1"

[ -f project.yml ] || { echo "::error::No ios/project.yml in this branch."; exit 1; }

# 1. App icon. App Store Connect refuses a build with no app icon. The app has
#    none yet (the logo isn't settled), so TestFlight builds borrow the Block B
#    concept as a placeholder. Nothing is committed back to the app branch, and
#    once the app has its own AppIcon set this step does nothing.
if find GymMaxx -type d -name 'AppIcon.appiconset' | grep -q .; then
  echo "App icon: the app has its own AppIcon set, using it."
else
  if ! grep -q 'ASSETCATALOG_COMPILER_APPICON_NAME: ""' project.yml; then
    echo "::error::The app has no AppIcon set and project.yml doesn't have the expected empty ASSETCATALOG_COMPILER_APPICON_NAME line, so the placeholder can't be added safely."
    exit 1
  fi
  SET=GymMaxx/Resources/TestFlightIcon.xcassets/AppIcon.appiconset
  mkdir -p "$SET"
  cp "$ASSETS/AppIcon-1024.png" "$SET/AppIcon-1024.png"
  cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "AppIcon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  printf '{\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' > GymMaxx/Resources/TestFlightIcon.xcassets/Contents.json
  sed -i '' 's/ASSETCATALOG_COMPILER_APPICON_NAME: ""/ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon/' project.yml
  echo "App icon: added the placeholder for this build only."
fi
