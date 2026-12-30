# City 3D model library

## Sources and license

The GLB models in `city_library_pack.json` and `city_library_pack_urban.json` are from **Low Poly City Kit** by kayquer:

- Source repository: https://github.com/kayquer/kit-cidade-lowpoly
- Source license file: https://github.com/kayquer/kit-cidade-lowpoly/blob/main/LICENSE
- License: **CC0 1.0 Universal**. The source repository includes the CC0 legal code; the models may be reused, modified, and redistributed, including in commercial projects.

The game keeps the original source name and URL in each bundle. No third-party logos or real brand marks are added by these models.

## Bundled models

There are 185 GLB models in five bundles:

- `city_library_pack.json`: 57 models.
- `city_library_pack_urban.json`: 32 additional models.
- `city_library_pack_services.json`: 32 additional public service, construction, utilities, park, industrial and residential models.
- `city_library_pack_environment.json`: 32 additional road, terrain, recreation, public utility, residential and civic models.
- `city_library_pack_waterways.json`: 32 additional water management, waterfront, street, commercial, leisure, recycling and residential models.

Coverage includes modular roads and intersections, sidewalk and pavement tiles, rural roads, bridges, rail crossings and tracks, terrain and water edges, commercial and residential buildings, industrial buildings, civic facilities, utilities, park furniture, vegetation, waterfront props, taxis, buses, ambulances, service trucks, and transit terminals.

## Runtime loading

`city.gd` reads all five bundles from `res://assets/`. Each model is decoded from its embedded base64 GLB data through Godot's `GLTFDocument` only when first requested. Imported Node3D templates are cached for the current city session; placed instances reuse their mesh resources.

The model set is modular. Not every bundled model is placed in the city yet; unused models remain available for future districts and infrastructure. The Android build is not part of routine validation until explicitly requested.

## Scale and validation notes

The source kit is stylized low-poly content. It is used as modular supplemental city dressing, not as a replacement for the more detailed procedural airport/city assets already in the project. Visual scale and placement still require in-game review on device.
