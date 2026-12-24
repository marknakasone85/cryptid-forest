#!/bin/bash
# Sculpts the monsters' bodies (bodies.py) and packs them into art/monsters/ for the game.
# Only needed after changing bodies.py; the game ships with the finished meshes.
#   tools/monsters/bake.sh            all of them
#   tools/monsters/bake.sh bf_ wd_    only the parts whose names start so
# Needs Godot, and Python 3 with numpy and scipy (PY=/path/to/python to choose one).
set -e
cd "$(dirname "$0")/../.."
OUT="${TMPDIR:-/tmp}/cf_monster_clay"
rm -rf "$OUT" && mkdir -p "$OUT"
"${PY:-python3}" tools/monsters/bodies.py "$OUT" "$@"
"${PY:-python3}" tools/monsters/wing.py "$OUT/moth_wing.png"
"${GODOT:-godot}" --headless --path . --script tools/monsters/pack.gd -- "$OUT" | grep -E "tris|total|wing|ERROR"
