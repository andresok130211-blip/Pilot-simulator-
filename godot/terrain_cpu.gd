extends RefCounted
# Высота земли в точке на процессоре — точная копия height_at() из terrain_h.gdshaderinc (на расстоянии 0 от камеры).
# По ней игра узнаёт, что самолёт врезался в гору, и предупреждает о земле впереди.
var dem_img: Image
var dem_w := 0
var dem_h := 0
var mat: ShaderMaterial
var tiles: Node       # demtiles.gd

func setup(m: ShaderMaterial, t: Node) -> void:
	mat = m; tiles = t
	var im: Image = (load("res://assets/dem.png") as Texture2D).get_image()
	im.convert(Image.FORMAT_RGB8)
	dem_img = im; dem_w = im.get_width(); dem_h = im.get_height()

static func _u32(v: int) -> int: return v & 0xFFFFFFFF
static func hashi(qx: int, qy: int) -> float:
	var h: int = _u32(_u32(qx) * 747796405 + _u32(qy) * 2891336453)
	h = _u32((((h >> ((h >> 28) + 4)) ^ h)) * 277803737)
	h = (h >> 22) ^ h
	return float(h & 16777215) / 16777215.0
static func vnoise(px: float, py: float) -> float:
	var ix := floorf(px); var iy := floorf(py)
	var fx := px - ix; var fy := py - iy
	fx = fx * fx * (3.0 - 2.0 * fx); fy = fy * fy * (3.0 - 2.0 * fy)
	var qx := int(ix); var qy := int(iy)
	return lerpf(lerpf(hashi(qx, qy), hashi(qx + 1, qy), fx), lerpf(hashi(qx, qy + 1), hashi(qx + 1, qy + 1), fx), fy)
var _lite := false
func fbm(px: float, py: float) -> float:
	if _lite:
		return (0.5 * vnoise(px, py) + 0.25 * vnoise(px * 2.03, py * 2.03)) * 1.2
	var a := 0.5; var s := 0.0
	for i in range(4):
		s += a * vnoise(px, py); px *= 2.03; py *= 2.03; a *= 0.5
	return s

var _dd: PackedByteArray
func _px(x: int, y: int) -> float:
	x = clampi(x, 0, dem_w - 1); y = clampi(y, 0, dem_h - 1)
	var o := (y * dem_w + x) * 3
	return float(_dd[o]) * 256.0 + float(_dd[o + 1])

# высота из карт (грубая + подгруженные плитки), и вес настоящих плиток
func elev2(lon: float, lat: float) -> Vector2:
	if _dd.is_empty(): _dd = dem_img.get_data()
	var qx := (lon + 180.0) / 360.0 * dem_w - 0.5; var qy := (90.0 - lat) / 180.0 * dem_h - 0.5
	var ix := floori(qx); var iy := floori(qy); var fx := qx - ix; var fy := qy - iy
	var coarse := lerpf(lerpf(_px(ix, iy), _px(ix + 1, iy), fx), lerpf(_px(ix, iy + 1), _px(ix + 1, iy + 1), fx), fy)
	if tiles != null:
		var hv: Vector2 = tiles.sample(lon, lat)
		if hv.y > 0.0: return Vector2(lerpf(coarse, hv.x, hv.y), hv.y)
	return Vector2(coarse, 0.0)

static func _mdelta(lon: float, lat: float, c: Vector2) -> Vector2:
	return Vector2((lon - c.x) * 111320.0 * cos(deg_to_rad(c.y)), (lat - c.y) * 110574.0)
static func _ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t)

func height(lon: float, lat: float) -> float:
	_lite = float(mat.get_shader_parameter("lite")) > 0.5
	var e := elev2(lon, lat); var h := e.x; var hw := e.y
	var amp := clampf(0.45 * h - 260.0, 0.0, 1500.0)
	var r1 := 0.0; var r2 := 0.0
	var lx := lon; var ly := lat
	if amp > 0.0:
		r2 = pow(1.0 - absf(2.0 * fbm(lx * 42.0 + 5.0, ly * 42.0 + 5.0) - 1.0), 2.0)
		r1 = pow(1.0 - absf(2.0 * fbm(lx * 140.0, ly * 140.0) - 1.0), 2.0)
	var det := (fbm(lx * 12.0, ly * 12.0) - 0.45) * minf(300.0, 70.0 + 0.08 * h)
	if h > 3.0: det += (fbm(lx * 34.0 + 11.0, ly * 34.0 + 11.0) - 0.5) * 55.0
	if amp > 0.0:
		det += (r2 - 0.35) * amp * 0.8
		det += (r1 - 0.35) * amp * 0.45
	det += (fbm(lx * 420.0, ly * 420.0) - 0.5) * minf(160.0, 0.06 * h)
	det *= 1.0 - 0.85 * hw
	h = maxf(0.0, h + det * _ss(0.0, 400.0, h))
	var apt = mat.get_shader_parameter("apt")
	var an = mat.get_shader_parameter("apt_n"); var rd = mat.get_shader_parameter("hi_ready")
	var apt_n: int = int(an) if an != null else 0
	var ready := float(rd) if rd != null else 0.0
	if apt_n > 0 and apt is PackedVector4Array:
		var k := 1.0; var kr_old := 1.0; var best := 1e9; var ae := 0.0
		for i in range(mini(apt_n, 4)):
			var d := _mdelta(lon, lat, Vector2(apt[i].x, apt[i].y))
			var dist := d.length()
			var kr := _ss(3200.0, lerpf(11000.0, 6500.0, ready), dist)
			var hd := deg_to_rad(apt[i].w)
			var a := d.x * sin(hd) + d.y * cos(hd)
			var c := d.x * cos(hd) - d.y * sin(hd)
			var w := (1.0 - _ss(1500.0, 4200.0, absf(c))) * (1.0 - _ss(18000.0, 26000.0, absf(a)))
			k = minf(k, minf(kr, lerpf(1.0, 1.0 - w, ready)))
			kr_old = minf(kr_old, _ss(3200.0, 11000.0, dist))
			if dist < best: best = dist; ae = apt[i].z
		if k < 1.0 and (ready < 0.5 or h > 0.5 or kr_old < 1.0): h = lerpf(ae, h, k)
	return h
