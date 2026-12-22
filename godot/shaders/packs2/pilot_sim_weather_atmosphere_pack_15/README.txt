PILOT SIM — WEATHER & ATMOSPHERE SHADER PACK 15
Godot 4.x / Ultra target / PC + Android

Files:
- storm_cloud_dome.gdshader
- lightning_flash_emission.gdshader
- rain_streaks_surface.gdshader
- windshield_fog_condensation.gdshader
- low_visibility_ground_fog.gdshader
- snow_accumulation_surface.gdshader
- wet_airport_surface_weather.gdshader
- atmospheric_haze_distance.gdshader

Integration notes:
1. Assign each shader to a ShaderMaterial on the matching mesh/surface.
2. Provide seamless noise, normal, and mask textures where uniforms request them.
3. Lightning requires an authored lightning mask and an external controller to animate flash_strength.
4. Ground fog and cloud dome are visual layers; they do not simulate fluid or volumetric weather physics.
5. atmospheric_haze_distance is a fullscreen pass. Use a fullscreen quad and verify depth conventions for the active Godot renderer; it is a lightweight depth approximation, not volumetric scattering.
6. Snow accumulation is a material effect. For believable snow piles, use geometry/decals as well.
7. Rain streaks and condensation need suitable UVs and texture maps.

Performance:
- PC: use higher texture resolution and larger fog/cloud layers.
- Android: lower texture resolution, reduce fog layers, disable costly fullscreen passes on low-end devices.
- These files are authored for Godot 4 shader language but have not been compiled or tested inside your project. Validate each shader in your exact Godot version and renderer.
