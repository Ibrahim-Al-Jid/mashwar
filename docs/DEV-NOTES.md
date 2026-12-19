# Dev notes

Things that cost a round of frames or a wasted run, recorded where the next person will look
before rebuilding them.

## Traps in the camera and render tools

- The seam tools placed the camera at a mouth built as `Vector3(edge, y, slot)` for every street
  side, which swaps x and z for a street that runs along z, so the camera framed the frontage
  instead of the seam. Two rounds of frames went to this. A street side of 2 or 3 needs
  `Vector3(slot, y, edge)`; the correction is in `scripts/dev/hairline.gd`.
- Two renders of the same world inside one process are identical even when a static tone changed
  between them: the piece cache is keyed by the block, not by the palette. A measurement that
  compares two builds must run them in two processes, as `scripts/dev/hairline.gd` does.
- A glb written by `scripts/dev/build_vehicles.gd` is not the glb a scene loads until Godot
  reimports it, and a headless `--script` run does not reimport. Frames taken straight after a
  build show the previous model, silently and with no error, which is how three vehicle passes
  were photographed from a stale import. Run `--headless --path . --import` after the build and
  before the shot, or the frame is evidence of nothing. `vehicle_model_bounds_test` reads the
  imported resource too, so it also passes on the old model until the reimport.

## Known placeholders, and what replaces each

Two box markers are still standing in the world from phase 1. Neither is a defect and neither belongs to phase 3; they are recorded here so the phase that builds the real thing replaces them instead of rediscovering them.

- The green block, `GARAGE_COLOUR` (0.24, 0.55, 0.28) in `scripts/world/city_view.gd`, a 26 by 5 by 29 m solid box on the garage rect: it is the player's start marker. The garage's own building and signage replace it.
- The red slab, `STATION_COLOUR` (0.72, 0.18, 0.16) in the same file, a 0.5 m thick panel at 7 m over the station plaza: it is the station's canopy placeholder, drawn so a moving vehicle can find the station. The real canopy replaces it.

## Traps in the running scene that a bare-object test cannot see

- The player's collision capsule is a body in the world even when he is in the driver's seat. It
  stood on the vehicle's own origin, so the vehicle's first three contacts every frame were with
  its own driver: speed climbed, position never changed, and steering still turned the nose. From
  the seat that reads as "the throttle does nothing, turning works", and every vehicle test in the
  suite passed because they call `Vehicle.set_input` on a bare vehicle. `Walker._apply_mode()`
  switches the shape off while he is in the vehicle, and `tests/vehicle_moves_test.gd` drives the
  real scene through the on-screen pad so the path a finger takes is the path that is tested.
- A pad with one pedal for stopping cannot reverse if the brake is checked before the throttle:
  a vehicle nosed into a wall has no way back. Holding the brake at a standstill reverses; above
  that it brakes.
- The map page is built from a city, not from the player. `MapScreen.open` draws what it is given,
  so the caller has to hand it his position, his heading and the marker he is driving to, or the
  page is a correct map of a city with nobody in it.
