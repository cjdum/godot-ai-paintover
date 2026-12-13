# A small neon street built from plain boxes, painted by an image model, lit live.
#
#   Play                          the painted street (demo/painted/), with lamps and wet-floor reflections
#   -- --labels                   the blockout in its flat label colours
#   -- --capture=<abs folder>     write the capture tiles for painting, then quit
# Keys: 1 labels / painting, 2 reflections, 3 lamps.
extends Node3D

const TOWARD := Vector3(0.458, 0.669, 0.586)      # from the street toward the camera: a high isometric view from the south-east
# A new place copies this script's idea: extend it and override these, _build() and _lamps().
var painted_dir := "res://demo/painted"
var tile_centres: Array[Vector3] = [Vector3(-10, 2, -2), Vector3(10, 2, -2)]
var tile_width := 30.0
var follow_limit := 9.0       # the camera stops this far from the middle, before it would see past the painting
var walk_range := 19.0

var place: PaintedPlace
var cam: Camera3D
var walker: Node3D
var lamps: Node3D
var hud: Label
var _t := 0.0
var _frame_time := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_frame_time = args.has("--frame-time")
	_environment()
	place = PaintedPlace.new()
	place.name = "Street"
	place.painting = "" if args.has("--labels") else painted_dir
	place.show_labels = args.has("--labels")
	add_child(place)
	_build()
	place.refresh()
	lamps = Node3D.new()
	add_child(lamps)
	_lamps()
	walker = _walker()
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 15.0
	cam.near = 0.5
	cam.far = 200.0
	add_child(cam)
	cam.current = true
	_follow()
	if args.has("--pixel"):
		# the 3D pixel-art camera on top: same scene, rendered as stable pixel art
		var pixel := PixelCamera.new()
		pixel.pixel_size = 3
		add_child(pixel)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	hud.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	layer.add_child(hud)
	hud.visible = not args.has("--no-hud")
	_hud()
	for a: String in args:
		if a.begins_with("--shot="):
			for k in 40:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(7))
			get_tree().quit()
		if a.begins_with("--frames="):
			# record frames for a GIF: --frames=<abs folder> [--frame-count=N]
			var dir := a.substr(9)
			DirAccess.make_dir_recursive_absolute(dir)
			var count := 300
			for b: String in args:
				if b.begins_with("--frame-count="):
					count = int(b.substr(14))
			for k in 20:
				await RenderingServer.frame_post_draw
			for k in count:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg(dir.path_join("f%05d.jpg" % k), 0.92)
			get_tree().quit()
		if a.begins_with("--capture="):
			await get_tree().process_frame
			# two tiles along the street, each 30 m across, from the camera's own angle
			await place.capture(a.substr(10), cam.global_basis, tile_centres, tile_width)
			print("captured to ", a.substr(10))
			get_tree().quit()


func _process(delta: float) -> void:
	_t = float(Engine.get_process_frames()) / 30.0 if _frame_time else _t + delta
	# walk the street and back
	var x := sin(_t * 0.18) * walk_range
	var vx := cos(_t * 0.18)
	walker.position = Vector3(x, 0.0, 0.6 + sin(_t * 0.5) * 0.6)
	walker.rotation.y = PI * 0.5 if vx > 0.0 else -PI * 0.5
	(walker.get_child(0) as Node3D).position.y = 0.9 + absf(sin(_t * 9.0)) * 0.06
	_follow()


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_1:
			place.show_labels = not place.show_labels
			if place.painting == "":
				place.painting = painted_dir
			place.refresh()
		KEY_2:
			place.reflection = 0.0 if place.reflection > 0.0 else 1.0
			place.refresh()
		KEY_3:
			lamps.visible = not lamps.visible
	_hud()


func _hud() -> void:
	hud.text = "1 %s   2 reflections %s   3 lamps %s" % ["labels" if place.show_labels else "painting",
		"on" if place.reflection > 0.0 else "off", "on" if lamps.visible else "off"]


func _follow() -> void:
	# follow the walker, but stop before the camera would see past the ends of the painted street
	var at := Vector3(clampf(walker.position.x, -follow_limit, follow_limit) if walker != null else 0.0, 1.5, -1.0)
	cam.global_position = at + TOWARD * 60.0
	cam.look_at(at, Vector3.UP)


func _environment() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#05060c")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#1a2238")
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.05
	e.glow_hdr_threshold = 0.9
	we.environment = e
	add_child(we)


# A box from x0..x1, y0..y1, z0..z1, named for its label.
func box(label: String, x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	mi.mesh = b
	mi.position = Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	mi.name = label
	place.add_child(mi, true)
	return mi


func _build() -> void:
	# The ground: the street people walk on, and the traffic lane on the near (south) side, laid side by side, never stacked.
	box("floor", -26, -0.2, -3.2, 26, 0.0, 3.0)
	box("road", -26, -0.2, 3.0, 26, 0.0, 10.0)
	# The north side: towers of different heights, a dark alley between two of them.
	var blocks := [[-26.0, -15.0, 14.0], [-15.0, -6.5, 18.0], [-5.5, 5.0, 12.0], [5.0, 15.0, 20.0], [15.0, 26.0, 15.0]]
	for b: Array in blocks:
		box("wall", float(b[0]), 0.0, -14.0, float(b[1]), float(b[2]), -3.2)
		# shopfronts along the street, signs over them, a blade sign at one end
		var w := float(b[1]) - float(b[0])
		var n := int(w / 4.0)
		for i in n:
			var x0 := float(b[0]) + 0.5 + float(i) * (w - 1.0) / float(n)
			var x1 := x0 + (w - 1.0) / float(n) - 0.6
			box("shop", x0, 0.0, -3.2, x1, 3.0, -3.05)
			box("sign", x0 + 0.2, 3.4, -3.2, x1 - 0.2, 4.6, -2.95)
		box("sign", float(b[1]) - 1.0, 3.5, -3.2, float(b[1]) - 0.8, 9.0, -1.6)
		# a big screen high on each tower
		box("sign", float(b[0]) + 2.0, 7.0, -3.2, float(b[0]) + 2.0 + w * 0.45, 10.0, -3.05)
	# Things standing on the street: stalls against the shops, machines, planters; only low things near the south edge.
	for x: float in [-21.0, -12.0, -1.5, 9.5, 19.0]:
		box("thing", x, 0.0, -2.9, x + 3.0, 2.4, -1.4)
	for x: float in [-17.0, 3.5, 13.5]:
		box("thing", x, 0.0, -2.9, x + 1.0, 2.0, -2.2)
	for x: float in [-24.0, -8.0, 6.5, 22.0]:
		box("thing", x, 0.0, 2.0, x + 1.2, 0.8, 2.8)
	for x: float in [-14.5, 0.5, 16.0]:
		box("thing", x, 0.0, 2.2, x + 2.0, 0.5, 2.8)
	# A steel gantry over the street.
	box("steel", -3.6, 0.0, 2.6, -3.2, 7.5, 3.0)
	box("steel", -3.6, 7.0, -3.2, -3.2, 7.6, 3.0)
	# Parked vehicles in the lane, a low wall on the far side of it.
	for x: float in [-19.0, -4.0, 12.0]:
		box("thing", x, 0.0, 5.0, x + 4.2, 1.3, 6.9)
	box("step", -26, 0.0, 9.4, 26, 0.7, 10.0)


func _lamps() -> void:
	var lead := Color("#ffe6c8")
	var accents := [Color("#ff4fb4"), Color("#3fe0ff"), Color("#ffb04a")]
	var i := 0
	for x: float in [-19.5, -10.5, 0.0, 11.0, 20.5]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 3.0, -0.4)
		l.light_color = lead
		l.light_energy = 1.8
		l.omni_range = 10.0
		l.shadow_enabled = i % 2 == 0
		lamps.add_child(l)
		var a := OmniLight3D.new()
		a.position = Vector3(x + 4.5, 5.0, -1.8)
		a.light_color = accents[i % accents.size()]
		a.light_energy = 2.2
		a.omni_range = 9.0
		lamps.add_child(a)
		i += 1


func _walker() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.8
	body.mesh = cap
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#20242e")
	m.emission_enabled = true
	m.emission = Color("#3fe0ff")
	m.emission_energy_multiplier = 0.35
	body.material_override = m
	root.add_child(body)
	return root
