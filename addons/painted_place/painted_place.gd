# PaintedPlace: a 3D blockout, painted by an image model, lit live.
#
# 1. Build the place from plain meshes (boxes are enough) under this node. Each mesh gets a LABEL: what it stands for.
#    The label comes from the mesh's `label` metadata, or else from the first word of its name ("wall", "wall_2" and
#    "Wall3" are all walls). Unlabelled meshes are "thing". Each label is drawn in its own flat colour (LABELS).
# 2. capture() renders the blockout in those flat colours, unlit, from the fixed view your game camera uses, as one or
#    more tiles, and writes tiles.json beside them.
# 3. An image model paints each tile (tools/paint_tiles.sh). The prompt says what each colour stands for and forbids
#    painted light on the ground.
# 4. tools/join_tiles.py joins the painted tiles into painting.png + painting.json.
# 5. Point `painting` at that folder. Every face shows the part of the painting that was painted over it, projected
#    along the capture view. Your lamps light it, painted neon glows, and floors reflect the scene (PlanarMirror).
#
# This works for games whose camera keeps (roughly) one angle: isometric and top-down 3D. Faces the capture view could
# not see get whatever was painted in front of them, so keep the camera near the capture angle.
@icon("res://addons/painted_place/icon.svg")
class_name PaintedPlace
extends Node3D

const SURFACE := preload("res://addons/painted_place/painted_surface.gdshader")
const MIRROR := preload("res://addons/painted_place/planar_mirror.gd")

const FLOOR_LAYER := 1 << 16     # visual layer 17: floors (the mirror camera leaves them out: it looks up through them)
const PLACE_LAYER := 1 << 17     # visual layer 18: everything else in the place (the capture camera sees only the place)

## Label -> [flat colour, what it stands for]. The prompt in prompts/ uses the same words. Add your own.
const LABELS := {
	"floor": ["#b9bcc4", "ground people walk on"],
	"road": ["#3b4660", "ground at the same level where nobody walks: a road, a lane"],
	"thing": ["#d8402e", "anything standing on the ground: stalls, machines, benches, planters, vehicles"],
	"shop": ["#9bbf3b", "a shopfront or door: a thin panel in a wall"],
	"sign": ["#e08ad0", "a sign or screen"],
	"wall": ["#6a5a8c", "a building's wall"],
	"steel": ["#5a5e68", "gantries, ledges, bridges"],
	"step": ["#7c8088", "steps and low walls"],
	"roof": ["#4a5878", "a roof seen from above"],
}
## Labels that are floors: no painted glow, and wet if `wet_floors` is on.
const FLOOR_LABELS := ["floor", "road"]

## A folder holding painting.png and painting.json (from tools/join_tiles.py). Empty: show the label colours.
@export_dir var painting := ""
## Show the flat label colours instead of the painting (to build and check the blockout).
@export var show_labels := false
## Floors reflect the scene through a planar mirror.
@export var wet_floors := true
## Floor labels that stay dry, e.g. ["floor"] for a dry quay beside reflecting water ("road").
@export var dry_labels: PackedStringArray = []
## The height of the floors the mirror reflects in.
@export var floor_height := 0.0
@export_group("Light")
## How much live light the painting takes.
@export_range(0.0, 2.0) var lit := 1.0
## How much of the painting shows with no light on it, so nothing is a black hole.
@export_range(0.0, 1.0) var unlit_floor := 0.16
## Emission of the parts painted as light sources (bright and saturated).
@export_range(0.0, 3.0) var glow := 0.7
## Reflection strength on wet floors.
@export_range(0.0, 2.0) var reflection := 1.0
## 0: even polished floors. 1: standing water in low places.
@export_range(0.0, 1.0) var puddles := 1.0

var mirror: Node3D
var _mats: Dictionary = {}       # label -> ShaderMaterial
var _tex: Texture2D
var _frame: Dictionary = {}


func _ready() -> void:
	refresh()
	if wet_floors and not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		mirror = MIRROR.new()
		mirror.name = "FloorMirror"
		mirror.set("plane_y", floor_height)
		mirror.set("leave_out", FLOOR_LAYER)
		add_child(mirror)


func _process(_delta: float) -> void:
	if mirror == null:
		return
	for label: String in FLOOR_LABELS:
		var m := _mats.get(label) as ShaderMaterial
		if m != null:
			m.set_shader_parameter("mirror_tex", mirror.call("tex"))
			m.set_shader_parameter("mirror_texel", mirror.call("texel"))


## Re-reads the labels and the painting. Call it after adding meshes, or after a new painting is joined.
func refresh() -> void:
	_tex = null
	_frame = {}
	if painting != "":
		load_painting(painting)
	for mi: MeshInstance3D in meshes():
		var label := label_of(mi)
		mi.material_override = material(label)
		mi.layers = FLOOR_LAYER if label in FLOOR_LABELS else (1 | PLACE_LAYER)
	_sync()


## Loads painting.png and painting.json from a folder. In the editor and when run from the project, the PNG is read
## straight from disk, so a newly joined painting shows on the next run without a reimport. In an exported game it is
## loaded as the imported texture.
func load_painting(dir: String) -> bool:
	var png := dir.path_join("painting.png")
	var js := dir.path_join("painting.json")
	if not FileAccess.file_exists(js):
		push_warning("PaintedPlace: no painting.json in %s (join the painted tiles with tools/join_tiles.py)" % dir)
		return false
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(js))
	var disk := ProjectSettings.globalize_path(png)
	var img: Image = null
	if FileAccess.file_exists(disk) or FileAccess.file_exists(png) and not ResourceLoader.exists(png):
		img = Image.load_from_file(disk)
	if img != null:
		img.generate_mipmaps()
		_tex = ImageTexture.create_from_image(img)
	elif ResourceLoader.exists(png):
		_tex = load(png) as Texture2D
	if _tex == null or not (j is Dictionary):
		push_warning("PaintedPlace: could not read the painting in %s" % dir)
		_tex = null
		return false
	_frame = j
	_sync()
	return true


## Every MeshInstance3D in the place.
func meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		if not n.has_meta("paint_skip"):
			out.append(n as MeshInstance3D)
	return out


## A mesh's label: its `label` metadata, else the first word of its name if that is a label, else "thing".
func label_of(mi: MeshInstance3D) -> String:
	if mi.has_meta("label"):
		return String(mi.get_meta("label"))
	var word := ""
	for ch: String in String(mi.name).to_lower():
		if ch < "a" or ch > "z":
			break
		word += ch
	return word if LABELS.has(word) else "thing"


## The shared material for a label.
func material(label: String) -> ShaderMaterial:
	if not _mats.has(label):
		var m := ShaderMaterial.new()
		m.shader = SURFACE
		m.set_shader_parameter("base", Color(String((LABELS.get(label, LABELS["thing"]) as Array)[0])))
		m.set_shader_parameter("is_floor", label in FLOOR_LABELS)
		_mats[label] = m
	return _mats[label] as ShaderMaterial


func _sync() -> void:
	var on := _tex != null and not show_labels
	for label: String in _mats:
		var m := _mats[label] as ShaderMaterial
		m.set_shader_parameter("label_view", show_labels)
		m.set_shader_parameter("paint_on", on)
		m.set_shader_parameter("lit_k", lit)
		m.set_shader_parameter("own_k", unlit_floor)
		m.set_shader_parameter("glow_k", glow)
		m.set_shader_parameter("mirror_k", reflection if (wet_floors and on and not label in dry_labels) else 0.0)
		m.set_shader_parameter("puddles", puddles)
		if on:
			var x: Array = _frame["x"]
			var y: Array = _frame["y"]
			m.set_shader_parameter("paint_tex", _tex)
			m.set_shader_parameter("paint_x", Vector3(x[0], x[1], x[2]))
			m.set_shader_parameter("paint_y", Vector3(y[0], y[1], y[2]))
			m.set_shader_parameter("paint_min", Vector2(_frame["min"][0], _frame["min"][1]))
			m.set_shader_parameter("paint_size", Vector2(_frame["size"][0], _frame["size"][1]))


## Renders the blockout in flat label colours, unlit, from a fixed view, as tiles for painting.
##   view: the camera rotation to capture from (use your game camera's global_basis).
##   centres: world points to centre a tile on (e.g. points along a street). One tile per point.
##   tile_width: metres across one tile. px: the tile's size in pixels (match the image model's output, e.g. 1536x1024).
## Writes <out_dir>/tile_N.png and tiles.json. Await it: `await place.capture(...)`.
func capture(out_dir: String, view: Basis, centres: Array[Vector3], tile_width: float, px := Vector2i(1536, 1024)) -> void:
	var was := show_labels
	show_labels = true
	_sync()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sv := SubViewport.new()
	sv.size = px
	sv.world_3d = get_world_3d()
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_4X
	sv.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	sv.transparent_bg = false
	add_child(sv)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.cull_mask = PLACE_LAYER | FLOOR_LAYER
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	cam.environment = env
	var h := tile_width * float(px.y) / float(px.x)
	cam.size = h
	cam.near = 0.5
	cam.far = 2000.0
	sv.add_child(cam)
	cam.current = true
	var bx := view.x.normalized()
	var by := view.y.normalized()
	var bz := view.z.normalized()
	var tiles: Array = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in centres.size():
		var c := centres[i]
		cam.global_transform = Transform3D(Basis(bx, by, bz), c + bz * 500.0)
		for k in 4:
			await RenderingServer.frame_post_draw
		var nm := "tile_%d" % i
		sv.get_texture().get_image().save_png(out_dir.path_join(nm + ".png"))
		var cc := Vector2(c.dot(bx), c.dot(by))
		tiles.append({"name": nm, "cx": cc.x, "cy": cc.y, "w": tile_width, "h": h})
		lo = Vector2(minf(lo.x, cc.x - tile_width * 0.5), minf(lo.y, cc.y - h * 0.5))
		hi = Vector2(maxf(hi.x, cc.x + tile_width * 0.5), maxf(hi.y, cc.y + h * 0.5))
	var f := FileAccess.open(out_dir.path_join("tiles.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"x": [bx.x, bx.y, bx.z], "y": [by.x, by.y, by.z], "min": [lo.x, lo.y], "max": [hi.x, hi.y],
		"px": [px.x, px.y], "tiles": tiles}, "  "))
	f.close()
	sv.queue_free()
	show_labels = was
	_sync()
