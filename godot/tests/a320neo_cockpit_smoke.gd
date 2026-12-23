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
