extends Node3D
# Сцена катастрофы: вспышка, огненный шар, разлетающиеся обломки, пожар и густой дым, закопчённый самолёт.
var plane: Node3D
var gy := 0.0          # уровень земли (мировая координата Y)
var t := 0.0
var in_air := false
var deb: Array = []
var ball: MeshInstance3D
var ball_m: StandardMaterial3D
var light: OmniLight3D
var fire: CPUParticles3D
var smoke: CPUParticles3D
var flash: ColorRect
var scorch: MeshInstance3D
var shake := 0.0

func _pmat(col: Color, add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_color = col
	if add: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.particles_anim_h_frames = 1; m.particles_anim_v_frames = 1
	var gt := GradientTexture2D.new(); gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5); gt.width = 64; gt.height = 64
	var gg := Gradient.new(); gg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]); gg.offsets = PackedFloat32Array([0.0, 0.5, 1.0]); gt.gradient = gg
	m.albedo_texture = gt
	return m

func _blob(r: float) -> QuadMesh:
	var q := QuadMesh.new(); q.size = Vector2(r, r); return q

func start(pl: Node3D, ground_y: float, air: bool, speed: float, big: float) -> void:
	plane = pl; gy = ground_y; in_air = air; top_level = true
	var c := Vector3.ZERO
	global_position = plane.global_position
	var sc := clampf(big / 37.0, 0.8, 2.2)   # размер самолёта задаёт масштаб сцены
	# --- копоть на самолёте
	var ov := StandardMaterial3D.new(); ov.albedo_color = Color(0.03, 0.03, 0.03, 0.62); ov.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; ov.roughness = 1.0
	_soot(plane, ov)
	# --- самолёт ломается: перекос и просадка
	if plane.get_child_count() > 0 and plane.get_child(0) is Node3D:
		var m := plane.get_child(0) as Node3D
		m.rotation_degrees.z += (14.0 if randf() < 0.5 else -14.0); m.rotation_degrees.x -= 6.0; m.position.y -= 0.7
	# --- пятно гари
	scorch = MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 14.0 * sc; cm.bottom_radius = cm.top_radius; cm.height = 0.02
	scorch.mesh = cm; var sm := StandardMaterial3D.new(); sm.albedo_color = Color(0.02, 0.02, 0.02, 0.8); sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.roughness = 1.0
	scorch.material_override = sm; scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(scorch); scorch.position = Vector3(c.x, gy + 0.06, c.z)
	# --- огненный шар
	ball = MeshInstance3D.new(); var sp := SphereMesh.new(); sp.radius = 1.0; sp.height = 2.0; ball.mesh = sp
	ball_m = StandardMaterial3D.new(); ball_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; ball_m.albedo_color = Color(1, 0.85, 0.5, 1); ball_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material_override = ball_m; ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(ball); ball.position = c + Vector3(0, 1.5, 0)
	light = OmniLight3D.new(); light.light_color = Color(1, 0.6, 0.25); light.omni_range = 160.0 * sc; light.light_energy = 8.0; add_child(light); light.position = c + Vector3(0, 6, 0)
	# --- огонь и дым
	fire = CPUParticles3D.new(); fire.amount = 90; fire.lifetime = 1.6; fire.local_coords = false; fire.mesh = _blob(5.0 * sc); fire.material_override = _pmat(Color(1, 1, 1, 1), true)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; fire.emission_sphere_radius = 5.0 * sc; fire.direction = Vector3(0, 1, 0); fire.spread = 25.0
	fire.initial_velocity_min = 3.0; fire.initial_velocity_max = 8.0; fire.gravity = Vector3(0, 3, 0); fire.scale_amount_min = 0.5; fire.scale_amount_max = 1.2; fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g1 := Gradient.new(); g1.colors = PackedColorArray([Color(1, 0.95, 0.5, 0.9), Color(1, 0.4, 0.05, 0.7), Color(0.3, 0.05, 0.0, 0.0)]); g1.offsets = PackedFloat32Array([0.0, 0.45, 1.0]); fire.color_ramp = g1
	add_child(fire); fire.position = c + Vector3(0, 1, 0)
	smoke = CPUParticles3D.new(); smoke.amount = 120; smoke.lifetime = 9.0; smoke.local_coords = false; smoke.mesh = _blob(12.0 * sc); smoke.material_override = _pmat(Color(1, 1, 1, 1), false)
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; smoke.emission_sphere_radius = 4.0 * sc; smoke.direction = Vector3(0.15, 1, 0); smoke.spread = 12.0
	smoke.initial_velocity_min = 6.0; smoke.initial_velocity_max = 11.0; smoke.gravity = Vector3(1.5, 0.5, 0); smoke.scale_amount_min = 0.8; smoke.scale_amount_max = 2.2; smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g2 := Gradient.new(); g2.colors = PackedColorArray([Color(0.1, 0.1, 0.1, 0.0), Color(0.08, 0.08, 0.08, 0.85), Color(0.25, 0.25, 0.27, 0.55), Color(0.4, 0.4, 0.42, 0.0)]); g2.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0]); smoke.color_ramp = g2
	add_child(smoke); smoke.position = c + Vector3(0, 2, 0)
	# --- обломки
	var cols := [Color(0.92, 0.93, 0.95), Color(0.75, 0.77, 0.8), Color(0.15, 0.15, 0.17), Color(0.2, 0.3, 0.6), Color(0.85, 0.85, 0.88), Color(0.4, 0.38, 0.35)]
	var fwd := -plane.global_transform.basis.z; fwd.y = 0.0; fwd = fwd.normalized()
	for i in range(34):
		var n := MeshInstance3D.new(); var b := BoxMesh.new()
		var s := randf_range(0.3, 2.6) * (sc if i < 8 else 1.0) * (1.6 if i < 6 else 1.0)
		b.size = Vector3(s * randf_range(0.5, 1.6), s * randf_range(0.1, 0.5), s * randf_range(0.5, 1.5)); n.mesh = b
		var mm := StandardMaterial3D.new(); mm.albedo_color = cols[randi() % cols.size()]; mm.roughness = 0.6; mm.metallic = 0.3; n.material_override = mm
		add_child(n); n.position = c + Vector3(randf_range(-6, 6) * sc, randf_range(0, 2.5), randf_range(-8, 8) * sc)
		var dir := Vector3(randf_range(-1, 1), randf_range(0.4, 1.6), randf_range(-1, 1)).normalized()
		var vel: Vector3 = dir * randf_range(8.0, 26.0) + fwd * speed * 0.35
		if in_air: vel.y -= 6.0
		deb.append({"n": n, "v": vel, "w": Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)), "h": maxf(b.size.y * 0.5, 0.1), "rest": false})
	# Дополняем эффект обломками из реальной модели самолёта, а не только примитивами.
	_airframe_debris(speed, big)
	# --- вспышка на экран
	var cl := CanvasLayer.new(); cl.layer = 9; add_child(cl)
	flash = ColorRect.new(); flash.color = Color(1, 0.95, 0.8, 1.0); flash.set_anchors_preset(Control.PRESET_FULL_RECT); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(flash)
	shake = 1.0

func _soot(n: Node, ov: Material) -> void:
	for ch in n.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).visible: (ch as MeshInstance3D).material_overlay = ov
		_soot(ch, ov)

func _collect_airframe_meshes(node: Node, out: Array, max_size: float) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var sz: Vector3 = mi.get_aabb().size * mi.global_transform.basis.get_scale()
				var largest := maxf(sz.x, maxf(sz.y, sz.z))
				if largest > 0.45 and largest < max_size * 0.28:
					out.append(mi)
		_collect_airframe_meshes(child, out, max_size)

func _airframe_debris(speed: float, aircraft_length: float) -> void:
	if plane == null or plane.get_child_count() == 0:
		return
	var candidates: Array = []
	_collect_airframe_meshes(plane.get_child(0), candidates, maxf(aircraft_length, 12.0))
	candidates.shuffle()
	var fwd := -plane.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.001:
		fwd = fwd.normalized()
	for i in range(mini(8, candidates.size())):
		var src := candidates[i] as MeshInstance3D
		if not is_instance_valid(src) or not src.visible:
			continue
		var sz: Vector3 = src.get_aabb().size * src.global_transform.basis.get_scale()
		var source_transform := src.global_transform
		var shard := src.duplicate() as MeshInstance3D
		if shard == null:
			continue
		src.visible = false
		add_child(shard)
		shard.global_transform = source_transform
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.35, 1.25), randf_range(-1.0, 1.0)).normalized()
		var vel: Vector3 = dir * randf_range(5.0, 15.0) + fwd * speed * 0.2
		deb.append({"n": shard, "v": vel, "w": Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5)), "h": maxf(sz.y * 0.5, 0.15), "rest": false})

func _process(d: float) -> void:
	t += d
	global_position = plane.global_position
	if flash != null:
		flash.color.a = maxf(0.0, 1.0 - t * 1.6)
		if flash.color.a <= 0.0:
			flash.get_parent().queue_free(); flash = null
	shake = maxf(0.0, 1.0 - t * 0.7)
	var k := clampf(t / 0.9, 0.0, 1.0)
	ball.scale = Vector3.ONE * (3.0 + 15.0 * k)
	ball_m.albedo_color = Color(1.0, 0.85 - 0.45 * k, 0.5 - 0.45 * k, 0.8 * clampf(1.0 - (t - 0.1) / 1.3, 0.0, 1.0))
	if t > 2.2: ball.visible = false
	light.light_energy = (8.0 * clampf(1.0 - t * 0.25, 0.25, 1.0)) * (0.8 + 0.2 * sin(t * 37.0) + 0.1 * sin(t * 71.0))
	var gw := gy_world()
	for o in deb:
		if o.rest: continue
		var n: Node3D = o.n; var v: Vector3 = o.v
		v.y -= 9.8 * d; n.position += v * d
		n.rotation += (o.w as Vector3) * d
		if n.position.y < gw + float(o.h):
			n.position.y = gw + float(o.h); v.y = -v.y * 0.3; v.x *= 0.7; v.z *= 0.7; o.w = (o.w as Vector3) * 0.5
			if v.length() < 2.0: o.rest = true
		o.v = v

func gy_world() -> float:
	return gy
