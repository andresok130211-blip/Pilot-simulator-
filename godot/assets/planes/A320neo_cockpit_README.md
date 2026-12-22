# Airbus A320neo cockpit asset

- Runtime asset: `A320neo_cockpit.glb` (50,576,144 bytes; 438,982 triangles).
- Source project: [radebit/flight-simulator](https://github.com/radebit/flight-simulator), pinned aircraft source revision `fec1ecba767c8fffd145337b27012e89c01e3ade`.
- Underlying aircraft geometry and textures are derived from the FlightGear A320-family project and are distributed under **GNU GPL-2.0**.
- Copyright attribution: Josh Davidson, Jonathan Redpath, merspieler, Matthew Maring, Thorsten Herrmann and upstream contributors.
- The upstream license is included as `A320neo_GPL-2.0.txt`; source notices and corresponding source are retained in `ИИ/flight-simulator-main/flight-simulator-main/`.
- The cockpit is enabled only for the A320 selection. Other aircraft continue using their existing cockpit models. The existing `A320_cockpit.glb` remains in the project as a fallback.
- This is a high-detail model; Android GPU/memory performance and in-game alignment still require device testing. The six main flight displays are wired to the simulator's existing instrument views; remaining physical switches are not yet individually mapped to simulator actions.
