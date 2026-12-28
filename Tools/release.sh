#!/bin/bash
# Build release artifacts without modifying the local development app.
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
identifier=$(plutil -extract CFBundleIdentifier raw Info.plist)
profile=${NOTARY_PROFILE:-Wahoo}
identity=${DEVELOPER_ID:-Developer ID Application}
out="$PWD/dist"
base="Wahoo-$version"
app="$out/Wahoo.app"
zip="$out/$base.zip"
dmg="$out/$base.dmg"
work="$PWD/.cache/distribution"
mkdir -p "$out" "$work"

# A signed app is the input to both the ZIP and the Finder disk image.
verify_app() {
  codesign --verify --strict --all-architectures --verbose=2 "$1"
  [[ $(plutil -extract LSMinimumSystemVersion raw "$1/Contents/Info.plist") == "$minimum" ]]
  cmp LICENSE "$1/Contents/Resources/LICENSE"
  Tools/verify-universal.sh "$1"
  [[ $(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist") == "$identifier" ]]
  [[ $(plutil -extract CFBundleShortVersionString raw "$1/Contents/Info.plist") == "$version" ]]
  if plutil -extract WahooDevelopmentBuild raw "$1/Contents/Info.plist" >/dev/null 2>&1; then
    echo "Refusing a local development build" >&2
    return 1
  fi
  codesign -dvv "$1" 2>&1 | grep '^Authority=Developer ID Application:' >/dev/null
}

build() {
  local stage arch
  stage=$(mktemp -d "$work/build.XXXXXXXX")
  mkdir -p "$stage/Wahoo.app/Contents/"{MacOS,Resources}
  cp Info.plist "$stage/Wahoo.app/Contents/"
  cp LICENSE "$stage/Wahoo.app/Contents/Resources/"
  xcrun swift -module-cache-path "$PWD/.cache" Tools/Icon.swift "$stage/Wahoo.iconset"
  iconutil -c icns "$stage/Wahoo.iconset" -o "$stage/Wahoo.app/Contents/Resources/Wahoo.icns"
  for arch in arm64 x86_64; do
    echo "Building Wahoo $version for $arch"
    xcrun clang -target "$arch-apple-macosx$minimum" -O2 -fobjc-arc -Wall -c Bridge.m -o "$stage/$arch.o"
    xcrun swiftc -swift-version 5 -O -whole-module-optimization -module-cache-path "$PWD/.cache" \
      -target "$arch-apple-macosx$minimum" -file-prefix-map "$PWD=." \
      -import-objc-header Bridge.h ./*.swift "$stage/$arch.o" -o "$stage/$arch"
  done
  xcrun lipo -create "$stage/arm64" "$stage/x86_64" -output "$stage/Wahoo.app/Contents/MacOS/Wahoo"
  # The script generator invokes --list-actions. Check the result of lipo
  # before that first invocation as well as the complete signed bundle.
  Tools/verify-universal.sh "$stage/Wahoo.app"
  Tools/raycast.sh "$stage/Wahoo.app"
  codesign --force --timestamp --options runtime --sign "$identity" "$stage/Wahoo.app"
  verify_app "$stage/Wahoo.app"
  if [[ -e "$app" ]]; then mv "$app" "$stage/previous.app"; fi
  mv "$stage/Wahoo.app" "$app"
  echo "Signed universal app in dist/Wahoo.app"
}

notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$profile" --wait --no-progress
  xcrun stapler staple "$2"
  xcrun stapler validate "$2"
}

archive() {
  verify_app "$app"
  local upload
  upload=$(mktemp -d "$work/upload.XXXXXXXX")
  ditto -c -k --keepParent --sequesterRsrc "$app" "$upload/Wahoo.zip"
  notarize "$upload/Wahoo.zip" "$app"
  spctl --assess --type execute --verbose=2 "$app"
  ditto -c -k --keepParent --sequesterRsrc "$app" "$upload/$base.zip"
  mv "$upload/$base.zip" "$zip"
}

image() {
  verify_app "$app"
  xcrun stapler validate "$app"
  local stage
  stage=$(mktemp -d "$work/image.XXXXXXXX")
  xcrun swift -module-cache-path "$PWD/.cache" Tools/Installer.swift "$stage"
  dmgbuild -s Tools/dmg.py -D app="$app" -D art="$stage" Wahoo "$stage/$base.dmg"
  codesign --force --timestamp --sign "$identity" --identifier "$identifier.installer" "$stage/$base.dmg"
  codesign --verify --verbose=2 "$stage/$base.dmg"
  notarize "$stage/$base.dmg" "$stage/$base.dmg"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$stage/$base.dmg"
  hdiutil verify "$stage/$base.dmg"
  mv "$stage/$base.dmg" "$dmg"
  (cd "$out" && shasum -a 256 "$base.dmg" "$base.zip" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
}

case "${1:-}" in
  build) build ;;
  archive) archive ;;
  image) image ;;
  all) build; archive; image ;;
  *) echo "Usage: Tools/release.sh build|archive|image|all" >&2; exit 2 ;;
esac
