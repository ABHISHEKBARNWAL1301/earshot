#!/bin/bash
# Builds build/Earshot.app. Needs only Apple's Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Earshot.app
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos26.0" Sources/*.swift -o "$APP/Contents/MacOS/Earshot"
codesign --force --sign "${SIGN_ID:--}" "$APP"
echo "Built $PWD/$APP"
