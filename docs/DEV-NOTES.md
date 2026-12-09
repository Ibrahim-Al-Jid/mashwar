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
