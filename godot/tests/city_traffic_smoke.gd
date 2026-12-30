extends SceneTree

func _initialize() -> void:
	call_deferred("_run_city_traffic_smoke")

func _run_city_traffic_smoke() -> void:
	var city_script := load("res://city.gd") as Script
	if city_script == null:
		push_error("City script could not be loaded.")
		quit(1)
		return
	var city := city_script.new() as Node3D
	if city == null:
		push_error("City script did not create a Node3D instance.")
		quit(1)
		return
	root.add_child(city)
	var world_root := Node3D.new()
	world_root.name = "TrafficSmokeWorld"
	city.add_child(world_root)
	city.set("world_root", world_root)

	city.call("_build_city")

	# Проверяем, что новые здания действительно появились в центральных кварталах.
	var central_building_count := 0
	for city_child in world_root.get_children():
		if city_child.name.begins_with("CityCoreBuilding_"):
			central_building_count += 1
	if central_building_count != 6:
		push_error("Expected six real GLB buildings in the central city blocks.")
		city.free()
		quit(1)
		return
	var surface_cache: Dictionary = city.get("city_surface_texture_cache")
	for surface_name in ["asphalt", "concrete", "paving", "grass", "facade"]:
		var texture_pair: Dictionary = surface_cache.get(surface_name, {})
		if texture_pair.get("albedo") == null or texture_pair.get("normal") == null:
			push_error("City PBR surface is missing its albedo or normal texture: " + surface_name)
			city.free()
			quit(1)
			return
	var asphalt_material := city.call("_city_surface_material", Color.WHITE, "asphalt", 0.96, 4.0) as StandardMaterial3D
	if asphalt_material == null or asphalt_material.albedo_texture == null or not asphalt_material.normal_enabled:
		push_error("City asphalt material is not using its generated PBR maps.")
		city.free()
		quit(1)
		return

	for sign_index in range(6):
		var speed_sign := world_root.get_node_or_null("CitySpeedLimitSign_%02d" % sign_index)
		if speed_sign == null or speed_sign.get_child_count() < 4:
			push_error("City is missing a complete speed-limit sign: " + str(sign_index))
			city.free()
			quit(1)
			return
	if not is_equal_approx(float(city.call("_city_camera_speed_limit", 0)), 30.0) or not is_equal_approx(float(city.call("_city_camera_speed_limit", 5)), 50.0):
		push_error("Speed camera limits do not match central and outer road signs.")
		city.free()
		quit(1)
		return

	var stop_state: Dictionary = city.get("city_stop_sign_stopped_seconds")
	stop_state.clear()
	city.set("driving_speed", 3.0)
	if bool(city.call("_update_city_stop_sign_enforcement", Vector3(237.0, 0.0, 80.0), Vector3(238.0, 0.0, 80.0), 0.1)):
		push_error("City STOP enforcement reported a violation before the stop line.")
		city.free()
		quit(1)
		return
	city.set("driving_speed", 0.0)
	for stopped_frame in range(10):
		city.call("_update_city_stop_sign_enforcement", Vector3(238.0, 0.0, 80.0), Vector3(238.0, 0.0, 80.0), 0.1)
	city.set("driving_speed", 1.2)
	if bool(city.call("_update_city_stop_sign_enforcement", Vector3(241.0, 0.0, 80.0), Vector3(243.0, 0.0, 80.0), 0.1)):
		push_error("A complete stop at STOP should prevent a penalty.")
		city.free()
		quit(1)
		return
	stop_state.clear()
	city.set("driving_speed", 3.0)
	if not bool(city.call("_update_city_stop_sign_enforcement", Vector3(237.0, 0.0, 80.0), Vector3(243.0, 0.0, 80.0), 0.1)):
		push_error("City STOP enforcement missed a stop-line crossing without stopping.")
		city.free()
		quit(1)
		return
	stop_state.clear()
	if bool(city.call("_update_city_stop_sign_enforcement", Vector3(237.0, 0.0, 110.0), Vector3(243.0, 0.0, 110.0), 0.1)):
		push_error("City STOP enforcement triggered outside the approach lane.")
		city.free()
		quit(1)
		return
	stop_state.clear()
	city.set("driving_speed", -3.0)
	city.call("_update_city_stop_sign_enforcement", Vector3(263.0, 0.0, -80.0), Vector3(262.0, 0.0, -80.0), 0.1)
	city.set("driving_speed", 0.0)
	for reverse_stopped_frame in range(10):
		city.call("_update_city_stop_sign_enforcement", Vector3(262.0, 0.0, -80.0), Vector3(262.0, 0.0, -80.0), 0.1)
	city.set("driving_speed", -1.2)
	if bool(city.call("_update_city_stop_sign_enforcement", Vector3(259.0, 0.0, -80.0), Vector3(257.0, 0.0, -80.0), 0.1)):
		push_error("A complete reverse-direction stop should prevent a penalty.")
		city.free()
		quit(1)
		return
	stop_state.clear()

	var stop_sign_count := 0
	for city_child in world_root.get_children():
		if city_child.name.begins_with("CityStopSign_"):
			stop_sign_count += 1
	if stop_sign_count != 16:
		push_error("City should have sixteen visible STOP signs at outer intersections.")
		city.free()
		quit(1)
		return
	if not bool(city.call("_city_stop_sign_line_crossed", 241.0, 243.0, 80.0, 1.0)):
		push_error("City STOP enforcement did not detect a forward stop-line crossing.")
		city.free()
		quit(1)
		return
	if not bool(city.call("_city_stop_sign_line_crossed", 259.0, 257.0, -80.0, -1.0)):
		push_error("City STOP enforcement did not detect a reverse stop-line crossing.")
		city.free()
		quit(1)
		return
	if bool(city.call("_city_stop_sign_line_crossed", 241.0, 243.0, 112.0, 1.0)):
		push_error("City STOP enforcement incorrectly triggered outside the marked lanes.")
		city.free()
		quit(1)
		return

	var drain_frames := world_root.get_node_or_null("CityStormDrainFrames") as MultiMeshInstance3D
	var drain_bars := world_root.get_node_or_null("CityStormDrainBars") as MultiMeshInstance3D
	var manhole_covers := world_root.get_node_or_null("CityManholeCovers") as MultiMeshInstance3D
	if drain_frames == null or drain_bars == null or manhole_covers == null:
		push_error("City streets are missing storm drains or manhole covers.")
		city.free()
		quit(1)
		return
	if drain_frames.multimesh == null or drain_frames.multimesh.instance_count != 64:
		push_error("City storm drain grates are incomplete.")
		city.free()
		quit(1)
		return
	if drain_bars.multimesh == null or drain_bars.multimesh.instance_count != 448:
		push_error("City storm drain grate bars are incomplete.")
		city.free()
		quit(1)
		return
	if manhole_covers.multimesh == null or manhole_covers.multimesh.instance_count != 16:
		push_error("City manhole covers are incomplete.")
		city.free()
		quit(1)
		return
	var bundled_city_assets: Dictionary = city.get("city_asset_pack")
	if bundled_city_assets.size() < 180:
		push_error("City GLB asset library did not load all five CC0 bundles.")
		city.free()
		quit(1)
		return
	var loaded_city_templates: Dictionary = city.get("city_asset_templates")
	if loaded_city_templates.size() < 25:
		push_error("City GLB loader did not instantiate enough valid model templates.")
		city.free()
		quit(1)
		return
	for required_asset in ["ruas/asfalto_reta", "publicos/policia", "mobiliario/hidrante", "veiculos/caminhao_pipa", "ruas/ciclovia", "mobiliario/parquinho", "mobiliario/orelhao", "energia/torre_transmissao", "agua/reservatorio", "beira_rio/barco_pesca", "beira_rio/capivara", "comercial/posto_recarga"]:
		if not loaded_city_templates.has(required_asset):
			push_error("City GLB library failed to load required model: " + required_asset)
			city.free()
			quit(1)
			return
	var pedestrian_data: Array = city.get("pedestrians")
	if pedestrian_data.size() != 12:
		push_error("City should contain twelve pedestrian NPCs.")
		city.free()
		quit(1)
		return
	for pedestrian_data_item in pedestrian_data:
		var route: Array = pedestrian_data_item.get("route", [])
		if route.size() < 4 or float(pedestrian_data_item.get("pace", 0.0)) < 0.8:
			push_error("Pedestrian NPC is missing its sidewalk route or walking speed.")
			city.free()
			quit(1)
			return
	var city_interactions: Array = city.get("interactions")
	var interaction_kinds: Array[String] = []
	for interaction in city_interactions:
		interaction_kinds.append(str(interaction.get("kind", "")))
	for required_kind in ["dealership", "rental", "airport_office"]:
		if not interaction_kinds.has(required_kind):
			push_error("City career interaction is missing: " + required_kind)
			city.free()
			quit(1)
			return
	var novice := {"flights": 0, "landings": 0, "xp": 0, "rank": "Курсант"}
	var ground_access: Dictionary = city.call("_airport_role_access", "ground", novice)
	var atc_access: Dictionary = city.call("_airport_role_access", "atc", novice)
	if bool(ground_access.get("unlocked", true)) or bool(atc_access.get("unlocked", true)):
		push_error("Airport secondary careers must be locked for a new pilot.")
		city.free()
		quit(1)
		return
	var pilot_progress := {"flights": 5, "landings": 3, "xp": 1500, "rank": "Пилот"}
	ground_access = city.call("_airport_role_access", "ground", pilot_progress)
	atc_access = city.call("_airport_role_access", "atc", pilot_progress)
	if not bool(ground_access.get("unlocked", false)) or bool(atc_access.get("unlocked", true)):
		push_error("Ground services should unlock before the dispatcher role.")
		city.free()
		quit(1)
		return
	var captain_progress := {"flights": 15, "landings": 10, "xp": 3500, "rank": "Командир"}
	atc_access = city.call("_airport_role_access", "atc", captain_progress)
	if not bool(atc_access.get("unlocked", false)):
		push_error("Dispatcher role should unlock at captain progression.")
		city.free()
		quit(1)
		return
	var park := world_root.get_node_or_null("CityPark")
	if park == null:
		push_error("City park root is missing.")
		city.free()
		quit(1)
		return
	for component_name in ["ParkPaths", "ParkBenches", "ParkPlayground", "ParkFlowerbeds", "ParkLamps"]:
		var component := park.get_node_or_null(component_name)
		if component == null or component.get_child_count() == 0:
			push_error("City park component is missing or empty: " + component_name)
			city.free()
			quit(1)
			return
	if park.get_node("ParkBenches").get_child_count() != 6 or park.get_node("ParkFlowerbeds").get_child_count() != 8 or park.get_node("ParkLamps").get_child_count() != 6:
		push_error("City park is missing benches, flowerbeds or lamps.")
		city.free()
		quit(1)
		return
	var playground := park.get_node("ParkPlayground")
	if playground.get_node_or_null("SwingSet") == null or playground.get_node_or_null("PlaygroundSlide") == null:
		push_error("City playground is missing its swing set or slide.")
		city.free()
		quit(1)
		return

	if (city.get("street_lights") as Array).size() != 8 or (city.get("street_lamp_glow_materials") as Array).size() != 8:
		push_error("City street lighting does not contain eight complete lamp posts.")
		city.free()
		quit(1)
		return
	if world_root.get_node_or_null("CityBusStop_01") == null or world_root.get_node_or_null("CityBusStop_02") == null:
		push_error("One or more city bus shelters are missing.")
		city.free()
		quit(1)
		return



	var plaza := world_root.get_node_or_null("CityPlazaFurniture")
	if plaza == null or plaza.get_node_or_null("PlazaKiosk") == null or plaza.get_node_or_null("PlazaPergola") == null:
		push_error("City central plaza is missing its kiosk or pergola.")
		city.free()
		quit(1)
		return
	if plaza.get_node("PlazaBenches").get_child_count() != 4 or plaza.get_node("PlazaBins").get_child_count() != 2:
		push_error("City central plaza is missing seating or public bins.")
		city.free()
		quit(1)
		return
	var fitness := world_root.get_node_or_null("CityOutdoorFitness")
	if fitness == null:
		push_error("City outdoor fitness area is missing.")
		city.free()
		quit(1)
		return
	if not fitness.position.is_equal_approx(Vector3(112.0, 0.0, -25.0)):
		push_error("City outdoor fitness area overlaps the central plaza pergola.")
		city.free()
		quit(1)
		return
	var riverside := world_root.get_node_or_null("CityRiversidePromenade")
	if riverside == null or riverside.get_node_or_null("PromenadeCycleLane") == null:
		push_error("City riverside promenade is missing its walking path or cycle lane.")
		city.free()
		quit(1)
		return
	for fixture_index in range(8):
		var lamp_name := "PromenadeLamp_%02d" % fixture_index
		var planter_name := "PromenadePlanter_%02d" % fixture_index
		var lamp := riverside.get_node_or_null(lamp_name)
		var planter := riverside.get_node_or_null(planter_name)
		if lamp == null or lamp.get_child_count() < 2 or planter == null or planter.get_child_count() < 4:
			push_error("Riverside promenade is missing a complete lamp or planted fixture: " + str(fixture_index))
			city.free()
			quit(1)
			return
	var cycle_lane := riverside.get_node_or_null("PromenadeCycleLane")
	if cycle_lane == null or cycle_lane.get_child_count() != 35:
		push_error("City riverside cycle lane is missing its surface, edge lines or dashed divider.")
		city.free()
		quit(1)
		return
	for repair_name in ["PromenadeBikeRepair_00", "PromenadeBikeRepair_01"]:
		var repair := riverside.get_node_or_null(repair_name)
		if repair == null or repair.get_node_or_null("RepairLabel") == null or repair.get_child_count() < 5:
			push_error("Riverside bicycle repair station is missing its stand, pump or sign: " + repair_name)
			city.free()
			quit(1)
			return
	var viewpoint := world_root.get_node_or_null("CityRiversideViewpoint")
	if viewpoint == null or viewpoint.get_node_or_null("ViewpointInformation") == null or viewpoint.get_node_or_null("ViewpointBikeRack") == null:
		push_error("City riverside viewpoint is missing its information panel or bicycle rack.")
		city.free()
		quit(1)
		return
	if viewpoint.get_node_or_null("ViewpointBench_00") == null or viewpoint.get_node_or_null("ViewpointBench_01") == null:
		push_error("City riverside viewpoint is missing its seating.")
		city.free()
		quit(1)
		return
	var access_ramp := viewpoint.get_node_or_null("ViewpointAccessibleRamp")
	if access_ramp == null or access_ramp.get_child_count() < 3:
		push_error("City riverside viewpoint is missing its accessible ramp, tactile markers or handrails.")
		city.free()
		quit(1)
		return
	var ramp_surface := access_ramp.get_child(0) as MeshInstance3D
	if ramp_surface == null or not is_equal_approx(rad_to_deg(ramp_surface.rotation.x), -1.4):
		push_error("City riverside accessible ramp does not have its shallow approach slope.")
		city.free()
		quit(1)
		return
	for station_name in ["PullUpStation", "ParallelBarsStation", "BalanceBeamStation", "StepPlatformStation"]:
		var station := fitness.get_node_or_null(station_name)
		if station == null or station.get_child_count() == 0:
			push_error("City outdoor fitness station is missing: " + station_name)
			city.free()
			quit(1)
			return
	if fitness.get_node_or_null("FitnessSign") == null:
		push_error("City outdoor fitness area is missing its sign.")
		city.free()
		quit(1)
		return
	var terminal := world_root.get_node_or_null("CityBusTerminal")
	if terminal == null or terminal.get_node_or_null("TerminalHall") == null or terminal.get_node_or_null("TerminalPlatforms") == null:
		push_error("City bus terminal is missing its hall or platforms.")
		city.free()
		quit(1)
		return
	var terminal_platforms := terminal.get_node("TerminalPlatforms")
	if terminal_platforms.get_child_count() != 2 or terminal.get_node_or_null("BaySign_01") == null or terminal.get_node_or_null("BaySign_02") == null:
		push_error("City bus terminal is missing its two signed boarding bays.")
		city.free()
		quit(1)
		return
	if terminal.get_node_or_null("BikeRack") == null:
		push_error("City bus terminal is missing its bicycle parking.")
		city.free()
		quit(1)
		return
	if world_root.get_node_or_null("CityPublicParking") == null or world_root.get_node_or_null("CityParkingBayLines") == null:
		push_error("City public parking or its marked bays are missing.")
		city.free()
		quit(1)
		return
	var architecture_detail_count := 0
	for building in world_root.get_children():
		if building is Node3D and building.get_node_or_null("ArchitectureDetails") != null:
			architecture_detail_count += building.get_node("ArchitectureDetails").get_child_count()
	if architecture_detail_count < 60:
		push_error("City buildings are missing roof, balcony and HVAC architectural details.")
		city.free()
		quit(1)
		return
	for district_name in ["CityDistrict_ГОСТИНИЦА", "CityDistrict_КАФЕ", "CityDistrict_МАГАЗИНЫ"]:
		var district := world_root.get_node_or_null(district_name)
		if district == null or district.get_node_or_null("StorefrontDetails") == null:
			push_error("A city district is missing its detailed storefront: " + district_name)
			city.free()
			quit(1)
			return
		if district.get_node("StorefrontDetails").get_child_count() < 12:
			push_error("A city storefront is missing glass, framing, entrance or signage details.")
			city.free()
			quit(1)
			return
	var parked_cars: Array = city.get("parked_city_vehicles")
	if parked_cars.size() != 4:
		push_error("Expected four parked cars in the public parking lot.")
		city.free()
		quit(1)
		return
	var buses: Array = city.get("city_buses")
	if buses.size() != 1 or world_root.get_node_or_null("CityRouteBus_01") == null:
		push_error("The scheduled city route bus is missing.")
		city.free()
		quit(1)
		return
	var bus_data: Dictionary = buses[0]
	var bus_node := bus_data.node as Node3D
	var bus_doors: Array = bus_data.door_nodes
	if bus_node == null or bus_doors.size() != 4:
		push_error("City bus is missing its route body or door meshes.")
		city.free()
		quit(1)
		return
	if not is_equal_approx(bus_node.position.z, 87.0):
		push_error("City bus is not aligned with its dedicated route lane.")
		city.free()
		quit(1)
		return

	var tactile_batch := world_root.get_node_or_null("CityTactileCrossingPads") as MultiMeshInstance3D
	if tactile_batch == null or tactile_batch.multimesh == null or tactile_batch.multimesh.instance_count != 336:
		push_error("Tactile crossing pads must cover central and outer pedestrian crossings.")
		city.free()
		quit(1)
		return
	var crossing_batch := world_root.get_node_or_null("CityPedestrianCrossings") as MultiMeshInstance3D
	if crossing_batch == null or crossing_batch.multimesh == null or crossing_batch.multimesh.instance_count != 336:
		push_error("Pedestrian crossings must cover the central and eight outer STOP junctions.")
		city.free()
		quit(1)
		return

	for marking_name in ["CityLaneCenterLines", "CityPedestrianCrossings", "CityHorizontalStopLines", "CityVerticalStopLines"]:
		if world_root.get_node_or_null(marking_name) == null:
			push_error("City road marking batch is missing: " + marking_name)
			city.free()
			quit(1)
			return

	var cars: Array = city.get("moving_cars")
	if cars.size() != 8:
		push_error("Expected eight traffic vehicles, got %d." % cars.size())
		city.free()
		quit(1)
		return
	for index in range(cars.size()):
		var data: Dictionary = cars[index]
		var vehicle := data.get("node") as Node3D
		if vehicle == null or data.get("body_material") == null or data.get("front_bumper") == null:
			push_error("Traffic vehicle %d is missing a visual or damage component." % index)
			city.free()
			quit(1)
			return
		if str(data.get("axis", "")) not in ["x", "z"]:
			push_error("Traffic vehicle %d has an invalid route axis." % index)
			city.free()
			quit(1)
			return
		var vehicle_wheels: Array = data.get("wheel_nodes", [])
		var vehicle_brakes: Array = data.get("brake_lamps", [])
		if vehicle_wheels.size() != 4 or vehicle_brakes.size() != 2:
			push_error("Traffic vehicle %d is missing wheel or brake lamp meshes." % index)
			city.free()
			quit(1)
			return

	var first_wheels: Array = cars[0].wheel_nodes
	var first_wheel := first_wheels[0] as MeshInstance3D
	var wheel_angle_before := first_wheel.rotation.z
	city.set("clock_hours", 22.0)
	city.call("_update_city_traffic", 0.1)
	if is_equal_approx(first_wheel.rotation.z, wheel_angle_before):
		push_error("Traffic wheels did not animate while the vehicle was moving.")
		city.free()
		quit(1)
		return
	if not (cars[0].front_lamps[0] as MeshInstance3D).visible:
		push_error("Vehicle headlights did not switch on during night hours.")
		city.free()
		quit(1)
		return

	var pedestrian_heads: Array = city.get("pedestrian_signal_heads")
	if pedestrian_heads.size() != 16:
		push_error("Expected sixteen pedestrian signal heads across four intersections.")
		city.free()
		quit(1)
		return
	city.set("city_seconds", 0.0)
	if int(city.call("_pedestrian_signal_state", "z")) != 2 or int(city.call("_pedestrian_signal_state", "x")) != 0:
		push_error("Pedestrian green phase does not match the red vehicle phase.")
		city.free()
		quit(1)
		return
	city.set("city_seconds", 9.0)
	if int(city.call("_pedestrian_signal_state", "z")) != 1:
		push_error("Pedestrian signal is missing the crossing-clearance phase.")
		city.free()
		quit(1)
		return
	city.set("city_seconds", 12.0)
	if int(city.call("_pedestrian_signal_state", "x")) != 2 or int(city.call("_pedestrian_signal_state", "z")) != 0:
		push_error("Pedestrian signals do not swap phases with the perpendicular traffic flow.")
		city.free()
		quit(1)
		return
	city.call("_update_city_signal_visuals")
	var x_signal: Dictionary = pedestrian_heads[0]
	if (x_signal.red as MeshInstance3D).visible or not (x_signal.green_parts[0] as MeshInstance3D).visible:
		push_error("Pedestrian green icon did not switch on during its walk phase.")
		city.free()
		quit(1)
		return
	var heads: Array = city.get("traffic_signal_heads")
	if heads.size() != 16:
		push_error("Expected four traffic signal heads at each of four intersections.")
		city.free()
		quit(1)
		return
	var crossers: Array = city.get("crossing_pedestrians")
	if crossers.size() != 8:
		push_error("Expected eight pedestrian crossing routes.")
		city.free()
		quit(1)
		return
	var crowd: Array = city.get("pedestrians")
	if crowd.size() != 12:
		push_error("Expected twelve walking city pedestrians.")
		city.free()
		quit(1)
		return
	var npc_interaction_count := 0
	for interaction in city_interactions:
		if str(interaction.get("kind", "")) == "npc" and interaction.get("node") is Node3D:
			npc_interaction_count += 1
	if npc_interaction_count != 12:
		push_error("Each city NPC should have a live dialogue interaction.")
		city.free()
		quit(1)
		return
	for person_data in crowd:
		if str(person_data.get("npc_name", "")).is_empty() or str(person_data.get("job", "")).is_empty():
			push_error("A city NPC is missing its name or occupation.")
			city.free()
			quit(1)
			return
		var crowd_rig: Dictionary = person_data.get("rig", {})
		if (crowd_rig.get("arms", []) as Array).size() != 2 or (crowd_rig.get("legs", []) as Array).size() != 2:
			push_error("A walking city pedestrian is missing articulated limbs.")
			city.free()
			quit(1)
			return
	for person_data in crossers:
		var crossing_rig: Dictionary = person_data.get("rig", {})
		if (crossing_rig.get("arms", []) as Array).size() != 2 or (crossing_rig.get("legs", []) as Array).size() != 2:
			push_error("A crossing pedestrian is missing articulated limbs.")
			city.free()
			quit(1)
			return
	city.set("city_seconds", 0.0)
	if int(city.call("_traffic_signal_state", "x")) != 2 or int(city.call("_traffic_signal_state", "z")) != 0:
		push_error("East-west traffic signal phase is incorrect.")
		city.free()
		quit(1)
		return
	city.set("city_seconds", 11.0)
	if int(city.call("_traffic_signal_state", "x")) != 0 or int(city.call("_traffic_signal_state", "z")) != 2:
		push_error("North-south traffic signal phase is incorrect.")
		city.free()
		quit(1)
		return
	city.set("city_seconds", 12.0)
	var x_walker: Dictionary = crossers[0]
	var z_walker: Dictionary = crossers[1]
	var x_walker_node := x_walker.node as Node3D
	var z_walker_node := z_walker.node as Node3D
	var x_walker_before := x_walker_node.position
	var z_walker_before := z_walker_node.position
	city.call("_update_city_pedestrian_crossings", 0.5)
	if not bool(x_walker.active) or x_walker_node.position.is_equal_approx(x_walker_before):
		push_error("Pedestrian did not begin crossing while its road signal was red.")
		city.free()
		quit(1)
		return
	var crossing_arms: Array = x_walker.rig.arms
	var crossing_legs: Array = x_walker.rig.legs
	if is_zero_approx((crossing_arms[0] as Node3D).rotation.x) or is_zero_approx((crossing_legs[1] as Node3D).rotation.x):
		push_error("Pedestrian limbs did not animate while crossing.")
		city.free()
		quit(1)
		return
	if bool(z_walker.active) or not z_walker_node.position.is_equal_approx(z_walker_before):
		push_error("Pedestrian crossed while its road signal was green.")
		city.free()
		quit(1)
		return

	# A car approaching a red signal must stop at the painted stop-line distance
	# and switch on its brake lights.
	var red_light_car: Dictionary = cars[0]
	var red_light_node := red_light_car.node as Node3D
	red_light_car.coordinate = -90.0
	red_light_car.speed = 8.0
	red_light_car.base_speed = 8.0
	red_light_node.position = Vector3(-90.0, 0.0, float(red_light_car.lane))
	city.set("city_seconds", 12.0)
	city.call("_update_city_traffic", 0.1)
	var brake_lamps: Array = red_light_car.brake_lamps
	if not (brake_lamps[0] as MeshInstance3D).visible:
		push_error("Brake lights did not illuminate while stopping for a red signal.")
		city.free()
		quit(1)
		return

	# The bus must slow down when a pedestrian is already crossing its lane.
	var bus_crossing: Dictionary = crossers[0]
	var bus_crossing_node := bus_crossing.node as Node3D
	bus_crossing.active = true
	bus_crossing_node.position = Vector3(136.0, 0.0, 87.0)
	bus_data.coordinate = 130.0
	bus_data.direction = 1.0
	bus_data.speed = 7.6
	bus_node.position = Vector3(130.0, 0.0, 87.0)
	city.call("_update_city_buses", 0.5)
	if float(bus_data.speed) >= 7.6:
		push_error("City bus did not yield to a pedestrian on the crossing.")
		city.free()
		quit(1)
		return
	bus_crossing.active = false

	# The bus must stop at the second terminal, open its doors and reverse after dwell.
	bus_data.coordinate = 144.5
	bus_data.direction = 1.0
	bus_data.speed = 7.0
	bus_node.position = Vector3(144.5, 0.0, 87.0)
	city.call("_update_city_buses", 0.5)
	if not is_equal_approx(bus_node.position.x, 145.0) or float(bus_data.stop_timer) < 3.9:
		push_error("City bus did not stop at its terminal.")
		city.free()
		quit(1)
		return
	for door in bus_doors:
		if not (door as MeshInstance3D).visible:
			push_error("City bus doors did not open during the scheduled stop.")
			city.free()
			quit(1)
			return
	city.call("_update_city_buses", 4.1)
	if float(bus_data.direction) >= 0.0 or not is_equal_approx(bus_node.rotation.y, PI):
		push_error("City bus did not reverse after its terminal dwell.")
		city.free()
		quit(1)
		return
	var terminal_x := bus_node.position.x
	city.call("_update_city_buses", 0.5)
	if bus_node.position.x >= terminal_x:
		push_error("City bus did not depart towards the opposite terminal.")
		city.free()
		quit(1)
		return

	# Force a controlled test collision between two traffic vehicles.
	var first: Dictionary = cars[0]
	var second: Dictionary = cars[4]
	var first_node := first.node as Node3D
	var second_node := second.node as Node3D
	first_node.position = Vector3(12.0, 0.0, 12.0)
	second_node.position = Vector3(13.0, 0.0, 12.0)
	first.speed = 10.0
	second.speed = 0.0
	city.call("_resolve_city_vehicle_collisions")
	if int(first.damage_level) < 1 or int(second.damage_level) < 1:
		push_error("Vehicle collision did not apply visible damage to both cars.")
		city.free()
		quit(1)
		return
	var first_health_after_hit := float(first.health)
	city.call("_resolve_city_vehicle_collisions")
	if absf(float(first.health) - first_health_after_hit) > 0.001:
		push_error("Collision cooldown did not prevent repeated damage.")
		city.free()
		quit(1)
		return

	city.call("_damage_city_vehicle", first, 45.0, "front")
	city.call("_damage_city_vehicle", first, 60.0, "front")
	if not bool(first.wrecked) or first.smoke == null:
		push_error("A destroyed city vehicle did not stop and create a smoke effect.")
		city.free()
		quit(1)
		return

	city.free()
	print("CITY TRAFFIC SMOKE: eight vehicles, signal phases, collision damage, cooldown and wreck smoke passed.")
	quit(0)
