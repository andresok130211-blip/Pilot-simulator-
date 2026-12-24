extends Node3D
# Эвакуация: надувные трапы у дверей, бегущие пассажиры и пожарная машина.

var length := 37.0
var floor_h := 3.4
var deployed := false
var t := 0.0
var spawn_t := 0.0
var slides: Array = []      # {top, bottom, node}
var people: Array = []      # {n, slide, k, dir, far}
var truck: Node3D = null
var truck_from := Vector3.ZERO
var truck_to := Vector3.ZERO
var truck_t := 0.0

func setup(len_m: float) -> void:
	length = len_m
	floor_h = clampf(len_m * 0.09, 2.2, 5.0)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m

func deploy() -> void:
	if deployed: return
	deployed = true
	var r := maxf(1.4, length * 0.052)
	for z in [-length * 0.34, length * 0.26]:
		for side in [-1.0, 1.0]:
			var top := Vector3(side * r, floor_h, z)
			var bottom := Vector3(side * (r + floor_h * 1.25), 0.15, z + 0.6)
			var piv := Node3D.new()
			add_child(piv)
			piv.position = top
			var d := bottom - top
			piv.transform.basis = Basis.looking_at(d.normalized(), Vector3.UP)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.5, 0.18, d.length())
			mi.mesh = bm
			mi.material_override = _mat(Color(0.95, 0.78, 0.1))
			mi.position = Vector3(0, 0, -d.length() * 0.5)
			piv.add_child(mi)
			for edge in [-0.72, 0.72]:
				var rail := MeshInstance3D.new()
				var rm := BoxMesh.new()
				rm.size = Vector3(0.16, 0.34, d.length())
				rail.mesh = rm
				rail.material_override = _mat(Color(0.98, 0.86, 0.25))
				rail.position = Vector3(edge, 0.16, -d.length() * 0.5)
				piv.add_child(rail)
			piv.scale = Vector3.ONE * 0.05
			create_tween().tween_property(piv, "scale", Vector3.ONE, 0.7)
			slides.append({"top": top, "bottom": bottom})

func call_truck(world: Node) -> void:
	if truck != null: return
	var n: Variant = world.call("_ground_model", self, "airport-crash-tender-2422ba", Vector3.ZERO, 0.0, 10.5)
	if n == null: return
	truck = Node3D.new()
	add_child(truck)
	(n as Node3D).reparent(truck, false)
	truck_to = Vector3(length * 0.5 + 5.0, 0.0, -length * 0.3)
	truck_from = truck_to + Vector3(14.0, 0.0, -80.0)
	truck.position = truck_from

func _person() -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.28
	cm.height = 1.45
	body.mesh = cm
	var cols := [Color(0.2, 0.35, 0.7), Color(0.7, 0.2, 0.2), Color(0.2, 0.55, 0.3), Color(0.25, 0.25, 0.28), Color(0.85, 0.6, 0.2)]
	body.material_override = _mat(cols[randi() % cols.size()])
	body.position.y = 0.72
	n.add_child(body)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	head.mesh = sm
	head.material_override = _mat(Color(0.86, 0.68, 0.54))
	head.position.y = 1.62
	n.add_child(head)
	return n

func _process(delta: float) -> void:
	var d := minf(delta, 0.1)
	t += d
	if truck != null and truck_t < 1.0:
		truck_t = minf(1.0, truck_t + d / 8.0)
		var k := 1.0 - (1.0 - truck_t) * (1.0 - truck_t)
		truck.position = truck_from.lerp(truck_to, k)
		var dir := truck_to - truck_from
		truck.rotation.y = atan2(dir.x, dir.z)
	if not deployed or slides.is_empty(): return
	spawn_t -= d
	if spawn_t <= 0.0 and people.size() < 48 and t < 60.0:
		spawn_t = 0.22
		var si := randi() % slides.size()
		var s: Dictionary = slides[si]
		var side := signf((s.top as Vector3).x)
		var far: Vector3 = Vector3(side * randf_range(length * 0.45, length * 0.8), 0.0, (s.top as Vector3).z + randf_range(-9.0, 9.0))
		var p := _person()
		p.position = s.top
		people.append({"n": p, "slide": si, "k": 0.0, "far": far})
	for o in people:
		var n: Node3D = o.n
		var s2: Dictionary = slides[int(o.slide)]
		if float(o.k) < 1.0:
			o.k = minf(1.0, float(o.k) + d * 0.9)
			n.position = (s2.top as Vector3).lerp(s2.bottom, float(o.k))
		else:
			var to: Vector3 = (o.far as Vector3) - n.position
			to.y = 0.0
			if to.length() > 0.3:
				n.position += to.normalized() * minf(to.length(), 3.2 * d)
			n.position.y = 0.0
