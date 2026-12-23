extends SceneTree

const A320NEO_COCKPIT := "res://assets/planes/A320neo_cockpit.glb"

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _run_smoke_test() -> void:
	var resource := ResourceLoader.load(A320NEO_COCKPIT)
	if resource == null:
		push_error("A320neo cockpit resource failed to load: " + A320NEO_COCKPIT)
		quit(1)
		return

	var packed := resource as PackedScene
	if packed == null:
		push_error("A320neo cockpit resource is not a PackedScene.")
		quit(1)
		return

	var instance := packed.instantiate()
	if instance == null:
		push_error("A320neo cockpit PackedScene could not be instantiated.")
		quit(1)
		return

	var instrument_source := FileAccess.get_file_as_string("res://instr.gd")
	if not instrument_source.contains("heading_caption = \"ЗАД. КУРС\"") or not instrument_source.contains("float(c.get(\"hdgSel\"))"):
		push_error("A320neo PFD does not show the selected heading when HDG mode is active.")
		instance.free()
		quit(1)
		return
	var cockpit_source := FileAccess.get_file_as_string("res://cockpit.gd")
	if not cockpit_source.contains("Vector2i(448, 368)"):
		push_error("A320neo PFD/ND resolution enhancement is missing.")
		instance.free()
		quit(1)
		return

	var world_source := FileAccess.get_file_as_string("res://world.gd")
	if not world_source.contains("cam.make_current()"):
		push_error("The world viewport camera is not explicitly activated.")
		instance.free()
		quit(1)
		return
	var main_source := FileAccess.get_file_as_string("res://main.gd")
	if not main_source.contains("world.ckp.set_active(true)"):
		push_error("The pilot cockpit overlay is not activated at flight start.")
		instance.free()
		quit(1)
		return
	var tiles_source := FileAccess.get_file_as_string("res://tiles.gd")
	var terrain_source := FileAccess.get_file_as_string("res://terrain.gdshader")
	if not tiles_source.contains("im.generate_mipmaps()") or not terrain_source.contains("filter_linear_mipmap_anisotropic"):
		push_error("Satellite terrain textures are missing mipmaps or anisotropic filtering.")
		instance.free()
		quit(1)
		return

	var mesh_count := _count_meshes(instance)
	instance.free()
	if mesh_count == 0:
		push_error("A320neo cockpit scene contains no MeshInstance3D nodes.")
		quit(1)
		return

	print("A320neo cockpit smoke test passed: %d mesh nodes." % mesh_count)
	quit(0)

func _count_meshes(node: Node) -> int:
	var result := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		result += _count_meshes(child)
	return result
