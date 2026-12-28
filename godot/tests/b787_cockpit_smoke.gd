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

	# The sim already stores these targets; the cockpit needs them in its read-only state snapshot.
	var sim_source := FileAccess.get_file_as_string("res://assets/sim.js")
	for required_field in ["hdgM: c.hdgM", "hdgSel: c.hdgSel", "spdSel: c.spdSel"]:
		if not sim_source.contains(required_field):
			push_error("Simulator state does not expose cockpit target: " + required_field)
			instance.free()
			quit(1)
			return

	var instrument_source := FileAccess.get_file_as_string("res://instr.gd")
	if not instrument_source.contains("NO ELECTRICAL POWER") or not instrument_source.contains("AVIONICS OFF"):
		push_error("B787 instrument screens must show an understandable power/avionics status.")
		instance.free()
		quit(1)
		return
	for required_display in ["\"KTS\"", "\"ALT FT\"", "1.943844", "3.28084"]:
		if not instrument_source.contains(required_display):
			push_error("B787 PFD is missing Boeing-standard display: " + required_display)
			instance.free()
			quit(1)
			return

	var cockpit_source := FileAccess.get_file_as_string("res://cockpit.gd")
	if not cockpit_source.contains("const BOEING_COCKPIT_PALETTES") or not cockpit_source.contains("func _apply_cockpit_palette(top: Node, aircraft_id: String) -> void:"):
		push_error("Aircraft-specific Boeing cockpit colour palettes are missing.")
		instance.free()
		quit(1)
		return
	for aircraft_id in ["b738", "b763", "b789", "b77w", "b748", "crj2", "e190", "e175", "ssj", "t204"]:
		if not cockpit_source.contains('"'+aircraft_id+'"'):
			push_error("Boeing-family cockpit palette is missing: " + aircraft_id)
			instance.free()
			quit(1)
			return
	if cockpit_source.contains("nm.albedo_color.r * 0.5") or cockpit_source.contains("mat.albedo_color = mat.albedo_color * surface_tint"):
		push_error("The B787 cabin still applies guessed colour changes to unclassified materials.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains('mi.add_to_group("cockpit_display_surface")'):
		push_error("B787 LCD meshes are not protected from static geometry merging.")
		instance.free()
		quit(1)
		return
	var build_start := cockpit_source.find("func _build_787() -> void:")
	var build_end := cockpit_source.find("\\n# A320: детали панели FCU", build_start)
	if build_start < 0 or build_end <= build_start:
		push_error("B787 cockpit builder could not be isolated for material checks.")
		instance.free()
		quit(1)
		return
	var b787_build := cockpit_source.substr(build_start, build_end - build_start)
	if b787_build.contains("CULL_DISABLED"):
		push_error("B787 cockpit must preserve the GLB's original back-face culling.")
		instance.free()
		quit(1)
		return
	if not cockpit_source.contains("const AIRBUS_COCKPIT_PALETTES") or not cockpit_source.contains('"mc21"'):
		push_error("Airbus and MC-21 aircraft-specific cockpit palettes are missing.")
		instance.free()
		quit(1)
		return
	for required_conversion in ["float(c.spdSel) * 1.943844", "float(c.apAlt) * 3.28084"]:
		if not cockpit_source.contains(required_conversion):
			push_error("B787 MCP is missing Boeing-standard conversion: " + required_conversion)
			instance.free()
			quit(1)
			return
	if not instrument_source.contains("bool(c.get(\"hdgM\", false)) and c.get(\"hdgSel\", null) != null"):
		push_error("B787 PFD does not restrict the selected heading to HDG mode.")
		instance.free()
		quit(1)
		return
	if not instrument_source.contains('if bool(c.get("apOn", false)):') or not instrument_source.contains('if bool(c.get("vsHold", false)): return "V/S"') or not instrument_source.contains('return "FD" if bool(c.get("fdOn", false)) else "PITCH"'):
		push_error("B787 PFD must show V/S only with autopilot engaged and use FD/PITCH modes when it is off.")
		instance.free()
		quit(1)
		return

	var eicas_start := instrument_source.find("func _eicas_boeing")
	var eicas_end := instrument_source.find("\n\n# Airbus PFD:", eicas_start)
	if eicas_start < 0 or eicas_end <= eicas_start:
		push_error("B787 EICAS display function is missing.")
		instance.free()
		quit(1)
		return
	var eicas_source := instrument_source.substr(eicas_start, eicas_end - eicas_start)
	for required_value in ["THRUST FACTOR", "THRUST LEVER", "RUNNING", "SHUTDOWN"]:
		if not eicas_source.contains(required_value):
			push_error("B787 EICAS is missing a real simulator indication: " + required_value)
			instance.free()
			quit(1)
			return
	for unsupported_gauge in ["\"N1\"", "\"N2\"", "\"EGT\""]:
		if eicas_source.contains(unsupported_gauge):
			push_error("B787 EICAS must not invent unmodelled engine sensor data: " + unsupported_gauge)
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
