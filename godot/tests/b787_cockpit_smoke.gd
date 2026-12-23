extends SceneTree

const B787_COCKPIT := "res://assets/planes/B787_cockpit.glb"
const REQUIRED_LCD_NODES := [
	"Object_2785",
	"Object_2774",
	"Object_2777",
	"Object_2788",
	"Object_2762",
	"Object_2729",
]

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _run_smoke_test() -> void:
	var resource := ResourceLoader.load(B787_COCKPIT)
	if resource == null:
		push_error("B787 cockpit resource failed to load: " + B787_COCKPIT)
		quit(1)
		return

	var packed := resource as PackedScene
	if packed == null:
		push_error("B787 cockpit resource is not a PackedScene.")
		quit(1)
		return

	var instance := packed.instantiate()
	if instance == null:
		push_error("B787 cockpit PackedScene could not be instantiated.")
		quit(1)
		return

	for node_name in REQUIRED_LCD_NODES:
		var screen := instance.find_child(node_name, true, false) as MeshInstance3D
		if screen == null or screen.mesh == null or screen.mesh.get_surface_count() == 0:
			push_error("B787 cockpit LCD mesh is missing or empty: " + node_name)
			instance.free()
			quit(1)
			return

	var mesh_count := _count_meshes(instance)
	instance.free()
	if mesh_count == 0:
		push_error("B787 cockpit scene contains no MeshInstance3D nodes.")
		quit(1)
		return

	print("B787 cockpit smoke test passed: %d mesh nodes and all six LCD meshes found." % mesh_count)
	quit(0)

func _count_meshes(node: Node) -> int:
	var result := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		result += _count_meshes(child)
	return result
