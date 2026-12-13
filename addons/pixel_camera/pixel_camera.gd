# PixelCamera: draws the active Camera3D's view as stable, chunky pixel art.
#
# Add one PixelCamera node anywhere in the scene. It finds the viewport's current Camera3D, draws the 3D world
# once at low resolution, and scales it up with nearest-neighbour filtering so every "art pixel" is exactly
# `pixel_size` x `pixel_size` screen pixels. Gameplay keeps using your own camera: the PixelCamera only draws.
#
# What it fixes, compared with simply rendering to a small SubViewport:
#
# 1. No crawling or shimmering when the camera moves (the t3ssel8r technique). The low-resolution camera only
#    ever moves in whole texels across its own image plane, so each texel stays locked to the same bit of world.
#    The leftover sub-texel movement is applied as a shift of the upscaled picture in whole screen pixels, so the
#    view still follows smoothly instead of stepping one art pixel at a time.
#
# 2. No grid jumps when the zoom or height changes slightly. The texel size is held until it really changes
#    (more than `texel_keep`), and the grid is re-anchored where the camera is at that moment. Laying the grid
#    from the world origin with each frame's texel size makes far-from-origin scenes flash for a frame whenever
#    a camera shake or a step changes the texel size by a hair.
#
# 3. Thin lines don't break into dashes. With `supersample` above 1, each texel is rendered from n x n samples
#    and one sample is picked, never averaged: the middle one, unless a much brighter one exists (a neon strip,
#    a laser, a ring thinner than a texel), which then wins. Ink lines stay ink. No texel is a blend of colours.
#
# 4. Orthographic cameras with a negative near plane don't z-fight. The copy camera sits further back along
#    its axis with a positive near plane, which draws the same picture with far better depth precision.
#
# 5. Floating text stays sharp. Billboarded or always-on-top Label3Ds are drawn by a second, full-resolution
#    view on top, so names and damage numbers stay readable. Text that is part of the world stays pixelated.
#
# 6. Optional world-anchored ordered dither and OKLab posterize, in the same pass. The dither pattern is
#    anchored to the snapped grid, so it rides on the world instead of crawling across it.
@icon("res://addons/pixel_camera/icon.svg")
class_name PixelCamera
extends Node

const BLIT := preload("res://addons/pixel_camera/pixel_blit.gdshader")
const MARGIN := 2                    # extra texels on every side, so the smoothing shift never shows an edge
const TEXT_LAYER := 1 << 19          # visual layer 20 holds floating text while the PixelCamera is on
const ORTHO_BACK_M := 45.0           # how far back an orthographic copy camera sits

## Screen pixels per art pixel.
@export_range(1, 16) var pixel_size := 3
## Samples per art pixel along each side. 2 keeps thin bright lines whole; 1 is cheapest.
@export_range(1, 4) var supersample := 2
## Lock texels to the world (the anti-shimmer snap). Turn off to see the difference.
@export var snap := true
## Draw billboarded and no-depth-test Label3Ds sharp, over the pixels.
@export var sharp_text := true
## For a perspective camera: the height of the ground the snap is measured on.
@export var focus_height := 0.0
## How much the texel size may change (as a fraction) before the grid is re-anchored.
@export var texel_keep := 0.01
@export_group("Colour")
## Ordered (Bayer 4x4) dither strength. 0 is off.
@export_range(0.0, 2.0) var dither := 0.0
## Only dither smooth gradients (light falloff), never flat areas or hard edges.
@export var dither_gradients_only := true
## OKLab lightness levels. 0 is off.
@export_range(0, 32) var posterize_levels := 0
## OKLab chroma step. 0 is off.
@export_range(0.0, 0.2) var posterize_chroma := 0.0
## OKLab hue steps around the circle. 0 is off.
@export_range(0, 64) var posterize_hues := 0

## The camera being copied (found automatically: the viewport's current Camera3D).
var source: Camera3D
## Extra screen pixels per texel for a punch-in zoom, around `zoom_at` (a world point held where it is on screen).
var zoom_extra := 0
var zoom_at := Vector3.ZERO

var sv: SubViewport
var cam: Camera3D
var layer: CanvasLayer
var rect: ColorRect
var text_sv: SubViewport
var text_cam: Camera3D
var text_rect: TextureRect

var texel_m := 0.0                   # width of one texel on the focus ground, in metres
var texels := Vector2i.ZERO          # the low-resolution texture's size in texels
var shift_px := Vector2.ZERO         # the snap's leftover, as a shift of the picture in screen pixels
var origin_px := Vector2.ZERO        # where the texture's top-left corner lies on screen
var cell_index := Vector2i.ZERO      # the camera's whole-texel position, mod 4: anchors the dither to the world

var _draw_origin := Vector2.ZERO
var _draw_factor := 3

var _texel_ref := 0.0
var _anchor := Vector2.ZERO
var _texts: Dictionary = {}
var _root_3d_was := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 999           # after camera rigs have moved this frame
	sv = SubViewport.new()
	sv.name = "PixelViewport"
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	sv.gui_disable_input = true
	sv.audio_listener_enable_3d = false
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	sv.use_taa = false
	sv.use_debanding = false
	add_child(sv)
	cam = Camera3D.new()
	cam.name = "PixelCopyCamera"
	sv.add_child(cam)
	layer = CanvasLayer.new()
	layer.layer = -100           # under your HUD
	add_child(layer)
	rect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BLIT
	m.set_shader_parameter("low_tex", sv.get_texture())
	rect.material = m
	layer.add_child(rect)
	text_sv = SubViewport.new()
	text_sv.transparent_bg = true
	text_sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	text_sv.gui_disable_input = true
	text_sv.audio_listener_enable_3d = false
	add_child(text_sv)
	text_cam = Camera3D.new()
	text_cam.cull_mask = TEXT_LAYER
	var env := Environment.new()     # its own, so the text is drawn exactly as made: no glow, no grade
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	text_cam.environment = env
	text_sv.add_child(text_cam)
	text_rect = TextureRect.new()
	text_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	text_rect.stretch_mode = TextureRect.STRETCH_SCALE
	text_rect.texture = text_sv.get_texture()
	layer.add_child(text_rect)
	var root := get_tree().root
	_root_3d_was = root.disable_3d
	_sync_settings(root)
	get_tree().node_added.connect(_on_node_added)
	_scan(root)
	update_view()


func _exit_tree() -> void:
	if get_tree() == null:
		return
	get_tree().root.disable_3d = _root_3d_was
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	_restore_texts()


func _process(_delta: float) -> void:
	update_view()


## Where a world point shows on screen through the pixel view, in viewport coordinates: the space Control
## positions and get_mouse_position() use, whatever the project's stretch mode.
func screen_point(p: Vector3) -> Vector2:
	return (_draw_origin + cam.unproject_position(p) / float(supersample) * float(_draw_factor)) / _px_scale()


## Like Camera3D.project_ray_origin, for a point on screen through the pixel view (viewport coordinates, such as
## a mouse event's position). Use it with project_ray_normal for mouse picking that matches what is drawn.
func project_ray_origin(screen_pos: Vector2) -> Vector3:
	return cam.project_ray_origin(_to_texture(screen_pos))


## Like Camera3D.project_ray_normal, for a point on screen through the pixel view.
func project_ray_normal(screen_pos: Vector2) -> Vector3:
	return cam.project_ray_normal(_to_texture(screen_pos))


func _to_texture(screen_pos: Vector2) -> Vector2:
	return (screen_pos * _px_scale() - _draw_origin) / float(_draw_factor) * float(supersample)


# Render pixels per viewport unit (2 under a 2x canvas_items stretch, 1 otherwise).
func _px_scale() -> Vector2:
	var root := get_tree().root
	var vis := root.get_visible_rect().size
	if vis.x <= 0.0 or vis.y <= 0.0:
		return Vector2.ONE
	return Vector2(_render_size(root)) / vis


# The size the 3D view is really drawn at: the window under "disabled" and "canvas_items" stretch, the base size
# under "viewport" stretch.
func _render_size(root: Window) -> Vector2i:
	if root.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		var v := root.get_visible_rect().size
		return Vector2i(roundi(v.x), roundi(v.y))
	return root.size


## Turns sharp floating text on or off.
func set_sharp_text(on: bool) -> void:
	if on == sharp_text:
		return
	sharp_text = on
	if on:
		_scan(get_tree().root)
	else:
		_restore_texts()


func update_view() -> void:
	var root := get_tree().root
	source = root.get_camera_3d()
	var live := source != null and is_instance_valid(source) and source.is_inside_tree()
	if root.disable_3d != live:
		root.disable_3d = live   # the full-size 3D view is switched off, so the world isn't drawn twice
	rect.visible = live
	var show_text := live and sharp_text and _count_texts() > 0
	text_rect.visible = show_text
	var mode := SubViewport.UPDATE_ALWAYS if show_text else SubViewport.UPDATE_DISABLED
	if text_sv.render_target_update_mode != mode:
		text_sv.render_target_update_mode = mode
	if not live:
		return
	if sv.world_3d != source.get_world_3d():
		sv.world_3d = source.get_world_3d()
		text_sv.world_3d = source.get_world_3d()
	var wpx := _render_size(root)
	texels = Vector2i(int(ceilf(float(wpx.x) / float(pixel_size))) + 2 * MARGIN, int(ceilf(float(wpx.y) / float(pixel_size))) + 2 * MARGIN)
	var want := texels * supersample
	if sv.size != want:
		sv.size = want
		_sync_settings(root)
	# textures read one mip softer per supersample step, as a 1x view would read them, so detail doesn't alias
	var bias := log(float(supersample)) / log(2.0) if supersample > 1 else 0.0
	if not is_equal_approx(sv.texture_mipmap_bias, bias):
		sv.texture_mipmap_bias = bias
	_copy_camera(Vector2(wpx))
	_copy_text_camera(wpx)
	var centre := Vector2(wpx) * 0.5
	origin_px = (centre - Vector2(texels) * 0.5 * float(pixel_size) + shift_px).round()
	var draw_factor := pixel_size
	var draw_origin := origin_px
	if zoom_extra > 0:
		draw_factor = pixel_size + zoom_extra
		var at := origin_px + cam.unproject_position(zoom_at) / float(supersample) * float(pixel_size)
		draw_origin = (at - (at - origin_px) * float(draw_factor) / float(pixel_size)).round()
	_draw_origin = draw_origin
	_draw_factor = draw_factor
	var m := rect.material as ShaderMaterial
	m.set_shader_parameter("origin_px", draw_origin)
	m.set_shader_parameter("factor", float(draw_factor))
	m.set_shader_parameter("ss", supersample)
	m.set_shader_parameter("cell", Vector2(cell_index))
	m.set_shader_parameter("dither", dither)
	m.set_shader_parameter("dither_gradients_only", dither_gradients_only)
	m.set_shader_parameter("posterize", Vector3(posterize_levels, posterize_chroma, posterize_hues))


func _copy_camera(win: Vector2) -> void:
	var s := source
	cam.projection = s.projection
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = s.near
	cam.far = s.far
	if s.projection == Camera3D.PROJECTION_ORTHOGONAL:
		cam.near = 0.5
		cam.far = s.far + ORTHO_BACK_M
	cam.cull_mask = s.cull_mask & ~TEXT_LAYER
	cam.environment = s.environment
	cam.attributes = s.attributes
	cam.compositor = s.compositor
	cam.h_offset = s.h_offset
	cam.v_offset = s.v_offset
	var grow := float(texels.y) * float(pixel_size) / maxf(win.y, 1.0)   # the texture is a little larger than the screen
	var t := s.global_transform
	if s.projection == Camera3D.PROJECTION_ORTHOGONAL:
		cam.size = s.size * grow
		texel_m = s.size / win.y * float(pixel_size)
	else:
		var half := deg_to_rad(s.fov) * 0.5
		if s.keep_aspect == Camera3D.KEEP_WIDTH:
			half = atan(tan(half) * win.y / maxf(win.x, 1.0))
		cam.fov = rad_to_deg(2.0 * atan(tan(half) * grow))
		texel_m = 2.0 * _focus_distance(t) * tan(half) / win.y * float(pixel_size)
	shift_px = Vector2.ZERO
	if snap and texel_m > 0.00001:
		var right := t.basis.x.normalized()
		var up := t.basis.y.normalized()
		var u := t.origin.dot(right)
		var v := t.origin.dot(up)
		# hold the texel size until it really changes, and lay the grid from where the camera is then
		if _texel_ref <= 0.0 or absf(texel_m - _texel_ref) > _texel_ref * texel_keep:
			_texel_ref = texel_m
			_anchor = Vector2(roundf(u / texel_m) * texel_m, roundf(v / texel_m) * texel_m)
		var iu := roundi((u - _anchor.x) / _texel_ref)
		var iv := roundi((v - _anchor.y) / _texel_ref)
		cell_index = Vector2i(posmod(iu, 4), posmod(-iv, 4))
		# draw with the held texel size, so the snap is exact (otherwise the picture slides across its own texels)
		if s.projection == Camera3D.PROJECTION_ORTHOGONAL:
			cam.size = s.size * grow * (_texel_ref / texel_m)
		var du := _anchor.x + float(iu) * _texel_ref - u
		var dv := _anchor.y + float(iv) * _texel_ref - v
		t.origin += right * du + up * dv
		# put back the part of the move the snap left out, as a whole-pixel shift of the picture
		shift_px = Vector2(du, -dv) / _texel_ref * float(pixel_size)
	cam.global_transform = _pushed_back(t, s)
	if not cam.current:
		cam.current = true


func _copy_text_camera(wpx: Vector2i) -> void:
	var s := source
	if text_sv.size != wpx:
		text_sv.size = wpx
	text_cam.projection = s.projection
	text_cam.keep_aspect = s.keep_aspect
	text_cam.fov = s.fov
	text_cam.size = s.size
	text_cam.near = s.near
	text_cam.far = s.far
	if s.projection == Camera3D.PROJECTION_ORTHOGONAL:
		text_cam.near = 0.5
		text_cam.far = s.far + ORTHO_BACK_M
	text_cam.h_offset = s.h_offset
	text_cam.v_offset = s.v_offset
	text_cam.global_transform = _pushed_back(s.global_transform, s)
	if not text_cam.current:
		text_cam.current = true


func _pushed_back(t: Transform3D, s: Camera3D) -> Transform3D:
	if s.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return t
	return Transform3D(t.basis, t.origin + t.basis.z.normalized() * ORTHO_BACK_M)


func _focus_distance(t: Transform3D) -> float:
	var fwd := -t.basis.z.normalized()
	if fwd.y < -0.01:
		var d := (focus_height - t.origin.y) / fwd.y
		if d > 0.5:
			return d
	return 20.0


func _sync_settings(root: Viewport) -> void:
	sv.positional_shadow_atlas_size = root.positional_shadow_atlas_size
	sv.positional_shadow_atlas_16_bits = root.positional_shadow_atlas_16_bits
	for q in 4:
		sv.set_positional_shadow_atlas_quadrant_subdiv(q, root.get_positional_shadow_atlas_quadrant_subdiv(q))
	sv.mesh_lod_threshold = root.mesh_lod_threshold
	sv.use_occlusion_culling = root.use_occlusion_culling


func _scan(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_scan(c)


func _on_node_added(n: Node) -> void:
	if not sharp_text or not (n is Label3D) or n.is_in_group("pixel_camera_keep_pixelated"):
		return
	var l := n as Label3D
	if l.layers == 0 or l.layers == TEXT_LAYER:
		return
	if l.billboard == BaseMaterial3D.BILLBOARD_DISABLED and not l.no_depth_test:
		return   # text painted on the world stays in the pixels
	_texts[l.get_instance_id()] = [weakref(l), l.layers]
	l.layers = TEXT_LAYER


func _count_texts() -> int:
	var k := 0
	for id: int in _texts.keys():
		var l := ((_texts[id] as Array)[0] as WeakRef).get_ref() as Label3D
		if l == null:
			_texts.erase(id)
		elif l.is_visible_in_tree():
			k += 1
	return k


func _restore_texts() -> void:
	for entry: Array in _texts.values():
		var l := (entry[0] as WeakRef).get_ref() as Label3D
		if l != null and l.layers == TEXT_LAYER:
			l.layers = int(entry[1])
	_texts.clear()
