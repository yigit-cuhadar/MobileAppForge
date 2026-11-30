#!/bin/sh
# Renders a recipe for review into <out dir>: a sheet of the key poses (or the
# loop) for the correct form and one per shown mistake, each limb's stretch
# printed per key.
#   preview.sh <rig.npz> <recipe.json> <kits.json> <look.json> <out dir>
#              [keys|loop|hands] [main parts] [secondary parts]
# Parts are comma-separated (render.py). BLENDER names Blender's binary
# (default: the macOS app's).
set -e
rig=$1 recipe=$2 kits=$3 look=$4 out=$5 mode=${6:-keys}
here=$(dirname "$0")
label=$(basename "$recipe" .json)
blender=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
mkdir -p "$out/frames"
rm -f "$out/frames/${label}"_* "$out/frames/${label}"-m*
"$blender" -b --python "$here/render.py" -- "$rig" "$recipe" "$kits" "$look" "$out/frames" "$mode" \
  --main "${7:-}" --secondary "${8:-}" 2>&1 | grep -E "^KEY|Error|Traceback|^  File" || true
for clip in $(ls "$out/frames" | grep "^$label.*\.png$" | sed -E 's/_[kf][0-9]+_v[0-9]+\.png$//' | sort -u); do
  if [ "$mode" != loop ]; then
    python3 "$here/sheet.py" keys "$out/frames" "$clip" "$look" "$out/${clip}_$mode.png"
  else
    python3 "$here/sheet.py" loop "$out/frames" "$clip" "$look" "$out/$clip.webp"
  fi
done
