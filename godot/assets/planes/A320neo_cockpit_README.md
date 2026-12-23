# Airbus A320neo cockpit asset

## Source and licence
- Runtime asset: `A320neo_cockpit.glb` (50,576,144 bytes; 438,982 triangles).
- Source project: [radebit/flight-simulator](https://github.com/radebit/flight-simulator), pinned aircraft source revision `fec1ecba767c8fffd145337b27012e89c01e3ade`.
- Underlying aircraft geometry and textures are derived from the FlightGear A320-family project and distributed under **GNU GPL-2.0**.
- Copyright attribution: Josh Davidson, Jonathan Redpath, merspieler, Matthew Maring, Thorsten Herrmann and upstream contributors.
- The upstream licence is included as `A320neo_GPL-2.0.txt`; source notices and corresponding source are retained in `ИИ/flight-simulator-main/flight-simulator-main/`.

## Runtime use
The shared A320 cockpit scene (`A320neo_cockpit.glb`) is explicitly assigned to both the A320 and A321 selections through one central mapping in `cockpit.gd`. A321 has no separate cockpit asset in the runtime path; its exterior `A321_nologo.glb` remains unchanged. The older `A320_cockpit.glb` remains a fallback for other non-787 aircraft.

## Connected physical controls
The following original GLB parts are linked to simulator actions:
- Gear lever, flap lever assembly, parking brake, speedbrake, reverser and alternate gear extension.
- Thrust levers (tap/drag) and both sidesticks (drag).
- FCU: AP1/AP2, A/THR, APPR, speed, heading, altitude and V/S selectors.
- FD1/FD2; captain/FO ND mode and range controls; CSTR, WPT, ILS and VOR/ADF filters.
- QNH selectors and STD controls; PFD, ND and ECAM brightness knobs.
- Beacon, strobe, landing, taxi/nose, navigation/logo, dome, wiper, seatbelt and anti-ice controls.
- Engine fire-agent pushbuttons and fuel crossfeed.
- Master caution/warning, per-engine fire/fault and three-position landing-gear annunciators.

Some paired or simplified functions share a simulator state: AP1/AP2, FD1/FD2, left/right wipers, the anti-ice buttons and captain/FO QNH. Engine fire-agent buttons use the simulator's single extinguisher action.

## Connected displays
Original model display surfaces are bound to live simulator views:
- Captain and first-officer PFDs.
- Captain and first-officer navigation displays.
- Upper and lower ECAM displays.
- Standby instrument with physical barometric increase/decrease/reset buttons, elapsed flight-time clock with a physical start/stop chronograph button, and captain/FO MCDUs.

The lower ECAM includes ENG, FUEL, WHEEL and F/CTL pages, plus status pages for the simplified HYD/ELEC/APU state. Fuel shows total and left/right tank quantities and crossfeed state. The MCDUs show a read-only route/FCU summary; they are not a full editable FMGS.

## Known simulation limits
This cockpit integration does not add a full Airbus systems simulation. APU controls/bleed output, hydraulic pump circuits and pressure, electrical buses/generator loads, cabin pressurisation, air-conditioning, doors, per-tank pumps, independent AP1/AP2 channels, ILS/VOR navaid databases and editable FMGS are not fully modelled. Their ECAM pages explicitly indicate when data is unavailable rather than displaying invented values. N1/N2/EGT gauges are not faked.

## Validation status
The model-node references were checked against the source cockpit manifest. A full Godot import/script-parse validation and an in-game visual/performance test on Android are still required. The source model is high-poly; Android GPU and memory performance must not be assumed.

## Release candidate checklist (2026-12-22)
The current cockpit integration snapshot is being sent to the Android APK build workflow. This is a build request only: it does not mean the cockpit has been visually or interactively tested on a device. Remaining full-system work and device validation are tracked separately.
