# Airport ground-service GLB assets

This folder contains 12 low-poly GLB models from the Polyfork Airport kit. All 12 model IDs are referenced by `godot/world.gd`: they appear in airport apron scenery or in the aircraft ground-service scene. The manual aircraft inspection menu also lets the player connect or disconnect the ground-power unit.

## Models used

- Airstairs Truck — passenger stairs vehicle.
- Aviation Fuel Tanker Truck — aircraft refuelling.
- Baggage Tug — baggage towing vehicle.
- Belt Loader — baggage loading.
- Catering Truck — aircraft catering.
- Pushback Tug — aircraft pushback.
- Towbarless Pushback Tug — available airport apron variant.
- Airport Crash Tender — parked at a dedicated fire-response position beside the service lane.
- Ground Power Unit — aircraft ground power.
- Apron Passenger Bus — passenger transport.
- De-Icing Truck — airport service vehicle.
- Follow-Me Car — airfield guidance vehicle.

## Download / restore

The 12 GLB files are committed in this folder. If a checkout is missing any of them, run from the repository root:

    bash godot/tools/download_airport_models.sh

The downloader fetches only GLB mesh files, validates the GLB header and minimum file size, and keeps already-valid files untouched. It does not download JavaScript modules or HD editions.

## Additional lightweight assets reviewed

These are optional additions for apron clutter and terrain material variation. They are **not bundled** in the current build yet; use the low-detail GLB/2K texture variants so the mobile download and memory footprint stay reasonable.

- [Baggage Cart](https://polymolly.dev/model/baggage-cart) — low-poly GLB, 2,500 triangles, free Poly Molly licence (commercial use included, no credit required).
- [Ground Power Unit](https://polymolly.dev/model/ground-power-unit) — low-poly GLB, 2,072 triangles, free Poly Molly licence; named wheel nodes and LODs.
- [Baggage Tug](https://polymolly.dev/model/baggage-tug) — low-poly GLB, 1,698 triangles, free Poly Molly licence.
- [Airport Trolleys](https://1designtool.com/3d/models/airport-terminal-trolleys) — GLB, 880 triangles, free commercial use.
- [Asphalt Floor](https://polyhaven.com/a/asphalt_floor) — CC0 PBR asphalt texture.
- [Worn Asphalt](https://polyhaven.com/a/worn_asphalt) — CC0 PBR weathered asphalt texture.

The existing 12 Polyfork GLB vehicles listed below remain the models currently used by the game. The optional links above are a reviewed shortlist, not a claim that those files have already been imported.

## Licence and credits

The free GLB mesh files are used and redistributed under **CC BY 4.0**. Credit is given to Polyfork. Changes include import into Godot, scene placement, scaling and use as game scenery/ground-service models.

- [Airstairs Truck](https://polyfork.dev/asset/airstairs-truck-de0f4b) by Polyfork, CC BY 4.0.
- [Aviation Fuel Tanker Truck](https://polyfork.dev/asset/aviation-fuel-tanker-truck-37ed29) by Polyfork, CC BY 4.0.
- [Baggage Tug](https://polyfork.dev/asset/baggage-tug-fb69f7) by Polyfork, CC BY 4.0.
- [Belt Loader](https://polyfork.dev/asset/belt-loader-3d84fd) by Polyfork, CC BY 4.0.
- [Catering Truck](https://polyfork.dev/asset/catering-truck-496150) by Polyfork, CC BY 4.0.
- [Pushback Tug](https://polyfork.dev/asset/pushback-tug-8eab46) by Polyfork, CC BY 4.0.
- [Towbarless Pushback Tug](https://polyfork.dev/asset/towbarless-pushback-tug-989602) by Polyfork, CC BY 4.0.
- [Airport Crash Tender](https://polyfork.dev/asset/airport-crash-tender-2422ba) by Polyfork, CC BY 4.0.
- [Ground Power Unit](https://polyfork.dev/asset/ground-power-unit-326361) by Polyfork, CC BY 4.0.
- [Apron Passenger Bus](https://polyfork.dev/asset/apron-passenger-bus-c46aef) by Polyfork, CC BY 4.0.
- [De-Icing Truck](https://polyfork.dev/asset/de-icing-truck-36f09e) by Polyfork, CC BY 4.0.
- [Follow-Me Car](https://polyfork.dev/asset/follow-me-car-b3c6a5) by Polyfork, CC BY 4.0.

Licence terms: https://polyfork.dev/licensing
