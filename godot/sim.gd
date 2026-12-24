extends Node
# Обёртка над встроенным JS-движком: вся логика игры живёт в assets/sim.js (тот же код, что в версии для браузера).
var vm: Variant
var ok := false
var data: Dictionary = {}

func boot() -> bool:
	if ok: return true
	# Загружаем GDExtension явно до создания JSVM. Это исключает зависимость
	# от порядка первого сканирования .godot/extension_list.cfg в CI.
	if not ClassDB.class_exists("JSVM"):
		var ext_path := ProjectSettings.globalize_path("res://jsvm.gdextension")
		var ext_status: int = GDExtensionManager.load_extension(ext_path)
		if ext_status != GDExtensionManager.LOAD_STATUS_OK and not ClassDB.class_exists("JSVM"):
			push_error("JSVM GDExtension load failed; status=%d" % ext_status)
			return false
	if not ClassDB.class_exists("JSVM"):
		push_error("JSVM native class is not registered after loading extension")
		return false
	vm = ClassDB.instantiate("JSVM")
	if vm == null:
		push_error("Could not instantiate JSVM")
		return false
	if not bool(vm.init()):
		push_error("JS init failed")
		return false
	var f := FileAccess.open("res://assets/sim.js", FileAccess.READ)
	var r: String = vm.eval(f.get_as_text(), "sim.js")
	if r.begins_with("ERR"):
		push_error(r); return false
	data = _json(vm.call("sim_data", ""))
	var sf := FileAccess.open("user://save.json", FileAccess.READ)
	var js := "{}"
	if sf: js = sf.get_as_text()
	if js.begins_with("\""): js = str(JSON.parse_string(js))   # старый формат: строка в кавычках
	vm.call("game_load", JSON.stringify(js))
	ok = true
	return true

func _json(s: String):
	if s == "" or s == "undefined": return null
	return JSON.parse_string(s)

func start(o: Dictionary) -> Dictionary:
	return _json(vm.call("sim_start", JSON.stringify(o)))

func step(dt: float) -> float:
	var r: String = str(vm.call_json("sim_step", JSON.stringify([dt])))
	return float(r) if r != "" else 1.0

func ctl(o: Dictionary) -> void:
	vm.eval("sim_ctl(%s)" % JSON.stringify(o), "c")

func act(a: String) -> void:
	vm.eval("sim_act(%s)" % JSON.stringify(a), "a")

func state() -> Dictionary:
	var r = _json(vm.call_json("sim_state", "[]"))
	return r if r != null else {}

func alts() -> Array:
	var r = _json(vm.call("sim_alts", ""))
	return r if r != null else []

func divert(i: int) -> bool:
	return vm.eval("sim_divert(%d)" % i, "d") == "true"

func routes(plane: String, from: String, seed_: int) -> Array:
	var r = _json(vm.call("sim_routes", '"%s","%s",%d' % [plane, from, seed_]))
	return r if r != null else []

# ---------- карьера ----------
func g(fn: String, args := ""):
	return _json(vm.call(fn, args))

func persist() -> void:
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	if f: f.store_string(str(JSON.parse_string(vm.call("game_dump_json", ""))))

var pf := ""
func begin(to: String, drill := "") -> Dictionary:
	# drill: "" обычный рейс, "L:<id>" урок, "D:" испытание дня, иначе id аварии
	var a := "%s,null,null,null,%s" % [JSON.stringify(to), pf if pf != "" else "null"]
	pf = ""
	if drill.begins_with("L:"): a = "%s,null,'lesson',%s" % [JSON.stringify(to), JSON.stringify(drill.substr(2))]
	elif drill.begins_with("S:"): a = "%s,null,'story',%s" % [JSON.stringify(to), JSON.stringify(drill.substr(2))]
	elif drill == "T:": a = "%s,null,'tutorial',null" % JSON.stringify(to)
	elif drill == "D:": a = "%s,null,'daily',null" % JSON.stringify(to)
	elif drill != "": a = "%s,%s,null,null" % [JSON.stringify(to), JSON.stringify(drill)]
	var r = _json(vm.call("game_begin", a))
	return r if r != null else {}

func finish() -> Dictionary:
	var r = _json(vm.call("game_finish", ""))
	persist()
	return r if r != null else {}


# ---------- резервная копия прогресса ----------
func export_save(path: String) -> bool:
	if not ok or path.strip_edges() == "":
		return false
	persist()
	var source := FileAccess.open("user://save.json", FileAccess.READ)
	if source == null:
		return false
	var target := FileAccess.open(path, FileAccess.WRITE)
	if target == null:
		return false
	target.store_string(source.get_as_text())
	target.flush()
	return target.get_error() == OK

func import_save(path: String) -> bool:
	if not ok or path.strip_edges() == "":
		return false
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return false
	var raw_text := source.get_as_text()
	var parsed = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY or parsed.is_empty():
		return false
	persist()
	var old := FileAccess.open("user://save.json", FileAccess.READ)
	if old != null:
		var safety := FileAccess.open("user://save_before_import.json", FileAccess.WRITE)
		if safety != null:
			safety.store_string(old.get_as_text())
	vm.call("game_load", JSON.stringify(raw_text))
	persist()
	return true
