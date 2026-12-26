# Airport layout data — OpenStreetMap attribution

The airport surface-layout data in `godot/airport_osm_layout.gd` is derived from
OpenStreetMap and Overpass API extracts.

Copyright and attribution: **© OpenStreetMap contributors**.
License: **Open Database License (ODbL) 1.0**.
The OSM-derived database remains under ODbL 1.0 and is kept separate from
OurAirports runway data and original game code.

Source: https://www.openstreetmap.org/copyright
Overpass API: https://overpass-api.de/api/interpreter
Source snapshot provenance:
- ACY / KACY: retrieved 2026-10-16, OSM base 2026-10-17T01:46:26Z
- MHT / KMHT: retrieved 2026-10-17, OSM base 2026-10-17T20:44:11Z
- BOS / KBOS: retrieved 2026-10-21, OSM base 2026-10-22T01:27:20Z
- PGD / KPGD: retrieved 2026-10-21, OSM base 2026-10-22T02:12:13Z
- PHL / KPHL: retrieved 2026-10-21, OSM base 2026-10-22T01:42:36Z

The data is an offline visual reference and is not an authoritative navigation
source. All runway-performance and flight-model parameters remain outside this
OSM dataset.

## Offline packaging

The airport catalogue, runway geometry, and the five detailed OSM surface layouts
are shipped as local Godot project resources. These bundled airport records do
not require a network request during flight or airport loading. Online map tiles
and optional terrain imagery are separate presentation layers; previously
cached map tiles remain available when the device is offline.

The bundled OSM layout is a visual reference only and must not be used as an
authoritative source for navigation or flight procedures.
