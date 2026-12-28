#!/bin/bash
# Build both architectures, but never run a fixture binary under Rosetta.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/wahoo-universal.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
work=$(cd "$work" && pwd -P)
app="$work/Release candidate/Wahoo.app"
main="$app/Contents/MacOS/Wahoo"
helper="$app/Contents/Frameworks/Example.framework/Versions/A/Example"
resources="$app/Contents/Resources"
mkdir -p "$(dirname "$main")" "$(dirname "$helper")" "$resources"
printf 'int main(void) { return 0; }\n' > "$work/fixture.c"
cp Info.plist "$app/Contents/Info.plist"
minimum=$(plutil -extract LSMinimumSystemVersion raw Info.plist)
for cpu in arm64 x86_64; do
  xcrun clang -target "$cpu-apple-macosx$minimum" "$work/fixture.c" -o "$work/$cpu"
done
xcrun lipo -create "$work/arm64" "$work/x86_64" -output "$main"
cp "$main" "$helper"
printf '#!/bin/sh\nexit 0\n' > "$resources/Script Command.sh"
chmod +x "$resources/Script Command.sh"
Tools/verify-universal.sh "$app" > "$work/result"
grep -Fq "$main" "$work/result"
grep -Fq "$helper" "$work/result"

expect_failure() {
  if Tools/verify-universal.sh "$app" > "$work/result" 2>&1; then
    echo "Accepted invalid release, expected $1" >&2
    exit 1
  fi
  grep -Fq "$1" "$work/result" || { cat "$work/result" >&2; exit 1; }
}

plutil -replace LSMinimumSystemVersion -string "99.0" "$app/Contents/Info.plist"
expect_failure "Unexpected arm64 deployment target"
cp Info.plist "$app/Contents/Info.plist"
cp "$work/x86_64" "$helper"
chmod -x "$helper"
expect_failure "Missing arm64 code in $helper"
cp "$work/arm64" "$helper"
expect_failure "Missing x86_64 code in $helper"
cp "$work/x86_64" "$main"
expect_failure "Missing arm64 code in $main"
rm "$main"
expect_failure "Missing Wahoo executable"
echo "Universal app, scripts, nested single-architecture code and missing executable checks passed"
