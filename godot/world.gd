extends Node3D
const Batch = preload("res://batch.gd")
# 3D-мир: рельеф, небо, самолёт, аэродромы, камеры. Позиции берутся из состояния JS-симулятора.
const R_E := 6371000.0
var _user_args: PackedStringArray = []
var _debug_gp_override: float = -1.0
var _debug_aview_a: PackedFloat32Array = PackedFloat32Array()
var _debug_aview: PackedFloat32Array = PackedFloat32Array()
var _airport_data_dirty: bool = true
var terrain: MeshInstance3D
var mat: ShaderMaterial
var plane: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var bloom_layer: CanvasLayer
var bloom_rect: ColorRect
var sun_shafts: Array[MeshInstance3D] = []
var sky_mat: ProceduralSkyMaterial
var airports := []   # {node, lat, lon, elev, len, id}
var brg := 0.0
var cam_mode := 1    # 0 снаружи, 1 кабина, 2 башня, 3 крыло, 4 хвост, 5 нос/шасси, 6 вид сверху-сзади, 7 вид спереди
var tower_ll := Vector2.ZERO
var tower_alt := 0.0
var tower_set := false
var cur_ll := Vector2.ZERO
var plane_id := ""
var inspection_mode := false
var orbit := 0.0
var tiles
var bld
var geo
var dem
var tcpu
var _tc_n := 0
var orbit_up := 0.28
var orbit_d := 1.5
var clouds := []        # материалы облачных слоёв
var cloud_nodes := []
var light_mats := []
var pools: Array = []
var _poolm: StandardMaterial3D
var _poolc: StandardMaterial3D
func _pool_mat(cone := false) -> StandardMaterial3D:
	var m: StandardMaterial3D = _poolc if cone else _poolm
	if m != null: return m
	m = StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.no_depth_test = false
	var gt := GradientTexture2D.new(); gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5); gt.width = 64; gt.height = 64
	var g := Gradient.new(); g.set_color(0, Color(1, 0.9, 0.65, 0.55 if not cone else 0.5)); g.set_color(1, Color(1, 0.9, 0.65, 0.0)); gt.gradient = g
	if cone: m.albedo_color = Color(1, 0.92, 0.7, 0.03)
	else: m.albedo_texture = gt
	if cone: _poolc = m
	else: _poolm = m
	return m

var light_k := 0.3
var _tower_beacon_clock := 0.0
var _tower_beacon_on := true
var cities := []        # [lon, lat, pop]
var _proximity_clock := 0.0
var _proximity_refresh := true

func _ready():
	# Cache command-line arguments once; reading them in per-frame world updates
	# repeatedly allocates/returns a PackedStringArray on the CPU.
	_user_args = OS.get_cmdline_user_args()
	# Parse camera/debug overrides once, not inside per-frame world/camera loops.
	for arg: String in _user_args:
		if arg.begins_with("--gp="):
			_debug_gp_override = float(arg.substr(5))
		elif arg.begins_with("--aviewA="):
			var values: PackedStringArray = arg.substr(9).split(",")
			if values.size() == 6:
				_debug_aview_a.resize(6)
				for i: int in range(6): _debug_aview_a[i] = float(values[i])
		elif arg.begins_with("--aview="):
			var values: PackedStringArray = arg.substr(8).split(",")
			if values.size() == 6:
				_debug_aview.resize(6)
				for i: int in range(6): _debug_aview[i] = float(values[i])
	_build_env(0)
	_build_bloom()
	_build_sun_shafts()
	_build_terrain()
	_build_clouds()
	set_tod(0)
	cam = Camera3D.new(); cam.far = 600000.0; cam.near = 0.1; cam.fov = 62
	add_child(cam)
	# Explicitly select the simulator camera. Without this, some Android renderers
	# can keep drawing from the default viewport camera instead of the pilot view.
	cam.make_current()
	ckp = load("res://cockpit.gd").new(); add_child(ckp)
	_update_sun_shafts()

func set_shadows(on: bool) -> void:
	sun.shadow_enabled = on
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if false else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.shadow_bias = 0.12; sun.shadow_normal_bias = 1.6; sun.shadow_blur = 1.0
	RenderingServer.directional_shadow_atlas_set_size(2048, true)

var base_fog := Color(0.68, 0.80, 0.92)
var current_season := -1
func set_season(season: int) -> void:
	var next := clampi(season, 0, 3)
	if next == current_season: return
	current_season = next
	if mat != null: mat.set_shader_parameter("season", next)
	for c in clouds:
		var tint: Color = [Color(1.0, 1.0, 1.0), Color(1.0, 0.88, 0.72), Color(0.78, 0.86, 0.98), Color(0.88, 1.0, 0.9)][next]
		c.set_shader_parameter("tint", tint)
func set_tod(tod: int):
	var tops := [Color(0.20, 0.42, 0.78), Color(0.16, 0.19, 0.44), Color(0.03, 0.06, 0.15)]
	var hors := [Color(0.68, 0.80, 0.92), Color(0.95, 0.60, 0.40), Color(0.12, 0.19, 0.36)]
	sky_mat.sky_top_color = tops[tod]; sky_mat.sky_horizon_color = hors[tod]; sky_mat.ground_horizon_color = hors[tod]
	sky_mat.ground_bottom_color = hors[tod] * 0.8
	base_fog = hors[tod]; env.fog_light_color = hors[tod]
	sun.light_energy = [1.0, 0.8, 0.22][tod]
	sun.light_color = [Color(1, 1, 0.95), Color(1.0, 0.65, 0.4), Color(0.4, 0.5, 0.9)][tod]
	sun.rotation_degrees = [Vector3(-48, 35, 0), Vector3(-9, 60, 0), Vector3(-60, 35, 0)][tod]
	env.ambient_light_color = [Color(0.70, 0.72, 0.74), Color(0.78, 0.60, 0.54), Color(0.30, 0.35, 0.52)][tod]
	base_amb = [1.0, 0.85, 0.9][tod]; env.ambient_light_energy = base_amb
	mat.set_shader_parameter("night", [0.0, 0.25, 1.0][tod])
	var lk: float = [1.0, 0.62, 0.10][tod]
	for c in clouds: c.set_shader_parameter("lightk", lk); c.set_shader_parameter("tint", [Color(1, 1, 1), Color(1.0, 0.8, 0.7), Color(0.6, 0.7, 1.0)][tod])
	light_k = [0.3, 0.7, 1.0][tod]
	if cam != null: _update_sun_shafts()
	for lm in light_mats: lm.albedo_color = Color(1, 1, 1, light_k)
	for pl in pools: if is_instance_valid(pl): (pl as Node3D).visible = light_k > 0.5
	for rl in get_tree().get_nodes_in_group("airport_runway_lights"): (rl as Node3D).visible = light_k > 0.5
	for al in get_tree().get_nodes_in_group("airport_apron_lights"): (al as Light3D).visible = light_k > 0.5 and quality >= 2
	for beacon in get_tree().get_nodes_in_group("airport_tower_beacons"): (beacon as Node3D).visible = light_k > 0.5 and _tower_beacon_on
	for strip in get_tree().get_nodes_in_group("airport_shelter_lights"): (strip as Node3D).visible = light_k > 0.5
	for strip in get_tree().get_nodes_in_group("airport_jetway_lights"): (strip as Node3D).visible = light_k > 0.5

func _build_env(tod: int):
	var we := WorldEnvironment.new(); env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true; env.fog_density = 0.00003; env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_exposure = 1.08; env.tonemap_white = 6.5
	env.adjustment_enabled = true; env.adjustment_saturation = 1.10; env.adjustment_contrast = 1.12; env.adjustment_brightness = 1.01
	we.environment = env; add_child(we)
	sun = DirectionalLight3D.new(); add_child(sun)
	set_shadows(shadows_wanted())


# Compatibility-safe screen-space bloom. It is intentionally subtle for mobile GPUs.
func _build_bloom() -> void:
	bloom_layer = CanvasLayer.new()
	bloom_layer.layer = 0
	add_child(bloom_layer)
	bloom_rect = ColorRect.new()
	bloom_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bloom_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float strength = 0.20;
uniform float threshold = 0.72;
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 2.0;
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	vec3 b = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec3 s = texture(screen_texture, SCREEN_UV + vec2(float(x), float(y)) * px).rgb;
			float l = max(max(s.r, s.g), s.b);
			b += max(s - vec3(threshold), vec3(0.0)) * step(threshold, l);
		}
	}
	COLOR = vec4(c + b * (strength / 9.0), 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	bloom_rect.material = material
	bloom_layer.add_child(bloom_rect)

# Light shafts are simple translucent geometry, so they also work on the Android Compatibility renderer.
func _build_sun_shafts() -> void:
	for i in range(3):
		var shaft := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.8 + float(i) * 0.55
		cone.bottom_radius = 5.0 + float(i) * 2.0
		cone.height = 34.0 + float(i) * 12.0
		cone.radial_segments = 12
		shaft.mesh = cone
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = Color(1.0, 0.78, 0.48, 0.025)
		material.no_depth_test = false
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shaft.material_override = material
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.visible = false
		add_child(shaft)
		sun_shafts.append(shaft)

func _update_sun_shafts() -> void:
	var show_shafts := light_k > 0.55 and quality >= 1
	for i in range(sun_shafts.size()):
		var shaft := sun_shafts[i]
		shaft.visible = show_shafts
		if show_shafts:
			shaft.global_position = cam.global_position + Vector3(0.0, 18.0 + float(i) * 5.0, -28.0 - float(i) * 8.0)
			shaft.rotation = sun.global_rotation

func mip_tex(path: String) -> ImageTexture:
	var im: Image = (load(path) as Texture2D).get_image(); im.generate_mipmaps(); return ImageTexture.create_from_image(im)

func _build_terrain():
	var rings := 330; var segs := 192
	var verts := PackedVector3Array(); var idx := PackedInt32Array()
	var r := 3.0
	verts.append(Vector3.ZERO)
	for i in range(rings + 1):
		for j in range(segs):
			var a := TAU * j / segs
			verts.append(Vector3(cos(a) * r, 0, sin(a) * r))
		r *= 1.0375
	for j in range(segs): idx.append_array([0, 1 + (j + 1) % segs, 1 + j])
	for i in range(rings):
		for j in range(segs):
			var a := 1 + i * segs + j; var b := 1 + i * segs + (j + 1) % segs
			var c := 1 + (i + 1) * segs + j; var d := 1 + (i + 1) * segs + (j + 1) % segs
			idx.append_array([a, c, b, b, c, d])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-700000, -2000, -700000), Vector3(1400000, 20000, 1400000))
	terrain = MeshInstance3D.new(); terrain.mesh = m; terrain.extra_cull_margin = 16384.0
	mat = ShaderMaterial.new(); mat.shader = load("res://terrain.gdshader")
	mat.set_shader_parameter("det_g", mip_tex("res://assets/tex/det_g.png")); mat.set_shader_parameter("det_r", mip_tex("res://assets/tex/det_r.png"))
	mat.set_shader_parameter("dem", load("res://assets/dem.png"))
	mat.set_shader_parameter("bio", load("res://assets/bio.png"))
	mat.set_shader_parameter("coast", load("res://assets/coast.png"))
	terrain.material_override = mat; add_child(terrain)
	tiles = load("res://tiles.gd").new(); add_child(tiles); tiles.setup(mat)
	bld = load("res://buildings.gd").new(); add_child(bld); bld.setup(mat)
	geo = load("res://geo.gd").new(); add_child(geo); geo.setup(mat, bld.mat.shader)
	dem = load("res://demtiles.gd").new(); add_child(dem); dem.setup([mat, bld.mat, bld.beam_mat, geo.mat])
	tcpu = load("res://terrain_cpu.gd").new(); tcpu.setup(mat, dem)


# ---------- облака ----------
var quality := 1
# Общие ресурсы маячков наземной техники: один меш и один материал на весь аэродром.
var _service_beacon_mesh: SphereMesh
var _service_beacon_material: StandardMaterial3D
var _service_beacon_clock := 0.0
var _service_beacon_on := true
var traffic: Array = []   # {n: Node3D, r, v, ph, cx, cz, dir}
var airport_ops: Array = []
var terminal_board_labels: Array[Label3D] = []
var terminal_board_clock := 0.0
var terminal_board_cycle := 0
var terminal_people_groups: Array[Dictionary] = []
var terminal_queue_groups: Array[Dictionary] = []
var terminal_baggage_groups: Array[Dictionary] = []
var terminal_people_clock := 0.0
const AI_DECISION_STEP := 0.05
const APRON_Y := 0.36   # верх бетона перрона над землёй аэропорта
var ai_paused := false
var _ai_clock := 0.0

func _ai_smooth01(value: float) -> float:
	var t := clampf(value, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

# Визуальная ориентация модели бота: после MODEL_YAW=90 её нос направлен вдоль -Z.
# Эти функции меняют только позу 3D-модели и не вмешиваются в полётную физику.
func _ai_visual_yaw(movement: Vector3, pushing_back: bool, fallback_yaw: float) -> float:
	var forward := -movement if pushing_back else movement
	if Vector2(forward.x, forward.z).length_squared() > 0.001:
		return atan2(forward.x, forward.z) + PI
	return fallback_yaw

func _ai_visual_pitch(movement: Vector3) -> float:
	var horizontal := Vector2(movement.x, movement.z).length()
	# Для модели с носом вдоль -Z положительный rotation.x поднимает нос.
	return clampf(atan2(movement.y, maxf(horizontal, 0.1)), -0.16, 0.12)

func _ai_visual_bank(previous_yaw: float, target_yaw: float) -> float:
	# При правом развороте (от -Z к +X) правое крыло должно опускаться.
	var turn_delta := wrapf(target_yaw - previous_yaw, -PI, PI)
	return clampf(turn_delta * 2.0, -0.20, 0.20)

func _traffic_build() -> void:
	if not traffic.is_empty() or airports.is_empty(): return
	# Разнообразный трафик: узкофюзеляжные, региональные и широкофюзеляжные борта.
	var mods := ["A320", "B737", "B787", "A350", "A321", "A330", "B767", "B77W", "B748", "A388", "CRJ200", "A3ST", "TU204"]
	var k := 0
	for a in airports:
		if k >= 6: break
		for j in range(2):
			var n := parked_plane(a.node, mods[(k + j) % mods.size()], Vector3(0, 1400.0 + j * 500.0, 0), 0.0)
			n.add_to_group("traffic")
			traffic.append({"n": n, "r": 5500.0 + j * 1500.0, "v": 105.0 + j * 15.0, "ph": float(k * 2 + j) * 1.7, "cx": float(a.len) * 0.5, "cz": 0.0, "dir": 1.0 if j == 0 else -1.0})
		k += 1

func _ai_set_target(n: Node3D, target_pos: Vector3, target_yaw: float, target_pitch: float = 0.0, target_roll: float = 0.0) -> void:
	# Модель ставится на маршрут один раз; затем положение и ориентация сглаживаются каждый кадр.
	if not n.has_meta("ai_target_position"):
		n.position = target_pos
		n.rotation.y = target_yaw
		n.rotation.x = target_pitch
		n.rotation.z = target_roll
	n.set_meta("ai_target_position", target_pos)
	n.set_meta("ai_target_yaw", target_yaw)
	n.set_meta("ai_target_pitch", target_pitch)
	n.set_meta("ai_target_roll", target_roll)

func _ai_visual_tick(delta: float) -> void:
	# Решения ИИ считаются 20 раз/с, но модели движутся без рывков на частоте экрана.
	var response := 1.0 - exp(-34.0 * maxf(delta, 0.0))
	for tr in traffic:
		var n: Node3D = tr.get("n")
		if not is_instance_valid(n) or not n.is_visible_in_tree() or not n.has_meta("ai_target_position"): continue
		var target_pos = n.get_meta("ai_target_position")
		if target_pos is Vector3: n.position = n.position.lerp(target_pos, response)
		n.rotation.y = lerp_angle(n.rotation.y, float(n.get_meta("ai_target_yaw", n.rotation.y)), response)
		n.rotation.x = lerpf(n.rotation.x, float(n.get_meta("ai_target_pitch", 0.0)), response)
		n.rotation.z = lerpf(n.rotation.z, float(n.get_meta("ai_target_roll", 0.0)), response)
	for op in airport_ops:
		var n: Node3D = op.get("n")
		if not is_instance_valid(n) or not n.is_visible_in_tree() or not n.has_meta("ai_target_position"): continue
		var target_pos = n.get_meta("ai_target_position")
		if target_pos is Vector3: n.position = n.position.lerp(target_pos, response)
		n.rotation.y = lerp_angle(n.rotation.y, float(n.get_meta("ai_target_yaw", n.rotation.y)), response)
		n.rotation.x = lerpf(n.rotation.x, float(n.get_meta("ai_target_pitch", 0.0)), response)
		n.rotation.z = lerpf(n.rotation.z, float(n.get_meta("ai_target_roll", 0.0)), response)

func _airport_ai_tick(delta: float) -> void:
	if ai_paused: return
	_ai_clock += maxf(delta, 0.0)
	if _ai_clock >= AI_DECISION_STEP:
		# Не накапливаем длинную очередь решений после просадки кадра.
		var step := minf(_ai_clock, 0.25)
		_ai_clock = 0.0
		_traffic_tick(Time.get_ticks_msec() / 1000.0)
		_airport_ops_tick(step)
	_ai_visual_tick(delta)

func _traffic_tick(t: float) -> void:
	if quality < 2: return
	_traffic_build()
	for tr in traffic:
		var n: Node3D = tr.get("n")
		if not is_instance_valid(n): continue
		var traffic_owner := n.get_parent() as Node3D
		if is_instance_valid(traffic_owner):
			var traffic_distance := Vector2(traffic_owner.position.x, traffic_owner.position.z).length()
			n.visible = traffic_distance < 55000.0
		if not n.is_visible_in_tree(): continue
		var dir := float(tr.dir)
		var u: float = float(tr.ph) + t * float(tr.v) / float(tr.r) * dir
		var target_pos := Vector3(float(tr.cx) + cos(u) * float(tr.r), n.position.y, float(tr.cz) + sin(u) * float(tr.r))
		var tangent := Vector3(-sin(u) * dir, 0.0, cos(u) * dir).normalized()
		var airport_node := n.get_parent() as Node3D
		# Разводим высотный трафик с самолётом игрока заранее, а не после пересечения траекторий.
		if is_instance_valid(plane) and is_instance_valid(airport_node):
			var player_local := airport_node.to_local(plane.global_position)
			var player_gap := Vector2(target_pos.x - player_local.x, target_pos.z - player_local.z)
			var player_dist2 := player_gap.length_squared()
			if absf(target_pos.y - player_local.y) < 80.0 and player_dist2 < 110.0 * 110.0:
				var player_dist := sqrt(player_dist2)
				var player_away := player_gap / player_dist if player_dist > 0.1 else Vector2(0.0, 1.0)
				target_pos.x += player_away.x * (110.0 - player_dist + 12.0)
				target_pos.z += player_away.y * (110.0 - player_dist + 12.0)
		# Разводим бортов по прогнозируемым целевым координатам, не по запаздывающим позициям.
		for other_tr in traffic:
			var other_n: Node3D = other_tr.get("n")
			if other_n == n or not is_instance_valid(other_n) or other_n.get_parent() != airport_node: continue
			var other_pos: Vector3 = other_n.get_meta("ai_target_position", other_n.position)
			var traffic_gap := Vector2(target_pos.x - other_pos.x, target_pos.z - other_pos.z)
			var traffic_dist2 := traffic_gap.length_squared()
			if absf(target_pos.y - other_pos.y) < 80.0 and traffic_dist2 < 100.0 * 100.0:
				var traffic_dist := sqrt(traffic_dist2)
				var traffic_away := traffic_gap / traffic_dist if traffic_dist > 0.1 else Vector2(0.0, 1.0)
				target_pos.x += traffic_away.x * (100.0 - traffic_dist + 10.0)
				target_pos.z += traffic_away.y * (100.0 - traffic_dist + 10.0)
		# У parked_plane нос модели после локального поворота +90° смотрит вдоль -Z.
		# Поэтому корневой узел получает разворот на 180° относительно касательной движения.
		var previous_path: Vector3 = n.get_meta("ai_previous_path_position", target_pos)
		var travel := Vector3(target_pos.x - previous_path.x, 0.0, target_pos.z - previous_path.z)
		if travel.length_squared() < 0.01: travel = tangent
		n.set_meta("ai_previous_path_position", target_pos)
		var target_yaw := atan2(travel.x, travel.z) + PI
		var bank := atan(float(tr.v) * float(tr.v) / (maxf(float(tr.r), 1.0) * 9.81))
		var target_roll := clampf(-dir * bank, -0.24, 0.24)
		_ai_set_target(n, target_pos, target_yaw, 0.0, target_roll)

# Фоновый рейсовый борт: стоянка, пушбэк, руление, выравнивание, разбег,
# набор высоты, заход, пробег и возврат на стоянку. Скорость задаётся длиной этапа,
# а не резким перемещением модели между произвольными точками таймера.
func _runway_state_for(airport_id: String) -> Dictionary:
	var busy := false
	var landing := false
	var takeoff := false
	var count := 0
	if airport_id == "":
		return {"busy": false, "landing": false, "takeoff": false, "count": 0}
	for op in airport_ops:
		if str(op.get("airport_id", "")) != airport_id: continue
		var state := str(op.get("bot_state", "parked"))
		var pos: Vector3 = op.get("runway_position", op.get("home", Vector3.ZERO))
		var final_reserved := state == "final_approach" and absf(pos.x) < 1800.0
		var bot_busy := state in ["line_up", "takeoff", "landing_roll", "runway_exit"] or final_reserved
		busy = busy or bot_busy
		landing = landing or state == "landing_roll" or final_reserved
		takeoff = takeoff or state == "line_up" or state == "takeoff"
		count += 1
	return {"busy": busy, "landing": landing, "takeoff": takeoff, "count": count}

func runway_ai_state(departure_id: String, arrival_id: String) -> Dictionary:
	var dep := _runway_state_for(departure_id)
	var arr := _runway_state_for(arrival_id)
	return {
		"depBusy": bool(dep.busy), "depLanding": bool(dep.landing), "depTakeoff": bool(dep.takeoff),
		"arrBusy": bool(arr.busy), "arrLanding": bool(arr.landing), "arrTakeoff": bool(arr.takeoff),
		"depCount": int(dep.count), "arrCount": int(arr.count)
	}

# Бот ведётся по непрерывному маршруту из участков: у каждого своя скорость, разгон и торможение.
# Курс берётся из самого пути, поэтому самолёт не разворачивается на месте и не прыгает.
func _leg(state: String, pts: Array, r: float, vmax: float, vend: float, acc: float, dec: float) -> Dictionary:
	return {"state": state, "path": _make_path(pts, r), "vmax": vmax, "vend": vend, "acc": acc, "dec": dec, "rev": false, "gate": "", "wait": 0.0}

func _wait_leg(state: String, seconds: float) -> Dictionary:
	return {"state": state, "path": {}, "wait": seconds, "gate": "", "rev": false}

func _bot_legs(gx: float, sz: float, tz: float, cx: float, len: float, y: float) -> Array:
	var v := func(x: float, z: float, h: float) -> Vector3: return Vector3(x, y + h, z)
	var side := 1.0 if gx < cx else -1.0   # куда смотрит нос после выталкивания
	var bx := gx - 45.0 * side
	var push := _leg("pushback", [v.call(gx, sz, 0.0), v.call(gx, tz, 0.0), v.call(bx, tz, 0.0)], 22.0, 1.8, 0.0, 0.4, 0.5); push.rev = true
	var line := _leg("line_up", [v.call(cx, 55.0, 0.0), v.call(cx, 0.0, 0.0), v.call(cx + 45.0, 0.0, 0.0)], 30.0, 4.0, 0.0, 0.6, 0.8); line.gate = "line_up"
	var xe := cx + 3000.0
	return [
		_wait_leg("parked", 40.0),
		push,
		_wait_leg("taxi_out", 5.0),
		_leg("taxi_out", [v.call(bx, tz, 0.0), v.call(cx, tz, 0.0), v.call(cx, 55.0, 0.0)], 22.0, 9.0, 0.0, 0.8, 0.9),
		line,
		_wait_leg("line_up", 3.0),
		_leg("takeoff", [v.call(cx + 45.0, 0.0, 0.0), v.call(cx + 1095.0, 0.0, 0.0), v.call(cx + 1800.0, 0.0, 75.0), v.call(xe, 0.0, 220.0)], 250.0, 88.0, 88.0, 2.6, 2.0),
		_leg("departure_circuit", [v.call(xe, 0.0, 220.0), v.call(xe + 1400.0, 0.0, 330.0), v.call(xe + 1400.0, -2600.0, 420.0), v.call(-6500.0, -2600.0, 420.0), v.call(-6500.0, 0.0, 260.0), v.call(-4500.0, 0.0, 250.0)], 900.0, 100.0, 76.0, 1.2, 0.8),
		_leg("final_approach", [v.call(-4500.0, 0.0, 250.0), v.call(0.0, 0.0, 14.0), v.call(220.0, 0.0, 0.0), v.call(320.0, 0.0, 0.0)], 200.0, 76.0, 70.0, 1.0, 1.0),
		_leg("landing_roll", [v.call(320.0, 0.0, 0.0), v.call(cx - 45.0, 0.0, 0.0)], 1.0, 72.0, 7.0, 1.0, 3.2),
		_leg("runway_exit", [v.call(cx - 45.0, 0.0, 0.0), v.call(cx, 0.0, 0.0), v.call(cx, 55.0, 0.0)], 30.0, 7.0, 7.0, 0.8, 0.9),
		_leg("taxi_in", [v.call(cx, 55.0, 0.0), v.call(cx, tz, 0.0), v.call(gx, tz, 0.0), v.call(gx, sz, 0.0)], 22.0, 9.0, 0.0, 0.8, 0.9),
	]

# круг ожидания перед глиссадой: пока полоса занята игроком, бот не садится, а кружит
func _orbit_leg(y: float) -> Dictionary:
	var pts: Array = []
	for i in range(49):
		var a := TAU * float(i) / 48.0
		pts.append(Vector3(-4500.0 + 700.0 * sin(a), y + 250.0, -700.0 + 700.0 * cos(a)))
	var leg := _leg("departure_circuit", pts, 1.0, 76.0, 76.0, 1.0, 1.0)
	leg["orbit"] = true
	return leg

func _player_local(node: Node3D) -> Vector3:
	if not is_instance_valid(plane) or not is_instance_valid(node): return Vector3(1e9, 1e9, 1e9)
	return node.to_local(plane.global_position)

# игрок на полосе или на посадочной прямой: бот ждёт у предварительного старта либо уходит на круг
func _player_blocks_runway(pl: Vector3, len: float) -> bool:
	var on_runway := absf(pl.z) < 45.0 and pl.x > -150.0 and pl.x < len + 150.0 and pl.y < 60.0
	var on_final := absf(pl.z) < 300.0 and pl.x > -6000.0 and pl.x <= -150.0 and pl.y < 450.0
	return on_runway or on_final

# игрок стоит впереди по маршруту: бот тормозит и пропускает
func _player_ahead(pl: Vector3, path: Dictionary, at: float) -> bool:
	var d := 12.0
	while d <= 60.0:
		var q := _path_pos(path, at + d)
		if Vector2(q.x - pl.x, q.z - pl.z).length() < 32.0 and absf(q.y - pl.y) < 20.0: return true
		d += 8.0
	return false

# Команды карьерных служб передаются в уже существующий цикл аэропортовых ботов.
# Это управление диспетчерскими/наземными состояниями, не полётной физикой игрока.
func airport_career_command(airport_id: String, action: String) -> Dictionary:
	var candidates: Array[int] = []
	for i in range(airport_ops.size()):
		var op: Dictionary = airport_ops[i]
		if str(op.get("airport_id", "")) == airport_id and is_instance_valid(op.get("n")):
			candidates.append(i)
	if candidates.is_empty():
		return {"ok": false, "message": "Для этого аэропорта сейчас нет активного рейсового борта. Запустите рейс из него, чтобы открыть рабочую смену."}
	if action == "ground_check_service":
		var completed: Array[String] = []
		for idx in candidates:
			var check_op: Dictionary = airport_ops[idx]
			if str(check_op.get("bot_state", "")) != "parked": continue
			var orders: Dictionary = check_op.get("career_service_orders", {})
			for service_key in orders.keys():
				var matching_count := 0
				var arrived_count := 0
				for item in check_op.get("vehicles", []):
					if str(item.get("service", "")) != str(service_key): continue
					matching_count += 1
					if float(item.get("p", 0.0)) >= 0.98: arrived_count += 1
				# Для составной операции (например, автобус + трап) должны прибыть все машины.
				if matching_count > 0 and arrived_count == matching_count:
					completed.append(str(service_key))
					orders.erase(service_key)
			check_op["career_service_orders"] = orders
			airport_ops[idx] = check_op
		if completed.is_empty():
			return {"ok": false, "message": "Техника ещё в пути. Проверьте выполнение немного позже."}
		return {"ok": true, "completed_services": completed, "message": "Техника прибыла к самолёту. Обслуживание подтверждено."}
	var selected := -1
	if action.begins_with("atc_"):
		for idx in candidates:
			var state := str(airport_ops[idx].get("bot_state", "parked"))
			if action == "atc_hold_taxi" and state in ["taxi_out", "line_up", "holding"]:
				selected = idx; break
			if action == "atc_clear_departure" and state in ["parked", "holding", "line_up", "taxi_out"]:
				selected = idx; break
			if action == "atc_clear_landing" and state in ["departure_circuit", "final_approach", "holding"]:
				selected = idx; break
	else:
		for idx in candidates:
			if str(airport_ops[idx].get("bot_state", "parked")) == "parked":
				selected = idx; break
	if selected < 0:
		return {"ok": false, "message": "Сейчас нет подходящего самолёта для этой операции. Попробуйте позже."}
	var op: Dictionary = airport_ops[selected]
	match action:
		"atc_hold_taxi":
			op["career_managed"] = true
			op["career_hold_taxi"] = true
			return {"ok": true, "message": "Борт остановлен на рулении по команде диспетчера."}
		"atc_clear_departure":
			op["career_managed"] = true
			op["career_hold_taxi"] = false
			op["career_departure_clearance"] = true
			return {"ok": true, "message": "Разрешение на вылет передано рейсовому борту."}
		"atc_clear_landing":
			op["career_managed"] = true
			op["career_landing_clearance"] = true
			return {"ok": true, "message": "Посадка разрешена; борт может выйти из круга ожидания."}
		"ground_baggage", "ground_refuel", "ground_boarding":
			var orders: Dictionary = op.get("career_service_orders", {})
			var service_key := "refuel" if action == "ground_refuel" else ("baggage" if action == "ground_baggage" else "boarding")
			# Заказ начинает новый цикл: техника обязана отъехать от исходной точки и подъехать заново.
			var matched_vehicles := 0
			for item in op.get("vehicles", []):
				if str(item.get("service", "")) != service_key: continue
				item["p"] = 0.0
				var vehicle: Node3D = item.get("n")
				if is_instance_valid(vehicle): vehicle.visible = false
				matched_vehicles += 1
			if matched_vehicles == 0:
				return {"ok": false, "message": "Для этой услуги нет доступной техники на стоянке."}
			orders[service_key] = Time.get_ticks_msec() / 1000.0 + 300.0
			op["career_service_orders"] = orders
			var service_messages := {
				"refuel": "Топливозаправщик направлен к самолёту.",
				"baggage": "Багажная бригада направлена к самолёту.",
				"boarding": "Автобус и пассажирский трап направлены к борту."
			}
			return {"ok": true, "message": str(service_messages[service_key])}
		"ground_pushback":
			var legs: Array = op.get("legs", [])
			for leg_index in range(legs.size()):
				if str(legs[leg_index].get("state", "")) == "pushback":
					op["leg"] = leg_index
					op["s"] = 0.0
					op["t"] = 0.0
					op["v"] = 0.0
					op["career_pushback_ready"] = true
					return {"ok": true, "message": "Буксировщик начал выталкивание самолёта со стоянки."}
			return {"ok": false, "message": "Для этого борта не найден маршрут выталкивания."}
	return {"ok": false, "message": "Неизвестная команда аэропортовой службы."}

func _airport_ops_tick(dt: float) -> void:
	if quality < 1: return
	for op in airport_ops:
		var n: Node3D = op.get("n")
		if not is_instance_valid(n) or not n.is_visible_in_tree(): continue
		var airport_node := n.get_parent() as Node3D
		var pl := _player_local(airport_node)
		var legs: Array = op.legs
		var leg: Dictionary = op.orbit if not op.orbit.is_empty() else legs[int(op.leg)]
		var state: String = str(leg.state)
		var finished := false
		var holding := false
		if leg.path.is_empty():
			op.v = 0.0
			op.t = float(op.t) + dt
			finished = float(op.t) >= float(leg.wait)
		else:
			var path: Dictionary = leg.path
			var total: float = path.len
			var left := maxf(total - float(op.s), 0.0)
			var target := minf(float(leg.vmax), sqrt(float(leg.vend) * float(leg.vend) + 2.0 * float(leg.dec) * left))
			var on_ground := state in ["pushback", "taxi_out", "line_up", "runway_exit", "taxi_in"]
			if on_ground and state != "pushback":
				var a := _path_pos(path, float(op.s) + 2.0) - _path_pos(path, float(op.s))
				var b := _path_pos(path, float(op.s) + 20.0) - _path_pos(path, float(op.s) + 16.0)
				if a.length() > 0.1 and b.length() > 0.1 and a.angle_to(b) > 0.35: target = minf(target, 4.0)
			if on_ground and bool(op.get("career_hold_taxi", false)):
				target = 0.0; holding = true
			if on_ground and _player_ahead(pl, path, float(op.s)):
				target = 0.0; holding = true
			var rate := float(leg.acc) if target > float(op.v) else (5.0 if holding else float(leg.dec) * 1.6)
			op.v = move_toward(float(op.v), target, rate * dt)
			var step := float(op.v) if holding else maxf(float(op.v), 0.35)
			op.s = float(op.s) + step * dt
			finished = float(op.s) >= total - 0.05

		# положение и ориентация по пути
		var y0: float = op.home.y
		var pos: Vector3 = op.pos
		var yaw: float = op.yaw
		var pitch := 0.0
		var roll := 0.0
		if not leg.path.is_empty():
			var path: Dictionary = leg.path
			var at := minf(float(op.s), float(path.len))
			pos = _path_pos(path, at)
			var air := pos.y > y0 + 1.0
			var w := 25.0 if air else 2.5
			var tg := _path_pos(path, at + w) - _path_pos(path, at - w)
			if Vector2(tg.x, tg.z).length() > 0.05:
				var fwd := -tg if bool(leg.rev) else tg
				yaw = atan2(fwd.x, fwd.z) + PI   # нос модели смотрит вдоль -Z
			if air:
				pitch = clampf(atan2(tg.y, maxf(Vector2(tg.x, tg.z).length(), 0.1)), -0.07, 0.17) + (0.045 if state == "final_approach" else 0.0)
				var turn := wrapf(yaw - float(op.yaw), -PI, PI) / maxf(dt, 0.001)
				roll = clampf(atan(float(op.v) * turn / 9.81), -0.45, 0.45)
		op.pos = pos
		op.yaw = yaw

		if finished:
			if not op.orbit.is_empty():
				op.s = 0.0
				if not _player_blocks_runway(pl, float(op.len)) and (not bool(op.get("career_managed", false)) or bool(op.get("career_landing_clearance", false))):
					op.orbit = {}; op.leg = (int(op.leg) + 1) % legs.size()
			else:
				var next: Dictionary = legs[(int(op.leg) + 1) % legs.size()]
				if str(next.gate) == "line_up" and (_player_blocks_runway(pl, float(op.len)) or (bool(op.get("career_managed", false)) and not bool(op.get("career_departure_clearance", false)))):
					op.s = leg.path.len if not leg.path.is_empty() else 0.0
					op.v = 0.0; holding = true
				elif state == "departure_circuit" and (_player_blocks_runway(pl, float(op.len)) or (bool(op.get("career_managed", false)) and not bool(op.get("career_landing_clearance", false)))):
					op.orbit = _orbit_leg(y0); op.s = 0.0
				else:
					op.leg = (int(op.leg) + 1) % legs.size()
					op.s = 0.0; op.t = 0.0

		op.bot_state = "holding" if holding else state
		op.runway_position = pos
		n.set_meta("ai_state", op.bot_state)
		_ai_set_target(n, pos, yaw, pitch, roll)
		var gear_node: Node3D = n.get_meta("gear", null)
		if is_instance_valid(gear_node): gear_node.visible = pos.y - y0 < 35.0
		_bot_ground_crew(op, leg, dt)

# машины у гейта не исчезают мгновенно: отъезжают перед вылетом и подъезжают после прилёта
func _bot_ground_crew(op: Dictionary, leg: Dictionary, dt: float) -> void:
	var state: String = str(leg.state)
	var service_orders: Dictionary = op.get("career_service_orders", {})
	var now_seconds := Time.get_ticks_msec() / 1000.0
	var routine_serve: bool = state == "parked" and float(leg.wait) - float(op.t) > 16.0
	for item in op.vehicles:
		var v: Node3D = item.n
		if not is_instance_valid(v): continue
		var service_key := str(item.get("service", ""))
		var requested_until := float(service_orders.get(service_key, 0.0))
		var service_active := not service_key.is_empty() and now_seconds < requested_until
		var target := 1.0 if routine_serve or service_active else 0.0
		var p := float(item.p)
		if is_equal_approx(p, target): continue
		p = move_toward(p, target, dt * 5.0 / maxf(float(item.path.len), 1.0))
		item.p = p
		v.visible = p > 0.001
		_drive_path(v, item.path, p, dt)
	var tug: Node3D = op.tug
	if not is_instance_valid(tug): return
	var n: Node3D = op.n
	var nose_gap: float = float(n.get_meta("len", 38.0)) * 0.5 + 2.6
	if state == "pushback":
		# буксировщик держит переднюю стойку и смотрит на самолёт
		var fwd := Vector3(sin(float(op.yaw) + PI), 0.0, cos(float(op.yaw) + PI))
		var at: Vector3 = op.pos + fwd * nose_gap
		at.y = APRON_Y - 0.06
		tug.visible = true
		_place_vehicle(tug, at, -fwd, dt)
		var home: Vector3 = op.tug_home
		op.tug_path = _make_path([home, Vector3(home.x, home.y, float(op.taxi_z) + 14.0), Vector3(at.x, home.y, float(op.taxi_z) + 14.0), at], 8.0)
		op.tug_p = 1.0
	elif state != "parked" and float(op.tug_p) > 0.0 and not op.tug_path.is_empty():
		op.tug_p = move_toward(float(op.tug_p), 0.0, dt * 6.0 / maxf(float(op.tug_path.len), 1.0))
		_drive_path(tug, op.tug_path, float(op.tug_p), dt)

# Тени включены по умолчанию только на высоком качестве; выбор игрока в настройках важнее.
func shadows_wanted() -> bool:
	var gfx := ConfigFile.new(); gfx.load("user://gfx.cfg")
	return bool(gfx.get_value("gfx", "shadows_user", quality >= 2 and not OS.has_feature("arm32")))

func set_quality(q: int) -> void:
	quality = clampi(q, 0, 3)
	set_shadows(shadows_wanted())
	# На большом экране телефона считаем 3D в меньшем разрешении: это главная нагрузка на видеочип.
	var screen_h := maxf(float(DisplayServer.window_get_size().y), 1.0)
	var target_h: float = [620.0, 760.0, 1080.0, 4000.0][quality]
	get_viewport().scaling_3d_scale = clampf(target_h / screen_h, 0.55, 1.0)
	if ckp: ckp.set_quality(quality)
	for n in get_tree().get_nodes_in_group("traffic"): (n as Node3D).visible = q >= 2
	for d in get_tree().get_nodes_in_group("det"): (d as Node3D).visible = q >= 1
	for i in range(cloud_nodes.size()): cloud_nodes[i].visible = (q >= 1 or i == 0) and not (q >= 3 and i == 0)
	# Настройки подобраны по уровням: не тратим GPU на тяжёлые эффекты на средних телефонах.
	get_viewport().msaa_3d = Viewport.MSAA_4X if q >= 3 else (Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED)
	sun.directional_shadow_max_distance = 420.0 if q >= 3 else (280.0 if q >= 2 else 180.0)
	RenderingServer.directional_shadow_atlas_set_size(4096 if q >= 3 else (2048 if q >= 2 else 1024), true)
	for al in get_tree().get_nodes_in_group("airport_apron_lights"): (al as Light3D).visible = q >= 2 and light_k > 0.5
	# 60 кадров в секунду: выше телефон только греется и начинает сбрасывать частоты.
	Engine.max_fps = 60
	mat.set_shader_parameter("lite", 1.0 if q == 0 else 0.0)
	for cloud in clouds:
		cloud.set_shader_parameter("detail_octaves", 2 if q == 0 else (3 if q == 1 else 4))

var cloud_cover := 0.5
var _cloud_cover_ready := false
var uc: MultiMeshInstance3D
var uc_cell := Vector2i(1 << 30, 1 << 30)
var uc_anchor := Vector2.ZERO
const UC_S := 1500.0
const UC_R := 11
func _uc_hash(x: int, z: int, k: int) -> float:
	var h: int = (x * 73856093) ^ (z * 19349663) ^ (k * 83492791)
	h = ((h ^ (h >> 13)) & 0xffffffff) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0
func _uc_build() -> void:
	var gt := GradientTexture2D.new(); gt.width = 128; gt.height = 128; gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var gr := Gradient.new(); gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0]); gr.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)]); gt.gradient = gr
	var mt := StandardMaterial3D.new(); mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; mt.billboard_keep_scale = true
	mt.albedo_texture = gt; mt.cull_mode = BaseMaterial3D.CULL_DISABLED; mt.no_depth_test = false; mt.disable_receive_shadows = true
	mt.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; mt.distance_fade_min_distance = 120.0; mt.distance_fade_max_distance = 500.0
	var qm := QuadMesh.new(); qm.size = Vector2(1, 1); qm.material = mt
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = qm; mm.instance_count = 0
	uc = MultiMeshInstance3D.new(); uc.multimesh = mm; uc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	uc.custom_aabb = AABB(Vector3(-30000, -2000, -30000), Vector3(60000, 12000, 60000)); uc.extra_cull_margin = 50000.0
	add_child(uc)
func _uc_update(gx: float, gz: float) -> void:
	if uc == null: _uc_build()
	uc.visible = quality >= 3
	if quality < 3: return
	var cx := int(floor(gx / UC_S)); var cz := int(floor(gz / UC_S))
	if Vector2i(cx, cz) != uc_cell:
		uc_cell = Vector2i(cx, cz); uc_anchor = Vector2(cx * UC_S, cz * UC_S)
		var items: Array = []
		for ix in range(cx - UC_R, cx + UC_R + 1):
			for iz in range(cz - UC_R, cz + UC_R + 1):
				if _uc_hash(ix, iz, 1) > cloud_cover * 0.75: continue
				var base := 1500.0 + _uc_hash(ix, iz, 2) * 1400.0
				var px := ix * UC_S + _uc_hash(ix, iz, 3) * UC_S - uc_anchor.x
				var pz := iz * UC_S + _uc_hash(ix, iz, 4) * UC_S - uc_anchor.y
				var n := 5 + int(_uc_hash(ix, iz, 5) * 6)
				var tall := 300.0 + _uc_hash(ix, iz, 6) * 900.0
				for k in range(n):
					var f := float(k) / float(n)
					var jx := (_uc_hash(ix, iz, 10 + k) - 0.5) * 900.0; var jz := (_uc_hash(ix, iz, 30 + k) - 0.5) * 900.0
					var sz := (700.0 + _uc_hash(ix, iz, 50 + k) * 700.0) * (1.0 - f * 0.45)
					var shade := 0.82 + f * 0.18
					items.append([Vector3(px + jx, base + f * tall, pz + jz), sz, shade])
		var mm := uc.multimesh; mm.instance_count = items.size()
		for i in range(items.size()):
			var it: Array = items[i]
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(it[1])), it[0]))
			var sh: float = it[2]; mm.set_instance_color(i, Color(sh, sh, sh, 1.0))
	uc.position = Vector3(uc_anchor.x - gx, 0, uc_anchor.y - gz)

func _build_clouds():
	# Три независимых высотных слоя: кучевые, средние облака и тонкие перистые.
	# Один общий PlaneMesh и общий шейдер сохраняют умеренное число draw calls.
	var pm := PlaneMesh.new(); pm.size = Vector2(320000, 320000); pm.subdivide_width = 24; pm.subdivide_depth = 24
	var defs := [
		[1800.0, 0.50, 4300.0, 0.0, 1.0, 140000.0],
		[5200.0, 0.34, 8500.0, 0.22, 0.78, 150000.0],
		[9800.0, 0.24, 13800.0, 1.0, 0.46, 165000.0]
	]
	for d in defs:
		var m := ShaderMaterial.new(); m.shader = load("res://cloud.gdshader")
		m.set_shader_parameter("cover", d[1]); m.set_shader_parameter("scale", d[2])
		m.set_shader_parameter("wispy", d[3]); m.set_shader_parameter("density", d[4])
		m.set_shader_parameter("fade_range", d[5])
		m.set_shader_parameter("detail_octaves", 4 if float(d[3]) < 0.8 else 3)
		var mi := MeshInstance3D.new(); mi.mesh = pm; mi.material_override = m
		mi.set_meta("alt", d[0]); mi.custom_aabb = AABB(Vector3(-200000, -5000, -200000), Vector3(400000, 10000, 400000))
		mi.extra_cull_margin = 100000.0
		add_child(mi); clouds.append(m); cloud_nodes.append(mi)

func set_cities(arr: Array):
	cities = arr
	_proximity_refresh = true

func set_cloud_cover(c: float):
	var next := clampf(c, 0.05, 1.0)
	# Не отправляем одинаковые параметры в GPU каждый кадр.
	if _cloud_cover_ready and absf(next - cloud_cover) < 0.001: return
	_cloud_cover_ready = true
	cloud_cover = next
	if clouds.size() > 0: clouds[0].set_shader_parameter("cover", next)
	if clouds.size() > 1: clouds[1].set_shader_parameter("cover", clampf(next * 0.82, 0.05, 0.92))
	if clouds.size() > 2: clouds[2].set_shader_parameter("cover", clampf(0.12 + next * 0.52, 0.12, 0.72))

# ---------- самолёт ----------
func _mk(mesh: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh
	var sm := StandardMaterial3D.new(); sm.albedo_color = col; sm.roughness = 0.5; mi.material_override = sm
	mi.position = pos; mi.rotation_degrees = rot; return mi

# модели самолётов: amvlab/aircraft-models (CC BY 4.0), см. assets/planes/LICENSE-CC-BY-4.0.txt
const MODELS := {"ssj": "CRJ200", "crj2": "CRJ200", "e190": "A320", "e175": "CRJ200", "mc21": "A321", "t204": "TU204", "a320": "A320", "b738": "B737",
	"a223": "A320", "a321": "A321", "b763": "B767", "a333": "A330", "b789": "B787", "a359": "A350", "b77w": "B77W", "b748": "B748", "a388": "A388", "a3st": "A3ST"}
const AP := preload("res://airport_profiles.gd")
const AR := preload("res://airport_layout_data.gd")
const AM := preload("res://airport_marking_profiles.gd")
const Nav := preload("res://airport_nav.gd")
var _airport_osm_cache: Dictionary = {}
const MODEL_LEN := {"A320": 37.7, "B737": 37.9, "B787": 56.6, "A350": 67.4,
	"A321": 44.51, "TU204": 46.14, "CRJ200": 26.77, "A330": 63.69, "B767": 54.94, "B77W": 73.86, "B748": 76.3, "A388": 72.72, "A3ST": 56.16}
const REAL_SIZE := ["A321", "TU204", "CRJ200", "A330", "B767", "B77W", "B748", "A388", "A3ST"]

func _airport_osm_data(airport_id: String) -> Dictionary:
	if _airport_osm_cache.has(airport_id):
		return _airport_osm_cache[airport_id]
	var script_path := "res://airport_osm_layouts/%s.gd" % airport_id
	if not ResourceLoader.exists(script_path):
		_airport_osm_cache[airport_id] = {}
		return {}
	var data_script: GDScript = load(script_path) as GDScript
	if data_script == null:
		_airport_osm_cache[airport_id] = {}
		return {}
	var constants: Dictionary = data_script.get_script_constant_map()
	var payload: Variant = constants.get("DATA", {})
	if typeof(payload) != TYPE_DICTIONARY:
		_airport_osm_cache[airport_id] = {}
		return {}
	_airport_osm_cache[airport_id] = payload
	return payload

func _airport_osm_has(airport_id: String) -> bool:
	return not _airport_osm_data(airport_id).is_empty()


# Выбираем реальную OSM-стоянку рядом с точкой старта и ближайшую параллельную рулёжку.
# Если безопасной пары "стоянка — рулёжка" нет, оставляем штатную точку.
func departure_spawn_data() -> Dictionary:
	if airports.is_empty():
		return {}
	var airport: Dictionary = airports[0]
	var airport_id := str(airport.get("id", ""))
	var layout := _airport_osm_data(airport_id)
	var parking: Array = layout.get("parking", [])
	var paths: Array = layout.get("taxiways", []) + layout.get("taxilanes", [])
	if parking.is_empty() or paths.is_empty():
		return {}
	var runway_len := float(airport.get("len", 0.0))
	if runway_len < 900.0:
		return {}
	var gate_z := 305.0 if runway_len >= 3600.0 else 205.0
	var max_snap := minf(720.0, maxf(280.0, runway_len * 0.18))
	var origin_lat := float(airport.get("lat", 0.0))
	var origin_lon := float(airport.get("lon", 0.0))
	var airport_hd := float(airport.get("hd", 0.0))
	var candidates: Array[Dictionary] = []
	for side in [1.0, -1.0]:
		var target := Vector2(runway_len * 0.45, gate_z * float(side))
		for parking_row in parking:
			if parking_row.size() < 2:
				continue
			var coords: Array = parking_row[1]
			if coords.size() < 2:
				continue
			var center := Vector2.ZERO
			var valid_points := 0
			for coord in coords:
				if coord.size() < 2:
					continue
				center += _airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd)
				valid_points += 1
			if valid_points < 2:
				continue
			center /= float(valid_points)
			if center.x < runway_len * 0.12 or center.x > runway_len * 0.90:
				continue
			if absf(center.y) < 65.0 or signf(center.y) != float(side):
				continue
			var distance := center.distance_to(target)
			if distance <= max_snap:
				candidates.append({"point": center, "distance": distance, "side": float(side), "ref": str(parking_row[0])})
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	var chosen: Dictionary = {}
	var chosen_score := INF
	for candidate_index in range(mini(12, candidates.size())):
		var candidate: Dictionary = candidates[candidate_index]
		var stand: Vector2 = candidate["point"]
		var stand_side := float(candidate["side"])
		var best_taxi_z := stand_side * (135.0 if runway_len < 3600.0 else 225.0)
		var best_taxi_distance := INF
		var best_taxi_width := 28.0
		var best_taxi_ref := ""
		for path_row in paths:
			if path_row.size() < 4:
				continue
			var coords: Array = path_row[3]
			if coords.size() < 2:
				continue
			var points: Array[Vector2] = []
			for coord in coords:
				if coord.size() >= 2:
					points.append(_airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd))
			for point_index in range(points.size() - 1):
				var a: Vector2 = points[point_index]
				var b: Vector2 = points[point_index + 1]
				var segment := b - a
				if segment.length_squared() < 1.0:
					continue
				var direction := segment.normalized()
				if absf(direction.x) < 0.42:
					continue
				var along := clampf((stand - a).dot(segment) / segment.length_squared(), 0.0, 1.0)
				var projection := a + segment * along
				var lateral_delta := absf(projection.x - stand.x)
				var inward_delta := absf(stand.y) - absf(projection.y)
				if lateral_delta > 65.0 or inward_delta < 12.0 or inward_delta > 190.0:
					continue
				if projection.y * stand_side <= 0.0:
					continue
				var distance := stand.distance_to(projection) + lateral_delta * 0.35
				if distance < best_taxi_distance:
					best_taxi_distance = distance
					best_taxi_z = projection.y
					best_taxi_width = clampf(float(path_row[1]), 10.0, 65.0)
					best_taxi_ref = str(path_row[0])
		if best_taxi_distance <= 160.0:
			var score := float(candidate["distance"]) + best_taxi_distance * 0.24
			if score < chosen_score:
				chosen_score = score
				chosen = {
					"airport": airport_id,
					"x": stand.x,
					"z": stand.y,
					"side": stand_side,
					"taxi_z": best_taxi_z,
					"taxi_width": best_taxi_width,
					"stand_ref": str(candidate["ref"]),
					"taxiway_ref": best_taxi_ref,
					"stand_offset": float(candidate["distance"])
				}
	return chosen

const REAL_LEN := {"ssj": 29.94, "crj2": 26.77, "e190": 36.24, "e175": 31.68, "mc21": 42.2, "t204": 46.14, "a320": 37.57, "b738": 39.47, "a223": 38.67,
	"a321": 44.51, "b763": 54.94, "a333": 63.69, "b789": 62.81, "a359": 66.8, "b77w": 73.86, "b748": 76.25, "a388": 72.72, "a3st": 56.15}
static func model_len(m: String, seats: float, pid: String = "") -> float:
	if REAL_LEN.has(pid): return float(REAL_LEN[pid])
	if REAL_SIZE.has(m): return float(MODEL_LEN[m])
	var L := clampf(28.0 + seats * 0.075, 26.0, 62.0)
	if m == "B787" or m == "A350": L = maxf(L, float(MODEL_LEN[m]) * 0.95)
	return L
const MODEL_YAW := 90.0   # нос модели направлен по +X

var ultra_on := true
var liv_m := Vector4(0, 2, -20, 40)
var liv_fin := 4.0
var snow_fx: GPUParticles3D
var ground_mats: Array = []
var dust_fx: GPUParticles3D

func _particles(sh: String, n: int, life: float, sz: float, col: Color) -> GPUParticles3D:
	var g := GPUParticles3D.new(); g.amount = n; g.lifetime = life; g.preprocess = life; g.local_coords = false; g.emitting = false
	g.visibility_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 80, 120)); g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ShaderMaterial.new(); pm.shader = load(sh); g.process_material = pm
	var q := QuadMesh.new(); q.size = Vector2(sz, sz)
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m; g.draw_pass_1 = q
	g.position = Vector3(0, 6, -20); cam.add_child(g)
	return g

# ---------- ливреи: краска по областям самолёта (хвост, низ, полоса), цвета схем из присланных файлов ----------
# [название, корпус, низ, хвост, полоса, низ_окраски(в радиусах), центр_полосы, ширина_полосы, конус_хвоста, надпись, цвет_надписи]
const LIVERIES := {
	"": ["Стандартная"],
	"aeroflot": ["Аэрофлот", Color(0.84, 0.86, 0.9), Color(0.6, 0.64, 0.72), Color(0.04, 0.16, 0.39), Color(0.86, 0.31, 0.12), -0.4, 0.12, 0.07, 0.0, "АЭРОФЛОТ", Color(0.04, 0.16, 0.39), Color(0, 0, 0, 0)],
	"s7": ["S7 Airlines", Color(0.98, 0.98, 1.0), Color(0.98, 0.98, 1.0), Color(0.0, 0.61, 0.27), Color(0.0, 0.47, 0.22), -0.4, -0.12, 0.07, 1.0, "S7 Airlines", Color(0.0, 0.5, 0.24), Color(0, 0, 0, 0)],
	"pochta": ["Почта России", Color(0.98, 0.98, 1.0), Color(0.98, 0.98, 1.0), Color(0.0, 0.27, 0.55), Color(1.0, 0.78, 0.0), -0.4, -0.1, 0.09, 0.0, "ПОЧТА РОССИИ", Color(0.0, 0.27, 0.55), Color(0, 0, 0, 0)],
	"pochta_real": ["Почта России (синяя)", Color(0.06, 0.18, 0.43), Color(0.04, 0.12, 0.31), Color(0.04, 0.12, 0.31), Color(1.0, 0.75, 0.0), -0.45, -0.1, 0.1, 1.0, "ПОЧТА РОССИИ", Color(1.0, 0.8, 0.1), Color(0, 0, 0, 0)],
	"emirates": ["Emirates", Color(0.98, 0.98, 0.98), Color(0.98, 0.98, 0.98), Color(0.8, 0.05, 0.1), Color(0.85, 0.65, 0.2), -0.4, -0.1, 0.045, 1.0, "Emirates", Color(0.8, 0.05, 0.1), Color(0, 0, 0, 0)],
	"redwings": ["Red Wings", Color(0.97, 0.97, 0.98), Color(0.7, 0.72, 0.76), Color(0.75, 0.08, 0.12), Color(0.25, 0.27, 0.3), -0.35, -0.1, 0.06, 0.0, "RED WINGS", Color(0.75, 0.08, 0.12), Color(0, 0, 0, 0)],
	"rossiya": ["Россия", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.05, 0.2, 0.55), Color(0.8, 0.12, 0.15), -0.4, -0.08, 0.08, 0.0, "РОССИЯ", Color(0.05, 0.2, 0.55), Color(0, 0, 0, 0)],
	"delta": ["Delta", Color(0.97, 0.97, 0.98), Color(0.62, 0.65, 0.7), Color(0.0, 0.2, 0.45), Color(0.8, 0.1, 0.18), -0.4, -0.15, 0.05, 0.0, "DELTA", Color(0.8, 0.1, 0.18), Color(0, 0, 0, 0)],
	"united": ["United", Color(0.97, 0.97, 0.98), Color(0.62, 0.66, 0.74), Color(0.0, 0.14, 0.4), Color(0.0, 0.14, 0.4), -0.4, -0.2, 0.0, 0.0, "UNITED", Color(0.0, 0.14, 0.4), Color(0, 0, 0, 0)],
	"ryanair": ["Ryanair", Color(0.97, 0.97, 0.98), Color(0.97, 0.97, 0.98), Color(0.03, 0.2, 0.55), Color(1.0, 0.82, 0.0), -0.4, -0.12, 0.08, 0.0, "RYANAIR", Color(0.03, 0.2, 0.55), Color(0, 0, 0, 0)],
	"swiss": ["Swiss", Color(0.98, 0.98, 0.98), Color(0.98, 0.98, 0.98), Color(0.8, 0.05, 0.08), Color(0.8, 0.05, 0.08), -0.4, 0.0, 0.0, 1.0, "SWISS", Color(0.8, 0.05, 0.08), Color(0, 0, 0, 0)],
	"turkish": ["Turkish Airlines", Color(0.97, 0.97, 0.98), Color(0.8, 0.82, 0.85), Color(0.78, 0.06, 0.1), Color(0.55, 0.57, 0.6), -0.4, -0.14, 0.04, 1.0, "TURKISH AIRLINES", Color(0.35, 0.37, 0.4), Color(0, 0, 0, 0)],
	"amazon": ["Amazon Prime Air", Color(0.97, 0.97, 0.98), Color(0.97, 0.97, 0.98), Color(0.05, 0.2, 0.4), Color(0.0, 0.6, 0.9), -0.4, -0.1, 0.07, 0.0, "prime air", Color(0.0, 0.45, 0.8), Color(0, 0, 0, 0)],
	"airfrance": ["Air France", Color(0.97, 0.97, 0.98), Color(0.97, 0.97, 0.98), Color(0.0, 0.15, 0.45), Color(0.8, 0.1, 0.15), -0.4, -0.1, 0.04, 0.0, "AIR FRANCE", Color(0.0, 0.15, 0.45), Color(0, 0, 0, 0)],
	"singapore": ["Singapore Airlines", Color(0.9, 0.91, 0.95), Color(0.78, 0.8, 0.86), Color(0.0, 0.1, 0.35), Color(0.85, 0.65, 0.25), -0.4, -0.08, 0.05, 0.0, "SINGAPORE AIRLINES", Color(0.0, 0.1, 0.35), Color(0.85, 0.65, 0.25)],
	"qatar": ["Qatar Airways", Color(0.9, 0.9, 0.92), Color(0.72, 0.73, 0.77), Color(0.36, 0.04, 0.2), Color(0.36, 0.04, 0.2), -0.4, -0.1, 0.05, 1.0, "QATAR AIRWAYS", Color(0.36, 0.04, 0.2), Color(0, 0, 0, 0)],
	"lufthansa": ["Lufthansa", Color(0.97, 0.97, 0.98), Color(0.97, 0.97, 0.98), Color(0.03, 0.08, 0.3), Color(0.03, 0.08, 0.3), -0.4, -0.1, 0.0, 0.0, "Lufthansa", Color(0.03, 0.08, 0.3), Color(1.0, 0.78, 0.0)],
	"ba": ["British Airways", Color(0.97, 0.97, 0.98), Color(0.97, 0.97, 0.98), Color(0.0, 0.12, 0.35), Color(0.8, 0.1, 0.15), -0.4, -0.12, 0.05, 0.0, "BRITISH AIRWAYS", Color(0.0, 0.12, 0.35), Color(0, 0, 0, 0)],
	"beluga": ["Airbus Beluga", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.05, 0.3, 0.7), Color(0.1, 0.4, 0.8), -0.4, -0.05, 0.08, 0.0, "AIRBUS BELUGA", Color(0.05, 0.3, 0.7), Color(0, 0, 0, 0)],
	"pobeda": ["Победа", Color(0.97, 0.97, 1.0), Color(0.04, 0.08, 0.22), Color(0.04, 0.08, 0.22), Color(0.85, 0.1, 0.15), -0.05, -0.02, 0.03, 0.0, "ПОБЕДА", Color(0.04, 0.08, 0.22), Color(0, 0, 0, 0)],
	"ural": ["Уральские авиалинии", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.45, 0.1, 0.35), Color(0.8, 0.1, 0.15), -0.4, -0.1, 0.06, 0.0, "УРАЛЬСКИЕ АВИАЛИНИИ", Color(0.45, 0.1, 0.35), Color(0, 0, 0, 0)],
	"utair": ["ЮТэйр", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.45, 0.75), Color(0.5, 0.75, 0.2), -0.4, -0.1, 0.06, 0.0, "UTair", Color(0.0, 0.45, 0.75), Color(0, 0, 0, 0)],
	"azur": ["AZUR air", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.3, 0.7), Color(0.95, 0.5, 0.1), -0.4, -0.1, 0.06, 1.0, "AZUR air", Color(0.0, 0.3, 0.7), Color(0, 0, 0, 0)],
	"nordwind": ["Nordwind", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.1, 0.15, 0.35), Color(0.85, 0.15, 0.1), -0.4, -0.1, 0.05, 0.0, "NORDWIND", Color(0.1, 0.15, 0.35), Color(0, 0, 0, 0)],
	"yamal": ["Ямал", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.1, 0.35, 0.65), Color(0.85, 0.1, 0.15), -0.4, -0.1, 0.05, 0.0, "ЯМАЛ", Color(0.1, 0.35, 0.65), Color(0, 0, 0, 0)],
	"flydubai": ["flydubai", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.9, 0.25, 0.1), Color(0.1, 0.1, 0.15), -0.4, -0.1, 0.05, 1.0, "flydubai", Color(0.9, 0.25, 0.1), Color(0, 0, 0, 0)],
	"etihad": ["Etihad", Color(0.96, 0.95, 0.92), Color(0.88, 0.85, 0.8), Color(0.7, 0.58, 0.4), Color(0.55, 0.45, 0.3), -0.4, -0.1, 0.04, 1.0, "ETIHAD", Color(0.55, 0.45, 0.3), Color(0, 0, 0, 0)],
	"fedex": ["FedEx", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.4, 0.1, 0.55), Color(1.0, 0.4, 0.0), -0.4, -0.05, 0.07, 0.0, "FedEx", Color(0.4, 0.1, 0.55), Color(0, 0, 0, 0)],
	"dhl": ["DHL", Color(1.0, 0.8, 0.0), Color(1.0, 0.8, 0.0), Color(0.85, 0.05, 0.1), Color(0.85, 0.05, 0.1), -0.4, -0.05, 0.06, 0.0, "DHL", Color(0.85, 0.05, 0.1), Color(0, 0, 0, 0)],
	"ups": ["UPS", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.3, 0.17, 0.08), Color(0.3, 0.17, 0.08), -0.4, -0.12, 0.05, 0.0, "UPS", Color(0.3, 0.17, 0.08), Color(0, 0, 0, 0)],
	"airchina": ["Air China", Color(0.97, 0.97, 1.0), Color(0.78, 0.8, 0.84), Color(0.8, 0.05, 0.1), Color(0.8, 0.05, 0.1), -0.4, -0.1, 0.04, 0.0, "AIR CHINA", Color(0.8, 0.05, 0.1), Color(0, 0, 0, 0)],
	"csn": ["China Southern", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.25, 0.6), Color(0.8, 0.1, 0.15), -0.4, -0.1, 0.04, 0.0, "CHINA SOUTHERN", Color(0.0, 0.25, 0.6), Color(0, 0, 0, 0)],
	"cathay": ["Cathay Pacific", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.38, 0.35), Color(0.0, 0.38, 0.35), -0.4, -0.1, 0.04, 0.0, "CATHAY PACIFIC", Color(0.0, 0.38, 0.35), Color(0, 0, 0, 0)],
	"jal": ["Japan Airlines", Color(0.97, 0.97, 1.0), Color(0.78, 0.8, 0.84), Color(0.8, 0.05, 0.12), Color(0.8, 0.05, 0.12), -0.4, -0.1, 0.03, 0.0, "JAPAN AIRLINES", Color(0.3, 0.3, 0.33), Color(0, 0, 0, 0)],
	"ana": ["ANA", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.2, 0.55), Color(0.0, 0.45, 0.75), -0.4, -0.1, 0.05, 0.0, "ANA", Color(0.0, 0.2, 0.55), Color(0, 0, 0, 0)],
	"korean": ["Korean Air", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.45, 0.62, 0.78), Color(0.0, 0.45, 0.7), -0.4, -0.1, 0.05, 0.0, "KOREAN AIR", Color(0.0, 0.4, 0.65), Color(0, 0, 0, 0)],
	"qantas": ["Qantas", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.85, 0.05, 0.1), Color(0.85, 0.05, 0.1), -0.4, -0.1, 0.03, 0.0, "QANTAS", Color(0.85, 0.05, 0.1), Color(0, 0, 0, 0)],
	"virgin": ["Virgin Atlantic", Color(0.97, 0.97, 1.0), Color(0.75, 0.05, 0.12), Color(0.75, 0.05, 0.12), Color(0.75, 0.05, 0.12), -0.1, -0.1, 0.0, 1.0, "Virgin Atlantic", Color(0.75, 0.05, 0.12), Color(0, 0, 0, 0)],
	"easyjet": ["easyJet", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(1.0, 0.4, 0.0), Color(1.0, 0.4, 0.0), -0.4, -0.1, 0.05, 1.0, "easyJet", Color(1.0, 0.4, 0.0), Color(0, 0, 0, 0)],
	"southwest": ["Southwest", Color(0.15, 0.25, 0.6), Color(0.15, 0.25, 0.6), Color(0.15, 0.25, 0.6), Color(0.8, 0.1, 0.1), -0.4, 0.0, 0.07, 0.0, "Southwest", Color(0.97, 0.97, 1.0), Color(0, 0, 0, 0)],
	"finnair": ["Finnair", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.2, 0.5), Color(0.0, 0.2, 0.5), -0.4, -0.1, 0.03, 0.0, "FINNAIR", Color(0.0, 0.2, 0.5), Color(0, 0, 0, 0)],
	"latam": ["LATAM", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.75, 0.05, 0.2), Color(0.75, 0.05, 0.2), -0.4, -0.1, 0.04, 0.0, "LATAM", Color(0.75, 0.05, 0.2), Color(0, 0, 0, 0)],
	"aeromexico": ["Aeromexico", Color(0.85, 0.87, 0.9), Color(0.75, 0.77, 0.82), Color(0.0, 0.1, 0.35), Color(0.0, 0.1, 0.35), -0.4, -0.1, 0.04, 0.0, "AEROMEXICO", Color(0.0, 0.1, 0.35), Color(0, 0, 0, 0)],
	"boeing": ["Boeing", Color(0.97, 0.97, 1.0), Color(0.97, 0.97, 1.0), Color(0.0, 0.23, 0.55), Color(0.2, 0.5, 0.8), -0.4, -0.1, 0.06, 0.0, "BOEING", Color(0.0, 0.23, 0.55), Color(0, 0, 0, 0)],
	"aurora": ["Aurora", Color(0.92, 0.98, 1.0), Color(0.04, 0.13, 0.25), Color(0.0, 0.55, 0.62), Color(0.35, 0.95, 0.78), -0.38, 0.04, 0.12, 1.0, "AURORA", Color(0.0, 0.22, 0.3), Color(0, 0, 0, 0)],
	"ocean": ["Oceanic", Color(0.86, 0.94, 1.0), Color(0.03, 0.12, 0.24), Color(0.02, 0.22, 0.45), Color(0.0, 0.72, 0.9), -0.4, 0.12, 0.16, 0.0, "OCEANIC", Color(0.02, 0.2, 0.4), Color(0, 0, 0, 0)],
	"sunrise": ["Sunrise", Color(1.0, 0.93, 0.78), Color(0.4, 0.08, 0.02), Color(0.95, 0.28, 0.02), Color(1.0, 0.72, 0.0), -0.34, -0.1, 0.18, 1.0, "SUNRISE", Color(0.55, 0.12, 0.0), Color(0, 0, 0, 0)],
	"midnight": ["Midnight", Color(0.12, 0.16, 0.25), Color(0.03, 0.05, 0.12), Color(0.02, 0.04, 0.1), Color(0.0, 0.72, 0.9), -0.42, -0.1, 0.14, 1.0, "MIDNIGHT", Color(0.3, 0.9, 1.0), Color(0, 0, 0, 0)],
	"arctic": ["Arctic", Color(0.78, 0.91, 0.98), Color(0.48, 0.68, 0.82), Color(0.0, 0.35, 0.6), Color(0.2, 0.75, 0.85), -0.4, 0.12, 0.12, 0.0, "ARCTIC", Color(0.0, 0.25, 0.45), Color(0, 0, 0, 0)],
}
const PLANE_LIVS := {"ssj": ["aeroflot", "yamal", "redwings", "rossiya", ""], "crj2": ["delta", "united", "ups", "dhl", ""], "e190": ["", "lufthansa", "ba", "airfrance", "finnair"], "e175": ["united", "delta", "aeromexico", "airfrance", "finnair", ""], "mc21": ["rossiya", "aeroflot", "pobeda", "utair", ""], "t204": ["redwings", "pochta", "pochta_real", "rossiya", ""], "a320": ["s7", "aeroflot", "ural", "azur", "nordwind", "easyjet", "airfrance", "lufthansa", "finnair", "ba", "virgin", ""], "b738": ["ryanair", "pobeda", "utair", "nordwind", "southwest", "united", "delta", "qantas", "aeroflot", ""], "a223": ["swiss", "delta", "airfrance", "korean", ""], "a321": ["turkish", "aeroflot", "s7", "ural", "airfrance", "azur", "pochta", "pochta_real", ""], "b763": ["amazon", "fedex", "ups", "dhl", "delta", "ana", "jal", ""], "a333": ["airfrance", "turkish", "qatar", "csn", "cathay", "etihad", "flydubai", ""], "b789": ["singapore", "ana", "jal", "united", "ba", "etihad", "qatar", "korean", "aeromexico", ""], "a359": ["qatar", "finnair", "singapore", "cathay", "airfrance", "lufthansa", "delta", "latam", "virgin", ""], "b77w": ["ba", "emirates", "airfrance", "qatar", "cathay", "airchina", "jal", "ana", "aeroflot", "flydubai", ""], "b748": ["lufthansa", "airchina", "korean", "ups", "dhl", "fedex", ""], "a388": ["emirates", "qatar", "singapore", "ba", "lufthansa", "airfrance", "qantas", "korean", "etihad", ""], "a3st": ["beluga", "boeing", ""]}
# ливрея по умолчанию для каждого самолёта (по реальным эксплуатантам типа)
const DEF_LIV := {"ssj": "aeroflot", "crj2": "delta", "e190": "", "e175": "united", "mc21": "rossiya", "t204": "redwings", "a320": "s7", "b738": "ryanair", "a223": "swiss",
	"a321": "turkish", "b763": "amazon", "a333": "airfrance", "b789": "singapore", "a359": "qatar", "b77w": "ba", "b748": "lufthansa", "a388": "emirates", "a3st": "beluga"}
const PARK_LIV := ["aeroflot", "s7", "turkish", "emirates", "ryanair", "lufthansa", "qatar", "delta", "united", "airfrance", "singapore", "ba", "redwings"]
var _park_i := 0
static func liv_get(pid: String) -> String:
	var cf := ConfigFile.new()
	if cf.load("user://livery.cfg") != OK or not cf.has_section_key("liv", pid): return str(DEF_LIV.get(pid, ""))
	var v := str(cf.get_value("liv", pid, ""))
	if v == "std": return ""
	return v if LIVERIES.has(v) else str(DEF_LIV.get(pid, ""))
static func liv_cycle(pid: String) -> String:
	var cur := liv_get(pid); var lst: Array = (PLANE_LIVS.get(pid, [""]) as Array).duplicate()
	for extra in ["aurora", "ocean", "sunrise", "midnight", "arctic"]:
		if not lst.has(extra): lst.append(extra)
	var at := lst.find(cur)
	var nx: String = lst[(maxi(at, 0) + 1) % lst.size()]
	var cf := ConfigFile.new(); cf.load("user://livery.cfg"); cf.set_value("liv", pid, "std" if nx == "" else nx); cf.save("user://livery.cfg")
	return nx

static func _liv_pattern(liv: String) -> int:
	match liv:
		"amazon", "fedex", "dhl", "ups", "pochta", "pochta_real": return 3
		"qatar", "emirates", "singapore", "etihad", "flydubai", "virgin", "turkish", "cathay", "qantas", "aurora": return 1
		"s7", "delta", "united", "lufthansa", "ba", "airfrance", "finnair", "swiss", "ana", "jal", "korean", "ocean", "arctic": return 2
		"pobeda", "southwest", "redwings", "rossiya", "aeroflot", "ural", "utair", "azur", "nordwind", "yamal", "sunrise", "midnight": return 4
		_: return 1

# габариты фюзеляжа в системе самолёта: y оси, радиус, z носа, длина
static func _rel_xf(nd: Node3D, top: Node) -> Transform3D:
	var t := nd.transform; var par := nd.get_parent()
	while par != top and par != null:
		t = (par as Node3D).transform * t; par = par.get_parent()
	return t

func _liv_metrics(inst: Node3D) -> Vector4:
	var top := inst.get_parent()
	var vs := PackedVector3Array()
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh:
			var t: Transform3D = _rel_xf(nd as MeshInstance3D, top)
			var mesh: Mesh = (nd as MeshInstance3D).mesh
			for si in range(mesh.get_surface_count()):
				var va: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				var i := 0
				while i < va.size():
					vs.append(t * va[i]); i += 1
	var z0 := 1e9; var z1 := -1e9
	for v in vs: z0 = minf(z0, v.z); z1 = maxf(z1, v.z)
	var L := z1 - z0
	var ylo := 1e9; var yhi := -1e9
	for v in vs:
		if absf(v.x) < 0.9 and v.z > z0 + 0.3 * L and v.z < z0 + 0.7 * L:
			ylo = minf(ylo, v.y); yhi = maxf(yhi, v.y)
	if yhi < ylo: ylo = 0.0; yhi = 4.0
	liv_fin = (yhi + ylo) * 0.5 + (yhi - ylo)
	var ft := -1e9
	for v in vs:
		if v.z > z0 + 0.8 * L and absf(v.x) < 0.6: ft = maxf(ft, v.y)
	if ft > liv_fin * 0.5: liv_fin = ft
	return Vector4((ylo + yhi) * 0.5, (yhi - ylo) * 0.5, z0, L)

# надпись названия авиакомпании на бортах
func _liv_text(par: Node3D, lmv: Vector4, liv: String) -> void:
	if not LIVERIES.has(liv) or liv == "": return
	var d: Array = LIVERIES[liv]
	for sd in [-1.0, 1.0]:
		var lb := Label3D.new(); lb.text = str(d[9]); lb.modulate = d[10]; lb.font_size = 96; lb.outline_size = 0
		lb.pixel_size = lmv.y * 0.30 / 96.0; lb.shaded = true; lb.double_sided = false
		lb.position = Vector3(sd * (lmv.y + 0.03), lmv.x + lmv.y * 0.32, lmv.z + lmv.w * 0.36)
		lb.rotation_degrees = Vector3(0, 90.0 * sd, 0)
		par.add_child(lb)

var _wt: ImageTexture
func _white_tex() -> ImageTexture:
	if _wt == null:
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8); im.fill(Color.WHITE); _wt = ImageTexture.create_from_image(im)
	return _wt

func _polish_plane(root: Node, liv := "") -> void:
	var lmv := Vector4(0, 2, -20, 40)
	var ld: Array = LIVERIES.get(liv, [""]) if liv != "" else []
	if liv != "" and root is Node3D and root.get_parent() is Node3D: lmv = _liv_metrics(root as Node3D)
	else: ld = []
	liv_m = lmv
	if _user_args.has("--livdbg"): print("LIVDBG ", lmv, " parent ", root.get_parent().name)
	# металлический лак обшивки, блестящее остекление
	var stk: Array = [root]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if not (nd is MeshInstance3D): continue
		var mi := nd as MeshInstance3D
		var surface_count := mi.mesh.get_surface_count() if mi.mesh != null else 0
		for i in range(surface_count):
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null: continue
			var mt := src.duplicate() as StandardMaterial3D
			var node_path := str(mi.get_path()).to_lower()
			var nm := (mt.resource_name + " " + String(mi.name) + " " + node_path).to_lower()
			var glassy := mt.albedo_color.a < 0.95 or nm.contains("glass") or nm.contains("window") or nm.contains("wind")
			var engine_part := nm.contains("engine") or nm.contains("nacelle") or nm.contains("fan") or nm.contains("turbine") or nm.contains("intake") or nm.contains("exhaust")
			if glassy:
				mt.metallic = 0.0; mt.roughness = 0.04; mt.metallic_specular = 1.0
			elif engine_part:
				# Отдельные детали двигателя получают более тёмный термостойкий металл.
				# Не добавляем геометрию поверх GLB: это исключает двойные воздухозаборники.
				mt.metallic = 0.62; mt.roughness = 0.42; mt.metallic_specular = 0.85
				mt.clearcoat = 0.18; mt.clearcoat_roughness = 0.3
			else:
				mt.metallic = 0.28; mt.roughness = 0.34; mt.metallic_specular = 0.7
				if mt.albedo_texture != null or not ld.is_empty():
					var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/plane_skin.gdshader")
					if mt.albedo_texture != null:
						sm.set_shader_parameter("livery_tex", mt.albedo_texture)
					else:
						sm.set_shader_parameter("livery_tex", _white_tex())
					sm.set_shader_parameter("base_col", Vector3(mt.albedo_color.r, mt.albedo_color.g, mt.albedo_color.b))
					# Ливрея работает на любом качестве; мелкие эффекты упрощены для мобильных устройств.
					sm.set_shader_parameter("seam_amount", 0.55 if ultra_on else 0.14)
					sm.set_shader_parameter("dirt_amount", 0.6 if ultra_on else 0.16)
					var bb := mi.get_aabb(); var sz := bb.size
					var axv := Vector3(1, 0, 0) if (sz.x >= sz.y and sz.x >= sz.z) else (Vector3(0, 0, 1) if sz.z >= sz.y else Vector3(0, 1, 0))
					sm.set_shader_parameter("bmin", bb.position); sm.set_shader_parameter("bsize", sz); sm.set_shader_parameter("ax", axv)
					sm.set_shader_parameter("mpu", (root as Node3D).scale.x)
					if not ld.is_empty():
						# Сохраняем тёмные окна, но перекрываем старые цветные логотипы и полосы модели.
						sm.set_shader_parameter("liv_on", 1.0)
						sm.set_shader_parameter("pattern_mode", _liv_pattern(liv))
						sm.set_shader_parameter("m2p", Projection(_rel_xf(mi, root.get_parent())))
						sm.set_shader_parameter("fin_top", liv_fin)
						sm.set_shader_parameter("c_logo", Vector4(ld[11].r, ld[11].g, ld[11].b, ld[11].a))
						sm.set_shader_parameter("lm", lmv)
						sm.set_shader_parameter("c_body", Vector3(ld[1].r, ld[1].g, ld[1].b)); sm.set_shader_parameter("c_belly", Vector3(ld[2].r, ld[2].g, ld[2].b))
						sm.set_shader_parameter("c_tail", Vector3(ld[3].r, ld[3].g, ld[3].b)); sm.set_shader_parameter("c_stripe", Vector3(ld[4].r, ld[4].g, ld[4].b))
						sm.set_shader_parameter("lv", Vector4(ld[5], ld[6], ld[7], ld[8]))
					mi.set_surface_override_material(i, sm); continue
			mi.set_surface_override_material(i, mt)

# Небольшие внешние детали планера, которых часто не хватает в упрощённых GLB.
# Все размеры привязаны к фактической геометрии модели, поэтому подходят разным типам.
func _build_airframe_details(inst: Node3D, L: float) -> void:
	var vs := _plane_verts(inst)
	if vs.size() < 100: return
	var half_span := 0.0
	var z0 := 1e9
	var z1 := -1e9
	var top_y := -1e9
	for v in vs:
		half_span = maxf(half_span, absf(v.x))
		z0 = minf(z0, v.z)
		z1 = maxf(z1, v.z)
	# Сначала определяем полные границы модели, затем измеряем верх фюзеляжа.
	# Это не зависит от порядка, в котором GLB хранит вершины мешей.
	var center_band: float = maxf(0.8, L * 0.018)
	for v in vs:
		if absf(v.x) < center_band and v.z > z0 + L * 0.34 and v.z < z0 + L * 0.72:
			top_y = maxf(top_y, v.y)
	if z1 <= z0 or top_y < -1e8: return
	var span_k := clampf(L / 40.0, 0.65, 1.8)
	var dark := Color(0.16, 0.18, 0.21)
	var metal := Color(0.58, 0.61, 0.65)
	# Радиоантенны и обтекатели на верхней линии фюзеляжа.
	for p in [0.43, 0.57, 0.72]:
		var zz := lerpf(z0, z1, p)
		var h := 0.16 * span_k
		_cyl(plane, 0.045 * span_k, h, dark, Vector3(0, top_y + h * 0.5, zz))
		var cap := SphereMesh.new()
		cap.radius = 0.055 * span_k
		cap.height = 0.09 * span_k
		var dome := MeshInstance3D.new()
		dome.mesh = cap
		dome.material_override = _m(metal)
		dome.position = Vector3(0, top_y + h, zz)
		plane.add_child(dome)
	# Два датчика воздушных параметров на боках передней части фюзеляжа.
	# Нос находится у минимального Z: привязываем их к реальному сечению GLB,
	# а не к хвостовому конусу.
	var nose_section_z: float = z0 + L * 0.14
	var nose_band: float = maxf(0.22, L * 0.025)
	var nose_x_radius: float = 0.0
	var nose_y_min: float = 1e9
	var nose_y_max: float = -1e9
	var nose_hits: int = 0
	for v in vs:
		if absf(v.z - nose_section_z) > nose_band or absf(v.x) > L * 0.07:
			continue
		nose_x_radius = maxf(nose_x_radius, absf(v.x))
		nose_y_min = minf(nose_y_min, v.y)
		nose_y_max = maxf(nose_y_max, v.y)
		nose_hits += 1
	if nose_hits >= 4 and nose_x_radius > 0.25:
		var nose_y: float = (nose_y_min + nose_y_max) * 0.5
		var probe_len: float = 0.42 * span_k
		for side in [-1.0, 1.0]:
			_cyl(plane, 0.025 * span_k, probe_len, metal,
				Vector3(float(side) * (nose_x_radius + probe_len * 0.22), nose_y, nose_section_z),
				Vector3(0, 0, 90))
	# Тонкие разрядники на задней кромке крыла.
	for side in [-1.0, 1.0]:
		for fraction in [0.48, 0.72, 0.9]:
			var xx: float = side * half_span * fraction
			var edge := Vector3.ZERO
			var found := false
			for v in vs:
				if signf(v.x) == side and absf(absf(v.x) - absf(xx)) < half_span * 0.045 and v.z < z0 + L * 0.72 and v.z > z0 + L * 0.22:
					if not found or v.z < edge.z:
						edge = v
						found = true
			if found:
				_cyl(plane, 0.012 * span_k, 0.34 * span_k, metal,
					Vector3(edge.x, edge.y, edge.z - 0.12 * span_k),
					Vector3(90, 0, 0))

# Визуальные детали лицевой части двигателя: кольцо воздухозаборника,
# тёмный канал, направляющие лопатки и обтекатель вентилятора.
# Геометрия ставится только если в GLB найдены вершины гондолы в ожидаемой зоне.
var _engine_ring_mesh: ArrayMesh
var _engine_rim_mat: StandardMaterial3D
var _engine_dark_mat: StandardMaterial3D
var _engine_blade_mat: StandardMaterial3D
var engine_fans: Array[Dictionary] = []

func _make_engine_ring_mesh() -> ArrayMesh:
	if _engine_ring_mesh != null:
		return _engine_ring_mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var sectors := 32
	for i in range(sectors):
		var a0: float = TAU * float(i) / float(sectors)
		var a1: float = TAU * float(i + 1) / float(sectors)
		var p0 := Vector3(cos(a0) * 0.86, sin(a0) * 0.86, 0.0)
		var p1 := Vector3(cos(a0), sin(a0), 0.0)
		var p2 := Vector3(cos(a1), sin(a1), 0.0)
		var p3 := Vector3(cos(a1) * 0.86, sin(a1) * 0.86, 0.0)
		verts.append_array(PackedVector3Array([p0, p1, p2, p0, p2, p3]))
		for j in 6:
			norms.append(Vector3(0, 0, 1))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	_engine_ring_mesh = ArrayMesh.new()
	_engine_ring_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _engine_ring_mesh

func _build_engine_intakes(inst: Node3D, L: float) -> void:
	engine_fans.clear()
	var model: String = str(MODELS.get(plane_id, ""))
	if model == "A3ST":
		return
	var vs := _plane_verts(inst)
	if vs.size() < 100:
		return
	if _engine_rim_mat == null:
		_engine_rim_mat = StandardMaterial3D.new()
		_engine_rim_mat.albedo_color = Color(0.62, 0.66, 0.70)
		_engine_rim_mat.metallic = 0.72
		_engine_rim_mat.roughness = 0.28
		_engine_dark_mat = StandardMaterial3D.new()
		_engine_dark_mat.albedo_color = Color(0.012, 0.018, 0.026)
		_engine_dark_mat.roughness = 0.9
		_engine_blade_mat = StandardMaterial3D.new()
		_engine_blade_mat.albedo_color = Color(0.43, 0.48, 0.54)
		_engine_blade_mat.metallic = 0.78
		_engine_blade_mat.roughness = 0.3
	var stations: Array = []
	if model == "A388" or model == "B748":
		for side in [-1.0, 1.0]:
			stations.append(float(side) * L * 0.105)
			stations.append(float(side) * L * 0.215)
	else:
		for side in [-1.0, 1.0]:
			stations.append(float(side) * L * 0.125)
	var search_radius: float = clampf(L * (0.027 if stations.size() == 4 else 0.036), 0.95, 2.0)
	var target_y: float = -L * 0.035
	var slice_width: float = clampf(L * 0.01, 0.35, 0.8)
	for x_center_value in stations:
		var expected_x: float = float(x_center_value)
		# Находим саму гондолу по поперечным сечениям GLB. У крыла сечение
		# заметно тоньше, поэтому выбираем самый широкий участок двигателя.
		var slices: Array = []
		var best_area: float = 0.0
		var z_scan: float = -L * 0.18
		while z_scan < L * 0.18:
			var x_min := 1e9
			var x_max := -1e9
			var y_min := 1e9
			var y_max := -1e9
			var hits := 0
			for v in vs:
				if absf(v.x - expected_x) > search_radius * 1.45:
					continue
				if absf(v.y - target_y) > search_radius * 1.3:
					continue
				if v.z < z_scan or v.z >= z_scan + slice_width:
					continue
				x_min = minf(x_min, v.x)
				x_max = maxf(x_max, v.x)
				y_min = minf(y_min, v.y)
				y_max = maxf(y_max, v.y)
				hits += 1
			if hits >= 8:
				var area: float = (x_max - x_min) * (y_max - y_min)
				slices.append({"z": z_scan + slice_width * 0.5, "area": area, "hits": hits,
					"x0": x_min, "x1": x_max, "y0": y_min, "y1": y_max})
				best_area = maxf(best_area, area)
			z_scan += slice_width
		if best_area < 0.5:
			continue
		var chosen: Dictionary = {}
		var chosen_z := -1e9
		for section in slices:
			var slice: Dictionary = section
			if float(slice.area) < best_area * 0.42 or int(slice.hits) < 8:
				continue
			if float(slice.z) > chosen_z:
				chosen = slice
				chosen_z = float(slice.z)
		if chosen.is_empty():
			continue
		var x_center: float = (float(chosen.x0) + float(chosen.x1)) * 0.5
		var y_center: float = (float(chosen.y0) + float(chosen.y1)) * 0.5
		var radius: float = clampf(minf(float(chosen.x1) - float(chosen.x0),
			float(chosen.y1) - float(chosen.y0)) * 0.54, 0.72, search_radius * 1.2)
		var face_z: float = chosen_z + slice_width * 0.5 - 0.025
		var dark := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = radius * 0.86
		disc.bottom_radius = radius * 0.86
		disc.height = 0.055
		dark.mesh = disc
		dark.material_override = _engine_dark_mat
		dark.rotation_degrees = Vector3(90, 0, 0)
		dark.position = Vector3(x_center, y_center, face_z - 0.045)
		dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane.add_child(dark)
		var ring := MeshInstance3D.new()
		ring.mesh = _make_engine_ring_mesh()
		ring.material_override = _engine_rim_mat
		ring.scale = Vector3(radius, radius, 1.0)
		ring.position = Vector3(x_center, y_center, face_z + 0.012)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane.add_child(ring)
		var fan_root := Node3D.new()
		fan_root.name = "EngineFanRotor_%d" % engine_fans.size()
		fan_root.position = Vector3(x_center, y_center, face_z + 0.004)
		plane.add_child(fan_root)
		for blade_i in range(10):
			var angle: float = TAU * float(blade_i) / 10.0
			var blade := MeshInstance3D.new()
			var blade_mesh := BoxMesh.new()
			blade_mesh.size = Vector3(radius * 0.52, maxf(0.045, radius * 0.045), 0.035)
			blade.mesh = blade_mesh
			blade.material_override = _engine_blade_mat
			blade.position = Vector3(
				cos(angle) * radius * 0.43,
				sin(angle) * radius * 0.43,
				0.0
			)
			blade.rotation.z = angle + deg_to_rad(18.0)
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fan_root.add_child(blade)
		var spinner := MeshInstance3D.new()
		var spinner_mesh := SphereMesh.new()
		spinner_mesh.radius = radius * 0.24
		spinner_mesh.height = radius * 0.58
		spinner.mesh = spinner_mesh
		spinner.material_override = _engine_rim_mat
		spinner.scale = Vector3(1.0, 1.0, 0.65)
		spinner.position = Vector3(0.0, 0.0, 0.041)
		spinner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fan_root.add_child(spinner)
		engine_fans.append({"node": fan_root, "speed": 0.0})

func _engine_fans_tick(s: Dictionary, thr: Array, delta: float) -> void:
	if engine_fans.is_empty():
		return
	var dt: float = maxf(delta, 0.0)
	var engines_running: bool = _eng_on(s)
	var response: float = 1.0 - exp(-3.2 * dt)
	for i in range(engine_fans.size()):
		var fan: Dictionary = engine_fans[i]
		var rotor := fan.get("node") as Node3D
		if not is_instance_valid(rotor):
			continue
		var throttle_value: float = float(thr[mini(i, thr.size() - 1)]) if not thr.is_empty() else 0.0
		var target_speed: float = 0.0
		if engines_running:
			target_speed = 9.0 + clampf(throttle_value, 0.0, 1.0) * 52.0
		var current_speed: float = lerpf(float(fan.get("speed", 0.0)), target_speed, response)
		rotor.rotation.z = fposmod(rotor.rotation.z + current_speed * dt, TAU)
		fan["speed"] = current_speed
		engine_fans[i] = fan

# Обтекаемые обтекатели направляющих закрылков на нижней стороне крыла.
# Координаты берутся из фактической геометрии модели, без общего фиксированного шаблона.
var _flap_fairing_mat: StandardMaterial3D

func _build_flap_track_fairings(inst: Node3D, L: float) -> void:
	var vs := _plane_verts(inst)
	if vs.size() < 100:
		return
	if _flap_fairing_mat == null:
		_flap_fairing_mat = StandardMaterial3D.new()
		_flap_fairing_mat.albedo_color = Color(0.34, 0.38, 0.43)
		_flap_fairing_mat.metallic = 0.28
		_flap_fairing_mat.roughness = 0.58
	var half_span := 0.0
	for v in vs:
		half_span = maxf(half_span, absf(v.x))
	if half_span < 3.0:
		return
	for side_value in [-1.0, 1.0]:
		var side: float = float(side_value)
		for fraction in [0.30, 0.49, 0.68]:
			var target_x: float = side * half_span * float(fraction)
			var edge_z := -1e9
			var edge_y := 0.0
			var count := 0
			for v in vs:
				if absf(v.x - target_x) > half_span * 0.035:
					continue
				if v.z < -L * 0.25 or v.z > L * 0.28:
					continue
				if v.z > edge_z:
					edge_z = v.z
					edge_y = v.y
					count = 1
				elif absf(v.z - edge_z) < 0.22:
					edge_y = (edge_y * float(count) + v.y) / float(count + 1)
					count += 1
			if count < 2 or edge_z < -L * 0.28:
				continue
			var fairing_len: float = clampf(L * 0.018, 0.55, 1.35)
			var fairing_width: float = clampf(L * 0.0045, 0.14, 0.32)
			var fairing_height: float = clampf(L * 0.004, 0.12, 0.28)
			var fairing := MeshInstance3D.new()
			var fairing_mesh := SphereMesh.new()
			fairing_mesh.radius = 0.5
			fairing_mesh.height = 1.0
			fairing.mesh = fairing_mesh
			fairing.material_override = _flap_fairing_mat
			fairing.scale = Vector3(fairing_width, fairing_height, fairing_len)
			fairing.position = Vector3(target_x, edge_y - fairing_height * 0.7, edge_z + fairing_len * 0.36)
			fairing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plane.add_child(fairing)

func _beluga_prepare(inst: Node3D) -> void:
	# В текущей GLB у Beluga нет AnimationPlayer и анимаций люка:
	# носовая створка Door_3 сохранена в открытом положении прямо в исходной геометрии.
	# Возвращаем её в закрытое положение при создании самолёта.
	var nose_door := inst.find_child("Door_3", true, false) as Node3D
	if nose_door != null:
		nose_door.rotation = Vector3.ZERO
	else:
		push_warning("Beluga: узел Door_3 не найден; носовой грузовой люк не удалось закрыть.")

func build_plane(pid: String, color: Color):
	if plane: plane.queue_free()
	gear_failure_fx = null
	gear_failure_started = false
	plane_id = pid
	plane = Node3D.new(); add_child(plane)
	var seats := 150.0
	for p in Sim.data.planes:
		if p.id == pid: seats = float(p.get("seats", 150))
	var m: String = MODELS.get(pid, "A320")
	var inst: Node3D = load("res://assets/planes/%s_nologo.glb" % m).instantiate()
	var L := model_len(m, seats, pid)
	var k: float = L / float(MODEL_LEN[m])
	inst.scale = Vector3.ONE * k; inst.rotation_degrees = Vector3(0, MODEL_YAW, 0)
	inst.position.y = _baked_dy(m, k, L)
	plane.add_child(inst)
	if pid == "a3st": _beluga_prepare(inst)
	var liv := liv_get(pid)
	for ua in _user_args: if ua.begins_with("--liv="): liv = ua.substr(6)
	_polish_plane(inst, liv)
	if liv != "": _liv_text(plane, liv_m, liv)
	# уровень земли: низ самой нижней детали модели (двигатели) минус дорожный просвет
	var lowest := 0.0
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D:
			var ab: AABB = (nd as MeshInstance3D).get_aabb()
			var bt := (inst.global_transform.affine_inverse() * (nd as MeshInstance3D).global_transform * ab).position.y
			lowest = minf(lowest, bt)
	plc = _place(m, k, lowest, L)
	gnd = float(plc.gnd)
	_build_gear(L)
	_build_surfaces(inst, L)
	_build_flap_track_fairings(inst, L)
	_build_engine_intakes(inst, L)
	_build_airframe_details(inst, L)
	if _user_args.has("--surfdbg"): _surf_dbg()
	_build_lights(L)
	_lights_ready()
	_build_boarding(L)


# ---------- рули и закрылки: подвижные накладки по задней кромке крыла и оперения ----------
var surf := {}          # name -> {n: Node3D, kind, side}
var _sv_prev := Vector2.ZERO   # прошлые тангаж/крен для оценки скоростей
var _sv_a := 0.0; var _sv_e := 0.0
func _plane_verts(inst: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh:
			var t: Transform3D = (nd as Node3D).transform
			var par := nd.get_parent()
			while par != plane and par != null:
				t = (par as Node3D).transform * t; par = par.get_parent()
			var mesh: Mesh = (nd as MeshInstance3D).mesh
			for si in range(mesh.get_surface_count()):
				var vs: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				var i := 0
				while i < vs.size():
					out.append(t * vs[i]); i += 3
	return out

func _surf_plate(name_: String, kind: String, pos: Vector3, size: Vector3, side: float) -> void:
	# Отдельная подвижная панель. У руля направления размер Y — это высота,
	# у остальных рулей Y остаётся толщиной панели.
	var vertical := kind == "rud"
	var piv := Node3D.new()
	piv.position = pos
	plane.add_child(piv)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y if vertical else minf(size.y, 0.038), size.z)
	mi.mesh = bm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.72, 0.75, 0.79) if kind != "spl" else Color(0.62, 0.65, 0.69)
	mt.metallic = 0.22
	mt.roughness = 0.38
	mi.material_override = mt
	mi.position = Vector3(0, size.y * 0.5 if vertical else 0.0, size.z * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piv.add_child(mi)
	if vertical:
		# Вертикальная полоса по задней кромке киля и три вертикальных шарнира.
		var edge := _box(piv, Vector3(size.x * 0.42, size.y * 0.96, 0.045),
			Color(0.28, 0.31, 0.35), Vector3(0, size.y * 0.5, size.z * 0.96))
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var hinge_r := clampf(size.x * 0.62, 0.022, 0.05)
		var hinge_len := maxf(0.18, size.y * 0.105)
		for hy in [0.18, 0.50, 0.82]:
			_cyl(piv, hinge_r, hinge_len, Color(0.42, 0.45, 0.49),
				Vector3(-size.x * 0.28, size.y * hy, 0.025))
	else:
		# Тонкая тёмная линия задней кромки помогает отделить панель на крыле/стабилизаторе.
		var edge := _box(piv, Vector3(size.x * 0.96, 0.018, 0.045),
			Color(0.28, 0.31, 0.35), Vector3(0, -0.004, size.z * 0.94))
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Три коротких металлических шарнира вдоль передней кромки.
		var hinge_r := clampf(size.y * 0.72, 0.022, 0.045)
		var hinge_len := maxf(0.16, size.x * 0.105)
		for hx in [-0.34, 0.0, 0.34]:
			_cyl(piv, hinge_r, hinge_len, Color(0.42, 0.45, 0.49),
				Vector3(size.x * hx, 0.012, 0.025), Vector3(0, 0, 90))
	if kind == "el":
		# Небольшая триммерная пластина на задней части каждого руля высоты.
		var trim_tab := _box(piv,
			Vector3(maxf(0.18, size.x * 0.18), 0.022, maxf(0.08, size.z * 0.14)),
			Color(0.52, 0.56, 0.61),
			Vector3(size.x * 0.34, 0.026, size.z * 0.84))
		trim_tab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif kind == "rud":
		# Узкая триммерная пластина на задней кромке руля направления.
		var trim_tab := _box(piv,
			Vector3(size.x * 1.12, size.y * 0.20, 0.025),
			Color(0.52, 0.56, 0.61),
			Vector3(0.0, size.y * 0.64, size.z * 0.94))
		trim_tab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piv.visible = false
	surf[name_] = {"n": piv, "kind": kind, "side": side, "base": pos, "d": size.z}

func _build_tail_surfaces(vs: PackedVector3Array, L: float, hs: float, ymax: float) -> void:
	# Горизонтальный стабилизатор ищем в хвостовой зоне, отдельно от крыла.
	# В GLB сетки редкие и вершины не всегда попадают в одну и ту же точку X,
	# поэтому строим линию задней кромки по нескольким реальным сечениям.
	var tail_points: Array[Vector3] = []
	var tail_half_span: float = 0.0
	var tail_z_min: float = L * 0.40
	var tail_z_max: float = L * 0.56
	for v in vs:
		if v.z <= tail_z_min or v.z >= tail_z_max:
			continue
		if v.y >= ymax - maxf(0.08, L * 0.004):
			continue
		tail_points.append(v)
		tail_half_span = maxf(tail_half_span, absf(v.x))
	if tail_points.size() >= 8 and tail_half_span > 1.2:
		var bin_count: int = 12
		for side_value in [-1.0, 1.0]:
			var side: float = float(side_value)
			var back_z := PackedFloat32Array()
			var front_z := PackedFloat32Array()
			var back_y := PackedFloat32Array()
			back_z.resize(bin_count)
			front_z.resize(bin_count)
			back_y.resize(bin_count)
			for bi in range(bin_count):
				back_z[bi] = -1e9
				front_z[bi] = 1e9
				back_y[bi] = 0.0
			for v in tail_points:
				if v.x * side <= tail_half_span * 0.06:
					continue
				var bin_index: int = clampi(int(absf(v.x) / tail_half_span * float(bin_count)), 0, bin_count - 1)
				if v.z > back_z[bin_index]:
					back_z[bin_index] = v.z
					back_y[bin_index] = v.y
				front_z[bin_index] = minf(front_z[bin_index], v.z)
			var fit_count: float = 0.0
			var sum_x: float = 0.0
			var sum_z: float = 0.0
			var sum_xx: float = 0.0
			var sum_xz: float = 0.0
			var sum_y: float = 0.0
			var sum_xy: float = 0.0
			var chord_samples := PackedFloat32Array()
			for bi in range(bin_count):
				if back_z[bi] < -1e8:
					continue
				var sample_x: float = (float(bi) + 0.5) / float(bin_count) * tail_half_span
				fit_count += 1.0
				sum_x += sample_x
				sum_z += back_z[bi]
				sum_xx += sample_x * sample_x
				sum_xz += sample_x * back_z[bi]
				sum_y += back_y[bi]
				sum_xy += sample_x * back_y[bi]
				var sample_chord: float = back_z[bi] - front_z[bi]
				if sample_chord > 0.35:
					chord_samples.append(sample_chord)
			if fit_count < 2.0:
				continue
			var fit_den: float = fit_count * sum_xx - sum_x * sum_x
			var z_slope: float = (fit_count * sum_xz - sum_x * sum_z) / fit_den if absf(fit_den) > 1e-6 else 0.0
			var z_intercept: float = (sum_z - z_slope * sum_x) / fit_count
			var y_slope: float = (fit_count * sum_xy - sum_x * sum_y) / fit_den if absf(fit_den) > 1e-6 else 0.0
			var y_intercept: float = (sum_y - y_slope * sum_x) / fit_count
			if chord_samples.is_empty():
				continue
			chord_samples.sort()
			var median_chord: float = chord_samples[chord_samples.size() / 2]
			var panel_chord: float = clampf(median_chord * 0.34, 0.55, L * 0.06)
			var target_x: float = tail_half_span * 0.62
			var panel_span: float = tail_half_span * 0.54
			var trailing_z: float = z_intercept + z_slope * target_x
			var surface_y: float = y_intercept + y_slope * target_x
			var sn: String = "L" if side < 0.0 else "R"
			_surf_plate("el" + sn, "el",
				Vector3(side * target_x, surface_y - 0.02, trailing_z - panel_chord),
				Vector3(panel_span, 0.05, panel_chord), side)
	# Руль направления: высоту и хорду измеряем в центральной части киля.
	var center_limit: float = maxf(0.55, hs * 0.035)
	var fin_top: float = -1e9
	for v in vs:
		if v.z > L * 0.22 and absf(v.x) < center_limit:
			fin_top = maxf(fin_top, v.y)
	if fin_top > -1e8:
		var fin_bottom: float = 1e9
		var fin_front: float = 1e9
		var fin_back: float = -1e9
		var fin_y_window: float = maxf(1.1, L * 0.16)
		for v in vs:
			if v.z > L * 0.22 and absf(v.x) < center_limit and v.y >= fin_top - fin_y_window:
				fin_bottom = minf(fin_bottom, v.y)
				fin_front = minf(fin_front, v.z)
				fin_back = maxf(fin_back, v.z)
		var fin_height: float = fin_top - fin_bottom
		if fin_height > 0.65 and fin_back > fin_front:
			var panel_height: float = clampf(fin_height * 0.72, maxf(0.8, L * 0.02), L * 0.13)
			var panel_top: float = fin_top - maxf(0.06, L * 0.003)
			var panel_chord: float = clampf((fin_back - fin_front) * 0.34, 0.8, L * 0.06)
			var panel_x: float = clampf(hs * 0.004, 0.045, 0.12)
			_surf_plate("rud", "rud", Vector3(0.0, panel_top - panel_height, fin_back - panel_chord),
				Vector3(panel_x, panel_height, panel_chord), 0.0)

func _build_surfaces(inst: Node3D, L: float) -> void:
	for k in surf: if is_instance_valid(surf[k].n): surf[k].n.queue_free()
	surf = {}
	var vs := _plane_verts(inst)
	if vs.size() < 100: return
	var hs := 0.0; var ymax := -1e9; var zmax := -1e9
	for v in vs:
		hs = maxf(hs, absf(v.x)); ymax = maxf(ymax, v.y); zmax = maxf(zmax, v.z)
	_build_tail_surfaces(vs, L, hs, ymax)
	# задняя кромка крыла: максимум z по корзинам |x|, затем прямая (в крыле мало вершин)
	var nb := 14
	var bz := PackedFloat32Array(); var by := PackedFloat32Array()
	var lz := PackedFloat32Array(); var ly := PackedFloat32Array()
	bz.resize(nb); by.resize(nb); lz.resize(nb); ly.resize(nb)
	for i in range(nb):
		bz[i] = -1e9
		lz[i] = 1e9
	for v in vs:
		if v.z > L * 0.28 or v.z < -L * 0.28: continue
		var ax := absf(v.x)
		var bi := int((ax / hs) * nb)
		if bi < 0 or bi >= nb or ax < hs * 0.12: continue
		if v.z > bz[bi]: bz[bi] = v.z; by[bi] = v.y
		if v.z < lz[bi]: lz[bi] = v.z; ly[bi] = v.y
	var n_ := 0.0; var sx_ := 0.0; var sz_ := 0.0; var sxx := 0.0; var sxz := 0.0; var sy_ := 0.0; var sxy := 0.0
	for i in range(nb):
		if bz[i] < -1e8: continue
		var xx := (float(i) + 0.5) / float(nb) * hs
		n_ += 1.0; sx_ += xx; sz_ += bz[i]; sxx += xx * xx; sxz += xx * bz[i]; sy_ += by[i]; sxy += xx * by[i]
	if n_ < 3.0: return
	var den := n_ * sxx - sx_ * sx_
	var zb := (n_ * sxz - sx_ * sz_) / den if absf(den) > 1e-6 else 0.0
	var za := (sz_ - zb * sx_) / n_
	var yb := (n_ * sxy - sx_ * sy_) / den if absf(den) > 1e-6 else 0.0
	var ya := (sy_ - yb * sx_) / n_
	var ln_ := 0.0; var lsx_ := 0.0; var lsz_ := 0.0; var lsxx_ := 0.0; var lsxz_ := 0.0; var lsy_ := 0.0; var lsxy_ := 0.0
	for i in range(nb):
		if lz[i] > 1e8: continue
		var xx := (float(i) + 0.5) / float(nb) * hs
		ln_ += 1.0; lsx_ += xx; lsz_ += lz[i]; lsxx_ += xx * xx; lsxz_ += xx * lz[i]; lsy_ += ly[i]; lsxy_ += xx * ly[i]
	if ln_ < 3.0: return
	var lden := ln_ * lsxx_ - lsx_ * lsx_
	var lbz := (ln_ * lsxz_ - lsx_ * lsz_) / lden if absf(lden) > 1e-6 else 0.0
	var laz := (lsz_ - lbz * lsx_) / ln_
	var lby := (ln_ * lsxy_ - lsx_ * lsy_) / lden if absf(lden) > 1e-6 else 0.0
	var lay := (lsy_ - lby * lsx_) / ln_
	var te := func(fr: float, sx: float, zlo: float, zhi: float) -> Vector3:
		var xx: float = fr * hs
		return Vector3(sx * xx, ya + yb * xx, clampf(za + zb * xx, zlo, zhi))
	var le := func(fr: float, sx: float, zlo: float, zhi: float) -> Vector3:
		var xx: float = fr * hs
		return Vector3(sx * xx, lay + lby * xx, clampf(laz + lbz * xx, zlo, zhi))
	var chord := hs * 0.2
	for sx in [-1.0, 1.0]:
		var sn := "L" if sx < 0 else "R"
		# закрылки: две секции; элерон: внешняя; интерцептор: средняя
		for def in [["fi", 0.2, 0.42, 0.26], ["fo", 0.46, 0.68, 0.22], ["ail", 0.74, 0.93, 0.2], ["spl", 0.44, 0.70, 0.30]]:
			var f0: float = def[1]; var f1: float = def[2]; var fm := (f0 + f1) * 0.5
			var t: Vector3 = te.call(fm, sx, -L * 0.2, L * 0.28)
			if t.z < -1e8: continue
			var cd := chord * float(def[3]) * (1.5 - fm)
			var tz := t.z
			var kind: String = def[0]
			var piv_z := tz - cd * (0.35 if kind != "spl" else 0.55)
			var sz := Vector3((f1 - f0) * hs, 0.05, cd)
			_surf_plate(kind + sn, kind, Vector3(t.x, t.y - 0.02, piv_z), sz, sx)
		# Три сегмента предкрылка на каждой консоли. Они смещаются вперёд
		# и немного отклоняются вниз вместе с выпуском закрылков.
		for sl_def in [[0.16, 0.39], [0.43, 0.68], [0.72, 0.91]]:
			var sf0: float = sl_def[0]
			var sf1: float = sl_def[1]
			var sfm: float = (sf0 + sf1) * 0.5
			var sl_edge: Vector3 = le.call(sfm, sx, -L * 0.28, L * 0.28)
			if sl_edge.z > L * 0.27: continue
			var sl_chord: float = chord * 0.12 * (1.45 - sfm)
			var sl_size := Vector3((sf1 - sf0) * hs, 0.045, sl_chord)
			# Передняя кромка имеет меньший z; панель отходит вперёд от крыла.
			_surf_plate("sl%d%s" % [int(sfm * 10.0), sn], "sl",
				Vector3(sl_edge.x, sl_edge.y + 0.035, sl_edge.z), sl_size, sx)
func _surf_dbg() -> void:
	for k in surf: print("SURF ", k, " ", surf[k].base, " ", surf[k].d)

func _surf_tick(s: Dictionary, delta: float) -> void:
	if surf.is_empty(): return
	var c: Dictionary = s.c
	var dt := maxf(delta, 0.001)
	var th: float = float(s.theta); var ph: float = float(s.phi)
	var dth := clampf((th - _sv_prev.x) / dt, -0.4, 0.4); var dph := clampf((ph - _sv_prev.y) / dt, -0.8, 0.8)
	_sv_prev = Vector2(th, ph)
	# пилот/автопилот: тангаж и крен выражаются через скорости изменения + ручной ввод
	_sv_e = lerpf(_sv_e, clampf(-float(c.stick) * 0.8 - dth * 6.0, -1.0, 1.0), minf(1.0, dt * 6.0))
	_sv_a = lerpf(_sv_a, clampf(float(c.get("roll", 0.0)) * 0.9 + dph * 2.5, -1.0, 1.0), minf(1.0, dt * 6.0))
	var rudv := clampf(float(c.get("rud", 0.0)), -1.0, 1.0)
	steer_vis = float(c.get("steer", 0.0)) * 55.0
	var fl: float = clampf(float(s.flaps) / 4.0, 0.0, 1.0)
	var gnd_roll: bool = bool(s.onGround) and float(s.v) > 35.0 and float(c.thr) < 0.25
	var spl_t := 1.0 if gnd_roll else 0.0
	for k in surf:
		var d: Dictionary = surf[k]; var n: Node3D = d.n; var kind: String = d.kind; var sd: float = d.side
		var ang := 0.0; var show := false; var shift := 0.0
		match kind:
			"fi", "fo":
				ang = 38.0 * fl; show = fl > 0.04; shift = float(d.d) * 0.5 * fl
				if gnd_roll: ang = 38.0 * fl + 6.0
			"sl":
				var slat_deploy: float = clampf(fl * 1.05, 0.0, 1.0)
				ang = -8.0 * slat_deploy
				show = slat_deploy > 0.04
				shift = -float(d.d) * 0.42 * slat_deploy
			"ail":
				ang = -sd * _sv_a * 22.0 + fl * 6.0
				show = absf(ang) > 1.5
			"spl":
				var lift := spl_t * 55.0 + maxf(0.0, absf(_sv_a) * 25.0) * (1.0 if sd * _sv_a > 0 else 0.0)
				ang = -lift; show = lift > 2.0
			"el":
				ang = _sv_e * 24.0; show = absf(ang) > 1.5
		if kind == "rud":
			n.rotation = Vector3(0, deg_to_rad(-rudv * 28.0 - clampf(float(c.get("steer", 0.0)), -1.0, 1.0) * 10.0), 0)
			n.visible = absf(rudv) > 0.05 or absf(float(c.get("steer", 0.0))) > 0.1
		else:
			n.rotation = Vector3(deg_to_rad(ang), 0, 0)
			n.position = Vector3(d.base.x, d.base.y, d.base.z + shift)
			n.visible = show

# ---------- 3D-кабина: см. cockpit.gd ----------
var ckp: Node
var cab_glow: OmniLight3D
func _cab_glow_tick() -> void:
	if cab_glow == null:
		cab_glow = OmniLight3D.new(); cab_glow.omni_range = 3.2; cab_glow.light_color = Color(1.0, 0.72, 0.4); cab_glow.shadow_enabled = false
		cam.add_child(cab_glow); cab_glow.position = Vector3(0, -0.25, -0.5)
	cab_glow.visible = cam_mode == 1 and light_k > 0.6
	cab_glow.light_energy = 0.9 if light_k > 0.9 else 0.5
	
func cockpit_tick(s: Dictionary, thr: Array, roll: float, stick: float, dt: float) -> void:
	_engine_fans_tick(s, thr, dt)
	_plumes_tick(thr)
	_fx2_tick(s, thr)
	_fx3_tick(s, thr, 0.0)
	_fx4_tick(s, thr, dt)
	ckp.set_active(cam_mode == 1)
	_cab_glow_tick()
	if cam_mode == 1: ckp.tick(s, thr, roll, stick, dt)

# ---------- шасси и огни (в моделях их нет) ----------
var gear: Node3D
var gnd := -2.3
var nav_blink: Array = []
var lights_on := true
var ck_sw: Array = []
func toggle_lights() -> void:
	lights_on = not lights_on
	for i in range(ck_sw.size()):
		var mt := ck_sw[i] as StandardMaterial3D
		mt.emission_enabled = lights_on and i % 5 == 0
		mt.albedo_color = Color(0.95, 0.6, 0.15) if (lights_on and i % 5 == 0) else Color(0.35, 0.37, 0.4)
	if lights_on: for k in lg: lg[k] = true
	_apply_lights()
# отдельные группы огней: nav, strobe, beacon, land (переключатели на потолочной панели)
var lg := {"nav": true, "strobe": true, "beacon": true, "land": true, "taxi": false, "logo": false}
var ltaxi: SpotLight3D
var llogo: OmniLight3D
var logo_m: MeshInstance3D
func set_light(kind: String, on: bool) -> void:
	lg[kind] = on
	if on: lights_on = true
	_apply_lights()
func _apply_lights() -> void:
	for ch in plane.get_children():
		if ch.has_meta("nl") and not nav_blink.has(ch): ch.visible = lights_on and bool(lg.get(str(ch.get_meta("lk")), true))
var lland: SpotLight3D
func _wheel(parent: Node3D, r: float, wd: float, pos: Vector3) -> void:
	_cyl(parent, r, wd, Color(0.07, 0.07, 0.08), pos, Vector3(0, 0, 90))
	_cyl(parent, r * 0.55, wd + 0.02, Color(0.6, 0.62, 0.66), pos, Vector3(0, 0, 90))

var steer_vis := 0.0
var gear_spin := 0.0
# стойки из присланных функциональных моделей: [файл, узел, низ колеса по z (в модели z — вверх), подъём при уборке, сдвиг внутрь]
const GEAR_T := {
	"nose_s": ["landing_gear_small_functional", "NoseGear", 1.36, 2.6, 0.0],
	"nose_l": ["landing_gear_large_functional", "NoseGear", 1.36, 3.2, 0.0],
	"main_s_l": ["landing_gear_small_functional", "MainGear_Left", 1.61, 2.6, 1.2],
	"main_s_r": ["landing_gear_small_functional", "MainGear_Right", 1.61, 2.6, -1.2],
	"main_l_l": ["landing_gear_large_functional", "MainBogie_Left", 1.88, 3.2, 1.2],
	"main_l_r": ["landing_gear_large_functional", "MainBogie_Right", 1.88, 3.2, -1.2],
}
var _tyre_mat: StandardMaterial3D
var _gear_hub_mat: StandardMaterial3D
var _gear_hub_dark_mat: StandardMaterial3D
var _gear_bolt_mesh: SphereMesh
var _gear_bolt_mat: StandardMaterial3D
var _gear_brake_mat: StandardMaterial3D

func _add_wheel_hubs(parent: Node3D, wheel_size: Vector3) -> void:
	if _gear_hub_mat == null:
		_gear_hub_mat = StandardMaterial3D.new()
		_gear_hub_mat.albedo_color = Color(0.58, 0.62, 0.67)
		_gear_hub_mat.metallic = 0.82
		_gear_hub_mat.roughness = 0.27
		_gear_hub_dark_mat = StandardMaterial3D.new()
		_gear_hub_dark_mat.albedo_color = Color(0.11, 0.13, 0.16)
		_gear_hub_dark_mat.metallic = 0.35
		_gear_hub_dark_mat.roughness = 0.62
		_gear_brake_mat = StandardMaterial3D.new()
		_gear_brake_mat.albedo_color = Color(0.38, 0.41, 0.44)
		_gear_brake_mat.metallic = 0.86
		_gear_brake_mat.roughness = 0.34
	var radius: float = maxf(0.055, minf(wheel_size.y, wheel_size.z) * 0.25)
	var face_offset: float = maxf(0.035, wheel_size.x * 0.5 + 0.012)
	for side_value in [-1.0, 1.0]:
		var side: float = float(side_value)
		# Вентилируемый тормозной диск за ступицей: открытое кольцо видно
		# по краю и оно вращается вместе с колесом, как и должно быть.
		var rotor := MeshInstance3D.new()
		var rotor_mesh := CylinderMesh.new()
		rotor_mesh.top_radius = radius * 1.30
		rotor_mesh.bottom_radius = radius * 1.30
		rotor_mesh.height = 0.026
		rotor.mesh = rotor_mesh
		rotor.material_override = _gear_brake_mat
		rotor.rotation_degrees = Vector3(0, 0, 90)
		rotor.position = Vector3(side * (face_offset - 0.015), 0, 0)
		rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rotor)
		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = radius
		hub_mesh.bottom_radius = radius
		hub_mesh.height = 0.028
		hub.mesh = hub_mesh
		hub.material_override = _gear_hub_mat
		hub.rotation_degrees = Vector3(0, 0, 90)
		hub.position = Vector3(side * face_offset, 0, 0)
		hub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(hub)
		var cap := MeshInstance3D.new()
		var cap_mesh := CylinderMesh.new()
		cap_mesh.top_radius = radius * 0.42
		cap_mesh.bottom_radius = radius * 0.42
		cap_mesh.height = 0.032
		cap.mesh = cap_mesh
		cap.material_override = _gear_hub_dark_mat
		cap.rotation_degrees = Vector3(0, 0, 90)
		cap.position = Vector3(side * (face_offset + 0.012), 0, 0)
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(cap)

		# Восемь крепёжных болтов по окружности ступицы; они вращаются вместе с колесом.
		if _gear_bolt_mesh == null:
			_gear_bolt_mesh = SphereMesh.new()
			_gear_bolt_mesh.radius = 1.0
			_gear_bolt_mesh.height = 2.0
			_gear_bolt_mat = StandardMaterial3D.new()
			_gear_bolt_mat.albedo_color = Color(0.76, 0.79, 0.83)
			_gear_bolt_mat.metallic = 0.9
			_gear_bolt_mat.roughness = 0.24
		var bolt_radius: float = clampf(radius * 0.055, 0.014, 0.032)
		var bolt_ring: float = radius * 0.70
		for bolt_index in range(8):
			var bolt_angle: float = TAU * float(bolt_index) / 8.0
			var bolt := MeshInstance3D.new()
			bolt.name = "WheelHubBolt_%d" % bolt_index
			bolt.mesh = _gear_bolt_mesh
			bolt.material_override = _gear_bolt_mat
			bolt.scale = Vector3(bolt_radius * 0.48, bolt_radius, bolt_radius)
			bolt.position = Vector3(
				side * (face_offset + 0.024),
				cos(bolt_angle) * bolt_ring,
				sin(bolt_angle) * bolt_ring
			)
			bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(bolt)

func _gear_hose_segment(parent: Node3D, start: Vector3, finish: Vector3, radius: float, material_color: Color) -> void:
	var segment: Vector3 = finish - start
	var length: float = segment.length()
	if length < 0.02:
		return
	var hose := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	hose.mesh = mesh
	hose.material_override = _m(material_color)
	hose.position = (start + finish) * 0.5
	hose.quaternion = Quaternion(Vector3.UP, segment / length)
	hose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(hose)

func _gear_hydraulic_details(leg: Node3D, is_large: bool) -> void:
	# Гибкая гидролиния идёт вдоль боковой стороны амортизатора и остаётся
	# дочерней частью стойки, поэтому движется вместе с ней при уборке шасси.
	var side_offset: float = 0.205 if is_large else 0.165
	var depth_offset: float = 0.19 if is_large else 0.145
	var hose_radius: float = 0.022 if is_large else 0.018
	var hose_color := Color(0.075, 0.085, 0.095)
	var hose_points: Array[Vector3] = [
		Vector3(side_offset * 0.82, depth_offset * 0.82, 1.18 if is_large else 1.08),
		Vector3(side_offset, depth_offset, 0.96),
		Vector3(side_offset * 1.04, depth_offset * 1.05, 0.72),
		Vector3(side_offset, depth_offset * 1.08, 0.47),
		Vector3(side_offset * 0.82, depth_offset * 0.92, 0.23)
	]
	for i in range(hose_points.size() - 1):
		_gear_hose_segment(leg, hose_points[i], hose_points[i + 1], hose_radius, hose_color)
	# Хомуты и фитинги фиксируют линию к внешней трубе стойки.
	var clamp_color := Color(0.52, 0.56, 0.61)
	for clamp_z in [0.94, 0.66, 0.38]:
		var clamp_mesh := SphereMesh.new()
		clamp_mesh.radius = 0.035 if is_large else 0.029
		clamp_mesh.height = clamp_mesh.radius * 1.5
		var clamp_node := MeshInstance3D.new()
		clamp_node.mesh = clamp_mesh
		clamp_node.material_override = _m(clamp_color)
		clamp_node.position = Vector3(side_offset, depth_offset, clamp_z)
		clamp_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leg.add_child(clamp_node)
	# Поперечный палец соединяет две стороны torque-link; координаты
	# берутся из центров самих GLB-деталей, а не из положения самолёта.
	var link_a := leg.find_child("*torque_link_1", true, false) as MeshInstance3D
	var link_b := leg.find_child("*torque_link_2", true, false) as MeshInstance3D
	if link_a != null and link_b != null:
		var center_a: Vector3 = leg.to_local(link_a.global_transform * link_a.get_aabb().get_center())
		var center_b: Vector3 = leg.to_local(link_b.global_transform * link_b.get_aabb().get_center())
		var pivot_center := (center_a + center_b) * 0.5
		var pivot_length: float = maxf(0.24, absf(center_a.x - center_b.x) + 0.12)
		var pivot := _cyl(leg, 0.042 if is_large else 0.034, pivot_length,
			Color(0.63, 0.67, 0.72), pivot_center, Vector3(0, 0, 90))
		pivot.name = "GearTorquePivot"
		pivot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for pivot_x in [center_a.x, center_b.x]:
			var cap := _cyl(leg, 0.052 if is_large else 0.043, 0.026,
				Color(0.75, 0.78, 0.82), Vector3(pivot_x, pivot_center.y, pivot_center.z),
				Vector3(0, 0, 90))
			cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _gear_add_brake_caliper(leg: Node3D, wheel_pivot: Node3D, wheel_size: Vector3) -> void:
	# Суппорт закреплён на стойке, а не на вращающемся колесе.
	var wheel_radius: float = maxf(0.055, minf(wheel_size.y, wheel_size.z) * 0.25)
	var caliper := MeshInstance3D.new()
	caliper.name = "LandingGearBrakeCaliper"
	var body := BoxMesh.new()
	body.size = Vector3(maxf(0.07, wheel_size.x * 0.48), wheel_radius * 0.62, wheel_radius * 0.52)
	caliper.mesh = body
	caliper.material_override = _m(Color(0.34, 0.37, 0.41))
	var local_offset := Vector3(wheel_size.x * 0.5 + 0.035, wheel_radius * 0.72, wheel_radius * 0.30)
	caliper.transform = Transform3D(
		wheel_pivot.transform.basis,
		wheel_pivot.transform.origin + wheel_pivot.transform.basis * local_offset
	)
	caliper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leg.add_child(caliper)
	# Два коротких стальных штуцера на корпусе суппорта.
	for fitting_side in [-1.0, 1.0]:
		var fitting := MeshInstance3D.new()
		var fitting_mesh := SphereMesh.new()
		fitting_mesh.radius = wheel_radius * 0.075
		fitting_mesh.height = fitting_mesh.radius * 2.0
		fitting.mesh = fitting_mesh
		fitting.material_override = _gear_hub_mat
		fitting.position = caliper.position + caliper.transform.basis * Vector3(
			0.0, wheel_radius * 0.18, wheel_radius * 0.17 * float(fitting_side)
		)
		fitting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leg.add_child(fitting)

func _gear_part(parent: Node3D, kind: String, x: float, z: float, bot_y: float, k: float) -> Node3D:
	var d: Array = GEAR_T[kind]
	var holder := Node3D.new(); holder.position = Vector3(x, bot_y + float(d[2]) * k, z); holder.rotation_degrees = Vector3(-90, 0, 0); holder.scale = Vector3.ONE * k
	parent.add_child(holder)
	var inst: Node = (load("res://assets/gear/%s.glb" % d[0]) as PackedScene).instantiate()
	var leg: Node3D = inst.get_node(str(d[1])) as Node3D
	inst.remove_child(leg); inst.free()
	leg.position = Vector3.ZERO; leg.rotation = Vector3.ZERO
	holder.add_child(leg)
	if _tyre_mat == null:
		_tyre_mat = StandardMaterial3D.new(); _tyre_mat.albedo_color = Color(0.04, 0.04, 0.045); _tyre_mat.roughness = 0.9
	var wheels: Array = []
	for ch in leg.get_children():
		if ch is VehicleWheel3D:   # колесо тележки: меняем физический узел на обычный; каждое колесо крутится вокруг СВОЕЙ оси (центр меша), а не вокруг стойки
			var vw := ch as VehicleWheel3D
			for sub in vw.get_children():
				if sub is MeshInstance3D:
					var wm := sub as MeshInstance3D
					wm.material_override = _tyre_mat
					wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var wheel_aabb: AABB = wm.get_aabb()
					var cc: Vector3 = wheel_aabb.get_center()
					var wheel_size: Vector3 = wheel_aabb.size
					var pv3 := Node3D.new(); pv3.transform = vw.transform; pv3.position += cc; leg.add_child(pv3)
					pv3.set_meta("radius", maxf(0.1, minf(wheel_size.y, wheel_size.z) * 0.5))
					pv3.set_meta("tire_width", maxf(0.08, wheel_size.x))
					vw.remove_child(wm); pv3.add_child(wm); wm.position = -cc
					_add_wheel_hubs(pv3, wheel_size)
					_gear_add_brake_caliper(leg, pv3, wheel_size)
					wheels.append(pv3)
			leg.remove_child(vw); vw.free()
		elif ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if str(mi.name).contains("wheel"):
				mi.material_override = _tyre_mat
				var wheel_aabb: AABB = mi.get_aabb()
				var c: Vector3 = wheel_aabb.get_center()
				var wheel_size: Vector3 = wheel_aabb.size
				var pv := Node3D.new(); pv.position = c; leg.add_child(pv)
				pv.set_meta("radius", maxf(0.1, minf(wheel_size.y, wheel_size.z) * 0.5))
				pv.set_meta("tire_width", maxf(0.08, wheel_size.x))
				leg.remove_child(mi); pv.add_child(mi); mi.position = -c
				_add_wheel_hubs(pv, wheel_size)
				_gear_add_brake_caliper(leg, pv, wheel_size)
				wheels.append(pv)
	_gear_hydraulic_details(leg, kind == "nose_l" or kind.begins_with("main_l_"))
	leg.set_meta("wheels", wheels); leg.set_meta("up", float(d[3])); leg.set_meta("in", float(d[4]))
	return leg

# посадка шасси по модели: [x носовой, x основных, |z| основных, низ фюзеляжа y, шасси запечено и вырезано (земля y=0)]
const PLACE := {
	"A320": [12.0, -2.5, 3.8, -1.64, false], "A321": [17.1, 0.5, 3.8, 1.7, true], "A330": [25.5, 0.9, 5.3, 1.0, false], "A350": [27.0, 1.0, 5.3, -2.25, false],
	"A388": [29.1, 1.1, 5.5, 2.6, true], "A3ST": [22.5, 0.8, 5.4, 1.4, false], "B737": [14.5, -0.1, 3.5, -2.0, false], "B748": [30.5, 3.0, 5.7, 2.4, true],
	"B767": [23.0, 1.0, 4.2, 2.5, true], "B77W": [31.0, 1.0, 4.5, 2.6, true], "B787": [20.1, -1.6, 5.5, -2.96, false], "CRJ200": [11.5, 1.7, 1.6, 0.8, true],
	"TU204": [17.0, 1.0, 4.2, 2.5, true],
}
# у моделей с вырезанным шасси начало координат лежало на земле; сдвигаем модель вниз, чтобы начало было на уровне пола кабины
# (как у остальных моделей: глаза пилотов, телетрап и двери считаются от этой точки)
func _baked_dy(m: String, k: float, L: float) -> float:
	var d: Array = PLACE.get(m, [12.0, 0.0, 3.8, -1.6, false])
	return -(float(d[3]) * k + 0.045 * L) if bool(d[4]) else 0.0
func _place(m: String, k: float, lowest: float, L: float) -> Dictionary:
	var d: Array = PLACE.get(m, [12.0, 0.0, 3.8, -1.6, false])
	var dy := _baked_dy(m, k, L)
	var baked := bool(d[4])
	var g := dy - 0.02 if baked else (lowest * k - 0.7 * (L / 39.0) if lowest < 0.0 else -0.7 * (L / 39.0))
	var ry := (-0.045 * L + 0.1) if baked else float(d[3]) * k + 0.1
	return {"nz": -float(d[0]) * k, "mz": -float(d[1]) * k, "mx": float(d[2]) * k, "ry": ry, "gnd": g}
var plc := {}
func _build_gear(L: float) -> void:
	gear = _gear_into(plane, L, plc)

func _gear_into(par: Node3D, L: float, pl: Dictionary) -> Node3D:
	var gear := Node3D.new(); gear.position = Vector3(0, float(pl.ry), 0); par.add_child(gear)
	var bot := float(pl.gnd) - float(pl.ry)
	var big := L >= 62.0
	var gap := float(pl.ry) - float(pl.gnd) + 0.3   # от земли до низа фюзеляжа: стойка должна дотянуться
	var kb := clampf(L / 42.0, 0.55, 1.3)
	var k := clampf(maxf(gap / (3.455 if big else 3.07), kb * 0.8), 0.5, 1.7)
	var kn := clampf(maxf(gap / 2.6, clampf(L / 50.0, 0.5, 1.15) * 0.8), 0.5, 1.7)
	var nose := _gear_part(gear, "nose_l" if big else "nose_s", 0.0, float(pl.nz), bot, kn)
	var ml := _gear_part(gear, "main_l_l" if big else "main_s_l", -float(pl.mx), float(pl.mz), bot, k)
	var mr := _gear_part(gear, "main_l_r" if big else "main_s_r", float(pl.mx), float(pl.mz), bot, k)
	var legs: Array = [nose, ml, mr]
	gear.set_meta("legs", legs)

	# Створки ниш находятся отдельно от стойки: при убранном шасси они
	# остаются на фюзеляже и закрывают проёмы, а при выпуске раскрываются.
	var bay_root := Node3D.new()
	bay_root.name = "GearBayDoors"
	bay_root.position = gear.position
	par.add_child(bay_root)
	gear.set_meta("door_root", bay_root)
	gear.set_meta("doors", _build_gear_bay_doors(bay_root, legs, L))
	return gear

var _gear_bay_material: StandardMaterial3D
var _gear_bay_inside_material: StandardMaterial3D

func _gear_bay_door_pair(parent: Node3D, center: Vector3, full_width: float, door_length: float, prefix: String) -> Array:
	var out: Array = []
	var leaf_width: float = full_width * 0.5
	if _gear_bay_material == null:
		_gear_bay_material = StandardMaterial3D.new()
		_gear_bay_material.albedo_color = Color(0.57, 0.60, 0.64)
		_gear_bay_material.metallic = 0.32
		_gear_bay_material.roughness = 0.48
		_gear_bay_material.metallic_specular = 0.72
	if _gear_bay_inside_material == null:
		_gear_bay_inside_material = StandardMaterial3D.new()
		_gear_bay_inside_material.albedo_color = Color(0.055, 0.065, 0.078)
		_gear_bay_inside_material.roughness = 0.92
	# Тёмная внутренняя поверхность не даёт видеть сквозь нишу при раскрытых створках.
	var recess := MeshInstance3D.new()
	var recess_mesh := BoxMesh.new()
	recess_mesh.size = Vector3(full_width * 0.94, 0.025, door_length * 0.94)
	recess.mesh = recess_mesh
	recess.material_override = _gear_bay_inside_material
	recess.position = Vector3(center.x, center.y + 0.047, center.z)
	parent.add_child(recess)
	for side_value in [-1.0, 1.0]:
		var side: float = float(side_value)
		var hinge := Node3D.new()
		hinge.name = "%s_Door_%s" % [prefix, "L" if side < 0.0 else "R"]
		hinge.position = Vector3(center.x + side * full_width * 0.5, center.y, center.z)
		var open_angle: float = -side * deg_to_rad(72.0)
		hinge.set_meta("open_angle", open_angle)
		hinge.rotation.z = 0.0
		parent.add_child(hinge)

		var panel := MeshInstance3D.new()
		var panel_mesh := BoxMesh.new()
		panel_mesh.size = Vector3(leaf_width, 0.055, door_length)
		panel.mesh = panel_mesh
		panel.material_override = _gear_bay_material
		panel.position = Vector3(-side * leaf_width * 0.5, 0.0, 0.0)
		hinge.add_child(panel)

		# Внутренние продольные рёбра жёсткости и отбортовка створки.
		# Они являются частью панели и открываются вместе с ней.
		var rib_material := _gear_bay_inside_material
		for rib_index in range(2):
			var rib := MeshInstance3D.new()
			var rib_mesh := BoxMesh.new()
			rib_mesh.size = Vector3(maxf(0.035, leaf_width * 0.055), 0.045, door_length * 0.78)
			rib.mesh = rib_mesh
			rib.material_override = rib_material
			rib.position = Vector3(-side * leaf_width * (0.28 + 0.34 * float(rib_index)), -0.043, 0.0)
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			panel.add_child(rib)
		var edge_lip := MeshInstance3D.new()
		var lip_mesh := BoxMesh.new()
		lip_mesh.size = Vector3(leaf_width * 0.94, 0.035, 0.055)
		edge_lip.mesh = lip_mesh
		edge_lip.material_override = _gear_hub_mat
		edge_lip.position = Vector3(-side * leaf_width * 0.5, -0.038, door_length * 0.47)
		edge_lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		panel.add_child(edge_lip)

		# Три шарнирные втулки вдоль задней кромки каждой створки.
		for hinge_index in range(3):
			var knuckle := MeshInstance3D.new()
			var knuckle_mesh := CylinderMesh.new()
			knuckle_mesh.top_radius = 0.052
			knuckle_mesh.bottom_radius = 0.052
			knuckle_mesh.height = door_length * 0.12
			knuckle.mesh = knuckle_mesh
			knuckle.material_override = _gear_hub_mat
			knuckle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			knuckle.position = Vector3(0.0, 0.012, (float(hinge_index) - 1.0) * door_length * 0.34)
			knuckle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hinge.add_child(knuckle)
		out.append(hinge)
	return out

func _build_gear_bay_doors(parent: Node3D, legs: Array, L: float) -> Array:
	var doors: Array = []
	for i in range(legs.size()):
		var leg := legs[i] as Node3D
		var holder := leg.get_parent() as Node3D
		if holder == null: continue
		# Основная стойка убирается к центру самолёта; створки ставим
		# вокруг её конечного положения, а не вокруг колёс на земле.
		var center_x: float = holder.position.x + float(leg.get_meta("in", 0.0))
		var center := Vector3(center_x, -0.03, holder.position.z)
		var nose: bool = i == 0
		var full_width: float = clampf(L * (0.036 if nose else 0.050), 0.9 if nose else 1.45, 1.65 if nose else 3.25)
		var door_length: float = clampf(L * (0.066 if nose else 0.098), 1.5 if nose else 2.4, 3.1 if nose else 5.4)
		var pair: Array = _gear_bay_door_pair(parent, center, full_width, door_length, "Nose" if nose else "Main%d" % i)
		doors.append_array(pair)
	return doors

# Убор/выпуск: стойки и колёса двигаются как прежде; створки ниш анимируются отдельно.
func _gear_anim(g: Node3D, gp: float, steer: float, spin: float) -> void:
	var legs: Array = g.get_meta("legs", [])
	if legs.size() < 3: return
	var t := 1.0 - gp
	for i in range(3):
		var lg := legs[i] as Node3D
		lg.position = Vector3(float(lg.get_meta("in")) * t, 0.0, float(lg.get_meta("up")) * t)
		for w in lg.get_meta("wheels"): (w as Node3D).rotation.x = -spin
	(legs[0] as Node3D).rotation = Vector3(0, 0, deg_to_rad(steer) * gp)
	var door_open: float = sin(clampf(gp, 0.0, 1.0) * PI * 0.5)
	for door_value in g.get_meta("doors", []):
		var door := door_value as Node3D
		if is_instance_valid(door):
			door.rotation.z = float(door.get_meta("open_angle", 0.0)) * door_open

# стоящие на стоянке самолёты (для осмотра и погрузки): модель + шасси, земля на уровне gnd текущего самолёта
func parked_plane(parent: Node3D, m: String, pos: Vector3, yaw_deg: float, floor_y := NAN) -> Node3D:
	var root := Node3D.new(); parent.add_child(root)
	var inst: Node3D = load("res://assets/planes/%s_nologo.glb" % m).instantiate()
	var L: float = float(MODEL_LEN[m]) * (1.04 if m == "B737" else 1.0)
	var k: float = L / float(MODEL_LEN[m])
	inst.scale = Vector3.ONE * k; inst.rotation_degrees = Vector3(0, MODEL_YAW, 0); inst.position.y = _baked_dy(m, k, L); root.add_child(inst)
	var pl_id: String = PARK_LIV[_park_i % PARK_LIV.size()]; _park_i += 3
	_polish_plane(inst, pl_id)
	if pl_id != "": _liv_text(root, liv_m, pl_id)
	var lowest := 0.0
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D:
			var ab: AABB = (nd as MeshInstance3D).get_aabb()
			lowest = minf(lowest, (inst.transform * (nd as Node3D).transform * ab).position.y)
	var pl_ := _place(m, k, lowest, L)
	var g_: float = float(pl_.gnd)
	var parked_gear: Node3D = _gear_into(root, L, pl_)
	Batch.merge([parked_gear], [], 0.0, false)   # у стоящих бортов колёса не крутятся
	root.set_meta("gear", parked_gear)
	root.set_meta("len", L)
	root.position = Vector3(pos.x, (gnd if is_nan(floor_y) else floor_y) - g_ + pos.y, pos.z); root.rotation_degrees.y = yaw_deg
	return root

var movers: Array = []
var _movers_last_time := -1.0
func _movers_tick(t: float) -> void:
	var frame_dt := 0.0
	if _movers_last_time >= 0.0:
		frame_dt = clampf(t - _movers_last_time, 0.0, 0.25)
	_movers_last_time = t
	for m in movers:
		var n: Node3D = m.n
		if not is_instance_valid(n) or not n.is_visible_in_tree(): continue
		var x0 := float(m.x0)
		var x1 := float(m.x1)
		var lane_z := float(m.z)
		var route_len := maxf(x1 - x0, 1.0)
		var radius := maxf(float(m.get("r", 3.5)), 1.0)
		var side := -1.0 if float(m.get("side", -1.0)) < 0.0 else 1.0
		var speed := clampf(float(m.v), 0.1, 8.0)
		var arc_len := PI * radius
		var loop_len := route_len * 2.0 + arc_len * 2.0
		var d := fposmod((t + float(m.ph)) * speed, loop_len)
		var pos := Vector3(x0, n.position.y, lane_z)
		var tangent := Vector3(1.0, 0.0, 0.0)
		if d < route_len:
			pos.x = x0 + d
		else:
			d -= route_len
			if d < arc_len:
				var right_turn_angle := -side * PI * 0.5 + side * d / radius
				pos = Vector3(x1 + radius * cos(right_turn_angle), n.position.y, lane_z + side * radius + radius * sin(right_turn_angle))
				tangent = Vector3(-side * sin(right_turn_angle), 0.0, side * cos(right_turn_angle))
			else:
				d -= arc_len
				if d < route_len:
					pos = Vector3(x1 - d, n.position.y, lane_z + side * radius * 2.0)
					tangent = Vector3(-1.0, 0.0, 0.0)
				else:
					d -= route_len
					var left_turn_angle := side * PI * 0.5 + side * d / radius
					pos = Vector3(x0 + radius * cos(left_turn_angle), n.position.y, lane_z + side * radius + radius * sin(left_turn_angle))
					tangent = Vector3(-side * sin(left_turn_angle), 0.0, side * cos(left_turn_angle))
		var target_yaw := atan2(tangent.x, tangent.z)
		var steer_angle := clampf(wrapf(target_yaw - n.rotation.y, -PI, PI), -0.48, 0.48)
		n.position = pos
		var turn_response := 1.0 - exp(-18.0 * frame_dt)
		n.rotation.y = lerp_angle(n.rotation.y, target_yaw, turn_response)
		_animate_ground_vehicle(n, speed * frame_dt, steer_angle)

func build_stands(parent: Node3D, x0: float, zs: float) -> void:
	var gs := gnd
	var slab := _box(parent, Vector3(190, 0.12, 150), Color(1, 1, 1), Vector3(x0 + 95, gs - 0.06, zs))
	var sm := StandardMaterial3D.new(); sm.albedo_texture = mip_tex("res://assets/tex/det_r.png"); sm.albedo_color = Color(0.72, 0.73, 0.75); sm.uv1_triplanar = true; sm.uv1_scale = Vector3(0.18, 0.18, 0.18); sm.roughness = 0.95
	slab.material_override = sm
	var mods := ["B737", "A350", "B787", "A320", "B737"]
	var zz := [-6.0, 4.0, -10.0, 8.0, -4.0]
	for i in range(mods.size()):
		parked_plane(parent, mods[i], Vector3(x0 + 28.0 + i * 38.0, 0, zs + zz[i]), 0.0)
		var stand_x := x0 + 28.0 + i * 38.0
		_box(parent, Vector3(0.3, 0.02, 40), Color(0.95, 0.8, 0.1), Vector3(stand_x, gs + 0.01, zs + zz[i] - 28.0))
		# Numbered gate marker beside each stand, readable from the apron.
		var sign_post := _box(parent, Vector3(0.22, 2.2, 0.22), Color(0.32, 0.34, 0.37), Vector3(stand_x + 17.0, gs + 1.1, zs + zz[i] + 23.0))
		var sign_board := _box(parent, Vector3(4.8, 2.0, 0.32), Color(0.08, 0.16, 0.22), Vector3(stand_x + 17.0, gs + 2.5, zs + zz[i] + 23.0))
		var gate_label := Label3D.new()
		gate_label.text = "GATE %02d" % (i + 1)
		gate_label.font_size = 32
		gate_label.pixel_size = 0.012
		gate_label.modulate = Color(0.98, 0.88, 0.48)
		gate_label.outline_size = 5
		gate_label.position = Vector3(stand_x + 17.0, gs + 2.5, zs + zz[i] + 22.82)
		parent.add_child(gate_label)
	# машины у самолётов
	for i in range(5):
		var bx := x0 + 28.0 + i * 38.0
		var bz: float = zs + zz[i]
		_veh_tractor(parent, Vector3(bx + 13.0, gs, bz + 6.0), gs * 0.0 + 0.0, 2).rotation.y = PI * 0.5 if i % 2 == 0 else 0.0
		if i % 2 == 0: _veh_fuel(parent, Vector3(bx - 14.0, gs, bz + 2.0), 0.0)
		else: _veh_stairs(parent, Vector3(bx - 9.0, gs, bz - 6.0), 0.0).rotation.y = PI * 0.5
	_veh_bus(parent, Vector3(x0 + 20.0, gs, zs + 40.0), 0.0)
	_veh_catering(parent, Vector3(x0 + 96.0, gs, zs + 34.0), 0.0)
	# Автобус и багажные тягачи идут по отдельным овальным маршрутам с широкими разворотами.
	movers.clear()
	var bus_pos := Vector3(x0 + 10.0, gs, zs + 52.0)
	var bus: Node3D = _ground_model(parent, "apron-passenger-bus-c46aef", bus_pos, 0.0, 11.0)
	if bus == null:
		bus = _veh_bus(parent, Vector3(bus_pos.x, gs, bus_pos.z), 0.0)
	movers.append({"n": bus, "x0": x0 + 10.0, "x1": x0 + 180.0, "z": zs + 52.0, "v": 2.4, "ph": 0.0, "r": 7.0, "side": -1.0})
	for k in range(2):
		var lane := zs + 68.0 + k * 10.0
		var tug_pos := Vector3(x0 + 20.0, gs, lane)
		var tr: Node3D = _ground_model(parent, "baggage-tug-fb69f7", tug_pos, 0.0, 3.2)
		if tr == null:
			tr = _veh_tractor(parent, Vector3(tug_pos.x, gs, tug_pos.z), 0.0, 3)
		else:
			_ground_baggage_carts(tr, 2)
		movers.append({"n": tr, "x0": x0 + 15.0, "x1": x0 + 175.0, "z": lane, "v": 1.5 + k * 0.35, "ph": 50.0 * k, "r": 3.5, "side": (-1.0 if k == 0 else 1.0)})

func _blink_light(pos: Vector3, col: Color, sz: float, strobe: bool, kind := "nav") -> void:
	var sm := SphereMesh.new(); sm.radius = sz; sm.height = sz * 2.0
	var mt := StandardMaterial3D.new(); mt.albedo_color = col; mt.emission_enabled = true; mt.emission = col; mt.emission_energy_multiplier = 3.0; mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new(); mi.mesh = sm; mi.material_override = mt; mi.position = pos; mi.set_meta("nl", true); mi.set_meta("lk", kind); plane.add_child(mi)
	var g := Sprite3D.new(); g.texture = _glow_tex(); g.billboard = BaseMaterial3D.BILLBOARD_ENABLED; g.modulate = Color(col.r, col.g, col.b, 0.8); g.pixel_size = sz * 6.0 / 128.0
	g.shaded = false; g.no_depth_test = false; g.transparent = true; mi.add_child(g)
	if strobe: nav_blink.append(mi)

var plumes: Array = []
func _build_plumes(L: float) -> void:
	plumes.clear()
	var nt := NoiseTexture2D.new(); nt.noise = FastNoiseLite.new(); nt.width = 128; nt.height = 128; nt.seamless = true
	var sh: Shader = load("res://shaders/packs/aircraft_physics_fx_pack_09/engine_exhaust_plume.gdshader")
	for sd in [-1.0, 1.0]:
		var mi := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(L * 0.05, L * 0.18)
		mi.mesh = qm; mi.rotation_degrees = Vector3(90, 0, 0)
		var sm := ShaderMaterial.new(); sm.shader = sh; sm.set_shader_parameter("plume_noise", nt); mi.material_override = sm
		mi.position = Vector3(float(sd) * L * 0.125, -L * 0.03, L * 0.02 + L * 0.09); mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane.add_child(mi); plumes.append(mi)


var pfx: Dictionary = {}
var _soft: GradientTexture2D
func _soft_tex() -> GradientTexture2D:
	if _soft == null:
		_soft = GradientTexture2D.new(); _soft.fill = GradientTexture2D.FILL_RADIAL; _soft.fill_from = Vector2(0.5, 0.5); _soft.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new(); g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)]); g.offsets = PackedFloat32Array([0.0, 1.0]); _soft.gradient = g
		_soft.width = 64; _soft.height = 64
	return _soft

func _emitter(key: String, sh: String, parent: Node3D, pos: Vector3, amount: int, life: float, size: float, col: Color, params: Dictionary = {}) -> void:
	if pfx.has(key) and is_instance_valid(pfx[key]): (pfx[key] as Node).queue_free()
	var g := GPUParticles3D.new(); g.amount = amount; g.lifetime = life; g.local_coords = false; g.emitting = false
	g.visibility_aabb = AABB(Vector3(-300, -100, -300), Vector3(600, 200, 600)); g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ShaderMaterial.new(); pm.shader = load(sh)
	for k in params: pm.set_shader_parameter(k, params[k])
	g.process_material = pm
	var q := QuadMesh.new(); q.size = Vector2(size, size)
	var m := StandardMaterial3D.new(); m.albedo_texture = _soft_tex(); m.albedo_color = col; m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m; g.draw_pass_1 = q; g.position = pos; parent.add_child(g); pfx[key] = g

var shocks: Array = []
var heats: Array = []
var brake_heat := 0.0
func _build_fx4(L: float) -> void:
	shocks.clear(); heats.clear(); brake_heat = 0.0
	var P2 := "res://shaders/packs2/pilot_sim_flight_engine_effects_pack_19/"
	for sd in [-1.0, 1.0]:
		var hi := MeshInstance3D.new(); var hq := QuadMesh.new(); hq.size = Vector2(3.2, 3.2); hi.mesh = hq
		hi.rotation_degrees = Vector3(0, 90, 0); hi.position = Vector3(float(sd) * (float(plc.mx) + 0.9), float(plc.gnd) + 0.5, float(plc.mz))
		var hm := ShaderMaterial.new(); hm.shader = load(P2 + "landing_gear_tire_heat.gdshader"); hi.material_override = hm; hi.visible = false
		hi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; plane.add_child(hi); heats.append(hi)

func _fx4_tick(s: Dictionary, thr: Array, dt: float) -> void:
	var tmax := 0.0
	for x in thr: tmax = maxf(tmax, float(x))
	var c: Dictionary = s.get("c", {})
	var gnd := bool(s.get("onGround", false))
	if gnd and float(c.get("brake", 0.0)) > 0.5 and float(s.get("v", 0.0)) > 15.0: brake_heat = minf(1.0, brake_heat + dt * 0.12)
	else: brake_heat = maxf(0.0, brake_heat - dt * 0.03)
	for h in heats:
		var hi: MeshInstance3D = h
		hi.visible = ultra_on and brake_heat > 0.15
		(hi.material_override as ShaderMaterial).set_shader_parameter("brake_temperature", brake_heat)

func _build_fx3(L: float) -> void:
	var P2 := "res://shaders/packs2/"
	for i in 2:
		var sd := -1.0 if i == 0 else 1.0
		_emitter("ct%d" % i, P2 + "pilot_sim_high_altitude_atmosphere_pack_23/contrail_particle_motion.gdshader", plane, Vector3(sd * L * 0.125, -L * 0.03, L * 0.12), 500, 45.0, 5.0, Color(1, 1, 1, 0.55))
		_emitter("jb%d" % i, P2 + "pilot_sim_dust_dirt_pack_22/jet_blast_ground_dust_particles.gdshader", plane, Vector3(sd * L * 0.125, -L * 0.075, L * 0.1), 120, 5.0, 4.0, Color(0.7, 0.64, 0.55, 0.35), {"blast_direction": Vector3(0, 0.08, 1.0)})
		_emitter("tk%d" % i, P2 + "pilot_sim_dust_dirt_pack_22/tire_kickup_particles.gdshader", plane, Vector3(sd * float(plc.mx), float(plc.gnd) + 0.3, float(plc.mz)), 120, 2.5, 1.2, Color(0.8, 0.8, 0.8, 0.5), {"local_direction": Vector3(0, 0.35, 1.0)})

func _fx3_tick(s: Dictionary, thr: Array, wxrain: float) -> void:
	var gnd := bool(s.get("onGround", false)); var v := float(s.get("v", 0.0)); var alt := float(s.get("alt", 0.0))
	var tmax := 0.0
	for x in thr: tmax = maxf(tmax, float(x))
	for i in 2:
		if pfx.has("ct%d" % i): (pfx["ct%d" % i] as GPUParticles3D).emitting = ultra_on and not gnd and alt > 8000.0 and tmax > 0.2 and _eng_on(s)
		if pfx.has("jb%d" % i): (pfx["jb%d" % i] as GPUParticles3D).emitting = ultra_on and gnd and tmax > 0.55 and v < 35.0 and _eng_on(s)
		if pfx.has("tk%d" % i): (pfx["tk%d" % i] as GPUParticles3D).emitting = ultra_on and gnd and v > 30.0

var beams: Array = []
var smokes: Array = []
var hazes: Array = []
func _build_fx2(L: float) -> void:
	beams.clear(); smokes.clear(); hazes.clear()
	var nt := NoiseTexture2D.new(); nt.noise = FastNoiseLite.new(); nt.width = 128; nt.height = 128; nt.seamless = true
	var ssh: Shader = load("res://shaders/packs/aircraft_physics_fx_pack_09/brake_smoke_surface.gdshader")
	for sd in [-1.0, 1.0]:
		var mi2 := MeshInstance3D.new(); var q2 := QuadMesh.new(); q2.size = Vector2(5, 5); mi2.mesh = q2
		mi2.rotation_degrees = Vector3(0, 0, 0); mi2.position = Vector3(float(sd) * float(plc.mx), float(plc.gnd) + 0.4, float(plc.mz))
		var m2 := ShaderMaterial.new(); m2.shader = ssh; m2.set_shader_parameter("smoke_noise", nt); mi2.material_override = m2; mi2.visible = false
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; plane.add_child(mi2); smokes.append(mi2)
	var gt := GradientTexture2D.new(); gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	var hsh: Shader = load("res://shaders/packs/aircraft_physics_fx_pack_09/engine_heat_haze.gdshader")
	for sd in [-1.0, 1.0]:
		var mi3 := MeshInstance3D.new(); var q3 := QuadMesh.new(); q3.size = Vector2(L * 0.07, L * 0.2); mi3.mesh = q3
		mi3.rotation_degrees = Vector3(90, 0, 0); mi3.position = Vector3(float(sd) * L * 0.125, -L * 0.03, L * 0.02 + L * 0.2)
		var m3 := ShaderMaterial.new(); m3.shader = hsh; m3.set_shader_parameter("heat_mask", gt); mi3.material_override = m3; mi3.visible = false
		mi3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; plane.add_child(mi3); hazes.append(mi3)

func _eng_on(s: Dictionary) -> bool:
	var e = s.get("eng", [1, 1])
	return float(e[0]) > 0.5 or float(e[1]) > 0.5

func _fx2_tick(s: Dictionary, thr: Array) -> void:
	var c: Dictionary = s.get("c", {})
	var sm := ultra_on and bool(s.get("onGround", false)) and float(c.get("brake", 0.0)) > 0.5 and float(s.get("v", 0.0)) > 25.0
	for m in smokes: (m as MeshInstance3D).visible = sm
	var tmax := 0.0
	for x in thr: tmax = maxf(tmax, float(x))
	for h in hazes: (h as MeshInstance3D).visible = ultra_on and tmax > 0.4 and _eng_on(s)

func _plumes_tick(thr0: Array) -> void:
	var thr: Array = [0.9, 0.9] if "--thr" in _user_args else thr0
	for i in range(plumes.size()):
		var mi: MeshInstance3D = plumes[i]
		var k := float(thr[mini(i, thr.size() - 1)]) if thr.size() > 0 else 0.0
		mi.visible = ultra_on and k > 0.35
		(mi.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.5 + k * 2.5)

# вершины модели в системе самолёта
func _model_pts(inst: Node3D) -> PackedVector3Array:
	var top := inst.get_parent()
	var vs := PackedVector3Array()
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh:
			var t: Transform3D = _rel_xf(nd as MeshInstance3D, top)
			var mesh: Mesh = (nd as MeshInstance3D).mesh
			for si in range(mesh.get_surface_count()):
				var va: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				for i in range(0, va.size()): vs.append(t * va[i])
	return vs

func _light_spots(inst: Node3D, L: float) -> Dictionary:
	var vs := _model_pts(inst)
	var z0 := 1e9; var z1 := -1e9
	for v in vs: z0 = minf(z0, v.z); z1 = maxf(z1, v.z)
	var tips := {}
	for sd in [-1.0, 1.0]:
		var mx := -1e9
		for v in vs: mx = maxf(mx, sd * v.x)
		var acc := Vector3.ZERO; var n := 0
		for v in vs:
			if sd * v.x > mx - 0.2: acc += v; n += 1
		var c := acc / maxf(n, 1.0)
		tips[sd] = Vector3(sd * (mx + 0.04), c.y, c.z)
	var tail := Vector3(0, 0, z1)
	var tb := -1e9
	for v in vs:
		if absf(v.x) < 0.8 and v.z > z1 - 0.06 * L: if v.z > tb: tb = v.z; tail = Vector3(0, v.y, v.z + 0.04)
	var ty := -1e9; var tz := 0.0
	for v in vs:
		if absf(v.x) < 0.7 and v.z > z0 + 0.25 * L and v.z < z0 + 0.65 * L and v.y > ty: ty = v.y; tz = v.z
	var fy := -1e9; var fz := 0.0
	for v in vs:
		if absf(v.x) < 0.6 and v.z > z0 + 0.75 * L and v.y > fy: fy = v.y; fz = v.z
	return {"tipL": tips[-1.0], "tipR": tips[1.0], "tail": tail, "top": Vector3(0, ty + 0.08, tz), "fin": fy, "finz": fz - 1.0}

func _build_lights(L: float) -> void:
	plumes.clear()
	_build_fx2(L)
	_build_fx3(L)
	_build_fx4(L)
	nav_blink.clear(); lights_on = false
	# места огней берём по самой модели: законцовки крыльев, хвостовой конус, верх фюзеляжа
	var sp := _light_spots(plane.get_child(0) as Node3D, L)
	var tl: Vector3 = sp.tipL; var tr: Vector3 = sp.tipR
	_blink_light(tl, Color(1, 0.1, 0.1), 0.12, false)
	_blink_light(tr, Color(0.1, 1, 0.2), 0.12, false)
	_blink_light(sp.tail, Color(1, 1, 1), 0.1, false)
	_blink_light(tl + Vector3(0, 0.05, 0.25), Color(1, 1, 1), 0.1, true, "strobe")
	_blink_light(tr + Vector3(0, 0.05, 0.25), Color(1, 1, 1), 0.1, true, "strobe")
	_blink_light(sp.top, Color(1, 0.15, 0.1), 0.14, true, "beacon")   # маяк на верху фюзеляжа
	_blink_light(Vector3(0, -1.9, -L * 0.34), Color(1, 1, 0.9), 0.14, false, "land")    # фара
	lland = SpotLight3D.new(); lland.position = Vector3(0, -1.8, -L * 0.34); lland.rotation_degrees = Vector3(-6, 0, 0)
	lland.spot_range = 700.0; lland.spot_angle = 16.0; lland.light_energy = 6.0; lland.light_color = Color(1, 1, 0.92); plane.add_child(lland)
	ltaxi = SpotLight3D.new(); ltaxi.position = Vector3(0, -1.9, -L * 0.36); ltaxi.rotation_degrees = Vector3(-17, 0, 0)
	ltaxi.spot_range = 160.0; ltaxi.spot_angle = 42.0; ltaxi.light_energy = 3.0; ltaxi.light_color = Color(1, 0.97, 0.88); plane.add_child(ltaxi)
	# подсветка логотипа на киле
	llogo = OmniLight3D.new(); llogo.position = Vector3(0, float(sp.fin) * 0.8, float(sp.finz)); llogo.omni_range = 9.0; llogo.light_energy = 1.4; plane.add_child(llogo)
	logo_m = MeshInstance3D.new(); plane.add_child(logo_m)   # раньше здесь висел светящийся прямоугольник — убран
	llogo.visible = false; logo_m.visible = false

func _lights_ready() -> void:
	toggle_lights()

func _blink_tick() -> void:
	var t := Time.get_ticks_msec() % 1200
	for i in range(nav_blink.size()):
		var on := (t < 90) or (t > 180 and t < 270) if i < 2 else t < 500
		(nav_blink[i] as Node3D).visible = on and lights_on and bool(lg.get(str((nav_blink[i] as Node3D).get_meta("lk")), true))

# ---------- подготовка к вылету: телетрап, посадка, багаж, заправка, буксировщик ----------
const BOARD_T := 14.0
var board: Node3D
var boarding_on := false
var bd := {}
var board_L := 37.0
var _pm := {}
func _m(c: Color, alpha := 1.0) -> StandardMaterial3D:
	var k := "%s%s" % [c, alpha]
	if not _pm.has(k):
		var sm := StandardMaterial3D.new(); sm.albedo_color = Color(c.r, c.g, c.b, alpha); sm.roughness = 0.7
		if alpha < 1.0: sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pm[k] = sm
	return _pm[k]

func _box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, alpha := 1.0) -> MeshInstance3D:
	var bm := BoxMesh.new(); bm.size = size
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.material_override = _m(col, alpha); mi.position = pos; parent.add_child(mi); return mi

func _cyl(parent: Node3D, r: float, h: float, col: Color, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = h
	var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = _m(col); mi.position = pos; mi.rotation_degrees = rot; parent.add_child(mi); return mi

# человек: туловище, голова, качающиеся руки и ноги
func _person(col: Color, crew: bool, bag := false) -> Dictionary:
	var root := Node3D.new()
	_box(root, Vector3(0.44, 0.62, 0.26), col, Vector3(0, 1.18, 0))
	var hm := SphereMesh.new(); hm.radius = 0.13; hm.height = 0.26
	var hd := MeshInstance3D.new(); hd.mesh = hm; hd.material_override = _m(Color(0.9, 0.72, 0.58)); hd.position = Vector3(0, 1.6, 0); root.add_child(hd)
	if crew: _box(root, Vector3(0.3, 0.08, 0.3), Color(0.08, 0.1, 0.2), Vector3(0, 1.75, 0))
	var parts := {"root": root}
	for sd in [-1, 1]:
		var lg := Node3D.new(); lg.position = Vector3(sd * 0.11, 0.88, 0); root.add_child(lg)
		_box(lg, Vector3(0.15, 0.86, 0.17), Color(0.15, 0.17, 0.25), Vector3(0, -0.43, 0))
		var ar := Node3D.new(); ar.position = Vector3(sd * 0.28, 1.45, 0); root.add_child(ar)
		_box(ar, Vector3(0.1, 0.6, 0.12), col, Vector3(0, -0.3, 0))
		parts["l" if sd < 0 else "r"] = lg; parts["a" + ("l" if sd < 0 else "r")] = ar
	if bag: _box(root, Vector3(0.18, 0.32, 0.4), Color(0.2, 0.2, 0.25), Vector3(0.4, 0.45, 0))
	return parts

func _build_boarding(L: float):
	board_L = L
	bd.clear()
	board = Node3D.new(); plane.add_child(board)
	var gs := gnd            # уровень площадки относительно центра самолёта
	var zd := -L * 0.30       # передняя левая дверь
	var fl := 3.15            # высота пола телетрапа совпадает с уровнем двери самолёта
	var padm: MeshInstance3D = _box(board, Vector3(230, 0.12, L * 2.6), Color(1, 1, 1), Vector3(69, gs - 0.06, 0))
	var sm := StandardMaterial3D.new(); sm.albedo_texture = mip_tex("res://assets/tex/det_r.png"); sm.albedo_color = Color(0.72, 0.73, 0.75); sm.uv1_triplanar = true; sm.uv1_scale = Vector3(0.18, 0.18, 0.18); sm.roughness = 0.95
	padm.material_override = sm
	# Служебная полоса у правого края перрона — въезд для наземной техники.
	_box(board, Vector3(6.5, 0.05, L * 2.5), Color(0.11, 0.12, 0.14), Vector3(150.0, gs - 0.025, 0.0))
	_box(board, Vector3(0.14, 0.025, L * 2.5), Color(0.91, 0.78, 0.24), Vector3(146.7, gs + 0.012, 0.0))
	_box(board, Vector3(0.14, 0.025, L * 2.5), Color(0.91, 0.78, 0.24), Vector3(153.3, gs + 0.012, 0.0))
	for lane_mark in range(9):
		var lane_z := -L * 1.08 + float(lane_mark) * L * 0.27
		_box(board, Vector3(0.18, 0.025, 2.8), Color(0.94, 0.94, 0.9), Vector3(150.0, gs + 0.014, lane_z))
	_box(board, Vector3(0.3, 0.02, 40), Color(0.95, 0.8, 0.1), Vector3(0, gs + 0.01, -L * 0.5 - 22))
	build_stands(board, 170.0, 0.0)
	# телетрап: стеклянный тоннель, выдвигается к двери
	var br := Node3D.new(); br.name = "bridge"; br.position.y = gs + 0.07; board.add_child(br)
	bd["bridge"] = br
	_box(br, Vector3(1, 0.15, 2.6), Color(0.55, 0.56, 0.6), Vector3(0, fl - 0.08, 0))
	_box(br, Vector3(1, 0.15, 2.6), Color(0.8, 0.8, 0.84), Vector3(0, fl + 2.6, 0))
	_box(br, Vector3(1, 2.6, 0.08), Color(0.35, 0.5, 0.6), Vector3(0, fl + 1.3, 1.3), 0.45)
	_box(br, Vector3(1, 2.6, 0.08), Color(0.35, 0.5, 0.6), Vector3(0, fl + 1.3, -1.3), 0.45)
	_cyl(br, 1.7, 2.9, Color(0.85, 0.85, 0.88), Vector3(0, fl + 1.2, 0), Vector3(0, 0, 0))
	_box(board, Vector3(0.6, fl - gs, 0.6), Color(0.3, 0.3, 0.34), Vector3(-6, gs + (fl - gs) * 0.5, zd))
	# неподвижная часть телетрапа: от стены терминала вперёд от носа до угла у двери
	var bD := 50.0 + zd; bd["D"] = bD
	var bz := zd - bD * 0.5
	_box(board, Vector3(2.6, 0.15, bD), Color(0.55, 0.56, 0.6), Vector3(-8.5, fl - 0.08, bz))
	_box(board, Vector3(2.8, 0.15, bD), Color(0.8, 0.8, 0.84), Vector3(-8.5, fl + 2.6, bz))
	_box(board, Vector3(0.08, 2.6, bD), Color(0.35, 0.5, 0.6), Vector3(-7.2, fl + 1.3, bz), 0.45)
	_box(board, Vector3(0.08, 2.6, bD), Color(0.35, 0.5, 0.6), Vector3(-9.8, fl + 1.3, bz), 0.45)
	_box(board, Vector3(0.7, fl - gs, 0.7), Color(0.3, 0.3, 0.34), Vector3(-8.5, gs + (fl - gs) * 0.5, zd - bD * 0.7))
	_box(board, Vector3(3.6, 3.4, 0.3), Color(0.6, 0.66, 0.74), Vector3(-8.5, fl + 1.5, zd - bD - 0.1))   # переходная секция у терминала
	# здание терминала: стена стоит у начала телетрапа
	var tzf := zd - bD - 0.3
	_box(board, Vector3(190, 12, 36), Color(0.8, 0.82, 0.86), Vector3(40, gs + 6, tzf - 18.0))
	_box(board, Vector3(190, 5.8, 0.4), Color(0.16, 0.3, 0.45), Vector3(40, gs + 5.4, tzf + 0.1))
	for mx_ in range(-2, 33):
		_box(board, Vector3(0.5, 6.2, 0.6), Color(0.85, 0.86, 0.9), Vector3(-55.0 + mx_ * 6.0, gs + 5.4, tzf + 0.25))
	_box(board, Vector3(194, 0.7, 7.0), Color(0.92, 0.93, 0.95), Vector3(40, gs + 12.2, tzf + 3.0))
	_box(board, Vector3(190, 1.2, 0.5), Color(0.1, 0.25, 0.5), Vector3(40, gs + 9.8, tzf + 0.4))
	# люди
	var pax := []
	var cols := [Color(0.8, 0.25, 0.2), Color(0.2, 0.45, 0.8), Color(0.9, 0.7, 0.2), Color(0.3, 0.65, 0.4), Color(0.6, 0.35, 0.7), Color(0.85, 0.85, 0.85), Color(0.25, 0.25, 0.3)]
	for i in range(34):
		var crew := i < 4
		var p := _person(Color(0.08, 0.12, 0.3) if crew else cols[i % cols.size()], crew, i % 3 == 1)
		board.add_child(p.root); p["t0"] = 0.4 + i * 0.2 if crew else 1.6 + (i - 4) * 0.21; p["lane"] = randf_range(-0.8, 0.8); pax.append(p)
	bd["pax"] = pax
	# Автобусная доставка части пассажиров от терминала к стоянке самолёта.
	var shuttle := Node3D.new()
	shuttle.name = "PassengerShuttleBus"
	board.add_child(shuttle)
	if _ground_model(shuttle, "apron-passenger-bus-c46aef", Vector3.ZERO, PI, 10.0) == null:
		_veh_bus(shuttle, Vector3.ZERO, PI)
	bd["shuttle"] = shuttle
	# Первая группа пассажиров выходит к трапу после прибытия автобуса.
	for pi in range(mini(8, pax.size())):
		# Пассажиры начинают путь только после того, как автобус подъехал к зоне высадки.
		pax[pi]["t0"] = float(pax[pi]["t0"]) + 7.0
	# наземный персонал: регулировщик у носа, заправщик, багаж
	var mar := _person(Color(1.0, 0.5, 0.1), false); board.add_child(mar.root); mar.root.position = Vector3(-3.5, gs, -L * 0.5 - 7); mar.root.rotation.y = PI; bd["mar"] = mar
	var rmp := _person(Color(1.0, 0.5, 0.1), false); board.add_child(rmp.root); rmp.root.position = Vector3(9.5, gs, -L * 0.06); rmp.root.rotation.y = PI * 0.5; bd["rmp"] = rmp
	var fuel := Node3D.new(); board.add_child(fuel); bd["fuel"] = fuel
	var fuel_model := _ground_model(fuel, "aviation-fuel-tanker-truck-37ed29", Vector3.ZERO, PI, 8.0)
	if fuel_model == null:
		_veh_fuel(fuel, Vector3.ZERO, 0.0).rotation.y = 0.0
	# багажный погрузчик: наклонная лента и чемоданы
	var belt_model := _ground_model(board, "belt-loader-3d84fd", Vector3(5.2, gs, L * 0.12), 0.0, 6.0)
	var baggage_tug: Node3D = null
	if belt_model == null:
		var belt := _box(board, Vector3(6.4, 0.16, 0.9), Color(0.2, 0.2, 0.22), Vector3(5.2, gs + 1.35, L * 0.12))
		belt.rotation_degrees = Vector3(0, 0, 24)
		baggage_tug = _veh_tractor(board, Vector3(10.5, gs, L * 0.12), 0.0, 2)
		baggage_tug.rotation.y = PI * 0.5
	else:
		baggage_tug = _gate_vehicle(board, "baggage-tug-fb69f7", 3.2)   # держатель, чтобы тягач ехал носом вперёд
		if baggage_tug != null:
			baggage_tug.position = Vector3(10.5, gs, L * 0.12); baggage_tug.rotation.y = -PI * 0.5
			_ground_baggage_carts(baggage_tug, 2)
		else:
			baggage_tug = _veh_tractor(board, Vector3(10.5, gs, L * 0.12), 0.0, 2)
			baggage_tug.rotation.y = PI * 0.5
	bd["baggage_tug"] = baggage_tug
	var bags := []
	for i in range(6):
		var bg := _box(board, Vector3(0.7, 0.4, 0.5), Color.from_hsv(randf(), 0.5, 0.6), Vector3(0, 0, 0)); bags.append(bg)
	bd["bags"] = bags
	# кейтеринг на задней левой двери
	var cat := Node3D.new(); board.add_child(cat); bd["cat"] = cat
	if _ground_model(cat, "catering-truck-496150", Vector3.ZERO, PI * 0.5, 6.0) == null:
		_veh_catering(cat, Vector3.ZERO, 0.0).rotation.y = PI * 0.5
	var gpu := Node3D.new(); gpu.name = "GroundPowerUnit"; board.add_child(gpu); bd["gpu"] = gpu
	if _ground_model(gpu, "ground-power-unit-326361", Vector3.ZERO, PI * 0.5, 2.5) == null:
		_box(gpu, Vector3(1.7, 1.1, 2.5), Color(0.24, 0.27, 0.3), Vector3(0, 0.95, 0))
		_wheels(gpu, [-0.72, 0.72], [-0.72, 0.72], 0.24, 0.0)
	gpu.visible = false
	# Кабель наземного питания: появляется только после остановки GPU у борта.
	var gpu_cable := Node3D.new(); gpu_cable.name = "GroundPowerCable"; board.add_child(gpu_cable); bd["gpu_cable"] = gpu_cable
	var cable_span := maxf(4.0, 8.8)
	var cable := _box(gpu_cable, Vector3(0.11, 0.10, cable_span), Color(0.045, 0.05, 0.055), Vector3(-7.6, gs + 0.22, -L * 0.18))
	cable.rotation.y = PI * 0.5
	var cable_connector := _box(gpu_cable, Vector3(0.28, 0.22, 0.42), Color(0.92, 0.68, 0.12), Vector3(-3.2, gs + 0.28, -L * 0.18))
	cable_connector.rotation.y = PI * 0.5
	gpu_cable.visible = false
	# Небольшая уборочная бригада обслуживает салон у задней двери.
	var cleaners: Array = []
	for ci in range(2):
		var cleaner := _person(Color(0.12, 0.32, 0.72), false)
		board.add_child(cleaner.root)
		cleaner.root.position = Vector3(-13.0 - float(ci) * 1.1, gs, L * 0.22 + float(ci) * 2.0)
		cleaner.root.rotation.y = PI * 0.5
		cleaner["service_offset"] = float(ci)
		cleaners.append(cleaner)
	bd["cleaners"] = cleaners
	var cleaning_cart := Node3D.new(); cleaning_cart.name = "CabinCleaningCart"; board.add_child(cleaning_cart)
	_box(cleaning_cart, Vector3(0.85, 0.72, 0.62), Color(0.9, 0.92, 0.94), Vector3.ZERO)
	_box(cleaning_cart, Vector3(0.9, 0.12, 0.68), Color(0.12, 0.38, 0.72), Vector3(0, 0.42, 0))
	_wheels(cleaning_cart, [-0.38, 0.38], [-0.22, 0.22], 0.13, -0.55)
	bd["clean_cart"] = cleaning_cart
	var plat := _box(cat, Vector3(2.4, 0.2, 2.2), Color(0.7, 0.72, 0.78), Vector3(6.0, 1.4, 0.0)); bd["plat"] = plat
	# Автотрап подъезжает к передней двери с борта; поворот разворачивает лестницу к фюзеляжу.
	var stairs := Node3D.new()
	stairs.name = "PassengerStairs"
	stairs.position = Vector3(-20.0, gs, zd)
	board.add_child(stairs)
	var stairs_model := _ground_model(stairs, "airstairs-truck-de0f4b", Vector3.ZERO, PI * 0.5, 5.2)
	if stairs_model == null:
		var stairs_fallback := _veh_stairs(stairs, Vector3.ZERO, 0.0)
		stairs_fallback.rotation.y = PI * 0.5
		stairs_fallback.set_meta("ground_yaw_offset", PI * 0.5)
	stairs.visible = false
	bd["stairs"] = stairs
	# буксировщик заходит к носу
	var tug := Node3D.new(); board.add_child(tug); bd["tug"] = tug
	if _ground_model(tug, "pushback-tug-8eab46", Vector3.ZERO, 0.0, 4.0) == null:
		_veh_tug(tug, Vector3.ZERO, 0.0)
	# Буксировщик ставится относительно фактической координаты носовой стойки
	# из PLACE, а не по половине длины фюзеляжа: у разных самолётов стойка
	# расположена на разном расстоянии от центра модели.
	var nose_gear_z := float(plc.get("nz", -L * 0.28))
	var nose_wheel_center := Vector3(0.0, gs + 1.0, nose_gear_z)
	var nose_wheel_radius := 0.35
	var nose_wheel_span := 0.16
	# Центрируем захват по всем шинам носовой стойки: это важно для двухколёсных тележек.
	if gear != null and is_instance_valid(gear):
		var nose_legs: Array = gear.get_meta("legs", [])
		if not nose_legs.is_empty():
			var nose_leg := nose_legs[0] as Node3D
			if nose_leg != null and is_instance_valid(nose_leg):
				var nose_wheels: Array = nose_leg.get_meta("wheels", [])
				var wheel_positions: Array[Vector3] = []
				var wheel_radii: Array[float] = []
				var wheel_spans: Array[float] = []
				for wheel_value in nose_wheels:
					var nose_wheel := wheel_value as Node3D
					if nose_wheel == null or not is_instance_valid(nose_wheel): continue
					var wheel_pos: Vector3 = plane.to_local(nose_wheel.global_position)
					wheel_positions.append(wheel_pos)
					wheel_radii.append(float(nose_wheel.get_meta("radius", nose_wheel_radius)))
					wheel_spans.append(absf(wheel_pos.x) + float(nose_wheel.get_meta("tire_width", 0.28)) * 0.5)
				if not wheel_positions.is_empty():
					var center_sum := Vector3.ZERO
					for wheel_pos in wheel_positions: center_sum += wheel_pos
					nose_wheel_center = center_sum / float(wheel_positions.size())
					nose_wheel_radius = wheel_radii.max()
					nose_wheel_span = maxf(nose_wheel_span, wheel_spans.max())
	var tug_pos := Vector3(0.0, gs, nose_gear_z - 3.0)
	push_tug = Node3D.new(); push_tug.name = "PlayerPushbackTug"; plane.add_child(push_tug); push_tug.visible = false
	if _ground_model(push_tug, "pushback-tug-8eab46", tug_pos, 0.0, 4.0) == null:
		_veh_tug(push_tug, tug_pos, 0.0)
	# Платформа towbarless-тягача расположена по центру реального колеса,
	# а боковые направляющие берут шину в захват, а не упираются в нос фюзеляжа.
	push_coupler = Node3D.new(); push_coupler.name = "NoseGearCoupler"; plane.add_child(push_coupler)
	var cradle_mat := StandardMaterial3D.new()
	cradle_mat.albedo_color = Color(0.32, 0.36, 0.41); cradle_mat.metallic = 0.78; cradle_mat.roughness = 0.32
	var deck_mesh := BoxMesh.new(); deck_mesh.size = Vector3(maxf(0.72, (nose_wheel_span + 0.16) * 2.0), 0.13, maxf(0.72, nose_wheel_radius * 2.0))
	var deck := MeshInstance3D.new(); deck.mesh = deck_mesh; deck.material_override = cradle_mat
	deck.position = nose_wheel_center + Vector3(0.0, -nose_wheel_radius * 0.72, 0.0); push_coupler.add_child(deck)
	for side in [-1.0, 1.0]:
		var rail_mesh := BoxMesh.new(); rail_mesh.size = Vector3(0.10, maxf(0.20, nose_wheel_radius * 0.9), maxf(0.52, nose_wheel_radius * 1.5))
		var rail := MeshInstance3D.new(); rail.mesh = rail_mesh; rail.material_override = cradle_mat
		rail.position = nose_wheel_center + Vector3(float(side) * (nose_wheel_span + 0.06), -nose_wheel_radius * 0.18, 0.0); push_coupler.add_child(rail)
	push_coupler.visible = false
	# конусы
	var cn := CylinderMesh.new(); cn.top_radius = 0.02; cn.bottom_radius = 0.22; cn.height = 0.6
	for q in [[-5.5, -L * 0.5 - 3.0], [5.5, -L * 0.5 - 3.0], [-14.0, -L * 0.1], [14.0, L * 0.35], [-14.0, L * 0.4], [11.0, -L * 0.3]]:
		board.add_child(_mk(cn, Color(1, 0.45, 0.1), Vector3(q[0], gs + 0.3, q[1])))
	# проблесковый маяк
	var bm := SphereMesh.new(); bm.radius = 0.2; bm.height = 0.4
	var bc := _mk(bm, Color(1, 0.1, 0.1), Vector3(0, 2.6, -L * 0.05)); (bc.material_override as StandardMaterial3D).emission_enabled = true; (bc.material_override as StandardMaterial3D).emission = Color(1, 0.1, 0.1)
	board.add_child(bc); bd["beacon"] = bc

# телетрап: ротонда у терминала, гармошка из секций, кабина у двери, опора на колёсах
func _jetway(par: Node3D, o: Vector3, z_end: float) -> void:
	var zl := o.z - z_end
	_cyl(par, 2.6, 3.6, Color(0.6, 0.63, 0.68), Vector3(o.x, 5.2, o.z - 0.5))
	var secs := 5
	for i in range(secs):
		var t := float(i) / float(secs)
		var w := lerpf(3.4, 2.6, t)
		var zc := o.z - zl * (t + 0.5 / secs)
		_box(par, Vector3(w, 3.0, zl / secs * 0.92), Color(0.82, 0.84, 0.88), Vector3(o.x, 5.0 - t * 0.6, zc))
		_box(par, Vector3(w + 0.1, 0.9, zl / secs * 0.92), Color(0.25, 0.4, 0.55), Vector3(o.x, 5.3 - t * 0.6, zc))
		_box(par, Vector3(w + 0.2, 3.1, 0.12), Color(0.35, 0.37, 0.4), Vector3(o.x, 5.0 - t * 0.6, zc - zl / secs * 0.47))
	# Две тонкие LED-линии вдоль крыши телетрапа — включаются вместе с ночным светом.
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(0.48, 0.82, 1.0)
	led_mat.emission_enabled = true
	led_mat.emission = Color(0.22, 0.62, 1.0)
	led_mat.emission_energy_multiplier = 1.25
	led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side in [-1.0, 1.0]:
		var roof_led := _box(par, Vector3(0.12, 0.07, absf(zl) * 0.90), Color(0.48, 0.82, 1.0), Vector3(o.x + side * 1.18, 6.58, (o.z + z_end) * 0.5))
		roof_led.material_override = led_mat
		roof_led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		roof_led.visible = light_k > 0.5
		roof_led.add_to_group("airport_jetway_lights")
	# Световые маркеры переходной секции у двери самолёта.
	var door_marker := _box(par, Vector3(0.28, 0.34, 0.10), Color(0.18, 0.92, 0.52), Vector3(o.x, 5.15, z_end - 2.1))
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.12, 0.72, 0.42)
	door_mat.emission_enabled = true
	door_mat.emission = Color(0.08, 0.95, 0.48)
	door_mat.emission_energy_multiplier = 0.85
	door_marker.material_override = door_mat
	door_marker.visible = light_k > 0.5
	door_marker.add_to_group("airport_jetway_lights")
	_cyl(par, 1.9, 3.2, Color(0.7, 0.72, 0.76), Vector3(o.x, 4.4, z_end - 1.0))
	_box(par, Vector3(0.6, 4.0, 0.6), Color(0.9, 0.8, 0.1), Vector3(o.x - 1.2, 2.0, z_end + 1.5))
	_box(par, Vector3(0.6, 4.0, 0.6), Color(0.9, 0.8, 0.1), Vector3(o.x + 1.2, 2.0, z_end + 1.5))
	_box(par, Vector3(3.0, 0.4, 0.8), Color(0.2, 0.2, 0.22), Vector3(o.x, 0.4, z_end + 1.5))
	for sx in [-1.2, 1.2]: _cyl(par, 0.4, 0.5, Color(0.05, 0.05, 0.06), Vector3(o.x + sx, 0.4, z_end + 1.5), Vector3(0, 0, 90))

# ---------- наземные машины ----------
func _wheels(par: Node3D, xs: Array, zs: Array, r: float, gs: float) -> void:
	for x in xs:
		for z in zs:
			var pivot := Node3D.new()
			pivot.name = "GroundWheel"
			pivot.position = Vector3(x, gs + r, z)
			par.add_child(pivot)
			var wheel_nodes: Array = par.get_meta("ground_wheels", [])
			wheel_nodes.append(pivot)
			par.set_meta("ground_wheels", wheel_nodes)
			_cyl(pivot, r, 0.32, Color(0.06, 0.06, 0.07), Vector3.ZERO, Vector3(0, 0, 90))
			_cyl(pivot, r * 0.5, 0.34, Color(0.6, 0.62, 0.66), Vector3.ZERO, Vector3(0, 0, 90))

func _veh_fuel(par: Node3D, o: Vector3, gs: float) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(2.5, 0.35, 8.0), Color(0.15, 0.15, 0.17), Vector3(0, gs + 0.75, 0))
	_box(v, Vector3(2.5, 1.9, 1.9), Color(0.95, 0.95, 0.97), Vector3(0, gs + 1.7, -3.1))
	_box(v, Vector3(2.3, 0.8, 0.05), Color(0.2, 0.3, 0.4), Vector3(0, gs + 2.1, -4.07))
	_cyl(v, 1.2, 5.2, Color(0.92, 0.2, 0.12), Vector3(0, gs + 2.2, 1.1), Vector3(90, 0, 0))
	_box(v, Vector3(2.45, 0.12, 5.2), Color(0.95, 0.95, 0.95), Vector3(0, gs + 2.45, 1.1)).scale = Vector3(1, 1, 1)
	_box(v, Vector3(1.4, 0.3, 4.6), Color(0.7, 0.7, 0.72), Vector3(0, gs + 3.45, 1.1))
	_cyl(v, 0.07, 6.0, Color(0.1, 0.1, 0.1), Vector3(-1.3, gs + 1.5, 1.0), Vector3(90, 0, 0))
	_wheels(v, [-1.1, 1.1], [-3.0, 1.2, 2.9], 0.5, gs)
	_box(v, Vector3(0.4, 0.15, 0.15), Color(1, 0.6, 0.1), Vector3(0, gs + 2.75, -3.1))
	_add_service_beacon(v, Vector3(0.0, gs + 3.62, 1.1))
	return v

func _veh_tug(par: Node3D, o: Vector3, gs: float) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(2.3, 0.7, 4.0), Color(0.75, 0.12, 0.1), Vector3(0, gs + 0.7, 0))
	_box(v, Vector3(2.1, 1.2, 1.7), Color(0.8, 0.14, 0.12), Vector3(0, gs + 1.55, 0.7))
	_box(v, Vector3(1.9, 0.6, 0.05), Color(0.2, 0.3, 0.4), Vector3(0, gs + 1.7, -0.17))
	_box(v, Vector3(2.3, 0.08, 2.0), Color(0.2, 0.2, 0.22), Vector3(0, gs + 2.2, 0.7))
	_wheels(v, [-1.0, 1.0], [-1.3, 1.3], 0.45, gs)
	_box(v, Vector3(0.12, 0.12, 3.0), Color(0.2, 0.2, 0.22), Vector3(0, gs + 0.55, -3.2))
	_add_service_beacon(v, Vector3(0.0, gs + 2.3, 0.7))
	return v

func _veh_tractor(par: Node3D, o: Vector3, gs: float, carts := 2) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(1.4, 0.5, 2.2), Color(0.95, 0.8, 0.1), Vector3(0, gs + 0.55, 0))
	_box(v, Vector3(1.3, 1.1, 1.0), Color(0.95, 0.8, 0.1), Vector3(0, gs + 1.15, 0.4))
	_box(v, Vector3(1.3, 0.05, 1.0), Color(0.25, 0.3, 0.35), Vector3(0, gs + 1.4, -0.1))
	_wheels(v, [-0.6, 0.6], [-0.7, 0.8], 0.3, gs)
	for c in range(carts):
		var z := -2.6 - c * 3.3
		_box(v, Vector3(1.8, 0.18, 2.8), Color(0.45, 0.47, 0.5), Vector3(0, gs + 0.42, z))
		_box(v, Vector3(1.7, 0.7, 0.1), Color(0.5, 0.5, 0.55), Vector3(0, gs + 0.8, z - 1.3))
		_wheels(v, [-0.8, 0.8], [z - 0.8, z + 0.8], 0.22, gs)
		_box(v, Vector3(0.12, 0.12, 0.8), Color(0.2, 0.2, 0.22), Vector3(0, gs + 0.45, z + 1.6))
		for q in range(3): _box(v, Vector3(0.6, 0.35, 0.45), Color.from_hsv(randf(), 0.5, 0.55), Vector3(-0.4 + q * 0.4, gs + 0.72, z + randf_range(-0.6, 0.6)))
	_add_service_beacon(v, Vector3(0.0, gs + 1.68, 0.35))
	return v

func _veh_catering(par: Node3D, o: Vector3, gs: float) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(2.4, 0.5, 6.0), Color(0.2, 0.2, 0.22), Vector3(0, gs + 0.7, 0))
	_box(v, Vector3(2.4, 2.2, 1.8), Color(0.95, 0.95, 0.97), Vector3(0, gs + 1.9, -2.1))
	_box(v, Vector3(2.2, 0.7, 0.05), Color(0.2, 0.3, 0.4), Vector3(0, gs + 2.3, -3.03))
	_box(v, Vector3(2.4, 2.3, 3.6), Color(0.88, 0.9, 0.93), Vector3(0, gs + 2.0, 1.4))
	_box(v, Vector3(2.5, 0.12, 3.7), Color(0.9, 0.2, 0.15), Vector3(0, gs + 3.2, 1.4))
	_wheels(v, [-1.1, 1.1], [-2.1, 1.0, 2.4], 0.5, gs)
	_add_service_beacon(v, Vector3(0.0, gs + 3.22, 1.4))
	return v

func _veh_bus(par: Node3D, o: Vector3, gs: float) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(2.5, 2.4, 11.0), Color(0.92, 0.55, 0.12), Vector3(0, gs + 1.5, 0))
	_box(v, Vector3(2.52, 0.9, 10.0), Color(0.2, 0.3, 0.4), Vector3(0, gs + 1.9, 0))
	_box(v, Vector3(2.3, 0.1, 10.5), Color(0.95, 0.95, 0.95), Vector3(0, gs + 2.75, 0))
	_wheels(v, [-1.1, 1.1], [-3.6, 3.6], 0.5, gs)
	_add_service_beacon(v, Vector3(0.0, gs + 2.82, 0.0))
	return v

func _veh_stairs(par: Node3D, o: Vector3, gs: float) -> Node3D:
	var v := Node3D.new(); v.position = o; par.add_child(v)
	_box(v, Vector3(1.8, 0.7, 3.2), Color(0.9, 0.9, 0.95), Vector3(0, gs + 0.7, 0))
	_box(v, Vector3(1.4, 0.12, 5.2), Color(0.55, 0.57, 0.6), Vector3(0, gs + 1.6, 2.4)).rotation_degrees = Vector3(-20, 0, 0)
	_box(v, Vector3(1.8, 0.12, 1.8), Color(0.55, 0.57, 0.6), Vector3(0, gs + 2.6, -0.6))
	_box(v, Vector3(0.06, 0.9, 1.8), Color(0.9, 0.8, 0.1), Vector3(-0.85, gs + 3.0, -0.6)); _box(v, Vector3(0.06, 0.9, 1.8), Color(0.9, 0.8, 0.1), Vector3(0.85, gs + 3.0, -0.6))
	_wheels(v, [-0.8, 0.8], [-1.0, 0.9], 0.4, gs)
	_add_service_beacon(v, Vector3(0.0, gs + 3.5, -0.6))
	return v

func _walk(p: Dictionary, t: float, ph: float, amp := 0.7):
	var s := sin(t * 9.0 + ph) * amp
	p.l.rotation.x = s; p.r.rotation.x = -s; p.al.rotation.x = -s * 0.8; p.ar.rotation.x = s * 0.8

func board_phase(t: float) -> String:
	if t < 1.5: return "Экипаж прибывает, наземная бригада готовит самолёт"
	if t < 9.0: return "Посадка пассажиров, погрузка багажа и заправка"
	if t < 10.5: return "Двери закрываются, телетрап отъезжает"
	return "Подключён буксировщик — готовность к запуску"

# деайсер подъезжает к крылу и поливает его жидкостью, пока идёт посадка
func _deice_tick(t: float, gs: float) -> void:
	if board == null or not is_instance_valid(board): return
	var service_parent := board.get_parent() as Node3D
	if not is_instance_valid(service_parent): return
	var live := deice_rig != null and is_instance_valid(deice_rig) and deice_rig.get_parent() == service_parent
	if not deice_on:
		if live: deice_rig.visible = false
		return
	if not live:
		# Отдельный узел на самолёте: деайсер виден и вне экрана посадки пассажиров.
		deice_rig = Node3D.new(); service_parent.add_child(deice_rig)
		if _ground_model(deice_rig, "de-icing-truck-36f09e", Vector3.ZERO, 0.0, 8.0) == null:
			_box(deice_rig, Vector3(2.6, 2.4, 8.0), Color(0.85, 0.85, 0.2), Vector3(0, 1.6, 0))
		var p := CPUParticles3D.new(); p.name = "spray"
		p.amount = 160; p.lifetime = 1.0; p.local_coords = false
		var q := QuadMesh.new(); q.size = Vector2(0.7, 0.7); p.mesh = q
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.75, 1.0, 0.8, 0.45); p.material_override = m
		m.albedo_texture = _glow_tex()
		p.spread = 14.0; p.initial_velocity_min = 7.0; p.initial_velocity_max = 10.0; p.gravity = Vector3(0, -7, 0)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deice_rig.add_child(p); p.position = Vector3(0, 6.0, 0)
	var service_time := deice_service_elapsed if deice_service_active else t
	var spot := Vector3(board_L * 0.40 + 5.0, gs, board_L * 0.12)
	_service_vehicle_trip(deice_rig, service_time, 0.6, 5.0, 12.8, 5.0, _svc_path("deice"))
	var spray := deice_rig.get_node("spray") as CPUParticles3D
	spray.emitting = service_time > 5.8 and service_time < 12.6
	# Струя всегда направлена к фюзеляжу, независимо от разворота машины.
	spray.direction = deice_rig.global_basis.orthonormalized().inverse() * Vector3(-1.0, 0.3, 0.0)

# ---------- ручное меню наземных служб (режим осмотра самолёта) ----------
var svc_manual := false
var board_services: Dictionary = {}
func configure_board_services(selected: Dictionary) -> void:
	board_services = selected.duplicate(true)
func _board_service_enabled(key: String, default_value := false) -> bool:
	return bool(board_services.get(key, default_value))
var deice_on := false   # заказана обработка от льда (из sim.js)
var deice_rig: Node3D
var deice_service_active := false
var deice_service_complete := false
var deice_service_seen := false
var deice_service_elapsed := 0.0
var push_tug: Node3D
var push_coupler: Node3D
var svc := {"jet": 0.0, "stairs": 0.0, "fuel": 0.0, "cat": 0.0, "tug": 0.0, "gpu": 0.0}
var svc_goal := {"jet": 0.0, "stairs": 0.0, "fuel": 0.0, "cat": 0.0, "tug": 0.0, "gpu": 0.0}
var walk_on := false
func svc_reset() -> void:
	for k in svc: svc[k] = 0.0; svc_goal[k] = 0.0
	walk_on = false
func svc_toggle(k: String) -> void:
	if k == "walk": walk_on = not walk_on; return
	if not svc_goal.has(k): return
	var target := 1.0 - float(svc_goal[k])
	# Телетрап и автотрап занимают одну зону у двери: одновременно не ставим их.
	if target > 0.5:
		if k == "jet": svc_goal["stairs"] = 0.0
		elif k == "stairs": svc_goal["jet"] = 0.0
	svc_goal[k] = target
# Вращение колёс и поворот передней оси. Ссылки на узлы собираются один раз при загрузке модели.
func _animate_ground_vehicle(vehicle: Node3D, travelled: float, steering_angle: float) -> void:
	var rigs: Array[Node3D] = []
	if vehicle.has_meta("ground_wheels"):
		rigs.append(vehicle)
	for child in vehicle.get_children():
		if child is Node3D and (child as Node3D).has_meta("ground_wheels"):
			rigs.append(child as Node3D)
	for rig in rigs:
		var radius := maxf(float(rig.get_meta("ground_wheel_radius", 0.35)), 0.12)
		var spin := -travelled / radius
		var wheel_nodes: Array = rig.get_meta("ground_wheels", [])
		for wheel in wheel_nodes:
			if is_instance_valid(wheel) and wheel is Node3D:
				(wheel as Node3D).rotate_x(spin)
		var steering_nodes: Array = rig.get_meta("ground_steering", [])
		for pivot in steering_nodes:
			if is_instance_valid(pivot) and pivot is Node3D:
				var base_yaw := float((pivot as Node3D).get_meta("ground_base_yaw", 0.0))
				(pivot as Node3D).rotation.y = base_yaw + steering_angle
	var trailers: Array = vehicle.get_meta("ground_trailers", [])
	for trailer in trailers:
		if is_instance_valid(trailer) and trailer is Node3D:
			var target_articulation := clampf(steering_angle * 0.62, -0.32, 0.32)
			(trailer as Node3D).rotation.y = lerp_angle((trailer as Node3D).rotation.y, target_articulation, 0.18)

# Маршрут: ломаная со скруглёнными углами и накопленной длиной.
func _make_path(pts: Array, r: float) -> Dictionary:
	var out := PackedVector3Array()
	out.append(pts[0])
	for i in range(1, pts.size() - 1):
		var c: Vector3 = pts[i]; var before: Vector3 = pts[i - 1]; var after: Vector3 = pts[i + 1]
		var cut := minf(r, minf(c.distance_to(before), c.distance_to(after)) * 0.48)
		var a := c + (before - c).normalized() * cut
		var b := c + (after - c).normalized() * cut
		for k in range(9):
			var u := float(k) / 8.0
			out.append(a.lerp(c, u).lerp(c.lerp(b, u), u))
	out.append(pts[pts.size() - 1])
	var d := PackedFloat32Array([0.0])
	for i in range(1, out.size()): d.append(d[i - 1] + out[i - 1].distance_to(out[i]))
	return {"p": out, "d": d, "len": d[d.size() - 1]}

func _path_pos(path: Dictionary, at: float) -> Vector3:
	var pts: PackedVector3Array = path.p
	var d: PackedFloat32Array = path.d
	var i := clampi(d.bsearch(at), 1, d.size() - 1)
	return pts[i - 1].lerp(pts[i], clampf((at - d[i - 1]) / maxf(d[i] - d[i - 1], 0.0001), 0.0, 1.0))

func _vehicle_yaw_offset(vehicle: Node3D) -> float:
	if vehicle.has_meta("ground_yaw_offset"): return float(vehicle.get_meta("ground_yaw_offset"))
	for child in vehicle.get_children():
		if child is Node3D and (child as Node3D).has_meta("ground_yaw_offset"):
			return float((child as Node3D).get_meta("ground_yaw_offset"))
	return 0.0

# Ставит машину в точку и поворачивает носом вдоль forward; колёса крутятся по пройденному пути.
func _place_vehicle(vehicle: Node3D, pos: Vector3, forward: Vector3, delta: float) -> void:
	var previous: Vector3 = vehicle.get_meta("ground_last_position", pos)
	var displacement := pos - previous
	var jumped := displacement.length() > 6.0 or not vehicle.has_meta("ground_last_position")
	var travelled := 0.0 if jumped else displacement.length()
	if displacement.dot(forward) < 0.0: travelled = -travelled
	var frame_delta := maxf(delta, 1.0 / 240.0)
	var wanted := vehicle.rotation.y
	if Vector2(forward.x, forward.z).length_squared() > 0.000001:
		wanted = atan2(forward.x, forward.z) - _vehicle_yaw_offset(vehicle)
	var steering := clampf(wrapf(wanted - vehicle.rotation.y, -PI, PI) * 1.5, -0.55, 0.55)
	vehicle.position = pos
	vehicle.rotation.y = wanted if jumped else lerp_angle(vehicle.rotation.y, wanted, 1.0 - exp(-12.0 * frame_delta))
	vehicle.set_meta("ground_last_position", pos)
	vehicle.set_meta("ground_speed_mps", absf(travelled) / frame_delta)
	_animate_ground_vehicle(vehicle, travelled, steering)

# progress 0 — начало пути, 1 — место обслуживания. Назад машина едет задним ходом по тому же пути.
func _drive_path(vehicle: Node3D, path: Dictionary, progress: float, delta: float = 1.0 / 60.0) -> void:
	if not is_instance_valid(vehicle) or path.is_empty(): return
	var at := clampf(progress, 0.0, 1.0) * float(path.len)
	_place_vehicle(vehicle, _path_pos(path, at), _path_pos(path, at + 1.5) - _path_pos(path, at - 1.5), delta)

# Маршруты машин у самолёта игрока: не пересекают фюзеляж и крыло, заканчиваются у своей двери или люка.
func _svc_path(key: String) -> Dictionary:
	var L := board_L
	var g := gnd
	var fus := L * 0.045   # половина ширины фюзеляжа
	var nose := -L * 0.5
	var jet: bool = float(svc_goal.get("jet", 0.0)) > 0.5 if svc_manual else _board_service_enabled("jet")
	var v := func(x: float, z: float) -> Vector3: return Vector3(x, g, z)
	var pts: Array = []
	match key:
		"fuel":
			var x := maxf(11.0, L * 0.36)
			pts = [v.call(150.0, -14.0), v.call(x, -14.0), v.call(x, -L * 0.03 - 1.5)]
		"cat":
			pts = [v.call(150.0, L * 0.30), v.call(_cat_stop(), L * 0.30)]
		"stairs":
			# при телетрапе автотрап идёт к задней двери, без него — к передней
			var z := L * 0.34 if jet else -L * 0.30
			pts = [v.call(-44.0, z), v.call(-(fus + 3.3), z)]
		"gpu":
			pts = [v.call(-44.0, -L * 0.18), v.call(-maxf(12.5, fus + 6.0), -L * 0.18)]
		"tug":
			var stop := float(plc.get("nz", -L * 0.28)) - 3.0   # туда же, где тягач выталкивания
			pts = [v.call(150.0, nose - 16.0), v.call(0.0, nose - 16.0), v.call(0.0, stop)]
		"shuttle":
			var z := maxf(31.0, L * 0.5 + 10.0)
			pts = [v.call(150.0, z), v.call(20.0, z)]
		"baggage":
			pts = [v.call(150.0, L * 0.12), v.call(10.5, L * 0.12)]
		"deice":
			var x := L * 0.40 + 5.0
			pts = [v.call(x + 34.0, -L * 0.12), v.call(x, -L * 0.12)]
	return _make_path(pts, 6.0)

func _cat_stop() -> float:
	return maxf(3.0, board_L * 0.045 + 1.3) + 6.0

func svc_tick(dt: float) -> void:
	if board == null or not svc_manual: return
	board.visible = cam_mode != 1
	for k in svc: svc[k] = move_toward(float(svc[k]), float(svc_goal[k]), dt / 14.0)
	if walk_on: orbit += dt * 16.0
	var L := board_L; var gs := gnd; var zd := -L * 0.30; var fl := -0.05
	var door_x := -2.55; var base_x := -8.5
	for p in bd.pax: p.root.visible = false
	for bg in bd.bags: bg.visible = false
	var e := ease(float(svc.jet), 0.7)
	var ex := lerpf(base_x + 1.5, door_x, e)
	var br: Node3D = bd.bridge; br.position = Vector3((base_x + ex) * 0.5, gs + 0.07, zd)
	for ch in br.get_children():
		if ch is MeshInstance3D and ch.mesh is BoxMesh: (ch.mesh as BoxMesh).size.x = ex - base_x
	var fuel_vehicle: Node3D = bd.fuel
	fuel_vehicle.visible = float(svc.fuel) > 0.01
	_drive_path(fuel_vehicle, _svc_path("fuel"), ease(float(svc.fuel), 0.7), dt)
	var catering_vehicle: Node3D = bd.cat
	catering_vehicle.visible = float(svc.cat) > 0.01
	_drive_path(catering_vehicle, _svc_path("cat"), ease(float(svc.cat), 0.7), dt)
	var gpu: Node3D = bd.gpu
	gpu.visible = float(svc.gpu) > 0.01
	_drive_path(gpu, _svc_path("gpu"), ease(float(svc.gpu), 0.7), dt)
	(bd.plat as MeshInstance3D).position.y = lerpf(1.4, 3.1, clampf((float(svc.cat) - 0.6) / 0.4, 0.0, 1.0))
	var stair: Node3D = bd.stairs
	stair.visible = float(svc.stairs) > 0.01
	_drive_path(stair, _svc_path("stairs"), ease(float(svc.stairs), 0.7), dt)
	var tug: Node3D = bd.tug; var k := ease(float(svc.tug), 0.7)
	tug.visible = float(svc.tug) > 0.01 and not push_tug.visible
	_drive_path(tug, _svc_path("tug"), minf(k * 1.3, 1.0), dt)
	(bd.beacon as MeshInstance3D).visible = float(svc.tug) > 0.5 and fmod(Time.get_ticks_msec() / 333.0, 1.0) < 0.5

# Полный цикл обслуживания: плавный подъезд, короткая остановка у борта и выезд.
func _service_vehicle_trip(vehicle: Node3D, elapsed: float, arrive_at: float, arrive_duration: float, dwell_until: float, depart_duration: float, path: Dictionary) -> void:
	var arrive_end := arrive_at + maxf(arrive_duration, 0.1)
	var depart_end := dwell_until + maxf(depart_duration, 0.1)
	var frame_delta := maxf(get_process_delta_time(), 1.0 / 240.0)
	vehicle.visible = elapsed >= arrive_at and elapsed < depart_end
	if not vehicle.visible: return
	var progress := 1.0
	if elapsed < arrive_end: progress = _ai_smooth01((elapsed - arrive_at) / maxf(arrive_duration, 0.1))
	elif elapsed >= dwell_until: progress = 1.0 - _ai_smooth01((elapsed - dwell_until) / maxf(depart_duration, 0.1))   # задним ходом
	_drive_path(vehicle, path, progress, frame_delta)

func board_tick(on: bool, bt: float):
	if board == null: return
	boarding_on = on
	board.visible = on
	if not on:
		for key in ["gpu", "fuel", "cat", "stairs"]:
			if bd.has(key): (bd[key] as Node3D).visible = false
		return
	var t := bt
	var frame_delta := maxf(get_process_delta_time(), 1.0 / 240.0)
	var L := board_L; var gs := gnd; var zd := -L * 0.30; var fl := -0.05
	# Все машины въезжают с обозначенной служебной полосы.
	var fuel_vehicle: Node3D = bd.fuel
	if _board_service_enabled("fuel"):
		_service_vehicle_trip(fuel_vehicle, t, 0.4, 8.0, 14.0, 7.0, _svc_path("fuel"))
	else: fuel_vehicle.visible = false
	var catering_vehicle: Node3D = bd.cat
	if _board_service_enabled("cat"):
		_service_vehicle_trip(catering_vehicle, t, 2.1, 8.5, 14.5, 7.0, _svc_path("cat"))
	else: catering_vehicle.visible = false
	var stairs_vehicle: Node3D = bd.stairs
	if _board_service_enabled("stairs"):
		_service_vehicle_trip(stairs_vehicle, t, 0.8, 7.5, 14.5, 7.0, _svc_path("stairs"))
	else: stairs_vehicle.visible = false
	var gpu: Node3D = bd.gpu
	if _board_service_enabled("gpu"):
		_service_vehicle_trip(gpu, t, 1.0, 7.0, 14.0, 7.0, _svc_path("gpu"))
		var gpu_cable: Node3D = bd.gpu_cable
		gpu_cable.visible = t >= 8.0 and t < 14.0 and gpu.visible
	else:
		gpu.visible = false
		(bd.gpu_cable as Node3D).visible = false
	# Автобус подъезжает к зоне высадки, ждёт пассажиров и уезжает по служебной полосе.
	var shuttle: Node3D = bd.shuttle
	if _board_service_enabled("boarding"):
		# Автобус прибывает, остаётся на остановке на время высадки и уезжает после пассажиров.
		var shuttle_phase := clampf(t / 24.0, 0.0, 1.0)
		var shuttle_progress := 0.0
		if shuttle_phase < 0.30:
			shuttle_progress = _ai_smooth01(shuttle_phase / 0.30) * 0.72
		elif shuttle_phase < 0.82:
			shuttle_progress = 0.72
		else:
			shuttle_progress = lerpf(0.72, 1.0, _ai_smooth01((shuttle_phase - 0.82) / 0.18))
		_drive_path(shuttle, _svc_path("shuttle"), shuttle_progress / 0.72 if shuttle_progress <= 0.72 else 1.0 - (shuttle_progress - 0.72) / 0.28, frame_delta)
		shuttle.visible = true
	else:
		shuttle.visible = false
	var door_x := -2.55; var base_x := -8.5
	# Телетрап показывается только если заказан. Автотрап — отдельная служба.
	var br: Node3D = bd.bridge
	if _board_service_enabled("jet"):
		var ex := door_x - clampf((t - 9.0) / 1.2, 0.0, 1.0) * 5.0
		br.visible = true
		br.position = Vector3((base_x + ex) * 0.5, gs + 0.07, zd)
		for ch in br.get_children():
			if ch is MeshInstance3D and ch.mesh is BoxMesh:
				(ch.mesh as BoxMesh).size.x = ex - base_x
	else: br.visible = false
	# люди идут по телетрапу к двери
	for p in bd.pax:
		if not _board_service_enabled("boarding"):
			p.root.visible = false
			continue
		var u := (t - float(p.t0)) / 4.2
		var vis: bool = u >= 0.0 and u < 1.0
		p.root.visible = vis
		if vis:
			var bD2: float = float(bd.D); var la := (door_x - 0.3) - (base_x + 0.0); var tot := bD2 + la; var sp := u * tot
			if sp < bD2:
				p.root.position = Vector3(base_x + float(p.lane) * 0.9, gs + fl + 0.07 + absf(sin(t * 9.0 + float(p.t0) * 3.0)) * 0.04, zd - bD2 + sp); p.root.rotation.y = PI
			else:
				p.root.position = Vector3(base_x + (sp - bD2), gs + fl + 0.07 + absf(sin(t * 9.0 + float(p.t0) * 3.0)) * 0.04, zd + float(p.lane) * 0.9); p.root.rotation.y = -PI * 0.5
			_walk(p, t, float(p.t0) * 3.0)
	# регулировщик с жезлами и рабочий у погрузчика
	var m: Dictionary = bd.mar; m.al.rotation.z = -2.4 + sin(t * 5.0) * 0.5; m.ar.rotation.z = 2.4 - sin(t * 5.0) * 0.5
	var rp: Dictionary = bd.rmp; rp.ar.rotation.x = -1.2 + sin(t * 4.0) * 0.4
	# Уборщики перемещаются вдоль борта, тележка следует за бригадой.
	var cleaners: Array = bd.cleaners
	for ci in range(cleaners.size()):
		var cleaner: Dictionary = cleaners[ci]
		var phase := fposmod(t * 0.10 + float(cleaner.service_offset) * 0.5, 1.0)
		cleaner.root.visible = t < 18.0
		cleaner.root.position = Vector3(-13.0 + _ai_smooth01(phase) * 4.2, gs, L * (0.22 + float(cleaner.service_offset) * 0.035))
		cleaner.root.rotation.y = -PI * 0.5 if phase < 0.5 and phase > 0.05 else PI * 0.5
		_walk(cleaner, t, float(cleaner.service_offset) * 2.0, 0.35)
	var cleaning_cart: Node3D = bd.clean_cart
	cleaning_cart.visible = t < 18.0
	cleaning_cart.position = Vector3(-13.8 + _ai_smooth01(fposmod(t * 0.10, 1.0)) * 4.2, gs + 0.55, L * 0.29)
	# Багажный тягач привозит тележки от служебной полосы к погрузчику и возвращается.
	var baggage_tug: Node3D = bd.baggage_tug
	if _board_service_enabled("baggage"):
		_service_vehicle_trip(baggage_tug, t, 1.0, 8.0, 12.5, 7.0, _svc_path("baggage"))
	else:
		baggage_tug.visible = false
	# Чемоданы проходят по ленте, затем укладываются в тележки багажного тягача.
	var bag_i := 0
	for bg in bd.bags:
		if not _board_service_enabled("baggage"):
			bg.visible = false
			bag_i += 1
			continue
		var belt_u := fposmod(t * 0.45 + float(bag_i) / 6.0, 1.0)
		var belt_pos := Vector3(lerpf(7.6, 2.8, belt_u), gs + lerpf(0.9, 2.0, belt_u), L * 0.12)
		var cart_slot := bag_i % 2
		var cart_row := int(bag_i / 2)
		var cart_local := Vector3(-0.28 + float(cart_slot) * 0.56, 0.98, -2.0 - float(cart_slot) * 2.7 - 0.95 + float(cart_row) * 0.9)
		if t < 8.5:
			bg.position = belt_pos
			bg.rotation_degrees = Vector3(0, 0, 24)
			bg.visible = true
		elif t < 12.5:
			var load_u := _ai_smooth01((t - 8.5) / 4.0)
			var cart_world := baggage_tug.to_global(cart_local)
			var cart_board := board.to_local(cart_world)
			bg.position = belt_pos.lerp(cart_board, load_u)
			bg.rotation_degrees = Vector3(0, 0, lerpf(24.0, 0.0, load_u))
			bg.visible = true
		elif t < 19.0:
			bg.position = board.to_local(baggage_tug.to_global(cart_local))
			bg.rotation_degrees = Vector3.ZERO
			bg.visible = true
		else:
			bg.visible = false
		bag_i += 1
	# платформа кейтеринга поднимается к двери и опускается
	var plat: MeshInstance3D = bd.plat
	plat.visible = _board_service_enabled("cat")
	if plat.visible: plat.position.y = lerpf(1.4, 3.1, clampf(t / 2.5, 0.0, 1.0)) - clampf((t - 8.0) / 1.5, 0.0, 1.0) * 1.7
	# буксировщик подъезжает к носу
	var tug: Node3D = bd.tug
	if _board_service_enabled("tug"):
		var k := clampf((t - 10.4) / 7.0, 0.0, 1.0)
		tug.visible = t >= 10.4 and not push_tug.visible
		_drive_path(tug, _svc_path("tug"), _ai_smooth01(minf(k * 1.3, 1.0)), frame_delta)
	else: tug.visible = false
	# маяк мигает только у заказанного буксировщика
	(bd.beacon as MeshInstance3D).visible = _board_service_enabled("tug") and t > 9.5 and fmod(t * 3.0, 1.0) < 0.5

# ---------- аэродромы ----------
func _quad(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, col: Color):
	st.set_color(col)
	for p in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
		st.add_vertex(p)

func _bezier_points(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, steps := 10) -> Array:
	var pts: Array = []
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var u := 1.0 - t
		pts.append(p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t))
	return pts

func _line_strip(st: SurfaceTool, pts: Array, width: float, y: float, col: Color) -> void:
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := (b - a).normalized()
		var side := Vector2(-d.y, d.x) * width * 0.5
		var al := a + side
		var ar := a - side
		var bl := b + side
		var br := b - side
		st.set_color(col)
		for p in [al, ar, br, al, br, bl]:
			st.add_vertex(Vector3(p.x, y, p.y))


func _airport_path_offset(pts: Array, offset: float) -> Array[Vector2]:
	var shifted: Array[Vector2] = []
	if pts.size() < 2:
		return shifted
	for i in range(pts.size()):
		var current: Vector2 = pts[i]
		var tangent := Vector2.ZERO
		if i == 0:
			var next_point: Vector2 = pts[1]
			tangent = next_point - current
		elif i == pts.size() - 1:
			var previous_point: Vector2 = pts[i - 1]
			tangent = current - previous_point
		else:
			var before_point: Vector2 = pts[i - 1]
			var after_point: Vector2 = pts[i + 1]
			tangent = after_point - before_point
		if tangent.length_squared() < 0.001:
			tangent = Vector2.RIGHT
		tangent = tangent.normalized()
		var side := Vector2(-tangent.y, tangent.x)
		shifted.append(current + side * offset)
	return shifted

# Прямоугольная бетонная рулёжка с сеткой деформационных швов.
func _taxiway_concrete_rect(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y := 0.30, slab := 12.0) -> void:
	var concrete := Color(0.60, 0.62, 0.64)
	var joint := Color(0.20, 0.21, 0.22)
	_quad(st, x0, x1, z0, z1, y, concrete)
	var x := x0 + slab
	while x < x1:
		_quad(st, x - 0.10, x + 0.10, z0, z1, y + 0.01, joint)
		x += slab
	var z := z0 + slab
	while z < z1:
		_quad(st, x0, x1, z - 0.10, z + 0.10, y + 0.01, joint)
		z += slab

# Поперечные швы бетонных плит на изогнутых соединительных рулёжках.
func _taxiway_concrete_curve_joints(st: SurfaceTool, pts: Array, width: float, y := 0.31, slab := 12.0) -> void:
	var joint := Color(0.20, 0.21, 0.22)
	var distance_to_joint := slab
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var delta := b - a
		var segment_length := delta.length()
		if segment_length <= 0.001:
			continue
		var direction := delta / segment_length
		var cursor := distance_to_joint
		while cursor < segment_length:
			var center := a + direction * cursor
			var side := Vector2(-direction.y, direction.x) * (width * 0.5 - 0.18)
			_line_strip(st, [center - side, center + side], 0.18, y, joint)
			cursor += slab
		distance_to_joint = cursor - segment_length

# перрон: светлый бетон, швы плит, красные линии безопасности по краю
func _apron_detail(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, stand_start := -1.0) -> void:
	var conc := Color(0.60, 0.62, 0.64); var joint := Color(0.20, 0.21, 0.22)
	var yellow := Color(0.96, 0.76, 0.12); var white := Color(0.92, 0.93, 0.91)
	_quad(st, x0, x1, z0, z1, 0.30, conc)
	# Плиты перрона и деформационные швы.
	var x := x0 + 12.0
	while x < x1:
		_quad(st, x - 0.12, x + 0.12, z0, z1, 0.31, joint); x += 12.0
	var z := z0 + 12.0
	while z < z1:
		_quad(st, x0, x1, z - 0.12, z + 0.12, 0.31, joint); z += 12.0
	# Красная граница служебной зоны вдоль фасада терминала.
	_quad(st, x0, x1, z0 + 6.0, z0 + 6.35, 0.34, Color(0.85, 0.2, 0.15))
	# Красная штриховка: зона, в которой нельзя оставлять наземную технику.
	var hatch_x := x0 + 1.0
	while hatch_x < x1 - 1.0:
		_quad(st, hatch_x, hatch_x + 0.35, z0 + 7.0, z0 + 12.0, 0.345, Color(0.78, 0.18, 0.14))
		hatch_x += 3.0
	# Жёлтая линия руления вдоль перрона и входы к стоянкам.
	_quad(st, x0, x1, z1 - 1.0, z1 - 0.65, 0.35, yellow)
	var stand_x := stand_start if stand_start >= x0 else x0 + 40.0
	while stand_x < x1 - 25.0:
		# Осевая линия въезда, стоп-линия и контур безопасной зоны стоянки.
		# Въезд на стоянку плавно отходит от параллельной рулёжной линии.
		var stand_path := _bezier_points(Vector2(stand_x - 18.0, z1 - 0.82), Vector2(stand_x - 5.0, z1 - 0.82), Vector2(stand_x, z0 + 48.0), Vector2(stand_x, z0 + 16.0), 16)
		_line_strip(st, stand_path, 0.36, 0.36, yellow)
		_quad(st, stand_x - 20.0, stand_x + 20.0, z0 + 80.0, z0 + 80.35, 0.37, white)
		_quad(st, stand_x - 43.0, stand_x - 42.7, z0 + 38.0, z0 + 80.0, 0.35, white)
		_quad(st, stand_x + 42.7, stand_x + 43.0, z0 + 38.0, z0 + 80.0, 0.35, white)
		# Поперечная граница зоны остановки и короткие направляющие штрихи.
		_quad(st, stand_x - 20.0, stand_x + 20.0, z0 + 37.5, z0 + 38.0, 0.365, white)
		for dash in range(4):
			var dash_z := z0 + 43.0 + float(dash) * 8.0
			_quad(st, stand_x - 0.12, stand_x + 0.12, dash_z, dash_z + 3.2, 0.365, yellow)
		# Красные короткие штрихи отмечают внешнюю безопасную границу стоянки.
		for side in [-1.0, 1.0]:
			var edge_x: float = stand_x + float(side) * 23.0
			for edge_dash in range(5):
				var edge_z := z0 + 42.0 + float(edge_dash) * 7.0
				_quad(st, edge_x - 0.10, edge_x + 0.10, edge_z, edge_z + 3.0, 0.355, Color(0.82, 0.18, 0.14))
		stand_x += 92.0

# Разметка соединительной рулёжной дорожки: осевая и стоп-линия перед ВПП.
func _taxiway_connector(st: SurfaceTool, x: float, z0: float, z1: float, width: float) -> void:
	var yellow := Color(0.96, 0.76, 0.12)
	var y := 0.365
	# Плавный поворот с ВПП на соединитель и с соединителя на параллельную рулёжку.
	var pts: Array = _bezier_points(Vector2(x - 25.0, 0.0), Vector2(x - 10.0, 0.0), Vector2(x - 2.0, z0 - 10.0), Vector2(x, z0), 12)
	for p in _bezier_points(Vector2(x, z0), Vector2(x, z0 + 18.0), Vector2(x, z1 - 18.0), Vector2(x, z1 - 18.0), 8).slice(1):
		pts.append(p)
	for p in _bezier_points(Vector2(x, z1 - 18.0), Vector2(x, z1 - 7.0), Vector2(x + 7.0, z1), Vector2(x + 18.0, z1), 12).slice(1):
		pts.append(p)
	# Бетонная полоса повторяет дугу; поперечные швы продолжают рисунок плит.
	_line_strip(st, pts, width, 0.30, Color(0.60, 0.62, 0.64))
	_taxiway_concrete_curve_joints(st, pts, width, 0.31)
	_line_strip(st, pts, 0.44, y, yellow)
	# Разметка места ожидания: две сплошные и две прерывистые поперечные линии.
	var hold_x0 := x - width * 0.5 + 1.0
	var hold_x1 := x + width * 0.5 - 1.0
	for offset in [5.0, 6.0]:
		_quad(st, hold_x0, hold_x1, z0 + offset, z0 + offset + 0.22, y + 0.01, yellow)
	for offset in [8.0, 9.0]:
		var dash_x := hold_x0
		while dash_x < hold_x1:
			var dash_end := minf(dash_x + 2.0, hold_x1)
			_quad(st, dash_x, dash_end, z0 + offset, z0 + offset + 0.22, y + 0.01, yellow)
			dash_x += 3.5

func _append_taxiway_connector_lights(pts: Array, x: float, z0: float, z1: float, width: float) -> void:
	var green := Color(0.2, 1.0, 0.3)
	var amber := Color(1.0, 0.68, 0.12)
	var path: Array = _bezier_points(Vector2(x - 25.0, 0.0), Vector2(x - 10.0, 0.0), Vector2(x - 2.0, z0 - 10.0), Vector2(x, z0), 12)
	for p in _bezier_points(Vector2(x, z0), Vector2(x, z0 + 18.0), Vector2(x, z1 - 18.0), Vector2(x, z1 - 18.0), 8).slice(1):
		path.append(p)
	for p in _bezier_points(Vector2(x, z1 - 18.0), Vector2(x, z1 - 7.0), Vector2(x + 7.0, z1), Vector2(x + 18.0, z1), 12).slice(1):
		path.append(p)
	# Зелёные огни ведут по той же плавной траектории, что и осевая линия съезда.
	for i in range(12, path.size(), 2):
		var p: Vector2 = path[i]
		pts.append([Vector3(p.x, 0.72, p.y), green])
	# Парные янтарные огни обозначают края точки ожидания перед ВПП.
	for side in [-1.0, 1.0]:
		pts.append([Vector3(x + side * (width * 0.5 + 1.5), 0.72, z0 + 7.5), amber])
	# Красная стоп-линия из огней поперёк рулёжного съезда перед ВПП.
	for stop_i in range(7):
		var stop_x := x - width * 0.42 + float(stop_i) * width * 0.14
		pts.append([Vector3(stop_x, 0.76, z0 + 5.5), Color(1.0, 0.12, 0.08)])

# Упрощённая разметка только для демонстрационных ВПП без опубликованной геометрии.
# Для реальных аэродромов используется _airport_draw_real_runway() с координатами торцов.
func _runway_markings(st: SurfaceTool, rl: float, width := 45.0) -> void:
	var white := Color(0.94, 0.94, 0.92)
	var half := width * 0.5
	_quad(st, 0, rl, -half + 1.4, -half + 2.2, 0.405, white)
	_quad(st, 0, rl, half - 2.2, half - 1.4, 0.405, white)
	# Число пороговых полос зависит от ширины, а не от единого шаблона.
	var count := 4
	if width >= 55.0:
		count = 16
	elif width >= 40.0:
		count = 12
	elif width >= 27.0:
		count = 8
	elif width >= 21.0:
		count = 6
	var step := width / float(count + 1)
	var stripe_len := 30.0 if rl >= 2400.0 else 24.0
	for i in range(count):
		var z := -half + step * float(i + 1)
		_quad(st, 8.0, 8.0 + stripe_len, z - 0.75, z + 0.75, 0.41, white)
		_quad(st, rl - 8.0 - stripe_len, rl - 8.0, z - 0.75, z + 0.75, 0.41, white)
	# Осевая линия: штрихи 30 м с промежутками 20 м.
	var x := 65.0
	while x < rl - 95.0:
		_quad(st, x, x + 30.0, -0.55, 0.55, 0.41, white)
		x += 50.0
	# Точки прицеливания — только на достаточно длинной полосе.
	if rl >= 1200.0:
		var aim := 300.0 if rl >= 2400.0 else 150.0
		var aim_len := 45.0 if rl >= 2400.0 else 30.0
		var aim_w := 10.0 if width >= 45.0 else 6.0
		for side in [-1.0, 1.0]:
			var zc: float = float(side) * (half * 0.48)
			_quad(st, aim, aim + aim_len, zc - aim_w * 0.5, zc + aim_w * 0.5, 0.412, white)
			_quad(st, rl - aim - aim_len, rl - aim, zc - aim_w * 0.5, zc + aim_w * 0.5, 0.412, white)
	# Зоны приземления не рисуются автоматически: их наличие зависит от категории ВПП.

func _airport_ll_to_local(lat: float, lon: float, origin_lat: float, origin_lon: float, airport_hd: float) -> Vector2:
	# Перевод реальных координат ВПП в локальную систему аэропорта:
	# +X — направление выбранной основной ВПП, +Z — правая сторона.
	var mean_lat := deg_to_rad((lat + origin_lat) * 0.5)
	var east := (lon - origin_lon) * 111320.0 * cos(mean_lat)
	var north := (lat - origin_lat) * 110574.0
	var hd := deg_to_rad(airport_hd)
	return Vector2(east * sin(hd) + north * cos(hd), east * cos(hd) - north * sin(hd))

func _airport_quad_rotated(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, center: Vector2, angle: float, y: float, col: Color) -> void:
	st.set_color(col)
	var corners: Array[Vector2] = [
		Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1),
		Vector2(x0, z0), Vector2(x1, z1), Vector2(x0, z1)
	]
	for corner in corners:
		var p := center + corner.rotated(angle)
		st.add_vertex(Vector3(p.x, y, p.y))

func _airport_osm_surface(st: SurfaceTool, airport_id: String, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	var layout: Dictionary = _airport_osm_data(airport_id)
	# Реальные контуры перронов из OSM, триангулируются в одну поверхность.
	for ring_data in layout.get("aprons", []):
		var polygon := PackedVector2Array()
		for coord in ring_data:
			polygon.append(_airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd))
		if polygon.size() > 3 and polygon[0].distance_to(polygon[polygon.size() - 1]) < 0.05:
			polygon.remove_at(polygon.size() - 1)
		if polygon.size() < 3:
			continue
		var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
		for index in triangles:
			var p: Vector2 = polygon[index]
			st.set_color(Color(0.60, 0.62, 0.64))
			st.add_vertex(Vector3(p.x, 0.30, p.y))
		# Тонкая окантовка помогает читать границу перрона и отделяет бетон от грунта.
		var apron_outline: Array = []
		for edge_index in range(polygon.size()):
			apron_outline.append(polygon[edge_index])
		apron_outline.append(polygon[0])
		_line_strip(st, apron_outline, 0.28, 0.335, Color(0.43, 0.46, 0.49))
	# Рулёжки и taxilane — реальные осевые линии с буферизацией по опубликованной ширине.
	var paths: Array = layout.get("taxiways", []) + layout.get("taxilanes", [])
	for row in paths:
		var pts: Array = []
		for coord in row[3]:
			pts.append(_airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd))
		if pts.size() < 2:
			continue
		var width := clampf(float(row[1]), 8.0, 65.0)
		var surface_name := str(row[2]).to_lower()
		var asphalt := surface_name.contains("asphalt") or surface_name.contains("paved") or surface_name.contains("bitumen")
		var pavement := Color(0.20, 0.21, 0.23) if asphalt else Color(0.60, 0.62, 0.64)
		_line_strip(st, pts, width, 0.30, pavement)
		if not asphalt and pts.size() >= 3:
			_taxiway_concrete_curve_joints(st, pts, width, 0.31, 28.0)
		# Цвет осевой линии берётся из AIP-профиля, если OSM содержит имя рулёжки.
		# Для безымянных OSM-сегментов сохраняем стандартный жёлтый цвет, не угадывая их идентичность.
		var taxiway_name := str(row[0]).strip_edges().to_upper()
		var centerline_color := _airport_taxiway_centerline_color(airport_id, taxiway_name)
		_line_strip(st, pts, 0.42, 0.365, centerline_color)
	# Линии стояночных мест; они совпадают с геометрией OSM parking_position.
	for parking_row in layout.get("parking", []):
		var parking_pts: Array = []
		for coord in parking_row[1]:
			parking_pts.append(_airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd))
		if parking_pts.size() >= 2:
			# Направляющая и линия остановки на стоянке выполняются жёлтым цветом.
			_line_strip(st, parking_pts, 0.42, 0.395, Color(0.98, 0.78, 0.18))
			var stand_axis: Vector2 = parking_pts[parking_pts.size() - 1] - parking_pts[0]
			if stand_axis.length_squared() > 0.1:
				stand_axis = stand_axis.normalized()
				var stand_side := Vector2(-stand_axis.y, stand_axis.x)
				var stop_point: Vector2 = parking_pts[parking_pts.size() - 1]
				_line_strip(st, [stop_point - stand_side * 6.0, stop_point + stand_side * 6.0], 0.48, 0.405, Color(0.98, 0.78, 0.18))
	# Stop bars are rotated perpendicular to the closest real taxiway segment.
	for hold in layout.get("holding", []):
		var hp := _airport_ll_to_local(float(hold[2]), float(hold[1]), origin_lat, origin_lon, airport_hd)
		var nearest_direction := Vector2.RIGHT
		var nearest_distance := INF
		var nearest_width := 23.0
		for path_row in paths:
			var path_points: Array = []
			for coordinate in path_row[3]:
				path_points.append(_airport_ll_to_local(float(coordinate[1]), float(coordinate[0]), origin_lat, origin_lon, airport_hd))
			for point_index in range(path_points.size() - 1):
				var pa: Vector2 = path_points[point_index]
				var pb: Vector2 = path_points[point_index + 1]
				var segment := pb - pa
				if segment.length_squared() < 0.01:
					continue
				var along := clampf((hp - pa).dot(segment) / segment.length_squared(), 0.0, 1.0)
				var projection := pa + segment * along
				var distance := hp.distance_squared_to(projection)
				if distance < nearest_distance:
					nearest_distance = distance
					nearest_direction = segment.normalized()
					nearest_width = clampf(float(path_row[1]), 8.0, 65.0)
		# Не создаём линию ожидания, если точка OSM не привязана к ближайшей рулёжке.
		if nearest_distance > pow(maxf(nearest_width, 15.0) * 1.5, 2.0):
			continue
		var bar_angle := atan2(nearest_direction.y, nearest_direction.x) + PI * 0.5
		var half_bar := maxf(4.0, nearest_width * 0.5 - 1.0)
		# ICAO-style holding position: paired solid and broken yellow lines.
		for offset in [-1.15, -0.55]:
			_airport_quad_rotated(st, -half_bar, half_bar, -0.11, 0.11, hp + nearest_direction * float(offset), bar_angle, 0.415, Color(0.98, 0.78, 0.12))
		for offset in [0.55, 1.15]:
			var dash_x := -half_bar
			while dash_x < half_bar:
				var dash_end := minf(dash_x + 2.4, half_bar)
				_airport_quad_rotated(st, dash_x, dash_end, -0.11, 0.11, hp + nearest_direction * float(offset), bar_angle, 0.415, Color(0.98, 0.78, 0.12))
				dash_x += 4.0


func _airport_taxiway_centerline_color(airport_id: String, taxiway_name: String) -> Color:
	var profile: Dictionary = AM.P.get(airport_id, {})
	var exceptions: Dictionary = profile.get("taxiway_centerline_exceptions", {})
	var colour_name := str(exceptions.get(taxiway_name, "yellow")).to_lower()
	match colour_name:
		"orange":
			return Color(1.0, 0.43, 0.08)
		"blue":
			return Color(0.20, 0.48, 0.98)
		"white":
			return Color(0.94, 0.94, 0.92)
		_:
			return Color(0.98, 0.78, 0.16)


func _airport_draw_real_runway(st: SurfaceTool, row: Array, airport_id: String, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	var runway_len: float = float(row[1])
	var runway_width: float = maxf(float(row[2]), 8.0)
	var surface_type := str(row[3]).to_upper()
	var le := _airport_ll_to_local(float(row[4]), float(row[5]), origin_lat, origin_lon, airport_hd)
	var he := _airport_ll_to_local(float(row[7]), float(row[8]), origin_lat, origin_lon, airport_hd)
	var center := (le + he) * 0.5
	var direction := he - le
	if direction.length_squared() < 1.0:
		direction = Vector2.RIGHT
	var angle := atan2(direction.y, direction.x)
	var shoulder := Color(0.13, 0.14, 0.15)
	var pavement := Color(0.19, 0.20, 0.22)
	var unpaved := "GRASS" in surface_type or "TURF" in surface_type or "GRVL" in surface_type or "DIRT" in surface_type
	if unpaved:
		shoulder = Color(0.22, 0.25, 0.18)
		pavement = Color(0.30, 0.34, 0.23)
	_airport_quad_rotated(st, -runway_len * 0.5, runway_len * 0.5, -runway_width * 0.5 - 7.5, runway_width * 0.5 + 7.5, center, angle, 0.34, shoulder)
	_airport_quad_rotated(st, -runway_len * 0.5, runway_len * 0.5, -runway_width * 0.5, runway_width * 0.5, center, angle, 0.36, pavement)
	if unpaved:
		return
	var white := Color(0.94, 0.94, 0.92)
	var half := runway_width * 0.5
	# Боковые полосы по EASA CS ADR-DSN.L.550: минимум 0,9 м для ВПП >=30 м,
	# 0,45 м для более узких; внешняя кромка совмещена с краем покрытия.
	var side_stripe_width := 0.9 if runway_width >= 30.0 else 0.45
	_airport_quad_rotated(st, -runway_len * 0.5, runway_len * 0.5, -half, -half + side_stripe_width, center, angle, 0.405, white)
	_airport_quad_rotated(st, -runway_len * 0.5, runway_len * 0.5, half - side_stripe_width, half, center, angle, 0.405, white)
	# Число пороговых полос соответствует стандартным диапазонам ширины ВПП:
	# 18 м — 4; 23 м — 6; 30 м — 8; 45 м — 12; 60 м — 16.
	var stripe_count := 4
	if runway_width >= 55.0:
		stripe_count = 16
	elif runway_width >= 40.0:
		stripe_count = 12
	elif runway_width >= 27.0:
		stripe_count = 8
	elif runway_width >= 21.0:
		stripe_count = 6
	var stripe_step := runway_width / float(stripe_count + 1)
	var stripe_len := 30.0 if runway_len >= 2400.0 else 24.0
	for i in range(stripe_count):
		var z := -half + stripe_step * float(i + 1)
		_airport_quad_rotated(st, -runway_len * 0.5 + 8.0, -runway_len * 0.5 + 8.0 + stripe_len, z - 0.75, z + 0.75, center, angle, 0.41, white)
		_airport_quad_rotated(st, runway_len * 0.5 - 8.0 - stripe_len, runway_len * 0.5 - 8.0, z - 0.75, z + 0.75, center, angle, 0.41, white)
	# Осевая линия и точки прицеливания.
	var dash_x := -runway_len * 0.5 + 65.0
	while dash_x < runway_len * 0.5 - 95.0:
		_airport_quad_rotated(st, dash_x, dash_x + 30.0, -0.55, 0.55, center, angle, 0.412, white)
		dash_x += 50.0
	# Параметры aiming point по EASA CS ADR-DSN.L.540, Table L-1.
	# Для полос 2400 м и длиннее начало разметки находится в 400 м от порога;
	# для 1200–2400 м — в 300 м. PAPI может менять фактическое положение.
	var aim := 400.0 if runway_len >= 2400.0 else 300.0
	var aim_len := 45.0
	var aim_width := 10.0 if runway_width >= 45.0 else 6.0
	var aim_inner_gap := 22.5 if runway_width >= 60.0 else (18.0 if runway_width >= 45.0 else 9.0)
	var aim_lateral_center := aim_inner_gap * 0.5 + aim_width * 0.5
	# Знаки прицеливания учитывают сведения AIP по каждому торцу отдельно.
	# Для аэропортов без опубликованного профиля сохраняется прежнее общее правило.
	if runway_len >= 1200.0:
		var runway_ends := str(row[0]).split("/")
		if runway_ends.size() == 2:
			for end_index in range(2):
				var designation := str(runway_ends[end_index])
				if not _airport_marking_has(airport_id, "aiming", designation):
					continue
				var aim_start := -runway_len * 0.5 + aim if end_index == 0 else runway_len * 0.5 - aim - aim_len
				for side in [-1.0, 1.0]:
					var zc: float = float(side) * aim_lateral_center
					_airport_quad_rotated(st, aim_start, aim_start + aim_len, zc - aim_width * 0.5, zc + aim_width * 0.5, center, angle, 0.413, white)

	# TDZ: рисуем только на торцах, где они прямо перечислены в AIP.
	# Для полос длиной >= 2400 м применяется шестипарный базовый шаблон EASA:
	# пары через 150 м от порога; пару в пределах 50 м от aiming point пропускаем.
	if runway_len >= 2400.0:
		var tdz_ends := str(row[0]).split("/")
		var airport_profile: Dictionary = AM.P.get(airport_id, {})
		var tdz_distances: Array = airport_profile.get("tdz_distances", [150.0, 300.0, 450.0, 600.0, 750.0, 900.0])
		if tdz_ends.size() == 2:
			for end_index in range(2):
				var tdz_designation := str(tdz_ends[end_index])
				if not _airport_marking_has(airport_id, "tdz", tdz_designation):
					continue
				for distance_value in tdz_distances:
					var distance := float(distance_value)
					# Пара, совпадающая с aiming point или находящаяся в пределах 50 м, удаляется.
					if _airport_marking_has(airport_id, "aiming", tdz_designation) and absf(distance - aim) <= 50.0:
						continue
					var mark_center_x := -runway_len * 0.5 + distance if end_index == 0 else runway_len * 0.5 - distance
					var lateral_offset := aim_inner_gap * 0.5 + 1.5
					for side in [-1.0, 1.0]:
						var zc: float = float(side) * lateral_offset
						_airport_quad_rotated(st, mark_center_x - 11.25, mark_center_x + 11.25, zc - 1.5, zc + 1.5, center, angle, 0.414, white)

# If a marking list is present in the airport's AIP profile, it is authoritative.
# Airports without a profile keep the general fallback until their charts are reviewed.
func _airport_marking_has(airport_id: String, marking: String, designation: String) -> bool:
	var profile: Dictionary = AM.P.get(airport_id, {})
	if not profile.has(marking):
		return true
	var values: Array = profile.get(marking, [])
	return designation in values

	# Touchdown-zone markings намеренно не добавляем без достоверной категории захода:
	# такие пары применяются не на каждой ВПП, а OSM-строка категории не содержит.

# Реальные номера ВПП по координатам обоих торцов — одинаково для всех встроенных аэропортов.
func _airport_runway_number(parent: Node3D, designation: String, position_xz: Vector2, facing: Vector2) -> void:
	if designation.is_empty() or facing.length_squared() < 0.01:
		return
	var label := Label3D.new()
	label.name = "RunwayDesignation_" + designation
	label.text = designation
	label.font_size = 180
	label.pixel_size = 0.024
	label.modulate = Color(0.96, 0.96, 0.92)
	label.outline_size = 9
	label.outline_modulate = Color(0.08, 0.09, 0.10)
	label.position = Vector3(position_xz.x, 0.435, position_xz.y)
	label.rotation = Vector3(-PI * 0.5, atan2(-facing.y, facing.x), 0.0)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)

func _airport_runway_papi(parent: Node3D, position_xz: Vector2, approach_direction: Vector2) -> void:
	if approach_direction.length_squared() < 0.01:
		return
	var direction := approach_direction.normalized()
	var side := Vector2(-direction.y, direction.x)
	var yaw := atan2(-direction.y, direction.x)
	var base := _box(parent, Vector3(5.4, 0.18, 1.25), Color(0.12, 0.14, 0.16), Vector3(position_xz.x, 0.48, position_xz.y))
	base.rotation.y = yaw
	for lamp_index in range(4):
		var offset := (float(lamp_index) - 1.5) * 1.25
		var lamp_position := position_xz + side * offset
		var lens_color := Color(0.96, 0.94, 0.82) if lamp_index < 2 else Color(0.88, 0.12, 0.08)
		var lens := _box(parent, Vector3(1.0, 0.42, 0.82), lens_color, Vector3(lamp_position.x, 0.77, lamp_position.y))
		lens.rotation.y = yaw

func _airport_runway_approach_lights(parent: Node3D, threshold: Vector2, approach_direction: Vector2) -> void:
	if approach_direction.length_squared() < 0.01:
		return
	var axis := approach_direction.normalized()
	var side := Vector2(-axis.y, axis.x)
	var white_positions: Array[Vector3] = []
	var red_positions: Array[Vector3] = []
	# Centerline lights extend 600 m out from each published runway threshold.
	for distance in range(30, 601, 30):
		var center := threshold - axis * float(distance)
		white_positions.append(Vector3(center.x, 0.58, center.y))
	# Crossbars at 150 m intervals make the approach corridor readable from above.
	for distance in [150.0, 300.0, 450.0]:
		var center: Vector2 = threshold - axis * float(distance)
		for light_index in range(-3, 4):
			var p: Vector2 = center + side * float(light_index) * 5.0
			white_positions.append(Vector3(p.x, 0.58, p.y))
	# Red side barrettes on the inner approach segment.
	for distance in [300.0, 450.0]:
		var center: Vector2 = threshold - axis * float(distance)
		for side_sign in [-1.0, 1.0]:
			for light_index in range(3):
				var p: Vector2 = center + side * float(side_sign) * (17.0 + float(light_index) * 3.0)
				red_positions.append(Vector3(p.x, 0.58, p.y))
	if not white_positions.is_empty():
		var white_mesh := SphereMesh.new()
		white_mesh.radius = 0.22
		white_mesh.height = 0.44
		white_mesh.radial_segments = 6
		white_mesh.rings = 3
		var white_material := StandardMaterial3D.new()
		white_material.albedo_color = Color(0.96, 0.96, 0.88)
		white_material.emission_enabled = true
		white_material.emission = Color(0.90, 0.90, 0.78)
		white_material.emission_energy_multiplier = 1.8
		white_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		white_mesh.material = white_material
		var white_mm := MultiMesh.new()
		white_mm.transform_format = MultiMesh.TRANSFORM_3D
		white_mm.mesh = white_mesh
		white_mm.instance_count = white_positions.size()
		for i in range(white_positions.size()):
			white_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, white_positions[i]))
		var white_instance := MultiMeshInstance3D.new()
		white_instance.name = "Runway_Approach_White_Lights"
		white_instance.multimesh = white_mm
		white_instance.custom_aabb = AABB(Vector3(-850.0, -2.0, -850.0), Vector3(1700.0, 8.0, 1700.0))
		white_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		white_instance.add_to_group("airport_runway_lights")
		white_instance.visible = light_k > 0.5
		parent.add_child(white_instance)
	if not red_positions.is_empty():
		var red_mesh := SphereMesh.new()
		red_mesh.radius = 0.24
		red_mesh.height = 0.48
		red_mesh.radial_segments = 6
		red_mesh.rings = 3
		var red_material := StandardMaterial3D.new()
		red_material.albedo_color = Color(0.95, 0.10, 0.07)
		red_material.emission_enabled = true
		red_material.emission = Color(0.95, 0.045, 0.025)
		red_material.emission_energy_multiplier = 1.7
		red_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		red_mesh.material = red_material
		var red_mm := MultiMesh.new()
		red_mm.transform_format = MultiMesh.TRANSFORM_3D
		red_mm.mesh = red_mesh
		red_mm.instance_count = red_positions.size()
		for i in range(red_positions.size()):
			red_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, red_positions[i]))
		var red_instance := MultiMeshInstance3D.new()
		red_instance.name = "Runway_Approach_Red_Side_Lights"
		red_instance.multimesh = red_mm
		red_instance.custom_aabb = AABB(Vector3(-850.0, -2.0, -850.0), Vector3(1700.0, 8.0, 1700.0))
		red_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		red_instance.add_to_group("airport_runway_lights")
		red_instance.visible = light_k > 0.5
		parent.add_child(red_instance)

# Низкополигональные огни реальных ВПП: один MultiMesh на цвет вместо сотен отдельных узлов.
# Геометрия берётся из фактических координат торцов; физика и маршруты самолётов не меняются.
func _airport_emit_light_multimesh(parent: Node3D, node_name: String, positions: Array[Vector3], tint: Color, radius: float, energy: float) -> void:
	if positions.is_empty():
		return
	var bulb := SphereMesh.new()
	bulb.radius = radius
	bulb.height = radius * 2.0
	bulb.radial_segments = 6
	bulb.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bulb
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-5000.0, -3.0, -5000.0), Vector3(10000.0, 10.0, 10000.0))
	instance.add_to_group("airport_runway_lights")
	instance.visible = light_k > 0.5
	parent.add_child(instance)

func _airport_real_runway_lights(parent: Node3D, start: Vector2, finish: Vector2, runway_width: float) -> void:
	var axis := finish - start
	var runway_length := axis.length()
	if runway_length < 500.0:
		return
	axis /= runway_length
	var side := Vector2(-axis.y, axis.x)
	var edge_white: Array[Vector3] = []
	var center_white: Array[Vector3] = []
	var center_red: Array[Vector3] = []
	var threshold_green: Array[Vector3] = []
	var runway_end_red: Array[Vector3] = []
	var half_width := clampf(runway_width * 0.5 - 1.0, 5.0, 30.0)
	var edge_step := 60
	var center_step := 30
	# Explicit typing keeps the indexed quality preset compatible with Godot 4.3.
	var detail_caps: Array[int] = [180, 300, 420, 560]
	var detail_cap: int = detail_caps[clampi(quality, 0, 3)]
	for distance in range(30, int(runway_length) - 30, edge_step):
		if edge_white.size() >= detail_cap:
			break
		var p := start + axis * float(distance)
		for sign in [-1.0, 1.0]:
			var edge := p + side * float(sign) * half_width
			edge_white.append(Vector3(edge.x, 0.62, edge.y))
	for distance in range(45, int(runway_length) - 45, center_step):
		if center_white.size() + center_red.size() >= detail_cap:
			break
		var from_start := float(distance)
		var from_end := runway_length - from_start
		var p := start + axis * from_start
		var lamp := Vector3(p.x, 0.62, p.y)
		if minf(from_start, from_end) <= 300.0:
			center_red.append(lamp)
		elif minf(from_start, from_end) <= 900.0 and int(distance / float(center_step)) % 2 == 0:
			center_red.append(lamp)
		else:
			center_white.append(lamp)
	# Зелёная линия обозначает порог, красная — конец ВПП с обоих направлений.
	var threshold_count := clampi(int(runway_width / 3.0), 8, 24)
	for i in range(threshold_count):
		var lateral := lerpf(-half_width, half_width, float(i) / float(maxi(1, threshold_count - 1)))
		var a := start + side * lateral
		var b := finish + side * lateral
		threshold_green.append(Vector3(a.x, 0.62, a.y))
		runway_end_red.append(Vector3(b.x, 0.62, b.y))
	var reverse_start := finish
	var reverse_finish := start
	for i in range(threshold_count):
		var lateral := lerpf(-half_width, half_width, float(i) / float(maxi(1, threshold_count - 1)))
		var a := reverse_start + side * lateral
		var b := reverse_finish + side * lateral
		threshold_green.append(Vector3(a.x, 0.62, a.y))
		runway_end_red.append(Vector3(b.x, 0.62, b.y))
	_airport_emit_light_multimesh(parent, "Runway_Edge_White_Lights", edge_white, Color(0.94, 0.96, 1.0), 0.24, 1.7)
	_airport_emit_light_multimesh(parent, "Runway_Centerline_White_Lights", center_white, Color(0.96, 0.97, 1.0), 0.20, 1.8)
	_airport_emit_light_multimesh(parent, "Runway_Centerline_Red_Lights", center_red, Color(1.0, 0.08, 0.045), 0.21, 1.9)
	_airport_emit_light_multimesh(parent, "Runway_Threshold_Green_Lights", threshold_green, Color(0.08, 1.0, 0.30), 0.23, 1.9)
	_airport_emit_light_multimesh(parent, "Runway_End_Red_Lights", runway_end_red, Color(1.0, 0.055, 0.035), 0.23, 1.9)

func _airport_runway_designators(parent: Node3D, rows: Array, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	for row_value in rows:
		var row: Array = row_value
		if row.size() < 9:
			continue
		var surface_type := str(row[3]).to_upper()
		if surface_type.contains("GRASS") or surface_type == "GRE" or surface_type.contains("TURF") or surface_type.contains("DIRT") or surface_type.contains("GRVL"):
			continue
		var halves := str(row[0]).split("/")
		if halves.size() != 2:
			continue
		var start := _airport_ll_to_local(float(row[4]), float(row[5]), origin_lat, origin_lon, airport_hd)
		var finish := _airport_ll_to_local(float(row[7]), float(row[8]), origin_lat, origin_lon, airport_hd)
		var delta := finish - start
		if delta.length_squared() < 1.0:
			continue
		var direction := delta.normalized()
		var inset := minf(115.0, maxf(65.0, float(row[1]) * 0.045))
		_airport_runway_number(parent, str(halves[0]), start + direction * inset, direction)
		_airport_runway_number(parent, str(halves[1]), finish - direction * inset, -direction)
		var papi_distance := minf(320.0, maxf(180.0, float(row[1]) * 0.08))
		var papi_side := Vector2(-direction.y, direction.x)
		var papi_lateral := maxf(float(row[2]) * 0.5 + 13.0, 27.0)
		_airport_runway_papi(parent, start + direction * papi_distance + papi_side * papi_lateral, direction)
		_airport_runway_papi(parent, finish - direction * papi_distance - papi_side * papi_lateral, -direction)
		_airport_runway_approach_lights(parent, start, direction)
		_airport_runway_approach_lights(parent, finish, -direction)
		_airport_real_runway_lights(parent, start, finish, float(row[2]))

# Дополнительные ВПП получают собственную параллельную рулёжку и плавные соединители.
# Геометрия строится из фактических координат торцов, а не из условных смещений профиля.
func _airport_secondary_taxiways(st: SurfaceTool, rows: Array, main_index: int, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	for row_index in range(rows.size()):
		if row_index == main_index:
			continue
		var row: Array = rows[row_index]
		if row.size() < 9:
			continue
		var start := _airport_ll_to_local(float(row[4]), float(row[5]), origin_lat, origin_lon, airport_hd)
		var finish := _airport_ll_to_local(float(row[7]), float(row[8]), origin_lat, origin_lon, airport_hd)
		var delta := finish - start
		var runway_length := delta.length()
		if runway_length < 500.0:
			continue
		var direction := delta / runway_length
		var side := Vector2(-direction.y, direction.x)
		var runway_half_width := maxf(float(row[2]) * 0.5, 10.0)
		var taxiway_width := 22.0
		var offset := runway_half_width + 58.0
		var taxi_start := start - direction * 75.0 + side * offset
		var taxi_finish := finish + direction * 75.0 + side * offset
		var taxi_path: Array = [taxi_start, taxi_finish]
		var surface_type := str(row[3]).to_upper()
		var asphalt := surface_type.contains("ASPH") or surface_type.contains("ASP") or surface_type.contains("PEM") or surface_type.contains("BIT")
		var pavement := Color(0.20, 0.21, 0.23) if asphalt else Color(0.58, 0.60, 0.62)
		_line_strip(st, taxi_path, taxiway_width + 12.0, 0.295, Color(0.13, 0.14, 0.15))
		_line_strip(st, taxi_path, taxiway_width, 0.315, pavement)
		if not asphalt:
			_taxiway_concrete_curve_joints(st, taxi_path, taxiway_width, 0.325, 24.0)
		_line_strip(st, taxi_path, 0.42, 0.37, Color(0.97, 0.76, 0.12))

		for fraction in [0.18, 0.50, 0.82]:
			var along := runway_length * float(fraction)
			var runway_edge := start + direction * along + side * (runway_half_width + 1.5)
			var taxi_center := start + direction * along + side * offset
			var connector := _bezier_points(
				runway_edge,
				runway_edge + direction * 19.0,
				taxi_center - direction * 15.0,
				taxi_center,
				12
			)
			_line_strip(st, connector, taxiway_width + 10.0, 0.296, Color(0.13, 0.14, 0.15))
			_line_strip(st, connector, taxiway_width, 0.316, pavement)
			if not asphalt:
				_taxiway_concrete_curve_joints(st, connector, taxiway_width, 0.326, 24.0)
			_line_strip(st, connector, 0.42, 0.371, Color(0.97, 0.76, 0.12))
			var hold_center := runway_edge - direction * 5.0
			_line_strip(st, [hold_center - side * (taxiway_width * 0.48), hold_center + side * (taxiway_width * 0.48)], 0.82, 0.425, Color(0.96, 0.94, 0.88))

		var light_distance := 0.0
		var taxi_length := runway_length + 150.0
		var taxi_angle := atan2(direction.y, direction.x)
		while light_distance <= taxi_length:
			var center := start - direction * 75.0 + direction * light_distance + side * offset
			for edge in [-1.0, 1.0]:
				var light_center := center + side * float(edge) * (taxiway_width * 0.5 + 2.0)
				_airport_quad_rotated(st, -0.42, 0.42, -0.42, 0.42, light_center, taxi_angle, 0.392, Color(0.25, 0.55, 1.0))
			light_distance += 90.0

func _airport_mesh(len: float, airport_id: String = "", origin_lat: float = 0.0, origin_lon: float = 0.0, airport_hd: float = 0.0) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulder := Color(0.13, 0.14, 0.15)
	var asph := Color(0.19, 0.20, 0.22)
	# Для реальных аэропортов все активные ВПП строятся по координатам обоих торцов.
	# Шаблонная полоса остаётся только для вымышленных/непокрытых профилей.
	var real_runways: Array = AR.DATA.get(airport_id, [])
	if real_runways.is_empty():
		_quad(st, -60, len + 60, -30, 30, 0.34, shoulder)
		_quad(st, 0, len, -22.5, 22.5, 0.36, asph)
		_runway_markings(st, len, 45.0)
	else:
		for runway_row in real_runways:
			_airport_draw_real_runway(st, runway_row, airport_id, origin_lat, origin_lon, airport_hd)
	if _airport_osm_has(airport_id):
		_airport_osm_surface(st, airport_id, origin_lat, origin_lon, airport_hd)
	else:
		var tz := 135.0; var gz := 205.0
		if len >= 3600.0:
			# Параллельные рулёжные дорожки и перрон пока сохраняют существующий производительный шаблон;
			# положение и геометрия каждой ВПП уже берутся из опубликованных координат торцов.
			var tz2 := 225.0; var gzb := 305.0
			_taxiway_concrete_rect(st, -40, len + 40, tz - 15, tz + 15, 0.30)
			_quad(st, -40, len + 40, tz - 0.35, tz + 0.35, 0.34, Color(0.96, 0.76, 0.12))
			for f in [0.05, 0.2, 0.5, 0.8, 0.94]:
				var cx_big: float = len * f + 15.0
				_taxiway_connector(st, cx_big, 22.5, tz, 30.0)
			_taxiway_concrete_rect(st, len * 0.2 - 24, len * 0.7 + 24, tz2 - 15, tz2 + 15, 0.30)
			for f in [0.2, 0.45, 0.7]:
				_taxiway_concrete_rect(st, len * f - 12, len * f + 12, tz + 15, tz2 - 15, 0.30)
			_apron_detail(st, len * 0.2, len * 0.7, tz2 + 15, 345, len * 0.3 + 40.0)
			var gxp := len * 0.2 + 40.0
			while gxp < len * 0.7 - 20.0:
				_quad(st, gxp - 0.35, gxp + 0.35, tz2 + 15, gzb, 0.36, Color(0.96, 0.76, 0.12)); gxp += 60.0
			_taxiway_concrete_rect(st, len * 0.45 - 20, len * 0.45 + 20, tz2 + 15, gzb, 0.34)
			_quad(st, len * 0.45 - 0.5, len * 0.45 + 0.5, tz2 + 15, gzb, 0.37, Color(0.96, 0.76, 0.12))
			_quad(st, len * 0.2, len * 0.7, tz2 - 0.35, tz2 + 0.35, 0.36, Color(0.96, 0.76, 0.12))
		else:
			_taxiway_concrete_rect(st, -40, len + 40, tz - 12, tz + 12, 0.30)
			_quad(st, -40, len + 40, tz - 0.35, tz + 0.35, 0.34, Color(0.96, 0.76, 0.12))
			for f in [0.06, 0.5, 0.93]:
				var cx_small: float = len * f + 9.0
				_taxiway_connector(st, cx_small, 22.5, tz, 24.0)
			_apron_detail(st, len * 0.28, len * 0.62, tz + 12, 235, len * 0.30 + 40.0)
			_taxiway_concrete_rect(st, len * 0.45 - 12, len * 0.45 + 12, tz + 12, gz, 0.33)
			_quad(st, len * 0.45 - 0.4, len * 0.45 + 0.4, tz + 12, gz, 0.36, Color(0.96, 0.76, 0.12))

	# На аэропортах с несколькими ВПП связываем дополнительные полосы с отдельными рулёжками.
	if not _airport_osm_has(airport_id) and real_runways.size() > 1:
		var main_index := 0
		var longest_runway := -1.0
		for runway_index in range(real_runways.size()):
			var candidate: Array = real_runways[runway_index]
			if float(candidate[1]) > longest_runway:
				longest_runway = float(candidate[1])
				main_index = runway_index
		_airport_secondary_taxiways(st, real_runways, main_index, origin_lat, origin_lon, airport_hd)

	var m := st.commit()
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/airport_ground.gdshader")
	gm.set_shader_parameter("detail", load("res://assets/tex/asphalt.jpg"))
	gm.set_shader_parameter("concrete_detail", load("res://assets/tex/concrete.jpg"))
	m.surface_set_material(0, gm)
	ground_mats.append(gm)
	return m

func _light_node(len: float, xia := false) -> Node3D:
	var pts := []   # [pos, color]
	var W := Color(1, 0.95, 0.85); var G := Color(0.2, 1, 0.3); var Rr := Color(1, 0.2, 0.15); var B := Color(0.3, 0.5, 1); var A := Color(1, 0.75, 0.2)
	var x := 0.0
	while x <= len:
		var c := A if x > len - 600.0 else W
		pts.append([Vector3(x, 0.6, -31.0), c]); pts.append([Vector3(x, 0.6, 31.0), c]); x += 60.0
	for k in range(-5, 6):
		pts.append([Vector3(-1.5, 0.6, k * 5.0), G]); pts.append([Vector3(len + 1.5, 0.6, k * 5.0), Rr])
	# Система огней захода: центральный ряд и поперечные световые планки
	# на удалении 300, 600 и 900 м от обоих торцов ВПП.
	for approach_side in [-1.0, 1.0]:
		for step in range(1, 31):
			var distance := float(step) * 30.0
			var approach_x := -distance if approach_side < 0.0 else len + distance
			pts.append([Vector3(approach_x, 0.68, 0.0), W])
			if step % 10 == 0:
				for cross in range(-4, 5):
					pts.append([Vector3(approach_x, 0.68, float(cross) * 4.5), W])
	for k in range(0, 6): pts.append([Vector3(len * 0.5 + k * 30.0 - 90.0, 0.6, 0.0), W])   # осевые
	for k in range(4):
		pts.append([Vector3(300.0, 0.8, -32.0 - k * 5.0), Rr if k < 2 else W])   # PAPI
		pts.append([Vector3(len - 300.0, 0.8, 32.0 + k * 5.0), Rr if k < 2 else W])
	var tx := -40.0
	if xia:
		# Рулёжки А и Б: синие боковые огни и зелёные огни осевой линии.
		var ax := 30.0
		while ax < 2780.0:
			pts.append([Vector3(ax, 0.6, 183.0 - 12.5), B]); pts.append([Vector3(ax, 0.6, 183.0 + 12.5), B])
			if int(ax / 30.0) % 2 == 0: pts.append([Vector3(ax, 0.72, 183.0), G])
			ax += 30.0
		ax = 100.0
		while ax < 2700.0:
			pts.append([Vector3(ax, 0.6, 263.0 - 12.5), B]); pts.append([Vector3(ax, 0.6, 263.0 + 12.5), B])
			if int(ax / 30.0) % 2 == 0: pts.append([Vector3(ax, 0.72, 263.0), G])
			ax += 30.0
	while tx < len + 40.0 and not xia:
		pts.append([Vector3(tx, 0.6, 135.0 - 18.0), B]); pts.append([Vector3(tx, 0.6, 135.0 + 18.0), B])
		# Зелёные огни осевой линии рулёжки между синими боковыми огнями.
		if int((tx + 40.0) / 45.0) % 2 == 0:
			pts.append([Vector3(tx, 0.72, 135.0), G])
		tx += 45.0
	if xia: pass
	elif len >= 3600.0:
		for f in [0.05, 0.2, 0.5, 0.8, 0.94]:
			_append_taxiway_connector_lights(pts, len * float(f) + 15.0, 22.5, 135.0, 30.0)
		for k in range(10): pts.append([Vector3(len * 0.2 + k * len * 0.05, 12.0, 345.0), W])
		var bx := len * 0.2
		while bx <= len * 0.7:
			pts.append([Vector3(bx, 0.6, 225.0 - 18.0), B]); pts.append([Vector3(bx, 0.6, 225.0 + 18.0), B])
			if int(bx / 45.0) % 2 == 0: pts.append([Vector3(bx, 0.72, 225.0), G])
			bx += 45.0
	else:
		for f in [0.06, 0.5, 0.93]:
			_append_taxiway_connector_lights(pts, len * float(f) + 9.0, 22.5, 135.0, 24.0)
		for k in range(8): pts.append([Vector3(len * 0.28 + k * len * 0.045, 12.0, 235.0), W])
	var qm := QuadMesh.new(); qm.size = Vector2(0.013, 0.013)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
	mm.mesh = qm; mm.instance_count = pts.size()
	for i in range(pts.size()):
		mm.set_instance_transform(i, Transform3D(Basis(), pts[i][0])); mm.set_instance_color(i, pts[i][1])
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; mt.billboard_keep_scale = true
	mt.fixed_size = true; mt.vertex_color_use_as_albedo = true; mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.albedo_texture = _glow_tex(); mt.albedo_color = Color(1, 1, 1, light_k); mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mt.no_depth_test = false
	light_mats.append(mt)
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mt
	# Учитываем выносные огни захода за оба торца ВПП при отсечении невидимой геометрии.
	mi.custom_aabb = AABB(Vector3(-950, -5, -300), Vector3(len + 1900, 60, 600)); mi.extra_cull_margin = 220.0
	if xia: mi.custom_aabb = AABB(Vector3(-950, -5, -300), Vector3(len + 1900, 60, 1700)); mi.extra_cull_margin = 320.0
	return mi

var _gt: GradientTexture2D
func _glow_tex() -> Texture2D:
	if _gt == null:
		_gt = GradientTexture2D.new(); _gt.fill = GradientTexture2D.FILL_RADIAL; _gt.fill_from = Vector2(0.5, 0.5); _gt.fill_to = Vector2(1.0, 0.5)
		_gt.width = 64; _gt.height = 64
		var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.35, Color(1, 1, 1, 0.8))
		_gt.gradient = g
	return _gt

func _trees(n: Node3D, len: float, avoid := []) -> void:
	# лесополосы вокруг аэродрома: конусные ели и круглые лиственные деревья, MultiMesh, без теней
	var rnd := RandomNumberGenerator.new(); rnd.seed = int(len) * 7 + 3
	var far_z := 560.0 if len >= 3600.0 else 440.0
	var spots: Array = []
	# вся территория аэропорта (с запасом) — зона без деревьев; леса только снаружи неё
	var kx := 700.0; var kz0 := -700.0; var kz1 := far_z + 400.0
	for i in range(700):
		var side := rnd.randi() % 4
		var x := rnd.randf_range(-kx - 700.0, len + kx + 700.0)
		var z := 0.0
		if side == 0: z = rnd.randf_range(kz0 - 800.0, kz0)
		elif side == 1: z = rnd.randf_range(kz1, kz1 + 800.0)
		else:
			z = rnd.randf_range(kz0 - 400.0, kz1 + 400.0)
			x = -kx - rnd.randf_range(0.0, 700.0) if side == 2 else len + kx + rnd.randf_range(0.0, 700.0)
		if _in_avoid(avoid, x, z): continue
		spots.append(Vector3(x, 0.0, z))
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 3.0; cone.height = 13.0; cone.radial_segments = 7; cone.rings = 1
	var ball := SphereMesh.new(); ball.radius = 4.5; ball.height = 8.0; ball.radial_segments = 8; ball.rings = 4
	var trunk := CylinderMesh.new(); trunk.top_radius = 0.35; trunk.bottom_radius = 0.5; trunk.height = 4.0; trunk.radial_segments = 5; trunk.rings = 1
	var kinds := [[cone, 8.5, Color(0.10, 0.27, 0.14)], [ball, 8.5, Color(0.22, 0.38, 0.14)], [trunk, 2.0, Color(0.26, 0.19, 0.12)]]
	var mms: Array = []
	for k in range(3):
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = kinds[k][0]
		mms.append(mm)
	var cs := 0; var bs := 0
	var tr: Array = []; var fo: Array = [[], []]
	for p in spots:
		var sc := rnd.randf_range(0.7, 1.5)
		var kind := rnd.randi() % 2
		var g := rnd.randf_range(0.8, 1.2)
		fo[kind].append([Transform3D(Basis().scaled(Vector3(sc, sc, sc)), (p as Vector3) + Vector3(0, (4.0 + (6.5 if kind == 0 else 4.0)) * sc * 0.5 + 1.0 * sc, 0)), g])
		tr.append(Transform3D(Basis().scaled(Vector3(sc, sc, sc)), (p as Vector3) + Vector3(0, 2.0 * sc, 0)))
	var sets: Array = [fo[0], fo[1], tr]
	for k in range(3):
		var mm: MultiMesh = mms[k]; mm.instance_count = sets[k].size()
		for i in range(sets[k].size()):
			var it = sets[k][i]
			if k < 2:
				mm.set_instance_transform(i, it[0]); var c: Color = kinds[k][2]; mm.set_instance_color(i, Color(c.r * it[1], c.g * it[1], c.b * it[1]))
			else:
				mm.set_instance_transform(i, it); mm.set_instance_color(i, kinds[2][2])
		var mt := StandardMaterial3D.new(); mt.vertex_color_use_as_albedo = true; mt.roughness = 0.9
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mt; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1500, -5, -1600), Vector3(len + 3000, 40, 3200)); n.add_child(mi)

func _houses(n: Node3D, len: float, avoid := []) -> void:
	# посёлки за лесом: коробки-дома с двускатными крышами, MultiMesh
	var rnd := RandomNumberGenerator.new(); rnd.seed = int(len) * 13 + 5
	var far_z := 560.0 if len >= 3600.0 else 440.0
	var bodies: Array = []; var roofs: Array = []
	for c in range(7):
		var cx := rnd.randf_range(-500.0, len + 500.0)
		var cz := -rnd.randf_range(900.0, 1500.0) if c % 2 == 0 else far_z + rnd.randf_range(500.0, 1000.0) + 400.0
		var cols := rnd.randi_range(4, 7); var rows := rnd.randi_range(3, 5)
		for i in range(cols):
			for j in range(rows):
				if rnd.randf() < 0.2: continue
				var p := Vector3(cx + i * 26.0 + rnd.randf_range(-5, 5), 0, cz + j * 30.0 + rnd.randf_range(-5, 5))
				if _in_avoid(avoid, p.x, p.z): continue
				var sc := Vector3(rnd.randf_range(9, 14), rnd.randf_range(5, 8), rnd.randf_range(9, 14))
				var yaw := (PI * 0.5 if (c % 3 == 0) else 0.0)
				bodies.append([Transform3D(Basis(Vector3.UP, yaw).scaled(sc), p + Vector3(0, sc.y * 0.5, 0)), Color(0.86, 0.82, 0.74).lerp(Color(0.7, 0.75, 0.82), rnd.randf())])
				roofs.append([Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc.x * 1.08, 3.2, sc.z * 1.08)), p + Vector3(0, sc.y + 1.5, 0)), Color(0.55, 0.22, 0.16).lerp(Color(0.3, 0.28, 0.3), rnd.randf())])
	var meshes := [BoxMesh.new(), PrismMesh.new()]
	for k in range(2):
		var set_: Array = bodies if k == 0 else roofs
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = meshes[k]; mm.instance_count = set_.size()
		for i in range(set_.size()):
			mm.set_instance_transform(i, set_[i][0]); mm.set_instance_color(i, set_[i][1])
		var mt := StandardMaterial3D.new(); mt.vertex_color_use_as_albedo = true; mt.roughness = 0.9
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mt; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1500, -5, -2500), Vector3(len + 3000, 60, 5000)); mi.add_to_group("det"); n.add_child(mi)

# Указатели руления на обочине параллельной рулёжной дорожки.
# Знаки декоративные и не меняют маршруты или физику самолёта.
func _taxiway_signs(parent: Node3D, len: float) -> void:
	var sign_xs: Array = [len * 0.22, len * 0.50, len * 0.78]
	var labels: Array = ["A  →", "B  →", "HOLD SHORT"]
	var panel_colors: Array[Color] = [Color(0.96, 0.78, 0.12), Color(0.96, 0.78, 0.12), Color(0.72, 0.055, 0.045)]
	for i in range(sign_xs.size()):
		var sx := float(sign_xs[i])
		var board_pos := Vector3(sx, 4.0, 130.5)
		var panel_color: Color = panel_colors[i]
		var panel_width := 7.6 if i == 2 else 5.4
		# Две опоры и панель направления; красная панель предупреждает о точке ожидания.
		_box(parent, Vector3(0.16, 3.1, 0.16), Color(0.32, 0.34, 0.36), board_pos + Vector3(-panel_width * 0.44, -1.55, 0.0))
		_box(parent, Vector3(0.16, 3.1, 0.16), Color(0.32, 0.34, 0.36), board_pos + Vector3(panel_width * 0.44, -1.55, 0.0))
		var panel := _box(parent, Vector3(panel_width, 1.65, 0.24), panel_color, board_pos)
		panel.material_override = _m(panel_color)
		var label := Label3D.new()
		label.text = str(labels[i])
		label.font_size = 40 if i == 2 else 54
		label.pixel_size = 0.012
		label.modulate = Color(1.0, 0.96, 0.94) if i == 2 else Color(0.08, 0.10, 0.11)
		label.outline_size = 3
		label.position = board_pos + Vector3(0.0, -0.12, -0.14)
		parent.add_child(label)
	# Дополнительные жёлтые указатели у въездов на служебную полосу.
	for side in [-1.0, 1.0]:
		var route_x := len * (0.18 if side < 0.0 else 0.82)
		var small_pos := Vector3(route_x, 2.0, 184.0)
		var small_panel := _box(parent, Vector3(4.0, 1.15, 0.18), Color(0.96, 0.78, 0.12), small_pos)
		small_panel.material_override = _m(Color(0.96, 0.78, 0.12))
		var small_label := Label3D.new()
		small_label.text = "SERVICE  →" if side < 0.0 else "SERVICE  ←"
		small_label.font_size = 25
		small_label.pixel_size = 0.012
		small_label.modulate = Color(0.08, 0.10, 0.11)
		small_label.outline_size = 2
		small_label.position = small_pos + Vector3(0.0, -0.08, -0.11)
		parent.add_child(small_label)

func set_airports(aps: Array, route_brg: float, progress_cb: Callable = Callable()) -> void:
	for a in airports: a.node.queue_free()
	light_mats.clear(); pools.clear()
	_nav_cache.clear(); _route_mesh = null
	airports.clear(); traffic.clear(); airport_ops.clear(); movers.clear(); _ai_clock = 0.0; _movers_last_time = -1.0; brg = route_brg
	_airport_data_dirty = true
	var seen_airport_ids: Dictionary = {}
	var unique_airports: Array = []
	for a in aps:
		var airport_id := str(a.get("id", ""))
		if airport_id != "" and seen_airport_ids.has(airport_id): continue
		if airport_id != "": seen_airport_ids[airport_id] = true
		unique_airports.append(a)
	var total := maxi(1, unique_airports.size())
	for airport_index in range(unique_airports.size()):
		var a: Dictionary = unique_airports[airport_index]
		var airport_id := str(a.get("id", ""))
		var base_progress := 38.0 + 8.0 * float(airport_index) / float(total)
		if progress_cb.is_valid(): progress_cb.call("Создаём ВПП и разметку…", base_progress + 1.0)
		await get_tree().process_frame
		var n := Node3D.new(); add_child(n)
		if str(a.id) == "XIA":
			_xia_airport(n, a, route_brg)
			if progress_cb.is_valid(): progress_cb.call("Аэропорт готовим…", base_progress + 7.0)
			await get_tree().process_frame
			continue
		var airport_hd: float = float(a.hd) if a.has("hd") and a.hd != null else route_brg
		var origin_lat := float(a.lat)
		var origin_lon := float(a.lon)
		var mi := MeshInstance3D.new(); mi.mesh = _airport_mesh(float(a.len), airport_id, origin_lat, origin_lon, airport_hd); n.add_child(mi)
		_airport_runway_designators(n, AR.DATA.get(airport_id, []), origin_lat, origin_lon, airport_hd)
		if ultra_on and not _airport_osm_has(airport_id):
			var tsh: Shader = load("res://shaders/packs/airport_ground_pbr_pack_10/rubber_tire_marks_decal.gdshader"); var ttx: Texture2D = load("res://assets/tex/tire_marks.png")
			for e in [0, 1]:
				var pm := PlaneMesh.new(); pm.size = Vector2(700.0, 20.0)
				var tm := MeshInstance3D.new(); tm.mesh = pm
				var tmat := ShaderMaterial.new(); tmat.shader = tsh; tmat.set_shader_parameter("tire_mark_tex", ttx); tmat.set_shader_parameter("opacity", 0.75)
				tm.material_override = tmat; tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				tm.position = Vector3(600.0 if e == 0 else float(a.len) - 600.0, 0.37, 0.0); tm.rotation_degrees = Vector3(0, 0 if e == 0 else 180, 0)
				n.add_child(tm)
		n.set_meta("airport_origin_lat", origin_lat)
		n.set_meta("airport_origin_lon", origin_lon)
		n.set_meta("airport_heading", airport_hd)
		if progress_cb.is_valid(): progress_cb.call("Строим терминалы и рулёжные дорожки…", base_progress + 2.0)
		await get_tree().process_frame
		if _airport_osm_has(airport_id):
			await _airport_osm_details(n, airport_id, origin_lat, origin_lon, airport_hd)
		else:
			if not AR.DATA.has(airport_id): n.add_child(_light_node(float(a.len)))
			_airport_details(n, float(a.len), str(a.id))
			_taxiway_signs(n, float(a.len))
		if progress_cb.is_valid(): progress_cb.call("Добавляем объекты аэродрома…", base_progress + 5.0)
		await get_tree().process_frame
		_airport_profile(n, str(a.id), float(a.len))
		var avoid := _profile_avoid(airport_id, float(a.len), origin_lat, origin_lon, airport_hd)
		_trees(n, float(a.len), avoid)
		if progress_cb.is_valid(): progress_cb.call("Размещаем здания и окружение…", base_progress + 6.0)
		await get_tree().process_frame
		_houses(n, float(a.len), avoid)
		var hd: float = airport_hd
		airports.append({"node": n, "lat": a.lat, "lon": a.lon, "elev": a.elev, "len": a.len, "id": a.id, "hd": hd})
		n.rotation.y = deg_to_rad(90.0 - hd)
		if progress_cb.is_valid(): progress_cb.call("Аэропорт создан", base_progress + 7.0)
	# Не делаем yield после последнего этапа: возвращаем управление вызывающему
	# загрузчику сразу, чтобы он мог показать следующий этап и продолжить запуск.
	var t0 := Time.get_ticks_msec()
	var merged: Vector2i = Batch.merge(airports.map(func(x): return x.node), [self], 600.0)
	print("Аэропорты: объединено деталей %d в %d, %d мс" % [merged.x, merged.y, Time.get_ticks_msec() - t0])

# вымышленный большой аэропорт XIA: целиком 3D-модель пользователя (две ВПП, терминал с пирсами, телетрапы, ангары, башня)
# систему координат аэродрома задаёт sim.js: ВПП 1 по оси X от торца (x 0..2800), z вправо; модель сдвинута на (+1500, +640)
func _xia_airport(n: Node3D, a: Dictionary, route_brg: float) -> void:
	var ps = load("res://assets/props/big_airport.scn")
	if ps != null:
		var m: Node3D = (ps as PackedScene).instantiate()
		m.position = Vector3(1500.0, -0.05, 640.0)
		n.add_child(m)
	n.add_child(_light_node(float(a.len), true))
	var hd: float = float(a.hd) if a.has("hd") and a.hd != null else route_brg
	airports.append({"node": n, "lat": a.lat, "lon": a.lon, "elev": a.elev, "len": a.len, "id": a.id, "hd": hd})
	n.rotation.y = deg_to_rad(90.0 - hd)

# ---------- реальные низкополигональные модели наземной техники ----------

func _ground_bounds(node: Node, parent_xform: Transform3D, result: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh_bounds: AABB = parent_xform * (node as MeshInstance3D).get_aabb()
		if result.has("bounds"):
			var previous: AABB = result["bounds"]
			result["bounds"] = previous.merge(mesh_bounds)
		else:
			result["bounds"] = mesh_bounds
	for child in node.get_children():
		if child is Node3D:
			var child_xform: Transform3D = parent_xform * (child as Node3D).transform
			_ground_bounds(child, child_xform, result)

# Один общий материал и меш для мигающих янтарных маячков спецтехники.
func _add_service_beacon(parent: Node3D, local_pos: Vector3, parent_scale: float = 1.0) -> void:
	if _service_beacon_mesh == null:
		_service_beacon_mesh = SphereMesh.new()
		_service_beacon_mesh.radius = 0.5
		_service_beacon_mesh.height = 1.0
		_service_beacon_mesh.radial_segments = 8
		_service_beacon_mesh.rings = 4
	if _service_beacon_material == null:
		_service_beacon_material = StandardMaterial3D.new()
		_service_beacon_material.albedo_color = Color(1.0, 0.52, 0.08)
		_service_beacon_material.emission_enabled = true
		_service_beacon_material.emission = Color(1.0, 0.30, 0.025)
		_service_beacon_material.emission_energy_multiplier = 2.1
		_service_beacon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lamp := MeshInstance3D.new()
	lamp.name = "GroundVehicleAmberBeacon"
	lamp.mesh = _service_beacon_mesh
	lamp.material_override = _service_beacon_material
	lamp.scale = Vector3.ONE * (0.36 / maxf(parent_scale, 0.001))
	lamp.position = local_pos
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(lamp)

func _ground_model(parent: Node3D, model_id: String, pos: Vector3, yaw: float, target_length: float) -> Node3D:
	var path := "res://assets/ground_services/%s.glb" % model_id
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	var data: Dictionary = {}
	_ground_bounds(model, Transform3D.IDENTITY, data)
	if not data.has("bounds"):
		model.free()
		return null
	var bounds: AABB = data["bounds"]
	if bounds.size.z < 0.1:
		model.free()
		return null
	var scale_factor: float = target_length / bounds.size.z
	var center := bounds.position + bounds.size * 0.5
	var offset := Vector3(center.x * scale_factor, bounds.position.y * scale_factor, center.z * scale_factor)
	offset = offset.rotated(Vector3.UP, yaw)
	model.scale = Vector3.ONE * scale_factor
	model.rotation.y = yaw
	model.set_meta("ground_yaw_offset", yaw)
	model.position = pos - offset
	# Маячок расположен по центру крыши; поправка учитывает масштаб исходного GLB.
	_add_service_beacon(model, Vector3(center.x, bounds.position.y + bounds.size.y + 0.18 / maxf(scale_factor, 0.001), center.z), scale_factor)
	var wheel_nodes: Array[Node3D] = []
	var steering_nodes: Array[Node3D] = []
	var stack: Array[Node] = [model]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is Node3D:
			var node_name := str(node.name).to_lower()
			if node_name.begins_with("wheel-"):
				wheel_nodes.append(node as Node3D)
			elif node_name.begins_with("steer-"):
				steering_nodes.append(node as Node3D)
	if not wheel_nodes.is_empty():
		model.set_meta("ground_wheels", wheel_nodes)
		model.set_meta("ground_steering", steering_nodes)
		model.set_meta("ground_wheel_radius", clampf(target_length * 0.055, 0.16, 0.65))
		for pivot in steering_nodes:
			pivot.set_meta("ground_base_yaw", pivot.rotation.y)
	model.add_to_group("airport_ground_models")
	model.set_meta("ground_model_id", model_id)
	parent.add_child(model)
	return model

func _ground_baggage_carts(parent: Node3D, count := 2) -> void:
	var trailers: Array = parent.get_meta("ground_trailers", [])
	for i in range(count):
		var cart := Node3D.new()
		cart.name = "BaggageCart_%d" % i
		cart.position = Vector3(0, 0, -2.0 - float(i) * 2.7)
		parent.add_child(cart)
		_box(cart, Vector3(1.7, 0.18, 2.4), Color(0.45, 0.47, 0.5), Vector3(0, 0.62, 0))
		_box(cart, Vector3(1.7, 0.7, 0.08), Color(0.55, 0.57, 0.6), Vector3(0, 0.95, -1.16))
		_wheels(cart, [-0.75, 0.75], [-0.7, 0.7], 0.22, 0.0)
		trailers.append(cart)
	parent.set_meta("ground_trailers", trailers)

func _airport_details(par: Node3D, len: float, id := "") -> void:
	var n := Node3D.new(); n.add_to_group("det"); par.add_child(n)
	par.set_meta("airport_detail_root", n)
	var pr: Dictionary = AP.P.get(id, {})
	var tstyle: String = str(pr.get("t", "lin"))
	var dz := 73.0 if len >= 3600.0 else -27.0   # терминал в 50 м перед носом самолёта на гейте (гейт z=205 / 305)
	var rnd := RandomNumberGenerator.new(); rnd.seed = int(len * 7.0)
	for k in range(2):   # ангары
		var hx := len * (0.22 + 0.07 * k)
		if _kit_part(n, "maintenance_hangar", Vector3(hx, 0, 345 + dz), 0.55): continue
		_box(n, Vector3(60, 14, 48), Color(0.75, 0.77, 0.8), Vector3(hx, 7, 330 + dz))
		var rf := _cyl(n, 24.0, 60.0, Color(0.55, 0.6, 0.68), Vector3(hx, 14, 330 + dz), Vector3(0, 0, 90))
		(rf.mesh as CylinderMesh).height = 60.0; rf.scale = Vector3(0.28, 1, 1); rf.rotation_degrees = Vector3(90, 0, 90)
		_box(n, Vector3(30, 11, 0.5), Color(0.25, 0.3, 0.38), Vector3(hx, 5.5, 306 + dz))
	var hm := _m(Color(1, 0.9, 0.6)); hm.emission_enabled = true; hm.emission = Color(1, 0.85, 0.5); hm.emission_energy_multiplier = 1.2
	# прожекторные мачты по краям перрона (вместо фонарей посередине)
	var big := len >= 3600.0
	var ax0 := len * (0.2 if big else 0.28); var ax1 := len * (0.7 if big else 0.62)
	var azn := 211.0 if big else 121.0; var azf := 346.0 if big else 238.0
	var masts: Array = []
	for mz in [azn, azf]:
		masts.append(Vector3(ax0 - 8.0, 0, mz)); masts.append(Vector3(ax1 + 8.0, 0, mz))
	var mxx := ax0 + 120.0
	while mxx < ax1 - 60.0:
		masts.append(Vector3(mxx, 0, azf)); mxx += 130.0
	var mast_i := 0
	for mp in masts:
		var mv := mp as Vector3
		_box(n, Vector3(0.7, 28, 0.7), Color(0.55, 0.56, 0.6), Vector3(mv.x, 14, mv.z))
		# Real local apron illumination: limited to the four main perimeter masts
		# and disabled on lower graphics presets to protect mobile performance.
		if mast_i < 4:
			var apron_light := SpotLight3D.new()
			apron_light.name = "ApronFloodlight_%d" % mast_i
			apron_light.light_color = Color(1.0, 0.88, 0.70)
			apron_light.light_energy = 1.35
			apron_light.spot_range = 96.0
			apron_light.spot_angle = 72.0
			apron_light.spot_attenuation = 1.25
			apron_light.shadow_enabled = false
			apron_light.position = Vector3(mv.x, 27.0, mv.z)
			apron_light.rotation_degrees = Vector3(62.0, 0.0, 0.0)
			apron_light.distance_fade_enabled = true
			apron_light.distance_fade_begin = 72.0
			apron_light.distance_fade_length = 38.0
			apron_light.visible = light_k > 0.5 and quality >= 2
			apron_light.add_to_group("airport_apron_lights")
			n.add_child(apron_light)
		mast_i += 1
		var face := -1.0 if mv.z > (azn + azf) * 0.5 else 1.0
		var hd := _box(n, Vector3(7.0, 2.6, 0.7), Color(0.3, 0.3, 0.34), Vector3(mv.x, 28.6, mv.z + face * 0.6)); hd.rotation_degrees = Vector3(-face * 18.0, 0, 0)
		var pool := MeshInstance3D.new(); var pq := QuadMesh.new(); pq.size = Vector2(90, 90); pool.mesh = pq
		pool.rotation_degrees = Vector3(-90, 0, 0); pool.position = Vector3(mv.x, 0.5, mv.z + face * 28.0); pool.material_override = _pool_mat(); pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pool.visible = light_k > 0.5; n.add_child(pool); pools.append(pool)
		var cn := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 1.5; cm.bottom_radius = 24.0; cm.height = 28.0; cm.radial_segments = 12; cm.rings = 1; cn.mesh = cm
		cn.position = Vector3(mv.x, 14.0, mv.z + face * 14.0); cn.rotation_degrees = Vector3(face * 26.0, 0, 0); cn.material_override = _pool_mat(true); cn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cn.visible = light_k > 0.5; n.add_child(cn); pools.append(cn)
		for li in range(6):
			var lp := _box(n, Vector3(0.9, 0.7, 0.2), Color(1, 1, 1), Vector3(mv.x - 2.7 + li * 1.08, 28.9 + (li % 2) * 0.9, mv.z + face * 1.1)); lp.material_override = hm
	# терминал со стеклом, телетрапы, припаркованные самолёты, диспетчерская башня, ветроуказатель
	var tx0 := len * 0.30; var tlen := len * 0.30 * float(pr.get("tl", 1.0))
	if tstyle == "small": tx0 = len * 0.45 - 160.0; tlen = 120.0
	if tstyle == "lin":
		_terminal_lin(n, Color.html(str(pr.get("tc", "d1d6dc"))), tx0, tlen, dz)
	else:
		var c0 := n.get_child_count()
		_terminal_style(n, tstyle, Color.html(str(pr.get("tc", "d1d6dc"))), tx0, tlen, dz)
		_concretize(n, c0)
	_terminal_profile_rear_detail(n, tstyle, tx0, tlen, dz)
	# Разнообразный флот на стоянках: тип борта и ливрея выбираются
	# детерминированно по аэропорту и гейту, чтобы сцены не мигали при перезагрузке.
	var airport_plane_types: Array[String] = ["A320", "A321", "A330", "A350", "A388", "A3ST", "B737", "B748", "B767", "B77W", "B787", "CRJ200", "TU204"]
	var airport_liveries: Array[String] = ["aeroflot", "s7", "turkish", "emirates", "ryanair", "lufthansa", "qatar", "delta", "united", "airfrance", "singapore", "ba", "redwings"]
	var airport_taxi_z := 183.0 if id == "XIA" else (225.0 if big else 135.0)
	var nac := int(clampf(tlen / 92.0, 2.0, 6.0))
	for i in range(nac):
		var gx := tx0 + 46.0 + i * 92.0
		if absf(gx - len * 0.45) < 50.0: continue
		if tstyle != "small": _jetway(n, Vector3(gx + 6.0, 0.0, 281.0 + dz), 252.0 + dz)
		var pick := posmod(abs(hash(id)) + i * 7, airport_plane_types.size())
		var model_id := airport_plane_types[pick]
		var ac_root: Node3D = null
		# Нос любого самолёта стоит у телетрапа: длинные отодвигаются хвостом к рулёжке.
		var ac_len: float = float(MODEL_LEN[model_id]) * (1.04 if model_id == "B737" else 1.0)
		var stand_z := 232.0 + dz + 19.0 - ac_len * 0.5
		# Первый гейт отводим под движущийся AI-борт, второй оставляем свободным
		# как безопасный интервал для размаха крыла. Остальные стоянки статические.
		if i == 0 or i >= 2:
			ac_root = parked_plane(n, model_id, Vector3(gx, 0.0, stand_z), 180.0, APRON_Y)
		# Полный набор наземной техники ставим только у двух основных стоянок,
		# чтобы остальные гейты не перегружали мобильный GPU десятками одинаковых машин.
		var crew: Array = []
		var tug: Node3D = null
		var tug_home := Vector3(gx, APRON_Y - 0.06, stand_z + ac_len * 0.5 + 2.6)
		if i == 0 or i == 2:
			crew = _gate_crew(n, gx, stand_z, ac_len, 232.0 + dz + 26.0, tstyle == "small", i == 0)
			tug = _gate_vehicle(n, "pushback-tug-8eab46" if i == 0 else "towbarless-pushback-tug-989602", 4.0)
			if tug != null: _place_vehicle(tug, tug_home, Vector3(0, 0, -1), 0.016)
		if i == 0 and is_instance_valid(ac_root) and airport_ops.size() < 6:
			var home_pos: Vector3 = ac_root.position
			var cx := len * 0.45
			airport_ops.append({"n": ac_root, "home": home_pos, "len": len, "taxi_z": airport_taxi_z, "airport_id": id,
				"legs": _bot_legs(gx, stand_z, airport_taxi_z, cx, len, home_pos.y), "leg": 0, "s": 0.0, "v": 0.0,
				"t": float(airport_ops.size()) * -35.0 + 14.0, "orbit": {}, "pos": home_pos, "yaw": PI, "bot_state": "parked",
				"runway_position": home_pos, "vehicles": crew, "tug": tug, "tug_home": tug_home, "tug_path": {}, "tug_p": 0.0})
	# Движение транспорта по отдельной служебной полосе позади стоянок.
	# Маршруты ограничены перроном и не пересекают ВПП или места стоянки самолётов.
	if tlen > 75.0:
		var lane_x0 := tx0 + 18.0
		var lane_x1 := tx0 + tlen - 18.0
		# Все машины идут по одной петле перед терминалом с равными интервалами:
		# не въезжают в здание и не проезжают друг сквозь друга.
		var first := movers.size()
		var loop_z := 232.0 + dz + 26.0
		for spec in [["apron-passenger-bus-c46aef", 11.0], ["baggage-tug-fb69f7", 3.2], ["follow-me-car-b3c6a5", 4.4], ["de-icing-truck-36f09e", 8.0]]:
			var mover := _ground_model(n, str(spec[0]), Vector3(lane_x0, 0.0, loop_z), 0.0, float(spec[1]))
			if mover == null: continue
			if str(spec[0]).begins_with("baggage"): _ground_baggage_carts(mover, 2)
			movers.append({"n": mover, "x0": lane_x0, "x1": lane_x1, "z": loop_z, "v": 4.5, "ph": 0.0, "r": 6.0, "side": 1.0})
		var loop_len := (lane_x1 - lane_x0) * 2.0 + TAU * 6.0
		for k in range(first, movers.size()):
			movers[k].ph = float(k - first) * loop_len / float(movers.size() - first) / 4.5
		# Пожарная машина дежурит на отдельной площадке за служебной полосой.
		_ground_model(n, "airport-crash-tender-2422ba", Vector3(tx0 - 22.0, 0.0, loop_z + 6.0), PI * 0.5, 8.5)
	var c1 := n.get_child_count()
	var tower_style := str(pr.get("tw", "std"))
	var tower_pos := Vector3(tx0 + tlen + 60.0, 0.0, 320 + dz)
	_tower(n, tower_style, tower_pos)
	# Красный авиационный огонь на верхушке диспетчерской башни.
	var beacon_mesh := SphereMesh.new()
	beacon_mesh.radius = 0.72
	beacon_mesh.height = 1.44
	beacon_mesh.radial_segments = 8
	beacon_mesh.rings = 4
	var beacon_mat := StandardMaterial3D.new()
	beacon_mat.albedo_color = Color(0.9, 0.06, 0.035)
	beacon_mat.emission_enabled = true
	beacon_mat.emission = Color(1.0, 0.035, 0.015)
	beacon_mat.emission_energy_multiplier = 2.2
	beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_mesh.material = beacon_mat
	var tower_beacon := MeshInstance3D.new()
	tower_beacon.name = "TowerObstructionBeacon"
	tower_beacon.mesh = beacon_mesh
	var tower_top := 115.0 if tower_style == "needle" else (78.0 if tower_style == "tulip" else (73.0 if tower_style == "square" else 74.0))
	tower_beacon.position = tower_pos + Vector3(0.0, tower_top, 0.0)
	tower_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tower_beacon.add_to_group("airport_tower_beacons")
	tower_beacon.visible = light_k > 0.5 and _tower_beacon_on
	n.add_child(tower_beacon)
	_concretize(n, c1)
	_airport_surround(n, len, tx0, tlen, dz)
	_apron_micro_detail(n, len, tx0, tlen, dz)
	_airport_wayfinding(n, tx0, tlen, dz)
	_terminal_interior(n, tx0, tlen, dz, id)
	_cyl(n, 0.12, 9.0, Color(0.85, 0.85, 0.88), Vector3(len * 0.12, 4.5, -70))   # ветроуказатель
	var ws := CylinderMesh.new(); ws.top_radius = 0.2; ws.bottom_radius = 0.6; ws.height = 3.5
	var wi := MeshInstance3D.new(); wi.mesh = ws; wi.material_override = _m(Color(1.0, 0.45, 0.1)); wi.position = Vector3(len * 0.12 + 1.8, 8.6, -70); wi.rotation_degrees = Vector3(0, 0, 90); n.add_child(wi)
	for i in range(60):   # деревья по периметру
		var tx := len * (-0.1 + 1.2 * rnd.randf()); var tz := (420.0 + rnd.randf() * 260.0) * (1.0 if rnd.randf() < 0.7 else -1.0)
		if tz < 0 and absf(tz) < 520.0: tz -= 300.0
		var h := 7.0 + rnd.randf() * 7.0
		_cyl(n, 0.4, h * 0.4, Color(0.3, 0.2, 0.12), Vector3(tx, h * 0.2, tz))
		var cone := CylinderMesh.new(); cone.top_radius = 0.1; cone.bottom_radius = 3.0 + rnd.randf() * 2.0; cone.height = h
		var ci := MeshInstance3D.new(); ci.mesh = cone; ci.material_override = _m(Color(0.1, 0.3 + rnd.randf() * 0.1, 0.14)); ci.position = Vector3(tx, h * 0.55, tz); n.add_child(ci)

# держатель с моделью в центре: его можно свободно двигать и поворачивать
func _gate_vehicle(parent: Node3D, model_id: String, length: float) -> Node3D:
	var holder := Node3D.new(); parent.add_child(holder)
	if _ground_model(holder, model_id, Vector3.ZERO, 0.0, length) == null:
		holder.queue_free()
		return null
	return holder

# техника у стоянки: подъезжает со служебной дороги и встаёт вокруг самолёта, не заезжая в него
func _gate_crew(parent: Node3D, gx: float, sz: float, L: float, road_z: float, stairs: bool, full: bool) -> Array:
	var fus := L * 0.045
	var y := APRON_Y - 0.06
	var at := func(x: float, z: float) -> Vector3: return Vector3(gx + x, y, sz + z)
	var road := road_z - sz
	var fx := maxf(11.0, L * 0.36)
	var cx := fus + 7.3
	var bx := maxf(32.0, L * 0.5 + 8.0)
	var specs: Array = [
		["aviation-fuel-tanker-truck-37ed29", 8.0, [at.call(fx + 22.0, road), at.call(fx, road), at.call(fx, -2.0)], "refuel"],
		["catering-truck-496150", 6.0, [at.call(-(cx + 14.0), road), at.call(-(cx + 14.0), -L * 0.28), at.call(-cx, -L * 0.28)], "boarding"],
		["baggage-tug-fb69f7", 3.2, [at.call(fus + 28.0, road), at.call(fus + 28.0, -L * 0.2), at.call(fus + 10.0, -L * 0.2)], "baggage"],
		["apron-passenger-bus-c46aef", 11.0, [at.call(-bx, road), at.call(-bx, 4.0)], "boarding"],
	]
	if stairs: specs.append(["airstairs-truck-de0f4b", 5.2, [at.call(fus + 15.3, road), at.call(fus + 15.3, L * 0.3), at.call(fus + 3.3, L * 0.3)], "boarding"])
	if full:
		specs.append(["belt-loader-3d84fd", 6.0, [at.call(fus + 16.0, road), at.call(fus + 16.0, -L * 0.2), at.call(fus + 3.8, -L * 0.2)], "baggage"])
		specs.append(["ground-power-unit-326361", 2.5, [at.call(-(fus + 13.5), road), at.call(-(fus + 13.5), L * 0.3), at.call(-(fus + 3.5), L * 0.3)], "power"])
	var out: Array = []
	for spec in specs:
		var holder := _gate_vehicle(parent, str(spec[0]), float(spec[1]))
		if holder == null: continue
		if str(spec[0]).begins_with("baggage"): _ground_baggage_carts(holder.get_child(0) as Node3D, 2)
		var path := _make_path(spec[2], 5.0)
		_drive_path(holder, path, 1.0, 0.016)
		out.append({"n": holder, "path": path, "p": 1.0, "service": str(spec[3])})
	return out

# Указатели терминала и зон обслуживания: единый стиль, минимум отдельных узлов.
func _airport_wayfinding(parent: Node3D, tx0: float, tlen: float, dz: float) -> void:
	if tlen < 40.0: return
	var sign_positions := [
		Vector3(tx0 + tlen * 0.22, 12.2, 268.0 + dz),
		Vector3(tx0 + tlen * 0.50, 12.2, 268.0 + dz),
		Vector3(tx0 + tlen * 0.78, 12.2, 268.0 + dz)
	]
	var sign_texts := ["GATES 01–04   →", "DEPARTURES  ↑", "ARRIVALS  ←"]
	var sign_colors := [Color(0.04, 0.20, 0.34), Color(0.04, 0.24, 0.38), Color(0.12, 0.22, 0.30)]
	for i in range(sign_positions.size()):
		var p: Vector3 = sign_positions[i]
		var board := _box(parent, Vector3(18.0, 3.2, 0.34), sign_colors[i], p)
		board.material_override = _m(sign_colors[i])
		_box(parent, Vector3(18.2, 0.10, 0.40), Color(0.72, 0.78, 0.82), p + Vector3(0, 1.62, 0))
		var label := Label3D.new()
		label.text = sign_texts[i]
		label.font_size = 48
		label.pixel_size = 0.026
		label.modulate = Color(0.96, 0.98, 1.0)
		label.outline_size = 7
		label.outline_modulate = Color(0.015, 0.06, 0.11)
		label.position = p + Vector3(0, -0.10, -0.19)
		label.rotation.y = PI
		parent.add_child(label)
	# Информационные стойки у края терминальной площади, вне полос движения.
	for i in range(2):
		var x := tx0 + tlen * (0.18 + float(i) * 0.64)
		_box(parent, Vector3(0.18, 3.0, 0.18), Color(0.30, 0.33, 0.36), Vector3(x, 1.5, 374.0 + dz))
		_box(parent, Vector3(2.8, 1.8, 0.24), Color(0.03, 0.18, 0.29), Vector3(x, 3.2, 374.0 + dz))
		var info_label := Label3D.new()
		info_label.text = "INFO"
		info_label.font_size = 32
		info_label.pixel_size = 0.018
		info_label.modulate = Color(0.92, 0.97, 1.0)
		info_label.outline_size = 5
		info_label.position = Vector3(x, 3.2, 373.86 + dz)
		info_label.rotation.y = PI
		parent.add_child(info_label)

# Интерьер виден сквозь фасад: ожидание пассажиров, кресла и информационное табло.
# Повторяющиеся пассажиры и кресла собраны в MultiMesh для мобильной производительности.
func _terminal_interior(parent: Node3D, tx0: float, tlen: float, dz: float, id := "") -> void:
	if tlen < 100.0: return
	var z_front := 300.0 + dz - 18.2
	var x_center := tx0 + tlen * 0.5
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(3.2, 0.42, 1.15)
	var seat_mm := MultiMesh.new()
	seat_mm.transform_format = MultiMesh.TRANSFORM_3D
	seat_mm.mesh = seat_mesh
	var seat_points: Array[Transform3D] = []
	var seat_count := mini(12, maxi(4, int(tlen / 22.0)))
	for i in range(seat_count):
		var x := tx0 + 14.0 + float(i) * ((tlen - 28.0) / maxf(1.0, float(seat_count - 1)))
		seat_points.append(Transform3D(Basis(), Vector3(x, 2.0, z_front + 7.0)))
	seat_mm.instance_count = seat_points.size()
	for i in range(seat_points.size()): seat_mm.set_instance_transform(i, seat_points[i])
	var seats := MultiMeshInstance3D.new()
	seats.multimesh = seat_mm
	var seat_mat := StandardMaterial3D.new()
	seat_mat.albedo_color = Color(0.10, 0.20, 0.31)
	seat_mat.roughness = 0.72
	seats.material_override = seat_mat
	seats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(seats)

	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.38
	body_mesh.height = 1.45
	body_mesh.radial_segments = 6
	body_mesh.rings = 3
	var body_mm := MultiMesh.new()
	body_mm.transform_format = MultiMesh.TRANSFORM_3D
	body_mm.use_colors = true
	body_mm.mesh = body_mesh
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.25
	head_mesh.height = 0.5
	head_mesh.radial_segments = 6
	head_mesh.rings = 3
	var head_mm := MultiMesh.new()
	head_mm.transform_format = MultiMesh.TRANSFORM_3D
	head_mm.use_colors = true
	head_mm.mesh = head_mesh
	var body_points: Array[Transform3D] = []
	var head_points: Array[Transform3D] = []
	var people := mini(10, maxi(4, int(tlen / 26.0)))
	var clothes := [Color(0.12, 0.30, 0.55), Color(0.48, 0.18, 0.16), Color(0.18, 0.38, 0.28), Color(0.34, 0.30, 0.42), Color(0.65, 0.40, 0.16)]
	for i in range(people):
		var px := tx0 + 18.0 + float(i) * ((tlen - 36.0) / maxf(1.0, float(people - 1)))
		var pz := z_front + (4.0 if i % 2 == 0 else 11.0)
		body_points.append(Transform3D(Basis(), Vector3(px, 3.0, pz)))
		head_points.append(Transform3D(Basis(), Vector3(px, 3.95, pz)))
	body_mm.instance_count = body_points.size()
	head_mm.instance_count = head_points.size()
	for i in range(body_points.size()):
		body_mm.set_instance_transform(i, body_points[i])
		head_mm.set_instance_transform(i, head_points[i])
		body_mm.set_instance_color(i, clothes[i % clothes.size()])
		head_mm.set_instance_color(i, Color(0.72, 0.55, 0.42))
	var bodies := MultiMeshInstance3D.new()
	bodies.multimesh = body_mm
	var body_mat := StandardMaterial3D.new()
	body_mat.vertex_color_use_as_albedo = true
	body_mat.roughness = 0.9
	bodies.material_override = body_mat
	bodies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bodies)
	var heads := MultiMeshInstance3D.new()
	heads.multimesh = head_mm
	var head_mat := StandardMaterial3D.new()
	head_mat.vertex_color_use_as_albedo = true
	head_mat.roughness = 0.95
	heads.material_override = head_mat
	heads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(heads)
	terminal_people_groups.append({"body": body_mm, "head": head_mm, "origins": body_points, "phase": float(terminal_people_groups.size()) * 1.7})

	# Стойки регистрации с мониторами и понятной нумерацией.
	var checkin_count := mini(4, maxi(2, int(tlen / 95.0)))
	for ci in range(checkin_count):
		var cx := tx0 + tlen * (0.28 + float(ci) * (0.44 / maxf(1.0, float(checkin_count - 1))))
		var counter_pos := Vector3(cx, 1.05, z_front + 23.0)
		_box(parent, Vector3(8.0, 1.65, 2.2), Color(0.72, 0.76, 0.79), counter_pos)
		_box(parent, Vector3(8.2, 0.16, 2.35), Color(0.10, 0.23, 0.32), counter_pos + Vector3(0, 0.90, 0))
		_box(parent, Vector3(1.35, 1.05, 0.18), Color(0.025, 0.08, 0.12), counter_pos + Vector3(0, 2.05, -0.75))
		var checkin_label := Label3D.new()
		checkin_label.text = "CHECK-IN %02d" % (ci + 1)
		checkin_label.font_size = 30
		checkin_label.pixel_size = 0.018
		checkin_label.modulate = Color(0.86, 0.96, 1.0)
		checkin_label.outline_size = 4
		checkin_label.position = counter_pos + Vector3(0, 2.9, -0.82)
		parent.add_child(checkin_label)

		# Сотрудник за стойкой и короткая организованная очередь из трёх пассажиров.
		var staff_parts := _person(Color(0.10, 0.22, 0.34), true)
		var staff_root: Node3D = staff_parts["root"]
		staff_root.position = Vector3(cx, 0.0, z_front + 19.2)
		staff_root.rotation.y = PI
		parent.add_child(staff_root)
		var queue_body := MultiMesh.new()
		queue_body.transform_format = MultiMesh.TRANSFORM_3D
		queue_body.use_colors = true
		queue_body.mesh = body_mesh
		var queue_head := MultiMesh.new()
		queue_head.transform_format = MultiMesh.TRANSFORM_3D
		queue_head.use_colors = true
		queue_head.mesh = head_mesh
		var queue_origins: Array[Transform3D] = []
		for qi in range(3):
			var qpos := Vector3(cx + (0.0 if qi == 0 else (0.85 if qi % 2 == 1 else -0.85)), 3.0, z_front + 30.0 + float(qi) * 3.0)
			var qbasis := Basis(Vector3.UP, PI)
			queue_origins.append(Transform3D(qbasis, qpos))
		queue_body.instance_count = queue_origins.size()
		queue_head.instance_count = queue_origins.size()
		for qi in range(queue_origins.size()):
			queue_body.set_instance_transform(qi, queue_origins[qi])
			queue_head.set_instance_transform(qi, Transform3D(queue_origins[qi].basis, queue_origins[qi].origin + Vector3(0, 0.95, 0)))
			queue_body.set_instance_color(qi, clothes[(ci + qi + 1) % clothes.size()])
			queue_head.set_instance_color(qi, Color(0.72, 0.55, 0.42))
		var queue_bodies := MultiMeshInstance3D.new()
		queue_bodies.multimesh = queue_body
		queue_bodies.material_override = body_mat
		queue_bodies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(queue_bodies)
		var queue_heads := MultiMeshInstance3D.new()
		queue_heads.multimesh = queue_head
		queue_heads.material_override = head_mat
		queue_heads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(queue_heads)
		terminal_queue_groups.append({"body": queue_body, "head": queue_head, "origins": queue_origins, "phase": float(ci) * 0.9})

		# Компактная багажная лента рядом со стойкой: движущаяся тёмная лента и ролики.
		var belt_pos := Vector3(cx + 7.0, 0.72, z_front + 24.0)
		_box(parent, Vector3(4.2, 0.42, 1.25), Color(0.16, 0.19, 0.22), belt_pos)
		_box(parent, Vector3(3.8, 0.08, 0.92), Color(0.035, 0.045, 0.055), belt_pos + Vector3(0, 0.25, 0))
		for roller_i in range(5):
			_cyl(parent, 0.10, 0.94, Color(0.42, 0.46, 0.50), belt_pos + Vector3(-1.55 + float(roller_i) * 0.78, -0.12, 0), Vector3(90, 0, 0))
		_box(parent, Vector3(0.08, 0.78, 1.35), Color(0.72, 0.76, 0.79), belt_pos + Vector3(-2.05, 0.15, 0))
		_box(parent, Vector3(0.08, 0.78, 1.35), Color(0.72, 0.76, 0.79), belt_pos + Vector3(2.05, 0.15, 0))

	# Небольшая кофейная зона у края зала ожидания: стойка, витрина и автоматы.
	# Все элементы статические и используют уже имеющиеся примитивы — без новых draw-heavy систем.
	var cafe_x := tx0 + 8.0
	var cafe_z := z_front + 20.0
	_box(parent, Vector3(7.2, 1.35, 2.0), Color(0.20, 0.25, 0.29), Vector3(cafe_x, 0.85, cafe_z))
	_box(parent, Vector3(7.35, 0.16, 2.12), Color(0.48, 0.31, 0.19), Vector3(cafe_x, 1.58, cafe_z))
	_box(parent, Vector3(2.6, 1.5, 0.12), Color(0.10, 0.16, 0.20), Vector3(cafe_x, 2.75, cafe_z - 0.96))
	_box(parent, Vector3(2.25, 0.95, 0.08), Color(0.035, 0.075, 0.09), Vector3(cafe_x, 2.76, cafe_z - 0.88))
	var cafe_sign := Label3D.new()
	cafe_sign.text = "AIRPORT CAFE"
	cafe_sign.font_size = 34
	cafe_sign.pixel_size = 0.018
	cafe_sign.modulate = Color(1.0, 0.78, 0.42)
	cafe_sign.outline_size = 4
	cafe_sign.position = Vector3(cafe_x, 3.75, cafe_z - 1.08)
	parent.add_child(cafe_sign)
	# Кофемашина, витрина с выпечкой и три небольших посадочных места.
	_box(parent, Vector3(0.9, 0.9, 0.75), Color(0.18, 0.22, 0.25), Vector3(cafe_x - 2.2, 2.05, cafe_z))
	_box(parent, Vector3(1.25, 0.55, 0.9), Color(0.72, 0.76, 0.78), Vector3(cafe_x + 2.0, 2.0, cafe_z))
	_box(parent, Vector3(1.15, 0.08, 0.82), Color(0.72, 0.48, 0.22), Vector3(cafe_x + 2.0, 2.32, cafe_z))
	for stool_i in range(3):
		var stool_x := cafe_x - 2.2 + float(stool_i) * 2.2
		_cyl(parent, 0.34, 0.18, Color(0.16, 0.20, 0.24), Vector3(stool_x, 0.95, cafe_z + 3.0))
		_cyl(parent, 0.08, 0.82, Color(0.42, 0.46, 0.49), Vector3(stool_x, 0.48, cafe_z + 3.0))
	# Два автомата с подсвеченными экранами на противоположном краю зоны.
	for vending_i in range(2):
		var vx := tx0 + tlen - 7.0 - float(vending_i) * 2.4
		var vending := _box(parent, Vector3(1.7, 2.8, 1.0), Color(0.22, 0.27, 0.31), Vector3(vx, 1.45, cafe_z))
		var screen := _box(parent, Vector3(1.25, 1.45, 0.08), Color(0.025, 0.10, 0.13), Vector3(vx, 1.72, cafe_z - 0.55))
		var screen_mat := StandardMaterial3D.new()
		screen_mat.albedo_color = Color(0.025, 0.10, 0.13)
		screen_mat.emission_enabled = true
		screen_mat.emission = Color(0.04, 0.28, 0.34)
		screen_mat.emission_energy_multiplier = 0.65
		screen.material_override = screen_mat
		_box(parent, Vector3(1.1, 0.08, 0.12), Color(0.72, 0.78, 0.80), Vector3(vx, 0.62, cafe_z - 0.62))

	# Две компактные линии досмотра после регистрации: рамки металлодетекторов и рентген багажа.
	var security_count := mini(2, maxi(1, int(tlen / 150.0)))
	for si in range(security_count):
		var sx := x_center + (float(si) - float(security_count - 1) * 0.5) * 15.0
		var sz := z_front + 39.0
		var frame_mat := Color(0.20, 0.29, 0.36)
		_box(parent, Vector3(0.18, 2.25, 0.18), frame_mat, Vector3(sx - 0.72, 1.15, sz))
		_box(parent, Vector3(0.18, 2.25, 0.18), frame_mat, Vector3(sx + 0.72, 1.15, sz))
		_box(parent, Vector3(1.62, 0.18, 0.18), Color(0.28, 0.39, 0.47), Vector3(sx, 2.27, sz))
		# Рентгеновский тоннель и короткая роликовая подача лотков.
		var scanner_pos := Vector3(sx + 2.45, 0.78, sz)
		_box(parent, Vector3(2.7, 1.45, 1.9), Color(0.34, 0.39, 0.43), scanner_pos)
		_box(parent, Vector3(1.45, 1.0, 1.45), Color(0.035, 0.055, 0.07), scanner_pos + Vector3(-0.02, 0.08, 0))
		_box(parent, Vector3(3.6, 0.12, 0.82), Color(0.10, 0.14, 0.17), scanner_pos + Vector3(0, -0.78, 0))
		for tray_i in range(3):
			_box(parent, Vector3(0.72, 0.08, 0.52), Color(0.12, 0.20, 0.25), Vector3(sx - 2.1 + float(tray_i) * 0.82, 0.42, sz + 1.65))
		var security_label := Label3D.new()
		security_label.text = "SECURITY %02d" % (si + 1)
		security_label.font_size = 26
		security_label.pixel_size = 0.016
		security_label.modulate = Color(0.82, 0.94, 1.0)
		security_label.outline_size = 4
		security_label.position = Vector3(sx, 2.85, sz - 0.12)
		parent.add_child(security_label)

	# Два пункта сканирования посадочных талонов перед выходом на телетрап.
	# Они находятся между регистрацией и досмотром, не перекрывая центральный проход.
	for gi in range(2):
		var gate_x := tx0 + tlen * (0.18 if gi == 0 else 0.82)
		var gate_z := z_front + 31.0
		_box(parent, Vector3(6.2, 0.08, 7.0), Color(0.24, 0.28, 0.31), Vector3(gate_x, 0.16, gate_z))
		for side in [-1.0, 1.0]:
			_box(parent, Vector3(0.20, 1.42, 0.20), Color(0.48, 0.53, 0.58), Vector3(gate_x + side * 2.25, 0.78, gate_z + 0.3))
			_box(parent, Vector3(0.12, 0.12, 3.4), Color(0.12, 0.24, 0.32), Vector3(gate_x + side * 2.25, 0.95, gate_z + 2.05))
		var reader := _box(parent, Vector3(0.72, 1.35, 0.78), Color(0.18, 0.23, 0.28), Vector3(gate_x, 0.82, gate_z - 0.25))
		var reader_screen := _box(parent, Vector3(0.48, 0.42, 0.08), Color(0.02, 0.08, 0.11), Vector3(gate_x, 1.18, gate_z - 0.66))
		var reader_glow := StandardMaterial3D.new()
		reader_glow.albedo_color = Color(0.02, 0.12, 0.10)
		reader_glow.emission_enabled = true
		reader_glow.emission = Color(0.12, 0.95, 0.48)
		reader_glow.emission_energy_multiplier = 0.75
		reader_screen.material_override = reader_glow
		var boarding_label := Label3D.new()
		boarding_label.text = "GATE %s  •  BOARDING" % ("A01" if gi == 0 else "A02")
		boarding_label.font_size = 26
		boarding_label.pixel_size = 0.016
		boarding_label.modulate = Color(0.88, 0.97, 1.0)
		boarding_label.outline_size = 4
		boarding_label.position = Vector3(gate_x, 3.1, gate_z - 2.8)
		parent.add_child(boarding_label)

	# Зона выдачи багажа с движущимися чемоданами — отдельный визуальный контур прилёта.
	var claim_center := Vector3(x_center, 0.0, z_front + 58.0)
	_box(parent, Vector3(23.0, 0.62, 6.4), Color(0.20, 0.24, 0.28), claim_center + Vector3(0, 0.55, 0))
	_box(parent, Vector3(22.2, 0.10, 5.6), Color(0.045, 0.065, 0.075), claim_center + Vector3(0, 0.91, 0))
	_box(parent, Vector3(18.8, 0.10, 0.16), Color(0.48, 0.52, 0.56), claim_center + Vector3(0, 1.02, -2.72))
	_box(parent, Vector3(18.8, 0.10, 0.16), Color(0.48, 0.52, 0.56), claim_center + Vector3(0, 1.02, 2.72))
	_box(parent, Vector3(0.16, 0.10, 5.3), Color(0.48, 0.52, 0.56), claim_center + Vector3(-9.4, 1.02, 0))
	_box(parent, Vector3(0.16, 0.10, 5.3), Color(0.48, 0.52, 0.56), claim_center + Vector3(9.4, 1.02, 0))
	var claim_label := Label3D.new()
	claim_label.text = "BAGGAGE CLAIM  •  BELT 01"
	claim_label.font_size = 30
	claim_label.pixel_size = 0.018
	claim_label.modulate = Color(0.82, 0.94, 1.0)
	claim_label.outline_size = 4
	claim_label.position = claim_center + Vector3(0, 3.2, 3.8)
	parent.add_child(claim_label)
	var claim_items: Array = []
	var claim_colors := [Color(0.12, 0.24, 0.58), Color(0.55, 0.16, 0.12), Color(0.18, 0.42, 0.30), Color(0.72, 0.48, 0.12), Color(0.28, 0.29, 0.34), Color(0.42, 0.20, 0.48), Color(0.12, 0.43, 0.48), Color(0.62, 0.62, 0.58)]
	for bag_i in range(8):
		var claim_bag := Node3D.new()
		claim_bag.name = "ClaimBag_%02d" % bag_i
		parent.add_child(claim_bag)
		var case_mesh := BoxMesh.new()
		case_mesh.size = Vector3(0.95, 0.52, 0.68)
		var case_instance := MeshInstance3D.new()
		case_instance.mesh = case_mesh
		var case_material := StandardMaterial3D.new()
		case_material.albedo_color = claim_colors[bag_i % claim_colors.size()]
		case_material.roughness = 0.82
		case_instance.material_override = case_material
		claim_bag.add_child(case_instance)
		var handle := _box(claim_bag, Vector3(0.34, 0.07, 0.08), Color(0.16, 0.17, 0.19), Vector3(0, 0.29, 0))
		handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		claim_items.append(claim_bag)
	terminal_baggage_groups.append({"items": claim_items, "center": claim_center, "half_x": 9.0, "half_z": 2.0, "phase": float(terminal_baggage_groups.size()) * 0.23})

	# Экран табло с меняющимися рейсами. Текст обновляется редко, не каждый кадр.
	var board_pos := Vector3(x_center, 10.0, z_front + 3.0)
	var board := _box(parent, Vector3(minf(tlen * 0.42, 46.0), 5.2, 0.42), Color(0.015, 0.035, 0.055), board_pos)
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color(0.01, 0.025, 0.045)
	screen_mat.emission_enabled = true
	screen_mat.emission = Color(0.04, 0.12, 0.18)
	screen_mat.emission_energy_multiplier = 0.8
	board.material_override = screen_mat
	var board_label := Label3D.new()
	board_label.name = "LiveFlightBoard"
	board_label.text = "FLIGHT     DESTINATION       GATE     STATUS\nLH 204  FRANKFURT          A04      BOARDING\nSK 612  COPENHAGEN         B12      ON TIME\nAF 118  PARIS               C03      ON TIME\nTK 407  ISTANBUL            A08      DELAYED"
	board_label.font_size = 24
	board_label.pixel_size = 0.012
	board_label.modulate = Color(0.64, 0.91, 1.0)
	board_label.outline_size = 2
	board_label.outline_modulate = Color(0.0, 0.02, 0.04)
	board_label.position = board_pos + Vector3(0, -0.10, -0.23)
	board_label.set_meta("airport_id", id)
	# Label3D faces -Z by default, toward the apron through the glass facade.
	parent.add_child(board_label)
	terminal_board_labels.append(board_label)

func _process(delta: float) -> void:
	# Мигающие маячки спецтехники используют общий материал, без обновления каждого объекта.
	if _service_beacon_material != null:
		_service_beacon_clock += maxf(delta, 0.0)
		if _service_beacon_clock >= 0.24:
			_service_beacon_clock = 0.0
			_service_beacon_on = not _service_beacon_on
			_service_beacon_material.albedo_color = Color(1.0, 0.58, 0.12) if _service_beacon_on else Color(0.22, 0.13, 0.045)
			_service_beacon_material.emission_energy_multiplier = 2.3 if _service_beacon_on else 0.08
	# Проблесковый огонь башни обновляется редко, а не каждый кадр.
	_tower_beacon_clock += maxf(delta, 0.0)
	if _tower_beacon_clock >= 0.28:
		_tower_beacon_clock = 0.0
		_tower_beacon_on = not _tower_beacon_on
		for beacon in get_tree().get_nodes_in_group("airport_tower_beacons"):
			(beacon as Node3D).visible = light_k > 0.5 and _tower_beacon_on
	# Пассажиры неспешно перемещаются по терминалу. Обновление ограничено ~8 Гц.
	terminal_people_clock += maxf(delta, 0.0)
	if terminal_people_clock >= 0.12:
		terminal_people_clock = 0.0
		var walk_time := float(Time.get_ticks_msec()) * 0.001
		for group in terminal_people_groups:
			var body_mm: MultiMesh = group["body"]
			var head_mm: MultiMesh = group["head"]
			var origins: Array = group["origins"]
			for pi in range(origins.size()):
				var base: Transform3D = origins[pi]
				var angle := walk_time * 0.38 + float(pi) * 1.31 + float(group["phase"])
				var bob := absf(sin(angle * 2.0)) * 0.045
				var offset := Vector3(sin(angle) * 3.0, bob, cos(angle) * 1.35)
				var yaw := atan2(-sin(angle) * 3.0, cos(angle) * 1.35)
				var basis := Basis(Vector3.UP, yaw)
				body_mm.set_instance_transform(pi, Transform3D(basis, base.origin + offset))
				head_mm.set_instance_transform(pi, Transform3D(basis, base.origin + offset + Vector3(0, 0.95, 0)))
		# Багаж движется по замкнутому контуру ленты выдачи в зале прилёта.
		for group in terminal_baggage_groups:
			var items: Array = group["items"]
			var center: Vector3 = group["center"]
			var half_x := float(group["half_x"])
			var half_z := float(group["half_z"])
			for bi in range(items.size()):
				var bag: Node3D = items[bi]
				var u := fposmod(walk_time * 0.035 + float(bi) / float(maxi(items.size(), 1)) + float(group["phase"]), 1.0)
				var edge := u * 4.0
				var local_pos := Vector3.ZERO
				var yaw := 0.0
				if edge < 1.0:
					local_pos = Vector3(lerpf(-half_x, half_x, edge), 1.18, -half_z)
				elif edge < 2.0:
					local_pos = Vector3(half_x, 1.18, lerpf(-half_z, half_z, edge - 1.0))
					yaw = PI * 0.5
				elif edge < 3.0:
					local_pos = Vector3(lerpf(half_x, -half_x, edge - 2.0), 1.18, half_z)
					yaw = PI
				else:
					local_pos = Vector3(-half_x, 1.18, lerpf(half_z, -half_z, edge - 3.0))
					yaw = -PI * 0.5
				bag.position = center + local_pos
				bag.rotation.y = yaw
		for group in terminal_queue_groups:
			var body_mm: MultiMesh = group["body"]
			var head_mm: MultiMesh = group["head"]
			var origins: Array = group["origins"]
			for qi in range(origins.size()):
				var base: Transform3D = origins[qi]
				var bob := absf(sin(walk_time * 1.7 + float(qi) * 0.8 + float(group["phase"]))) * 0.025
				body_mm.set_instance_transform(qi, Transform3D(base.basis, base.origin + Vector3(0, bob, 0)))
				head_mm.set_instance_transform(qi, Transform3D(base.basis, base.origin + Vector3(0, bob + 0.95, 0)))
	if terminal_board_labels.is_empty(): return
	terminal_board_clock += maxf(delta, 0.0)
	if terminal_board_clock < 18.0: return
	terminal_board_clock = 0.0
	terminal_board_cycle += 1
	var destinations := ["FRANKFURT", "COPENHAGEN", "PARIS", "ISTANBUL", "LONDON", "VIENNA", "MADRID", "ROME"]
	var codes := ["LH", "SK", "AF", "TK", "BA", "OS", "IB", "AZ"]
	var status_names := {
		"parked": "AT GATE", "pushback": "PUSHBACK", "taxi_out": "TAXI OUT",
		"line_up": "LINE UP", "takeoff": "DEPARTING", "departure_circuit": "AIRBORNE",
		"final_approach": "APPROACH", "landing_roll": "LANDING",
		"runway_exit": "TAXI IN", "taxi_in": "TAXI IN"
	}
	for board in terminal_board_labels:
		if not is_instance_valid(board): continue
		var airport_id := str(board.get_meta("airport_id", ""))
		var rows := PackedStringArray(["FLIGHT     DESTINATION       GATE     STATUS"])
		var row := 0
		for op in airport_ops:
			if str(op.get("airport_id", "")) != airport_id: continue
			if row >= 4: break
			var phase := str(op.get("bot_state", "parked"))
			var pick := posmod(abs(hash(airport_id)) + row * 2 + terminal_board_cycle, destinations.size())
			var flight_no := 110 + posmod(abs(hash(airport_id)) + row * 37, 870)
			var gate := char(65 + posmod(row + abs(hash(airport_id)), 4)) + "%02d" % (1 + posmod(row * 3 + abs(hash(airport_id)), 24))
			var status := str(status_names.get(phase, "SCHEDULED"))
			rows.append("%s %03d  %-17s %-5s  %s" % [codes[pick], flight_no, destinations[pick], gate, status])
			row += 1
		while row < 4:
			var pick := posmod(terminal_board_cycle * 3 + row * 2 + abs(hash(airport_id)), destinations.size())
			var flight_no := 110 + posmod(terminal_board_cycle * 7 + row * 31 + abs(hash(airport_id)), 870)
			var gate := char(65 + posmod(row + terminal_board_cycle, 4)) + "%02d" % (1 + posmod(terminal_board_cycle + row * 3, 24))
			rows.append("%s %03d  %-17s %-5s  SCHEDULED" % [codes[pick], flight_no, destinations[pick], gate])
			row += 1
		board.text = "\n".join(rows)

# Небольшие объекты аэропорта собраны в MultiMesh: меньше draw calls на Android.
# Это только декорации перрона/терминала — маршруты и физика самолётов не меняются.
# Разметка отдельных стоянок наземных служб; все полосы собираются в один MultiMesh.
func _append_service_bay_markings(transforms: Array[Transform3D], colors: Array[Color], center: Vector3, half_width: float, half_length: float, color: Color) -> void:
	var y := 0.405
	var line_height := 0.035
	var line_thickness := 0.16
	transforms.append(Transform3D(Basis.from_scale(Vector3(half_width * 2.0, line_height, line_thickness)), center + Vector3(0, y, -half_length)))
	colors.append(color)
	transforms.append(Transform3D(Basis.from_scale(Vector3(half_width * 2.0, line_height, line_thickness)), center + Vector3(0, y, half_length)))
	colors.append(color)
	transforms.append(Transform3D(Basis.from_scale(Vector3(line_thickness, line_height, half_length * 2.0)), center + Vector3(-half_width, y, 0)))
	colors.append(color)
	transforms.append(Transform3D(Basis.from_scale(Vector3(line_thickness, line_height, half_length * 2.0)), center + Vector3(half_width, y, 0)))
	colors.append(color)

func _apron_micro_detail(parent: Node3D, len: float, tx0: float, tlen: float, dz: float) -> void:
	if tlen < 40.0: return
	var cones := MultiMesh.new()
	cones.transform_format = MultiMesh.TRANSFORM_3D
	cones.use_colors = true
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.045
	cone_mesh.bottom_radius = 0.24
	cone_mesh.height = 0.62
	cone_mesh.radial_segments = 8
	cone_mesh.rings = 1
	cones.mesh = cone_mesh
	var chocks := MultiMesh.new()
	chocks.transform_format = MultiMesh.TRANSFORM_3D
	chocks.use_colors = true
	var chock_mesh := BoxMesh.new()
	chock_mesh.size = Vector3(0.52, 0.16, 0.22)
	chocks.mesh = chock_mesh
	var cases := MultiMesh.new()
	cases.transform_format = MultiMesh.TRANSFORM_3D
	cases.use_colors = true
	var case_mesh := BoxMesh.new()
	case_mesh.size = Vector3(0.52, 0.68, 0.30)
	cases.mesh = case_mesh
	var cone_transforms: Array[Transform3D] = []
	var cone_colors: Array[Color] = []
	var chock_transforms: Array[Transform3D] = []
	var case_transforms: Array[Transform3D] = []
	var case_colors: Array[Color] = []
	var service_bay_transforms: Array[Transform3D] = []
	var service_bay_colors: Array[Color] = []
	var gate_count := int(clampf(tlen / 62.0, 2.0, 8.0))
	var gate_label_index := 0
	for i in range(gate_count):
		var gx := tx0 + 40.0 + float(i) * 62.0
		if absf(gx - len * 0.45) < 50.0: continue
		gate_label_index += 1
		# Цветные контуры отдельных мест для топливозаправщика, кейтеринга и багажа.
		var service_z := 255.0 + dz
		_append_service_bay_markings(service_bay_transforms, service_bay_colors, Vector3(gx + 22.0, 0.0, service_z), 4.8, 7.8, Color(0.98, 0.74, 0.12))
		_append_service_bay_markings(service_bay_transforms, service_bay_colors, Vector3(gx - 22.0, 0.0, service_z + 3.0), 4.0, 6.4, Color(0.86, 0.91, 0.94))
		_append_service_bay_markings(service_bay_transforms, service_bay_colors, Vector3(gx + 25.0, 0.0, service_z + 13.0), 3.4, 5.6, Color(0.28, 0.72, 0.88))
		if i % 2 == 0:
			_append_service_bay_markings(service_bay_transforms, service_bay_colors, Vector3(gx - 27.0, 0.0, service_z + 18.0), 5.2, 8.0, Color(0.28, 0.78, 0.48))
		# Подсвеченный номер выхода размещён на фасаде над соответствующей стоянкой.
		var gate_panel := MeshInstance3D.new()
		var gate_panel_mesh := BoxMesh.new()
		gate_panel_mesh.size = Vector3(8.0, 2.0, 0.22)
		gate_panel.mesh = gate_panel_mesh
		gate_panel.position = Vector3(gx, 13.5, 281.8 + dz - 0.42)
		var gate_panel_mat := StandardMaterial3D.new()
		gate_panel_mat.albedo_color = Color(0.025, 0.075, 0.11)
		gate_panel_mat.emission_enabled = true
		gate_panel_mat.emission = Color(0.025, 0.14, 0.20)
		gate_panel_mat.emission_energy_multiplier = 0.55
		gate_panel_mat.roughness = 0.72
		gate_panel.material_override = gate_panel_mat
		gate_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(gate_panel)
		var gate_label := Label3D.new()
		gate_label.text = "GATE %02d" % gate_label_index
		gate_label.font_size = 38
		gate_label.pixel_size = 0.016
		gate_label.modulate = Color(0.82, 0.96, 1.0)
		gate_label.outline_size = 4
		gate_label.outline_modulate = Color(0.01, 0.025, 0.04)
		gate_label.position = Vector3(gx, 13.25, 281.8 + dz - 0.56)
		parent.add_child(gate_label)
		# Пара конусов и колодки у внешней стороны стоянки.
		for side in [-1.0, 1.0]:
			var cp := Vector3(gx + side * 13.0, 0.34, 232.0 + dz + 31.0)
			cone_transforms.append(Transform3D(Basis(Vector3.UP, side * 0.12), cp))
			cone_colors.append(Color(1.0, 0.34, 0.045))
		var wp := Vector3(gx - 3.2, 0.11, 232.0 + dz - 13.0)
		chock_transforms.append(Transform3D(Basis(Vector3.UP, 0.0), wp))
		# Декоративные чемоданы возле зоны посадки, не на траектории техники.
		var luggage_colors := [Color(0.12, 0.28, 0.62), Color(0.68, 0.16, 0.12), Color(0.18, 0.42, 0.30)]
		for j in range(2):
			var lp := Vector3(gx + 7.0 + float(j) * 0.72, 0.36, 232.0 + dz + 61.0 + float(i % 2) * 1.1)
			case_transforms.append(Transform3D(Basis(Vector3.UP, float(j) * 0.18), lp))
			case_colors.append(luggage_colors[(i + j) % luggage_colors.size()])
	cones.instance_count = cone_transforms.size()
	for i in range(cone_transforms.size()):
		cones.set_instance_transform(i, cone_transforms[i])
		cones.set_instance_color(i, cone_colors[i])
	chocks.instance_count = chock_transforms.size()
	for i in range(chock_transforms.size()): chocks.set_instance_transform(i, chock_transforms[i])
	cases.instance_count = case_transforms.size()
	for i in range(case_transforms.size()):
		cases.set_instance_transform(i, case_transforms[i])
		cases.set_instance_color(i, case_colors[i])
	var cone_mat := StandardMaterial3D.new()
	cone_mat.vertex_color_use_as_albedo = true
	cone_mat.roughness = 0.82
	var chock_mat := StandardMaterial3D.new()
	chock_mat.albedo_color = Color(0.95, 0.72, 0.12)
	chock_mat.roughness = 0.9
	var case_mat := StandardMaterial3D.new()
	case_mat.vertex_color_use_as_albedo = true
	case_mat.roughness = 0.78
	for data in [[cones, cone_mat], [chocks, chock_mat], [cases, case_mat]]:
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = data[0]
		instance.material_override = data[1]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.add_to_group("det")
		parent.add_child(instance)
	# Разметка сервисных парковок: один MultiMesh вместо отдельных мешей для каждой линии.
	if not service_bay_transforms.is_empty():
		var service_bays := MultiMesh.new()
		service_bays.transform_format = MultiMesh.TRANSFORM_3D
		service_bays.use_colors = true
		var service_line_mesh := BoxMesh.new()
		service_line_mesh.size = Vector3.ONE
		service_bays.mesh = service_line_mesh
		service_bays.instance_count = service_bay_transforms.size()
		for i in range(service_bay_transforms.size()):
			service_bays.set_instance_transform(i, service_bay_transforms[i])
			service_bays.set_instance_color(i, service_bay_colors[i])
		var service_bay_instance := MultiMeshInstance3D.new()
		service_bay_instance.multimesh = service_bays
		var service_bay_mat := StandardMaterial3D.new()
		service_bay_mat.vertex_color_use_as_albedo = true
		service_bay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		service_bay_mat.roughness = 0.9
		service_bay_instance.material_override = service_bay_mat
		service_bay_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		service_bay_instance.add_to_group("det")
		parent.add_child(service_bay_instance)
	# Низкие скамьи и стойки очереди у фасада терминала.
	var benches := MultiMesh.new()
	benches.transform_format = MultiMesh.TRANSFORM_3D
	benches.mesh = BoxMesh.new()
	(benches.mesh as BoxMesh).size = Vector3(3.2, 0.18, 0.72)
	var queue_posts := MultiMesh.new()
	queue_posts.transform_format = MultiMesh.TRANSFORM_3D
	queue_posts.mesh = CylinderMesh.new()
	(queue_posts.mesh as CylinderMesh).top_radius = 0.07
	(queue_posts.mesh as CylinderMesh).bottom_radius = 0.09
	(queue_posts.mesh as CylinderMesh).height = 0.95
	(queue_posts.mesh as CylinderMesh).radial_segments = 7
	var bench_xforms: Array[Transform3D] = []
	var post_xforms: Array[Transform3D] = []
	var frontage_z := 350.0 + dz
	for i in range(4):
		var bx := tx0 + 24.0 + float(i) * maxf(18.0, tlen / 5.0)
		bench_xforms.append(Transform3D(Basis(), Vector3(bx, 0.52, frontage_z)))
		for j in range(3):
			post_xforms.append(Transform3D(Basis(), Vector3(bx + float(j) * 1.4 - 1.4, 0.48, frontage_z + 2.0)))
	benches.instance_count = bench_xforms.size()
	for i in range(bench_xforms.size()): benches.set_instance_transform(i, bench_xforms[i])
	queue_posts.instance_count = post_xforms.size()
	for i in range(post_xforms.size()): queue_posts.set_instance_transform(i, post_xforms[i])
	var bench_instance := MultiMeshInstance3D.new()
	bench_instance.multimesh = benches
	var bench_mat := StandardMaterial3D.new()
	bench_mat.albedo_color = Color(0.20, 0.24, 0.29)
	bench_mat.roughness = 0.82
	bench_instance.material_override = bench_mat
	bench_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bench_instance)
	var posts_instance := MultiMeshInstance3D.new()
	posts_instance.multimesh = queue_posts
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.72, 0.75, 0.78)
	posts_instance.material_override = post_mat
	posts_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(posts_instance)
	# Урны и защитные столбики у пассажирской зоны. Два MultiMesh вместо десятков узлов.
	var bins := MultiMesh.new()
	bins.transform_format = MultiMesh.TRANSFORM_3D
	var bin_mesh := BoxMesh.new()
	bin_mesh.size = Vector3(0.72, 1.05, 0.72)
	bins.mesh = bin_mesh
	var bollards := MultiMesh.new()
	bollards.transform_format = MultiMesh.TRANSFORM_3D
	var bollard_mesh := CylinderMesh.new()
	bollard_mesh.top_radius = 0.14
	bollard_mesh.bottom_radius = 0.17
	bollard_mesh.height = 1.15
	bollard_mesh.radial_segments = 8
	bollards.mesh = bollard_mesh
	var bin_xforms: Array[Transform3D] = []
	var bollard_xforms: Array[Transform3D] = []
	for i in range(4):
		var bx := tx0 + 30.0 + float(i) * maxf(24.0, tlen / 4.5)
		bin_xforms.append(Transform3D(Basis(), Vector3(bx, 0.55, frontage_z + 4.0)))
	for i in range(12):
		var side := -1.0 if i < 6 else 1.0
		var j := i if i < 6 else i - 6
		var px := tx0 + 18.0 + float(j) * maxf(16.0, (tlen - 36.0) / 5.0)
		bollard_xforms.append(Transform3D(Basis(), Vector3(px, 0.58, frontage_z + side * 7.0)))
	bins.instance_count = bin_xforms.size()
	for i in range(bin_xforms.size()): bins.set_instance_transform(i, bin_xforms[i])
	bollards.instance_count = bollard_xforms.size()
	for i in range(bollard_xforms.size()): bollards.set_instance_transform(i, bollard_xforms[i])
	var bin_instance := MultiMeshInstance3D.new()
	bin_instance.multimesh = bins
	var bin_mat := StandardMaterial3D.new()
	bin_mat.albedo_color = Color(0.16, 0.25, 0.29)
	bin_mat.roughness = 0.88
	bin_instance.material_override = bin_mat
	bin_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bin_instance)
	var bollard_instance := MultiMeshInstance3D.new()
	bollard_instance.multimesh = bollards
	var bollard_mat := StandardMaterial3D.new()
	bollard_mat.albedo_color = Color(0.92, 0.66, 0.10)
	bollard_mat.roughness = 0.76
	bollard_instance.material_override = bollard_mat
	bollard_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bollard_instance)

# настоящие деревья (модель small_pine) вокруг привокзальной площади: MultiMesh, видны только вблизи
func _pines(n: Node3D, pts: Array) -> void:
	var ps = load("res://assets/props/small_pine.glb")
	if ps == null or pts.is_empty(): return
	var inst: Node3D = (ps as PackedScene).instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := Transform3D.IDENTITY; var nd: Node = m
		while nd != null and nd != inst: xf = (nd as Node3D).transform * xf; nd = nd.get_parent()
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		var msh: Mesh = m.mesh.duplicate()
		for si in range(msh.get_surface_count()):
			var sm := msh.surface_get_material(si)
			if sm is StandardMaterial3D and (sm as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				var m2: StandardMaterial3D = (sm as StandardMaterial3D).duplicate()
				m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m2.alpha_scissor_threshold = 0.45; m2.cull_mode = BaseMaterial3D.CULL_DISABLED
				msh.surface_set_material(si, m2)
		mm.mesh = msh; mm.instance_count = pts.size()
		for i in range(pts.size()):
			var q: Vector3 = pts[i]; var sc := 0.95 + fposmod(q.x * 0.37, 0.7)
			var b := Basis(Vector3.UP, fposmod(q.x * 1.7, TAU)).scaled(Vector3(sc, sc, sc))
			mm.set_instance_transform(i, Transform3D(b, q) * xf)
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 1100.0; n.add_child(mmi)
	inst.queue_free()

# готовые здания из набора airport_kit (из модели международного аэропорта): башня, ангар, пожарная часть, склад
var _kit_root: Node3D
func _kit_part(n: Node3D, nm: String, pos: Vector3, sc: float, yaw := 0.0) -> bool:
	if _kit_root == null:
		var ps = load("res://assets/props/airport_kit.scn")
		if ps == null: return false
		_kit_root = (ps as PackedScene).instantiate()
	var src: Node3D = _kit_root.get_node_or_null(nm)
	if src == null: return false
	var d: Node3D = src.duplicate()
	d.position = pos; d.scale = Vector3(sc, sc, sc); d.rotation.y = yaw
	n.add_child(d); return true

# много коробок одним мешем: [позиция, размер] — дешевле, чем отдельные узлы
func _merged(par: Node3D, list: Array, col: Color, alpha := 1.0, emit := 0.0) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm := BoxMesh.new(); bm.size = Vector3.ONE
	for e in list:
		var sz: Vector3 = e[1]
		st.append_from(bm, 0, Transform3D(Basis.from_scale(sz), e[0] as Vector3))
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	if emit > 0.0:
		var sm := StandardMaterial3D.new(); sm.albedo_color = col; sm.emission_enabled = true; sm.emission = col; sm.emission_energy_multiplier = emit; sm.roughness = 0.4
		mi.material_override = sm
	else:
		mi.material_override = _m(col, alpha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if alpha < 1.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	par.add_child(mi); return mi

# современный стеклянный терминал: два этажа остекления со стойками, козырёк над перроном, оборудование на крыше
func _terminal_lin(n: Node3D, col: Color, tx0: float, tlen: float, dz: float) -> void:
	var zc := 300.0 + dz; var xc := tx0 + tlen * 0.5
	var H := 17.0
	_box(n, Vector3(tlen, H, 36), col, Vector3(xc, H * 0.5, zc))
	# остекление: два пояса вдоль перрона
	var gm := _m(Color(0.16, 0.30, 0.45)); 
	var gl := StandardMaterial3D.new(); gl.albedo_color = Color(0.2, 0.36, 0.52); gl.metallic = 0.5; gl.roughness = 0.12; gl.emission_enabled = true; gl.emission = Color(0.5, 0.72, 0.92); gl.emission_energy_multiplier = 0.3
	var zf := zc - 18.2
	for fl in range(2):
		var g := _box(n, Vector3(tlen - 6, 5.6, 0.4), Color.WHITE, Vector3(xc, 3.4 + fl * 6.6, zf)); g.material_override = gl
		_box(n, Vector3(tlen, 0.9, 38.0), col.darkened(0.25), Vector3(xc, 6.6 + fl * 6.6 - 0.3, zc))   # перекрытие
	# стойки фасада
	var posts: Array = []
	var px := tx0 + 3.0
	while px < tx0 + tlen - 2.0:
		posts.append([Vector3(px, H * 0.5 - 0.4, zf - 0.15), Vector3(0.55, H - 1.0, 0.7)]); px += 7.0
	_merged(n, posts, Color(0.22, 0.24, 0.28))
	# козырёк над перроном
	_box(n, Vector3(tlen + 6, 0.7, 8.0), Color(0.88, 0.9, 0.93), Vector3(xc, 9.9, zf - 3.6))
	# Soft canopy downlights make the terminal frontage readable at night.
	# Four shadowless local lights keep the cost predictable on Android.
	for li in range(4):
		var canopy_light := OmniLight3D.new()
		canopy_light.name = "TerminalCanopyLight_%d" % li
		canopy_light.light_color = Color(0.78, 0.86, 1.0)
		canopy_light.light_energy = 0.7
		canopy_light.omni_range = 26.0
		canopy_light.shadow_enabled = false
		canopy_light.position = Vector3(tx0 + tlen * (0.15 + float(li) * 0.23), 9.2, zf - 5.0)
		canopy_light.visible = light_k > 0.5 and quality >= 2
		canopy_light.add_to_group("airport_apron_lights")
		n.add_child(canopy_light)
	var sup: Array = []
	px = tx0 + 14.0
	while px < tx0 + tlen - 4.0:
		sup.append([Vector3(px, 5.0, zf - 7.0), Vector3(0.5, 10.0, 0.5)]); px += 28.0
	_merged(n, sup, Color(0.7, 0.72, 0.76))
	# крыша: плита с выносом, вентиляция, световая полоса
	_box(n, Vector3(tlen + 5, 1.3, 40), Color(0.32, 0.35, 0.4), Vector3(xc, H + 0.6, zc))
	var hv: Array = []
	px = tx0 + 20.0
	var rr := RandomNumberGenerator.new(); rr.seed = int(tlen)
	while px < tx0 + tlen - 20.0:
		hv.append([Vector3(px, H + 2.3, zc + rr.randf_range(-8.0, 8.0)), Vector3(rr.randf_range(5.0, 9.0), 2.2, rr.randf_range(4.0, 7.0))]); px += rr.randf_range(34.0, 60.0)
	_merged(n, hv, Color(0.62, 0.64, 0.68))
	# вход со стороны города: стеклянный портал и подъездная дорога
	_box(n, Vector3(tlen * 0.25, 8.0, 3.0), Color(0.88, 0.9, 0.93), Vector3(xc, 7.5, zc + 24.0))
	var pe := _box(n, Vector3(tlen * 0.25 - 4.0, 5.0, 0.3), Color.WHITE, Vector3(xc, 3.0, zc + 18.4)); pe.material_override = gl
	_box(n, Vector3(tlen * 0.25, 0.4, 14.0), Color(0.45, 0.46, 0.48), Vector3(xc, 0.2, zc + 25.0))

# вокруг терминала: подъездная дорога, парковка с машинами, забор по периметру, топливные баки, ангары побольше
func _airport_surround(n: Node3D, len: float, tx0: float, tlen: float, dz: float) -> void:
	var zc := 300.0 + dz
	var rr := RandomNumberGenerator.new(); rr.seed = int(len * 3.0)
	# Двухполосная подъездная дорога: покрытие, кромки, прерывистая осевая.
	var road_x0 := tx0 - 60.0
	var road_x1 := tx0 + tlen + 60.0
	var road_z := zc + 40.0
	_box(n, Vector3(tlen + 120.0, 0.3, 12.0), Color(0.2, 0.21, 0.23), Vector3(tx0 + tlen * 0.5, 0.2, road_z))
	for side in [-1.0, 1.0]:
		_box(n, Vector3(tlen + 112.0, 0.035, 0.16), Color(0.88, 0.89, 0.86), Vector3(tx0 + tlen * 0.5, 0.38, road_z + side * 4.9))
	var lane_x := road_x0 + 10.0
	while lane_x < road_x1 - 8.0:
		_box(n, Vector3(5.0, 0.035, 0.18), Color(0.91, 0.82, 0.52), Vector3(lane_x, 0.385, road_z))
		lane_x += 14.0
	# Пешеходные переходы у обоих концов парковки.
	for cross_x in [tx0 + 22.0, tx0 + tlen - 22.0]:
		for stripe in range(7):
			_box(n, Vector3(1.1, 0.045, 7.0), Color(0.92, 0.93, 0.91), Vector3(cross_x + float(stripe - 3) * 2.0, 0.405, road_z))
	# Низкие бордюры отделяют тротуар от проезжей части.
	for side in [-1.0, 1.0]:
		_box(n, Vector3(tlen + 120.0, 0.22, 0.38), Color(0.52, 0.54, 0.55), Vector3(tx0 + tlen * 0.5, 0.31, road_z + side * 6.15))
	# Две крытые автобусные остановки у терминала: прозрачные панели, лавка и указатель.
	var shelter_glass := StandardMaterial3D.new()
	shelter_glass.albedo_color = Color(0.38, 0.62, 0.75, 0.28)
	shelter_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shelter_glass.roughness = 0.16
	shelter_glass.metallic = 0.18
	for stop_i in range(2):
		var sx := tx0 + tlen * (0.18 if stop_i == 0 else 0.82)
		var sz := road_z + 12.0
		_box(n, Vector3(8.6, 0.28, 3.4), Color(0.18, 0.22, 0.27), Vector3(sx, 3.05, sz))
		_box(n, Vector3(8.0, 0.12, 3.0), Color(0.10, 0.14, 0.18), Vector3(sx, 3.24, sz))
		var shelter_strip := _box(n, Vector3(7.2, 0.06, 0.10), Color(0.45, 0.78, 1.0), Vector3(sx, 3.16, sz - 1.42))
		var shelter_strip_mat := StandardMaterial3D.new()
		shelter_strip_mat.albedo_color = Color(0.45, 0.78, 1.0)
		shelter_strip_mat.emission_enabled = true
		shelter_strip_mat.emission = Color(0.22, 0.58, 1.0)
		shelter_strip_mat.emission_energy_multiplier = 1.15
		shelter_strip.material_override = shelter_strip_mat
		shelter_strip.visible = light_k > 0.5
		shelter_strip.add_to_group("airport_shelter_lights")
		_box(n, Vector3(7.8, 2.5, 0.10), Color(0.38, 0.62, 0.75), Vector3(sx, 1.65, sz + 1.48)).material_override = shelter_glass
		_box(n, Vector3(0.10, 2.5, 2.9), Color(0.38, 0.62, 0.75), Vector3(sx - 3.9, 1.65, sz)).material_override = shelter_glass
		_box(n, Vector3(0.10, 2.5, 2.9), Color(0.38, 0.62, 0.75), Vector3(sx + 3.9, 1.65, sz)).material_override = shelter_glass
		for post_x in [-4.0, 4.0]:
			for post_z in [-1.5, 1.5]:
				_box(n, Vector3(0.16, 3.0, 0.16), Color(0.48, 0.52, 0.57), Vector3(sx + post_x, 1.5, sz + post_z))
		_box(n, Vector3(6.6, 0.22, 0.72), Color(0.12, 0.18, 0.23), Vector3(sx, 0.72, sz + 0.55))
		var stop_label := Label3D.new()
		stop_label.text = "AIRPORT BUS"
		stop_label.font_size = 28
		stop_label.pixel_size = 0.018
		stop_label.modulate = Color(0.82, 0.94, 1.0)
		stop_label.outline_size = 4
		stop_label.position = Vector3(sx, 2.35, sz - 1.56)
		# Надпись обращена к подъездной дороге со стороны -Z.
		n.add_child(stop_label)
	var lots: Array = []
	_box(n, Vector3(tlen * 0.8, 0.25, 70.0), Color(0.27, 0.28, 0.3), Vector3(tx0 + tlen * 0.5, 0.18, zc + 92.0))
	var cc := [Color(0.85, 0.85, 0.88), Color(0.15, 0.16, 0.2), Color(0.7, 0.12, 0.12), Color(0.2, 0.35, 0.65), Color(0.75, 0.75, 0.2)]
	var cars: Array = [[], [], [], [], []]
	for row in range(5):
		var cz := zc + 68.0 + row * 12.0
		var cx := tx0 + tlen * 0.1
		while cx < tx0 + tlen * 0.9:
			if rr.randf() < 0.72: (cars[rr.randi() % 5] as Array).append([Vector3(cx, 0.95, cz), Vector3(4.2, 1.6, 1.9)])
			cx += 6.0
	for i in range(5): _merged(n, cars[i], cc[i])
	var ln: Array = []
	for row in range(6):
		ln.append([Vector3(tx0 + tlen * 0.5, 0.32, zc + 62.0 + row * 12.0), Vector3(tlen * 0.8, 0.05, 0.3)])
	_merged(n, ln, Color(0.9, 0.9, 0.9))
	# Стрелки направления движения на въездах к парковке.
	for arrow_x in [tx0 + tlen * 0.18, tx0 + tlen * 0.82]:
		var arrow_z := road_z
		_box(n, Vector3(3.2, 0.045, 0.22), Color(0.92, 0.93, 0.91), Vector3(arrow_x, 0.405, arrow_z))
		_box(n, Vector3(0.22, 0.045, 2.2), Color(0.92, 0.93, 0.91), Vector3(arrow_x + 1.35, 0.405, arrow_z - 0.9))
	# деревья вдоль подъездной дороги и вокруг парковки
	var tp: Array = []
	var tx := tx0 + 20.0
	while tx < tx0 + tlen - 10.0:
		tp.append(Vector3(tx + rr.randf_range(-6.0, 6.0), 0.0, zc + 52.0 + rr.randf_range(-2.0, 2.0)))
		if rr.randf() < 0.55: tp.append(Vector3(tx + 25.0, 0.0, zc + 140.0 + rr.randf_range(0.0, 10.0)))
		tx += 55.0
	_pines(n, tp)
	# забор по периметру: сетка + столбы
	var fz := [-110.0, zc + 190.0]
	for z0 in fz:
		_box(n, Vector3(len + 400.0, 2.0, 0.08), Color(0.6, 0.62, 0.66), Vector3(len * 0.5, 1.0, float(z0)), 0.45)
		var fp: Array = []
		var fx := -200.0
		while fx < len + 200.0:
			fp.append([Vector3(fx, 1.2, float(z0)), Vector3(0.14, 2.4, 0.14)]); fx += 25.0
		_merged(n, fp, Color(0.4, 0.42, 0.46))
	# топливная база: четыре бака и ограждение
	var ftx := len * 0.86
	for i in range(4):
		var tk := _cyl(n, 7.5, 10.0, Color(0.9, 0.9, 0.92), Vector3(ftx + (i % 2) * 20.0, 5.0, zc + 70.0 + (i / 2) * 20.0))
		_cyl(n, 7.6, 0.6, Color(0.8, 0.2, 0.2), Vector3(ftx + (i % 2) * 20.0, 10.2, zc + 70.0 + (i / 2) * 20.0))
	# пожарная часть и здание грузового терминала
	var fpos := Vector3(len * 0.08, 0.0, zc - 120.0 if dz < 0.0 else 330.0 + dz)
	if not _kit_part(n, "fire_station", fpos, 0.55):
		_box(n, Vector3(30, 6, 14), Color(0.8, 0.82, 0.85), fpos + Vector3(0, 3, 0))
		_box(n, Vector3(30, 0.8, 15), Color(0.7, 0.15, 0.12), fpos + Vector3(0, 6.4, 0))
	_ground_model(n, "airport-crash-tender-2422ba", fpos + Vector3(22.0, 0.0, 12.0), 0.0, 8.0)
	if not _kit_part(n, "catering", Vector3(len * 0.8, 0.0, zc + 10.0), 1.3):
		_box(n, Vector3(90, 9, 40), Color(0.7, 0.72, 0.76), Vector3(len * 0.8, 4.5, zc + 10.0))
		_box(n, Vector3(92, 0.8, 42), Color(0.4, 0.42, 0.46), Vector3(len * 0.8, 9.4, zc + 10.0))
	_kit_part(n, "airport_operations", Vector3(len * 0.8 + 90.0, 0.0, zc + 10.0), 1.0)

func _tower(n: Node3D, style: String, p: Vector3) -> void:
	match style:
		"tulip":
			var cm := CylinderMesh.new(); cm.top_radius = 11.0; cm.bottom_radius = 4.5; cm.height = 70.0; cm.radial_segments = 14
			var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = _m(Color(0.86, 0.87, 0.9)); mi.position = p + Vector3(0, 35, 0); n.add_child(mi)
			_cyl(n, 13.0, 6.0, Color(0.25, 0.4, 0.5), p + Vector3(0, 73, 0)); _cyl(n, 14.0, 1.2, Color(0.3, 0.3, 0.34), p + Vector3(0, 77, 0))
		"needle":
			_cyl(n, 3.0, 100.0, Color(0.85, 0.86, 0.88), p + Vector3(0, 50, 0)); _cyl(n, 7.0, 7.0, Color(0.25, 0.4, 0.5), p + Vector3(0, 103, 0))
			_cyl(n, 0.5, 14.0, Color(0.8, 0.2, 0.2), p + Vector3(0, 114, 0))
		"square":
			_box(n, Vector3(14, 62, 14), Color(0.8, 0.82, 0.85), p + Vector3(0, 31, 0)); _box(n, Vector3(22, 9, 22), Color(0.25, 0.4, 0.5), p + Vector3(0, 66, 0)); _box(n, Vector3(24, 1.2, 24), Color(0.3, 0.3, 0.34), p + Vector3(0, 71, 0))
		_:
			if _kit_part(n, "tower", p, 0.7): return
			_cyl(n, 4.0, 60.0, Color(0.8, 0.82, 0.85), p + Vector3(0, 30, 0))
			_cyl(n, 8.0, 7.0, Color(0.25, 0.4, 0.5), p + Vector3(0, 63.5, 0))
			_cyl(n, 9.0, 1.0, Color(0.3, 0.3, 0.34), p + Vector3(0, 67.5, 0))

# вид терминала по профилю аэропорта (центр здания на z = 300 + dz, глубина 36 м)
var _cm: Dictionary = {}
func _concretize(n: Node3D, from: int) -> void:
	if not ultra_on: return
	var tex: Texture2D = load("res://assets/tex/concrete.jpg")
	for i in range(from, n.get_child_count()):
		var mi := n.get_child(i) as MeshInstance3D
		if mi == null: continue
		var sm := mi.material_override as StandardMaterial3D
		if sm == null or sm.emission_enabled or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: continue
		var k := str(sm.albedo_color)
		if not _cm.has(k):
			var nm := StandardMaterial3D.new(); nm.albedo_texture = tex; nm.roughness = 0.78
			nm.albedo_color = Color(minf(sm.albedo_color.r * 1.9, 1.6), minf(sm.albedo_color.g * 1.9, 1.6), minf(sm.albedo_color.b * 1.9, 1.6))
			nm.uv1_triplanar = true; nm.uv1_world_triplanar = true; nm.uv1_scale = Vector3(0.09, 0.09, 0.09)
			_cm[k] = nm
		mi.material_override = _cm[k]

# Extra rear-side glazing for generic airport terminals without detailed OSM building outlines.
# Glass panes, frames and rooftop units use bounded instancing for mobile performance.
func _terminal_profile_rear_detail(parent: Node3D, style: String, tx0: float, tlen: float, dz: float) -> void:
	if tlen < 80.0 or style == "round":
		return
	var zc := 300.0 + dz
	var facade_z := zc + 18.5
	var roof_y := 14.0
	var window_height := 6.0
	match style:
		"u":
			facade_z = zc + 48.0
			roof_y = 15.8
			window_height = 7.0
		"small":
			facade_z = zc - 28.5
			roof_y = 8.5
			window_height = 4.0
		"tent":
			facade_z = zc + 17.5
			roof_y = 17.0
		"wave":
			roof_y = 13.5
		"pier":
			roof_y = 13.4
		_:
			roof_y = 13.8
	var unit_mesh := BoxMesh.new()
	unit_mesh.size = Vector3.ONE
	var glass_mm := MultiMesh.new()
	glass_mm.transform_format = MultiMesh.TRANSFORM_3D
	glass_mm.mesh = unit_mesh
	var mullion_mm := MultiMesh.new()
	mullion_mm.transform_format = MultiMesh.TRANSFORM_3D
	mullion_mm.mesh = unit_mesh
	var glass_transforms: Array[Transform3D] = []
	var mullion_transforms: Array[Transform3D] = []
	var bay_count := clampi(int(floor(tlen / 9.0)), 4, 36)
	var bay_width := tlen / float(bay_count)
	for bay in range(bay_count):
		var x := tx0 + (float(bay) + 0.5) * bay_width
		# The linear profile has a central entrance portal; leave it visible.
		if style == "lin" and absf(x - (tx0 + tlen * 0.5)) < tlen * 0.12:
			continue
		var glass_basis := Basis().scaled(Vector3(minf(5.4, bay_width * 0.68), window_height, 0.18))
		glass_transforms.append(Transform3D(glass_basis, Vector3(x, 3.8, facade_z)))
		var frame_basis := Basis().scaled(Vector3(0.16, maxf(2.6, window_height + 1.0), 0.24))
		mullion_transforms.append(Transform3D(frame_basis, Vector3(tx0 + float(bay) * bay_width, 3.8, facade_z - 0.02)))
	glass_mm.instance_count = glass_transforms.size()
	for i in range(glass_transforms.size()):
		glass_mm.set_instance_transform(i, glass_transforms[i])
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.13, 0.27, 0.37)
	glass_material.metallic = 0.42
	glass_material.roughness = 0.2
	glass_material.emission_enabled = true
	glass_material.emission = Color(0.045, 0.09, 0.14)
	glass_material.emission_energy_multiplier = 0.55
	var glass := MultiMeshInstance3D.new()
	glass.name = "TerminalRearGlass_" + style
	glass.multimesh = glass_mm
	glass.material_override = glass_material
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	mullion_mm.instance_count = mullion_transforms.size()
	for i in range(mullion_transforms.size()):
		mullion_mm.set_instance_transform(i, mullion_transforms[i])
	var mullion_material := StandardMaterial3D.new()
	mullion_material.albedo_color = Color(0.44, 0.50, 0.58)
	mullion_material.metallic = 0.5
	mullion_material.roughness = 0.4
	var mullions := MultiMeshInstance3D.new()
	mullions.name = "TerminalRearMullions"
	mullions.multimesh = mullion_mm
	mullions.material_override = mullion_material
	mullions.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mullions)

	if style != "lin":
		var unit_count := clampi(int(floor(tlen / 85.0)), 2, 8)
		for index in range(unit_count):
			var unit_x := tx0 + tlen * (float(index) + 0.5) / float(unit_count)
			var unit_z := zc + (26.0 if style == "u" else (-39.0 if style == "small" else 0.0))
			_box(parent, Vector3(3.8, 1.25, 2.8), Color(0.50, 0.55, 0.61), Vector3(unit_x, roof_y, unit_z))
			_box(parent, Vector3(3.2, 0.10, 0.18), Color(0.28, 0.62, 0.82), Vector3(unit_x, roof_y + 0.7, unit_z - 1.0))

func _terminal_style(n: Node3D, style: String, col: Color, tx0: float, tlen: float, dz: float) -> void:
	var zc := 300.0 + dz; var xc := tx0 + tlen * 0.5
	var roof := col.darkened(0.45); var glass := Color(0.2, 0.3, 0.42)
	var gm := _m(Color(0.25, 0.4, 0.55)); gm.emission_enabled = true; gm.emission = Color(0.5, 0.7, 0.9); gm.emission_energy_multiplier = 0.35
	match style:
		"wave":
			_box(n, Vector3(tlen, 8, 36), col, Vector3(xc, 4, zc))
			var segs := int(tlen / 20.0)
			for i in range(segs):
				var h := 5.0 + 5.0 * sin(float(i) * 0.5) + 2.0 * sin(float(i) * 1.3)
				_box(n, Vector3(20.2, h, 42), roof.lerp(col, 0.5), Vector3(tx0 + 10.0 + i * 20.0, 8.0 + h * 0.5, zc))
			var gl := _box(n, Vector3(tlen - 4, 7, 0.4), glass, Vector3(xc, 5.0, zc - 18.4)); gl.material_override = gm
		"tent":
			_box(n, Vector3(tlen, 9, 34), col, Vector3(xc, 4.5, zc))
			var k := int(tlen / 44.0)
			for i in range(k):
				var cm := CylinderMesh.new(); cm.top_radius = 1.0; cm.bottom_radius = 24.0; cm.height = 22.0; cm.radial_segments = 4
				var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = _m(Color(0.96, 0.97, 0.98)); mi.position = Vector3(tx0 + 22.0 + i * 44.0, 20.0, zc); mi.rotation_degrees = Vector3(0, 45, 0); n.add_child(mi)
			var gl2 := _box(n, Vector3(tlen - 4, 7, 0.4), glass, Vector3(xc, 4.5, zc - 17.4)); gl2.material_override = gm
		"round":
			var cx := xc; var cr := 70.0
			_cyl(n, cr, 16.0, col, Vector3(cx, 8, zc + 40.0)); _cyl(n, cr * 0.55, 3.0, roof, Vector3(cx, 17.5, zc + 40.0))
			for i in range(7):
				var a := TAU * float(i) / 7.0 + 0.4
				var sp := Vector3(cx + cos(a) * (cr + 38.0), 6.0, zc + 40.0 + sin(a) * (cr + 38.0))
				_cyl(n, 14.0, 12.0, col.darkened(0.08), sp); _cyl(n, 14.5, 1.2, roof, sp + Vector3(0, 6.4, 0))
			_box(n, Vector3(tlen * 0.6, 10, 30), col, Vector3(xc, 5, zc - 10.0)); _box(n, Vector3(tlen * 0.6 + 4, 1.2, 34), roof, Vector3(xc, 10.6, zc - 10.0))
		"u":
			_box(n, Vector3(tlen, 14, 34), col, Vector3(xc, 7, zc + 30.0)); _box(n, Vector3(tlen + 4, 1.2, 38), roof, Vector3(xc, 14.6, zc + 30.0))
			for wx in [tx0, tx0 + tlen]:
				_box(n, Vector3(36, 14, 150), col, Vector3(float(wx), 7, zc - 40.0)); _box(n, Vector3(38, 1.2, 152), roof, Vector3(float(wx), 14.6, zc - 40.0))
			var gl3 := _box(n, Vector3(tlen - 4, 7, 0.4), glass, Vector3(xc, 5.0, zc + 12.4)); gl3.material_override = gm
		"pier":
			_box(n, Vector3(tlen, 12, 36), col, Vector3(xc, 6, zc)); _box(n, Vector3(tlen + 4, 1.2, 40), roof, Vector3(xc, 12.6, zc))
			var gl4 := _box(n, Vector3(tlen - 4, 7, 0.4), glass, Vector3(xc, 6.2, zc - 18.4)); gl4.material_override = gm
			var acs: PackedScene = load("res://assets/planes/A320_nologo.glb")
			var kk := 36.0 / float(MODEL_LEN["A320"])
			for pi in range(2):
				var px := tx0 + tlen - 70.0 - float(pi) * 150.0
				_box(n, Vector3(24, 9, 150), col.darkened(0.04), Vector3(px, 4.5, zc - 100.0)); _box(n, Vector3(26, 1.0, 152), roof, Vector3(px, 9.5, zc - 100.0))
				for side in [-1.0, 1.0]:
					for q in range(2):
						var ac: Node3D = acs.instantiate(); n.add_child(ac)
						ac.scale = Vector3.ONE * kk; ac.rotation_degrees = Vector3(0, -90.0 if float(side) < 0.0 else 90.0, 0)
						ac.position = Vector3(px + float(side) * 38.0, 3.0, zc - 140.0 + float(q) * 70.0)
		_:   # small
			_box(n, Vector3(tlen, 7, 22), col, Vector3(xc, 3.5, zc - 40.0)); _box(n, Vector3(tlen + 3, 0.9, 25), roof, Vector3(xc, 7.4, zc - 40.0))
			var gl5 := _box(n, Vector3(tlen - 4, 4.5, 0.4), glass, Vector3(xc, 3.4, zc - 51.4)); gl5.material_override = gm

# дополнительные полосы и особенности местности по профилю аэропорта
func _profile_avoid(id: String, len: float, origin_lat: float = 0.0, origin_lon: float = 0.0, airport_hd: float = 0.0) -> Array:
	var out: Array = []
	var pr: Dictionary = AP.P.get(id, {})
	if _airport_osm_has(id):
		# Keep trees and buildings outside the complete mapped airport footprint.
		out.append(Rect2(-900.0, -2800.0, len + 1800.0, 5600.0))
	else:
		var runway_rows: Array = AR.DATA.get(id, [])
		if not runway_rows.is_empty():
			# Use every real runway, including crosswind strips, rather than approximate profile offsets.
			for runway_value in runway_rows:
				var runway: Array = runway_value
				if runway.size() < 9:
					continue
				var start := _airport_ll_to_local(float(runway[4]), float(runway[5]), origin_lat, origin_lon, airport_hd)
				var finish := _airport_ll_to_local(float(runway[7]), float(runway[8]), origin_lat, origin_lon, airport_hd)
				var margin := maxf(float(runway[2]) * 0.5, 25.0) + 420.0
				var left := minf(start.x, finish.x) - margin
				var top := minf(start.y, finish.y) - margin
				var width := absf(finish.x - start.x) + margin * 2.0
				var height := absf(finish.y - start.y) + margin * 2.0
				out.append(Rect2(left, top, width, height))
		else:
			# Fallback for non-catalogue/demo locations without runway endpoint records.
			for r in pr.get("rw", []):
				var rl := float(r[1])
				var ang := deg_to_rad(float(r[3]))
				var cx := len * 0.5 + float(r[2])
				var cz := float(r[0])
				var hx := absf(cos(ang)) * rl * 0.5 + 120.0
				var hz := absf(sin(ang)) * rl * 0.5 + 120.0
				out.append(Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0))
	if "beach" in pr.get("ex", []):
		out.append(Rect2(-700.0, -400.0, 700.0, 800.0))
	return out

func _in_avoid(avoid: Array, x: float, z: float) -> bool:
	for r in avoid:
		if (r as Rect2).has_point(Vector2(x, z)): return true
	return false

func _rwy_mesh(rl: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoulder := Color(0.13, 0.14, 0.15)
	var asph := Color(0.19, 0.20, 0.22)
	_quad(st, -60, rl + 60, -30, 30, 0.34, shoulder)
	_quad(st, 0, rl, -22.5, 22.5, 0.36, asph)
	_runway_markings(st, rl, 45.0)
	var m := st.commit()
	var mt := StandardMaterial3D.new(); mt.vertex_color_use_as_albedo = true; mt.roughness = 1.0; mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mt)
	return m

func _profile_runway_lights(par: Node3D, rl: float) -> void:
	# Кромочные, торцевые и заходные огни дополнительных ВПП одним MultiMesh.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bulb := SphereMesh.new()
	bulb.radius = 0.68
	bulb.height = 1.36
	bulb.radial_segments = 6
	bulb.rings = 3
	var matl := StandardMaterial3D.new()
	matl.vertex_color_use_as_albedo = true
	matl.albedo_color = Color.WHITE
	matl.emission_enabled = true
	matl.emission = Color(0.72, 0.82, 0.95)
	matl.emission_energy_multiplier = 1.25
	bulb.material = matl
	mm.mesh = bulb
	var pts: Array[Vector3] = []
	var colors: Array[Color] = []
	var px := 0.0
	while px <= rl:
		pts.append(Vector3(px - rl * 0.5, 0.9, -24.0))
		colors.append(Color(0.30, 0.58, 1.0))
		pts.append(Vector3(px - rl * 0.5, 0.9, 24.0))
		colors.append(Color(0.30, 0.58, 1.0))
		px += 60.0
	# Белые осевые огни и поперечные планки подхода с двух направлений.
	for approach_side in [-1.0, 1.0]:
		for step in range(1, 21):
			var distance := float(step) * 30.0
			var approach_x := -rl * 0.5 - distance if approach_side < 0.0 else rl * 0.5 + distance
			pts.append(Vector3(approach_x, 0.9, 0.0))
			colors.append(Color(0.96, 0.98, 1.0))
			if step % 10 == 0:
				for cross in range(-3, 4):
					pts.append(Vector3(approach_x, 0.9, float(cross) * 5.0))
					colors.append(Color(0.96, 0.98, 1.0))
	# Четырёхламповые PAPI-индикаторы по обеим сторонам полосы.
	for q in range(4):
		var papi_color := Color(1.0, 0.18, 0.12) if q < 2 else Color(1.0, 0.98, 0.88)
		pts.append(Vector3(-rl * 0.5 + 300.0, 0.95, -31.0 - float(q) * 4.0))
		colors.append(papi_color)
		pts.append(Vector3(rl * 0.5 - 300.0, 0.95, 31.0 + float(q) * 4.0))
		colors.append(papi_color)
	mm.instance_count = pts.size()
	for i in range(pts.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
		mm.set_instance_color(i, colors[i])
	var lights := MultiMeshInstance3D.new()
	lights.multimesh = mm
	lights.custom_aabb = AABB(Vector3(-rl * 0.5 - 650.0, -3.0, -42.0), Vector3(rl + 1300.0, 8.0, 84.0))
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lights.visible = light_k > 0.5
	lights.add_to_group("airport_runway_lights")
	par.add_child(lights)

func _real_secondary_runway_lights(parent: Node3D, row: Array, origin_lat: float, origin_lon: float, airport_hd: float, index: int) -> void:
	var runway_len := float(row[1])
	var runway_width := maxf(float(row[2]), 8.0)
	var le := _airport_ll_to_local(float(row[4]), float(row[5]), origin_lat, origin_lon, airport_hd)
	var he := _airport_ll_to_local(float(row[7]), float(row[8]), origin_lat, origin_lon, airport_hd)
	var center := (le + he) * 0.5
	var direction := he - le
	if direction.length_squared() < 1.0:
		return
	var angle := atan2(direction.y, direction.x)
	var holder := Node3D.new()
	holder.name = "Runway_%s_Lights" % str(row[0]).replace("/", "_")
	holder.position = Vector3(center.x, 0.035 * float(index + 1), center.y)
	holder.rotation.y = -angle
	parent.add_child(holder)
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	var half := runway_len * 0.5
	var side := runway_width * 0.5 + 2.5
	var px := -half
	while px <= half:
		var edge_color := Color(0.95, 0.96, 1.0)
		if px < -half + 600.0 or px > half - 600.0:
			edge_color = Color(1.0, 0.72, 0.18)
		points.append(Vector3(px, 0.82, -side))
		colors.append(edge_color)
		points.append(Vector3(px, 0.82, side))
		colors.append(edge_color)
		px += 60.0
	# Двухцветные пороговые/концевые огни на обоих торцах.
	for end_sign in [-1.0, 1.0]:
		for k in range(-5, 6):
			var z := float(k) * minf(5.0, runway_width / 12.0)
			points.append(Vector3(end_sign * half, 0.88, z))
			colors.append(Color(0.08, 0.95, 0.34))
			points.append(Vector3(end_sign * (half - 1.2), 0.88, z))
			colors.append(Color(1.0, 0.12, 0.08))
	# Огни захода за обоими торцами; поперечные планки через 300 м.
	for approach_sign in [-1.0, 1.0]:
		for step in range(1, 31):
			var distance := float(step) * 30.0
			var ax: float = float(approach_sign) * (half + distance)
			points.append(Vector3(ax, 0.72, 0.0))
			colors.append(Color(0.96, 0.98, 1.0))
			if step % 10 == 0:
				for cross in range(-4, 5):
					points.append(Vector3(ax, 0.72, float(cross) * 4.5))
					colors.append(Color(0.96, 0.98, 1.0))
	# PAPI-планка с четырьмя лампами у каждого торца.
	for q in range(4):
		var papi_color := Color(1.0, 0.18, 0.12) if q < 2 else Color(1.0, 0.98, 0.88)
		points.append(Vector3(-half + 300.0, 0.94, -side - 5.0 - float(q) * 3.5))
		colors.append(papi_color)
		points.append(Vector3(half - 300.0, 0.94, side + 5.0 + float(q) * 3.5))
		colors.append(papi_color)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bulb := SphereMesh.new()
	bulb.radius = 0.68
	bulb.height = 1.36
	bulb.radial_segments = 6
	bulb.rings = 3
	mm.mesh = bulb
	mm.instance_count = points.size()
	for i in range(points.size()):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
		mm.set_instance_color(i, colors[i])
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.emission_enabled = true
	material.emission = Color(0.72, 0.82, 0.95)
	material.emission_energy_multiplier = 1.25
	var lights := MultiMeshInstance3D.new()
	lights.name = "Runway_%s_LightArray" % str(row[0]).replace("/", "_")
	lights.multimesh = mm
	lights.material_override = material
	lights.custom_aabb = AABB(Vector3(-half - 950.0, -3.0, -side - 100.0), Vector3(runway_len + 1900.0, 8.0, runway_width + 200.0))
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lights.visible = light_k > 0.5
	lights.add_to_group("airport_runway_lights")
	holder.add_child(lights)

# Оконные ленты, фасадные стойки, техника на крыше и входные узлы для контуров OSM.
# Повторяющиеся элементы собраны в MultiMesh, чтобы не перегружать мобильный рендер.
func _airport_osm_facade_details(parent: Node3D, polygon: PackedVector2Array, height: float, terminal: bool, apron_center: Vector2) -> void:
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3.ONE
	var window_mm := MultiMesh.new()
	window_mm.transform_format = MultiMesh.TRANSFORM_3D
	window_mm.mesh = window_mesh
	var frame_mm := MultiMesh.new()
	frame_mm.transform_format = MultiMesh.TRANSFORM_3D
	frame_mm.mesh = window_mesh
	var window_xforms: Array[Transform3D] = []
	var frame_xforms: Array[Transform3D] = []
	var budget := 220 if terminal else 72
	var floor_count := mini(3, maxi(1, int(floor((height - 2.0) / 4.2))))
	var pane_h := clampf((height - 1.0) / float(floor_count + 1) * 0.58, 1.1, 2.35)
	for edge_index in range(polygon.size()):
		var a: Vector2 = polygon[edge_index]
		var b: Vector2 = polygon[(edge_index + 1) % polygon.size()]
		var delta := b - a
		var edge_length := delta.length()
		if edge_length < 7.0:
			continue
		var direction := delta / edge_length
		var normal := Vector2(-direction.y, direction.x)
		var yaw := atan2(-direction.y, direction.x)
		var bays := clampi(int(floor(edge_length / 7.5)), 1, 28)
		var bay_width := edge_length / float(bays)
		for bay_index in range(bays):
			if window_xforms.size() >= budget:
				break
			var along := (float(bay_index) + 0.5) * bay_width
			var pane_width := minf(4.8, bay_width * 0.68)
			var floor_y := 0.34 + height * 0.5
			for floor_index in range(floor_count):
				var center_y := 0.34 + (float(floor_index) + 1.0) * height / float(floor_count + 1)
				var pane_center := a + direction * along + normal * 0.13
				var pane_basis := Basis(Vector3.UP, yaw).scaled(Vector3(pane_width, pane_h, 0.20))
				window_xforms.append(Transform3D(pane_basis, Vector3(pane_center.x, center_y, pane_center.y)))
			var mullion_center := a + direction * (float(bay_index) * bay_width) + normal * 0.17
			var frame_basis := Basis(Vector3.UP, yaw).scaled(Vector3(0.13, maxf(2.0, height - 0.9), 0.26))
			frame_xforms.append(Transform3D(frame_basis, Vector3(mullion_center.x, height * 0.5 + 0.34, mullion_center.y)))
		if window_xforms.size() >= budget:
			break
	window_mm.instance_count = window_xforms.size()
	for i in range(window_xforms.size()):
		window_mm.set_instance_transform(i, window_xforms[i])
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(0.16, 0.30, 0.40, 0.94) if terminal else Color(0.20, 0.28, 0.34, 0.92)
	glass_material.metallic = 0.42 if terminal else 0.18
	glass_material.roughness = 0.18 if terminal else 0.34
	glass_material.emission_enabled = true
	glass_material.emission = Color(0.055, 0.12, 0.18) if terminal else Color(0.025, 0.045, 0.06)
	glass_material.emission_energy_multiplier = 0.5
	var windows := MultiMeshInstance3D.new()
	windows.name = "OSM_Terminal_WindowBands" if terminal else "OSM_Hangar_Windows"
	windows.multimesh = window_mm
	windows.material_override = glass_material
	windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(windows)
	frame_mm.instance_count = frame_xforms.size()
	for i in range(frame_xforms.size()):
		frame_mm.set_instance_transform(i, frame_xforms[i])
	var frame_material := StandardMaterial3D.new()
	frame_material.albedo_color = Color(0.48, 0.56, 0.64) if terminal else Color(0.32, 0.37, 0.42)
	frame_material.metallic = 0.48
	frame_material.roughness = 0.44
	var frames := MultiMeshInstance3D.new()
	frames.name = "OSM_Facade_Mullions"
	frames.multimesh = frame_mm
	frames.material_override = frame_material
	frames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(frames)

	# Кровельные вентиляционные блоки размещаются только внутри фактического контура здания.
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	var center := Vector2.ZERO
	for point in polygon:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
		center += point
	center /= float(polygon.size())
	var roof_mm := MultiMesh.new()
	roof_mm.transform_format = MultiMesh.TRANSFORM_3D
	roof_mm.mesh = window_mesh
	var roof_xforms: Array[Transform3D] = []
	var roof_slots := 12 if terminal else 4
	for slot in range(roof_slots):
		var gx := (float(slot % 4) + 0.5) / 4.0
		var gz := (float(slot / 4) + 0.5) / 3.0
		var roof_point := Vector2(lerpf(min_x, max_x, gx), lerpf(min_z, max_z, gz))
		if not Geometry2D.is_point_in_polygon(roof_point, polygon):
			continue
		var sx := 2.8 if terminal else 3.8
		var sz := 2.1 if terminal else 3.2
		var roof_basis := Basis().scaled(Vector3(sx, 0.85, sz))
		roof_xforms.append(Transform3D(roof_basis, Vector3(roof_point.x, height + 0.78, roof_point.y)))
	roof_mm.instance_count = roof_xforms.size()
	for i in range(roof_xforms.size()):
		roof_mm.set_instance_transform(i, roof_xforms[i])
	var roof_material := StandardMaterial3D.new()
	roof_material.albedo_color = Color(0.55, 0.59, 0.64)
	roof_material.roughness = 0.78
	var roof_units := MultiMeshInstance3D.new()
	roof_units.name = "OSM_Rooftop_HVAC"
	roof_units.multimesh = roof_mm
	roof_units.material_override = roof_material
	roof_units.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(roof_units)

	if terminal and height >= 6.0:
		# Входной фасад выбирается по ближайшему к реальному перрону ребру здания.
		var toward_apron := apron_center - center
		var best_distance := INF
		var entry_mid := Vector2.ZERO
		var entry_normal := Vector2.ZERO
		var entry_direction := Vector2.RIGHT
		var entry_length := 0.0
		for edge_index in range(polygon.size()):
			var a: Vector2 = polygon[edge_index]
			var b: Vector2 = polygon[(edge_index + 1) % polygon.size()]
			var delta := b - a
			var edge_length := delta.length()
			if edge_length < 8.0:
				continue
			var midpoint := (a + b) * 0.5
			var distance := midpoint.distance_to(apron_center)
			if distance < best_distance:
				best_distance = distance
				entry_mid = midpoint
				entry_direction = delta.normalized()
				entry_normal = Vector2(-entry_direction.y, entry_direction.x)
				if entry_normal.dot(toward_apron) < 0.0:
					entry_normal = -entry_normal
				entry_length = edge_length
		if entry_length > 8.0:
			var entry_yaw := atan2(-entry_direction.y, entry_direction.x)
			var canopy_width := minf(entry_length * 0.68, 28.0)
			var canopy_center := entry_mid + entry_normal * 2.3
			var canopy := _box(parent, Vector3(canopy_width, 0.55, 4.8), Color(0.72, 0.78, 0.84), Vector3(canopy_center.x, 4.2, canopy_center.y))
			canopy.rotation.y = entry_yaw
			var fascia := _box(parent, Vector3(canopy_width * 0.84, 0.22, 0.24), Color(0.20, 0.48, 0.68), Vector3(canopy_center.x, 3.82, canopy_center.y - entry_normal.y * 1.9))
			fascia.rotation.y = entry_yaw
			var door := _box(parent, Vector3(5.2, 2.8, 0.22), Color(0.10, 0.22, 0.31), Vector3(entry_mid.x + entry_normal.x * 0.22, 2.0, entry_mid.y + entry_normal.y * 0.22))
			door.rotation.y = entry_yaw
			for side_sign in [-1.0, 1.0]:
				var pillar_pos: Vector2 = canopy_center + entry_direction * side_sign * (canopy_width * 0.43)
				_box(parent, Vector3(0.34, 3.8, 0.34), Color(0.62, 0.67, 0.72), Vector3(pillar_pos.x, 2.3, pillar_pos.y))
			var entry_label := Label3D.new()
			entry_label.text = "DEPARTURES  ·  ARRIVALS"
			entry_label.font_size = 30
			entry_label.pixel_size = 0.018
			entry_label.modulate = Color(0.92, 0.97, 1.0)
			entry_label.outline_size = 5
			entry_label.position = Vector3(canopy_center.x, 5.2, canopy_center.y)
			parent.add_child(entry_label)
	else:
		# У ангара — крупные секционные ворота на самой длинной стене.
		var longest_edge := -1.0
		var door_mid := Vector2.ZERO
		var door_direction := Vector2.RIGHT
		var door_normal := Vector2.ZERO
		for edge_index in range(polygon.size()):
			var a: Vector2 = polygon[edge_index]
			var b: Vector2 = polygon[(edge_index + 1) % polygon.size()]
			var delta := b - a
			if delta.length() > longest_edge:
				longest_edge = delta.length()
				door_mid = (a + b) * 0.5
				door_direction = delta.normalized()
				door_normal = Vector2(-door_direction.y, door_direction.x)
		if longest_edge > 12.0:
			var door_width := minf(longest_edge * 0.72, 42.0)
			var door_height := minf(height * 0.72, 13.0)
			var door_yaw := atan2(-door_direction.y, door_direction.x)
			var door_center := door_mid + door_normal * 0.22
			var shutter := _box(parent, Vector3(door_width, door_height, 0.28), Color(0.23, 0.29, 0.36), Vector3(door_center.x, 0.34 + door_height * 0.5, door_center.y))
			shutter.rotation.y = door_yaw
			for rib in range(1, 6):
				var rib_x := -door_width * 0.5 + door_width * float(rib) / 6.0
				var rib_pos := door_center + door_direction * rib_x
				var rib_node := _box(parent, Vector3(0.12, door_height - 0.5, 0.36), Color(0.56, 0.62, 0.68), Vector3(rib_pos.x, 0.34 + door_height * 0.5, rib_pos.y))
				rib_node.rotation.y = door_yaw

# Blue taxiway edge lights follow the mapped centerlines. The cap keeps mobile scenes predictable.
# Парные жёлтые огни runway guard lights у реальных точек удержания OSM.
# Для каждого узла направление и ширина берутся с ближайшей рулёжки.
func _airport_osm_holding_lights(parent: Node3D, layout: Dictionary, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	var holds: Array = layout.get("holding", [])
	var paths: Array = layout.get("taxiways", []) + layout.get("taxilanes", [])
	if holds.is_empty() or paths.is_empty():
		return
	var lamp_positions: Array[Vector3] = []
	for hold in holds:
		if lamp_positions.size() >= 320:
			break
		var hp := _airport_ll_to_local(float(hold[2]), float(hold[1]), origin_lat, origin_lon, airport_hd)
		var nearest_direction := Vector2.RIGHT
		var nearest_width := 23.0
		var nearest_distance := INF
		for path_row in paths:
			var coordinates: Array = path_row[3]
			for point_index in range(coordinates.size() - 1):
				var a := _airport_ll_to_local(float(coordinates[point_index][1]), float(coordinates[point_index][0]), origin_lat, origin_lon, airport_hd)
				var b := _airport_ll_to_local(float(coordinates[point_index + 1][1]), float(coordinates[point_index + 1][0]), origin_lat, origin_lon, airport_hd)
				var segment := b - a
				if segment.length_squared() < 0.01:
					continue
				var along := clampf((hp - a).dot(segment) / segment.length_squared(), 0.0, 1.0)
				var projection := a + segment * along
				var distance := hp.distance_squared_to(projection)
				if distance < nearest_distance:
					nearest_distance = distance
					nearest_direction = segment.normalized()
					nearest_width = clampf(float(path_row[1]), 8.0, 65.0)
		if nearest_distance > 80.0 * 80.0:
			continue
		var side := Vector2(-nearest_direction.y, nearest_direction.x)
		var offset := nearest_width * 0.5 + 2.0
		for side_sign in [-1.0, 1.0]:
			var p := hp + side * float(side_sign) * offset
			lamp_positions.append(Vector3(p.x, 0.72, p.y))
	if lamp_positions.is_empty():
		return
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(0.82, 0.62, 0.68)
	var base_mm := MultiMesh.new()
	base_mm.transform_format = MultiMesh.TRANSFORM_3D
	base_mm.mesh = base_mesh
	base_mm.instance_count = lamp_positions.size()
	for i in range(lamp_positions.size()):
		var p := lamp_positions[i]
		base_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, 0.48, p.z)))
	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = Color(0.16, 0.18, 0.19)
	base_material.metallic = 0.55
	base_material.roughness = 0.42
	var bases := MultiMeshInstance3D.new()
	bases.name = "RunwayGuardLight_Housings"
	bases.multimesh = base_mm
	bases.material_override = base_material
	bases.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bases.add_to_group("airport_runway_lights")
	bases.visible = light_k > 0.5
	parent.add_child(bases)

	var lens_mesh := SphereMesh.new()
	lens_mesh.radius = 0.34
	lens_mesh.height = 0.68
	lens_mesh.radial_segments = 6
	lens_mesh.rings = 3
	var lens_mm := MultiMesh.new()
	lens_mm.transform_format = MultiMesh.TRANSFORM_3D
	lens_mm.mesh = lens_mesh
	lens_mm.instance_count = lamp_positions.size()
	for i in range(lamp_positions.size()):
		lens_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, lamp_positions[i]))
	var lens_material := StandardMaterial3D.new()
	lens_material.albedo_color = Color(1.0, 0.71, 0.08)
	lens_material.emission_enabled = true
	lens_material.emission = Color(1.0, 0.52, 0.035)
	lens_material.emission_energy_multiplier = 1.6
	lens_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lenses := MultiMeshInstance3D.new()
	lenses.name = "RunwayGuardLight_AmberLenses"
	lenses.multimesh = lens_mm
	lenses.material_override = lens_material
	lenses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lenses.add_to_group("airport_runway_lights")
	lenses.visible = light_k > 0.5
	parent.add_child(lenses)

func _airport_osm_taxiway_lights(parent: Node3D, layout: Dictionary, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	var positions: Array[Vector3] = []
	var max_light_positions: int = [300, 600, 900, 1200][clampi(quality, 0, 3)]
	var taxiways: Array = layout.get("taxiways", [])
	for row in taxiways:
		if positions.size() >= max_light_positions:
			break
		var pts: Array[Vector2] = []
		for coordinate in row[3]:
			pts.append(_airport_ll_to_local(float(coordinate[1]), float(coordinate[0]), origin_lat, origin_lon, airport_hd))
		if pts.size() < 2:
			continue
		var width := clampf(float(row[1]), 8.0, 65.0)
		var next_light := 32.0
		for segment_index in range(pts.size() - 1):
			if positions.size() >= max_light_positions:
				break
			var a: Vector2 = pts[segment_index]
			var b: Vector2 = pts[segment_index + 1]
			var delta := b - a
			var segment_length := delta.length()
			if segment_length < 0.1:
				continue
			var direction := delta / segment_length
			var side := Vector2(-direction.y, direction.x)
			while next_light < segment_length and positions.size() < max_light_positions:
				var center := a + direction * next_light
				for sign in [-1.0, 1.0]:
					var edge := center + side * float(sign) * (width * 0.5 + 1.7)
					positions.append(Vector3(edge.x, 0.62, edge.y))
				next_light += 64.0
			next_light -= segment_length
			if next_light < 0.0:
				next_light = fposmod(next_light, 64.0)
	if positions.is_empty():
		return
	var bulb := SphereMesh.new()
	bulb.radius = 0.34
	bulb.height = 0.68
	bulb.radial_segments = 6
	bulb.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.18, 0.46, 1.0)
	material.emission_enabled = true
	material.emission = Color(0.10, 0.36, 1.0)
	material.emission_energy_multiplier = 1.7
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = bulb
	multimesh.instance_count = positions.size()
	for i in range(positions.size()):
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var lights := MultiMeshInstance3D.new()
	lights.name = "OSM_Taxiway_Edge_Lights"
	lights.multimesh = multimesh
	lights.custom_aabb = AABB(Vector3(-7000.0, -2.0, -7000.0), Vector3(14000.0, 8.0, 14000.0))
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lights.add_to_group("airport_runway_lights")
	lights.visible = light_k > 0.5
	parent.add_child(lights)

func _airport_osm_building(parent: Node3D, row: Array, origin_lat: float, origin_lon: float, airport_hd: float, terminal: bool, terminal_color: Color, apron_center: Vector2 = Vector2.ZERO) -> Vector2:
	var polygon := PackedVector2Array()
	for coord in row[2]:
		polygon.append(_airport_ll_to_local(float(coord[1]), float(coord[0]), origin_lat, origin_lon, airport_hd))
	if polygon.size() > 3 and polygon[0].distance_to(polygon[polygon.size() - 1]) < 0.05:
		polygon.remove_at(polygon.size() - 1)
	if polygon.size() < 3:
		return Vector2.ZERO
	var height := clampf(float(row[1]), 5.0, 65.0)
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
	if tris.is_empty():
		return Vector2.ZERO
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roof_color := terminal_color if terminal else Color(0.57, 0.61, 0.66)
	var wall_color := terminal_color.darkened(0.28) if terminal else Color(0.38, 0.43, 0.49)
	for index in tris:
		var p: Vector2 = polygon[index]
		st.set_color(roof_color)
		st.add_vertex(Vector3(p.x, height, p.y))
	for i in range(polygon.size()):
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		st.set_color(wall_color)
		st.add_vertex(Vector3(a.x, 0.34, a.y))
		st.add_vertex(Vector3(b.x, 0.34, b.y))
		st.add_vertex(Vector3(b.x, height, b.y))
		st.add_vertex(Vector3(a.x, 0.34, a.y))
		st.add_vertex(Vector3(b.x, height, b.y))
		st.add_vertex(Vector3(a.x, height, a.y))
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return Vector2.ZERO
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.72 if terminal else 0.86
	material.metallic = 0.08 if terminal else 0.02
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = ("OSM_Terminal_" if terminal else "OSM_Hangar_") + str(row[0])
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	instance.add_to_group("det")
	parent.add_child(instance)
	var center := Vector2.ZERO
	for point in polygon:
		center += point
	center /= float(polygon.size())
	_airport_osm_facade_details(parent, polygon, height, terminal, apron_center)
	return center

# Подробный телетрап: поворотная галерея, остекление, телескопический стык и опорная тележка.
# Небольшой статический комплект обслуживания на выбранных реальных стоянках OSM.
# Оборудование ставится с противоположной от телетрапа стороны и ориентируется по самолёту.
func _airport_osm_service_equipment(parent: Node3D, stand: Vector2, aircraft_direction: Vector2, aircraft_length: float, nearest_gate: Vector2, gate_known: bool) -> void:
	if aircraft_direction.length_squared() < 0.01:
		return
	var direction := aircraft_direction.normalized()
	var service_side := Vector2(-direction.y, direction.x)
	if gate_known and (nearest_gate - stand).dot(service_side) > 0.0:
		service_side = -service_side
	var gpu_pos := stand + direction * (aircraft_length * 0.24) + service_side * 8.5
	var loader_pos := stand - direction * (aircraft_length * 0.04) + service_side * 11.5
	var tug_pos := stand - direction * (aircraft_length * 0.30) + service_side * 14.5

	var gpu := _ground_model(parent, "ground-power-unit-326361", Vector3(gpu_pos.x, APRON_Y - 0.06, gpu_pos.y), 0.0, 2.5)
	if gpu != null:
		_place_vehicle(gpu, gpu.position, Vector3(direction.x, 0.0, direction.y), 0.016)
	var loader := _ground_model(parent, "belt-loader-3d84fd", Vector3(loader_pos.x, APRON_Y - 0.06, loader_pos.y), 0.0, 6.0)
	if loader != null:
		_place_vehicle(loader, loader.position, Vector3(-service_side.x, 0.0, -service_side.y), 0.016)
	var tug := _ground_model(parent, "baggage-tug-fb69f7", Vector3(tug_pos.x, APRON_Y - 0.06, tug_pos.y), 0.0, 3.2)
	if tug != null:
		_place_vehicle(tug, tug.position, Vector3(direction.x, 0.0, direction.y), 0.016)
		_ground_baggage_carts(tug, 2)

func _airport_osm_jetbridge(parent: Node3D, gate_pos: Vector2, stand_pos: Vector2) -> void:
	var offset := stand_pos - gate_pos
	var distance := offset.length()
	if distance < 18.0 or distance > 125.0:
		return
	var axis := offset / distance
	var side := Vector2(-axis.y, axis.x)
	var length := minf(distance - 10.0, 46.0)
	var center := gate_pos + axis * (length * 0.5)
	var yaw := atan2(-axis.y, axis.x)
	var yaw_degrees := rad_to_deg(yaw)

	# Терминальная поворотная кабина, соединённая с фасадным выходом.
	var rotunda_center := gate_pos + axis * 1.8
	var rotunda := _box(parent, Vector3(5.2, 2.55, 4.1), Color(0.55, 0.61, 0.67), Vector3(rotunda_center.x, 5.25, rotunda_center.y))
	rotunda.name = "Jetbridge_GateRotunda"
	rotunda.rotation.y = yaw
	var rotunda_roof := _box(parent, Vector3(5.55, 0.24, 4.45), Color(0.20, 0.27, 0.34), Vector3(rotunda_center.x, 6.66, rotunda_center.y))
	rotunda_roof.rotation.y = yaw
	var rotunda_glass := _box(parent, Vector3(3.9, 0.82, 0.09), Color(0.16, 0.43, 0.57), Vector3(rotunda_center.x + side.x * 2.07, 5.52, rotunda_center.y + side.y * 2.07))
	rotunda_glass.rotation.y = yaw

	# Основная закрытая галерея с окнами по обеим сторонам.
	var body := _box(parent, Vector3(length, 2.25, 3.0), Color(0.64, 0.69, 0.74), Vector3(center.x, 5.28, center.y))
	body.name = "Jetbridge_TelescopicTunnel"
	body.rotation.y = yaw
	var bridge_floor := _box(parent, Vector3(length + 0.2, 0.24, 3.18), Color(0.31, 0.36, 0.41), Vector3(center.x, 4.12, center.y))
	bridge_floor.rotation.y = yaw
	var roof := _box(parent, Vector3(length + 0.48, 0.22, 3.48), Color(0.22, 0.29, 0.36), Vector3(center.x, 6.55, center.y))
	roof.rotation.y = yaw
	var window_count := clampi(int(floor(length / 6.0)), 2, 8)
	for window_index in range(window_count):
		var along := -length * 0.5 + (float(window_index) + 0.5) * length / float(window_count)
		var window_center := gate_pos + axis * (length * 0.5 + along)
		for side_sign in [-1.0, 1.0]:
			var glass := _box(parent, Vector3(length / float(window_count) * 0.78, 0.88, 0.075), Color(0.15, 0.40, 0.54), Vector3(window_center.x + side.x * side_sign * 1.53, 5.52, window_center.y + side.y * side_sign * 1.53))
			glass.rotation.y = yaw
			glass.name = "Jetbridge_PassengerWindows"
			var mullion := _box(parent, Vector3(0.13, 1.04, 0.13), Color(0.42, 0.49, 0.56), Vector3(window_center.x + side.x * side_sign * 1.56, 5.52, window_center.y + side.y * side_sign * 1.56))
			mullion.rotation.y = yaw
		# Небольшие световые полосы под кромкой крыши.
	var light_material := StandardMaterial3D.new()
	light_material.albedo_color = Color(0.56, 0.78, 0.92)
	light_material.emission_enabled = true
	light_material.emission = Color(0.30, 0.58, 0.86)
	light_material.emission_energy_multiplier = 1.15
	for side_sign in [-1.0, 1.0]:
		var light_strip := _box(parent, Vector3(length * 0.84, 0.055, 0.055), Color(0.56, 0.78, 0.92), Vector3(center.x + side.x * side_sign * 1.58, 6.34, center.y + side.y * side_sign * 1.58))
		light_strip.rotation.y = yaw
		light_strip.material_override = light_material

	# Телескопический нахлёст и ребристая металлическая манжета у самолёта.
	var extension_center := gate_pos + axis * (length * 0.80)
	var extension_band := _box(parent, Vector3(0.38, 2.3, 3.12), Color(0.43, 0.49, 0.55), Vector3(extension_center.x, 5.28, extension_center.y))
	extension_band.rotation.y = yaw
	var docking_center := gate_pos + axis * (length + 2.8)
	var docking_head := _box(parent, Vector3(5.4, 2.5, 3.9), Color(0.58, 0.64, 0.70), Vector3(docking_center.x, 5.25, docking_center.y))
	docking_head.name = "Jetbridge_DockingHead"
	docking_head.rotation.y = yaw
	var docking_roof := _box(parent, Vector3(5.7, 0.24, 4.2), Color(0.20, 0.27, 0.34), Vector3(docking_center.x, 6.62, docking_center.y))
	docking_roof.rotation.y = yaw
	var docking_seal := _box(parent, Vector3(0.25, 2.05, 3.75), Color(0.12, 0.17, 0.22), Vector3(docking_center.x + axis.x * 2.74, 5.20, docking_center.y + axis.y * 2.74))
	docking_seal.rotation.y = yaw

	# Колонна и пара колёс опорной тележки под внешней секцией.
	var support_pos := gate_pos + axis * (length * 0.70)
	var support := _box(parent, Vector3(0.78, 2.65, 0.88), Color(0.48, 0.54, 0.60), Vector3(support_pos.x, 2.95, support_pos.y))
	support.name = "Jetbridge_BogieSupport"
	var support_foot := _box(parent, Vector3(2.5, 0.18, 2.05), Color(0.34, 0.39, 0.44), Vector3(support_pos.x, 0.52, support_pos.y))
	for wheel_offset in [-0.82, 0.82]:
		var wheel_pos: Vector2 = support_pos + axis * float(wheel_offset)
		var wheel := _cyl(parent, 0.48, 0.34, Color(0.09, 0.11, 0.13), Vector3(wheel_pos.x, 0.72, wheel_pos.y), Vector3(90.0, yaw_degrees, 0.0))
		wheel.name = "Jetbridge_BogieWheel"
		var hub := _cyl(parent, 0.18, 0.37, Color(0.56, 0.60, 0.64), Vector3(wheel_pos.x, 0.72, wheel_pos.y), Vector3(90.0, yaw_degrees, 0.0))
		# Hub remains a small metallic insert inside the tyre.
	# Yellow safety strip along the passenger-side docking end.
	var safety_strip := _box(parent, Vector3(4.4, 0.08, 0.13), Color(0.96, 0.73, 0.12), Vector3(docking_center.x + side.x * 1.98, 4.03, docking_center.y + side.y * 1.98))
	safety_strip.rotation.y = yaw

# Периферийные прожекторные мачты по реальным границам перрона.
# Геометрия статична; динамические OmniLight включаются только на средних/высоких настройках.
func _airport_osm_apron_lighting(parent: Node3D, min_bound: Vector2, max_bound: Vector2, apron_center: Vector2) -> void:
	var extent := max_bound - min_bound
	if extent.x < 85.0 or extent.y < 85.0:
		return
	var margin := Vector2(clampf(extent.x * 0.025, 22.0, 42.0), clampf(extent.y * 0.025, 22.0, 42.0))
	var mast_positions: Array[Vector2] = [
		Vector2(min_bound.x - margin.x, min_bound.y - margin.y),
		Vector2(max_bound.x + margin.x, min_bound.y - margin.y),
		Vector2(max_bound.x + margin.x, max_bound.y + margin.y),
		Vector2(min_bound.x - margin.x, max_bound.y + margin.y)
	]
	var head_material := StandardMaterial3D.new()
	head_material.albedo_color = Color(0.77, 0.81, 0.85)
	head_material.metallic = 0.52
	head_material.roughness = 0.38
	var lamp_material := StandardMaterial3D.new()
	lamp_material.albedo_color = Color(0.78, 0.87, 0.94)
	lamp_material.emission_enabled = true
	lamp_material.emission = Color(0.62, 0.77, 0.91)
	lamp_material.emission_energy_multiplier = 0.72
	for mast_index in range(mast_positions.size()):
		var mast_pos := mast_positions[mast_index]
		var toward_apron := apron_center - mast_pos
		if toward_apron.length_squared() < 1.0:
			continue
		var facing := toward_apron.normalized()
		var side := Vector2(-facing.y, facing.x)
		var yaw := atan2(-facing.y, facing.x)
		var pole := _box(parent, Vector3(0.82, 23.0, 0.82), Color(0.42, 0.47, 0.52), Vector3(mast_pos.x, APRON_Y + 11.5, mast_pos.y))
		pole.name = "OSM_ApronFloodlightMast_%d" % mast_index
		var footing := _box(parent, Vector3(3.2, 0.62, 3.2), Color(0.34, 0.38, 0.42), Vector3(mast_pos.x, APRON_Y + 0.32, mast_pos.y))
		var head_support := _box(parent, Vector3(0.34, 1.7, 0.34), Color(0.38, 0.43, 0.48), Vector3(mast_pos.x, APRON_Y + 23.4, mast_pos.y))
		var crossbar_pos := mast_pos + facing * 1.35
		var crossbar := _box(parent, Vector3(6.8, 0.46, 1.0), Color(0.31, 0.37, 0.43), Vector3(crossbar_pos.x, APRON_Y + 24.15, crossbar_pos.y))
		crossbar.rotation.y = yaw
		crossbar.material_override = head_material
		for lamp_index in range(4):
			var lateral := (float(lamp_index) - 1.5) * 1.48
			var lamp_pos := crossbar_pos + side * lateral
			var lamp := _box(parent, Vector3(1.05, 0.42, 0.72), Color(0.82, 0.88, 0.94), Vector3(lamp_pos.x, APRON_Y + 24.12, lamp_pos.y))
			lamp.rotation.y = yaw
			lamp.material_override = lamp_material
		var beacon := _cyl(parent, 0.22, 0.42, Color(0.88, 0.08, 0.045), Vector3(mast_pos.x, APRON_Y + 25.0, mast_pos.y))
		beacon.name = "OSM_ApronObstructionBeacon"
		beacon.add_to_group("airport_tower_beacons")
		beacon.visible = light_k > 0.5 and _tower_beacon_on
		var apron_light := OmniLight3D.new()
		apron_light.name = "OSM_ApronFloodlight_%d" % mast_index
		apron_light.light_color = Color(1.0, 0.88, 0.73)
		apron_light.light_energy = 1.0
		apron_light.omni_range = 88.0
		apron_light.shadow_enabled = false
		apron_light.position = Vector3(crossbar_pos.x, APRON_Y + 23.8, crossbar_pos.y)
		apron_light.visible = light_k > 0.5 and quality >= 2
		apron_light.add_to_group("airport_apron_lights")
		parent.add_child(apron_light)

# всё, что стоит на одной стоянке, — в одном узле: его можно спрятать, когда туда встаёт игрок
func _stand_group(detail: Node3D, first_child: int, stand: Vector2) -> void:
	var group := Node3D.new()
	var items: Array = []
	for i in range(first_child, detail.get_child_count()): items.append(detail.get_child(i))
	detail.add_child(group)
	for c in items:
		detail.remove_child(c); group.add_child(c)
	group.set_meta("stand_pos", stand)
	group.add_to_group("osm_stand")

# ---------- настоящая схема в симуляторе ----------
var _nav_cache: Dictionary = {}
var _route_mesh: MeshInstance3D = null

# данные о стоянке, маршрутах, асфальте и зданиях для симулятора; landing_hd — курс рабочей полосы
func ground_data(airport_id: String, landing_hd: float, role: String) -> Dictionary:
	var entry: Dictionary = {}
	for a in airports:
		if str(a.id) == airport_id: entry = a
	if entry.is_empty() or not _airport_osm_has(airport_id): return {}
	var hd := float(entry.hd)
	var flip := absf(wrapf(landing_hd - hd, -180.0, 180.0)) > 90.0
	var key := airport_id + ("~" if flip else "")
	var data: Dictionary = _nav_cache.get(key, {})
	var len_m := float(entry.len)
	if data.is_empty():
		data = Nav.build(_airport_osm_data(airport_id), AR.DATA.get(airport_id, []), float(entry.lat), float(entry.lon), hd, len_m, flip)
		if data.is_empty(): return {}
		data["id"] = airport_id
		data["flip"] = flip
		_nav_cache[key] = data
		_draw_extra_taxiways(entry.node, data.get("extra", []), data.get("fillets", []), flip, len_m)
	var part: Dictionary = data.get(role, {})
	if part.is_empty(): return {}
	_clear_stand(entry.node, Vector2(part.stand.x, part.stand.z), flip, len_m)
	var out := data.duplicate()
	out.erase("extra")
	out.erase("fillets")
	out.erase("arr" if role == "dep" else "dep")
	out["role"] = role
	return out

func _draw_extra_taxiways(node: Node3D, extra: Array, fillets: Array, flip: bool, len_m: float) -> void:
	if extra.is_empty() and fillets.is_empty(): return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e in extra:
		var a := Vector2(e[0], e[1]); var b := Vector2(e[2], e[3])
		if flip: a = Vector2(len_m - a.x, -a.y); b = Vector2(len_m - b.x, -b.y)
		var dir := (b - a).normalized()
		_line_strip(st, [a - dir * 9.0, b + dir * 9.0], 26.0, 0.29, Color(0.60, 0.62, 0.64))
		_line_strip(st, [a, b], 0.42, 0.367, Color(0.98, 0.78, 0.16))
	for e in fillets:   # скругления поворотов — только асфальт, без разметки
		var a := Vector2(e[0], e[1]); var b := Vector2(e[2], e[3])
		if flip: a = Vector2(len_m - a.x, -a.y); b = Vector2(len_m - b.x, -b.y)
		var dir := (b - a).normalized()
		_line_strip(st, [a - dir * 4.0, b + dir * 4.0], 24.0, 0.286, Color(0.60, 0.62, 0.64))
	var mesh := st.commit()
	var mi := MeshInstance3D.new(); mi.mesh = mesh
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/airport_ground.gdshader")
	gm.set_shader_parameter("detail", load("res://assets/tex/asphalt.jpg"))
	gm.set_shader_parameter("concrete_detail", load("res://assets/tex/concrete.jpg"))
	mesh.surface_set_material(0, gm)
	ground_mats.append(gm)
	node.add_child(mi)

# убираем чужой борт, трап и технику с места, куда ставим игрока
func _clear_stand(node: Node3D, stand: Vector2, flip: bool, len_m: float) -> void:
	var local := Vector2(len_m - stand.x, -stand.y) if flip else stand
	var detail = node.get_meta("airport_detail_root", null)
	if detail == null: return
	for c in detail.get_children():
		if c.is_in_group("osm_stand") and (c.get_meta("stand_pos") as Vector2).distance_to(local) < 62.0:
			c.visible = false

# зелёная линия на асфальте: куда рулить
func show_taxi_route(info: Dictionary) -> void:
	var pts: Array = info.get("pts", [])
	var node: Node3D = null
	for a in airports:
		if str(a.id) == str(info.get("id", "")): node = a.node
	if node == null or pts.size() < 2:
		if is_instance_valid(_route_mesh): _route_mesh.visible = false
		return
	if not is_instance_valid(_route_mesh) or _route_mesh.get_parent() != node:
		if is_instance_valid(_route_mesh): _route_mesh.queue_free()
		_route_mesh = MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.15, 1.0, 0.35)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_route_mesh.material_override = mat
		_route_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(_route_mesh)
	var flip := bool(info.get("flip", false))
	var len_m := float(info.get("len", 0.0))
	var line: Array[Vector2] = []
	for p in pts:
		line.append(Vector2(len_m - float(p[0]), -float(p[1])) if flip else Vector2(float(p[0]), float(p[1])))
	# штрихи по 4 м через 4 м, не дальше 700 м вперёд
	var verts := PackedVector3Array()
	var run := 0.0
	for i in range(line.size() - 1):
		var a := line[i]; var b := line[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.05: continue
		var dir := (b - a) / seg
		var side := Vector2(-dir.y, dir.x) * 0.55
		var at := 0.0
		while at < seg and run < 700.0:
			var phase := fmod(run, 8.0)
			var step := minf(seg - at, (4.0 - phase) if phase < 4.0 else (8.0 - phase))
			step = maxf(step, 0.05)
			if phase < 4.0 and run > 6.0:
				var p0 := a + dir * at; var p1 := a + dir * (at + step)
				for q in [p0 + side, p0 - side, p1 - side, p0 + side, p1 - side, p1 + side]:
					verts.append(Vector3(q.x, 0.47, q.y))
			at += step; run += step
	if verts.is_empty():
		_route_mesh.visible = false
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_route_mesh.mesh = mesh
	_route_mesh.visible = true

func _airport_osm_details(parent: Node3D, airport_id: String, origin_lat: float, origin_lon: float, airport_hd: float) -> void:
	var layout: Dictionary = _airport_osm_data(airport_id)
	var detail := Node3D.new()
	detail.name = "OpenStreetMapAirportLayout_" + airport_id
	detail.add_to_group("det")
	parent.add_child(detail)
	parent.set_meta("airport_detail_root", detail)
	_airport_osm_taxiway_lights(detail, layout, origin_lat, origin_lon, airport_hd)
	await get_tree().process_frame
	_airport_osm_holding_lights(detail, layout, origin_lat, origin_lon, airport_hd)
	await get_tree().process_frame
	var pr: Dictionary = AP.P.get(airport_id, {})
	var terminal_color := Color.html(str(pr.get("tc", "d5dce2")))
	var apron_center := Vector2.ZERO
	var apron_min := Vector2(INF, INF)
	var apron_max := Vector2(-INF, -INF)
	var apron_points := 0
	for apron_ring in layout.get("aprons", []):
		for coordinate in apron_ring:
			var apron_point := _airport_ll_to_local(float(coordinate[1]), float(coordinate[0]), origin_lat, origin_lon, airport_hd)
			apron_center += apron_point
			apron_min = Vector2(minf(apron_min.x, apron_point.x), minf(apron_min.y, apron_point.y))
			apron_max = Vector2(maxf(apron_max.x, apron_point.x), maxf(apron_max.y, apron_point.y))
			apron_points += 1
	if apron_points > 0:
		apron_center /= float(apron_points)
		_airport_osm_apron_lighting(detail, apron_min, apron_max, apron_center)
	var terminal_centers: Array[Vector2] = []
	for row in layout.get("terminals", []):
		var center := _airport_osm_building(detail, row, origin_lat, origin_lon, airport_hd, true, terminal_color, apron_center)
		if center != Vector2.ZERO:
			terminal_centers.append(center)
			if not str(row[0]).is_empty():
				var terminal_label := Label3D.new()
				terminal_label.text = str(row[0]).to_upper()
				terminal_label.font_size = 34
				terminal_label.pixel_size = 0.025
				terminal_label.modulate = Color(0.92, 0.96, 1.0)
				terminal_label.outline_size = 5
				terminal_label.position = Vector3(center.x, float(row[1]) + 2.0, center.y)
				detail.add_child(terminal_label)
	await get_tree().process_frame
	for row in layout.get("hangars", []):
		_airport_osm_building(detail, row, origin_lat, origin_lon, airport_hd, false, terminal_color, apron_center)
	await get_tree().process_frame
	# До шести самолётов ставим в центры настоящих стояночных позиций, ориентируя нос к терминалу.
	var parking: Array = layout.get("parking", [])
	var detail_level := clampi(quality, 0, 3)
	var parked_budget: int = [3, 4, 6, 8][detail_level]
	var jetbridge_budget: int = [2, 3, 5, 8][detail_level]
	var parked_count := mini(parked_budget, parking.size())
	var plane_types: Array[String] = ["A320", "B737", "CRJ200", "A321", "A330", "B787", "A350", "B767"]
	var service_gate_rows: Array = layout.get("gates", [])
	for i in range(parked_count):
		var pick_index := int(floor((float(i) + 0.5) * float(parking.size()) / float(parked_count)))
		var parking_row: Array = parking[pick_index]
		var coords: Array = parking_row[1]
		if coords.is_empty():
			continue
		var center_ll := Vector2.ZERO
		for coord in coords:
			center_ll += Vector2(float(coord[0]), float(coord[1]))
		center_ll /= float(coords.size())
		var stand := _airport_ll_to_local(center_ll.y, center_ll.x, origin_lat, origin_lon, airport_hd)
		var target := Vector2(stand.x, stand.y + 1.0)
		var best_distance := INF
		for tc in terminal_centers:
			var distance := stand.distance_to(tc)
			if distance < best_distance:
				best_distance = distance
				target = tc
		var direction := target - stand
		# OSM parking_position ways carry a real stand centerline; keep aircraft aligned to it.
		if coords.size() >= 2:
			var first_coord: Array = coords[0]
			var last_coord: Array = coords[coords.size() - 1]
			var stand_start := _airport_ll_to_local(float(first_coord[1]), float(first_coord[0]), origin_lat, origin_lon, airport_hd)
			var stand_finish := _airport_ll_to_local(float(last_coord[1]), float(last_coord[0]), origin_lat, origin_lon, airport_hd)
			var mapped_axis := stand_finish - stand_start
			if mapped_axis.length_squared() > 1.0:
				mapped_axis = mapped_axis.normalized()
				if direction.length_squared() > 1.0 and mapped_axis.dot(direction) < 0.0:
					mapped_axis = -mapped_axis
				direction = mapped_axis
		if direction.length_squared() < 1.0:
			direction = Vector2(0.0, 1.0)
		var yaw := rad_to_deg(atan2(-direction.x, -direction.y))
		var stand_side := Vector2(-direction.y, direction.x)
		var stand_mark_position := stand + stand_side * 36.0
		var model_id := plane_types[posmod(abs(hash(airport_id)) + i * 3, plane_types.size())]
		var first_child := detail.get_child_count()
		parked_plane(detail, model_id, Vector3(stand.x, 0.0, stand.y), yaw, APRON_Y)
		if i < 2:
			var nearest_gate := Vector2.ZERO
			var nearest_gate_distance := INF
			for service_gate in service_gate_rows:
				var service_gate_pos := _airport_ll_to_local(float(service_gate[2]), float(service_gate[1]), origin_lat, origin_lon, airport_hd)
				var service_gate_distance := stand.distance_to(service_gate_pos)
				if service_gate_distance < nearest_gate_distance:
					nearest_gate_distance = service_gate_distance
					nearest_gate = service_gate_pos
			_airport_osm_service_equipment(detail, stand, direction, float(MODEL_LEN[model_id]), nearest_gate, nearest_gate_distance < 125.0)
		var stand_ref := str(parking_row[0]).strip_edges()
		if not stand_ref.is_empty():
			var stand_label := Label3D.new()
			stand_label.name = "StandLabel_" + stand_ref.validate_node_name()
			stand_label.text = stand_ref.to_upper()
			stand_label.font_size = 28
			stand_label.pixel_size = 0.019
			stand_label.modulate = Color(0.96, 0.97, 0.99)
			stand_label.outline_size = 5
			stand_label.outline_modulate = Color(0.06, 0.08, 0.11)
			stand_label.rotation.y = deg_to_rad(yaw)
			stand_label.position = Vector3(stand_mark_position.x, 1.8, stand_mark_position.y)
			detail.add_child(stand_label)
			# Номер стоянки также нанесён на покрытие перрона как плоская разметка.
			var painted_stand := Label3D.new()
			painted_stand.name = "StandPaint_" + stand_ref.validate_node_name()
			painted_stand.text = stand_ref.to_upper()
			painted_stand.font_size = 34
			painted_stand.pixel_size = 0.032
			painted_stand.modulate = Color(0.94, 0.95, 0.91)
			painted_stand.outline_size = 3
			painted_stand.outline_modulate = Color(0.12, 0.13, 0.14)
			painted_stand.rotation_degrees = Vector3(-90.0, yaw, 0.0)
			painted_stand.position = Vector3(stand_mark_position.x, APRON_Y + 0.035, stand_mark_position.y)
			detail.add_child(painted_stand)
		_stand_group(detail, first_child, stand)
	# Маркеры настоящих выходов на посадку, с ограничением для мобильной производительности.
	var gates: Array = layout.get("gates", [])
	var jetbridge_count := 0
	var gate_step := maxi(1, int(ceil(float(gates.size()) / 30.0)))
	for i in range(0, gates.size(), gate_step):
		var gate: Array = gates[i]
		if str(gate[0]).is_empty():
			continue
		var gp := _airport_ll_to_local(float(gate[2]), float(gate[1]), origin_lat, origin_lon, airport_hd)
		var gate_pad := _cyl(detail, 1.45, 0.16, Color(0.13, 0.20, 0.27), Vector3(gp.x, 0.48, gp.y))
		var gate_board := _box(detail, Vector3(4.8, 1.8, 0.24), Color(0.035, 0.16, 0.25), Vector3(gp.x, 2.3, gp.y))
		var gate_label := Label3D.new()
		gate_label.text = "GATE " + str(gate[0])
		gate_label.font_size = 30
		gate_label.pixel_size = 0.020
		gate_label.modulate = Color(1.0, 0.84, 0.38)
		gate_label.outline_size = 5
		gate_label.position = Vector3(gp.x, 2.25, gp.y - 0.14)
		detail.add_child(gate_label)
		# Подвижный телетрап показывается только у ворот, рядом с которыми есть реальная стоянка.
		if jetbridge_count < jetbridge_budget and not parking.is_empty():
			var nearest_stand: Vector2 = Vector2.ZERO
			var nearest_stand_distance: float = INF
			for stand_candidate in parking:
				var candidate_coords: Array = stand_candidate[1]
				if candidate_coords.is_empty():
					continue
				var candidate_ll := Vector2.ZERO
				for candidate_coord in candidate_coords:
					candidate_ll += Vector2(float(candidate_coord[0]), float(candidate_coord[1]))
				candidate_ll /= float(candidate_coords.size())
				var candidate_stand := _airport_ll_to_local(candidate_ll.y, candidate_ll.x, origin_lat, origin_lon, airport_hd)
				var candidate_distance := gp.distance_to(candidate_stand)
				if candidate_distance < nearest_stand_distance:
					nearest_stand_distance = candidate_distance
					nearest_stand = candidate_stand
			if nearest_stand_distance >= 18.0 and nearest_stand_distance <= 125.0:
				var bridge_first := detail.get_child_count()
				_airport_osm_jetbridge(detail, gp, nearest_stand)
				_stand_group(detail, bridge_first, nearest_stand)
				jetbridge_count += 1
	# Real taxiway references become compact blue/yellow edge signs, limited to unique IDs.
	var signed_refs: Dictionary = {}
	var taxiway_sign_count := 0
	for taxiway_row in layout.get("taxiways", []):
		var taxiway_ref := str(taxiway_row[0]).strip_edges()
		if taxiway_ref.is_empty() or signed_refs.has(taxiway_ref) or taxiway_sign_count >= 14:
			continue
		signed_refs[taxiway_ref] = true
		var taxiway_coords: Array = taxiway_row[3]
		if taxiway_coords.size() < 2:
			continue
		var mid_index := int(taxiway_coords.size() / 2)
		var ta := _airport_ll_to_local(float(taxiway_coords[maxi(0, mid_index - 1)][1]), float(taxiway_coords[maxi(0, mid_index - 1)][0]), origin_lat, origin_lon, airport_hd)
		var tb := _airport_ll_to_local(float(taxiway_coords[mid_index][1]), float(taxiway_coords[mid_index][0]), origin_lat, origin_lon, airport_hd)
		var direction := (tb - ta).normalized()
		if direction.length_squared() < 0.01:
			continue
		var normal := Vector2(-direction.y, direction.x)
		var sign_pos := (ta + tb) * 0.5 + normal * 19.0
		var sign_yaw := atan2(-direction.y, direction.x)
		var sign_board := _box(detail, Vector3(4.4, 1.55, 0.18), Color(0.035, 0.18, 0.11), Vector3(sign_pos.x, 2.3, sign_pos.y))
		sign_board.rotation.y = sign_yaw
		var sign_label := Label3D.new()
		sign_label.text = taxiway_ref.to_upper()
		sign_label.font_size = 34
		sign_label.pixel_size = 0.020
		sign_label.modulate = Color(0.98, 0.84, 0.28)
		sign_label.outline_size = 5
		sign_label.position = Vector3(sign_pos.x, 2.25, sign_pos.y)
		detail.add_child(sign_label)
		taxiway_sign_count += 1
	# Ветровые рукава с OSM-точек и простая диспетчерская башня возле реального терминала.
	for windsock in layout.get("windsocks", []):
		var wp := _airport_ll_to_local(float(windsock[1]), float(windsock[0]), origin_lat, origin_lon, airport_hd)
		_cyl(detail, 0.12, 7.0, Color(0.78, 0.80, 0.84), Vector3(wp.x, 3.5, wp.y))
		_box(detail, Vector3(2.6, 0.6, 0.6), Color(1.0, 0.46, 0.12), Vector3(wp.x + 1.0, 7.1, wp.y))
	var tower_center := Vector2(0.0, 260.0)
	if not terminal_centers.is_empty():
		tower_center = terminal_centers[0] + Vector2(72.0, 48.0)
	var tower_style := str(pr.get("tw", "std"))
	_tower(detail, tower_style, Vector3(tower_center.x, 0.0, tower_center.y))
	# Обязательная видимая атрибуция OSM на самой аэродромной сцене.
	var attribution := Label3D.new()
	attribution.text = "© OPENSTREETMAP CONTRIBUTORS  ·  ODbL 1.0"
	attribution.font_size = 22
	attribution.pixel_size = 0.016
	attribution.modulate = Color(0.84, 0.88, 0.92)
	attribution.outline_size = 4
	attribution.position = Vector3(tower_center.x + 24.0, 2.0, tower_center.y + 24.0)
	detail.add_child(attribution)

func _airport_profile(n: Node3D, id: String, len: float) -> void:
	var pr: Dictionary = AP.P.get(id, {})
	# Every real runway, including the primary one, uses its two published threshold coordinates.
	# Template runway lights remain only for non-catalogue/demo locations.
	if AR.DATA.has(id):
		var rows: Array = AR.DATA[id]
		for row_index in range(rows.size()):
			var row: Array = rows[row_index]
			_real_secondary_runway_lights(n, row, float(n.get_meta("airport_origin_lat", 0.0)), float(n.get_meta("airport_origin_lon", 0.0)), float(n.get_meta("airport_heading", 0.0)), row_index)
	else:
		var light_index := 0
		for runway_profile in pr.get("rw", []):
			var rl := float(runway_profile[1])
			var rot := float(runway_profile[3])
			var holder := Node3D.new()
			holder.position = Vector3(len * 0.5 + float(runway_profile[2]), 0.03 * (1.0 + float(light_index)), float(runway_profile[0]))
			holder.rotation_degrees = Vector3(0, -rot, 0)
			n.add_child(holder)
			var runway_instance := MeshInstance3D.new()
			runway_instance.mesh = _rwy_mesh(rl)
			runway_instance.position = Vector3(-rl * 0.5, 0, 0)
			holder.add_child(runway_instance)
			_profile_runway_lights(holder, rl)
			light_index += 1
	var ex: Array = pr.get("ex", [])
	var dz := 73.0 if len >= 3600.0 else -27.0
	if "beach" in ex:
		_box(n, Vector3(150, 0.3, 260), Color(0.93, 0.85, 0.62), Vector3(-85, 0.25, 0))
		_box(n, Vector3(320, 0.2, 520), Color(0.1, 0.45, 0.68), Vector3(-320, 0.22, 0))
		var rnd := RandomNumberGenerator.new(); rnd.seed = 77
		for i in range(18):
			var bp := Vector3(rnd.randf_range(-150.0, -20.0), 0.0, rnd.randf_range(-110.0, 110.0))
			var ucs: Array = [Color(0.9, 0.2, 0.2), Color(0.2, 0.5, 0.9), Color(0.95, 0.8, 0.2), Color(0.95, 0.95, 0.95)]
			var uc: Color = ucs[i % 4]
			var cm := CylinderMesh.new(); cm.top_radius = 0.1; cm.bottom_radius = 1.8; cm.height = 0.8; cm.radial_segments = 8
			var um := MeshInstance3D.new(); um.mesh = cm; um.material_override = _m(uc); um.position = bp + Vector3(0, 2.4, 0); n.add_child(um)
			_cyl(n, 0.05, 2.4, Color(0.8, 0.8, 0.8), bp + Vector3(0, 1.2, 0)); _box(n, Vector3(0.5, 1.6, 0.4), Color(0.8, 0.6, 0.45), bp + Vector3(1.4, 0.8, 0.6))
	if "road" in ex:
		var rx := len * 0.62
		_box(n, Vector3(14, 0.1, 180), Color(0.12, 0.12, 0.14), Vector3(rx, 0.43, 55))
		for i in range(10): _box(n, Vector3(0.4, 0.05, 6), Color(0.95, 0.95, 0.95), Vector3(rx, 0.5, -30 + i * 16.0))
		for cz in [-3.0, 20.0, 75.0, 120.0]:
			var cc: Array = [Color(0.8, 0.15, 0.15), Color(0.2, 0.3, 0.7), Color(0.9, 0.9, 0.9)]
			_box(n, Vector3(4.2, 1.5, 1.8), cc[int(cz) % 3] as Color, Vector3(rx + (2.5 if cz > 40.0 else -2.5), 0.9, cz))
	if "jewel" in ex:
		var sm := SphereMesh.new(); sm.radius = 46.0; sm.height = 92.0; sm.radial_segments = 24; sm.rings = 12
		var sp := MeshInstance3D.new(); sp.mesh = sm; sp.material_override = _m(Color(0.7, 0.9, 0.95), 0.35); sp.position = Vector3(len * 0.30 - 120.0, 0, 300.0 + dz + 20.0); n.add_child(sp)
		for i in range(8):
			var a := TAU * float(i) / 8.0
			var ct := CylinderMesh.new(); ct.top_radius = 0.3; ct.bottom_radius = 4.0; ct.height = 10.0
			var cm2 := MeshInstance3D.new(); cm2.mesh = ct; cm2.material_override = _m(Color(0.1, 0.45, 0.2)); cm2.position = sp.position + Vector3(cos(a) * 20.0, 5.0, sin(a) * 20.0); n.add_child(cm2)
	if "theme" in ex:
		var tp := Vector3(len * 0.30 + len * 0.15, 0, 300.0 + dz - 60.0)
		_cyl(n, 17.0, 3.0, Color(0.93, 0.94, 0.96), tp + Vector3(0, 31, 0)); _cyl(n, 8.0, 5.0, Color(0.3, 0.4, 0.5), tp + Vector3(0, 34.5, 0))
		for lx in [-1.0, 1.0]:
			for lz in [-1.0, 1.0]:
				var lg := _box(n, Vector3(1.6, 34.0, 1.6), Color(0.9, 0.92, 0.95), tp + Vector3(float(lx) * 9.0, 15.0, float(lz) * 9.0)); lg.rotation_degrees = Vector3(float(lz) * 14.0, 0, -float(lx) * 14.0)

func _local(lat: float, lon: float, clat: float, clon: float) -> Vector2:
	return Vector2((lon - clon) * 111320.0 * cos(deg_to_rad(lat)), (clat - lat) * 110574.0)

# Mobile performance release build; visual assets and flight physics remain unchanged.
# ---------- кадр ----------
var rain_fx: CPUParticles3D
var lightning_node: MeshInstance3D
var lightning_material: StandardMaterial3D
var lightning_timer := 0.0
var flash_t := -10.0
var base_amb := 1.0
var _last_weather_wet := -1.0
var _last_ground_wetness := -1.0
var _last_weather_snow := -1.0
var _last_weather_fog := -1.0
var _last_weather_fog_color := Color(-1, -1, -1, -1)
var _last_rain_amount := -1
var _last_rain_active := false
var _last_snow_active := false
var _last_dust_active := false
var water_spray_fx: Array[CPUParticles3D] = []
var water_spray_owner: Node3D

func _lightning_add_segment(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float) -> void:
	var delta := Vector2(b.x - a.x, b.y - a.y)
	if delta.length_squared() < 0.0001: return
	var side := Vector3(-delta.y, delta.x, 0.0).normalized() * width
	mesh.surface_add_vertex(a + side)
	mesh.surface_add_vertex(a - side)
	mesh.surface_add_vertex(b + side)
	mesh.surface_add_vertex(b + side)
	mesh.surface_add_vertex(a - side)
	mesh.surface_add_vertex(b - side)

func _spawn_lightning() -> void:
	if cam == null or not is_instance_valid(cam): return
	if lightning_node == null or not is_instance_valid(lightning_node):
		lightning_node = MeshInstance3D.new()
		lightning_node.name = "StormLightning"
		lightning_material = StandardMaterial3D.new()
		lightning_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lightning_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lightning_material.albedo_color = Color(0.78, 0.88, 1.0, 0.96)
		lightning_material.emission_enabled = true
		lightning_material.emission = Color(0.46, 0.70, 1.0)
		lightning_material.emission_energy_multiplier = 6.0
		lightning_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		lightning_node.material_override = lightning_material
		lightning_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cam.add_child(lightning_node)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := -randf_range(1050.0, 1550.0)
	var x := randf_range(-210.0, 210.0)
	var y := randf_range(230.0, 390.0)
	var point := Vector3(x, y, z)
	var path: Array[Vector3] = [point]
	for i in range(7):
		point += Vector3(randf_range(-48.0, 48.0), -randf_range(42.0, 76.0), randf_range(-8.0, 8.0))
		path.append(point)
	for i in range(path.size() - 1):
		_lightning_add_segment(mesh, path[i], path[i + 1], 2.1 if i < 5 else 1.35)
		if i == 2 or i == 4:
			var branch := path[i]
			var branch_end := branch + Vector3(randf_range(-95.0, 95.0), -randf_range(65.0, 120.0), randf_range(-12.0, 12.0))
			var branch_mid := branch.lerp(branch_end, 0.52) + Vector3(randf_range(-14.0, 14.0), randf_range(-12.0, 12.0), 0.0)
			_lightning_add_segment(mesh, branch, branch_mid, 1.35)
			_lightning_add_segment(mesh, branch_mid, branch_end, 0.9)
	mesh.surface_end()
	lightning_node.mesh = mesh
	lightning_node.visible = true
	lightning_timer = 0.22 + randf_range(0.0, 0.08)

func _weather_fx(s: Dictionary) -> void:
	var wx: Dictionary = s.get("wx", {})
	set_season(int(wx.get("season", 0)))
	var vis := float(wx.get("vis", 10000.0)); var rain := float(wx.get("rain", 0.0))
	var fog_amount := clampf(float(wx.get("fog", 0.0)), 0.0, 1.0)
	var snow_amount := clampf(float(wx.get("snow", 0.0)), 0.0, 1.0)
	set_cloud_cover(clampf(float(wx.get("cloud", 0.35)), 0.05, 1.0))
	if fog_amount > 0.001: vis = minf(vis, lerpf(10000.0, 520.0, fog_amount))
	var wind_speed := maxf(0.0, float(wx.get("spd", 0.0)) + float(wx.get("gust", 0.0)) * 0.25)
	var wind_from := deg_to_rad(float(wx.get("dir", 0.0)))
	var wind_to := Vector2(sin(wind_from + PI), -cos(wind_from + PI))
	var storminess := maxf(clampf(float(wx.get("storm", 0.0)), 0.0, 1.0), clampf((rain - 0.76) / 0.24, 0.0, 1.0))
	var cloud_drift := clampf(wind_speed * 0.00018, 0.00015, 0.007)
	for cloud_material in clouds:
		(cloud_material as ShaderMaterial).set_shader_parameter("wind_dir", wind_to)
		(cloud_material as ShaderMaterial).set_shader_parameter("drift_speed", cloud_drift)
		(cloud_material as ShaderMaterial).set_shader_parameter("storm", storminess)
	var fxd: Dictionary = s.get("fx", {})
	var tb := float(fxd.get("turb", 0.0))
	if tb > 0.3: rain = maxf(rain, clampf(tb / 1.6, 0.0, 1.0)); vis = minf(vis, 3500.0 / maxf(tb, 0.6))
	var fog_density := maxf(0.00003, 2.6 / vis if vis < 9000.0 else 0.00003)
	var fog_color := base_fog.lerp(Color(0.62, 0.66, 0.7), 0.5) if vis < 9000.0 else base_fog
	fog_color = fog_color.lerp(Color(0.42, 0.48, 0.58), storminess * 0.48)
	if absf(fog_density - _last_weather_fog) > 0.000001:
		env.fog_density = fog_density
		_last_weather_fog = fog_density
	if not fog_color.is_equal_approx(_last_weather_fog_color):
		env.fog_light_color = fog_color
		_last_weather_fog_color = fog_color

	if rain_fx == null:
		rain_fx = CPUParticles3D.new(); rain_fx.amount = 700; rain_fx.lifetime = 0.8; rain_fx.preprocess = 0.8; rain_fx.emitting = false
		rain_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; rain_fx.emission_box_extents = Vector3(30, 1, 30)
		rain_fx.direction = Vector3(0.15, -1, 0); rain_fx.spread = 3.0; rain_fx.initial_velocity_min = 38.0; rain_fx.initial_velocity_max = 46.0; rain_fx.gravity = Vector3.ZERO
		var qm := QuadMesh.new(); qm.size = Vector2(0.02, 0.9)
		var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.8, 0.85, 0.95, 0.35); rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; rm.cull_mode = BaseMaterial3D.CULL_DISABLED
		qm.material = rm; rain_fx.mesh = qm; rain_fx.position = Vector3(0, 14, -8); rain_fx.local_coords = false; rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cam.add_child(rain_fx)
	# Капли наклоняются по фактическому направлению ветра, а скорость усиливается порывами.
	var rain_wind := clampf(wind_speed * 0.22, 0.0, 8.0)
	rain_fx.direction = Vector3(wind_to.x * 0.30, -1.0, wind_to.y * 0.30).normalized()
	rain_fx.initial_velocity_min = 36.0 + rain_wind * 0.75
	rain_fx.initial_velocity_max = 44.0 + rain_wind
	rain_fx.spread = lerpf(2.0, 8.0, clampf(wind_speed / 28.0, 0.0, 1.0))
	var wetness := clampf(rain * 1.4, 0.0, 1.0)
	if absf(wetness - _last_weather_wet) > 0.002:
		mat.set_shader_parameter("wet", wetness)
		_last_weather_wet = wetness

	# Молния видна на горизонте короткой вспышкой; генерация геометрии редкая,
	# поэтому дополнительные вершины не создаются в обычную погоду.
	flash_t -= get_process_delta_time()
	lightning_timer = maxf(0.0, lightning_timer - get_process_delta_time())
	if lightning_timer <= 0.0 and lightning_node != null and is_instance_valid(lightning_node):
		lightning_node.visible = false
	if storminess > 0.48 and flash_t < -3.2 and randf() < 0.014 + storminess * 0.022:
		flash_t = 0.11 + randf() * 0.13
		_spawn_lightning()
	var fl := clampf(flash_t / 0.12, 0.0, 1.0) if flash_t > 0.0 else 0.0
	fl = maxf(fl, clampf(float(fxd.get("flash", 0.0)), 0.0, 1.0))
	# Перед грозовой вспышкой не меняем яркость солнца: затемняется только рассеянный свет.
	env.ambient_light_energy = base_amb * lerpf(1.0, 0.74, storminess) + fl * 2.2

	var snowing := ("--snow" in _user_args) or (snow_amount > 0.08 and rain > 0.08 and float(wx.get("temp", 14.0)) <= 0.0)
	var snow_cover := 0.30 * snow_amount if snowing else (0.06 if current_season == 2 else 0.0)
	var ground_wetness := clampf(rain * 1.5, 0.0, 1.0)
	if absf(ground_wetness - _last_ground_wetness) > 0.002 or absf(snow_cover - _last_weather_snow) > 0.001:
		for gm in ground_mats:
			if is_instance_valid(gm):
				(gm as ShaderMaterial).set_shader_parameter("wetness", ground_wetness)
				(gm as ShaderMaterial).set_shader_parameter("snow_cover", snow_cover)
		_last_ground_wetness = ground_wetness
	_last_weather_snow = snow_cover
	var rain_active := rain > 0.1 and not snowing
	if rain_active != _last_rain_active: rain_fx.emitting = rain_active; _last_rain_active = rain_active
	var rain_amount := int(300 + 700 * rain)
	if rain_amount != _last_rain_amount: rain_fx.amount = rain_amount; _last_rain_amount = rain_amount
	# Снег доступен на всех пресетах: на обычных настройках используется облегчённое число частиц.
	var snow_particle_count := int((700 if ultra_on else 180) * clampf(0.25 + snow_amount * 0.75, 0.25, 1.0))
	if snow_fx == null:
		snow_fx = _particles("res://shaders/packs/airport_atmosphere_pack_06/snow_weather_particles.gdshader", snow_particle_count, 9.0, 0.14, Color(1, 1, 1, 0.9))
	elif snow_fx.amount != snow_particle_count:
		snow_fx.amount = snow_particle_count
	if snowing != _last_snow_active: snow_fx.emitting = snowing; _last_snow_active = snowing
	var snow_material := snow_fx.process_material as ShaderMaterial
	if snow_material != null:
		snow_material.set_shader_parameter("wind_direction", Vector3(wind_to.x, 0.0, wind_to.y))
		snow_material.set_shader_parameter("wind_strength", clampf(wind_speed * 0.12, 0.0, 5.0))
		snow_material.set_shader_parameter("fall_speed", clampf(1.35 + wind_speed * 0.025, 1.35, 2.8))
	if ultra_on:
		if dust_fx == null: dust_fx = _particles("res://shaders/packs/airport_atmosphere_pack_06/windblown_dust_particles.gdshader", 250, 6.0, 0.25, Color(0.72, 0.64, 0.5, 0.25))
		var dust_active := float(wx.get("spd", 0.0)) > 12.0 and rain < 0.1 and not snowing
		if dust_active != _last_dust_active: dust_fx.emitting = dust_active; _last_dust_active = dust_active
	elif dust_fx != null and dust_fx.emitting:
		dust_fx.emitting = false
		_last_dust_active = false

func _water_spray_tick(s: Dictionary) -> void:
	if plane == null or plc.is_empty(): return
	if water_spray_owner != plane or water_spray_fx.size() != 2:
		water_spray_fx.clear()
		water_spray_owner = plane
		for side in [-1.0, 1.0]:
			var spray := CPUParticles3D.new()
			spray.name = "MainWheelWaterSpray_%s" % ("L" if side < 0.0 else "R")
			spray.amount = 76
			spray.lifetime = 0.62
			spray.preprocess = 0.18
			spray.local_coords = true
			spray.emitting = false
			spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			spray.emission_box_extents = Vector3(0.28, 0.07, 0.22)
			spray.direction = Vector3(0.0, 0.42, 1.0).normalized()
			spray.spread = 19.0
			spray.initial_velocity_min = 3.0
			spray.initial_velocity_max = 7.0
			spray.gravity = Vector3(0.0, -3.2, 0.0)
			spray.damping_min = 1.0
			spray.damping_max = 2.2
			spray.scale_amount_min = 0.45
			spray.scale_amount_max = 1.35
			var quad := QuadMesh.new()
			quad.size = Vector2(0.38, 0.24)
			var water_mat := StandardMaterial3D.new()
			water_mat.albedo_color = Color(0.68, 0.82, 0.92, 0.38)
			water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			water_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			water_mat.vertex_color_use_as_albedo = true
			water_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			quad.material = water_mat
			spray.mesh = quad
			var ramp := Gradient.new()
			ramp.colors = PackedColorArray([Color(0.76, 0.88, 0.98, 0.0), Color(0.65, 0.79, 0.91, 0.38), Color(0.86, 0.93, 1.0, 0.0)])
			ramp.offsets = PackedFloat32Array([0.0, 0.28, 1.0])
			spray.color_ramp = ramp
			spray.position = Vector3(side * float(plc.mx), float(plc.gnd) + 0.25, float(plc.mz))
			plane.add_child(spray)
			water_spray_fx.append(spray)
	var wx: Dictionary = s.get("wx", {})
	var rain := clampf(float(wx.get("rain", 0.0)), 0.0, 1.0)
	var snow := clampf(float(wx.get("snow", 0.0)), 0.0, 1.0)
	var snowing := snow > 0.08 and float(wx.get("temp", 14.0)) <= 0.0
	var on_ground := bool(s.get("onGround", false))
	var speed := maxf(0.0, float(s.get("v", 0.0)))
	var gear_down := float(s.get("gear", 1.0)) > 0.45
	var active := on_ground and gear_down and speed > 6.0 and rain > 0.14 and not snowing
	for spray in water_spray_fx:
		if not is_instance_valid(spray): continue
		spray.emitting = active
		if active:
			spray.initial_velocity_min = 2.5 + speed * 0.10
			spray.initial_velocity_max = 4.5 + speed * 0.17
			spray.spread = lerpf(14.0, 27.0, clampf(speed / 75.0, 0.0, 1.0))
			spray.amount = int(48.0 + rain * 36.0)

var tcas_ac: Node3D
# встречный борт (событие TCAS): летит навстречу по курсу на заданной дистанции/превышении
func _tcas_tick(s: Dictionary) -> void:
	var t: Variant = s.get("tcas", null)
	if t == null and "--tcas" in _user_args: t = {"d": 450.0, "dh": 25.0}
	if t == null:
		if tcas_ac: tcas_ac.visible = false
		return
	if tcas_ac == null:
		var ps: PackedScene = load("res://assets/planes/A320_nologo.glb") as PackedScene
		if ps == null: return
		tcas_ac = Node3D.new(); add_child(tcas_ac)
		var inst: Node3D = ps.instantiate() as Node3D; inst.rotation_degrees = Vector3(0, MODEL_YAW, 0)
		tcas_ac.add_child(inst)
		var lt := OmniLight3D.new(); lt.light_color = Color(1, 0.2, 0.2); lt.omni_range = 60.0; lt.position = Vector3(0, 6, 0); tcas_ac.add_child(lt)
	tcas_ac.visible = true
	var hr := deg_to_rad(float(s.hdg)); var d := float((t as Dictionary).d)
	tcas_ac.position = plane.position + Vector3(sin(hr), 0, -cos(hr)) * d + Vector3(0, float((t as Dictionary).dh), 0)
	tcas_ac.rotation = Vector3(0, -(hr + PI), 0)

# [build] User-approved APK release trigger; no gameplay change.
# ---- истребители-перехватчики (событие «ПЕРЕХВАТ»): два самолёта идут строем у крыльев
var fighters: Array = []
var tracers: Array = []
# настоящие модели истребителей: имя, длина в метрах, центр модели (x,y,z), масштаб, носом вдоль +X
const FIGHTERS := {
	"su57": [Vector3(-0.573, 2.796, 0.0), 1.0],
	"typhoon": [Vector3(27.382, 5.576, 0.0), 0.1],
	"f16": [Vector3(25.935, 7.028, 0.0), 0.0996],
	"mig31": [Vector3(0.522, 0.022, 0.0), 9.94],
}
func _fighter_mesh(kind: String) -> Node3D:
	var f := Node3D.new()
	var d: Array = FIGHTERS[kind]
	var inst: Node3D = (load("res://assets/fighters/%s.glb" % kind) as PackedScene).instantiate()
	var k: float = float(d[1])
	inst.scale = Vector3.ONE * k; inst.rotation_degrees.y = MODEL_YAW
	inst.position = Basis.from_euler(Vector3(0, deg_to_rad(MODEL_YAW), 0)) * (-(d[0] as Vector3) * k)
	f.add_child(inst)
	var stk: Array = [inst]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D: (nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lt := OmniLight3D.new(); lt.light_color = Color(1.0, 0.7, 0.4); lt.omni_range = 18.0; lt.light_energy = 0.6; lt.position = Vector3(0, 0, 9.0); f.add_child(lt)
	return f

func _fighters_tick(s: Dictionary, delta: float) -> void:
	var ic = s.get("fx", {}).get("icp", null)
	if ic == null or not (ic is Dictionary):
		for fn in fighters: if is_instance_valid(fn): (fn as Node).queue_free()
		fighters.clear()
		for tb in tracers: if is_instance_valid(tb): (tb as Node).queue_free()
		tracers.clear(); return
	if fighters.is_empty():
		var kinds: Array = FIGHTERS.keys(); kinds.shuffle()
		# Истребители становятся самостоятельными объектами мира, а не детьми
		# самолёта игрока: после появления их траектории больше не привязаны к нему.
		var player_forward := -plane.global_transform.basis.z.normalized()
		var player_side := plane.global_transform.basis.x.normalized()
		var player_speed := clampf(float(s.get("v", 120.0)), 70.0, 190.0)
		for i in range(2):
			var sd := -1.0 if i == 0 else 1.0
			var fn := _fighter_mesh(str(kinds[i]))
			fn.scale = Vector3.ONE * 1.15
			add_child(fn)
			fn.global_position = plane.to_global(Vector3(sd * 115.0, 28.0 + 12.0 * float(i), 260.0 + 35.0 * float(i)))
			fn.set_meta("fighter_start_position", fn.global_position)
			fn.set_meta("fighter_forward", (player_forward + player_side * sd * 0.035).normalized())
			fn.set_meta("fighter_side", player_side)
			fn.set_meta("fighter_side_sign", sd)
			fn.set_meta("fighter_phase", float(i) * 1.7)
			fn.set_meta("fighter_elapsed", 0.0)
			fn.set_meta("fighter_speed", player_speed + 12.0 + 8.0 * float(i))
			fn.set_meta("fighter_previous_position", fn.global_position)
			fighters.append(fn)
	var a := float((ic as Dictionary).get("a", 0.0)); var lv := float((ic as Dictionary).get("lv", -1.0))
	var tt := Time.get_ticks_msec() / 1000.0
	for i in range(fighters.size()):
		var sd := -1.0 if i == 0 else 1.0
		var fn: Node3D = fighters[i]
		# Каждый борт летит по собственной мировой траектории: продолжает движение
		# по своему курсу, плавно расходится в сторону и слегка меняет высоту.
		var elapsed := float(fn.get_meta("fighter_elapsed", 0.0)) + maxf(delta, 0.0)
		fn.set_meta("fighter_elapsed", elapsed)
		var start: Vector3 = fn.get_meta("fighter_start_position")
		var forward: Vector3 = fn.get_meta("fighter_forward")
		var side: Vector3 = fn.get_meta("fighter_side")
		var phase := float(fn.get_meta("fighter_phase", 0.0))
		var speed := float(fn.get_meta("fighter_speed", 120.0))
		var departure := clampf(lv / 14.0, 0.0, 1.0) if lv >= 0.0 else 0.0
		var side_drift := sd * (9.0 * elapsed + 24.0 * sin(elapsed * 0.16 + phase) + 300.0 * departure * departure)
		var climb := 12.0 * sin(elapsed * 0.19 + phase) + 85.0 * departure * departure
		var pos := start + forward * (speed * elapsed) + side * side_drift + Vector3.UP * climb
		var roll := sin(tt * (0.75 + 0.12 * float(i)) + phase) * 3.0
		if lv >= 0.0:
			roll = sd * 24.0 * minf(departure * 2.5, 1.0)

		# Поза рассчитывается по собственной траектории, а не по смещению игрока.
		var previous_pos: Vector3 = fn.get_meta("fighter_previous_position", pos)
		var movement := pos - previous_pos
		if movement.length_squared() < 0.0001:
			movement = forward
		var horizontal := Vector2(movement.x, movement.z).length()
		var target_yaw := atan2(movement.x, -movement.z)
		var target_pitch := clampf(atan2(movement.y, maxf(horizontal, 0.1)), -0.12, 0.12)
		var target_rotation := Vector3(target_pitch, target_yaw, deg_to_rad(roll))
		fn.global_position = pos
		fn.rotation = fn.rotation.lerp(target_rotation, clampf(delta * 2.8, 0.0, 1.0))
		fn.set_meta("fighter_previous_position", pos)
	# предупредительная очередь трассерами, если игрок игнорирует перехват
	var shoot := (a > 100.0 or int((ic as Dictionary).get("hj", 0)) == 1) and lv < 0.0
	if shoot and tracers.is_empty():
		var tm := StandardMaterial3D.new(); tm.albedo_color = Color(1, 0.35, 0.1); tm.emission_enabled = true; tm.emission = Color(1, 0.3, 0.05); tm.emission_energy_multiplier = 5.0; tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in range(8):
			var tb := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.12, 0.12, 7.0); tb.mesh = bm; tb.material_override = tm; tb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; plane.add_child(tb); tracers.append(tb)
	for i in range(tracers.size()):
		var tb2 := tracers[i] as Node3D
		var ph := fposmod(tt * 2.0 - float(i) * 0.09, 4.0)   # короткая очередь раз в 2 с
		tb2.visible = shoot and ph < 1.0
		var fp: Vector3 = plane.to_local((fighters[0] as Node3D).global_position)
		tb2.position = fp + Vector3(0.9, 0.0, -9.0 - ph * 420.0)
	if not shoot and not tracers.is_empty():
		for tb3 in tracers: if is_instance_valid(tb3): (tb3 as Node).queue_free()
		tracers.clear()

# ---- повреждения шасси после жёсткой посадки: подломленная стойка, лопнувшая шина, искры и дым, скольжение на брюхе
var dmfx := {}
func _dm_emit(key: String, pos: Vector3, spark: bool) -> CPUParticles3D:
	if dmfx.has(key) and is_instance_valid(dmfx[key]): return dmfx[key] as CPUParticles3D
	var p := CPUParticles3D.new(); p.local_coords = false; p.emitting = false; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := QuadMesh.new(); q.size = Vector2(0.22, 0.22) if spark else Vector2(3.2, 3.2)
	var m := StandardMaterial3D.new(); m.albedo_texture = _soft_tex(); m.vertex_color_use_as_albedo = true; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1; m.particles_anim_v_frames = 1
	if spark: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m; p.mesh = q
	var g := Gradient.new()
	if spark:
		g.colors = PackedColorArray([Color(1, 0.95, 0.6, 1), Color(1, 0.45, 0.1, 0.9), Color(0.5, 0.1, 0.0, 0.0)]); g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		p.amount = 50; p.lifetime = 0.55; p.direction = Vector3(0, 1, 0.5); p.spread = 55.0; p.initial_velocity_min = 3.0; p.initial_velocity_max = 8.0; p.gravity = Vector3(0, -9.8, 0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 0.25
	else:
		g.colors = PackedColorArray([Color(0.2, 0.2, 0.2, 0.0), Color(0.22, 0.22, 0.22, 0.6), Color(0.45, 0.45, 0.47, 0.0)]); g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		p.amount = 28; p.lifetime = 3.0; p.direction = Vector3(0, 1, 0.6); p.spread = 25.0; p.initial_velocity_min = 1.0; p.initial_velocity_max = 2.5; p.gravity = Vector3(0, 0.6, 0)
		p.scale_amount_min = 0.7; p.scale_amount_max = 1.8
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 0.6
	p.color_ramp = g; p.position = pos; plane.add_child(p); dmfx[key] = p
	return p

func _dmg_tick(s: Dictionary) -> void:
	if gear == null or not is_instance_valid(gear): return
	var legs: Array = gear.get_meta("legs", [])
	if legs.size() < 3: return
	var fxd: Dictionary = s.get("fx", {})
	var g1 := float(fxd.get("g1", 0.0)); var tire := float(fxd.get("tire", 0.0)); var slide := float(fxd.get("slide", 0.0))
	var on_g := bool(s.get("onGround", false)); var v := float(s.get("v", 0.0))
	if _user_args.has("--dmgtest"): g1 = -1.0; tire = 1.6; slide = 0.5; on_g = true; v = 20.0   # тест: показать повреждения шасси
	for i in range(2):
		var sd := -1.0 if i == 0 else 1.0
		var leg := legs[1 + i] as Node3D
		var bad_leg := g1 != 0.0 and signf(g1) == sd
		var bad_tire := tire != 0.0 and signf(tire) == sd
		leg.rotation.z = lerpf(leg.rotation.z, sd * (0.42 if bad_leg else 0.0), 0.12)
		var ws: Array = leg.get_meta("wheels", [])
		for wi in range(ws.size()):
			(ws[wi] as Node3D).scale = Vector3(1.0, 0.58, 0.58) if (bad_tire and wi == 0) else Vector3.ONE
		var pos := Vector3(sd * float(plc.mx), float(plc.gnd) + 0.25, float(plc.mz))
		var act := on_g and v > 4.0 and (bad_leg or bad_tire)
		if act or dmfx.has("sp%d" % i):
			(_dm_emit("sp%d" % i, pos, true)).emitting = act
			(_dm_emit("sm%d" % i, pos + Vector3(0, 0.3, 0), false)).emitting = on_g and v > 1.5 and (bad_leg or bad_tire)
	if slide > 0.0 or dmfx.has("spc"):
		var pc := Vector3(0, float(plc.gnd) + 0.2, float(plc.mz) * 0.4)
		(_dm_emit("spc", pc, true)).emitting = on_g and v > 4.0 and slide > 0.0
		(_dm_emit("smc", pc + Vector3(0, 0.4, 0), false)).emitting = on_g and v > 1.5 and slide > 0.0

var crashfx: Node3D = null
var crash_shake := 0.0
var crash_boom := false
var landing_bump := 0.0
var last_td_time := -1.0
var gear_failure_fx: Node = null
var gear_failure_started := false

func _gear_failure_check(s: Dictionary) -> void:
	var fxd: Dictionary = s.get("fx", {})
	var slide := float(fxd.get("slide", 0.0))
	var on_ground := bool(s.get("onGround", false))
	var speed := float(s.get("v", 0.0))
	if gear_failure_started:
		if gear_failure_fx != null and is_instance_valid(gear_failure_fx):
			crash_shake = maxf(crash_shake, float(gear_failure_fx.get("shake")))
		return
	if slide < 0.5 or not on_ground or speed < 8.0:
		return
	var result = s.get("res", null)
	if bool(s.get("done", false)) and result is Dictionary and str(result.get("kind", "")) == "crash":
		return
	gear_failure_started = true
	cam_mode = 0
	orbit_d = 2.2
	orbit_up = 0.7
	# Отделяем одну основную стойку как самостоятельную деталь модели.
	var legs: Array = gear.get_meta("legs", []) if gear != null else []
	if legs.size() >= 3:
		var leg_index := 1 if float(fxd.get("g1", 1.0)) < 0.0 else 2
		var broken_leg := legs[leg_index] as Node3D
		if is_instance_valid(broken_leg) and broken_leg.get_parent() != null:
			var saved_transform := broken_leg.global_transform
			broken_leg.get_parent().remove_child(broken_leg)
			plane.add_child(broken_leg)
			broken_leg.global_transform = saved_transform
			var leg_tween := create_tween()
			leg_tween.set_parallel(true)
			leg_tween.tween_property(broken_leg, "position", broken_leg.position + Vector3(0.0, -0.9, -1.2), 0.55)
			leg_tween.tween_property(broken_leg, "rotation", broken_leg.rotation + Vector3(deg_to_rad(18.0), 0.0, deg_to_rad(42.0)), 0.55)
	gear_failure_fx = (load("res://gear_failure_fx.gd") as GDScript).new()
	plane.add_child(gear_failure_fx)
	var side := float(fxd.get("g1", 1.0))
	gear_failure_fx.call("start", side, speed, board_L)
	crash_shake = 0.45
	crash_boom = true

var breakup: Node3D = null

# несделанный ремонт: самолёт на земле показываем с теми же повреждениями
func show_broken(pid: String, info: Variant) -> void:
	if not (info is Dictionary) or plane == null: return
	var br: GDScript = load("res://breakup.gd")
	br.call("show_static", plane, self, (info as Dictionary).get("parts", {}), str(MODELS.get(pid, "")) == "CRJ200")
var _wreck_n := 0

var evac_fx: Node3D = null

func _evac_check(s: Dictionary) -> void:
	var fxd: Dictionary = s.get("fx", {})
	var stage := int(fxd.get("evac", 0))
	if stage == 0 or plane == null:
		if evac_fx != null and is_instance_valid(evac_fx): evac_fx.queue_free()
		evac_fx = null
		return
	if evac_fx == null:
		evac_fx = (load("res://evac_fx.gd") as GDScript).new(); add_child(evac_fx)
		evac_fx.setup(board_L)
		cam_mode = 0; orbit_d = 1.7; orbit_up = 0.7
	evac_fx.position = Vector3(0, plane.position.y + gnd - 0.33, 0)
	evac_fx.rotation.y = plane.rotation.y
	if (stage & 2) != 0: evac_fx.deploy()
	if (stage & 4) != 0: evac_fx.call_truck(self)

func _wreck_check(s: Dictionary, delta: float) -> void:
	var w = s.get("wreck", null)
	var n := int((w as Dictionary).get("n", 0)) if w is Dictionary else 0
	if n == 0 or plane == null:
		if breakup != null and is_instance_valid(breakup): breakup.queue_free()
		breakup = null; _wreck_n = 0; return
	if breakup == null or not is_instance_valid(breakup) or breakup.get("plane") != plane:
		if breakup != null and is_instance_valid(breakup): breakup.queue_free()
		breakup = (load("res://breakup.gd") as GDScript).new(); add_child(breakup)
		breakup.start(plane); breakup.set("rear", str(MODELS.get(plane_id, "")) == "CRJ200"); _wreck_n = 0
	var done := bool(s.get("done", false))
	var res = s.get("res", null)
	var crashed: bool = done and res is Dictionary and str((res as Dictionary).get("kind", "")) == "crash"
	var spd := float(s.get("v", 0.0))
	if n != _wreck_n:
		_wreck_n = n
		var k := float((w as Dictionary).get("k", 0.5))
		landing_bump = maxf(landing_bump, clampf(0.2 + k * 0.2, 0.2, 0.45))
		crash_boom = true
		breakup.apply((w as Dictionary).get("parts", {}), spd, bool((w as Dictionary).get("fire", false)))
		if float(((w as Dictionary).get("parts", {}) as Dictionary).get("gear", 0.0)) >= 1.0 and gear != null: gear.visible = false
	if crashed:
		breakup.drop()
		if gear != null: gear.visible = false
	var fwd: Vector3 = -plane.global_transform.basis.z
	fwd.y = 0.0
	var vel: Vector3 = Vector3.ZERO if done else fwd.normalized() * spd
	breakup.set_motion(plane.global_position.y + gnd - 0.33 - float(s.get("h", 0.0)), vel)

func _crash_check(s: Dictionary) -> void:
	var res = s.get("res", null)
	var is_crash: bool = bool(s.get("done", false)) and res is Dictionary and str((res as Dictionary).get("kind", "")) == "crash"
	if not is_crash:
		if crashfx != null and is_instance_valid(crashfx): crashfx.queue_free()
		crashfx = null; crash_shake = 0.0; return
	if crashfx == null:
		cam_mode = 0; orbit_d = 1.6; orbit_up = 0.6
		crashfx = (load("res://crashfx.gd") as GDScript).new(); add_child(crashfx)
		var wk = s.get("wreck", null)
		var burn: bool = not (wk is Dictionary) or bool((wk as Dictionary).get("fire", true))
		crashfx.start(plane, plane.global_position.y + gnd - 0.33 - float(s.get("h", 0.0)), not bool(s.get("onGround", false)), float(s.get("v", 0.0)), board_L, burn)
		crash_boom = true
	crash_shake = float(crashfx.shake)

func _refresh_proximity(lat: float, lon: float) -> void:
	# Ближайшие аэродромы для шейдера земли и полос.
	var near := []
	var nearest_airports := []
	for a in airports:
		var l := _local(a.lat, a.lon, lat, lon)
		var ahd: float = float(a.hd)
		var dirv := Vector2(sin(deg_to_rad(ahd)), -cos(deg_to_rad(ahd)))
		var runway_center := l + dirv * (float(a.len) * 0.5)
		near.append([runway_center.length(), Vector4(runway_center.x, runway_center.y, float(a.elev), float(a.len))])
		nearest_airports.append([l.length(), a])
	near.sort_custom(func(p, q): return p[0] < q[0])
	var aps := PackedVector4Array(); aps.resize(8)
	var aps_n := mini(8, near.size())
	for i in range(aps_n): aps[i] = near[i][1]
	mat.set_shader_parameter("aps", aps)
	mat.set_shader_parameter("ap_n", aps_n)

	# Выравнивание рельефа под ближайшими четырьмя аэродромами.
	nearest_airports.sort_custom(func(p, q): return p[0] < q[0])
	var apt := PackedVector4Array(); apt.resize(4)
	var apt_n := mini(4, nearest_airports.size())
	for i in range(apt_n):
		var a = nearest_airports[i][1]
		apt[i] = Vector4(float(a.lon), float(a.lat), float(a.elev), float(a.hd))
	mat.set_shader_parameter("apt", apt)
	mat.set_shader_parameter("apt_n", apt_n)

	# В шейдер передаются восемь ближайших городов по внешнему краю.
	var nearest_cities := []
	for city in cities:
		var offset := _local(city[1], city[0], lat, lon)
		var radius := 1100.0 + 8200.0 * sqrt(float(city[2]) / 1.0e6)
		nearest_cities.append([offset.length() - radius, Vector4(city[0], city[1], radius, city[2])])
	nearest_cities.sort_custom(func(p, q): return p[0] < q[0])
	var cty := PackedVector4Array(); cty.resize(8)
	var cty_n := mini(8, nearest_cities.size())
	for i in range(cty_n): cty[i] = nearest_cities[i][1]
	mat.set_shader_parameter("cty", cty)
	mat.set_shader_parameter("cty_n", cty_n)

func update_state(s: Dictionary, delta: float):
	# Буксировщик показывается только во время реального pushback у самолёта игрока.
	if push_tug != null and is_instance_valid(push_tug):
		var pushing := int(s.get("push", 0)) > 0
		push_tug.visible = pushing
		if push_coupler != null and is_instance_valid(push_coupler):
			push_coupler.visible = pushing
	_wreck_check(s, delta)
	_crash_check(s)
	var deice_requested := int((s.get("fx", {}) as Dictionary).get("deice", 0)) == 1
	if deice_requested and not deice_service_seen:
		deice_service_seen = true
		deice_service_active = true
		deice_service_complete = false
		deice_service_elapsed = 0.0
	elif not deice_requested:
		deice_service_seen = false
		deice_service_complete = false
	deice_on = deice_requested and not deice_service_complete
	if deice_service_active:
		deice_service_elapsed += maxf(delta, 0.0)
		if deice_service_elapsed >= 14.0:
			deice_service_active = false
			deice_service_complete = true
			deice_on = false
	if deice_service_active or deice_on:
		_deice_tick(deice_service_elapsed, gnd)
	elif deice_rig != null and is_instance_valid(deice_rig):
		deice_rig.visible = false
	_evac_check(s)
	_gear_failure_check(s)
	_fighters_tick(s, delta)
	_weather_fx(s)
	_movers_tick(Time.get_ticks_msec() / 1000.0)
	_airport_ai_tick(delta)
	var td_state = s.get("td", null)
	if td_state is Dictionary and float(td_state.get("t", -1.0)) != last_td_time:
		last_td_time = float(td_state.get("t", -1.0))
		landing_bump = clampf(0.10 + float(td_state.get("sink", 0.0)) * 0.025, 0.12, 0.32)
	var lat: float = s.lat; var lon: float = s.lon
	cur_ll = Vector2(lon, lat)
	mat.set_shader_parameter("center_ll", cur_ll)
	tiles.update_pos(lon, lat)
	dem.update_pos(lon, lat)
	_tc_n += 1
	# CPU terrain sampling is expensive on mobile; keep it at 1/4 frame even near the runway.
	if tcpu != null and not bool(s.onGround) and _tc_n % 4 == 0:
		var hr := deg_to_rad(float(s.hdg)); var cl := cos(deg_to_rad(lat))
		var tt: Array = [snappedf(tcpu.height(lon, lat), 0.1)]
		for kk in [1200.0, 2600.0, 4500.0]:
			tt.append(snappedf(tcpu.height(lon + sin(hr) * kk / (111320.0 * cl), lat + cos(hr) * kk / 110574.0), 0.1))
		var rf := 0.0
		if float(s.h) < 400.0: rf = bld.roof_at(lon, lat)
		Sim.g("sim_terrain", JSON.stringify({"t": tt, "b": (tt[0] + rf) if rf > 0.0 else 0.0}))
	bld.cities = cities
	# Airport layout changes only when set_airports() runs. Avoid rebuilding
	# the same string key and scanning every airport on every rendered frame.
	if _airport_data_dirty:
		_airport_data_dirty = false
		bld.reset_cells()
		bld.apts = []
		for a in airports:
			if str(a.id) == "XIA": bld.apts.append([a.lon, a.lat, float(a.hd), float(a.len), -420.0, 1750.0])
			else: bld.apts.append([a.lon, a.lat, float(a.hd), float(a.len)])
	bld.hdg = float(s.hdg)
	bld.update(lon, lat, float(s.h), mat, float(mat.get_shader_parameter("night")))
	geo.update(lon, lat, float(s.h), mat, float(mat.get_shader_parameter("night")))
	var alt: float = s.alt
	var hdg: float = s.hdg
	plane.rotation_order = EULER_ORDER_YXZ
	if inspection_mode and not airports.is_empty():
		# Осмотр из ангара: ставим выбранный самолёт на реальную стоянку у терминала,
		# а не оставляем в точке начала рейса на ВПП.
		var stand: Dictionary = airports[0]
		# Площадка осмотра находится рядом с техническим ангаром, на открытом перроне.
		# Не используем аэропортовый гейт: камера и самолёт должны оставаться у ангара.
		var hangar_x := float(stand.len) * 0.22 + 72.0
		var hangar_z := 410.0 + (73.0 if float(stand.len) >= 3600.0 else -27.0)
		var stand_local := Vector3(hangar_x, 3.0, hangar_z)
		plane.position = stand.node.to_global(stand_local)
		plane.rotation = Vector3(0.0, stand.node.rotation.y - PI * 0.5, 0.0)
		# Для осмотра держим обзорную камеру дальше, чтобы самолёт целиком помещался в кадр.
		orbit = 35.0
		orbit_d = 2.15
		orbit_up = 0.62
	else:
		plane.position = Vector3(0, alt - gnd + 0.33, 0)
		plane.rotation = Vector3(float(s.theta), -deg_to_rad(hdg), -float(s.phi))
	plane.visible = cam_mode != 1
	_tcas_tick(s)
	var gp: float = clampf(float(s.get("gear", 1.0)), 0.0, 1.0)
	if _debug_gp_override >= 0.0: gp = _debug_gp_override
	_surf_tick(s, delta)
	if gear:
		gear.visible = gp > 0.03
		gear_spin = fmod(gear_spin + float(s.v) * delta / 0.6, TAU)
		_gear_anim(gear, gp, steer_vis, gear_spin)
		_dmg_tick(s)
	_water_spray_tick(s)
	if lland: lland.visible = gp > 0.5 and light_k > 0.5 and lights_on and bool(lg["land"])
	if ltaxi: ltaxi.visible = gp > 0.5 and light_k > 0.5 and bool(lg["taxi"])
	if llogo: llogo.visible = bool(lg["logo"]) and light_k > 0.2; logo_m.visible = llogo.visible
	_blink_tick()
	# Позиции аэродромных сцен остаются точными каждый кадр.
	# Сортировку ближайших аэродромов/городов выполняем реже: это CPU-работа,
	# она не требует пересчёта на каждом кадре и не меняет детализацию картинки.
	for a in airports:
		var l := _local(a.lat, a.lon, lat, lon)
		var ahd: float = float(a.hd)
		var dirv := Vector2(sin(deg_to_rad(ahd)), -cos(deg_to_rad(ahd)))
		var runway_center := l + dirv * (float(a.len) * 0.5)
		var runway_distance := runway_center.length()
		# Сцена привязана к координате аэропорта (l), поэтому кривизну Земли
		# для её высоты считаем от этой же точки, а не от смещённого центра ВПП.
		var airport_distance := l.length()
		var y := float(a.elev) - airport_distance * airport_distance / (2.0 * R_E)
		var near_ap := runway_distance < 120000.0
		var ap_pos := Vector3(l.x, y, l.y)
		# Перемещение сцены аэропорта дорогое: не двигаем, если на месте, а скрытые — только изредка.
		if a.node.position != ap_pos and (near_ap or a.node.position.distance_squared_to(ap_pos) > 250000.0):
			a.node.position = ap_pos
		a.node.visible = near_ap
		var detail_root := a.node.get_meta("airport_detail_root") as Node3D if a.node.has_meta("airport_detail_root") else null
		if is_instance_valid(detail_root):
			detail_root.visible = quality >= 1 and runway_distance < 36000.0
	_proximity_clock += maxf(delta, 0.0)
	if _proximity_refresh or _proximity_clock >= 0.35:
		_proximity_clock = 0.0
		_proximity_refresh = false
		_refresh_proximity(lat, lon)
	# облачные слои
	var gx := lon * 111320.0 * cos(deg_to_rad(lat)); var gz := -lat * 110574.0
	for i in range(cloud_nodes.size()):
		var cn_: MeshInstance3D = cloud_nodes[i]
		cn_.position = Vector3(0, float(cn_.get_meta("alt")), 0)
		clouds[i].set_shader_parameter("ground_off", Vector2(gx, gz))
	_uc_update(gx, gz)
	_camera(s, hdg, alt)
	if crash_shake > 0.0: cam.position += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * crash_shake * 2.2
	if landing_bump > 0.0:
		cam.position += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * landing_bump
		landing_bump = maxf(0.0, landing_bump - delta * 2.8)

func _bo() -> float:
	return 40.0 + sin(Time.get_ticks_msec() * 0.0004) * 22.0

func _camera(s: Dictionary, hdg: float, alt: float):
	# Keep the world viewport attached to the camera whose transform is updated below.
	if not cam.current: cam.make_current()
	if _user_args.has("--sky"):
		cam.position = Vector3(0, 1700, 0); cam.look_at(Vector3(0, 1750, -6000), Vector3.UP); cam.far = 60000; cam.fov = 70.0; return
	if _debug_aview_a.size() == 6 and not airports.is_empty():
		var nd: Node3D = airports[0].node
		cam.position = nd.to_global(Vector3(_debug_aview_a[0], _debug_aview_a[1], _debug_aview_a[2]))
		cam.look_at(nd.to_global(Vector3(_debug_aview_a[3], _debug_aview_a[4], _debug_aview_a[5])), Vector3.UP)
		cam.far = 8000
		return
	if _debug_aview.size() == 6:
		cam.position = plane.to_global(Vector3(_debug_aview[0], _debug_aview[1], _debug_aview[2]))
		cam.look_at(plane.to_global(Vector3(_debug_aview[3], _debug_aview[4], _debug_aview[5])), Vector3.UP)
		cam.far = 8000
		return
	if _user_args.has("--top"):
		var pt: Vector3 = plane.global_position
		cam.position = pt + Vector3(0, 90, 0.1); cam.look_at(pt, Vector3.UP); cam.far = 6000; return
	if cam_mode != 1: cam.fov = 62.0
	var back := Vector3(0, 0, 1).rotated(Vector3.UP, -deg_to_rad(hdg))
	var pp := plane.position
	if cam_mode == 0 and boarding_on and not svc_manual:
		var sw := sin(Time.get_ticks_msec() * 0.0004)
		# камера со стороны перрона (справа спереди), чтобы не смотреть через телетрап и стену терминала
		cam.position = plane.to_global(Vector3(15.0 + sw * 5.0, 7.5, -board_L * 0.5 - 17.0 - sw * 3.0))
		cam.look_at(plane.to_global(Vector3(-3.0, 1.5, -board_L * 0.22)), Vector3.UP)
	elif cam_mode == 0:
		var span := 38.0
		cam.position = pp + back.rotated(Vector3.UP, deg_to_rad(orbit - (_bo() if (boarding_on and not svc_manual) else 0.0))) * (span * orbit_d * (0.85 if (boarding_on and not svc_manual) else 1.0)) + Vector3(0, span * orbit_up + 2.0, 0)
		cam.look_at(pp + Vector3(0, 1.0, 0), Vector3.UP)
	elif cam_mode == 1:
		ckp.apply(cam, plane)
	elif cam_mode >= 3:
		var ln: float = board_L
		var loc := Vector3.ZERO; var tg := Vector3.ZERO
		cam.fov = 62.0
		match cam_mode:
			3:   # крыло: закрылки и элерон
				var wb: Vector3 = surf["foL"].base if surf.has("foL") else Vector3(-ln * 0.2, 0, ln * 0.06)
				var wa: Vector3 = surf["ailL"].base if surf.has("ailL") else wb + Vector3(-5, 0, 0)
				tg = (wb + wa) * 0.5 + Vector3(0, 0, 0.6); loc = tg + Vector3(5.5, 3.2, 5.0); cam.fov = 55.0
			4:   # хвост: стабилизатор и руль
				var rb: Vector3 = surf["rud"].base if surf.has("rud") else Vector3(0, ln * 0.12, ln * 0.45)
				var eb: Vector3 = surf["elL"].base if surf.has("elL") else rb
				tg = Vector3(eb.x * 0.5, rb.y * 0.5 + eb.y * 0.5 + 0.8, rb.z + 0.5); loc = tg + Vector3(7.0, 2.5, 7.5); cam.fov = 58.0
			5: loc = Vector3(-3.6, gnd + 1.4, -ln * 0.34 - 3.4); tg = Vector3(0, gnd + 0.6, -ln * 0.36); cam.fov = 60.0   # шасси: носовая стойка
			6: loc = Vector3(0, ln * 0.32, ln * 0.75); tg = Vector3(0, 2.0, -ln * 0.2)
			7: loc = Vector3(-ln * 0.55, 2.5, -ln * 0.75); tg = Vector3(0, 1.0, 0)
		cam.position = plane.to_global(loc)
		cam.look_at(plane.to_global(tg), Vector3.UP)
	else:
		var tl := _local(tower_ll.y, tower_ll.x, cur_ll.y, cur_ll.x)
		if not tower_set or tl.length() > 4500.0 or tl.length() < 150.0:
			tower_set = true
			var fwd := -back
			var side := Vector3(back.z, 0, -back.x)
			var off := fwd * (float(s.v) * 9.0 + 600.0) + side * 260.0   # точка впереди по курсу сбоку
			tower_ll = Vector2(cur_ll.x + off.x / (111320.0 * cos(deg_to_rad(cur_ll.y))), cur_ll.y - off.z / 110574.0)
			tower_alt = maxf(alt - 40.0, float(s.ref) + 12.0)
			tl = _local(tower_ll.y, tower_ll.x, cur_ll.y, cur_ll.x)
		cam.position = Vector3(tl.x, tower_alt, tl.y)
		cam.look_at(pp, Vector3.UP)

func cycle_cam():
	cam_mode = (cam_mode + 1) % 8
	tower_set = false