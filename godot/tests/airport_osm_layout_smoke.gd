extends SceneTree

const OSM := preload("res://airport_osm_layout.gd")
const RUNWAYS := preload("res://airport_layout_data.gd")
const REQUIRED := ["ACY", "MHT", "BOS", "PGD", "PHL"]

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _run_smoke_test() -> void:
	if RUNWAYS.DATA.size() != 82:
		_fail("Expected embedded runway geometry for all 82 real airports")
		return
	if OSM.DATA.size() != REQUIRED.size():
		_fail("Detailed OSM airport datasets are not fully embedded")
		return
	var total_taxiways := 0
	var total_aprons := 0
	var total_terminals := 0
	var total_parking := 0
	for airport_id in REQUIRED:
		if not OSM.DATA.has(airport_id):
			_fail("Missing OSM layout for " + airport_id)
			return
		if not RUNWAYS.DATA.has(airport_id):
			_fail("Missing runway geometry for " + airport_id)
			return
		var layout: Dictionary = OSM.DATA[airport_id]
		var runways: Array = RUNWAYS.DATA[airport_id]
		if runways.is_empty():
			_fail("No runway rows for " + airport_id)
			return
		for runway in runways:
			if runway.size() < 10 or float(runway[1]) <= 0.0 or float(runway[2]) <= 0.0:
				_fail("Malformed runway dimensions or end coordinates for " + airport_id)
				return
		var taxiways: Array = layout.get("taxiways", [])
		var taxilanes: Array = layout.get("taxilanes", [])
		var aprons: Array = layout.get("aprons", [])
		var terminals: Array = layout.get("terminals", [])
		var hangars: Array = layout.get("hangars", [])
		var parking: Array = layout.get("parking", [])
		if taxiways.is_empty() or aprons.is_empty() or terminals.is_empty() or parking.is_empty():
			_fail("OSM layout is incomplete for " + airport_id)
			return
		for path in taxiways + taxilanes:
			if path.size() != 4 or path[3].size() < 2 or float(path[1]) < 8.0:
				_fail("Malformed taxiway centerline for " + airport_id)
				return
			for coord in path[3]:
				if coord.size() != 2 or absf(float(coord[0])) > 180.0 or absf(float(coord[1])) > 90.0:
					_fail("Invalid taxiway coordinate for " + airport_id)
					return
		for ring in aprons:
			if ring.size() < 4:
				_fail("Apron polygon is too small for " + airport_id)
				return
		for building in terminals + hangars:
			if building.size() != 3 or building[2].size() < 4 or float(building[1]) < 5.0:
				_fail("Malformed terminal or hangar polygon for " + airport_id)
				return
		for stand in parking:
			if stand.size() != 2 or stand[1].is_empty():
				_fail("Malformed parking-position feature for " + airport_id)
				return
		total_taxiways += taxiways.size() + taxilanes.size()
		total_aprons += aprons.size()
		total_terminals += terminals.size()
		total_parking += parking.size()

	var world_source := FileAccess.get_file_as_string("res://world.gd")
	for token in ["_airport_osm_surface", "_airport_osm_details", "_airport_osm_building", "OPENSTREETMAP CONTRIBUTORS"]:
		if not world_source.contains(token):
			_fail("OSM airport renderer is missing: " + token)
			return
	# Airport runway and OSM geometry are bundled res:// resources, not fetched at runtime.
	if not world_source.contains("res://airport_layout_data.gd") or not world_source.contains("res://airport_osm_layout.gd"):
		_fail("Airport geometry is not embedded as local Godot resources")
		return
	var runway_source := FileAccess.get_file_as_string("res://airport_layout_data.gd")
	var osm_source := FileAccess.get_file_as_string("res://airport_osm_layout.gd")
	if runway_source.contains("https://") or osm_source.contains("https://") or runway_source.contains("HTTPRequest") or osm_source.contains("HTTPRequest"):
		_fail("Airport geometry unexpectedly depends on a network request")
		return
	var sim_source := FileAccess.get_file_as_string("res://assets/sim.js")
	if not sim_source.contains("ACY") or not sim_source.contains("PHL"):
		_fail("Bundled JavaScript airport catalogue is missing the five new airports")
		return

	# Stale route-map tiles must be displayed from local cache before any network refresh.
	var route_source := FileAccess.get_file_as_string("res://routemap.gd")
	var cache_load := route_source.find("var cached := Image.load_from_file(path)")
	if cache_load < 0:
		_fail("Route map does not load cached tiles for offline display")
		return
	var refresh_queue := route_source.find("tile_pending[key] = true", cache_load)
	if refresh_queue < cache_load or not route_source.contains("if cache_age <= TILE_CACHE_SECONDS:"):
		_fail("Route map cache refresh logic would hide old cached tiles offline")
		return

	print("OSM airport layout smoke passed: %d airports, %d taxiway lines, %d aprons, %d terminals, %d parking positions." % [REQUIRED.size(), total_taxiways, total_aprons, total_terminals, total_parking])
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
