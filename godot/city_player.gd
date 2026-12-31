extends Node3D
## Человечек в городе: пилот с настоящим скелетом — стоит, идёт и бежит.

const MODEL := preload("res://assets/people/readyplayer.me.glb")

var skeleton: Skeleton3D
var _phase := 0.0
var _time := 0.0
var _move := 0.0      # 0 стоит … 1 идёт
var _run := 0.0       # 0 шаг … 1 бег
var _hips := -1
var _hips_rest := Vector3.ZERO

func _ready() -> void:
	var model: Node3D = MODEL.instantiate()
	add_child(model)
	skeleton = _find_skeleton(model)
	_dress(model)
	if skeleton != null:
		_hips = skeleton.find_bone("Hips")
		if _hips >= 0: _hips_rest = skeleton.get_bone_rest(_hips).origin
		_add_cap()
	animate(0.0, 0.016)

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D: return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null: return found
	return null

# белая рубашка, тёмные брюки, без ковбойской шляпы из модели
func _dress(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var colors := {"Wolf3D_Outfit_Top": Color(0.16, 0.22, 0.40), "Wolf3D_Outfit_Bottom": Color(0.14, 0.15, 0.20), "Wolf3D_Outfit_Footwear": Color(0.10, 0.09, 0.09)}
		if str(mi.name) == "Wolf3D_Headwear" or str(mi.name) == "Wolf3D_Beard":
			mi.visible = false
		elif colors.has(str(mi.name)):
			var mat := mi.get_active_material(0).duplicate() as StandardMaterial3D
			mat.albedo_texture = null
			mat.albedo_color = colors[str(mi.name)]
			mat.roughness = 0.85
			mi.material_override = mat
	for child in node.get_children():
		_dress(child)

func _add_cap() -> void:
	var at := BoneAttachment3D.new()
	at.bone_name = "Head"
	skeleton.add_child(at)
	var head := skeleton.get_bone_global_rest(skeleton.find_bone("Head"))
	var holder := Node3D.new()
	holder.transform = head.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.81, 0.015))
	at.add_child(holder)
	var navy := StandardMaterial3D.new(); navy.albedo_color = Color(0.06, 0.09, 0.20); navy.roughness = 0.6
	var gold := StandardMaterial3D.new(); gold.albedo_color = Color(0.88, 0.70, 0.24); gold.metallic = 0.6; gold.roughness = 0.35
	var black := StandardMaterial3D.new(); black.albedo_color = Color(0.03, 0.03, 0.04); black.roughness = 0.25
	var crown := CylinderMesh.new(); crown.top_radius = 0.125; crown.bottom_radius = 0.105; crown.height = 0.07; crown.radial_segments = 14; crown.rings = 0
	var band := CylinderMesh.new(); band.top_radius = 0.108; band.bottom_radius = 0.108; band.height = 0.028; band.radial_segments = 14; band.rings = 0
	var visor := BoxMesh.new(); visor.size = Vector3(0.14, 0.012, 0.085)
	var badge := BoxMesh.new(); badge.size = Vector3(0.045, 0.028, 0.012)
	for part in [[crown, navy, Vector3(0, 0.03, 0)], [band, gold, Vector3(0, -0.01, 0)], [visor, black, Vector3(0, -0.022, 0.135)], [badge, gold, Vector3(0, 0.03, 0.12)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]; mi.material_override = part[1]; mi.position = part[2]
		holder.add_child(mi)

# поворот кости относительно позы покоя в осях модели: X — вбок, Y — вверх, Z — вперёд
func _pose(bone: String, rotation_in_model: Basis) -> void:
	var i := skeleton.find_bone(bone)
	if i < 0: return
	var parent := skeleton.get_bone_parent(i)
	var parent_basis: Basis = skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	var want := rotation_in_model * skeleton.get_bone_global_rest(i).basis
	skeleton.set_bone_pose_rotation(i, (parent_basis.inverse() * want).orthonormalized().get_rotation_quaternion())

func _rx(angle: float) -> Basis:
	return Basis(Vector3.RIGHT, angle)

func animate(speed: float, delta: float) -> void:
	if skeleton == null: return
	_time += delta
	_move = move_toward(_move, clampf(speed / 1.4, 0.0, 1.0), delta * 6.0)
	_run = move_toward(_run, clampf((speed - 3.8) / 2.2, 0.0, 1.0), delta * 4.0)
	var stride := lerpf(1.5, 2.5, _run)
	_phase = fposmod(_phase + speed * delta / stride * TAU, TAU)
	var s := sin(_phase)
	var c := cos(_phase)
	var breathe := sin(_time * 1.7) * 0.018 * (1.0 - _move)
	var lean := lerpf(0.04, 0.22, _run) * _move
	if _hips >= 0:
		var bob := absf(cos(_phase)) * lerpf(0.035, 0.085, _run) * _move
		skeleton.set_bone_pose_position(_hips, _hips_rest + Vector3(0.0, bob - 0.02 * _move, 0.0))
	_pose("Hips", Basis(Vector3.UP, s * 0.07 * _move))
	_pose("Spine", _rx(lean * 0.6))
	_pose("Spine1", _rx(lean + breathe))
	_pose("Spine2", _rx(lean + breathe) * Basis(Vector3.UP, -s * 0.10 * _move))
	_pose("Neck", _rx(lean * 0.4))
	_pose("Head", _rx(0.0))
	var arm_swing := lerpf(0.45, 0.85, _run) * _move
	var elbow := lerpf(0.22, 1.35, _run)
	for side in [["Left", 1.0], ["Right", -1.0]]:
		var sign_value: float = side[1]
		var name: String = side[0]
		var down := Basis(Vector3.BACK, -sign_value * 0.38)
		var swing := s * sign_value * arm_swing
		_pose(name + "Arm", _rx(swing + lean * 0.5) * down)
		_pose(name + "ForeArm", _rx(swing + lean * 0.5 - elbow - maxf(0.0, -s * sign_value) * 0.35 * _move) * down)
		_pose(name + "Hand", _rx(swing - elbow) * down)
		var thigh := -s * sign_value * lerpf(0.52, 0.85, _run) * _move
		var knee := (maxf(0.0, c * sign_value) * lerpf(1.0, 1.7, _run) + 0.08) * _move
		_pose(name + "UpLeg", _rx(thigh))
		_pose(name + "Leg", _rx(thigh + knee))
		_pose(name + "Foot", _rx((thigh + knee) * 0.35))
