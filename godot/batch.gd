extends RefCounted
## Объединяет неподвижные детали с одинаковым материалом в один меш: картинка та же,
## а команд отрисовки и узлов в сцене в разы меньше (главная причина лагов на телефоне).
## Всё, на что ссылаются скрипты (кнопки, рычаги, колёса, огни, боты, машины), не объединяется:
## такие узлы остаются «якорями», и их неподвижные детали собираются внутри них же.

static var _props := {}
## Уже собранные меши: одинаковые борты и машины на разных стоянках делят одну копию в видеопамяти.
static var _built := {}

## roots — где объединять; holders — объекты, в чьих переменных лежат ссылки на подвижные узлы;
## cell — размер клетки (м), чтобы большой меш не рисовался целиком (0 — без деления).
static func merge(roots: Array, holders: Array, cell := 0.0, use_meta := true) -> Vector2i:
	var pinned := {}
	var pinned_mats := {}
	for h in holders:
		for p in h.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: _refs(h.get(p.name), pinned, pinned_mats, 0)
	var sigs := {}
	var total := Vector2i.ZERO
	for root: Node3D in roots:
		if use_meta: _meta_refs(root, pinned, pinned_mats)
		total += _merge_one(root, pinned, pinned_mats, sigs, cell)
	return total

static func _merge_one(root: Node3D, pinned: Dictionary, pinned_mats: Dictionary, sigs: Dictionary, cell: float) -> Vector2i:
	var groups := {}
	_collect(root, root, Transform3D.IDENTITY, pinned, pinned_mats, sigs, cell, groups)
	var parts := 0
	var batches := 0
	var emptied := {}
	for key in groups:
		var g: Dictionary = groups[key]
		var list: Array = g.list
		if list.size() < 2 and not g.has("force"): continue
		var shape: Array = []
		for e in list:
			shape.append(_shape_of((e[0] as MeshInstance3D).mesh))
			shape.append(e[1])
			shape.append(e[2])
			emptied[e[0]] = int(emptied.get(e[0], 0)) + 1
		var ref: Variant = _built.get(shape)
		var mesh: ArrayMesh = (ref as WeakRef).get_ref() if ref != null else null
		if mesh == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for e in list:
				st.append_from((e[0] as MeshInstance3D).mesh, e[1], (g.flip as Transform3D) * (e[2] as Transform3D))
			mesh = st.commit()
			_built[shape] = weakref(mesh)
		var out := MeshInstance3D.new()
		out.mesh = mesh
		out.transform = g.flip
		out.material_override = g.mat
		out.cast_shadow = g.shadow
		out.layers = g.layers
		out.visibility_range_begin = g.vbegin
		out.visibility_range_end = g.vend
		(g.anchor as Node3D).add_child(out)
		parts += list.size()
		batches += 1
	# Исходные детали убираем: лишние узлы замедляют и отрисовку, и перемещение сцены.
	for mi: MeshInstance3D in emptied:
		if mi.get_child_count() == 0:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		else:
			mi.mesh = null
	return Vector2i(parts, batches)

static func _refs(v: Variant, pinned: Dictionary, mats: Dictionary, depth: int) -> void:
	if depth > 6: return
	if v is Array:
		for x in v: _refs(x, pinned, mats, depth + 1)
	elif v is Dictionary:
		for x in v.values(): _refs(x, pinned, mats, depth + 1)
		for x in v.keys():
			if x is Object: _refs(x, pinned, mats, depth + 1)
	elif v is Object and is_instance_valid(v):
		if v is Node:
			pinned[v] = true
		elif v is Material:
			mats[v] = true

static func _meta_refs(n: Node, pinned: Dictionary, mats: Dictionary) -> void:
	for k in n.get_meta_list(): _refs(n.get_meta(k), pinned, mats, 0)
	for c in n.get_children(): _meta_refs(c, pinned, mats)

## Узел, чьи положение или видимость могут меняться во время игры.
static func _is_anchor(n: Node, pinned: Dictionary) -> bool:
	if pinned.has(n) or n.get_script() != null or n is Skeleton3D: return true
	if not n.get_groups().is_empty(): return true
	return n is Node3D and not (n as Node3D).visible

static func _collect(n: Node, anchor: Node3D, xf: Transform3D, pinned: Dictionary, pinned_mats: Dictionary, sigs: Dictionary, cell: float, groups: Dictionary) -> void:
	# Помеченные на удаление (прежняя кабина, обрезанные части модели) ещё в дереве до конца кадра:
	# если их склеить, они останутся в новом меше навсегда.
	if n.is_queued_for_deletion(): return
	# Сцены с анимациями не трогаем целиком: их узлы двигает AnimationPlayer по именам.
	for c in n.get_children():
		if c is AnimationPlayer: return
	if n != anchor and n is Node3D and _is_anchor(n, pinned):
		anchor = n
		xf = Transform3D.IDENTITY
	if n is MeshInstance3D and not (pinned.has(n) or n.get_script() != null or not n.get_groups().is_empty()):
		_add(n as MeshInstance3D, anchor, xf, pinned_mats, sigs, cell, groups)
	for c in n.get_children():
		var next := xf
		if c is Node3D: next = xf * (c as Node3D).transform
		# top_level не наследует положение родителя — такой узел сам себе якорь.
		if c is Node3D and (c as Node3D).top_level: continue
		_collect(c, anchor, next, pinned, pinned_mats, sigs, cell, groups)

static func _add(mi: MeshInstance3D, anchor: Node3D, xf: Transform3D, pinned_mats: Dictionary, sigs: Dictionary, cell: float, groups: Dictionary) -> void:
	var mesh := mi.mesh
	if mesh == null or not mi.visible or mi.skin != null or mi.get_parent() is Skeleton3D: return
	if mi.material_overlay != null or mi.transparency > 0.0: return
	if mesh is ArrayMesh:
		if (mesh as ArrayMesh).get_blend_shape_count() > 0: return
		# При неравномерном масштабе склейка исказила бы нормали (освещение).
		var sc := xf.basis.get_scale().abs()
		if maxf(sc.x, maxf(sc.y, sc.z)) > 1.05 * minf(sc.x, minf(sc.y, sc.z)): return
	# Зеркальные детали собираются отдельно: меш строится «прямым», а узел отражается, как оригиналы.
	var mirrored := xf.basis.determinant() < 0.0
	var flip := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO) if mirrored else Transform3D.IDENTITY
	# Меш объединяется только целиком: все его поверхности должны подходить.
	var entries: Array = []
	for si in mesh.get_surface_count():
		var mat := mi.get_active_material(si)
		if not mat is BaseMaterial3D: return
		var bm := mat as BaseMaterial3D
		if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS: return
		if bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED: return
		if (bm.uv1_triplanar and not bm.uv1_world_triplanar) or bm.blend_mode != BaseMaterial3D.BLEND_MODE_MIX: return
		var fmt := -1
		if mesh is ArrayMesh:
			var am := mesh as ArrayMesh
			if am.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES: return
			fmt = am.surface_get_format(si) & (Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_INDEX)
		entries.append([si, mat, fmt])
	var cx := 0
	var cz := 0
	if cell > 0.0:
		var p: Vector3 = xf * mesh.get_aabb().get_center()
		cx = floori(p.x / cell)
		cz = floori(p.z / cell)
	for e in entries:
		var mat: Material = e[1]
		var sig: Variant = mat if pinned_mats.has(mat) else _signature(mat, sigs)
		var key := [anchor, sig, e[2], mi.cast_shadow, mi.layers, mi.visibility_range_begin, mi.visibility_range_end, cx, cz, mirrored]
		if not groups.has(key):
			groups[key] = {"anchor": anchor, "flip": flip, "mat": mat, "shadow": mi.cast_shadow, "layers": mi.layers, "vbegin": mi.visibility_range_begin, "vend": mi.visibility_range_end, "list": []}
		groups[key].list.append([mi, e[0], xf])
		# Многоповерхностный меш удаляется целиком, значит переносить надо и одиночные поверхности.
		if entries.size() > 1: groups[key]["force"] = true
## Одинаковые по всем параметрам материалы дают равные списки значений (ключи словаря сравнивают их по содержимому).
static func _signature(mat: Material, cache: Dictionary) -> Array:
	if cache.has(mat): return cache[mat]
	var cls := mat.get_class()
	if not _props.has(cls):
		var names: Array[StringName] = []
		# Список берётся у класса, а не у экземпляра: «неосвещаемый» материал скрывает часть свойств,
		# и по такому неполному списку разные материалы считались бы одинаковыми.
		for p in ClassDB.class_get_property_list(cls):
			if p.usage & PROPERTY_USAGE_STORAGE and not str(p.name).begins_with("resource"): names.append(p.name)
		_props[cls] = names
	var s: Array = [cls]
	for name in _props[cls]: s.append(mat.get(name))
	cache[mat] = s
	return s

## Описание формы меша: одинаковые примитивы равны, даже если это разные объекты.
static func _shape_of(mesh: Mesh) -> Variant:
	if mesh is BoxMesh:
		var b := mesh as BoxMesh
		return [1, b.size, b.subdivide_width, b.subdivide_height, b.subdivide_depth]
	if mesh is CylinderMesh:
		var c := mesh as CylinderMesh
		return [2, c.top_radius, c.bottom_radius, c.height, c.radial_segments, c.rings, c.cap_top, c.cap_bottom]
	if mesh is SphereMesh:
		var s := mesh as SphereMesh
		return [3, s.radius, s.height, s.radial_segments, s.rings, s.is_hemisphere]
	return mesh.get_instance_id()
