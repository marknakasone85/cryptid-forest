#!/bin/zsh
# Build the Windows and Linux downloads of both games, all from this Mac:
#   builds/SurviveCryptidForest-Part1-windows.zip, -Part2-windows.zip   a folder with "Survive Cryptid Forest Part 1.exe"
#   builds/SurviveCryptidForest-Part1-linux.zip,   -Part2-linux.zip     a folder with SurviveCryptidForestPart1.x86_64
# Each program has its game packed inside it: one file to double-click. (The Mac apps: tools/build_mac.sh.)
#
#   tools/build_pc.sh
#   BUILD_DIR=/some/folder tools/build_pc.sh
#
# Needs Godot 4.7.2 and, in ~/Library/Application Support/Godot/export_templates/4.7.2.stable/,
# windows_release_x86_64.exe, linux_release.x86_64 and version.txt (from the same .tpz as macos.zip).
set -euo pipefail

PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${BUILD_DIR:-$PROJECT/builds}"
[[ "$OUT" = /* ]] || OUT="$PROJECT/$OUT"
TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/4.7.2.stable"
for t in windows_release_x86_64.exe linux_release.x86_64 version.txt; do
  if [[ ! -f "$TEMPLATES/$t" ]]; then
    echo "Missing export template: $TEMPLATES/$t" >&2
    exit 1
  fi
done

GODOT="$(command -v godot || true)"
if [[ -z "$GODOT" && -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
  GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
fi
if [[ -z "$GODOT" ]]; then
  echo "Godot not found. Install it with: brew install --cask godot" >&2
  exit 1
fi

mkdir -p "$OUT"
touch "$OUT/.gdignore"
echo "==> Importing assets"
"$GODOT" --headless --path "$PROJECT" --import
echo "==> Writing the licences of Godot and everything in it"
"$GODOT" --headless --path "$PROJECT" -s tools/licences.gd -- "$PROJECT/THIRD_PARTY_LICENSES.txt"

# Each: preset name, system, game folder, program name, zip name.
for spec in \
  "Windows|windows|Survive Cryptid Forest Part 1|Survive Cryptid Forest Part 1.exe|SurviveCryptidForest-Part1-windows.zip" \
  "Windows Part 2|windows|Survive Cryptid Forest Part 2|Survive Cryptid Forest Part 2.exe|SurviveCryptidForest-Part2-windows.zip" \
  "Linux|linux|Survive Cryptid Forest Part 1|SurviveCryptidForestPart1.x86_64|SurviveCryptidForest-Part1-linux.zip" \
  "Linux Part 2|linux|Survive Cryptid Forest Part 2|SurviveCryptidForestPart2.x86_64|SurviveCryptidForest-Part2-linux.zip"; do
  parts=("${(@s:|:)spec}")
  PRESET="$parts[1]"; SYSTEM="$parts[2]"; GAME="$parts[3]"; FILE="$parts[4]"; ZIP="$OUT/$parts[5]"
  DIR="$OUT/$SYSTEM/$GAME"
  rm -rf "$DIR" "$ZIP"
  mkdir -p "$DIR"

  echo "==> Exporting $PRESET"
  "$GODOT" --headless --path "$PROJECT" --export-release "$PRESET" "$DIR/$FILE"
  if [[ ! -s "$DIR/$FILE" ]]; then
    echo "Export failed: no $DIR/$FILE" >&2
    exit 1
  fi
  chmod +x "$DIR/$FILE"
  cp "$PROJECT/LICENSE" "$DIR/LICENSE.txt"
  cp "$PROJECT/THIRD_PARTY_LICENSES.txt" "$DIR/THIRD_PARTY_LICENSES.txt"

  # a plain zip: keeps Linux's permission to run, no Mac extras
  (cd "$OUT/$SYSTEM" && COPYFILE_DISABLE=1 zip -qrX "$ZIP" "$GAME")
  echo "Zip: $ZIP ($(du -h "$ZIP" | cut -f1))"
done
