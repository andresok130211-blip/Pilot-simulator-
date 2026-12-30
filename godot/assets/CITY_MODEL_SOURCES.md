# City 3D model library

## Sources and license

The GLB models in `city_library_pack.json` and `city_library_pack_urban.json` are from **Low Poly City Kit** by kayquer:

- Source repository: https://github.com/kayquer/kit-cidade-lowpoly
- Source license file: https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE
- License: **CC0 1.0 Universal**. The source repository includes the CC0 legal code; the models may be reused, modified, and redistributed, including in commercial projects.

The game keeps the original source name and URL in each bundle. No third-party logos or real brand marks are added by these models.

## Bundled models

There are 183 unique GLB models in five bundles:

- `city_library_pack.json`: 57 models.
- `city_library_pack_urban.json`: 32 additional models.
- `city_library_pack_services.json`: 32 additional public service, construction, utilities, park, industrial and residential models.
- `city_library_pack_environment.json`: 32 additional road, terrain, recreation, public utility, residential and civic models.
- `city_library_pack_waterways.json`: 30 additional water management, waterfront, commercial, leisure, recycling and residential models.

Coverage includes modular roads and intersections, sidewalk and pavement tiles, rural roads, bridges, rail crossings and tracks, terrain and water edges, commercial and residential buildings, industrial buildings, civic facilities, utilities, park furniture, vegetation, waterfront props, taxis, buses, ambulances, service trucks, and transit terminals.

Sixteen visible STOP signs protect the eight outer junctions. Zebra crossings and tactile approach pads now also mark all eight outer STOP-controlled junctions, in addition to the four central signalized intersections; smoke tests check the 336 crossing stripes and 336 tactile ribs. Sixteen pedestrian signal heads at the central junctions show red/green walking states with a clearance interval, synchronized against the perpendicular vehicle signal phases. The driving controller now requires at least 0.8 seconds at near-zero speed inside the approach zone before a stop-line crossing; it tracks each approach separately and clears stale state when a car leaves its lane. Six matching speed-limit signs and camera checks define 30 km/h for the inner streets and 50 km/h for the outer avenues. Smoke tests cover valid stops, non-stops, lane filtering, camera limits and sign presence.

The procedural street layer also adds 64 instanced storm-drain grates with 448 grate bars and 16 instanced manhole covers. Drainage details use shared meshes and MultiMesh rather than creating hundreds of separate scene nodes.

## Runtime loading

`city.gd` reads all five bundles from `res://assets/`. Each model is decoded from its embedded base64 GLB data through Godot's `GLTFDocument` only when first requested. Imported Node3D templates are cached for the current city session; placed instances reuse their mesh resources.

The model set is modular. The city generator places 102 unique models from the library; five additional types now occupy central residential, mixed-use and civic blocks instead of leaving nearly all library buildings at the outskirts. The remaining models stay available for future districts and infrastructure. This is a placement inventory, not a claim that all 223 requested categories have been completed. Road, sidewalk, plaza, grass and building surfaces also use shared generated albedo and normal maps, cached once per city session. The Android build is not part of routine validation until explicitly requested.

## Scale and validation notes

The source kit is stylized low-poly content. It is used as modular supplemental city dressing, not as a replacement for the more detailed procedural airport/city assets already in the project. Visual scale and placement still require in-game review on device.


Android preview release authorized by the user on 2026-12-30; package the current Godot 4.3 project for ARMv7 and ARM64.

## Visual improvement pass (2026-12-30)

The three central outer blocks now use six CC0 GLB instances in place of six generic procedural box buildings. Main road, pavement, plaza, ground and facade materials use small cached tileable procedural albedo/normal textures. The updater release pipeline publishes the universal APK using both legacy filenames so older installed updater configurations do not fetch a stale release asset.


Android preview release authorized by the user on 2026-12-30; build current city and updater fixes for ARMv7 and ARM64.
