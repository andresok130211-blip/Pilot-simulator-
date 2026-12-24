extends Node3D
# Разрушение настоящей 3D-модели самолёта: по повреждениям из sim.js треугольники модели
# отрываются (крылья, хвост, нос, двигатели) и падают на землю, либо сминаются.

var plane: Node3D
var inst: Node3D
var lv := {}            # часть -> уже применённый уровень
var deb: Array = []
var lo := Vector3.ZERO
var hi := Vector3.ZERO
var gy := 0.0
var fell := 0.0
var vfall := 0.0
var sinking := false
var noise := FastNoiseLite.new()
var rear := false       # двигатели на хвосте (CRJ)

# повреждения на стоящем самолёте (ангар, осмотр): меняем модель без летящих обломков
static func show_static(pl: Node3D, holder: Node, parts: Dictionary, is_rear: bool) -> void:
	if parts.is_empty() or pl == null: return
	var br: Node3D = (load("res://breakup.gd") as GDScript).new()
	holder.add_child(br)
	br.call("start", pl)
	br.set("rear", is_rear)
	br.call("apply", parts, 0.0, false)
	br.queue_free()

func start(pl: Node3D) -> void:
	plane = pl
	inst = plane.get_child(0) as Node3D
	top_level = true
	noise.frequency = 0.45
	var first := true
	for mi in _meshes(inst):
		var m := mi as MeshInstance3D
		var bb: AABB = (plane.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		if first:
			lo = bb.position; hi = bb.end; first = false
		else:
			lo = lo.min(bb.position); hi = hi.max(bb.end)

func _meshes(n: Node) -> Array:
	var out: Array = []
	var stk: Array = [n]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		for c in nd.get_children(): stk.append(c)
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh != null and (nd as MeshInstance3D).visible:
			out.append(nd)
	return out

# к какой части относится точка (в координатах самолёта: нос — в сторону -Z, правое крыло +X)
func _region(p: Vector3, tail_cut: float, nose_cut: float) -> String:
	var u: float = (p.x - (lo.x + hi.x) * 0.5) / maxf((hi.x - lo.x) * 0.5, 0.1)
	var w: float = (p.z - lo.z) / maxf(hi.z - lo.z, 0.1)
	var y: float = (p.y - lo.y) / maxf(hi.y - lo.y, 0.1)
	var au := absf(u)
	var side := "R" if u > 0.0 else "L"
	if rear:
		if au > 0.085 and au < 0.3 and w > 0.58 and w < 0.76 and y < 0.5: return "eng" + side
	elif au > 0.19 and au < 0.47 and w > 0.26 and w < 0.56 and y < 0.2: return "eng" + side
	if w > tail_cut and au < 0.5: return "tail"
	if au > 0.72: return "tip" + side
	if au > 0.2: return "wing" + side
	if w < nose_cut: return "nose"
	return ""

# parts: часть -> уровень (<1 смять, >=1 оторвать). speed — скорость самолёта, м/с
func apply(parts: Dictionary, speed: float, fire: bool) -> void:
	var cut := {}
	var dent := {}
	for k in parts:
		var key := str(k)
		var val := float(parts[k])
		if val <= float(lv.get(key, 0.0)) or key == "gear": continue
		var was := float(lv.get(key, 0.0))
		lv[key] = val
		if was >= 1.0: continue
		if val >= 1.0: cut[key] = val
		else: dent[key] = val
	if cut.is_empty() and dent.is_empty(): return
	# крыло отрывается вместе с законцовкой и двигателем под ним
	for s in ["L", "R"]:
		if cut.has("wing" + s):
			cut["tip" + s] = cut["wing" + s]
			if not rear: cut["eng" + s] = cut["wing" + s]
	var tail_cut := 0.64 if float(parts.get("tail", 0.0)) >= 1.4 else 0.78
	var nose_cut := 0.17 if float(parts.get("nose", 0.0)) >= 1.4 else 0.12
	var chunks := {}
	for mi in _meshes(inst):
		var m0 := mi as MeshInstance3D
		_process_mesh(m0, cut, dent, tail_cut, nose_cut, chunks)
	for key in chunks:
		_spawn(str(key), chunks[key], speed, fire)
	# подвижные накладки, огни и прочее на оторванных частях прячем
	for c in plane.get_children():
		if c == inst or not (c is Node3D) or c is Light3D: continue
		var n := c as Node3D
		if n.position.length() < 0.5: continue
		if cut.has(_region(n.position, tail_cut, nose_cut)): n.visible = false

# треугольники дробятся по длинным рёбрам, чтобы разлом шёл по границе части, а не по крупным полигонам
var _p := PackedVector3Array()
var _n := PackedVector3Array()
var _u := PackedVector2Array()
var _c := PackedColorArray()
var _edge := 2.0
var _cut := {}
var _dent := {}
var _tc := 0.78
var _nc := 0.12
var _out := {}

class Soup:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var m: Material

func _mid(a: int, b: int) -> int:
	var i := _p.size()
	_p.append((_p[a] + _p[b]) * 0.5)
	if not _n.is_empty(): _n.append((_n[a] + _n[b]).normalized())
	if not _u.is_empty(): _u.append((_u[a] + _u[b]) * 0.5)
	if not _c.is_empty(): _c.append(_c[a].lerp(_c[b], 0.5))
	return i

func _tri(a: int, b: int, c: int, depth: int) -> void:
	var ab := _p[a].distance_squared_to(_p[b])
	var bc := _p[b].distance_squared_to(_p[c])
	var ca := _p[c].distance_squared_to(_p[a])
	var mx := maxf(ab, maxf(bc, ca))
	if mx > _edge * _edge and depth < 8:
		if mx == ab:
			var m := _mid(a, b); _tri(a, m, c, depth + 1); _tri(m, b, c, depth + 1)
		elif mx == bc:
			var m2 := _mid(b, c); _tri(a, b, m2, depth + 1); _tri(a, m2, c, depth + 1)
		else:
			var m3 := _mid(c, a); _tri(a, b, m3, depth + 1); _tri(m3, b, c, depth + 1)
		return
	var r := _region((_p[a] + _p[b] + _p[c]) / 3.0, _tc, _nc)
	var key := r if _cut.has(r) else ""
	if not _cut.has(r): key = "keep"
	if not _out.has(key): _out[key] = Soup.new()
	var d: Soup = _out[key]
	for i in [a, b, c]:
		var k := int(i)
		d.v.append(_dented(_p[k]) if key == "keep" else _p[k])
		if not _n.is_empty(): d.n.append(_n[k])
		if not _u.is_empty(): d.uv.append(_u[k])
		if not _c.is_empty(): d.c.append(_c[k])

# смятие металла: общие вершины сдвигаются одинаково, поэтому обшивка не расползается
func _dented(p: Vector3) -> Vector3:
	if _dent.is_empty(): return p
	var r := _region(p, _tc, _nc)
	if not _dent.has(r): return p
	var k: float = (hi.z - lo.z) * 0.025 * float(_dent[r])
	var off := Vector3(noise.get_noise_3dv(p), noise.get_noise_3dv(p + Vector3(31, 7, 3)), noise.get_noise_3dv(p + Vector3(5, 41, 19))) * k * 1.4
	if r == "nose": off.z += k * 0.9
	if r.begins_with("tip") or r.begins_with("wing"): off.y += absf(p.x) * 0.05 * float(_dent[r])
	return p + off

func _arrays(d: Soup, xf: Transform3D, nb: Basis, shift: Vector3) -> Array:
	var v: PackedVector3Array = d.v
	for i in range(v.size()): v[i] = xf * v[i] - shift
	var ar: Array = []
	ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = v
	var n: PackedVector3Array = d.n
	if not n.is_empty():
		for i in range(n.size()): n[i] = (nb * n[i]).normalized()
		ar[Mesh.ARRAY_NORMAL] = n
	if not d.uv.is_empty(): ar[Mesh.ARRAY_TEX_UV] = d.uv
	if not d.c.is_empty(): ar[Mesh.ARRAY_COLOR] = d.c
	return ar

func _process_mesh(mi: MeshInstance3D, cut: Dictionary, dent: Dictionary, tail_cut: float, nose_cut: float, chunks: Dictionary) -> void:
	var src: Mesh = mi.mesh
	var xf: Transform3D = plane.global_transform.affine_inverse() * mi.global_transform
	var inv := xf.affine_inverse()
	var nb := xf.basis.orthonormalized()
	var bb: AABB = xf * mi.get_aabb()
	# меш, не задевающий ни одну повреждённую часть, не трогаем
	var hit := false
	for i in range(8):
		if cut.has(_region(bb.get_endpoint(i), tail_cut, nose_cut)) or dent.has(_region(bb.get_endpoint(i), tail_cut, nose_cut)): hit = true
	if not hit and bb.size.length() < (hi.z - lo.z) * 0.2: return
	_cut = cut; _dent = dent; _tc = tail_cut; _nc = nose_cut
	_edge = (hi.z - lo.z) * 0.05
	var keep := ArrayMesh.new()
	var mats: Array = []
	for si in range(src.get_surface_count()):
		var mat: Material = mi.get_active_material(si)
		var ar: Array = src.surface_get_arrays(si)
		var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if ar[Mesh.ARRAY_INDEX] != null: idx = ar[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx.resize(vs.size())
			for i in range(idx.size()): idx[i] = i
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if src is ArrayMesh: prim = (src as ArrayMesh).surface_get_primitive_type(si)
		# в некоторых моделях (CRJ200) есть линии-кромки: как треугольники они дали бы белые «иглы»
		if prim == Mesh.PRIMITIVE_LINES:
			var lv3 := PackedVector3Array()
			for t in range(0, idx.size() - 1, 2):
				var a := xf * vs[idx[t]]
				var b := xf * vs[idx[t + 1]]
				if cut.has(_region((a + b) * 0.5, tail_cut, nose_cut)) or cut.has(_region(a, tail_cut, nose_cut)) or cut.has(_region(b, tail_cut, nose_cut)): continue
				lv3.append(inv * _dented(a)); lv3.append(inv * _dented(b))
			if not lv3.is_empty():
				var la: Array = []
				la.resize(Mesh.ARRAY_MAX)
				la[Mesh.ARRAY_VERTEX] = lv3
				keep.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, la)
				mats.append(mat)
			continue
		if prim != Mesh.PRIMITIVE_TRIANGLES: continue
		_p = PackedVector3Array(); _p.resize(vs.size())
		for i in range(vs.size()): _p[i] = xf * vs[i]
		_n = PackedVector3Array()
		if ar[Mesh.ARRAY_NORMAL] != null:
			_n.resize(vs.size())
			var sn: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
			for i in range(vs.size()): _n[i] = nb * sn[i]
		_u = PackedVector2Array()
		if ar[Mesh.ARRAY_TEX_UV] != null: _u = ar[Mesh.ARRAY_TEX_UV]
		_c = PackedColorArray()
		if ar[Mesh.ARRAY_COLOR] != null: _c = ar[Mesh.ARRAY_COLOR]
		_out = {}
		for t in range(0, idx.size() - 2, 3):
			_tri(idx[t], idx[t + 1], idx[t + 2], 0)
		for key in _out:
			var d: Soup = _out[key]
			if str(key) == "keep":
				keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(d, inv, inv.basis.orthonormalized(), Vector3.ZERO))
				mats.append(mat)
			else:
				if not chunks.has(key): chunks[key] = []
				d.m = mat
				(chunks[key] as Array).append(d)
	mi.skin = null
	mi.mesh = keep
	for i in range(mats.size()): mi.set_surface_override_material(i, mats[i])

func _spawn(key: String, surfs: Array, speed: float, fire: bool) -> void:
	var sum := Vector3.ZERO
	var cnt := 0
	var bmin := Vector3.ONE * 1e9
	var bmax := -Vector3.ONE * 1e9
	for d in surfs:
		for p in (d as Soup).v:
			sum += p; cnt += 1
			bmin = bmin.min(p); bmax = bmax.max(p)
	if cnt == 0: return
	var cen := sum / float(cnt)
	var mesh := ArrayMesh.new()
	for d in surfs:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(d, Transform3D.IDENTITY, Basis.IDENTITY, cen))
		if d.m != null: mesh.surface_set_material(mesh.get_surface_count() - 1, d.m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	mi.global_transform = Transform3D(plane.global_transform.basis, plane.global_transform * cen)
	var side := signf(cen.x) if absf(cen.x) > 1.0 else 0.0
	var out: Vector3 = plane.global_transform.basis * Vector3(side * randf_range(2.0, 6.0), randf_range(1.0, 4.0), randf_range(-1.0, 4.0))
	var fwd: Vector3 = -plane.global_transform.basis.z
	var ext := bmax - bmin
	deb.append({"n": mi, "v": fwd * speed * 0.35 + out, "w": Vector3(randf_range(-1.6, 1.6), randf_range(-1.2, 1.2), side * randf_range(-2.0, -0.5) if side != 0.0 else randf_range(-1.0, 1.0)), "h": maxf(minf(ext.x, minf(ext.y, ext.z)) * 0.35, 0.15), "rest": false})
	if fire and (key.begins_with("wing") or key.begins_with("eng") or key == "tail"):
		_flame(mi, 2.4)
		_flame(plane, 2.0, Vector3(cen.x * 0.3, cen.y, cen.z))

func _flame(parent: Node3D, size: float, pos := Vector3.ZERO) -> void:
	var p := CPUParticles3D.new()
	p.amount = 24; p.lifetime = 1.1; p.local_coords = false
	var q := QuadMesh.new(); q.size = Vector2(size, size); p.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var gt := GradientTexture2D.new(); gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5); gt.width = 32; gt.height = 32
	var gg := Gradient.new(); gg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)]); gt.gradient = gg
	m.albedo_texture = gt
	p.material_override = m
	p.direction = Vector3.UP; p.spread = 20.0; p.initial_velocity_min = 2.0; p.initial_velocity_max = 5.0; p.gravity = Vector3(0, 2, 0)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.85, 0.35, 0.95), Color(1, 0.35, 0.03, 0.75), Color(0.08, 0.08, 0.08, 0.6), Color(0.1, 0.1, 0.1, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.position = pos

# крушение: фюзеляж без шасси ложится на землю (или падает с высоты)
func drop() -> void:
	sinking = true

# vel — скорость самолёта относительно земли (земля «едет» под неподвижным самолётом)
var ground_vel := Vector3.ZERO
func set_motion(ground_y: float, vel: Vector3) -> void:
	gy = ground_y
	ground_vel = vel

# свой _process: после крушения игра перестаёт слать состояние, а обломки должны долететь
func _process(delta: float) -> void:
	if not is_instance_valid(plane): return
	var d := minf(delta, 0.05)
	var vel := ground_vel
	if sinking and is_instance_valid(inst):
		var low: float = plane.global_position.y + lo.y + (hi.y - lo.y) * 0.06 - fell
		if low > gy:
			vfall += 9.8 * d
			var step := minf(vfall * d, low - gy)
			fell += step
			inst.global_position.y -= step
	for o in deb:
		var n: Node3D = o.n
		var v: Vector3 = o.v
		if not o.rest:
			v.y -= 9.8 * d
			n.rotate_object_local((o.w as Vector3).normalized(), (o.w as Vector3).length() * d)
		n.global_position += (v - vel) * d
		if n.global_position.y < gy + float(o.h):
			n.global_position.y = gy + float(o.h)
			v.y = -v.y * 0.22 if v.y < -3.0 else 0.0
			var fr := maxf(0.0, 1.0 - d * 1.6)
			v.x *= fr; v.z *= fr
			o.w = (o.w as Vector3) * maxf(0.0, 1.0 - d * 3.0)
			if Vector2(v.x, v.z).length() < 0.6 and absf(v.y) < 0.6:
				v = Vector3.ZERO
				o.rest = true
		o.v = v
