extends Node
## Temporary CPU/runtime profiler for Godot 4.3.
## Enable a timed benchmark with --perf-exit; show the overlay with --perf-overlay.

const SAMPLE_INTERVAL: float = 1.0
const WARMUP_SECONDS: float = 8.0
const SAMPLE_SECONDS: float = 30.0

var elapsed: float = 0.0
var sample_elapsed: float = 0.0
var samples: int = 0
var sum_process_ms: float = 0.0
var sum_physics_ms: float = 0.0
var min_process_ms: float = INF
var max_process_ms: float = 0.0
var min_physics_ms: float = INF
var max_physics_ms: float = 0.0
var output: FileAccess
var label: Label
var benchmark_exit: bool = false

func _ready() -> void:
	benchmark_exit = OS.get_cmdline_user_args().has("--perf-exit")
	if OS.get_cmdline_user_args().has("--perf-overlay"):
		var layer := CanvasLayer.new()
		layer.layer = 120
		add_child(layer)
		label = Label.new()
		label.position = Vector2(12.0, 12.0)
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.55))
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 5)
		layer.add_child(label)
	if benchmark_exit:
		output = FileAccess.open("user://perf_metrics.csv", FileAccess.WRITE)
		if output:
			output.store_line("elapsed_s,fps,process_ms,physics_process_ms,nodes,physics_3d_active")
			output.flush()
	if not benchmark_exit and label == null:
		set_process(false)

func _process(delta: float) -> void:
	elapsed += delta
	if label != null and elapsed >= WARMUP_SECONDS:
		label.text = _metrics_text()
	if not benchmark_exit or elapsed < WARMUP_SECONDS:
		return
	sample_elapsed += delta
	if sample_elapsed < SAMPLE_INTERVAL:
		return
	sample_elapsed = 0.0
	_record_sample()
	if elapsed >= WARMUP_SECONDS + SAMPLE_SECONDS:
		_finish_benchmark()

func _metric(monitor: int) -> float:
	return float(Performance.get_monitor(monitor))

func _metrics_text() -> String:
	return "CPU PROFILER (Godot 4.3)\nFPS: %.1f\nProcess: %.3f ms\nPhysics: %.3f ms\nNodes: %.0f\nPhysics 3D objects: %.0f" % [
		_metric(Performance.TIME_FPS),
		_metric(Performance.TIME_PROCESS) * 1000.0,
		_metric(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		_metric(Performance.OBJECT_NODE_COUNT),
		_metric(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	]

func _record_sample() -> void:
	var fps: float = _metric(Performance.TIME_FPS)
	var process_ms: float = _metric(Performance.TIME_PROCESS) * 1000.0
	var physics_ms: float = _metric(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var nodes: float = _metric(Performance.OBJECT_NODE_COUNT)
	var physics_objects: float = _metric(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
	samples += 1
	sum_process_ms += process_ms
	sum_physics_ms += physics_ms
	min_process_ms = minf(min_process_ms, process_ms)
	max_process_ms = maxf(max_process_ms, process_ms)
	min_physics_ms = minf(min_physics_ms, physics_ms)
	max_physics_ms = maxf(max_physics_ms, physics_ms)
	var line := "%.2f,%.2f,%.5f,%.5f,%.0f,%.0f" % [elapsed, fps, process_ms, physics_ms, nodes, physics_objects]
	if output:
		output.store_line(line)
		output.flush()
	print("PERF_SAMPLE," + line)

func _finish_benchmark() -> void:
	var avg_process: float = sum_process_ms / maxf(float(samples), 1.0)
	var avg_physics: float = sum_physics_ms / maxf(float(samples), 1.0)
	print("PERF_SUMMARY,samples=%d,process_avg_ms=%.5f,process_min_ms=%.5f,process_max_ms=%.5f,physics_avg_ms=%.5f,physics_min_ms=%.5f,physics_max_ms=%.5f" % [
		samples, avg_process, min_process_ms, max_process_ms, avg_physics, min_physics_ms, max_physics_ms
	])
	if output:
		output.flush()
		output.close()
	get_tree().quit()
