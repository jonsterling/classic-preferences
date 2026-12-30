#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

app="build/main/Build/Products/Release/System Preferences.app"
dest="/Applications/System Preferences.app"

xcodegen generate
xcodebuild -quiet -project MacOSSettings.xcodeproj -scheme MacOSSettings \
  -destination "platform=macOS,arch=$(uname -m)" \
  -configuration Release -derivedDataPath build/main build

codesign --verify "$app"
if [[ -L "$dest" || -e "$dest" ]]; then
  if [[ -L "$dest" || "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" != com.terhechte.MacOSSettings ]]; then
    echo "Refusing to overwrite unrelated app or symlink at $dest" >&2
    exit 1
  fi
fi

rsync -a --delete "$app/" "$dest/"
codesign --verify "$dest"
echo "Installed $dest"
