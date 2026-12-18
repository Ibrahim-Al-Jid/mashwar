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

## The running scene, measured

The ring numbers above are geometry. `scripts/dev/perf_probe.gd` measures the thing the player
actually runs: `scenes/main.tscn`, autoplay, the real district, traffic, crowds and the vehicle,
twenty warm-up frames and thirty-five sampled ones, with the same scene again with the sun's
shadow off and once more with every script stopped.

At `5444271` on the build machine (a container with a software OpenGL driver, so the frame times
are not a phone and are quoted only to compare one build of this game with another):

| Measure | Value |
|---|---|
| Draw calls | 601 |
| Objects in frame | 953 |
| Triangles | 780,174 |
| Video memory | 53 MB |
| Mesh instances in the scene | 685 |
| Distinct materials | 84 |
| Frame time, median of 35 | 472 ms |
| With the sun's shadow off | 454 draw calls, 693,823 triangles |
| With every script stopped | 823 draw calls, 851,863 triangles |

The draw call budget in PLAN section 12 is 220 for the frame, so the running scene is 2.7 times
its budget and this is the number the performance pass has to bring down. It is not the ring:
the same probe over one district with the vehicle in it, `scripts/dev/draw_call_probe.gd` at the
same commit, reads 128 draw calls and 324,628 triangles, so the excess is in what the running
scene adds on top of the chunks - the traffic, the pedestrians, the walker, the station crowds
and the per-instance props - and that is where the batching has to happen.

Frame time here says nothing about the phone. The software driver on this machine draws the same
frame in 472 ms that a phone GPU draws in single-digit milliseconds, so no frame rate is claimed
from these figures; the draw call and triangle counts are what a phone's cost scales with.


### Matched weather frame

`weather_frame_probe.gd` boots the game and compares the same chase camera at 14:00 in Ain Shams,
with the same seed and viewport, with only the in-game weather overrides changed. Median of 12
frames in the Compatibility renderer at 960×540, on software OpenGL:

| Weather | Camera far plane | Draw calls | Triangles | Frame time |
|---|---:|---:|---:|---:|
| Clear | 320 m | 448 | 647,646 | 428.3 ms |
| Haze | 242 m | 421 | 647,322 | 418.9 ms |
| Khamsin | 112 m | 384 | 640,552 | 406.4 ms |

These measurements show the weather effect adds no render work in this view; the shorter view
reduces it. The software times cannot establish the quality-tier cost or frame rate on a phone.
All three views are above the 220-draw-call budget. This is not the moving autoplay baseline.
The revised traffic meshes add 3,240 triangles to this view without adding a draw call.

### Static batching and shadow pass

The original real-scene autoplay probe (`MASHWAR_AUTOPLAY=1 MASHWAR_PERF_SHORT=1`, Godot 4.7.2,
Compatibility / llvmpipe, 1280×720, fresh save data, 20 warm-up frames and 35 measured frames)
now reads **163 average, 210 p95, 212 peak draw calls**, compared to the old recorded average
of 601. The sampled frame also averages 356,070 triangles and reports 55 MiB video memory.
Median software-rendered frame time is 361.25 ms (about 2.8 frames per second on this renderer)
and scene instantiate through `_ready` is 487.8 ms, not process launch time. Reported engine heap
is 110.1 MiB, not total operating-system RSS. These are not Android claims.

The main change keeps the city fixture geometry and collision, but batches the district's fixed
pieces instead of drawing and shadowing each address marker, door member, bay line and landmark
piece as a separate object. Visible 3D shops and station names remain. The sun still casts the
street's large shadows, with two splits out to 65 m. The building masses, station kit, tall lamps
and market stalls cast shadows; fine trim and many small objects receive them but do not redraw
into the shadow maps.

The autoplay probe automates delivery by moving the vehicle onto job markers; it is useful for
continuity with the old benchmark, not a driving demonstration. In the real driver's view,
`driving_budget_frames_test` kept every sampled frame under 220: peak 166 at the first offer, 168
while holding the touch throttle and moving down the street, and 162 at night with headlights.
This is the default Ain Shams scene at those sampled moments. It does not guarantee that every
viewpoint, district, density or Android hardware configuration holds those numbers.


### A longer view, at a lower cost

The camera now draws to 480 m instead of 320 m, and the blockout ring streams out to 7x7 chunks
instead of 5x5 so there is city to see at that distance rather than sky past the ring. The fog
starts at 45 per cent of the view and saturates at 98 per cent, and its colour is the sky's own
horizon colour, so the far plane is never a visible edge. Weather still scales the view: haze
draws 363 m and khamsin 168 m, both tinted.

Measured on the same machine, software OpenGL:

| | Before (320 m, 5x5) | After (480 m, 7x7) |
|---|---|---|
| Probe draw calls, 960x540, 14:00 | 448 | 195 |
| Probe triangles | 647,646 | 360,162 |
| Probe frame time, median | 428.3 ms | 306.0 ms |
| Driver view peak, first offer | 166 | 200 |
| Driver view peak, driving | 168 | 202 |
| Driver view peak, night | 162 | 190 |

The view grew by half and the frame got cheaper, because the batching and the two-split shadow
pass landed in the same change. The driver view is the tight one: 202 of the 220 draw call
budget, so there are 18 calls of headroom left and no more. Nothing here is an Android
measurement.
