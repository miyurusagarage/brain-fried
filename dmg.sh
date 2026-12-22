#!/bin/sh
# Packs an app into build/BrainFried.dmg: drag it onto Applications to install.
set -eu
cd "$(dirname "$0")"

files=$(mktemp -d)
trap 'rm -rf "$files"' EXIT
ditto "$1" "$files/Brain Fried.app"
ln -s /Applications "$files/Applications"
# Where the icons sit, and the colour behind them.
cp App/dmg.DS_Store "$files/.DS_Store"
hdiutil create -quiet -ov -fs HFS+ -format UDZO -volname "Brain Fried" -srcfolder "$files" build/BrainFried.dmg
echo "Packed build/BrainFried.dmg"
