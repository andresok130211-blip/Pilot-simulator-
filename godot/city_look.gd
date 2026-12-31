extends Node3D
## Внешний вид города: фасады, плотные кварталы, деревья, фонари, горизонт с аэропортом.
## Игровую логику (машины, пешеходы, взаимодействия) не трогает — только то, как всё выглядит.

const BLOCKS_X := [[-322.0, -279.0], [-221.0, -109.0], [-51.0, 51.0], [109.0, 221.0], [279.0, 322.0]]
const BLOCKS_Z := [[-322.0, -279.0], [-221.0, -109.0], [-51.0, 51.0], [109.0, 221.0], [279.0, 286.0]]
const STREETS := [-250.0, -80.0, 80.0, 250.0]
const CHUNK := 330.0

var city: Node
var night := 0.0
var rng := RandomNumberGenerator.new()
var _facade: ShaderMaterial
var _plain: StandardMaterial3D
var _lamp_glow: StandardMaterial3D
var _pool: StandardMaterial3D
var _pools: MultiMeshInstance3D
var _buf := {}              # "f"/"p" + клетка -> массивы вершин
var _occupied: Array[Rect2] = []
var _flyers: Array = []
var _trees: Array[Transform3D] = []
var _bushes: Array[Transform3D] = []
var _far_trees: Array[Transform3D] = []

func build(owner_city: Node) -> void:
	city = owner_city
	rng.seed = int(city.rng.seed) + 4211
	_make_materials()
	_reskin_buildings()
	_collect_occupied()
	_block_ground()
	_infill()
	_street_greenery()
	_street_lamps()
	_backdrop()
	_airport()
	_flush()
	_make_trees()
	_lower_detail(city)
	_merge_car_trim()
	_bake_static()

func _make_materials() -> void:
	_facade = ShaderMaterial.new()
	_facade.shader = load("res://shaders/city_facade.gdshader")
	_plain = StandardMaterial3D.new()
	_plain.vertex_color_use_as_albedo = true
	_plain.vertex_color_is_srgb = true
	_plain.roughness = 0.88
	_lamp_glow = StandardMaterial3D.new()
	_lamp_glow.albedo_color = Color(0.92, 0.9, 0.84)
	_lamp_glow.emission_enabled = true
	_lamp_glow.emission = Color(1.0, 0.82, 0.55)
	_lamp_glow.emission_energy_multiplier = 0.0

func set_night(value: float) -> void:
	night = value
	if _facade != null: _facade.set_shader_parameter("night", night)
	if _lamp_glow != null: _lamp_glow.emission_energy_multiplier = night * 2.6
	if _pool != null:
		_pool.albedo_color = Color(1.0, 0.76, 0.42, 0.34 * night)
		if is_instance_valid(_pools): _pools.visible = night > 0.05

func _process(delta: float) -> void:
	for f in _flyers:
		var node: Node3D = f.node
		node.position.x += float(f.speed) * delta
		if node.position.x > 1500.0: node.position.x = -1500.0

# ---------- накопление геометрии ----------
func _bucket(kind: String, pos: Vector3) -> Dictionary:
	var key := "%s_%d_%d" % [kind, floori(pos.x / CHUNK), floori(pos.z / CHUNK)]
	if not _buf.has(key):
		_buf[key] = {"kind": kind, "v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array()}
	return _buf[key]

# четырёхугольник: a — низ слева, b — верх слева, c — верх справа, d — низ справа (если смотреть спереди)
func _quad(bk: Dictionary, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color, uv: Array = [], uv2 := Vector2.ZERO) -> void:
	var base: int = bk.v.size()
	bk.v.append_array([a, b, c, d])
	for k in range(4):
		bk.n.append(normal); bk.c.append(color); bk.uv2.append(uv2)
		bk.uv.append(uv[k] if uv.size() == 4 else Vector2.ZERO)
	bk.i.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

func _box(center: Vector3, size: Vector3, color: Color, yaw := 0.0, bottom := false, chunk_pos := Vector3.INF) -> void:
	var bk := _bucket("p", center if chunk_pos == Vector3.INF else chunk_pos)
	var basis := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var r := Vector3.UP.cross(n)
		var depth := absf(n.x) * h.x + absf(n.z) * h.z
		var half := absf(r.x) * h.x + absf(r.z) * h.z
		var face := n * depth
		_quad(bk, center + basis * (face - r * half + Vector3(0, -h.y, 0)), center + basis * (face - r * half + Vector3(0, h.y, 0)),
			center + basis * (face + r * half + Vector3(0, h.y, 0)), center + basis * (face + r * half + Vector3(0, -h.y, 0)), basis * n, color)
	_quad(bk, center + basis * Vector3(-h.x, h.y, h.z), center + basis * Vector3(-h.x, h.y, -h.z), center + basis * Vector3(h.x, h.y, -h.z), center + basis * Vector3(h.x, h.y, h.z), Vector3.UP, color)
	if bottom:
		_quad(bk, center + basis * Vector3(-h.x, -h.y, -h.z), center + basis * Vector3(-h.x, -h.y, h.z), center + basis * Vector3(h.x, -h.y, h.z), center + basis * Vector3(h.x, -h.y, -h.z), Vector3.DOWN, color)

func _flat(x0: float, z0: float, x1: float, z1: float, y: float, color: Color) -> void:
	var mid := Vector3((x0 + x1) * 0.5, y, (z0 + z1) * 0.5)
	_quad(_bucket("p", mid), Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3.UP, color)

func _walls(center: Vector3, w: float, d: float, y0: float, y1: float, style: int, color: Color) -> void:
	var bk := _bucket("f", center)
	var col := color
	col.a = rng.randf()
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var r := Vector3.UP.cross(n)
		var half := (w if absf(n.z) > 0.5 else d) * 0.5
		var face := Vector3(center.x, 0.0, center.z) + n * ((d if absf(n.z) > 0.5 else w) * 0.5)
		var L := half * 2.0
		_quad(bk, face - r * half + Vector3(0, y0, 0), face - r * half + Vector3(0, y1, 0), face + r * half + Vector3(0, y1, 0), face + r * half + Vector3(0, y0, 0), n, col,
			[Vector2(0, y0), Vector2(0, y1), Vector2(L, y1), Vector2(L, y0)], Vector2(float(style), L))

func _flush() -> void:
	for key in _buf:
		var bk: Dictionary = _buf[key]
		if bk.v.is_empty(): continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = bk.v
		arr[Mesh.ARRAY_NORMAL] = bk.n
		arr[Mesh.ARRAY_COLOR] = bk.c
		arr[Mesh.ARRAY_TEX_UV] = bk.uv
		arr[Mesh.ARRAY_TEX_UV2] = bk.uv2
		arr[Mesh.ARRAY_INDEX] = bk.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _facade if bk.kind == "f" else (_lamp_glow if bk.kind == "g" else _plain)
		add_child(mi)
	_buf.clear()

# ---------- здания ----------
const STYLE_COLORS := [
	[Color(0.60, 0.30, 0.22), Color(0.68, 0.40, 0.27), Color(0.50, 0.26, 0.21), Color(0.72, 0.52, 0.36)],
	[Color(0.90, 0.79, 0.58), Color(0.86, 0.68, 0.52), Color(0.74, 0.80, 0.72), Color(0.93, 0.89, 0.80), Color(0.82, 0.57, 0.44), Color(0.72, 0.80, 0.86)],
	[Color(0.22, 0.40, 0.55), Color(0.20, 0.37, 0.38), Color(0.34, 0.42, 0.50), Color(0.18, 0.28, 0.40)],
	[Color(0.84, 0.83, 0.80), Color(0.76, 0.73, 0.67), Color(0.70, 0.77, 0.82), Color(0.86, 0.78, 0.68)],
	[Color(0.70, 0.66, 0.57), Color(0.60, 0.57, 0.53), Color(0.76, 0.72, 0.63)],
]
const ROOF_COLORS := [Color(0.48, 0.20, 0.15), Color(0.30, 0.32, 0.35), Color(0.36, 0.24, 0.18), Color(0.24, 0.34, 0.30)]

func _building(pos: Vector3, w: float, d: float, h: float, style: int, rich := true) -> void:
	var colors: Array = STYLE_COLORS[style]
	var wall: Color = colors[rng.randi() % colors.size()]
	var trim := Color(0.93, 0.91, 0.86) if style <= 1 else (Color(0.20, 0.23, 0.27) if style == 2 else wall.lightened(0.22))
	var top := h
	var tower := h > 30.0 and rich
	if tower:   # высотка: стилобат, ствол с отступом и венец
		var base_h := 4.2 + 3.2 * 3.0
		_walls(pos, w, d, 0.0, base_h, 4, STYLE_COLORS[4][rng.randi() % 3])
		_cornice(pos, w, d, base_h, trim, 0.45)
		var w2 := w * 0.84; var d2 := d * 0.84
		var mid_h := h * 0.82
		_walls(pos, w2, d2, base_h, mid_h, style, wall)
		_cornice(pos, w2, d2, mid_h, trim, 0.35)
		_roof_flat(pos, w, d, base_h)
		_walls(pos, w2 * 0.8, d2 * 0.8, mid_h, h, style, wall)
		_roof_flat(pos, w2, d2, mid_h)
		w = w2 * 0.8; d = d2 * 0.8
		_cornice(pos, w, d, h, trim, 0.4)
	else:
		_walls(pos, w, d, 0.0, h, style, wall)
		if rich:
			_box(pos + Vector3(0, 0.3, 0), Vector3(w + 0.24, 0.6, d + 0.24), Color(0.30, 0.29, 0.28))
			if style != 2: _cornice(pos, w, d, 4.15, trim, 0.28)
		_cornice(pos, w, d, h - 0.2, trim, 0.45 if style != 2 else 0.18)
	var pitched := rich and not tower and style <= 1 and h < 14.0 and rng.randf() < 0.8
	if pitched:
		_roof_gable(pos, w + 0.9, d + 0.9, h, ROOF_COLORS[rng.randi() % ROOF_COLORS.size()], wall)
	else:
		_roof_flat(pos, w, d, h)
		for side in [-1.0, 1.0]:
			_box(pos + Vector3(0, top + 0.4, side * (d * 0.5 - 0.15)), Vector3(w, 0.8, 0.3), wall.darkened(0.12))
			_box(pos + Vector3(side * (w * 0.5 - 0.15), top + 0.4, 0), Vector3(0.3, 0.8, d - 0.6), wall.darkened(0.12))
		if rich:
			_box(pos + Vector3(rng.randf_range(-w, w) * 0.2, top + 1.3, rng.randf_range(-d, d) * 0.15), Vector3(3.4, 2.6, 3.0), wall.darkened(0.2))
			for k in range(rng.randi_range(1, 4)):
				_box(pos + Vector3(rng.randf_range(-0.35, 0.35) * w, top + 0.55, rng.randf_range(-0.3, 0.3) * d), Vector3(1.8, 1.0, 1.3), Color(0.62, 0.65, 0.68))
			if h > 24.0:
				_box(pos + Vector3(w * 0.18, top + 5.0, 0), Vector3(0.16, 8.0, 0.16), Color(0.55, 0.56, 0.60))
	if rich:
		if (style == 3 or (style == 1 and rng.randf() < 0.45)) and h > 9.0 and not tower:
			_balconies(pos, w, d, h, style, wall)
		_entrance(pos, w, d, trim)

func _cornice(pos: Vector3, w: float, d: float, y: float, color: Color, out: float) -> void:
	for side in [-1.0, 1.0]:
		_box(pos + Vector3(0, y, side * (d * 0.5 + out * 0.5)), Vector3(w + out * 2.0, 0.34, out), color, 0.0, true, pos)
		_box(pos + Vector3(side * (w * 0.5 + out * 0.5), y, 0), Vector3(out, 0.34, d), color, 0.0, true, pos)

func _roof_flat(pos: Vector3, w: float, d: float, y: float) -> void:
	_flat(pos.x - w * 0.5, pos.z - d * 0.5, pos.x + w * 0.5, pos.z + d * 0.5, y + 0.02, Color(0.27, 0.27, 0.29))

func _roof_gable(pos: Vector3, w: float, d: float, y: float, color: Color, wall: Color) -> void:
	var along_x := w >= d
	var L := w if along_x else d
	var W := d if along_x else w
	var rise := minf(4.2, W * 0.28)
	var bk := _bucket("p", pos)
	var u := Vector3.RIGHT if along_x else Vector3.BACK
	var v := Vector3.UP.cross(u)          # поперёк конька
	var c := Vector3(pos.x, y, pos.z)
	var ridge_a := c - u * L * 0.5 + Vector3(0, rise, 0)
	var ridge_b := c + u * L * 0.5 + Vector3(0, rise, 0)
	for s in [-1.0, 1.0]:
		var eave_a: Vector3 = c - u * L * 0.5 + v * (s * W * 0.5)
		var eave_b: Vector3 = c + u * L * 0.5 + v * (s * W * 0.5)
		var n: Vector3 = (v * (s * rise) + Vector3(0, W * 0.5, 0)).normalized()
		var shade: Color = color if s > 0.0 else color.darkened(0.08)
		if n.cross(u * s).y > 0.0:
			_quad(bk, eave_a, ridge_a, ridge_b, eave_b, n, shade)
		else:
			_quad(bk, eave_b, ridge_b, ridge_a, eave_a, n, shade)
	for s in [-1.0, 1.0]:   # фронтоны
		var tip: Vector3 = c + u * (s * L * 0.5) + Vector3(0, rise, 0)
		var p0: Vector3 = c + u * (s * L * 0.5) - v * W * 0.5
		var p1: Vector3 = c + u * (s * L * 0.5) + v * W * 0.5
		var n: Vector3 = u * s
		var right := Vector3.UP.cross(n)
		var left_pt := p0 if (p0 - p1).dot(right) < 0.0 else p1
		var right_pt := p1 if left_pt == p0 else p0
		_quad(bk, left_pt, tip, tip, right_pt, n, wall)
	_box(c + Vector3(0, rise * 0.7, 0) + u * (L * 0.22) + v * (W * 0.16), Vector3(0.9, rise * 1.1, 0.9), Color(0.45, 0.24, 0.18), 0.0, false, pos)

func _balconies(pos: Vector3, w: float, d: float, h: float, style: int, wall: Color) -> void:
	var cell := 3.2
	var rail := wall.darkened(0.18) if style == 3 else Color(0.18, 0.19, 0.21)
	var sides: Array = [Vector3.BACK, Vector3.FORWARD] if w >= d else [Vector3.RIGHT, Vector3.LEFT]
	for n: Vector3 in sides:
		var L := w if absf(n.z) > 0.5 else d
		var depth := (d if absf(n.z) > 0.5 else w) * 0.5
		var r := Vector3.UP.cross(n)
		var cols := int((L - 1.0) / cell)
		var margin := (L - float(cols) * cell) * 0.5
		var yaw := atan2(n.x, n.z)
		for col in range(cols):
			if col % 3 != 1: continue
			var u := -L * 0.5 + margin + (float(col) + 0.5) * cell
			var y := 4.2 + 3.2
			while y < h - 1.5:
				var at := pos + n * (depth + 0.5) + r * u + Vector3(0, y + 0.05, 0)
				_box(at, Vector3(2.7, 0.16, 1.0), Color(0.72, 0.71, 0.68), yaw, true, pos)
				_box(at + n * 0.46 + Vector3(0, 0.55, 0), Vector3(2.7, 0.95, 0.07), rail, yaw, false, pos)
				for s in [-1.0, 1.0]:
					_box(at + r * (s * 1.32) + Vector3(0, 0.55, 0), Vector3(0.07, 0.95, 1.0), rail, yaw, false, pos)
				y += 3.2

func _entrance(pos: Vector3, w: float, d: float, trim: Color) -> void:
	var z := -d * 0.5
	var x := w * rng.randf_range(-0.25, 0.25)
	_box(pos + Vector3(x, 1.35, z - 0.08), Vector3(1.7, 2.7, 0.14), Color(0.20, 0.13, 0.09), 0.0, false, pos)
	_box(pos + Vector3(x, 2.95, z - 0.7), Vector3(3.0, 0.16, 1.4), trim.darkened(0.25), 0.0, true, pos)
	_box(pos + Vector3(x, 0.09, z - 0.75), Vector3(2.6, 0.18, 1.3), Color(0.55, 0.54, 0.52), 0.0, false, pos)
	if rng.randf() < 0.5:
		var awning: Color = [Color(0.66, 0.14, 0.12), Color(0.10, 0.34, 0.26), Color(0.12, 0.24, 0.46), Color(0.80, 0.55, 0.14)][rng.randi() % 4]
		_box(pos + Vector3(-x - signf(x) * 1.0, 3.25, z - 0.55), Vector3(minf(6.0, w * 0.3), 0.14, 1.15), awning, 0.0, true, pos)

# прежние «коробки» прячем и на их месте строим нормальный дом того же размера
func _reskin_buildings() -> void:
	for spec in city.building_specs:
		var root: Node3D = spec.root
		if not is_instance_valid(root): continue
		for child in root.get_children():
			if str(child.name) == "StorefrontDetails": continue
			if child.get_child_count() > 0 and not (child is MeshInstance3D):
				if str(child.name) == "ArchitectureDetails": child.visible = false
				continue
			if child is MeshInstance3D and (child as MeshInstance3D).mesh is CylinderMesh: continue
			(child as Node3D).visible = false
		var pos := root.position
		var size: Vector2 = spec.size
		var h: float = spec.height
		var zone: int = spec.zone
		var style := 1
		if zone == 3: style = 2
		elif zone == 2: style = [2, 3, 4][rng.randi() % 3]
		elif zone == 1: style = [0, 1][rng.randi() % 2]
		else: style = [1, 3, 4, 0][rng.randi() % 4]
		if str(root.name).begins_with("CityDistrict_"): style = [1, 4, 1, 0][rng.randi() % 4]
		_building(Vector3(pos.x, 0.0, pos.z), size.x, size.y, h, style, not str(root.name).begins_with("CityDistrict_"))

func _occupy(rect: Rect2) -> void:
	_occupied.append(rect)

func _free(rect: Rect2) -> bool:
	for other in _occupied:
		if rect.intersects(other): return false
	return true

func _collect_occupied() -> void:
	_scan(city.world_root)
	for spec in city.building_specs:
		var root: Node3D = spec.root
		if is_instance_valid(root):
			_occupy(Rect2(root.position.x - spec.size.x * 0.5, root.position.z - spec.size.y * 0.5, spec.size.x, spec.size.y).grow(2.5))
	for it in city.interactions:
		var p: Vector3 = it.position
		_occupy(Rect2(p.x - 9.0, p.z - 9.0, 18.0, 18.0))
	for list in [city.pedestrians, city.crossing_pedestrians]:
		for data in list:
			var route: Array = data.get("route", [data.get("start", Vector3.ZERO), data.get("finish", Vector3.ZERO)])
			for i in range(route.size()):
				var a: Vector3 = route[i]; var b: Vector3 = route[(i + 1) % route.size()]
				for k in range(int(a.distance_to(b) / 3.0) + 1):
					var q := a.move_toward(b, float(k) * 3.0)
					_occupy(Rect2(q.x - 1.5, q.z - 1.5, 3.0, 3.0))

func _scan(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		if box.size.x < 180.0 and box.size.z < 180.0 and box.end.y > 0.05:
			_occupy(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(1.0))
	for child in node.get_children():
		_scan(child)

# внутри кварталов — не голая трава: дворы, газоны, дорожки
func _block_ground() -> void:
	for bx in BLOCKS_X:
		for bz in BLOCKS_Z:
			var x0: float = bx[0]; var x1: float = bx[1]; var z0: float = bz[0]; var z1: float = bz[1]
			var yard := Color(0.30, 0.42, 0.20) if rng.randf() < 0.6 else Color(0.36, 0.45, 0.23)
			_flat(x0, z0, x1, z1, -0.09, Color(0.40, 0.39, 0.36))
			if z1 - z0 > 20.0:
				_flat(x0 + 17.0, z0 + 17.0, x1 - 17.0, z1 - 17.0, -0.07, yard)
				_flat((x0 + x1) * 0.5 - 1.6, z0 + 2.0, (x0 + x1) * 0.5 + 1.6, z1 - 2.0, -0.055, Color(0.48, 0.44, 0.37))
				_flat(x0 + 2.0, (z0 + z1) * 0.5 - 1.6, x1 - 2.0, (z0 + z1) * 0.5 + 1.6, -0.05, Color(0.48, 0.44, 0.37))

func _district_style(x: float, z: float) -> Array:   # [стиль, высота]
	if absf(x) < 100.0 and absf(z) < 100.0:
		return [[1, 4, 0][rng.randi() % 3], 4.2 + 3.2 * rng.randi_range(3, 5)]
	if x < -100.0:
		if rng.randf() < 0.2: return [3, 4.2 + 3.2 * rng.randi_range(5, 8)]
		return [[0, 1][rng.randi() % 2], 4.2 + 3.2 * rng.randi_range(1, 3)]
	if x > 100.0:
		if rng.randf() < 0.45: return [2, 4.2 + 3.2 * rng.randi_range(5, 12)]
		return [[3, 4][rng.randi() % 2], 4.2 + 3.2 * rng.randi_range(3, 7)]
	return [[1, 3, 0, 4][rng.randi() % 4], 4.2 + 3.2 * rng.randi_range(2, 6)]

func _infill() -> void:
	for bx in BLOCKS_X:
		for bz in BLOCKS_Z:
			var x0: float = bx[0]; var x1: float = bx[1]; var z0: float = bz[0]; var z1: float = bz[1]
			if z1 - z0 < 20.0: continue
			for side in range(4):   # 0 север, 1 юг, 2 запад, 3 восток
				var horizontal := side < 2
				var at := (x0 if horizontal else z0) + 1.0
				var end := (x1 if horizontal else z1) - 1.0
				while at < end - 11.0:
					var width := minf(rng.randf_range(15.0, 27.0), end - at)
					var depth := rng.randf_range(11.5, 15.0)
					var cx: float; var cz: float; var w: float; var d: float
					if horizontal:
						w = width; d = depth; cx = at + width * 0.5
						cz = z0 + 1.0 + depth * 0.5 if side == 0 else z1 - 1.0 - depth * 0.5
					else:
						w = depth; d = width; cz = at + width * 0.5
						cx = x0 + 1.0 + depth * 0.5 if side == 2 else x1 - 1.0 - depth * 0.5
					var rect := Rect2(cx - w * 0.5, cz - d * 0.5, w, d)
					if _free(rect):
						var sh := _district_style(cx, cz)
						_building(Vector3(cx, 0.0, cz), w, d, sh[1], sh[0], true)
						_occupy(rect.grow(0.4))
						city.collision_rects.append(rect.grow(0.7))
						at += width + rng.randf_range(0.8, 2.4)
					else:
						at += 4.0
			_courtyard(x0, x1, z0, z1)
			if x0 < 0.0 and x1 > 0.0 and z0 < 142.0 and z1 > 142.0:
				_occupy(Rect2(-12.0, 130.0, 24.0, 24.0))   # точка появления игрока — без деревьев
			# двор: деревья и кусты там, где свободно
			for k in range(int((x1 - x0) * (z1 - z0) / 240.0)):
				var p := Vector2(rng.randf_range(x0 + 4.0, x1 - 4.0), rng.randf_range(z0 + 4.0, z1 - 4.0))
				if absf(p.x - (x0 + x1) * 0.5) < 3.0 or absf(p.y - (z0 + z1) * 0.5) < 3.0: continue
				if not _free(Rect2(p.x - 2.2, p.y - 2.2, 4.4, 4.4)): continue
				if k % 3 == 0: _bush(Vector3(p.x, 0.0, p.y))
				else: _tree(Vector3(p.x, 0.0, p.y), rng.randf_range(0.75, 1.15))

# середина двора: фонтан, клумбы вдоль дорожек, скамейки
func _courtyard(x0: float, x1: float, z0: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var half_x := (x1 - x0) * 0.5 - 18.0
	var half_z := (z1 - z0) * 0.5 - 18.0
	if half_x < 9.0 or half_z < 9.0: return
	var stone := Color(0.72, 0.69, 0.63)
	if _free(Rect2(cx - 4.0, cz - 4.0, 8.0, 8.0)):
		_fountain(Vector3(cx, 0.0, cz), stone)
		_occupy(Rect2(cx - 4.0, cz - 4.0, 8.0, 8.0))
		city.collision_rects.append(Rect2(cx - 3.0, cz - 3.0, 6.0, 6.0))
	# цветочные бордюры по обе стороны дорожки
	for side in [-3.1, 3.1]:
		for span in [[cz - half_z, cz - 8.0], [cz + 8.0, cz + half_z]]:
			var z: float = span[0]
			while z + 3.6 <= float(span[1]) + 0.1:
				if _free(Rect2(cx + side - 0.7, z, 1.4, 3.6)):
					_flowerbed(Vector3(cx + side, 0.0, z + 1.8), 1.1, 3.4, stone)
					_occupy(Rect2(cx + side - 0.7, z, 1.4, 3.6))
				z += 4.6
	# клумбы по четвертям и скамейки у поперечной дорожки
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(cx + sx * 9.5, 0.0, cz + sz * 8.0)
			if _free(Rect2(p.x - 3.0, p.z - 1.8, 6.0, 3.6)):
				_flowerbed(p, 5.4, 3.0, stone)
				_occupy(Rect2(p.x - 3.0, p.z - 1.8, 6.0, 3.6))
			var b := Vector3(cx + sx * 12.0, 0.0, cz + sz * 2.9)
			if _free(Rect2(b.x - 1.4, b.z - 0.8, 2.8, 1.6)):
				_bench(b, 0.0 if sz > 0.0 else PI)
				_occupy(Rect2(b.x - 1.4, b.z - 0.8, 2.8, 1.6))
				city.collision_rects.append(Rect2(b.x - 1.2, b.z - 0.5, 2.4, 1.0))

func _fountain(at: Vector3, stone: Color) -> void:
	_flat(at.x - 4.0, at.z - 4.0, at.x + 4.0, at.z + 4.0, -0.04, Color(0.62, 0.55, 0.46))
	for i in range(12):   # борт чаши
		var a := TAU * float(i) / 12.0
		_box(at + Vector3(cos(a) * 2.75, 0.28, sin(a) * 2.75), Vector3(0.45, 0.62, 1.52), stone, -a)
		_box(at + Vector3(cos(a) * 2.75, 0.63, sin(a) * 2.75), Vector3(0.62, 0.10, 1.66), stone.lightened(0.18), -a)
	for i in range(3):   # вода
		_box(at + Vector3(0, 0.36, 0), Vector3(4.9, 0.06 + 0.002 * i, 2.1), Color(0.20, 0.52, 0.66), PI * i / 3.0)
	_box(at + Vector3(0, 0.85, 0), Vector3(0.6, 1.7, 0.6), stone, PI / 4.0)
	for i in range(2):
		_box(at + Vector3(0, 1.70 + 0.01 * i, 0), Vector3(1.7, 0.18, 1.7), stone.lightened(0.12), PI / 4.0 * i, true)
	_box(at + Vector3(0, 2.25, 0), Vector3(0.14, 0.95, 0.14), Color(0.80, 0.93, 1.0), PI / 4.0)
	for i in range(10):   # струи
		var a := TAU * float(i) / 10.0
		for k in range(4):
			var r := 0.3 + 0.42 * k
			var y: float = [2.45, 2.35, 1.75, 0.80][k]
			_box(at + Vector3(cos(a) * r, y, sin(a) * r), Vector3(0.09, 0.26, 0.09), Color(0.78, 0.92, 1.0), -a, true)

func _flowerbed(at: Vector3, w: float, d: float, stone: Color) -> void:
	_box(at + Vector3(0, 0.02, 0), Vector3(w + 0.3, 0.22, d + 0.3), stone)
	_box(at + Vector3(0, 0.09, 0), Vector3(w, 0.16, d), Color(0.20, 0.30, 0.12))
	var colors := [Color(0.90, 0.22, 0.28), Color(1.0, 0.76, 0.16), Color(0.70, 0.40, 0.86), Color(0.96, 0.96, 0.92), Color(1.0, 0.48, 0.62)]
	var main_color: Color = colors[rng.randi() % colors.size()]
	var other: Color = colors[rng.randi() % colors.size()]
	var nx := maxi(2, int(w / 0.42)); var nz := maxi(2, int(d / 0.42))
	for i in range(nx):
		for j in range(nz):
			var p := at + Vector3(-w * 0.5 + (i + 0.5) * w / nx + rng.randf_range(-0.08, 0.08), 0.24 + rng.randf_range(-0.03, 0.08), -d * 0.5 + (j + 0.5) * d / nz + rng.randf_range(-0.08, 0.08))
			_gem(p, 0.105, 0.09, main_color if (i + j) % 3 != 0 else other, rng.randf() * PI)
			if (i + j) % 2 == 0: _gem(p + Vector3(0.11, -0.08, 0.06), 0.19, 0.10, Color(0.22, 0.46, 0.14), rng.randf() * PI)

# головка цветка или кустик листьев: пирамидка из четырёх граней
func _gem(at: Vector3, r: float, h: float, color: Color, yaw: float) -> void:
	var bk := _bucket("p", at)
	var top := at + Vector3(0, h, 0)
	for i in range(4):
		var a0 := yaw + TAU * i / 4.0; var a1 := yaw + TAU * (i + 1) / 4.0
		var left := at + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var right := at + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var n := Vector3(cos((a0 + a1) * 0.5) * h, r, sin((a0 + a1) * 0.5) * h).normalized()
		_quad(bk, left, top, top, right, n, color.lightened(0.10 * (i % 2)))

# спинка скамейки смотрит в +Z при yaw = 0
func _bench(at: Vector3, yaw: float) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var wood := Color(0.50, 0.30, 0.15)
	var iron := Color(0.14, 0.16, 0.18)
	for i in range(3):
		_box(at + basis * Vector3(0, 0.50, -0.22 + 0.21 * i), Vector3(2.2, 0.07, 0.17), wood, yaw, true)
	for i in range(2):
		_box(at + basis * Vector3(0, 0.76 + 0.22 * i, 0.34), Vector3(2.2, 0.16, 0.07), wood, yaw, true)
	for x in [-0.92, 0.92]:
		_box(at + basis * Vector3(x, 0.22, 0.02), Vector3(0.09, 0.52, 0.62), iron, yaw)
		_box(at + basis * Vector3(x, 0.72, 0.38), Vector3(0.09, 0.66, 0.07), iron, yaw)

func _street_greenery() -> void:
	for point in city.tree_points:
		_tree(point, rng.randf_range(0.95, 1.3))
	for s: float in STREETS:
		for side in [-1.0, 1.0]:
			var t := -270.0
			while t <= 262.0:
				var cross := false
				for o: float in STREETS:
					if absf(t - o) < 32.0: cross = true
				if not cross:
					for p: Vector3 in [Vector3(s + side * 22.5, 0, t), Vector3(t, 0, s + side * 22.5)]:
						if p.z < 262.0 and _free(Rect2(p.x - 1.0, p.z - 1.0, 2.0, 2.0)):
							_tree(p, rng.randf_range(0.8, 1.0))
							_box(p + Vector3(0, 0.09, 0), Vector3(1.8, 0.14, 1.8), Color(0.24, 0.18, 0.12))
				t += 17.0

func _tree(pos: Vector3, scale_value: float) -> void:
	var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value)
	_trees.append(Transform3D(basis, pos))

func _bush(pos: Vector3) -> void:
	_bushes.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3)), pos))

func _add_blob(st: SurfaceTool, center: Vector3, radius: Vector3, color: Color, rings := 5, segments := 8) -> void:
	for i in range(rings):
		var a0 := PI * float(i) / rings; var a1 := PI * float(i + 1) / rings
		for j in range(segments):
			var b0 := TAU * float(j) / segments; var b1 := TAU * float(j + 1) / segments
			var quad: Array = []
			for q in [[a0, b0], [a1, b0], [a1, b1], [a0, b1]]:
				var dir := Vector3(sin(q[0]) * cos(q[1]), cos(q[0]), sin(q[0]) * sin(q[1]))
				var wobble := 1.0 + 0.18 * sin(dir.x * 9.0 + dir.y * 7.0) * cos(dir.z * 8.0)
				quad.append([center + dir * radius * wobble, dir])
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_normal(quad[idx][1])
				var shade := 0.72 + 0.34 * clampf(quad[idx][1].y * 0.5 + 0.5, 0.0, 1.0)
				st.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
				st.add_vertex(quad[idx][0])

func _make_trees() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(6):   # ствол
		var a0 := TAU * float(i) / 6.0; var a1 := TAU * float(i + 1) / 6.0
		var n0 := Vector3(cos(a0), 0, sin(a0)); var n1 := Vector3(cos(a1), 0, sin(a1))
		for v in [[n0, 0.28, 0.0], [n1, 0.28, 0.0], [n1, 0.16, 3.2], [n0, 0.28, 0.0], [n1, 0.16, 3.2], [n0, 0.16, 3.2]]:
			st.set_normal(v[0]); st.set_color(Color(0.30, 0.20, 0.13)); st.add_vertex(v[0] * float(v[1]) + Vector3(0, float(v[2]), 0))
	_add_blob(st, Vector3(0, 4.5, 0), Vector3(2.0, 1.75, 2.0), Color(0.26, 0.46, 0.17))
	_add_blob(st, Vector3(0.95, 3.8, 0.4), Vector3(1.3, 1.1, 1.3), Color(0.30, 0.51, 0.18))
	_add_blob(st, Vector3(-0.8, 3.9, -0.6), Vector3(1.35, 1.15, 1.35), Color(0.22, 0.40, 0.15))
	_add_blob(st, Vector3(0.1, 5.7, -0.1), Vector3(1.2, 1.05, 1.2), Color(0.34, 0.54, 0.20))
	_scatter(st.commit(), _trees)
	var bush := SurfaceTool.new()
	bush.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(bush, Vector3(0, 0.45, 0), Vector3(0.9, 0.65, 0.9), Color(0.24, 0.43, 0.17), 4, 7)
	_add_blob(bush, Vector3(0.6, 0.32, 0.2), Vector3(0.55, 0.45, 0.55), Color(0.30, 0.50, 0.19), 3, 6)
	_scatter(bush.commit(), _bushes)
	var far := SurfaceTool.new()   # дальние деревья — всего несколько десятков треугольников
	far.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(far, Vector3(0, 3.6, 0), Vector3(2.2, 3.4, 2.2), Color(0.24, 0.42, 0.17), 3, 5)
	_scatter(far.commit(), _far_trees)

func _scatter(mesh: ArrayMesh, list: Array[Transform3D]) -> void:
	var cells := {}
	for t in list:
		var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not cells.has(key): cells[key] = []
		cells[key].append(t)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	for key in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[key].size()
		for i in range(cells[key].size()): mm.set_instance_transform(i, cells[key][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		add_child(mi)

func _street_lamps() -> void:
	var spots: Array[Transform3D] = []
	for s: float in STREETS:
		for side in [-1.0, 1.0]:
			var t := -266.0
			while t <= 262.0:
				var cross := false
				for o: float in STREETS:
					if absf(t - o) < 20.0: cross = true
				if not cross:
					for along_z in [true, false]:
						var p := Vector3(s + side * 10.4, 0, t) if along_z else Vector3(t, 0, s + side * 10.4)
						if p.z > 290.0: continue
						var arm := Vector3(-side, 0, 0) if along_z else Vector3(0, 0, -side)
						_box(p + Vector3(0, 2.9, 0), Vector3(0.16, 5.8, 0.16), Color(0.16, 0.18, 0.20))
						_box(p + arm * 0.55 + Vector3(0, 5.8, 0), Vector3(1.2 if along_z else 0.12, 0.12, 0.12 if along_z else 1.2), Color(0.16, 0.18, 0.20))
						var head := p + arm * 1.1 + Vector3(0, 5.72, 0)
						var bk := _bucket("g", head)
						var hs := Vector3(0.28, 0.0, 0.2)
						_quad(bk, head + Vector3(-hs.x, -0.1, -hs.z), head + Vector3(-hs.x, -0.1, hs.z), head + Vector3(hs.x, -0.1, hs.z), head + Vector3(hs.x, -0.1, -hs.z), Vector3.DOWN, Color.WHITE)
						for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
							var r := Vector3.UP.cross(n)
							var f := n * (0.28 if absf(n.x) > 0.5 else 0.2)
							var half := 0.2 if absf(n.x) > 0.5 else 0.28
							_quad(bk, head + f - r * half + Vector3(0, -0.1, 0), head + f - r * half + Vector3(0, 0.08, 0), head + f + r * half + Vector3(0, 0.08, 0), head + f + r * half + Vector3(0, -0.1, 0), n, Color.WHITE)
						spots.append(Transform3D(Basis.IDENTITY, Vector3(head.x, 0.14, head.z)))
				t += 34.0
	# пятна света на земле вместо настоящих источников — для телефона это почти бесплатно
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1)); grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5); tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64; tex.height = 64
	_pool = StandardMaterial3D.new()
	_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_pool.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2(13, 13)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = spots.size()
	for i in range(spots.size()): mm.set_instance_transform(i, spots[i])
	_pools = MultiMeshInstance3D.new()
	_pools.multimesh = mm
	_pools.material_override = _pool
	_pools.visible = false
	add_child(_pools)

# ---------- горизонт ----------
func _backdrop() -> void:
	# большая земля и река до горизонта
	_flat(-1600.0, -1600.0, 1600.0, -352.0, -0.75, Color(0.33, 0.43, 0.22))
	_flat(-1600.0, 352.0, 1600.0, 1600.0, -0.75, Color(0.33, 0.43, 0.22))
	_flat(-1600.0, -352.0, -350.0, 289.0, -0.75, Color(0.33, 0.43, 0.22))
	_flat(350.0, -352.0, 1600.0, 289.0, -0.75, Color(0.33, 0.43, 0.22))
	_flat(-1600.0, 289.0, -350.0, 352.0, -0.5, Color(0.10, 0.30, 0.42))
	_flat(350.0, 289.0, 1600.0, 352.0, -0.5, Color(0.10, 0.30, 0.42))
	_flat(-350.0, 323.0, 350.0, 352.0, -0.5, Color(0.10, 0.30, 0.42))
	_flat(-350.0, -352.0, 350.0, -350.0, -0.7, Color(0.45, 0.45, 0.43))
	# дальние кварталы
	for k in range(260):
		var x := rng.randf_range(-760.0, 760.0)
		var z := rng.randf_range(-380.0, 700.0)
		if absf(x) < 380.0 and z < 370.0: continue
		var tall := rng.randf() < 0.09
		var w := rng.randf_range(18.0, 34.0)
		var rect := Rect2(x - w * 0.5, z - w * 0.4, w, w * 0.8).grow(4.0)
		if not _free(rect): continue
		_occupy(rect)
		_building(Vector3(x, -0.75, z), w, w * 0.8, rng.randf_range(34.0, 66.0) if tall else rng.randf_range(9.0, 26.0), 2 if tall else [0, 1, 3, 4][rng.randi() % 4], false)
	for k in range(900):
		var a := rng.randf() * TAU
		var r := rng.randf_range(360.0, 820.0)
		var p := Vector3(cos(a) * r, -0.75, sin(a) * r)
		if p.z > 286.0 and p.z < 356.0: continue
		if absf(p.x) < 352.0 and absf(p.z) < 352.0: continue
		if absf(p.x) < 330.0 and p.z < -400.0 and p.z > -760.0: continue
		if _free(Rect2(p.x - 3.0, p.z - 3.0, 6.0, 6.0)):
			_far_trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.1, 2.0)), p))
	# холмы у самого горизонта
	for k in range(34):
		var a := TAU * float(k) / 34.0 + rng.randf_range(-0.05, 0.05)
		var c := Vector3(cos(a) * 1300.0, -1.0, sin(a) * 1300.0)
		var radius := rng.randf_range(190.0, 300.0)
		var height := rng.randf_range(45.0, 130.0)
		var color := Color(0.25, 0.38, 0.30).lerp(Color(0.34, 0.44, 0.44), rng.randf())
		var bk := _bucket("p", c)
		for i in range(10):
			var b0 := TAU * float(i) / 10.0; var b1 := TAU * float(i + 1) / 10.0
			var p0 := c + Vector3(cos(b0), 0, sin(b0)) * radius; var p1 := c + Vector3(cos(b1), 0, sin(b1)) * radius
			var q0 := c + Vector3(cos(b0) * radius * 0.35, height, sin(b0) * radius * 0.35); var q1 := c + Vector3(cos(b1) * radius * 0.35, height, sin(b1) * radius * 0.35)
			var n := Vector3(cos((b0 + b1) * 0.5), 0.7, sin((b0 + b1) * 0.5)).normalized()
			_quad(bk, p1, q1, q0, p0, n, color)
			_quad(bk, q1, c + Vector3(0, height * 1.18, 0), c + Vector3(0, height * 1.18, 0), q0, Vector3.UP, color.lightened(0.04))

func _plane_model(parent: Node3D) -> void:
	var white := StandardMaterial3D.new(); white.albedo_color = Color(0.93, 0.94, 0.96); white.roughness = 0.35
	var tail_color := StandardMaterial3D.new(); tail_color.albedo_color = Color(0.10, 0.30, 0.66); tail_color.roughness = 0.4
	var body := CapsuleMesh.new(); body.radius = 2.1; body.height = 36.0
	var parts := [[body, Vector3.ZERO, Vector3(0, 0, 90), white]]
	var wing := BoxMesh.new(); wing.size = Vector3(4.6, 0.45, 15.5)
	for s in [-1.0, 1.0]:
		parts.append([wing, Vector3(-1.5, -0.5, s * 8.5), Vector3(0, s * 20.0, 0), white])
		var stab := BoxMesh.new(); stab.size = Vector3(2.2, 0.3, 5.6)
		parts.append([stab, Vector3(-15.5, 0.5, s * 3.6), Vector3(0, s * 22.0, 0), white])
		var engine := CylinderMesh.new(); engine.top_radius = 1.0; engine.bottom_radius = 1.15; engine.height = 4.2
		parts.append([engine, Vector3(0.8, -1.9, s * 6.0), Vector3(0, 0, 90), tail_color])
	var fin := BoxMesh.new(); fin.size = Vector3(4.0, 7.0, 0.4)
	parts.append([fin, Vector3(-15.8, 4.4, 0), Vector3(0, 0, 24), tail_color])
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]; mi.position = part[1]; mi.rotation_degrees = part[2]; mi.material_override = part[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

# аэропорт, у которого стоит город: полоса, терминал, башня, самолёты
func _airport() -> void:
	_flat(-520.0, -640.0, 520.0, -590.0, -0.62, Color(0.20, 0.21, 0.23))
	for k in range(-12, 13):
		_flat(k * 40.0 - 9.0, -616.0, k * 40.0 + 9.0, -614.0, -0.58, Color(0.92, 0.92, 0.88))
	_flat(-330.0, -590.0, 330.0, -430.0, -0.66, Color(0.45, 0.45, 0.45))
	_walls(Vector3(-40.0, 0, -440.0), 210.0, 30.0, -0.7, 17.0, 2, Color(0.24, 0.42, 0.56))
	_roof_flat(Vector3(-40.0, 0, -440.0), 214.0, 34.0, 17.0)
	_box(Vector3(-40.0, 17.6, -440.0), Vector3(218.0, 1.1, 38.0), Color(0.90, 0.91, 0.93), 0.0, true)
	for x in [-120.0, -60.0, 0.0, 60.0]:
		_box(Vector3(x, 3.6, -470.0), Vector3(3.0, 2.6, 30.0), Color(0.72, 0.74, 0.78), 0.0, true)
	for x in [170.0, 240.0]:
		_box(Vector3(x, 7.0, -445.0), Vector3(52.0, 15.0, 34.0), Color(0.62, 0.66, 0.72))
		_box(Vector3(x, 15.2, -445.0), Vector3(44.0, 2.0, 36.0), Color(0.34, 0.38, 0.46))
		_box(Vector3(x, 5.0, -427.9), Vector3(34.0, 10.0, 0.4), Color(0.22, 0.25, 0.31))
	_box(Vector3(105.0, 24.0, -425.0), Vector3(8.0, 49.0, 8.0), Color(0.86, 0.85, 0.82))
	_box(Vector3(105.0, 49.0, -425.0), Vector3(13.0, 1.4, 13.0), Color(0.90, 0.90, 0.92), 0.0, true)
	_walls(Vector3(105.0, 0, -425.0), 12.0, 12.0, 49.7, 55.0, 2, Color(0.16, 0.34, 0.42))
	_box(Vector3(105.0, 55.7, -425.0), Vector3(14.0, 1.4, 14.0), Color(0.90, 0.90, 0.92), 0.0, true)
	_box(Vector3(105.0, 61.0, -425.0), Vector3(0.4, 10.0, 0.4), Color(0.80, 0.16, 0.12))
	for x in [-120.0, -60.0, 0.0, 60.0]:
		var parked := Node3D.new()
		parked.position = Vector3(x, 3.6, -500.0)
		parked.rotation_degrees.y = -90.0
		add_child(parked)
		_plane_model(parked)
	for k in range(2):
		var flyer := Node3D.new()
		flyer.position = Vector3(-900.0 + k * 1400.0, 150.0 + k * 90.0, -560.0 + k * 250.0)
		flyer.rotation_degrees.z = 4.0
		add_child(flyer)
		_plane_model(flyer)
		_flyers.append({"node": flyer, "speed": 46.0 + k * 14.0})

# ---------- объединение мелких неподвижных деталей (меньше нагрузка на телефон) ----------
func _dynamic_set() -> Dictionary:
	var out := {}
	var stack: Array = [city.moving_cars, city.city_buses, city.parked_city_vehicles, city.pedestrians, city.crossing_pedestrians,
		city.traffic_signal_heads, city.pedestrian_signal_heads, city.owned_city_car_nodes, city.owned_city_car_data,
		city.rental_car_data, city.rental_car_node, city.police_response_node, city.interactions]
	while not stack.is_empty():
		var item = stack.pop_back()
		if typeof(item) == TYPE_ARRAY:
			stack.append_array(item)
		elif typeof(item) == TYPE_DICTIONARY:
			stack.append_array((item as Dictionary).values())
		elif typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Node:
			out[item] = true
	return out

func _bake_static() -> void:
	_merge_tree(city.world_root, self, _dynamic_set(), CHUNK)

# склеивает неподвижные детали: цвет уходит в вершины, поэтому разные краски — одна отрисовка
func _merge_tree(source: Node, target: Node3D, skip: Dictionary, chunk: float) -> void:
	var groups := {}
	var stack: Array = [source]
	var merged: Array = []
	var to_local := target.global_transform.affine_inverse()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if skip.has(node) or (node is Node3D and not (node as Node3D).visible): continue
		stack.append_array(node.get_children())
		if not (node is MeshInstance3D): continue
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh == null or mi.skin != null: continue
		var mats: Array = []
		var ok := true
		for s in range(mesh.get_surface_count()):
			var m := mi.get_active_material(s)
			if not (m is StandardMaterial3D) or (m as StandardMaterial3D).emission_enabled or (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				ok = false
				break
			mats.append(m)
		if not ok or mats.is_empty(): continue
		var xform: Transform3D = to_local * mi.global_transform
		var cell := Vector2i(floori(xform.origin.x / chunk), floori(xform.origin.z / chunk))
		for s in range(mesh.get_surface_count()):
			var m := mats[s] as StandardMaterial3D
			var arrays := mesh.surface_get_arrays(s)
			var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and m.albedo_texture != null
			var has_tangent: bool = arrays[Mesh.ARRAY_TANGENT] != null and m.normal_enabled
			var key := [cell, snappedf(m.roughness, 0.4), snappedf(m.metallic, 0.4), m.albedo_texture, m.normal_texture if m.normal_enabled else null,
				m.uv1_scale if m.albedo_texture != null else Vector3.ONE, m.cull_mode, m.shading_mode, has_uv, has_tangent]
			if not groups.has(key):
				groups[key] = {"mat": m, "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "t": PackedFloat32Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
			_append_surface(groups[key], arrays, xform, m.albedo_color, m.vertex_color_use_as_albedo, has_uv, has_tangent)
		merged.append(mi)
	for key in groups:
		var g: Dictionary = groups[key]
		if g.v.is_empty(): continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		if not g.uv.is_empty(): arr[Mesh.ARRAY_TEX_UV] = g.uv
		if not g.t.is_empty(): arr[Mesh.ARRAY_TANGENT] = g.t
		arr[Mesh.ARRAY_COLOR] = g.c
		arr[Mesh.ARRAY_INDEX] = g.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := (g.mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = Color.WHITE
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		var out := MeshInstance3D.new()
		out.mesh = mesh
		out.material_override = mat
		target.add_child(out)
	for mi: MeshInstance3D in merged:
		# дочерние узлы (подписи и т.п.) должны остаться видимыми
		if mi.get_child_count() == 0: mi.visible = false
		else: mi.layers = 0

func _append_surface(g: Dictionary, arrays: Array, xform: Transform3D, tint: Color, use_vertex: bool, has_uv: bool, has_tangent: bool) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var base: int = g.v.size()
	var normal_basis := xform.basis.inverse().transposed()
	g.v.append_array(xform * verts)
	for n in normals:
		g.n.append((normal_basis * n).normalized())
	if has_uv: g.uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
	var colors = arrays[Mesh.ARRAY_COLOR] if use_vertex else null
	for k in range(verts.size()):
		g.c.append(tint * colors[k] if colors != null else tint)
	if has_tangent:
		var t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
		for k in range(0, t.size(), 4):
			var v := (xform.basis * Vector3(t[k], t[k + 1], t[k + 2])).normalized()
			g.t.append_array([v.x, v.y, v.z, t[k + 3]])
	var mirrored := xform.basis.determinant() < 0.0
	var index = arrays[Mesh.ARRAY_INDEX]
	var count: int = index.size() if index != null else verts.size()
	for k in range(0, count - 2, 3):
		var a: int = index[k] if index != null else k
		var b: int = index[k + 1] if index != null else k + 1
		var c: int = index[k + 2] if index != null else k + 2
		if mirrored: g.i.append_array([base + a, base + c, base + b])
		else: g.i.append_array([base + a, base + b, base + c])

# у шаров, капсул и цилиндров по умолчанию тысячи треугольников — столько не нужно
func _lower_detail(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if mesh is SphereMesh:
			mesh.radial_segments = 12; mesh.rings = 6
		elif mesh is CapsuleMesh:
			mesh.radial_segments = 10; mesh.rings = 3
		elif mesh is CylinderMesh:
			mesh.radial_segments = mini(mesh.radial_segments, 12); mesh.rings = 0
	elif node is Label3D:
		(node as Label3D).visibility_range_end = 70.0
	for child in node.get_children():
		_lower_detail(child)

# неподвижную мелочь машины (отделку, номера, зеркала) склеиваем внутри самой машины
func _merge_car_trim() -> void:
	var cars: Array = city.moving_cars + city.parked_city_vehicles + city.owned_city_car_data
	if not city.rental_car_data.is_empty(): cars.append(city.rental_car_data)
	for data in cars:
		var car = data.get("node")
		if not (car is Node3D) or not is_instance_valid(car): continue
		var skip := {}
		for key in data:
			if key == "node": continue
			var value = data[key]
			for item in (value if value is Array else [value]):
				if typeof(item) == TYPE_OBJECT and is_instance_valid(item) and item is Node: skip[item] = true
				elif item is Material:   # кузов перекрашивается — его детали не трогаем
					for child in car.get_children():
						if child is MeshInstance3D and child.material_override == item: skip[child] = true
		_merge_tree(car, car, skip, 1000.0)

# ---------- кузов легковой машины: плавный профиль вместо коробок ----------
static var _car_cache: Array = []

static func _extrude(profile: Array, half_top: float, half_bottom: float, y_low: float, y_high: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := func(y: float) -> float: return lerpf(half_bottom, half_top, clampf((y - y_low) / maxf(0.01, y_high - y_low), 0.0, 1.0))
	var points := PackedVector2Array()
	for p in profile: points.append(p)
	var tris := Geometry2D.triangulate_polygon(points)
	for side in [-1.0, 1.0]:
		for k in range(0, tris.size(), 3):
			var tri := [points[tris[k]], points[tris[k + 1]], points[tris[k + 2]]]
			var cross: float = (tri[1] - tri[0]).cross(tri[2] - tri[0])
			if (cross > 0.0) == (side > 0.0): tri = [tri[0], tri[2], tri[1]]
			for q: Vector2 in tri:
				st.set_normal(Vector3(0, 0.12, side).normalized())
				st.add_vertex(Vector3(q.x, q.y, side * float(width.call(q.y))))
	var area := 0.0
	for i in range(points.size()):
		area += points[i].cross(points[(i + 1) % points.size()])
	for i in range(points.size()):
		var a := points[i]; var b := points[(i + 1) % points.size()]
		var edge := (b - a).normalized()
		var n := Vector2(edge.y, -edge.x) * signf(area)
		var wa := float(width.call(a.y)); var wb := float(width.call(b.y))
		var quad := [Vector3(a.x, a.y, -wa), Vector3(b.x, b.y, -wb), Vector3(b.x, b.y, wb), Vector3(a.x, a.y, wa)]
		var order := [0, 1, 2, 0, 2, 3]
		if (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(Vector3(n.x, n.y, 0)) > 0.0: order = [0, 2, 1, 0, 3, 2]
		for idx in order:
			st.set_normal(Vector3(n.x, n.y, 0))
			st.add_vertex(quad[idx])
	return st.commit()

static func car_shell(car: Node3D, body: Material, roof: Material, glass: Material) -> void:
	if _car_cache.is_empty():
		var lower := [Vector2(-2.28, 0.52), Vector2(-2.30, 1.14), Vector2(-2.05, 1.30), Vector2(-1.35, 1.34), Vector2(0.98, 1.32), Vector2(1.62, 1.20), Vector2(2.18, 1.06), Vector2(2.32, 0.80), Vector2(2.26, 0.50), Vector2(1.90, 0.46), Vector2(1.72, 0.82), Vector2(1.34, 0.92), Vector2(0.96, 0.82), Vector2(0.80, 0.46), Vector2(-0.80, 0.46), Vector2(-0.96, 0.82), Vector2(-1.34, 0.92), Vector2(-1.72, 0.82), Vector2(-1.90, 0.46)]
		var cabin := [Vector2(-1.55, 1.30), Vector2(-1.05, 1.98), Vector2(0.28, 2.02), Vector2(1.08, 1.30)]
		var lid := [Vector2(-1.09, 1.94), Vector2(-0.95, 2.08), Vector2(-0.20, 2.14), Vector2(0.30, 2.06), Vector2(0.34, 1.97)]
		_car_cache = [_extrude(lower, 0.90, 0.97, 0.5, 1.35), _extrude(cabin, 0.70, 0.86, 1.3, 2.0), _extrude(lid, 0.70, 0.74, 1.95, 2.14)]
	var mats := [body, glass, roof]
	for i in range(3):
		var mi := MeshInstance3D.new()
		mi.mesh = _car_cache[i]
		mi.material_override = mats[i]
		car.add_child(mi)
	for side in [-1.0, 1.0]:   # средняя стойка
		var pillar := MeshInstance3D.new()
		var bar := BoxMesh.new(); bar.size = Vector3(0.11, 0.70, 0.05)
		pillar.mesh = bar; pillar.material_override = body
		pillar.position = Vector3(-0.28, 1.64, side * 0.80)
		pillar.rotation.x = -side * 0.22
		car.add_child(pillar)
