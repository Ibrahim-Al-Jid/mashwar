extends SceneTree
## Renders the traffic bodies once, one of each kind in a row, so the silhouettes can be looked at
## rather than assumed. The meshes are the ones StreetLife draws, at the distance the chase camera
## sits from the road.
##   MASHWAR_PREVIEW=/tmp/traffic.png xvfb-run -a godot --path . --script res://tests/preview_traffic.gd

var _frames := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	var spec := DistrictSpec.load_id("ain_shams")
	var city := CityGenerator.generate(spec, 555000111)
	var spawn: Vector2 = city["spawn"]
	var target := Node3D.new()
	target.position = Vector3(spawn.x, 0.0, spawn.y)
	root.add_child(target)
	var life := CityLife.new()
	root.add_child(life)
	life.setup(city, target, "ain_shams")
	var street := life.street
	var ids := street.kind_ids()
	ids.sort()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.9
	var spacing := 3.4
	var start := -spacing * float(ids.size() - 1) * 0.5
	for index in ids.size():
		var id := String(ids[index])
		var node := MeshInstance3D.new()
		node.mesh = street.kind_mesh(id)
		node.material_override = material
		var colour := Color(0.8, 0.8, 0.82)
		for kind in life.life_data.get("traffic", {}).get("kinds", []):
			if String(kind.get("id", "")) == id:
				colour = Color(String(kind.get("colour", "#c9ccd1")))
		var tint := StandardMaterial3D.new()
		tint.albedo_color = colour
		tint.roughness = 0.9
		node.material_override = tint
		node.position = Vector3(start + spacing * float(index), 0.0, 0.0)
		root.add_child(node)
		var label := Label3D.new()
		label.text = id
		label.font_size = 48
		label.pixel_size = 0.006
		label.modulate = Color(0.95, 0.95, 0.95)
		label.position = Vector3(start + spacing * float(index), -0.35, 1.6)
		root.add_child(label)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 4.2, 21.0)
	camera.fov = 60.0
	root.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.1, 0.0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, 34.0, 0.0)
	light.light_energy = 1.3
	root.add_child(light)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 6:
		return false
	var image := root.get_texture().get_image()
	var path := OS.get_environment("MASHWAR_PREVIEW")
	var error := image.save_png(path)
	print("saved %dx%d, error %d" % [image.get_width(), image.get_height(), error])
	quit(0)
	return false
