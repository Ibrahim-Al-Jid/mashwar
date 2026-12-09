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
