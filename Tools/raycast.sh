#!/bin/bash
# Generate the signed Script Commands alongside the executable that handles them.
set -euo pipefail
app="$1"
out="$app/Contents/Resources/Raycast"
mkdir -p "$out"
cp docs/wahoo.png "$out/wahoo.png"
"$app/Contents/MacOS/Wahoo" --list-actions | while IFS=$'\t' read -r action title; do
  [[ $action =~ ^[a-zA-Z0-9.]+$ && -n $title ]] || exit 1
  # Keep the path of the original command for existing Raycast hotkeys.
  file="$out/wahoo-$action.sh"
  if [[ "$action" == layout.pinwheel ]]; then file="$out/wahoo-layout.fib.sh"; fi
  cat > "$file" <<SCRIPT
#!/bin/sh
# @raycast.schemaVersion 1
# @raycast.title $title
# @raycast.mode silent
# @raycast.packageName Wahoo
# @raycast.icon ./wahoo.png
# @raycast.description $title using Wahoo on native macOS Spaces.

exec "\$(/usr/bin/dirname "\$0")/../../MacOS/Wahoo" --action '$action'
SCRIPT
  chmod 755 "$file"
done
