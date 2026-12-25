extends SceneTree

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _run_smoke_test() -> void:
	var world_script := load("res://world.gd") as Script
	if world_script == null:
		_fail("Could not load world.gd.")
		return

	var world = world_script.new()

	# A bot taxiing east must point its nose east after the model's 90-degree base rotation.
	var east_yaw: float = world._ai_visual_yaw(Vector3(1.0, 0.0, 0.0), false, 0.0)
	var east_nose := Vector3.FORWARD.rotated(Vector3.UP, east_yaw)
	if east_nose.dot(Vector3.RIGHT) < 0.99:
		_fail("AI aircraft nose does not follow its eastbound taxi direction.")
		return

	# During pushback the aircraft moves tail-first, so its nose points opposite movement.
	var pushback_yaw: float = world._ai_visual_yaw(Vector3(0.0, 0.0, -1.0), true, 0.0)
	var pushback_nose := Vector3.FORWARD.rotated(Vector3.UP, pushback_yaw)
	if pushback_nose.dot(Vector3.BACK) < 0.99:
		_fail("AI aircraft nose direction is wrong during pushback.")
		return

	# Positive vertical path movement must pitch the nose up; descent must pitch it down.
	var climb_pitch: float = world._ai_visual_pitch(Vector3(100.0, 12.0, 0.0))
	var descent_pitch: float = world._ai_visual_pitch(Vector3(100.0, -12.0, 0.0))
	var climb_nose := Vector3.FORWARD.rotated(Vector3.RIGHT, climb_pitch)
	var descent_nose := Vector3.FORWARD.rotated(Vector3.RIGHT, descent_pitch)
	if climb_pitch <= 0.0 or climb_nose.y <= 0.0:
		_fail("AI aircraft nose does not pitch up during climb.")
		return
	if descent_pitch >= 0.0 or descent_nose.y >= 0.0:
		_fail("AI aircraft nose does not pitch down during descent.")
		return

	# From north to east is a right turn: the right wing (+X) must go down.
	var right_bank: float = world._ai_visual_bank(0.0, -PI * 0.5)
	var right_wing_after := Vector3.RIGHT.rotated(Vector3.BACK, right_bank)
	if right_bank >= 0.0 or right_wing_after.y >= 0.0:
		_fail("AI aircraft banks the wrong way in a right turn.")
		return

	# From east to north is a left turn: the right wing must go up.
	var left_bank: float = world._ai_visual_bank(-PI * 0.5, 0.0)
	var left_wing_after := Vector3.RIGHT.rotated(Vector3.BACK, left_bank)
	if left_bank <= 0.0 or left_wing_after.y <= 0.0:
		_fail("AI aircraft banks the wrong way in a left turn.")
		return

	world.free()
	print("Airport AI orientation smoke test passed: taxi, pushback, climb, descent and turn banking.")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
