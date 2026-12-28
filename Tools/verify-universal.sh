#!/bin/bash
# Inspect a release without launching it, including any bundled helpers,
# frameworks and plug-ins. An executable bit or file extension isn't required
# to load a Mach-O image.
set -euo pipefail
export LC_ALL=C
if [[ $# != 1 ]]; then
  echo "Usage: Tools/verify-universal.sh path/to/Wahoo.app" >&2
  exit 2
fi
app=$(cd "$1" && pwd -P)
main="$app/Contents/MacOS/Wahoo"
if [[ ! -f "$main" || ! -x "$main" || -L "$main" ]]; then
  echo "Missing Wahoo executable in $app" >&2
  exit 1
fi

check_binary() {
  local binary="$1" cpu
  for cpu in arm64 x86_64; do
    if ! /usr/bin/lipo "$binary" -verify_arch "$cpu"; then
      echo "Missing $cpu code in $binary" >&2
      return 1
    fi
  done
  echo "Verified arm64 and x86_64 in $binary"
}

check_binary "$main"
minimum=$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")
for cpu in arm64 x86_64; do
  actual=$(xcrun vtool -arch "$cpu" -show-build "$main" | awk '$1 == "minos" {print $2}')
  if [[ "$actual" != "$minimum" ]]; then
    echo "Unexpected $cpu deployment target $actual, expected $minimum" >&2
    exit 1
  fi
done
/usr/bin/find "$app" -type f -print0 | while IFS= read -r -d '' path; do
  [[ "$path" == "$main" ]] && continue
  kind=$(/usr/bin/file -b -E "$path")
  case "$kind" in
    Mach-O*) check_binary "$path" ;;
  esac
done
