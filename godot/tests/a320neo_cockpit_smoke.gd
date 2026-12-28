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
	root.add_child(instance)

	var instrument_source := FileAccess.get_file_as_string("res://instr.gd")
	if not instrument_source.contains("heading_caption = \"ЗАД. КУРС\"") or not instrument_source.contains("float(c.get(\"hdgSel\"))"):
		push_error("A320neo PFD does not show the selected heading when HDG mode is active.")
		instance.free()
		quit(1)
		return
	var cockpit_source := FileAccess.get_file_as_string("res://cockpit.gd")
	var hud_source := FileAccess.get_file_as_string("res://hud.gd")
	if not hud_source.contains("func toggle_cockpit_help()") or not hud_source.contains("const CHECKLIST_HINTS") or not hud_source.contains(" [РУЧН]") or not hud_source.contains(" [АВТО]"):
		push_error("Cockpit help or clear manual/automatic checklist guidance is missing.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains("Vector2i(512, 416)") or not cockpit_source.contains("Viewport.MSAA_4X") or not cockpit_source.contains("COCKPIT_RENDER_SCALE"):
		push_error("High-quality cockpit rendering and sharper A320neo displays are missing.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains('mi.add_to_group("cockpit_display_surface")') or not cockpit_source.contains("display_control.visible = true"):
		push_error("Live cockpit LCD surfaces must stay separate from static mesh batching and show a power status.")
		instance.free()
		quit(1)
		return
	if not instrument_source.contains("МАРШРУТ") or not instrument_source.contains("ДИСТАНЦИЯ") or not instrument_source.contains("ОСТАЛОСЬ"):
		push_error("The redesigned flight status panel is incomplete.")
		instance.free()
		quit(1)
		return
	if not instrument_source.contains("NO ELECTRICAL POWER") or not instrument_source.contains("AVIONICS OFF"):
		push_error("Cockpit LCDs must explain why a screen has no power instead of silently disappearing.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains("func _needs_avionics_power(act: String) -> bool:") or not cockpit_source.contains("func _can_operate_action(act: String) -> bool:"):
		push_error("Cockpit does not separate electrical-bus and avionics power checks.")
		instance.free()
		quit(1)
		return
	var avionics_gate_start := cockpit_source.find("func _needs_avionics_power(act: String) -> bool:")
	var avionics_gate_end := cockpit_source.find("\nfunc _can_operate_action", avionics_gate_start)
	if avionics_gate_start < 0 or avionics_gate_end <= avionics_gate_start:
		push_error("Cockpit avionics dependency list is malformed.")
		instance.free()
		quit(1)
		return
	var avionics_gate_source := cockpit_source.substr(avionics_gate_start, avionics_gate_end - avionics_gate_start)
	if avionics_gate_source.contains("light:") or avionics_gate_source.contains("anti_engine") or avionics_gate_source.contains("hyd_green"):
		push_error("Non-avionics cockpit systems were incorrectly locked behind AVIONICS.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains("maxf(half.x, 0.010)"):
		push_error("A320neo mobile touch targets have not been enlarged.")
		instance.free()
		quit(1)
		return

	# The original overhead electrical controls must be reachable in the cold-and-dark A320.
	# Match the actual interactive button nodes bound by _build_a320neo().
	# The optional LED meshes use a trailing "2" alias and are not controls.
	for control in ["BatteryBtn2", "APUMasterBtn", "APUGenBtn", "Gen1Btn", "Gen2Btn", "ExtPwrBtn"]:
		if not cockpit_source.contains('"'+control+'"'):
			push_error("A320neo electrical control is not bound: " + control)
			instance.free()
			quit(1)
			return
	if not cockpit_source.contains('"a320_battery"') or not cockpit_source.contains('latched := false'):
		push_error("A320neo battery/display power or latched overhead button support is missing.")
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

	# Emit a compact source-node manifest for diagnosing imported cockpit control/display bindings.
	var stack: Array[Node] = [instance]
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		var node_name := str(current.name).to_lower()
		if node_name.contains("screen") or node_name.contains("pfd") or node_name.contains("nd") or node_name.contains("ecam") or node_name.contains("mcdu") or node_name.contains("display") or node_name.contains("cstr") or node_name.contains("wpt") or node_name.contains("gear_lever") or node_name.contains("sidestick") or node_name.contains("thr_") or node_name.contains("bat") or node_name.contains("apu") or node_name.contains("gen") or node_name.contains("avion") or node_name.contains("power") or node_name.contains("pwr") or node_name.contains("elec") or node_name.contains("gpu"):
			print("A320NEO_NODE ", str(current.get_path()), " class=", current.get_class())
		for child in current.get_children():
			stack.append(child)
	# Inspect each display surface after Godot imports the original GLB. This catches
	# black screens caused by a missing LCD mesh, UV channel or incorrectly selected material.
	var display_names := [
		"pfd1.screen", "ND.screen", "uecam.screen", "lecam.screen",
		"pfd2.screen", "ND_R.screen", "iesi_screen", "clock_display",
		"mcdu1.screen", "mcdu2.screen"
	]
	for display_name in display_names:
		var display_ref: Node = instance.get_node_or_null(NodePath(display_name))
		if display_ref == null:
			display_ref = instance.find_child(display_name, true, false)
		var display_node := display_ref as MeshInstance3D
		if display_node == null or display_node.mesh == null:
			push_error("A320neo display node failed to import: " + display_name)
			instance.free()
			quit(1)
			return
		var mesh := display_node.mesh
		var surface_report := PackedStringArray()
		var has_uv_screen_surface := false
		for surface_index in range(mesh.get_surface_count()):
			var arrays: Array = mesh.surface_get_arrays(surface_index)
			var uv_count := 0
			var vertex_count := 0
			if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
				uv_count = (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size()
			if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				vertex_count = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var material := display_node.get_active_material(surface_index)
			var material_name := str(material.resource_name) if material != null else "<none>"
			if vertex_count >= 3 and uv_count >= 3:
				has_uv_screen_surface = true
			surface_report.append("surface=%d vertices=%d uv=%d material=%s" % [surface_index, vertex_count, uv_count, material_name])
		print("A320NEO_SCREEN ", display_name, " mesh=", mesh.get_class(), " surfaces=", mesh.get_surface_count(), " ", " | ".join(surface_report))
		if not has_uv_screen_surface:
			push_error("A320neo LCD has no usable UV surface: " + display_name)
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
