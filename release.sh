#!/bin/sh
# Builds a BrainFried.dmg that opens on anybody's Mac, takes the BrainFriedSetup.exe that CI made
# and tested, and publishes them as a GitHub release. The version comes from App/Info.plist.
#
# Xcode signs and notarizes it as Intellogic, so this needs an Xcode that is signed in to
# that team (Settings > Accounts), and gh.
set -eu
cd "$(dirname "$0")"

team=HGB94BNE6S
version=$(plutil -extract CFBundleShortVersionString raw App/Info.plist)
work=build/release
archive=$work/BrainFried.xcarchive
app="$work/notarized/Brain Fried.app"

git fetch --quiet origin main
if [ -n "$(git status --porcelain)" ] || [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
  echo "Commit and push to main first, so the release matches the code." >&2
  exit 1
fi

swift test
UNIVERSAL=1 ./build.sh

# Xcode only notarizes archives, so make the app look like one.
rm -rf "$work"
mkdir -p "$archive/Products/Applications"
ditto "build/Brain Fried.app" "$archive/Products/Applications/Brain Fried.app"
info() { plutil -insert "$@" "$archive/Info.plist"; }
plutil -create xml1 "$archive/Info.plist"
info ArchiveVersion -integer 2
info CreationDate -date "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
info Name -string "Brain Fried"
info ApplicationProperties -dictionary
info ApplicationProperties.ApplicationPath -string "Applications/Brain Fried.app"
info ApplicationProperties.CFBundleIdentifier -string "$(plutil -extract CFBundleIdentifier raw App/Info.plist)"
info ApplicationProperties.CFBundleShortVersionString -string "$version"
info ApplicationProperties.CFBundleVersion -string "$(plutil -extract CFBundleVersion raw App/Info.plist)"
info ApplicationProperties.Team -string "$team"

options=$work/options.plist
plutil -create xml1 "$options"
plutil -insert method -string developer-id "$options"
plutil -insert destination -string upload "$options"
plutil -insert signingStyle -string automatic "$options"
plutil -insert teamID -string "$team" "$options"
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -exportPath "$work/upload" -allowProvisioningUpdates

echo "Waiting for Apple…"
tries=0
until xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/notarized" >"$work/notarize.log" 2>&1; do
  tries=$((tries + 1))
  if [ $tries -ge 60 ]; then cat "$work/notarize.log" >&2; exit 1; fi
  sleep 10
done
xcrun stapler validate "$app"
spctl --assess --verbose "$app"

./dmg.sh "$app"

echo "Waiting for CI…"
commit=$(git rev-parse HEAD)
run=$(gh run list --workflow ci.yml --branch main --commit "$commit" --json databaseId --jq '.[0].databaseId // empty')
if [ -z "$run" ]; then echo "CI never ran for this commit." >&2; exit 1; fi
gh run watch "$run" --exit-status --interval 20 >/dev/null
rm -rf build/windows
gh run download "$run" --name windows --dir build/windows

gh release create "v$version" build/BrainFried.dmg build/windows/BrainFriedSetup.exe --target "$commit" --title "Brain Fried $version" --generate-notes
