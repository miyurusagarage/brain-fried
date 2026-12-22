#!/bin/sh
# Builds a BrainFried.dmg that opens on anybody's Mac, and publishes it as a GitHub
# release. The version comes from App/Info.plist.
#
# Needs Intellogic's Developer ID certificate in the keychain, and its notary login
# saved once:
#   xcrun notarytool store-credentials intellogic --team-id HGB94BNE6S
set -eu
cd "$(dirname "$0")"

team=HGB94BNE6S
identity=$(security find-identity -v -p codesigning | sed -n "s/.*\"\(Developer ID Application: .*($team)\)\".*/\1/p" | head -1)
if [ -z "$identity" ]; then
  echo "No Developer ID Application certificate for team $team in the keychain." >&2
  exit 1
fi
version=$(plutil -extract CFBundleShortVersionString raw App/Info.plist)
dmg=build/BrainFried.dmg

swift test
UNIVERSAL=1 SIGN_AS="$identity" ./build.sh dmg
codesign --force --timestamp --sign "$identity" "$dmg"
xcrun notarytool submit "$dmg" --keychain-profile intellogic --wait
xcrun stapler staple "$dmg"
spctl --assess --type open --context context:primary-signature --verbose "$dmg"

gh release create "v$version" "$dmg" --title "Brain Fried $version" --generate-notes
