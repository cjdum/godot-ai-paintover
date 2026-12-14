<h1 align="center">Plain Boxes to a Painted Neon Street</h1>

<p align="center">
  <b>AI paint-over for Godot 4: block a level out in boxes, an image model paints it from your camera, and the paint is projected back onto the real 3D geometry.</b><br>
  Then real lights, wet-floor reflections and any post-process look you like go on top, live, while you play.
</p>

<p align="center">
  <img alt="Godot 4" src="https://img.shields.io/badge/Godot-4.x-478cbf?logo=godotengine&logoColor=white">
  <img alt="Any image model" src="https://img.shields.io/badge/image%20model-any-ff3e9a">
  <img alt="Codex CLI" src="https://img.shields.io/badge/scripted%20with-Codex%20CLI-26d7e8">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-7a5cff">
</p>

<p align="center">
  <img src="media/demo_before_after.jpg" width="100%" alt="Left: the demo street as plain boxes in Godot. Right: the same frame after the paint-over, with shops, signs, stalls and reflections">
  <br><sub><b>Left:</b> the demo level, made of plain boxes. <b>Right:</b> the same frame after two AI paintings. The blue capsule is a live character.</sub>
</p>

<p align="center">
  <a href="media/versions.mp4"><img src="media/versions.webp" width="100%" alt="One street in my game, one camera: plain boxes, then the AI painting, then live lights, then reflections, then ten different looks, then real gameplay"></a>
  <br><sub>One camera, one street from my game. Boxes, then the painting, then live lights, then reflections, then ten looks, then gameplay. <a href="media/versions.mp4">Watch the MP4</a>.</sub>
</p>

<sub>The paint-over, live light and mirror floor are in this addon. The pixel looks are the <a href="https://github.com/cjdum/godot-3d-pixel-art">3D pixel-art camera</a>; the comic, ink and oil looks are post-process presets from my game.</sub>

## Try it on a new place: 4 minutes, every step timed

<p align="center">
  <img src="media/harbour_steps.jpg" width="100%" alt="Four timed steps: boxes at 0:46, flat label capture at 1:09, Codex painting at 3:56, the painted harbour lit live through a pixel camera at 4:09">
  <br><sub>A brand-new place, timed. <b>Every step, command and prompt is in <a href="showcase/STEPS.md">showcase/STEPS.md</a>.</b> Nothing retouched by hand.</sub>
</p>



## The demo that ships with it

Open `demo/demo.tscn` and run it (F6) to walk the painted street above with a live character, lights and reflections. Pressing Play runs the harbour from the timed walkthrough.

## Who it's for

Games with a **fixed camera angle**: isometric, top-down or three-quarter view, like Disco Elysium, Hyper Light Drifter or Diablo. If you can build a level from boxes but can't paint like a concept artist, this gets you a painted look on real 3D geometry.

Disco Elysium was made with a similar idea: artists painted over 3D renders of each area. This does the painting with an image model, or with your own brush. Paint the captures by hand and the rest of the pipeline works the same.

## Why not just generate a background?

An AI picture of a street isn't a level. It has no depth, nothing stands up, its light is baked in, and if you ask for "this layout" you get a new picture that ignores it. So this pipeline fixes the layout first and lets the model only **paint**:

| | A generated background | This paint-over |
|---|---|---|
| Layout | whatever the model invents | yours, box by box |
| Characters walk behind things | ✗ | ✓ real geometry |
| Lighting | painted in, never changes | live lamps, glowing neon, shadows |
| Reflections | painted in | a real mirror floor, so moving things reflect |
| Level stays the same when you redo the art | ✗ | ✓ only the paint changes |

<p align="center">
  <img src="media/demo_walk.webp" width="100%" alt="The painted demo street with a walker reflected in the wet floor">
</p>

## How it works

<p align="center">
  <img src="media/pipeline.jpg" width="100%" alt="Left: flat label-colour blockout. Middle: the painted version. Right: in game with live light and reflections.">
  <br><sub>In the game it came from: <b>blockout</b> → <b>painted</b> → <b>in game</b></sub>
</p>

1. **Block out the level** with boxes, each named for what it is: floor, wall, shop, sign, thing...
2. **Capture it.** The addon renders the boxes in flat colours, one colour per kind, from your camera's angle.
3. **Paint it.** An image model gets the capture and a prompt that says what each colour means ("pink = a sign, red = something standing on the ground") and forbids painted lighting.
4. **Project it back.** Each box shows the part of the painting that was painted over it.
5. **Light it live.** Your lamps light the paint, bright painted signs glow on their own, and floors reflect the scene.

## Quick start

**Try the demo:** download this repo, open the folder in Godot 4 and press Play. Keys: `1` boxes / paint, `2` reflections, `3` lamps.

**Make your own place:**

1. Copy [`addons/painted_place/`](addons/painted_place) into your project. Add a **PaintedPlace** node and build the level under it from plain meshes, named by kind (`wall`, `wall_2`, `shop`...). Unnamed meshes count as `thing`.

2. Capture it from your game camera, in tiles the size an image model paints:

   ```gdscript
   await place.capture("res://my_place/capture", camera.global_basis,
   		[Vector3(-10, 2, -2), Vector3(10, 2, -2)] as Array[Vector3], 30.0)   # tile centres, tile width in metres
   ```

3. Paint the tiles. With the [Codex CLI](https://github.com/openai/codex) on your ChatGPT plan, one command paints them all:

   ```bash
   tools/paint_tiles.sh my_place/capture my_place/painted my_prompt.txt my_place/contents
   ```

   Or paint them however you like (another image model, or by hand) and save them with the same file names.

4. Join the tiles into one painting:

   ```bash
   python3 tools/join_tiles.py my_place/capture my_place/painted
   ```

5. Point the PaintedPlace's `painting` setting at that folder, add lamps, press Play.

Start your prompt from [`prompts/TEMPLATE.txt`](prompts/TEMPLATE.txt). [`prompts/neon_street.txt`](prompts/neon_street.txt) is the one that painted the demo.

## What's in the box

| | |
|---|---|
| [`showcase/`](showcase) | **Lantern Harbour**, the timed 4-minute place: its boxes, captures, paintings and [every step](showcase/STEPS.md). Run with `-- --pixel` for the pixel camera. |
| [`addons/pixel_camera/`](addons/pixel_camera) | The [3D pixel-art camera](https://github.com/cjdum/godot-3d-pixel-art), bundled for the showcase. |
| [`addons/painted_place/`](addons/painted_place) | **PaintedPlace**: tags the blockout, captures it, loads the painting, projects it with live light. **PlanarMirror**: wet-floor reflections. |
| [`tools/codex_img.sh`](tools/codex_img.sh) | Generates one image on your ChatGPT plan through the Codex CLI. For a fuller version with batches, edits and a Claude Code plugin, see [**codex-imagegen**](https://github.com/cjdum/codex-imagegen). |
| [`tools/paint_tiles.sh`](tools/paint_tiles.sh) | Paints every tile, each with its own list of contents. Skips tiles already painted. |
| [`tools/join_tiles.py`](tools/join_tiles.py) | Joins painted tiles into one painting (needs Pillow and NumPy). |
| [`prompts/`](prompts) | The prompt that worked, and a fill-in template. |
| [`demo/`](demo) | The neon street above: the boxes, the captures, the paintings. |

## The box labels

| Name | Colour in the capture | Means |
|---|---|---|
| `floor` | light grey | ground people walk on |
| `road` | dark blue-grey | ground at the same level that nobody walks on |
| `thing` | red-orange | anything standing on the ground: stalls, machines, benches, vehicles |
| `shop` | yellow-green | a shopfront or door, a thin panel on a wall |
| `sign` | pink | a sign or screen |
| `wall` | violet | a building's wall |
| `steel` | mid grey | gantries, ledges, bridges |
| `step` | grey | steps and low walls |
| `roof` | slate | a roof seen from above |

Turn on `show_labels` to see your level in these colours.

## Getting a model to respect your layout

These cost a lot of images to learn:

- **Give everything that stands up its own box.** Models paint inside shapes much more reliably than they leave empty ground empty. If one still paints a tree on bare ground, add a box there rather than repainting: the tree then stands up on it.
- **Forbid painted light on the ground.** Painted light pools, reflections and shadows don't move when things move, which breaks the effect. The rule "flat even light on surfaces, but light sources painted switched on" is what makes live lighting work, because the shader treats bright, saturated paint as a light source.
- **Say "NOT violet"** for every label colour, or the colour survives into the painting.
- **Don't attach a finished tile as a style reference.** The model copies its layout and objects. The same prompt text keeps the style consistent enough.
- **Give each tile its own contents list.** Otherwise the model repeats the same shop or advert on every tile.
- **It writes real brand names** and famous fictional places. Forbid them, give it invented names to use, and read every sign.
- **It edits one thing well** if asked plainly: "change ONE thing only: ...".
- **It cuts a painting into layers** if asked to replace everything else with flat magenta (#FF00FF). Useful for parallax.

<details>
<summary><b>Layout rules for a high fixed camera</b></summary>

- You see two faces of every building and its top. Put the fronts that matter on the faces the camera sees.
- **Nothing tall between the camera and walkable ground.** A thing of height h hides about 1.1 × h of floor behind it with a 42° camera. Keep the near side low and let tall walls on the far side rise out of frame.
- No two faces within a few centimetres of each other: they flicker in the capture and in the game.
- Faces the capture can't see get whatever was painted in front of them, so keep the game camera close to the capture angle.
- **Where two tiles overlap, they were painted separately and may disagree** (in the demo, one tile painted a box as scooters, the other as a van). The later tile in `tiles.json` wins, with a soft edge. Keep overlaps narrow, and name the things in the overlap the same way in both tiles' contents lists.

</details>

<details>
<summary><b>Settings</b></summary>

| Property | Default | What it does |
|---|---|---|
| `painting` | | Folder with `painting.png` and `painting.json`. |
| `show_labels` | off | Show the flat label colours instead of the paint. |
| `wet_floors` | on | Floors reflect the scene. |
| `floor_height` | 0 | Height of the mirror plane. |
| `lit` | 1.0 | How much live light the paint takes. |
| `unlit_floor` | 0.16 | How much paint shows with no lamp on it, so nothing turns into a black hole. |
| `glow` | 0.7 | How brightly painted light sources glow. |
| `reflection` | 1.0 | Reflection strength. |
| `puddles` | 1.0 | 0: evenly polished floors (indoors). 1: standing water in low places. |

While you work, the painting is read straight from disk, so a new painting shows on the next run with no reimport. Exported games load the imported texture instead.

</details>

<details>
<summary><b>Codex troubleshooting</b></summary>

- **"Not inside a trusted directory":** the scripts already pass `--skip-git-repo-check`. Update to the latest version of this repo.
- **"Not supported when using Codex with a ChatGPT account":** update the Codex CLI (`brew upgrade codex` or `npm i -g @openai/codex`). An old CLI asks for models that no longer exist. To pick a model for one run: `CODEX_IMG_MODEL=<model> tools/paint_tiles.sh ...`.
- **Anything else:** on failure the script prints the end of Codex's own output, so you can see why.
- Each image takes a minute or two and uses part of your plan's quota.

</details>

## FAQ

**Can the camera move?** It can pan, follow and zoom a little. It shouldn't rotate far from the capture angle: faces the capture never saw have no paint of their own.

**Which image model?** Any model that can repaint an image you give it. The scripts use Codex because it's on a plan many people already pay for and it can be scripted.

**Is it only for neon cities?** No. The prompt sets the look. Change the style section of the template to paint a forest, a dungeon or an office.

**Does it work with pixel art?** Yes: [godot-3d-pixel-art](https://github.com/cjdum/godot-3d-pixel-art) renders these places as stable pixel art, and the mirror detects it and reflects at the same resolution. The game this came from uses both.

## Where it came from

It's the art pipeline of a neon-noir game I built in Godot with AI agents. Every street in it was made this way.

<p align="center">
  <img src="media/street_walk.webp" alt="Walking down a painted neon street in the game this pipeline was built for" width="100%">
</p>

**More from the same game:**
- [**codex-imagegen**](https://github.com/cjdum/codex-imagegen): give Claude Code image generation, on the ChatGPT plan you already pay for. No API key.
- [**godot-3d-pixel-art**](https://github.com/cjdum/godot-3d-pixel-art): make a 3D game look like crisp pixel art with no shimmer. One node.
- [**claude-gamedev-skills**](https://github.com/cjdum/claude-gamedev-skills): six skills that make Claude Code think like a game designer.

If this saved you from painting a city by hand, a ⭐ helps other people find it.

## License

MIT. See [LICENSE](LICENSE). The demo paintings were made by an image model from the demo's own boxes.
