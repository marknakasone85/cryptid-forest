#!/bin/zsh
# Build the two double-clickable macOS apps, Survive Cryptid Forest Part 1 and Part 2 (universal: Apple Silicon +
# Intel, ad-hoc signed), and a zip of each for GitHub Releases / AirDrop.
#
#   tools/build_mac.sh
#
# Needs Godot 4.7.2 (brew install --cask godot) and its export templates in
# ~/Library/Application Support/Godot/export_templates/4.7.2.stable/ (at least macos.zip and version.txt).
# Output: builds/Survive Cryptid Forest Part 1.app and Part 2.app, builds/SurviveCryptidForest-Part1-mac.zip and -Part2-mac.zip
set -euo pipefail

PROJECT="$(cd "$(dirname "$0")/.." && pwd)"

GODOT="$(command -v godot || true)"
if [[ -z "$GODOT" && -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
  GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
fi
if [[ -z "$GODOT" ]]; then
  echo "Godot not found. Install it with: brew install --cask godot" >&2
  exit 1
fi

TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
if [[ ! -f "$TEMPLATES/macos.zip" ]]; then
  echo "Missing macOS export template: $TEMPLATES/macos.zip" >&2
  echo "Get Godot_v4.7.2-stable_export_templates.tpz from https://github.com/godotengine/godot/releases/tag/4.7.2-stable" >&2
  echo "and unzip templates/macos.zip + templates/version.txt into that folder." >&2
  exit 1
fi

echo "Using $("$GODOT" --version) at $GODOT"

mkdir -p "$PROJECT/builds"
# Keep Godot from scanning previous builds as project files.
touch "$PROJECT/builds/.gdignore"

echo "==> Importing assets"
"$GODOT" --headless --path "$PROJECT" --import
echo "==> Writing the licences of Godot and everything in it"
"$GODOT" --headless --path "$PROJECT" -s tools/licences.gd -- "$PROJECT/THIRD_PARTY_LICENSES.txt"

# Two games from the same code: Part 1, and Part 2 (the "part2" export feature: its own
# name, icon, saves and network games). Each: preset name, app name, zip name.
# (project.godot's own name stays the old one: it names the folder the saves are in, and the program inside the app)
for spec in "macOS|Survive Cryptid Forest Part 1|Cryptid Forest|SurviveCryptidForest-Part1-mac.zip" \
  "macOS Part 2|Survive Cryptid Forest Part 2|Cryptid Forest 2|SurviveCryptidForest-Part2-mac.zip"; do
  parts=("${(@s:|:)spec}")
  PRESET="$parts[1]"; APP_NAME="$parts[2]"; PROGRAM="$parts[3]"; ZIP="$PROJECT/builds/$parts[4]"
  APP="$PROJECT/builds/$APP_NAME.app"
  rm -rf "$APP" "$ZIP"

  echo "==> Exporting $APP_NAME.app"
  "$GODOT" --headless --path "$PROJECT" --export-release "$PRESET" "$APP"

  if [[ ! -x "$APP/Contents/MacOS/$PROGRAM" ]]; then
    echo "Export failed: $APP/Contents/MacOS/$PROGRAM is missing" >&2
    ls "$APP/Contents/MacOS" >&2 || true
    exit 1
  fi

  echo "==> Its own ID, so macOS keeps this game's Wi-Fi permission apart from other Godot games'"
  APP_ID="$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")"
  python3 "$PROJECT/tools/own_id.py" "$APP/Contents/MacOS/$PROGRAM" "$APP_ID"
  for key in CFBundleName CFBundleDisplayName; do   # the name in the menu bar, the Dock and System Settings
    /usr/libexec/PlistBuddy -c "Set :$key $APP_NAME" "$APP/Contents/Info.plist" 2>/dev/null \
      || /usr/libexec/PlistBuddy -c "Add :$key string $APP_NAME" "$APP/Contents/Info.plist"
  done
  codesign --force -s - --preserve-metadata=identifier,entitlements,flags,runtime "$APP"
  codesign --verify --deep --strict "$APP"

  echo "==> Zipping, with the licences beside it (everybody's work in the game has to be named: Godot's, and what's in it)"
  PACK="$(mktemp -d)"
  ditto "$APP" "$PACK/$APP_NAME.app"
  cp "$PROJECT/LICENSE" "$PACK/LICENSE.txt"
  cp "$PROJECT/THIRD_PARTY_LICENSES.txt" "$PACK/THIRD_PARTY_LICENSES.txt"
  ditto -c -k "$PACK" "$ZIP"
  rm -rf "${PACK:?}"

  echo
  echo "App: $APP ($(du -sh "$APP" | cut -f1))"
  echo "Zip: $ZIP ($(du -h "$ZIP" | cut -f1))"
  lipo -info "$APP/Contents/MacOS/$PROGRAM"
  codesign -dv "$APP" 2>&1 | grep -E '^(Identifier|Format|Signature)='
done
