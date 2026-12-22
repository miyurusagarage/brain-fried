#!/bin/sh
# ./build.sh        builds "build/Brain Fried.app"
# ./build.sh run    also opens it
# ./build.sh dmg    also puts it in build/BrainFried.dmg
#
# Builds for this Mac and signs for this Mac only. ./release.sh makes one for everybody.
set -eu
cd "$(dirname "$0")"

command=${1:-}
set -- -c release --product Egg ${UNIVERSAL:+--arch arm64 --arch x86_64}
swift build "$@"

app="build/Brain Fried.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build "$@" --show-bin-path)/Egg" "$app/Contents/MacOS/Brain Fried"
cp App/Info.plist "$app/Contents/"
cp App/icon.icns "$app/Contents/Resources/"
codesign --force --options runtime ${SIGN_AS:+--timestamp} --sign "${SIGN_AS:--}" "$app"
echo "Built $app"

case "$command" in
  run) open "$app" ;;
  dmg) ./dmg.sh "$app" ;;
esac
