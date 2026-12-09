# Performance

Every number here is measured on this machine by a test that runs in the gate, or it says so
plainly and names what is missing. Nothing here is a target restated as a result.

## The budgets

From PLAN section 12, per loaded ring and per chunk:

| Budget | Value |
|---|---|
| Draw calls in the frame | 220 |
| Triangles in the frame | 800,000 |
| Triangles in the metro layer | 160,000 |
| Build time for one chunk | 4.0 ms |
| Chunks built per frame | 1 |

## The ring, worst case

Measured by `tests/budget_test.gd` over all seven districts, on the worst ring it can find:

| Measure | Value | Budget |
|---|---|---|
| Draw calls | 31 | 220 |
| Triangles | 281,844 | 800,000 |
| Triangles in the metro layer | 11,520 | 160,000 |

The ring holds a fifth of its draw call budget and a third of its triangle budget, which is what
leaves room for traffic, pedestrians and the vehicle.

## Per district

`tests/budget_test.gd`, one line per district: chunks built, the heaviest chunk's triangles, and
the metro layer's own triangles.

| District | Chunks | Heaviest chunk | Metro layer |
|---|---|---|---|
| Ain Shams | 119 | 10,848 | 3,072 |
| Nasr City | 117 | 17,208 | 7,728 |
| Heliopolis | 162 | 7,104 | 6,108 |
| Matariya | 126 | 10,392 | 708 |
| Shubra | 109 | 31,368 | 5,400 |
| Downtown | 90 | 33,312 | 11,520 |
| El Marg | 159 | 5,556 | 2,664 |

Downtown and Shubra are the heaviest because they are the tallest and the densest; neither is over
its chunk budget.

## Streaming

`tests/chunk_test.gd` walks a district in sixteen stops and asserts the ring is complete at every
one, that nothing is left built beyond the outer ring, that no frame builds more than one chunk,
and that the slowest chunk's median rebuild stays inside 4.0 ms. Ain Shams measures a median of
**1.8 ms** for its slowest chunk.

## What the dressing costs

The facade and furniture rules were measured against the same ring before and after they landed:

| Measure | Before dressing | After dressing |
|---|---|---|
| Draw calls | 22 | 31 |
| Triangles | 42,888 | 281,844 |

The triangles are the detail layer: shopfronts, window grids, balconies, air-conditioning units,
roof clutter and street furniture, all in the chunk's second MultiMesh so the whole of it costs
one more draw call per chunk.

## Not measured yet

Frame time on the reference device at four viewpoints and four times of day. PLAN section 12 asks
for `scripts/dev/perf_probe.gd` to record draw calls, primitives and frame time into this file, and
that probe does not exist yet. Until it does, the numbers above are geometry and build-time
measurements, not a frame rate claim, and no frame rate should be quoted from them.
