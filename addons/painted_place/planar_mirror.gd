# PlanarMirror: wet-floor reflections that react to everything moving above the floor.
#
# A second camera, the view camera mirrored under a horizontal plane, draws the scene upside down. A floor shader reads
# that picture at its own screen position (painted_surface.gdshader does, when `mirror_k` > 0). The floors themselves are
# left out of the mirror (`leave_out`), so a floor reflects what stands on it and over it.
#
# It mirrors whichever camera actually draws the floor: the viewport's camera, or, when a PixelCamera
# (github.com/cjdum/godot-3d-pixel-art) is drawing the scene at low resolution, that PixelCamera's copy camera, at the
# same low resolution, so the reflection is pixel art too.
class_name PlanarMirror
extends Node3D

## The height of the mirror plane (the floor).
@export var plane_y := 0.0
## Visual layers the mirror camera does not draw.
@export_flags_3d_render var leave_out := 0

var sv: SubViewport
var cam: Camera3D
var _pixel: Node


func _ready() -> void:
	process_priority = 1001      # after camera rigs (and a PixelCamera) have moved this frame
	sv = SubViewport.new()
	sv.name = "MirrorView"
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	sv.gui_disable_input = true
	sv.audio_listener_enable_3d = false
	sv.size = Vector2i(480, 270)
	add_child(sv)
	cam = Camera3D.new()
	sv.add_child(cam)


## The mirrored picture.
func tex() -> Texture2D:
	return sv.get_texture()


## One pixel of the mirrored picture, in UV.
func texel() -> Vector2:
	return Vector2(1.0 / float(sv.size.x), 1.0 / float(sv.size.y))


func _pixel_camera() -> Node:
	if _pixel != null and is_instance_valid(_pixel):
		return _pixel
	_pixel = null
	for n: Node in get_tree().root.find_children("*", "Node", true, false):
		var s: Script = n.get_script()
		if s != null and s.get_global_name() == "PixelCamera":
			_pixel = n
			break
	return _pixel


func _process(_dt: float) -> void:
	var src: Camera3D = get_viewport().get_camera_3d()
	var size := Vector2i(get_viewport().get_visible_rect().size)
	var pc := _pixel_camera()
	if pc != null:
		var pcam := pc.get("cam") as Camera3D
		var psv := pc.get("sv") as SubViewport
		if pcam != null and psv != null and pcam.current and psv.get_parent() != null:
			src = pcam
			size = psv.size
			# drawn inside the PixelCamera's viewport, so it is drawn first each frame and is never a frame behind
			if sv.get_parent() != psv:
				sv.reparent(psv, false)
	if src == null:
		return
	if pc == null and sv.get_parent() != self:
		sv.reparent(self, false)
	if sv.size != size:
		sv.size = size
	cam.cull_mask = src.cull_mask & ~leave_out
	cam.projection = src.projection
	cam.keep_aspect = src.keep_aspect
	cam.size = src.size
	cam.fov = src.fov
	cam.near = src.near
	cam.far = src.far
	cam.h_offset = src.h_offset
	cam.v_offset = -src.v_offset
	cam.environment = src.environment
	var t := src.global_transform
	var p := t.origin
	p.y = 2.0 * plane_y - p.y
	var bx := Vector3(t.basis.x.x, -t.basis.x.y, t.basis.x.z)
	var by := Vector3(t.basis.y.x, -t.basis.y.y, t.basis.y.z)
	var bz := Vector3(t.basis.z.x, -t.basis.z.y, t.basis.z.z)
	cam.global_transform = Transform3D(Basis(bx, -by, bz), p)   # upside down: the floor reads the picture flipped
	if not cam.current:
		cam.current = true
