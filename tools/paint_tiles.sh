#!/bin/zsh
# Paints every capture tile with the image model.
#   tools/paint_tiles.sh <capture dir> <painted dir> <prompt.txt> [contents dir]
# The prompt file is the shared prompt (see prompts/place.txt). If <contents dir>/tile_N.txt exists, its text is added
# after the prompt: what is in THIS tile (its own shops and signs), which stops the model repeating the same things.
# Tiles already painted are skipped, so you can re-run it after a failure or delete one tile to redo it.
set -u
cap="$1"; out="$2"; promptf="$3"; contents="${4:-}"
here="${0:A:h}"
mkdir -p "$out"
for tile in "$cap"/tile_*.png; do
  nm="${tile:t:r}"
  [[ -s "$out/$nm.png" ]] && { echo "$nm: already painted"; continue; }
  prompt="$(cat "$promptf")"
  [[ -n "$contents" && -f "$contents/$nm.txt" ]] && prompt="$prompt $(cat "$contents/$nm.txt")"
  echo "$nm: painting..."
  "$here/codex_img.sh" "$out/$nm.png" "$prompt" "$tile" || echo "$nm: failed (run again to retry)"
done
