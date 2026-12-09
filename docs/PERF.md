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
| Draw calls | 65 | 220 |
| Triangles | 485,604 | 800,000 |
| Triangles in the metro layer | 15,204 | 160,000 |

The ring holds under a third of its draw call budget and three fifths of its triangle budget, which
is what leaves room for traffic, pedestrians and the vehicle. The triangle count sits inside the
dressing ceiling of 700,000 and within the 15 per cent band over the 478,000 baseline that
`tests/budget_test.gd` asserts.

## Per district

`tests/budget_test.gd`, one line per district: chunks built, the heaviest chunk's triangles, and
the metro layer's own triangles.

| District | Chunks | Heaviest chunk | Metro layer |
|---|---|---|---|
| Ain Shams | 119 | 24,060 | 3,168 |
| Nasr City | 117 | 51,216 | 8,244 |
| Heliopolis | 162 | 23,616 | 6,396 |
| Matariya | 126 | 24,840 | 756 |
| Shubra | 109 | 49,260 | 5,868 |
| Downtown | 90 | 63,684 | 15,204 |
| El Marg | 159 | 21,156 | 2,760 |

882 chunks across the seven districts, none over its chunk budget. These are the figures
`tests/budget_test.gd` printed on this machine at `0d7fd45`, the merge of main `98de064` into
`phase3/map-screen`. The table that stood here before was taken on an earlier build and had drifted
from it: it read 5,556 triangles for El Marg against 21,156 now, and 33,312 for Downtown against
63,684, because the dressing and the metro layer have landed since.

Downtown and Shubra are the heaviest because they are the tallest and the densest; neither is over
its chunk budget.

## Streaming

`tests/chunk_test.gd` walks a district in sixteen stops and asserts the ring is complete at every
one, that nothing is left built beyond the outer ring, that no frame builds more than one chunk,
and that the slowest chunk's median rebuild stays inside its ceiling. On this machine, at
`0d7fd45`, Ain Shams measures a median of **2.6 ms** for its slowest chunk and Nasr City 8.1 ms.
The test prints those for the record and does not assert them as absolutes: an absolute rebuild
time on an unknown machine measures the machine, so the guard is the rebuild against a same-run
calibration, which is why the file carries a calibration and a ratio beside each district.

## What the dressing costs

The facade and furniture rules were measured against the same ring before and after they landed:

| Measure | Before dressing | After dressing |
|---|---|---|
| Draw calls | 22 | 65 |
| Triangles | 42,888 | 485,604 |

The triangles are the detail layer: shopfronts, window grids, balconies, air-conditioning units,
roof clutter and street furniture, all in the chunk's second MultiMesh so the whole of it costs
one more draw call per chunk.

## Not measured yet

Frame time on the reference device at four viewpoints and four times of day. PLAN section 12 asks
for `scripts/dev/perf_probe.gd` to record draw calls, primitives and frame time into this file, and
that probe does not exist yet. Until it does, the numbers above are geometry and build-time
measurements, not a frame rate claim, and no frame rate should be quoted from them.
