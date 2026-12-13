#!/bin/zsh
# Generates one image with the Codex CLI (OpenAI's coding agent), on your ChatGPT plan, from the command line.
#   tools/codex_img.sh <out.png> "<image prompt>" [reference images...]
#
# Codex has an image tool; this asks it to make exactly one image and copy the PNG to <out.png>, then checks a PNG arrived.
# Reference images (a capture tile) are attached with -i. One image at a time across every terminal and agent on the
# machine: parallel calls swap each other's outputs, so it takes a lock (waits up to 25 min; a lock older than 20 min
# is treated as dead).
#
# Needs: the codex CLI, logged in (`codex login`). Each image takes a minute or two and uses part of your plan's quota.
# CODEX_IMG_MODEL=<model> picks the model for this call (default: your Codex config's). If Codex says your config's model
# "is not supported when using Codex with a ChatGPT account", set this to one your plan has.
set -u
if (( $# < 2 )); then
  echo "usage: codex_img.sh <out.png> \"<prompt>\" [reference images...]" >&2
  exit 2
fi
out="$1"; prompt="$2"; shift 2
LOCK="${TMPDIR:-/tmp}/codex-img.lock"
mkdir -p "$(dirname "$out")"
abs_out="$(cd "$(dirname "$out")" && pwd)/$(basename "$out")"
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  if [[ -d "$LOCK" ]] && (( $(date +%s) - $(stat -f %m "$LOCK" 2>/dev/null || stat -c %Y "$LOCK") > 1200 )); then rmdir "$LOCK" 2>/dev/null; continue; fi
  (( waited > 1500 )) && { echo "codex_img: lock busy for 25 min, giving up" >&2; exit 2; }
  (( waited == 0 )) && echo "codex_img: waiting for another image to finish..." >&2
  sleep 5; waited=$((waited + 5))
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
trap 'rmdir "$LOCK" 2>/dev/null; exit 130' INT TERM HUP   # a killed call must not strand the lock
rm -f "$abs_out"
msg="Use your image generation tool to create exactly one image, then copy the saved PNG from ~/.codex/generated_images/ to $abs_out with cp (never re-encode or pipe the image data). Do nothing else. Image prompt: $prompt"
log="$(mktemp -t codex_img)"
model=()
[[ -n "${CODEX_IMG_MODEL:-}" ]] && model=(-m "$CODEX_IMG_MODEL")
# stdin closed (codex waits on it otherwise); -i must come after the prompt; any folder, not only a git repo
if (( $# > 0 )); then
  codex exec --skip-git-repo-check "${model[@]}" -s workspace-write -c approval_policy='"never"' "$msg" -i "$@" </dev/null >"$log" 2>&1
else
  codex exec --skip-git-repo-check "${model[@]}" -s workspace-write -c approval_policy='"never"' "$msg" </dev/null >"$log" 2>&1
fi
if [[ -s "$abs_out" ]] && file "$abs_out" | grep -q PNG; then
  rm -f "$log"; echo "$abs_out"
else
  echo "codex_img: no PNG at $abs_out. The end of Codex's output:" >&2
  tail -n 8 "$log" >&2; rm -f "$log"; exit 1
fi
