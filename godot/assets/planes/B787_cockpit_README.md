# Boeing 787 cockpit integration

## Runtime model
- Cockpit scene: `B787_cockpit.glb`.
- Exterior model: `B787_nologo.glb`.
- The B787 retains its own cockpit implementation; it does not use the A320neo cockpit.

## Connected displays
Six LCD surfaces from the original model are bound to live simulator viewports:
- `Object_2785`: captain PFD.
- `Object_2774`: captain navigation display.
- `Object_2777`: first-officer navigation display.
- `Object_2788`: first-officer PFD.
- `Object_2762`: engine/thrust status.
- `Object_2729`: aircraft systems status.

The source model's horizontal UV direction is already correct. The screen viewport texture is flipped vertically only; the cockpit meshes and their positions are not rotated.

## Boeing display units
The B787 PFD and MCP display simulator values in Boeing-style units:
- Indicated airspeed and selected speed: knots.
- Altitude and selected altitude: feet.
- Vertical speed: feet per minute.
- Heading: degrees.

The selected heading/speed values are passed through the read-only `sim_state()` snapshot. When no heading target is selected, the PFD falls back to current aircraft heading. The PFD shows the selected heading only while HDG mode is active; in NAV mode it shows current heading. The FMA does not invent a V/S hold mode when the simulator has no such mode.

## Engine display and simulation limits
The engine display shows values that are actually available from the current simulator state: each engine's thrust-availability factor, the thrust-lever command, total fuel, flap state, gear state and available caution/warning messages. It does not invent N1, N2, EGT, oil-pressure or fuel-flow readings because those sensors are not currently modelled as independent simulator values.

The cockpit is an interactive visual integration, not a complete Boeing 787 systems simulation. Hydraulic, electrical, pressurisation, air-conditioning and editable FMC functions remain simplified or unavailable where the simulator does not provide corresponding state.

## Camera
Cockpit camera offsets are stored per aircraft identifier. The in-game camera adjustment panel can be used to align the B787 view without changing the A320neo camera setup.

## Automated checks
The validation workflow imports and parses the Godot project, checks A320/A321 sharing, verifies the six B787 LCD meshes and checks the Boeing unit/display bindings. The smoke tests validate model resources and source bindings; they do not replace a visual test on an Android device. The A320 smoke test reads the display resolution from `cockpit.gd`, where the GLB viewport bindings are defined.


## Aircraft-specific cockpit colours
The shared Boeing-style cockpit scene now uses separate colour palettes by selected aircraft: B737-800, B767-300ER, B787-9, B777-300ER, B747-8, CRJ-200, E190, E175, SSJ100 and Tu-204. The shared Airbus A320neo cockpit scene also receives aircraft-specific finishes for A320, A321, A220, A330, A350, A380, Beluga and MC-21. Palettes recolour material albedo while retaining original textures, geometry, controls and live LCD surfaces. The former blanket half-brightness treatment that made the B787 cabin look uniformly grey has been removed.
