extends SceneTree

const RUNWAYS := preload("res://airport_layout_data.gd")
const PROFILES := preload("res://airport_profiles.gd")
const MARKINGS := preload("res://airport_marking_profiles.gd")
const REQUIRED := ["ACY", "MHT", "BOS", "PGD", "PHL"]

func _initialize() -> void:
	call_deferred("_run_smoke_test")

func _load_osm_data(airport_id: String) -> Dictionary:
	var path := "res://airport_osm_layouts/%s.gd" % airport_id
	if not FileAccess.file_exists(path):
		return {}
	var data_script: GDScript = load(path) as GDScript
	if data_script == null:
		return {}
	var constants: Dictionary = data_script.get_script_constant_map()
	var payload: Variant = constants.get("DATA", {})
	return payload if typeof(payload) == TYPE_DICTIONARY else {}

func _airport_osm_ids() -> Array[String]:
	var ids: Array[String] = []
	var directory := DirAccess.open("res://airport_osm_layouts")
	if directory == null:
		return ids
	directory.list_dir_begin()
	var file_name := directory.get_next()
	while not file_name.is_empty():
		if not directory.current_is_dir() and file_name.ends_with(".gd"):
			ids.append(file_name.get_basename())
		file_name = directory.get_next()
	directory.list_dir_end()
	ids.sort()
	return ids

func _run_smoke_test() -> void:
	if RUNWAYS.DATA.size() != 82:
		_fail("Expected embedded runway geometry for all 82 real airports")
		return
	var osm_ids := _airport_osm_ids()
	if osm_ids.size() != 82:
		_fail("Expected offline OSM geometry scripts for all 82 real airports; found " + str(osm_ids.size()))
		return
	if PROFILES.P.size() != 82:
		_fail("Expected a visual profile for every real airport")
		return
	if not MARKINGS.P.has("AMS") or not MARKINGS.P.has("CDG"):
		_fail("Expected AIP-verified marking profiles for Amsterdam and Paris CDG")
		return
	var cdg_markings: Dictionary = MARKINGS.P["CDG"]
	for runway_end in ["08L", "26R", "08R", "26L", "09L", "27R", "09R", "27L"]:
		if not runway_end in cdg_markings.get("tdz", []):
			_fail("CDG AIP profile is missing touchdown-area marking for " + runway_end)
			return
	if not cdg_markings.has("displaced_thresholds") or not cdg_markings.has("rwsl_runways"):
		_fail("CDG AIP profile is missing displaced-threshold or RWSL source data")
		return
	var total_taxiways := 0
	var total_aprons := 0
	var total_terminals := 0
	var total_parking := 0
	for airport_id in REQUIRED:
		if not osm_ids.has(airport_id):
			_fail("Missing OSM layout for " + airport_id)
			return
		if not RUNWAYS.DATA.has(airport_id):
			_fail("Missing runway geometry for " + airport_id)
			return
		var layout: Dictionary = _load_osm_data(airport_id)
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
	for token in ["_airport_osm_surface", "_airport_osm_details", "_airport_osm_building", "_airport_marking_has", "tdz_distances", "airport_marking_profiles.gd", "OPENSTREETMAP CONTRIBUTORS"]:
		if not world_source.contains(token):
			_fail("OSM airport renderer is missing: " + token)
			return
	for token in ["func departure_spawn_data() -> Dictionary", "func _airport_path_offset", "Кромки реальных рулёжек", "paired solid and broken yellow lines", "func _airport_runway_designators", "func _airport_runway_papi", "func _airport_runway_approach_lights", "_airport_runway_approach_lights(parent, start, direction)", "Runway_Approach_White_Lights", "Runway_Approach_Red_Side_Lights", "_airport_runway_papi(parent,", "_airport_runway_designators(n,", "func _airport_secondary_taxiways", "_airport_secondary_taxiways(st,", "var runway_rows: Array = AR.DATA.get(id, [])", "func _airport_osm_facade_details", "_airport_osm_facade_details(parent,", "func _airport_osm_taxiway_lights", "_airport_osm_taxiway_lights(detail,", "func _airport_osm_holding_lights", "_airport_osm_holding_lights(detail,", "func _airport_osm_service_equipment", "_airport_osm_service_equipment(detail, stand, direction,", "ground-power-unit-326361", "belt-loader-3d84fd", "baggage-tug-fb69f7", "if i < 2:", "RunwayGuardLight_AmberLenses", "nearest_distance > 80.0 * 80.0", "var touchdown_distances: Array[float]", "touchdown_count >= 12", "threshold_sign * (runway_len * 0.5 - distance - 11.0)", "func _terminal_profile_rear_detail", "_terminal_profile_rear_detail(n,", "var jetbridge_count := 0", "jetbridge_count < jetbridge_budget", "var parked_budget: int = [3, 4, 6, 8][detail_level]", "var jetbridge_budget: int = [2, 3, 5, 8][detail_level]", "var max_light_positions: int = [300, 600, 900, 1200][clampi(quality, 0, 3)]", "while next_light < segment_length and positions.size() < max_light_positions", "if positions.size() >= max_light_positions:", "_airport_osm_jetbridge(detail, gp, nearest_stand)", "var mapped_axis := stand_finish - stand_start", "mapped_axis.dot(direction) < 0.0", "func _airport_osm_jetbridge", "Jetbridge_GateRotunda", "Jetbridge_PassengerWindows", "Jetbridge_DockingHead", "Jetbridge_BogieWheel", "func _airport_osm_apron_lighting", "_airport_osm_apron_lighting(detail, apron_min, apron_max, apron_center)", "OSM_ApronFloodlightMast_", "airport_apron_lights", "StandLabel_", "var stand_mark_position := stand + stand_side * 36.0", "stand_label.rotation.y = deg_to_rad(yaw)", "painted_stand.position = Vector3(stand_mark_position.x", "APRON_Y + 0.035, stand_mark_position.y)", "StandPaint_", "painted_stand.rotation_degrees = Vector3(-90.0, yaw, 0.0)", "Yellow lead-in lines follow the mapped aircraft stand centerlines.", "Color(0.98, 0.78, 0.18)"]:
		if not world_source.contains(token):
			_fail("Shared real-runway airport enhancement is missing: " + token)
			return
	# Airport runway and OSM geometry are bundled res:// resources, not fetched at runtime.
	if not world_source.contains("res://airport_layout_data.gd") or not world_source.contains("airport_osm_layouts/%s.gd"):
		_fail("Airport geometry is not embedded as on-demand local Godot resources")
		return
	var export_source := FileAccess.get_file_as_string("res://export_presets.cfg")
	if not export_source.contains('export_filter="all_resources"'):
		_fail("Android export preset must include all per-airport OSM resources")
		return
	var runway_source := FileAccess.get_file_as_string("res://airport_layout_data.gd")
	var osm_source := FileAccess.get_file_as_string("res://airport_osm_layouts/ACY.gd")
	if runway_source.contains("https://") or osm_source.contains("https://") or runway_source.contains("HTTPRequest") or osm_source.contains("HTTPRequest"):
		_fail("Airport geometry unexpectedly depends on a network request")
		return
	var sim_source := FileAccess.get_file_as_string("res://assets/sim.js")
	for token in ["setAirportSpawn(o)", "function sim_set_airport_spawn(o)", "const remaining = pb.y1 - this.yPos", "this.osmStartStand"]:
		if not sim_source.contains(token):
			_fail("OSM departure stand integration is missing: " + token)
			return
	var catalog_start := sim_source.find("const AIRPORTS = [")
	var catalog_end := sim_source.find("];", catalog_start)
	if catalog_start < 0 or catalog_end <= catalog_start:
		_fail("Bundled JavaScript airport catalogue could not be located")
		return
	var airport_catalog := sim_source.substr(catalog_start, catalog_end - catalog_start)
	var id_regex := RegEx.new()
	if id_regex.compile("id:\\s*'([A-Z0-9]+)'") != OK:
		_fail("Could not compile airport catalogue ID checker")
		return
	var catalog_ids := {}
	for found in id_regex.search_all(airport_catalog):
		catalog_ids[found.get_string(1)] = true
	if catalog_ids.size() != 83 or not catalog_ids.has("XIA"):
		_fail("Expected 82 real airports and fictional XIA in the embedded JavaScript catalogue")
		return
	for airport_id in catalog_ids.keys():
		if airport_id != "XIA" and not RUNWAYS.DATA.has(airport_id):
			_fail("Airport catalogue entry has no embedded runway geometry: " + str(airport_id))
			return
		if airport_id != "XIA" and not PROFILES.P.has(airport_id):
			_fail("Airport catalogue entry has no visual profile: " + str(airport_id))
			return
	for airport_id in osm_ids:
		if not catalog_ids.has(airport_id) or not RUNWAYS.DATA.has(airport_id):
			_fail("OSM layout belongs to an airport outside the offline catalogue: " + airport_id)
			return
		var extra_layout: Dictionary = _load_osm_data(airport_id)
		var geometry_count := 0
		for field in ["taxiways", "taxilanes", "aprons", "terminals", "hangars", "parking", "gates", "holding", "windsocks"]:
			var rows: Array = extra_layout.get(field, [])
			geometry_count += rows.size()
		if geometry_count == 0:
			_fail("OSM layout contains no usable airport features: " + airport_id)
			return
		for path in extra_layout.get("taxiways", []) + extra_layout.get("taxilanes", []):
			if path.size() != 4 or path[3].size() < 2:
				_fail("Malformed expanded OSM taxiway geometry: " + airport_id)
				return
		for ring in extra_layout.get("aprons", []):
			if ring.size() < 4:
				_fail("Malformed expanded OSM apron polygon: " + airport_id)
				return
		for building in extra_layout.get("terminals", []) + extra_layout.get("hangars", []):
			if building.size() != 3 or building[2].size() < 4:
				_fail("Malformed expanded OSM building polygon: " + airport_id)
				return
		for stand in extra_layout.get("parking", []):
			if stand.size() != 2 or stand[1].size() < 2:
				_fail("Malformed expanded OSM parking position: " + airport_id)
				return
	# Validate every bundled runway record, not only the five detailed OSM airports.
	for airport_id in RUNWAYS.DATA.keys():
		var all_runways: Array = RUNWAYS.DATA[airport_id]
		if all_runways.is_empty():
			_fail("Airport has an empty embedded runway list: " + str(airport_id))
			return
		for runway in all_runways:
			if runway.size() < 10 or float(runway[1]) <= 0.0 or float(runway[2]) <= 0.0:
				_fail("Malformed embedded runway data: " + str(airport_id))
				return
			if absf(float(runway[4])) > 90.0 or absf(float(runway[7])) > 90.0 or absf(float(runway[5])) > 180.0 or absf(float(runway[8])) > 180.0:
				_fail("Out-of-range runway coordinates: " + str(airport_id))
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

	print("OSM airport layout smoke passed: %d per-airport scripts; baseline: %d taxiway lines, %d aprons, %d terminals, %d parking positions." % [osm_ids.size(), total_taxiways, total_aprons, total_terminals, total_parking])
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
