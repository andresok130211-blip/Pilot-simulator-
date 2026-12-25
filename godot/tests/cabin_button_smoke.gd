extends SceneTree

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _run_smoke_test() -> void:
	var hud_script := load("res://hud.gd") as Script
	if hud_script == null:
		_fail("HUD script could not be loaded.")
		return

	var hud = hud_script.new()
	root.add_child(hud)
	await process_frame

	var cabin_button := hud.get_node_or_null("cabin") as Button
	if cabin_button == null:
		_fail("The passenger cabin button was not created.")
		return

	hud.cockpit = false
	hud.viewer = false
	hud.boarding(0.0)
	if cabin_button.visible:
		_fail("The passenger cabin button must be hidden outside the pilot cockpit.")
		return

	hud.cockpit = true
	hud.boarding(0.0)
	if not cabin_button.visible:
		_fail("The passenger cabin button is hidden in the pilot cockpit.")
		return

	var cabin_signal_state := [false]
	hud.cabin_pressed.connect(func(): cabin_signal_state[0] = true)
	cabin_button.pressed.emit()
	if not cabin_signal_state[0]:
		_fail("Pressing the cabin button does not emit cabin_pressed.")
		return

	hud.viewer = true
	hud.boarding(0.0)
	if cabin_button.visible:
		_fail("The passenger cabin button must stay hidden in aircraft inspection mode.")
		return

	var main_source := FileAccess.get_file_as_string("res://main.gd")
	var cabin_source := FileAccess.get_file_as_string("res://cabin.gd")
	var hud_source := FileAccess.get_file_as_string("res://hud.gd")
	if not hud_source.contains("cabin_button.visible = cockpit and not viewer and not paused"):
		_fail("The cabin button must not be hidden during passenger boarding.")
		return
	if not main_source.contains("hud.cabin_pressed.connect(_cabin)"):
		_fail("The main scene is not connected to the passenger cabin button signal.")
		return
	if not main_source.contains("cabin.closed.connect(func(): cabin = null; hud.visible = playing)"):
		_fail("Returning from the passenger cabin does not restore the flight HUD.")
		return
	if not cabin_source.contains("if b_exit.get_global_rect().has_point(e.position): _close(); return"):
		_fail("The return-to-pilot-seat button does not handle touch input.")
		return
	if not cabin_source.contains("b_exit.pressed.connect(_close)") or not cabin_source.contains("b_exit.mouse_filter = Control.MOUSE_FILTER_STOP"):
		_fail("The return-to-pilot-seat button does not handle standard GUI clicks.")
		return
	if not cabin_source.contains("if is_instance_valid(old_cam): old_cam.make_current()") or not cabin_source.contains("closed.emit()"):
		_fail("Returning from the passenger cabin does not restore the pilot camera.")
		return

	hud.queue_free()
	print("Passenger cabin button smoke test passed: visibility, press signal, open wiring and return-to-pilot path.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
