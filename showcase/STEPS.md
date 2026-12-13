# Lantern Harbour: a new place in 4 minutes, every step

A real, timed run from Dec 13, 2026. A brand-new place, built from an empty file to a lit, pixel-art level you can walk through, by Claude Code and the Codex CLI. Nothing was retouched by hand. The clock started when the work started and stopped at the first finished frame.

![The four steps with their times](../media/harbour_steps.jpg)

| Clock | Step | What happened |
|---|---|---|
| 0:00 | Ask | Claude Code was asked for a new place: a cozy fantasy harbour at dusk. |
| 0:46 | **Boxes** | Claude Code wrote [`harbour.gd`](harbour.gd): about 50 boxes, each named for what it is (`floor`, `road`, `wall`, `roof`, `shop`, `sign`, `thing`, `steel`, `step`), plus lanterns and a moonlight. No modelling, no art. |
| 1:09 | **Capture** | One command renders the boxes flat, one colour per label, from the game camera's own angle, as two 1536×1024 tiles. |
| 1:31 | **Prompt** | Claude Code wrote [`prompts/lantern_harbour.txt`](../prompts/lantern_harbour.txt) from the [template](../prompts/TEMPLATE.txt): what each colour should become, and a hard rule to paint no light, shadow or reflection. |
| 3:56 | **Paint** | Codex painted both tiles on a ChatGPT plan: 2 images, about 70 seconds each. Every stall, boat, sign and window was invented by the model, inside the shapes it was given. |
| 4:07 | **Project** | `join_tiles.py` stitches the tiles. The addon projects the painting back onto the boxes. |
| 4:09 | **Light + pixels** | Live lanterns light the paint, lit windows glow, the water mirrors the quay, and the [3D pixel-art camera](https://github.com/cjdum/godot-3d-pixel-art) renders it all as stable pixel art. |

One fix after the first render: the dry cobbles reflected like a wet street. That became a new setting, `dry_labels`, so a place can keep dry ground beside reflecting water. It is in the addon now.

## Do it yourself

```bash
# 1. write your place as boxes (copy showcase/harbour.gd: override _build() and _lamps())
# 2. capture it
godot --path . res://showcase/harbour.tscn -- --labels --capture=$PWD/showcase/capture
# 3. paint every tile (Codex CLI, logged in with ChatGPT; or paint the tiles yourself)
tools/paint_tiles.sh showcase/capture showcase/paint_tiles prompts/lantern_harbour.txt
# 4. join and project
python3 tools/join_tiles.py showcase/capture showcase/paint_tiles --out showcase/painted
# 5. play it, through the pixel camera
godot --path . res://showcase/harbour.tscn -- --pixel
```

## Limits, honestly

- **The camera can't turn.** The painting is made for one view angle. It can pan and zoom, which is what fixed-camera games do.
- **The model draws inside your shapes, not exactly on them.** Edges wander a few pixels and an object can be drawn a little bigger than its box. From the game's own angle you don't notice. Swing the camera and you would.
- **2 images were enough here** because this harbour is small. A bigger place takes more tiles at about a minute each.
- **The boxes were written in one go,** with the demo's builder as the pattern to copy. A place with stairs, levels or interiors takes more back-and-forth.
