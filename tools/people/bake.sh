#!/bin/bash
# Makes everybody (folk.py) again and packs them into art/people/ for the game. Only needed after changing them;
# the game ships with the finished people.
#   tools/people/bake.sh               everyone
#   tools/people/bake.sh hank danny    only these
# Needs Godot, Python 3 with numpy, scipy and Pillow (PY=/path/to/python to choose one), and MakeHuman's free CC0
# data in ~/cryptid-tools/makehuman (MH_DATA=/folder for another place):
#   addon/   the MPFB add-on unpacked (extensions.blender.org/add-ons/mpfb, 2.0.18): only its data folder is read
#   assets/  "MakeHuman system assets" unpacked (static.makehumancommunity.org/assets/assetpacks)
set -e
cd "$(dirname "$0")/../.."
OUT="${TMPDIR:-/tmp}/cf_people"
rm -rf "$OUT" && mkdir -p "$OUT"
export OPENBLAS_NUM_THREADS=1 VECLIB_MAXIMUM_THREADS=1
"${PY:-python3}" tools/people/bake.py "$OUT" "$@"
"${GODOT:-godot}" --headless --path . --script tools/people/pack.gd -- "$OUT" | grep -E "total|ERROR"
