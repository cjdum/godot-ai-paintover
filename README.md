# Painted Places for Godot 4

**Hand-painted 3D environments from an image model, with live light and real reflections.** You build the place from plain boxes. An image model paints it. The painting is projected back onto the boxes, so it stands up in 3D: characters walk behind things, lamps light it, neon glows and the wet street reflects whatever moves.

<p align="center">
  <img src="media/street_walk.webp" alt="Walking down a painted neon street: shops, signs and stalls painted by an image model, lit live, with reflections in the wet floor" width="100%">
  <br><sub>A street made this way, from the game this pipeline was built for.</sub>
</p>

Image models paint beautiful scenes, but a picture isn't a level: it has no depth, nothing stands up, the light is baked in and it falls apart the moment the camera moves. Asking a model to draw from a 3D render usually gives you a new picture that ignores your layout. This pipeline fixes the layout first and lets the model only *paint*:

1. **You decide where everything is.** The place is blocked out in boxes, each tagged with what it stands for (floor, wall, shopfront, sign, thing standing on the ground...).
2. **The model paints it from your game camera's angle,** with a prompt that tells it what each flat colour means and forbids painted light on the ground.
3. **The painting is projected back onto the boxes** from the same angle. Every box shows the part of the painting that was painted over it.
4. **All light is live.** Your lamps light the painting. Parts that were painted as light sources (neon, screens, lit windows) glow on their own. Floors reflect the scene through a mirror camera, so the reflections move.

<p align="center">
  <img src="media/pipeline.jpg" width="100%" alt="Left: flat label-colour blockout. Middle: the painted version. Right: in game with live light and reflections.">
  <br><sub><b>Blockout</b> → <b>painted</b> → <b>in game</b>, with live light, reflections and the player</sub>
</p>

It fits games with a camera that keeps one angle: isometric and top-down 3D, like Hyper Light Drifter, Disco Elysium or Diablo. The look is close to a painted background, but it's real geometry.

## What's here

| | |
|---|---|
| [`addons/painted_place/`](addons/painted_place) | `PaintedPlace`: tags the blockout, captures it, loads the painting, projects it with live light. `PlanarMirror`: reflections for wet floors. |
| [`tools/codex_img.sh`](tools/codex_img.sh) | Generates an image from the command line with the [Codex CLI](https://github.com/openai/codex), on your ChatGPT plan: one at a time, with a lock, so several agents or terminals can share it. Useful on its own. |
| [`tools/paint_tiles.sh`](tools/paint_tiles.sh) | Paints every capture tile, each with its own list of contents. Skips tiles already painted. |
| [`tools/join_tiles.py`](tools/join_tiles.py) | Joins painted tiles into one painting, with soft seams. |
| [`prompts/`](prompts) | The prompt that worked, and a template to fill in. |
| [`demo/`](demo) | A small neon street, captured and painted with these tools. Open the folder in Godot and press Play. |

## The demo

<p align="center">
  <img src="media/demo_before_after.jpg" width="100%" alt="The demo street as labelled boxes, and the same frame painted">
  <br><sub>The demo: the boxes in <code>demo/demo.gd</code>, and the same frame after two Codex paintings</sub>
</p>

<p align="center"><img src="media/demo_walk.webp" width="100%" alt="The painted demo street with a walker and live reflections"></p>

The painting in `demo/painted` was made by the tools in this repo from `demo/capture`, with `prompts/neon_street.txt` and the lists in `demo/contents`. The walker is a plain capsule: it is lit by the same lamps and shows in the wet floor.

Keys: `1` labels / painting, `2` reflections, `3` lamps.

## Make your own

**1. Block out the place** under a `PaintedPlace` node with plain meshes (boxes are enough). Name each one for what it is: `floor`, `road`, `wall`, `shop`, `sign`, `thing`, `steel`, `step`, `roof`. The first word of the name counts, so `wall_2` and `Wall3` are walls. You can also set a `label` metadata. Unnamed meshes count as `thing`.

| Label | Colour | Stands for |
|---|---|---|
| `floor` | light grey | ground people walk on |
| `road` | dark blue-grey | ground at the same level where nobody walks |
| `thing` | red-orange | anything standing on the ground: stalls, machines, benches, vehicles |
| `shop` | yellow-green | a shopfront or door, a thin panel in a wall |
| `sign` | pink | a sign or screen |
| `wall` | violet | a building's wall |
| `steel` | mid grey | gantries, ledges, bridges |
| `step` | grey | steps and low walls |
| `roof` | slate | a roof seen from above |

Turn on `show_labels` to see the blockout in these colours.

**2. Capture it** from your game camera's angle, as tiles the size the image model paints (1536×1024 by default):

```gdscript
await place.capture("res://my_place/capture", camera.global_basis,
		[Vector3(-10, 2, -2), Vector3(10, 2, -2)] as Array[Vector3], 30.0)   # tile centres, metres across a tile
```

**3. Paint the tiles.** Write a prompt from [`prompts/TEMPLATE.txt`](prompts/TEMPLATE.txt), and a short `tile_N.txt` per tile saying what's in it. Then:

```bash
tools/paint_tiles.sh my_place/capture my_place/painted my_prompt.txt my_place/contents
```

Codex uses the model in your Codex config. If every call fails with "not supported when using Codex with a ChatGPT account", update the Codex CLI first (`brew upgrade codex` or `npm i -g @openai/codex`): an old CLI asks for models that no longer exist. To pick a model for one run: `CODEX_IMG_MODEL=<model> tools/paint_tiles.sh ...`. On failure the script prints the end of Codex's own output, so you can see why.

Any image model works: paint the tiles however you like and save them with the same names. The script uses Codex because it's on a plan many people already pay for, and it can be scripted.

**4. Join them:**

```bash
python3 tools/join_tiles.py my_place/capture my_place/painted
```

**5. Set `painting`** on the `PaintedPlace` to that folder. Add lamps (`OmniLight3D`s) where things should glow. Done.

## What we learned about getting a model to paint a layout

These cost a lot of images to find out:

- **Codex paints inside shapes far more reliably than it keeps empty ground empty.** Give everything that should stand up a box, roughly its real size. If the model still paints a tree on bare ground, add a box there rather than repainting: the painting then stands up on it.
- **Forbid painted light on the ground, or the illusion breaks.** Painted light pools, reflections and shadows don't move when things move. The light rule in the prompt, "flat even light on surfaces, but light sources painted switched on", is what makes live lighting work. The shader treats bright, saturated pixels as light sources, so only real light sources may be bright.
- **Say "NOT violet"** (and the same for every label colour), or the label colour survives into the painting.
- **Don't attach a finished tile as a style reference.** The model copies its layout and objects into the new tile. The same prompt text keeps the style consistent enough.
- **Give each tile its own contents.** Without a per-tile list, the model repeats the same advert, shop or rooftop bar across tiles, and players notice at once.
- **It writes borrowed names** (real brands, famous fictional cities). Forbid them in the prompt, give it invented names to use ("the invented name 'KARAOKE 88'"), and read every sign.
- **It edits one thing well** if asked plainly: "change ONE thing only: ...".
- **It cuts a painting into layers cleanly** if asked to replace everything else with flat magenta (#FF00FF). Useful for parallax plates.

## Layout rules for a fixed high camera

- You see two faces of every building and its top. Put the fronts that matter on the faces the camera sees.
- **Nothing tall between the camera and walkable ground.** A thing of height h hides about 1.1 × h of floor behind it at a 42° camera. Keep the near side low; let tall walls on the far side rise out of the frame.
- No two faces within a few centimetres of each other: they flicker in the capture and in the game.
- Faces the capture can't see get whatever was painted in front of them, so keep the game camera near the capture angle.
- **Where two tiles overlap, they were painted separately and may disagree** (in the demo, one tile painted a box as scooters, the other as a van). `join_tiles.py` lets the later tile in `tiles.json` win, with a soft edge. Keep overlaps narrow, and name the things in the overlap the same way in both tiles' contents lists.

## Settings

| Property | Default | What it does |
|---|---|---|
| `painting` | | Folder with `painting.png` and `painting.json`. |
| `show_labels` | off | Show the flat label colours. |
| `wet_floors` | on | Floors reflect the scene. |
| `floor_height` | 0 | Height of the mirror plane. |
| `lit` | 1.0 | How much live light the painting takes. |
| `unlit_floor` | 0.16 | How much of the painting shows with no lamp on it, so nothing is a black hole. |
| `glow` | 0.7 | Emission of parts painted as light sources. |
| `reflection` | 1.0 | Reflection strength. |
| `puddles` | 1.0 | 0: evenly polished floors (indoors). 1: standing water in low places. |

The painting PNG is read straight from disk while you work, so a new painting shows on the next run with no reimport. Exported games load the imported texture instead.

## Pairs well with

[**godot-pixel-camera**](https://github.com/cjdum/godot-pixel-camera): the game renders these places through it, as stable pixel art. `PlanarMirror` detects it and reflects at the same low resolution.

More from the same project: [**game-dev-skills**](https://github.com/cjdum/game-dev-skills), six skills that make Claude Code think like a game designer.

## License

MIT. See [LICENSE](LICENSE). The demo painting was made by an image model from the demo's own blockout.
