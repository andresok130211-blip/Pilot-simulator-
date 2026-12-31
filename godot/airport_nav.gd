extends RefCounted
# Навигация по настоящей схеме аэродрома (OSM): стоянка, pushback, маршрут руления, съезды с полосы,
# где асфальт и где здания. Координаты — локальные аэродрома: x вдоль рабочей полосы от порога, y — вправо.
# Всё, что здесь посчитано, симулятор получает через sim_set_ground и рулит ровно по нарисованной схеме.

const ENTRY_HALF := 4.0      # узел рулёжки «на полосе», если так близко к оси
const CELL := 80.0
const BRIDGE := 160.0        # разрывы в данных OSM до этой длины соединяются (с большим штрафом)

var pts: Array[Vector2] = []
var adj: Array = []          # узел -> {сосед: [ширина, ref, штраф]}
var _keys: Dictionary = {}
var _cells: Dictionary = {}
var _len := 0.0
var _extra: Array = []      # достроенные соединения (в данных их нет): [x1, z1, x2, z2]
var _walls: Array = []

static func build(layout: Dictionary, runway_rows: Array, origin_lat: float, origin_lon: float, hd: float, rwy_len: float, flip: bool) -> Dictionary:
	var nav = load("res://airport_nav.gd").new()
	return nav._build(layout, runway_rows, origin_lat, origin_lon, hd, rwy_len, flip)

var _olat := 0.0
var _olon := 0.0
var _hd := 0.0
var _flip := false

func _loc(lon: float, lat: float) -> Vector2:
	var east := (lon - _olon) * 111320.0 * cos(deg_to_rad((lat + _olat) * 0.5))
	var north := (lat - _olat) * 110574.0
	var h := deg_to_rad(_hd)
	var p := Vector2(east * sin(h) + north * cos(h), east * cos(h) - north * sin(h))
	return Vector2(_len - p.x, -p.y) if _flip else p

func _node(p: Vector2) -> int:
	var k := Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0))
	if _keys.has(k): return _keys[k]
	var i := pts.size()
	pts.append(p); adj.append({}); _keys[k] = i
	return i

func _link(a: int, b: int, width: float, ref: String, penalty: float = 1.0) -> void:
	if a == b: return
	if adj[a].has(b) and float(adj[a][b][2]) <= penalty: return
	var fresh: bool = not adj[a].has(b)
	adj[a][b] = [width, ref, penalty]
	adj[b][a] = [width, ref, penalty]
	if fresh:   # клетки, через которые проходит ребро, — чтобы быстро искать ближайшее
		var lo := pts[a].min(pts[b]); var hi := pts[a].max(pts[b])
		var pair := Vector2i(mini(a, b), maxi(a, b))
		for i in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
			for j in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
				var k := Vector2i(i, j)
				if not _cells.has(k): _cells[k] = []
				_cells[k].append(pair)

func _on_runway(i: int) -> bool:
	var p := pts[i]
	return absf(p.y) <= ENTRY_HALF and p.x > -80.0 and p.x < _len + 80.0

# ближайшее к точке ребро не дальше reach: {a, b, p, d}; skip — узел, рёбра которого не берём
func _nearest_edge(p: Vector2, skip: int = -1, reach: float = 120.0) -> Dictionary:
	var best := {}
	var bd := reach * reach
	for i in range(floori((p.x - reach) / CELL), floori((p.x + reach) / CELL) + 1):
		for j in range(floori((p.y - reach) / CELL), floori((p.y + reach) / CELL) + 1):
			for pair: Vector2i in _cells.get(Vector2i(i, j), []):
				var u := pair.x; var v := pair.y
				if u == skip or v == skip or not adj[u].has(v): continue
				var q := Geometry2D.get_closest_point_to_segment(p, pts[u], pts[v])
				var d := p.distance_squared_to(q)
				if d < bd:
					bd = d; best = {"a": u, "b": v, "p": q}
	if not best.is_empty(): best["d"] = sqrt(bd)
	return best

# вставляет узел на ребро (или возвращает ближайший конец)
func _split(e: Dictionary) -> int:
	var a: int = e.a; var b: int = e.b; var p: Vector2 = e.p
	if p.distance_to(pts[a]) < 3.0: return a
	if p.distance_to(pts[b]) < 3.0: return b
	if not adj[a].has(b): return a
	var info: Array = adj[a][b]
	var w := _node(p)
	adj[a].erase(b); adj[b].erase(a)
	_link(a, w, info[0], info[1], info[2])
	_link(w, b, info[0], info[1], info[2])
	return w

func _ring(raw: Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for c in raw:
		poly.append(_loc(float(c[0]), float(c[1])))
	if poly.size() > 3 and poly[0].distance_to(poly[poly.size() - 1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	return poly

func _inside(p: Vector2, polys: Array) -> bool:
	for poly in polys:
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(p, poly): return true
	return false

# ---------- граф ----------
func _make_graph(layout: Dictionary) -> void:
	for row in layout.get("taxiways", []) + layout.get("taxilanes", []):
		var width := clampf(float(row[1]), 10.0, 65.0)
		var ref := str(row[0]).strip_edges()
		var prev := -1
		for c in row[3]:
			var p := _loc(float(c[0]), float(c[1]))
			if prev >= 0:
				var a := pts[prev]
				if a.y * p.y < 0.0:   # пересекает ось полосы — ставим там узел
					var x := lerpf(a.x, p.x, a.y / (a.y - p.y))
					if x > -80.0 and x < _len + 80.0:
						var m := _node(Vector2(x, 0.0))
						_link(prev, m, width, ref); prev = m
			var n := _node(p)
			if prev >= 0: _link(prev, n, width, ref)
			prev = n
	# концы, не дотянутые до соседней линии
	var count := pts.size()
	for i in range(count):
		if adj[i].size() != 1: continue
		var p := pts[i]
		if absf(p.y) > ENTRY_HALF and absf(p.y) <= 45.0 and p.x > -80.0 and p.x < _len + 80.0:
			_link(i, _node(Vector2(p.x, 0.0)), 23.0, str(adj[i].values()[0][1]))
			continue
		var e := _nearest_edge(p, i, 26.0)
		if not e.is_empty() and float(e.d) < 25.0 and not adj[i].has(e.a) and not adj[i].has(e.b):
			_link(i, _split(e), 23.0, "")
	_bridge()
	_join_components()
	_runway_links()

func _components() -> PackedInt32Array:
	var comp := PackedInt32Array()
	comp.resize(pts.size()); comp.fill(-1)
	var n_comp := 0
	for i in range(pts.size()):
		if comp[i] >= 0: continue
		var stack: Array[int] = [i]
		comp[i] = n_comp
		while not stack.is_empty():
			var u: int = stack.pop_back()
			for v in adj[u]:
				if comp[v] < 0:
					comp[v] = n_comp; stack.append(v)
		n_comp += 1
	return comp

func _clear_line(a: Vector2, b: Vector2) -> bool:
	for poly in _walls:
		for i in range(poly.size()):
			if Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()]) != null: return false
	return true

func _synth(a: int, b: int) -> void:
	_link(a, b, 26.0, "", 1.6)
	_extra.append([snappedf(pts[a].x, 0.1), snappedf(pts[a].y, 0.1), snappedf(pts[b].x, 0.1), snappedf(pts[b].y, 0.1)])

# крупные оторванные куски сети пристыковываем к основной кратчайшей перемычкой
func _join_components() -> void:
	var comp := _components()
	var members := {}
	for i in range(comp.size()):
		if not members.has(comp[i]): members[comp[i]] = []
		members[comp[i]].append(i)
	if members.size() < 2: return
	var main := -1
	for c in members:
		if main < 0 or members[c].size() > members[main].size(): main = c
	var joined: Array = members[main].duplicate()
	var rest: Array = []
	for c in members:
		if c == main: continue
		var nodes: Array = members[c]
		var rw := false
		for i in nodes:
			if _on_runway(i): rw = true
		if nodes.size() < 4 and not rw: continue
		var ends: Array = nodes.filter(func(i): return adj[i].size() == 1 or nodes.size() <= 40)
		if ends.is_empty(): ends = [nodes[0]]
		rest.append({"nodes": nodes, "ends": ends, "d": INF, "a": -1, "b": -1})
	var fresh: Array = joined
	while not rest.is_empty():
		for part in rest:
			for a in part.ends:
				var p := pts[a]
				for b in fresh:
					var d := p.distance_squared_to(pts[b])
					if d < float(part.d): part.d = d; part.a = a; part.b = b
		var best := 0
		for i in range(1, rest.size()):
			if float(rest[i].d) < float(rest[best].d): best = i
		var part: Dictionary = rest[best]
		if sqrt(float(part.d)) > 1500.0: break
		rest.remove_at(best)
		_synth(part.a, part.b)
		fresh = part.nodes

# если в данных нет выездов на полосу у порога или съездов дальше — достраиваем
func _runway_links() -> void:
	# считаем только основную связную сеть: выезд из оторванного куска никуда не ведёт
	var comp := _components()
	var size := {}
	for c in comp: size[c] = int(size.get(c, 0)) + 1
	var main := -1
	for c in size:
		if main < 0 or int(size[c]) > int(size[main]): main = c
	for target in [60.0, _len * 0.55, _len * 0.78, _len - 80.0]:
		var have := false
		for i in range(pts.size()):
			if i >= comp.size() or comp[i] != main or not _on_runway(i) or absf(pts[i].x - target) > 420.0: continue
			for nb in adj[i]:
				if not _on_runway(nb): have = true
		if have: continue
		var goal := Vector2(target, 0.0)
		var cand: Array = []
		for i in range(pts.size()):
			if i >= comp.size() or comp[i] != main or absf(pts[i].y) < 30.0 or adj[i].is_empty(): continue
			var d := pts[i].distance_to(goal)
			if d < 3500.0: cand.append(Vector2(d, i))
		cand.sort()
		for k in range(mini(60, cand.size())):
			var i := int(cand[k].y)
			if target == 60.0:
				# на порог выезжаем под прямым углом: иначе на полосу не повернуть
				var p := pts[i]
				var mid := Vector2(60.0, signf(p.y) * clampf(absf(p.y), 60.0, 130.0))
				if not (_clear_line(p, mid) and _clear_line(mid, goal)): continue
				var m := _node(mid)
				_synth(i, m); _synth(m, _node(goal))
			else:
				if not _clear_line(pts[i], goal): continue
				_synth(i, _node(goal))
			break

# несвязанные куски (данные OSM обрезаны) соединяем ближайшими концами
func _bridge() -> void:
	var comp := PackedInt32Array()
	comp.resize(pts.size()); comp.fill(-1)
	var n_comp := 0
	for i in range(pts.size()):
		if comp[i] >= 0: continue
		var stack: Array[int] = [i]
		comp[i] = n_comp
		while not stack.is_empty():
			var u: int = stack.pop_back()
			for v in adj[u]:
				if comp[v] < 0:
					comp[v] = n_comp; stack.append(v)
		n_comp += 1
	if n_comp < 2: return
	var grid := {}
	for i in range(pts.size()):
		var k := Vector2i(floori(pts[i].x / BRIDGE), floori(pts[i].y / BRIDGE))
		if not grid.has(k): grid[k] = []
		grid[k].append(i)
	var links: Array = []
	for i in range(pts.size()):
		if adj[i].size() != 1: continue
		var p := pts[i]
		var k := Vector2i(floori(p.x / BRIDGE), floori(p.y / BRIDGE))
		var best := -1; var bd := BRIDGE
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for j in grid.get(k + Vector2i(dx, dy), []):
					if comp[j] == comp[i]: continue
					var d := p.distance_to(pts[j])
					if d < bd: bd = d; best = j
		if best >= 0: links.append([i, best])
	for l in links:
		_link(l[0], l[1], 23.0, "", 3.0)

# ---------- поиск пути по направленным рёбрам (самолёт не разворачивается на месте) ----------
var _ef: PackedInt32Array
var _et: PackedInt32Array
var _ec: PackedFloat32Array
var _out: Array = []
var _eid: Dictionary = {}

func _make_edges() -> void:
	_ef = PackedInt32Array(); _et = PackedInt32Array(); _ec = PackedFloat32Array(); _out = []; _eid = {}
	for a in range(pts.size()): _out.append([])
	for a in range(pts.size()):
		for b in adj[a]:
			var cost := pts[a].distance_to(pts[b]) * float(adj[a][b][2])
			if float(adj[a][b][2]) > 1.0: cost += 300.0
			if _on_runway(a) and _on_runway(b): cost *= 6.0
			_eid[Vector2i(a, b)] = _ef.size()
			_out[a].append(_ef.size())
			_ef.append(a); _et.append(b); _ec.append(cost)

func _turn_cost(u: int, v: int, w: int) -> float:
	var a := absf((pts[v] - pts[u]).angle_to(pts[w] - pts[v]))
	if a <= 0.9: return 0.0
	if a <= 1.75: return 30.0
	# на достроенной перемычке угол скруглён — штраф небольшой
	if float(adj[u][v][2]) == 1.6 or float(adj[v][w][2]) == 1.6: return 120.0
	if a <= 2.35: return 900.0
	return 6000.0

func _heap_push(h: Array, d: float, e: int) -> void:
	h.append(Vector2(d, e))
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if h[p].x <= h[i].x: break
		var t = h[p]; h[p] = h[i]; h[i] = t; i = p

func _heap_pop(h: Array) -> Vector2:
	var top: Vector2 = h[0]
	var last = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1
			if l >= h.size(): break
			if l + 1 < h.size() and h[l + 1].x < h[l].x: l += 1
			if h[i].x <= h[l].x: break
			var t = h[i]; h[i] = h[l]; h[l] = t; i = l
	return top

# sources: {ребро: стоимость} -> [dist, prev]
func _dijkstra(sources: Dictionary) -> Array:
	var dist := PackedFloat32Array(); dist.resize(_ef.size()); dist.fill(INF)
	var prev := PackedInt32Array(); prev.resize(_ef.size()); prev.fill(-1)
	var heap: Array = []
	for e in sources:
		dist[e] = sources[e]; _heap_push(heap, sources[e], e)
	while not heap.is_empty():
		var top := _heap_pop(heap)
		var e := int(top.y)
		if top.x > dist[e] + 0.5: continue
		var u := _ef[e]; var v := _et[e]
		var through := 300.0 if _on_runway(v) else 0.0
		# точка в ~35 м позади: крутой разворот может быть размазан по коротким отрезкам
		var back := u
		var gone := pts[u].distance_to(pts[v])
		var k := prev[e]
		while gone < 35.0 and k >= 0:
			back = _ef[k]; gone += pts[_ef[k]].distance_to(pts[_et[k]]); k = prev[k]
		for f in _out[v]:
			var w := _et[f]
			if w == u: continue
			var nd := dist[e] + _ec[f] + _turn_cost(u, v, w) + through
			if back != u and pts[back].distance_squared_to(pts[v]) > 1.0:
				var a := absf((pts[v] - pts[back]).angle_to(pts[w] - pts[v]))
				if a > 2.0: nd += 2500.0
				elif a > 1.75: nd += 400.0
			if nd < dist[f]:
				dist[f] = nd; prev[f] = e; _heap_push(heap, nd, f)
	return [dist, prev]

# лучшее входящее в узел ребро
func _best_into(node: int, dist: PackedFloat32Array) -> int:
	var best := -1; var bd := INF
	for nb in adj[node]:
		var e: int = _eid.get(Vector2i(nb, node), -1)
		if e >= 0 and dist[e] < bd: bd = dist[e]; best = e
	return best

# цепочка узлов от конца ребра e назад к источнику: [et(e), ef(e), ..., ef(первого)]
func _chain(e: int, prev: PackedInt32Array) -> Array[int]:
	var out: Array[int] = [_et[e]]
	var guard := 0
	while e >= 0 and guard < 20000:
		out.append(_ef[e]); e = prev[e]; guard += 1
	return out

# ---------- стоянки ----------
func _stands(layout: Dictionary, buildings: Array, terminals: Array, aprons: Array) -> Array:
	var found: Array = []
	for row in layout.get("parking", []):
		var c: Array = row[1]
		if c.size() < 2: continue
		var a := _loc(float(c[0][0]), float(c[0][1]))
		var b := _loc(float(c[c.size() - 1][0]), float(c[c.size() - 1][1]))
		var mid := (a + b) * 0.5
		if absf(mid.y) < 110.0 or absf(mid.y) > 3800.0 or mid.x < -2500.0 or mid.x > _len + 3000.0: continue
		var line: Array = c.map(func(q): return _loc(float(q[0]), float(q[1])))
		found.append({"a": a, "b": b, "ref": str(row[0]).strip_edges(), "line": line})
	var out := _fit_stands(found, buildings, terminals)
	if not out.is_empty(): return out
	# стоянок в данных нет — берём точки рулёжек на перроне, а без перрона — просто в стороне от полосы
	for mode in [[true, true], [false, true], [true, false], [false, false]]:
		found = []
		for i in range(pts.size()):
			var p := pts[i]
			if absf(p.y) < 140.0 or p.x < -1500.0 or p.x > _len + 2000.0 or adj[i].is_empty(): continue
			if mode[0] and not _inside(p, aprons): continue
			# сначала тупики: мимо них никто не проезжает насквозь
			if mode[1] and adj[i].size() != 1: continue
			var nb: int = adj[i].keys()[0]
			if pts[nb].distance_to(p) < 18.0: continue
			found.append({"a": pts[nb], "b": p, "ref": "", "node": i})
		out = _fit_stands(found, buildings, terminals)
		if not out.is_empty(): return out
	return []

func _fit_stands(found: Array, buildings: Array, terminals: Array) -> Array:
	var anchor := Vector2(_len * 0.45, 300.0)
	for s in found:
		var mid: Vector2 = (s.a + s.b) * 0.5
		var near := INF
		for t in terminals:
			for q in t: near = minf(near, mid.distance_to(q))
		s["term"] = near if near < INF else mid.distance_to(anchor) * 0.5
	found.sort_custom(func(x, y): return x.term < y.term)
	if found.size() > 90: found = found.slice(0, 90)
	var out: Array = []
	for s in found:
		var a: Vector2 = s.a; var b: Vector2 = s.b
		var lead := a; var stop := b
		var edge := {}
		if not s.has("node"):
			var ea := _nearest_edge(a); var eb := _nearest_edge(b)
			if ea.is_empty() and eb.is_empty(): continue
			if ea.is_empty() or (not eb.is_empty() and float(eb.d) < float(ea.d)): lead = b; stop = a; ea = eb
			if float(ea.d) > 110.0: continue
			edge = ea
		var from := lead
		if not s.has("node"):   # ось берём по последнему отрезку разметки у самой стоянки
			var line: Array = s.line
			var near := line.size() - 2 if stop == b else 1
			var q: Vector2 = line[clampi(near, 0, line.size() - 1)]
			if q.distance_to(stop) > 8.0: from = q
		var axis := stop - from
		if axis.length() < 4.0: axis = Vector2(0.0, signf(stop.y))
		var dir := axis.normalized()
		var pos := stop - dir * minf(18.0, axis.length() * 0.5)
		if _inside(pos, buildings) or _inside(pos + dir * 16.0, buildings): continue
		if s.has("node"):
			var nb: int = adj[s.node].keys()[0]
			s["junction"] = nb
			pos = stop
			dir = (stop - pts[nb]).normalized()
			if _inside(pos, buildings): continue
			lead = pos - dir * minf(30.0, pos.distance_to(pts[nb]) * 0.6)
		else:
			s["junction"] = _split(_nearest_edge(lead))
			# точка на оси стоянки, откуда начинается прямой заезд
			var room := clampf(pos.distance_to(edge.p if edge.has("p") else lead) * 0.75, 6.0, 34.0)
			lead = pos - dir * room
		s["pos"] = pos; s["lead"] = lead; s["dir"] = dir
		out.append(s)
	return out

func _blocks(poly: PackedVector2Array, paths: Array) -> bool:
	var lo := poly[0]; var hi := poly[0]
	for p in poly: lo = lo.min(p); hi = hi.max(p)
	var box := Rect2(lo, hi - lo).grow(30.0)
	for path in paths:
		for i in range(path.size() - 1):
			var a := Vector2(path[i][0], path[i][1]); var b := Vector2(path[i + 1][0], path[i + 1][1])
			if not box.intersects(Rect2(a.min(b), (b - a).abs()).grow(0.1)): continue
			var steps := maxi(1, ceili(a.distance_to(b) / 6.0))
			for k in range(steps + 1):
				var p := a.lerp(b, float(k) / steps)
				if Geometry2D.is_point_in_polygon(p, poly): return true
				for j in range(poly.size()):
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[j], poly[(j + 1) % poly.size()])) < 14.0: return true
	return false

# прореживание ломаной с сохранением смены названия рулёжки
func _simplify(points: Array) -> Array:
	if points.size() < 3: return points
	var keep := PackedByteArray(); keep.resize(points.size()); keep.fill(0)
	keep[0] = 1; keep[points.size() - 1] = 1
	var stack: Array = [Vector2i(0, points.size() - 1)]
	while not stack.is_empty():
		var r: Vector2i = stack.pop_back()
		var far := -1; var fd := 2.0
		for i in range(r.x + 1, r.y):
			var d: float = points[i].p.distance_to(Geometry2D.get_closest_point_to_segment(points[i].p, points[r.x].p, points[r.y].p))
			if d > fd: fd = d; far = i
		if far >= 0:
			keep[far] = 1; stack.append(Vector2i(r.x, far)); stack.append(Vector2i(far, r.y))
	var out: Array = []
	for i in range(points.size()):
		if keep[i] == 1 or (i + 1 < points.size() and points[i].label != points[i + 1].label): out.append(points[i])
	# короткие «зубцы» туда-обратно в стыках рулёжек самолёт проехать не может — срезаем
	var i := 1
	while i < out.size() - 1:
		var v1: Vector2 = out[i].p - out[i - 1].p; var v2: Vector2 = out[i + 1].p - out[i].p
		if minf(v1.length(), v2.length()) < 22.0 and absf(v1.angle_to(v2)) > 2.2:
			out.remove_at(i); i = maxi(1, i - 1)
		else:
			i += 1
	return out

func _wp(p: Vector2, label: String) -> Dictionary:
	return {"p": p, "label": label}

func _pack(points: Array) -> Array:
	var out: Array = []
	for w in points:
		out.append([snappedf(w.p.x, 0.1), snappedf(w.p.y, 0.1), w.label])
	return out

func _edge_label(a: int, b: int) -> String:
	var ref := str(adj[a].get(b, [0, ""])[1])
	return "Рулёжка " + ref if not ref.is_empty() else "Рулёжная дорожка"

# в данных нет рулёжки к порогу: достраиваем параллельную, чтобы не ехать пол-полосы задом наперёд
var _dep_nodes: Array[int] = []

func _add_parallel() -> bool:
	var j := -1
	for n in _dep_nodes:   # первая точка маршрута, откуда уже можно свернуть вдоль полосы
		if absf(pts[n].y) >= 130.0 and absf(pts[n].y) <= 340.0: j = n; break
	if j < 0:
		for n in _dep_nodes:
			if absf(pts[n].y) >= 130.0: j = n
	if j < 0: j = _dep_nodes[0]
	var from := pts[j]
	var side := signf(from.y) if from.y != 0.0 else 1.0
	for off in [clampf(absf(from.y) - 20.0, 120.0, 320.0), 180.0, 135.0, 240.0, 320.0, 110.0]:
		var z: float = side * off
		var a := Vector2(from.x - 70.0, z)
		var b := Vector2(190.0, z)
		var c := Vector2(60.0, 0.0)
		if a.x < b.x + 100.0: return false
		if not (_clear_line(from, a) and _clear_line(a, b) and _clear_line(b, c)): continue
		var na := _node(a); var nb := _node(b); var nc := _node(c)
		_synth(j, na); _synth(na, nb); _synth(nb, nc)
		return true
	return false

# асфальт под самой траекторией: где маршрут идёт не по рулёжке и не по перрону, достраиваем полосу
func _pave_gaps(path: Array, segs: Array, aprons: Array, seen: Dictionary) -> void:
	for i in range(path.size() - 1):
		var a := Vector2(path[i][0], path[i][1]); var b := Vector2(path[i + 1][0], path[i + 1][1])
		var key := Rect2i(roundi(a.x), roundi(a.y), roundi(b.x), roundi(b.y))
		if a.distance_to(b) < 1.0 or seen.has(key): continue
		seen[key] = true
		var box := Rect2(a.min(b), (b - a).abs()).grow(40.0)
		var near: Array = []
		for k in range(0, segs.size(), 5):
			var u := Vector2(segs[k], segs[k + 1]); var v := Vector2(segs[k + 2], segs[k + 3])
			if box.intersects(Rect2(u.min(v), (v - u).abs()).grow(0.1)):
				near.append([u, v, minf(16.0, float(segs[k + 4]))])
		var steps := maxi(1, ceili(a.distance_to(b) / 4.0))
		for k in range(steps + 1):
			if not _covered(a.lerp(b, float(k) / steps), near, aprons):
				_extra.append([snappedf(a.x, 0.1), snappedf(a.y, 0.1), snappedf(b.x, 0.1), snappedf(b.y, 0.1)])
				segs.append_array([a.x, a.y, b.x, b.y, 16.0])
				break

func _covered(p: Vector2, near: Array, aprons: Array) -> bool:
	if absf(p.y) <= 40.0 and p.x >= -60.0 and p.x <= _len + 60.0: return true
	for s in near:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) <= float(s[2]): return true
	return _inside(p, aprons)

func _along(path: Array, run: PackedFloat32Array, d: float) -> Vector2:
	var i := 0
	while i < run.size() - 2 and run[i + 1] < d: i += 1
	var t := clampf((d - run[i]) / maxf(0.01, run[i + 1] - run[i]), 0.0, 1.0)
	return Vector2(path[i][0], path[i][1]).lerp(Vector2(path[i + 1][0], path[i + 1][1]), t)

# скругление крутых поворотов, как на настоящем перроне: самолёт срезает внутренний угол
func _fillet(path: Array, segs: Array, fillets: Array, seen: Dictionary) -> void:
	if path.size() < 3: return
	var run := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		run.append(run[i - 1] + Vector2(path[i - 1][0], path[i - 1][1]).distance_to(Vector2(path[i][0], path[i][1])))
	var total := run[run.size() - 1]
	var best := -1.0; var best_angle := 0.0
	var d := 8.0
	while d <= total - 4.0:
		var here := _along(path, run, d)
		var angle := 0.0
		if d < total - 8.0:
			angle = absf((here - _along(path, run, d - 24.0)).angle_to(_along(path, run, d + 24.0) - here))
		if angle > 0.7:
			if angle > best_angle: best_angle = angle; best = d
		elif best >= 0.0:
			var a := _along(path, run, best - 32.0); var b := _along(path, run, best + 32.0)
			var key := Rect2i(roundi(a.x), roundi(a.y), roundi(b.x), roundi(b.y))
			if a.distance_to(b) > 10.0 and (absf(a.y) > 40.0 or absf(b.y) > 40.0) and not seen.has(key):
				seen[key] = true
				segs.append_array([a.x, a.y, b.x, b.y, 14.0])
				fillets.append([snappedf(a.x, 0.1), snappedf(a.y, 0.1), snappedf(b.x, 0.1), snappedf(b.y, 0.1)])
			best = -1.0; best_angle = 0.0
		d += 4.0

# ---------- вылет ----------
func _departure(stands: Array) -> Dictionary:
	var src := {}
	var need := minf(1700.0, _len * 0.62)
	for i in range(pts.size()):
		if not _on_runway(i): continue
		for e in _out[i]:
			var n := _et[e]
			if _on_runway(n): continue
			var x := pts[i].x
			var pen := maxf(0.0, x) * 2.5
			if _len - x < need: pen += 5000.0
			if absf((pts[i] - pts[n]).angle()) > 1.85: pen += 500.0
			src[e] = minf(float(src.get(e, INF)), _ec[e] + pen)
	if src.is_empty(): return {}
	var res := _dijkstra(src)
	var dist: PackedFloat32Array = res[0]
	var prev: PackedInt32Array = res[1]
	var best := {}; var bs := INF
	for s in stands:
		var e := _best_into(s.junction, dist)
		if e < 0: continue
		var score: float = float(s.term) + dist[e] * 0.45
		if score < bs: bs = score; best = {"s": s, "e": e}
	if best.is_empty(): return {}
	var s: Dictionary = best.s
	var nodes := _chain(best.e, prev)   # от стоянки к полосе
	var junction := nodes[0]
	_dep_nodes = nodes
	var entry := pts[nodes[nodes.size() - 1]]
	var first := Vector2.RIGHT
	for i in range(1, nodes.size()):
		if pts[nodes[i]].distance_to(pts[junction]) > 30.0 or i == nodes.size() - 1:
			first = (pts[nodes[i]] - pts[junction]).normalized(); break
	# pushback: хвост уходит в сторону, противоположную рулению
	var tail := pts[junction] - first * 38.0
	var bd := 0.3
	for nb in adj[junction]:
		var d := (pts[nb] - pts[junction]).normalized()
		if d.dot(-first) > bd:
			bd = d.dot(-first)
			tail = pts[junction] + d * minf(38.0, pts[junction].distance_to(pts[nb]))
	var push: Array = [s.pos]
	if (s.lead as Vector2).distance_to(s.pos) > 6.0 and (s.lead as Vector2).distance_to(pts[junction]) > 6.0: push.append(s.lead)
	push.append(pts[junction]); push.append(tail)
	var route: Array = [_wp(tail, "Рулёжная дорожка")]
	for i in range(nodes.size()):
		var label := _edge_label(nodes[i - 1], nodes[i]) if i > 0 else "Рулёжная дорожка"
		route.append(_wp(pts[nodes[i]], label))
	route = _simplify(route)
	var k := route.size() - 1
	while k > 0 and absf(route[k].p.y) <= 130.0:
		route[k].label = "Выезд на ВПП"; k -= 1
	route[route.size() - 1].label = "Выезд на ВПП"
	if entry.x > _len * 0.45:   # до порога — обратное руление по полосе с разворотом
		for p in [Vector2(210, 14), Vector2(150, 25), Vector2(85, 25), Vector2(66, 18), Vector2(56, 2), Vector2(58, -14), Vector2(68, -24), Vector2(86, -28), Vector2(140, -18)]:
			route.append(_wp(p, "Разворот на полосе"))
		route.append(_wp(Vector2(230, 0), "Взлётная позиция"))
	else:
		route.append(_wp(Vector2(maxf(entry.x + 110.0, 70.0), 0.0), "Взлётная позиция"))
	var dir: Vector2 = s.dir
	return {"ref": s.ref, "stand": {"x": s.pos.x, "z": s.pos.y, "psi": dir.angle()}, "push": _pack_points(push), "route": _pack(route), "entry_x": entry.x}

func _pack_points(a: Array) -> Array:
	var out: Array = []
	for p in a: out.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
	return out

func _add_exit() -> bool:
	var comp := _components()
	var size := {}
	for c in comp: size[c] = int(size.get(c, 0)) + 1
	var main := -1
	for c in size:
		if main < 0 or int(size[c]) > int(size[main]): main = c
	for target in [_len * 0.55, _len * 0.4, _len * 0.7]:
		var from := Vector2(float(target), 0.0)
		var cand: Array = []
		for i in range(mini(pts.size(), comp.size())):
			var p := pts[i]
			if comp[i] != main or adj[i].is_empty() or absf(p.y) < 60.0: continue
			var run: float = p.x - float(target)
			if run < absf(p.y) * 0.9 or run > 1400.0: continue   # угол съезда не круче ~48°
			cand.append(Vector2(p.distance_to(from), i))
		cand.sort()
		for k in range(mini(40, cand.size())):
			var i := int(cand[k].y)
			if not _clear_line(from, pts[i]): continue
			var mid := from.lerp(pts[i], 0.25); mid.y *= 0.55
			var a := _node(from); var b := _node(mid)
			_synth(a, b); _synth(b, i)
			return true
	return false

var _all_back := false

# ---------- прилёт ----------
func _arrival(stands: Array) -> Dictionary:
	var best := {}; var bs := INF
	# кандидаты: ближайшие к терминалу и ближайшие к полосе (чтобы не рулить по полчаса)
	var near_rw := stands.duplicate()
	near_rw.sort_custom(func(a, b): return absf(a.pos.y) + absf(a.pos.x - _len * 0.6) * 0.3 < absf(b.pos.y) + absf(b.pos.x - _len * 0.6) * 0.3)
	var pick: Array = stands.slice(0, 4)
	for s in near_rw:
		if pick.size() >= 8: break
		if not pick.has(s): pick.append(s)
	for s in pick:
		var src := {}
		for e in _out[s.junction]:
			# из стоянки выезжают назад, поэтому первое ребро — любое
			src[e] = _ec[e]
		var res := _dijkstra(src)
		var dist: PackedFloat32Array = res[0]
		var exits := {}
		for i in range(pts.size()):
			if not _on_runway(i): continue
			var x := pts[i].x
			if x < _len * 0.2: continue
			for nb in adj[i]:
				if _on_runway(nb): continue
				var e: int = _eid.get(Vector2i(nb, i), -1)
				if e < 0 or dist[e] == INF: continue
				var cost := dist[e]
				# куда съезд ведёт через 70 м: «навстречу» посадке на нём не развернуться
				var chain := _chain(e, res[1])
				var far := pts[i]; var gone := 0.0
				for k in range(1, chain.size()):
					gone += pts[chain[k]].distance_to(far); far = pts[chain[k]]
					if gone >= 70.0: break
				var back := absf((far - pts[i]).angle()) > 1.75
				if back: cost += 2500.0
				var bucket := roundi(x / 120.0) * 2 + int(back)
				if not exits.has(bucket) or cost < float(exits[bucket].cost):
					exits[bucket] = {"cost": cost, "e": e, "x": x, "back": back}
		if exits.is_empty(): continue
		var cheapest := INF
		for q in exits.values(): cheapest = minf(cheapest, q.cost)
		var score: float = float(s.term) + cheapest * 0.55
		if score < bs:
			bs = score; best = {"s": s, "exits": exits.values(), "prev": res[1], "cheapest": cheapest}
	if best.is_empty(): return {}
	var s: Dictionary = best.s
	var list: Array = best.exits
	list.sort_custom(func(a, b): return a.x < b.x)
	_all_back = list.all(func(q): return q.back)
	var forward := list.filter(func(q): return not q.back and float(q.cost) <= float(best.cheapest) + 3500.0)
	if not forward.is_empty(): list = forward
	var out_exits: Array = []
	for q in list:
		if float(q.cost) > float(best.cheapest) + 3500.0: continue
		var nodes := _chain(q.e, best.prev)   # от полосы к стоянке
		var route: Array = [_wp(pts[nodes[0]], "Съезд с полосы")]
		for i in range(1, nodes.size()):
			var label := _edge_label(nodes[i - 1], nodes[i])
			if route.size() < 3 and absf(pts[nodes[i]].y) <= 130.0: label = "Съезд с полосы"
			route.append(_wp(pts[nodes[i]], label))
		var to_stand := "К стоянке " + str(s.ref) if not str(s.ref).is_empty() else "К стоянке"
		# точки, лежащие ближе к стоянке, чем начало прямого заезда, убираем — иначе пришлось бы пятиться
		var room: float = (s.lead as Vector2).distance_to(s.pos)
		while route.size() > 2 and (route[route.size() - 1].p as Vector2).distance_to(s.pos) < room + 5.0: route.pop_back()
		# подъезжаем со стороны «носа» — значит стоянка проездная, встаём по ходу движения
		if ((route[route.size() - 1].p as Vector2) - (s.pos as Vector2)).dot(s.dir) > 0.0:
			s["dir"] = -(s.dir as Vector2)
			s["lead"] = (s.pos as Vector2) - (s.dir as Vector2) * room
		if (s.lead as Vector2).distance_to(s.pos) > 5.0:
			route.append(_wp(s.lead, to_stand))
		route = _simplify(route)
		route.append(_wp(s.pos, "ГЕЙТ"))
		out_exits.append({"x": snappedf(q.x, 0.1), "route": _pack(route)})
	if out_exits.is_empty(): return {}
	var dir: Vector2 = s.dir
	return {"ref": s.ref, "stand": {"x": s.pos.x, "z": s.pos.y, "psi": dir.angle()}, "exits": out_exits}

func _build(layout: Dictionary, runway_rows: Array, origin_lat: float, origin_lon: float, hd: float, rwy_len: float, flip: bool) -> Dictionary:
	_olat = origin_lat; _olon = origin_lon; _hd = hd; _len = rwy_len; _flip = flip
	var buildings: Array = []
	var terminals: Array = []
	for row in layout.get("terminals", []):
		var poly := _ring(row[2])
		if poly.size() >= 3: buildings.append(poly); terminals.append(poly)
	for row in layout.get("hangars", []):
		var poly := _ring(row[2])
		if poly.size() >= 3: buildings.append(poly)
	_walls = buildings
	_make_graph(layout)
	if pts.size() < 4: return {}
	var aprons: Array = []
	for ring in layout.get("aprons", []):
		var poly := _ring(ring)
		if poly.size() >= 3: aprons.append(poly)
	var stands := _stands(layout, buildings, terminals, aprons)
	if stands.is_empty(): return {}
	_make_edges()
	var dep := _departure(stands)
	if not dep.is_empty() and float(dep.entry_x) > maxf(700.0, _len * 0.22) and _add_parallel():
		_make_edges()
		dep = _departure(stands)
	var arr := _arrival(stands)
	if (arr.is_empty() or _all_back) and _add_exit():
		_make_edges()
		var again := _arrival(stands)
		if not again.is_empty(): arr = again
	var paths: Array = []
	if not dep.is_empty():
		paths.append(dep.push); paths.append(dep.route)
	if not arr.is_empty():
		for x in arr.exits: paths.append(x.route)
	buildings = buildings.filter(func(poly): return not _blocks(poly, paths))
	var segs: Array = []
	for a in range(pts.size()):
		for b in adj[a]:
			if b < a: continue
			segs.append_array([snappedf(pts[a].x, 0.1), snappedf(pts[a].y, 0.1), snappedf(pts[b].x, 0.1), snappedf(pts[b].y, 0.1), maxf(10.0, float(adj[a][b][0]) * 0.5) + 6.0])
	for row in layout.get("parking", []):
		var c: Array = row[1]
		if c.size() < 2: continue
		var a := _loc(float(c[0][0]), float(c[0][1])); var b := _loc(float(c[c.size() - 1][0]), float(c[c.size() - 1][1]))
		segs.append_array([a.x, a.y, b.x, b.y, 24.0])
	for row in runway_rows:
		var a := _loc(float(row[5]), float(row[4])); var b := _loc(float(row[8]), float(row[7]))
		segs.append_array([a.x, a.y, b.x, b.y, maxf(float(row[2]), 20.0) * 0.5 + 8.0])
	var fillets: Array = []
	var seen := {}
	var turned := {}
	for path in paths:
		_pave_gaps(path, segs, aprons, seen)
		_fillet(path, segs, fillets, turned)
	for part in [dep, arr]:
		if part.is_empty(): continue
		var st: Dictionary = part.stand
		segs.append_array([st.x, st.z, st.x + 0.1, st.z, 40.0])
	if not dep.is_empty():
		var push: Array = dep.push
		for i in range(push.size() - 1):
			segs.append_array([push[i][0], push[i][1], push[i + 1][0], push[i + 1][1], 22.0])
	var pack_polys := func(list: Array) -> Array:
		var out: Array = []
		for poly in list:
			var flat: Array = []
			for p in poly: flat.append(snappedf(p.x, 0.1)); flat.append(snappedf(p.y, 0.1))
			out.append(flat)
		return out
	return {"len": _len, "dep": dep, "arr": arr, "extra": _extra, "fillets": fillets, "segs": segs, "aprons": pack_polys.call(aprons), "walls": pack_polys.call(buildings)}
