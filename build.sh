#!/bin/zsh
set -eu
cd "${0:A:h}"
app=Prajna.app
mkdir -p .build "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -module-cache-path .build/cache -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o .build/Prajna
cp .build/Prajna "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
cp AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
