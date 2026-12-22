extends Node3D
# Лёгкая визуальная сцена разрушения шасси. Физику полёта определяет sim.js;
# этот узел отвечает только за эффекты и автоматически привязан к текущей модели.
var elapsed := 0.0
var sparks: CPUParticles3D
var smoke: CPUParticles3D
var fire: CPUParticles3D
var glow: OmniLight3D
var blast: MeshInstance3D
var blast_mat: StandardMaterial3D
var shake := 0.0
var fire_started := false

func _soft_material(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	tex.gradient = grad
	mat.albedo_texture = tex
	mat.albedo_color = col
	return mat

func _quad(size: float) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	return mesh

func start(side_sign: float, speed: float, aircraft_length: float) -> void:
	var side := -1.0 if side_sign < 0.0 else 1.0
	var scale_k := clampf(aircraft_length / 40.0, 0.65, 1.8)
	position = Vector3(side * maxf(1.6, aircraft_length * 0.055), -maxf(1.0, aircraft_length * 0.04), 0.0)
	scale = Vector3.ONE * scale_k

	# Искры от повреждённой стойки и скольжения по поверхности.
	sparks = CPUParticles3D.new()
	sparks.amount = 42
	sparks.lifetime = 0.55
	sparks.local_coords = false
	sparks.mesh = _quad(0.22)
	sparks.material_override = _soft_material(Color(1.0, 0.55, 0.16, 1.0))
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.45
	sparks.direction = Vector3(0.0, 0.8, 0.0)
	sparks.spread = 68.0
	sparks.initial_velocity_min = clampf(speed * 0.08, 2.0, 7.0)
	sparks.initial_velocity_max = clampf(speed * 0.18, 5.0, 15.0)
	sparks.gravity = Vector3(0.0, -9.8, 0.0)
	sparks.scale_amount_min = 0.35
	sparks.scale_amount_max = 0.9
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sparks)

	# Дым остаётся у места повреждения и постепенно рассеивается.
	smoke = CPUParticles3D.new()
	smoke.amount = 34
	smoke.lifetime = 5.5
	smoke.local_coords = false
	smoke.mesh = _quad(2.4)
	smoke.material_override = _soft_material(Color(0.16, 0.16, 0.17, 0.72))
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.65
	smoke.direction = Vector3(0.0, 1.0, 0.0)
	smoke.spread = 18.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.8
	smoke.gravity = Vector3(0.0, 0.65, 0.0)
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 2.1
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smoke_grad := Gradient.new()
	smoke_grad.colors = PackedColorArray([Color(0.12, 0.12, 0.13, 0.0), Color(0.13, 0.13, 0.14, 0.72), Color(0.22, 0.22, 0.23, 0.35), Color(0.25, 0.25, 0.26, 0.0)])
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.68, 1.0])
	smoke.color_ramp = smoke_grad
	add_child(smoke)

	# Короткая вспышка огня начинается после появления искр, а не мгновенно.
	fire = CPUParticles3D.new()
	fire.amount = 28
	fire.lifetime = 0.85
	fire.one_shot = true
	fire.emitting = false
	fire.local_coords = false
	fire.mesh = _quad(1.7)
	fire.material_override = _soft_material(Color(1.0, 0.48, 0.12, 0.95))
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.75
	fire.direction = Vector3(0.0, 1.0, 0.0)
	fire.spread = 45.0
	fire.initial_velocity_min = 2.5
	fire.initial_velocity_max = 7.0
	fire.gravity = Vector3(0.0, 1.2, 0.0)
	fire.scale_amount_min = 0.7
	fire.scale_amount_max = 1.7
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fire_grad := Gradient.new()
	fire_grad.colors = PackedColorArray([Color(1.0, 0.95, 0.55, 1.0), Color(1.0, 0.35, 0.06, 0.8), Color(0.22, 0.035, 0.01, 0.0)])
	fire_grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	fire.color_ramp = fire_grad
	add_child(fire)

	# Короткая световая вспышка подчёркивает момент возгорания.
	blast = MeshInstance3D.new()
	var blast_mesh := SphereMesh.new()
	blast_mesh.radius = 1.0
	blast_mesh.height = 2.0
	blast.mesh = blast_mesh
	blast_mat = StandardMaterial3D.new()
	blast_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blast_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blast_mat.albedo_color = Color(1.0, 0.48, 0.12, 0.0)
	blast.material_override = blast_mat
	blast.visible = false
	blast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blast)

	glow = OmniLight3D.new()
	glow.light_color = Color(1.0, 0.42, 0.12)
	glow.omni_range = 18.0
	glow.light_energy = 2.8
	add_child(glow)
	glow.position = Vector3(0.0, 0.8, 0.0)

func _process(delta: float) -> void:
	elapsed += delta
	shake = maxf(0.0, 0.45 * (1.0 - elapsed / 1.8))
	if not fire_started and elapsed >= 1.0:
		fire_started = true
		fire.emitting = true
		blast.visible = true
	if blast != null and blast.visible:
		var blast_t := clampf((elapsed - 1.0) / 0.9, 0.0, 1.0)
		blast.scale = Vector3.ONE * (0.25 + 5.0 * blast_t)
		blast_mat.albedo_color = Color(1.0, 0.48, 0.12, 0.75 * (1.0 - blast_t))
		if blast_t >= 1.0:
			blast.visible = false
	if elapsed >= 1.7:
		sparks.emitting = false
	if elapsed >= 4.0:
		glow.light_energy = maxf(0.0, 2.8 * (1.0 - (elapsed - 4.0) / 3.0))
	if elapsed >= 10.0:
		smoke.emitting = false
	if elapsed >= 14.0:
		queue_free()

# [build] Ручной запрос пользователя на проверочную Android-сборку.
