# Lantern Harbour: a cozy fantasy harbour plaza at dusk, built from labelled boxes by Claude Code,
# painted by an image model, lit live and rendered as pixel art. The steps and timings are in showcase/STEPS.md.
#   Play this scene                 the painted harbour
#   -- --labels / --pixel           the boxes / through the 3D pixel-art camera
extends "res://demo/demo.gd"


func _init() -> void:
	painted_dir = "res://showcase/painted"
	tile_centres = [Vector3(-10, 2, -2), Vector3(10, 2, -2)] as Array[Vector3]
	tile_width = 30.0
	follow_limit = 8.0
	walk_range = 16.0


func _build() -> void:
	# dry cobbles; only the harbour water reflects, as one even mirror
	place.dry_labels = ["floor"]
	place.puddles = 0.0
	# The quay people walk on, and the harbour water beside it (same level; it reflects like the street did).
	box("floor", -24, -0.2, -3.5, 24, 0.0, 3.0)
	box("road", -24, -0.4, 3.4, 24, -0.2, 13.0)
	# The quay's stone edge between the two.
	box("step", -24, -0.4, 3.0, 24, 0.15, 3.4)
	# Houses along the back: narrow, different heights, each with a door or shopfront, a hanging sign, a roof.
	var houses := [[-24.0, -18.5, 7.0], [-18.5, -12.0, 9.5], [-12.0, -7.5, 6.5], [-7.5, -1.0, 10.5],
		[-1.0, 4.5, 8.0], [4.5, 11.5, 11.0], [11.5, 17.0, 7.5], [17.0, 24.0, 9.0]]
	for h: Array in houses:
		var x0 := float(h[0])
		var x1 := float(h[1])
		var top := float(h[2])
		box("wall", x0, 0.0, -13.0, x1, top, -3.5)
		box("roof", x0 - 0.15, top, -13.0, x1 + 0.15, top + 0.5, -3.2)
		var mid := (x0 + x1) * 0.5
		box("shop", mid - 1.6, 0.0, -3.5, mid + 1.6, 2.8, -3.35)       # door or shopfront
		box("shop", x0 + 0.6, 4.0, -3.5, x0 + 2.0, 5.6, -3.4)          # an upstairs window
		box("shop", x1 - 2.0, 4.0, -3.5, x1 - 0.6, 5.6, -3.4)
		box("sign", mid + 1.8, 2.7, -3.5, mid + 1.95, 3.9, -2.4)        # a hanging sign on a bracket
	# Things on the quay: market stalls under awnings, barrels and crates, a fountain, benches, lantern posts.
	for x: float in [-19.0, -5.5, 13.0]:
		box("thing", x, 0.0, -3.2, x + 3.2, 2.6, -1.6)
	box("thing", -1.2, 0.0, -0.6, 1.2, 1.1, 1.0)                        # the fountain
	for x: float in [-14.5, 8.0, 20.0]:
		box("thing", x, 0.0, -3.2, x + 1.2, 1.0, -2.2)                  # barrels and crates
	for x: float in [-10.0, 5.0]:
		box("thing", x, 0.0, 1.8, x + 2.0, 0.5, 2.5)                    # benches facing the water
	for x: float in [-21.5, -8.5, 3.0, 16.5]:
		box("thing", x, 0.0, 2.3, x + 0.3, 3.2, 2.6)                    # lantern posts on the quay edge
	# A wooden pier out into the water, and boats moored along the quay.
	box("steel", 6.5, -0.3, 3.4, 9.0, 0.1, 11.5)
	for x: float in [-17.0, -2.5, 12.0]:
		box("thing", x, -0.3, 4.6, x + 4.5, 0.9, 6.6)


func _lamps() -> void:
	# warm lantern light along the quay, a dim cool fill from the sky
	var warm := Color("#ffc27a")
	for x: float in [-21.35, -8.35, 3.15, 16.65]:
		var l := OmniLight3D.new()
		l.position = Vector3(x, 3.4, 2.45)
		l.light_color = warm
		l.light_energy = 2.4
		l.omni_range = 9.0
		l.shadow_enabled = true
		lamps.add_child(l)
	for x: float in [-15.0, -4.0, 7.5, 19.5]:
		var d := OmniLight3D.new()
		d.position = Vector3(x, 2.2, -2.6)
		d.light_color = Color("#ff9a4a")
		d.light_energy = 1.6
		d.omni_range = 6.0
		lamps.add_child(d)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, 30, 0)
	moon.light_color = Color("#8fa8ff")
	moon.light_energy = 0.25
	lamps.add_child(moon)
