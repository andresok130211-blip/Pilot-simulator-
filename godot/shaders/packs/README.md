# Пакеты шейдеров (присланы пользователем 2026-12-10)

Проверка: загрузка в Godot 4.3, рендерер GL Compatibility (как в игре), xvfb.
Статус «да» — шейдер компилируется. Не подключены к игре: сначала нужно решить, какие брать (нагрузка на телефон).

| пакет | шейдер | компилируется | ошибка |
|---|---|---|---|
| aircraft_detail_pack_05 | aircraft_cockpit_glazing.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_engine_nacelle_metal.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_exhaust_soot_streaks.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_fuselage_pbr_detail.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_panel_lines_rivets.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_tire_tread_detail.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_turbine_fan_face.gdshader | да |  |
| aircraft_detail_pack_05 | aircraft_wing_composite.gdshader | да |  |
| aircraft_physics_fx_pack_09 | aircraft_surface_wetness.gdshader | да |  |
| aircraft_physics_fx_pack_09 | brake_smoke_surface.gdshader | да |  |
| aircraft_physics_fx_pack_09 | contrail_fading_ribbon.gdshader | да |  |
| aircraft_physics_fx_pack_09 | engine_exhaust_plume.gdshader | да |  |
| aircraft_physics_fx_pack_09 | engine_heat_haze.gdshader | да |  |
| aircraft_physics_fx_pack_09 | wing_condensation.gdshader | да |  |
| aircraft_physics_fx_pack_09 | wingtip_vortex_ribbon.gdshader | нет | ERROR: shader type fog not supported in OpenGL renderer |
| airport_atmosphere_pack_06 | airport_low_fog_volume.gdshader | да |  |
| airport_atmosphere_pack_06 | procedural_sunset_sky.gdshader | нет | SHADER ERROR: Invalid arguments for the built-in function: "ivec2(uint,uint)". |
| airport_atmosphere_pack_06 | rain_storm_particles.gdshader | нет | SHADER ERROR: Invalid arguments for the built-in function: "ivec2(uint,uint)". |
| airport_atmosphere_pack_06 | snow_weather_particles.gdshader | да |  |
| airport_atmosphere_pack_06 | volumetric_cloud_sky.gdshader | нет | SHADER ERROR: Invalid arguments for the built-in function: "ivec2(uint,uint)". |
| airport_atmosphere_pack_06 | windblown_dust_particles.gdshader | да |  |
| airport_ground_pbr_pack_10 | airport_painted_markings.gdshader | да |  |
| airport_ground_pbr_pack_10 | concrete_runway_cracks.gdshader | да |  |
| airport_ground_pbr_pack_10 | ground_dirt_and_oil_stains.gdshader | да |  |
| airport_ground_pbr_pack_10 | ground_parallax_detail.gdshader | да |  |
| airport_ground_pbr_pack_10 | pbr_puddle_surface.gdshader | да |  |
| airport_ground_pbr_pack_10 | rubber_tire_marks_decal.gdshader | да |  |
| airport_ground_pbr_pack_10 | runway_asphalt_advanced_pbr.gdshader | да |  |
| airport_ground_pbr_pack_10 | taxiway_gravel_shoulder.gdshader | да |  |
| airport_lighting_pack_07 | aircraft_landing_light_beam.gdshader | да |  |
| airport_lighting_pack_07 | aircraft_nav_strobe_flash.gdshader | да |  |
| airport_lighting_pack_07 | airport_floodlight_lens.gdshader | да |  |
| airport_lighting_pack_07 | approach_papi_lights.gdshader | да |  |
| airport_lighting_pack_07 | night_airport_window_emission.gdshader | да |  |
| airport_lighting_pack_07 | runway_centerline_light.gdshader | да |  |
| airport_lighting_pack_07 | runway_light_glass_lens.gdshader | да |  |
| airport_lighting_pack_07 | taxiway_blue_edge_lights.gdshader | да |  |
| cinematic_camera_pack_08 | bloom_highlight_extract.gdshader | да |  |
| cinematic_camera_pack_08 | camera_motion_blur.gdshader | да |  |
| cinematic_camera_pack_08 | cinematic_color_grade.gdshader | да |  |
| cinematic_camera_pack_08 | cinematic_vignette.gdshader | да |  |
| cinematic_camera_pack_08 | cockpit_glass_overlay.gdshader | да |  |
| cinematic_camera_pack_08 | depth_of_field_bokeh.gdshader | да |  |
| cinematic_camera_pack_08 | lens_chromatic_aberration.gdshader | да |  |
| max_realism_shader_files | aircraft_glass.gdshader | нет | SHADER ERROR: Unknown identifier in expression: 'CLEARCOAT_GLOSS'. |
| max_realism_shader_files | aircraft_paint_pbr.gdshader | да |  |
| max_realism_shader_files | cloud_volume_shell.gdshader | да |  |
| max_realism_shader_files | screen_color_grade.gdshader | да |  |
| max_realism_shader_files | terrain_triplanar_detail.gdshader | да |  |
| max_realism_shader_files | water_reflection_surface.gdshader | да |  |
| max_realism_shader_files | wet_runway_pbr.gdshader | да |  |
| terminal_buildings_pack_11 | airport_facade_wetness.gdshader | да |  |
| terminal_buildings_pack_11 | architectural_concrete_facade.gdshader | да |  |
| terminal_buildings_pack_11 | hangar_roller_door_metal.gdshader | да |  |
| terminal_buildings_pack_11 | interior_ceiling_panel_lights.gdshader | да |  |
| terminal_buildings_pack_11 | metal_terminal_cladding.gdshader | да |  |
| terminal_buildings_pack_11 | terminal_floor_polished_stone.gdshader | да |  |
| terminal_buildings_pack_11 | terminal_glass_facade.gdshader | да |  |
| terminal_buildings_pack_11 | terminal_window_emission.gdshader | да |  |
| ultra_both_shader_pack_02 | aircraft_navigation_lights.gdshader | да |  |
| ultra_both_shader_pack_02 | cinematic_tonemap.gdshader | да |  |
| ultra_both_shader_pack_02 | engine_exhaust_flame.gdshader | да |  |
| ultra_both_shader_pack_02 | engine_heat_haze.gdshader | да |  |
| ultra_both_shader_pack_02 | rain_windshield.gdshader | да |  |
| ultra_both_shader_pack_02 | runway_lights_emissive.gdshader | нет | SHADER ERROR: 'hint_depth_texture' is not supported in 'canvas_item' shaders. |
| ultra_both_shader_pack_02 | screen_height_fog.gdshader | да |  |
| ultra_materials_pack_03 | aircraft_livery_clearcoat.gdshader | да |  |
| ultra_materials_pack_03 | aircraft_tire_rubber.gdshader | да |  |
| ultra_materials_pack_03 | airport_asphalt_pbr.gdshader | да |  |
| ultra_materials_pack_03 | airport_concrete_wear.gdshader | да |  |
| ultra_materials_pack_03 | airport_emissive_panels.gdshader | да |  |
| ultra_materials_pack_03 | hangar_brushed_metal.gdshader | да |  |
| ultra_materials_pack_03 | runway_marking_reflective.gdshader | да |  |
| ultra_materials_pack_03 | terminal_architectural_glass.gdshader | да |  |
| ultra_research_pack_04 | airport_beacon_lens.gdshader | да |  |
| ultra_research_pack_04 | airport_water_fresnel.gdshader | нет | SHADER ERROR: Unknown identifier in expression: 'INV_PROJECTION_MATRIX'. |
| ultra_research_pack_04 | depth_contact_ao.gdshader | нет | SHADER ERROR: Unknown identifier in expression: 'INV_PROJECTION_MATRIX'. |
| ultra_research_pack_04 | screen_space_reflections.gdshader | да |  |
| ultra_research_pack_04 | wet_surface_puddles.gdshader | да |  |
| ultra_research_pack_04 | windshield_water_drops.gdshader | да |  |
