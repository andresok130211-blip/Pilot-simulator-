extends CanvasLayer
# Ультра-графика: экранные шейдеры из паков (тонмап, motion blur, стекло кабины)
var world: Node
var tone: ColorRect
var blur: ColorRect
var glass: ColorRect
var vig: ColorRect
var grain: ColorRect
var chroma: ColorRect
var tm := 0.0
var last_yaw := 0.0
var bv := Vector2.ZERO

func _init() -> void:
	layer = 1

func _rect(path: String) -> ColorRect:
	var r := ColorRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh: Shader = load(path)
	if sh == null: return r
	var m := ShaderMaterial.new(); m.shader = sh; r.material = m; add_child(r)
	return r

func _ready() -> void:
	blur = _rect("res://shaders/packs/cinematic_camera_pack_08/camera_motion_blur.gdshader")
	tone = _rect("res://shaders/packs/ultra_both_shader_pack_02/cinematic_tonemap.gdshader")
	var P3 := "res://shaders/packs3/pilot_sim_shader_packs_30_31_32_33/30_postprocessing/"
	vig = _rect(P3 + "02_lens_vignette.gdshader")
	chroma = _rect(P3 + "04_chromatic_aberration.gdshader")
	grain = _rect(P3 + "03_film_grain.gdshader")
	if grain.material: (grain.material as ShaderMaterial).set_shader_parameter("grain_strength", 0.004)
	if chroma.material: (chroma.material as ShaderMaterial).set_shader_parameter("strength", 0.00035)
	if tone.material: (tone.material as ShaderMaterial).set_shader_parameter("chromatic_aberration", 0.0002)
	glass = _rect("res://shaders/packs/cinematic_camera_pack_08/cockpit_glass_overlay.gdshader")
	if tone.material: (tone.material as ShaderMaterial).set_shader_parameter("exposure", 1.0)
	if glass.material:
		var nt := NoiseTexture2D.new(); nt.noise = FastNoiseLite.new(); nt.width = 256; nt.height = 256; nt.seamless = true
		(glass.material as ShaderMaterial).set_shader_parameter("dirt_texture", nt)
	if blur.material: (blur.material as ShaderMaterial).set_shader_parameter("intensity", 0.0)

func set_on(on: bool) -> void:
	visible = on

func tick(cam_mode: int, yaw_rate: float, dt: float) -> void:
	if not visible: return
	tm += dt
	if grain and grain.material: (grain.material as ShaderMaterial).set_shader_parameter("time_value", tm)
	if glass: glass.visible = cam_mode == 1
	var target := Vector2(clampf(yaw_rate * 0.02, -0.02, 0.02), 0.0)
	bv = bv.lerp(target, clampf(dt * 6.0, 0.0, 1.0))
	if blur and blur.material:
		var m := blur.material as ShaderMaterial
		m.set_shader_parameter("blur_vector", bv)
		m.set_shader_parameter("intensity", clampf(bv.length() * 40.0, 0.0, 0.8))
