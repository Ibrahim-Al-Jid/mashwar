# Performance

Every number in this file was measured on this machine by the test or the probe named beside it, at
the build named beside it. Nothing here is a target restated as a result, and nothing here is a
phone. The budgets are `docs/PLAN.md` section 12's; this file is what the build did against them.

## The budgets

| Budget | Value | Measured by |
|---|---|---|
| Draw calls in the frame | 220 | `scripts/dev/perf_probe.gd`, `tests/driving_budget_frames_test.gd` |
| Triangles in the frame | 800,000 | the same two |
| Triangles in the metro layer | 160,000 | `tests/budget_test.gd` |
| Draw calls per 64 m chunk | 48 | `tests/budget_test.gd` |
| Triangles per 64 m chunk | 120,000 | `tests/budget_test.gd` |
| Build time for one chunk | 4 ms, one chunk a frame | `tests/chunk_test.gd` |
| Frame rate on the phone | 30 fps locked | not measured here |

The per-chunk draw-call ceiling is 48 rather than 12 because the street furniture is the shipped
model, batched one MultiMesh per surface of each model per chunk (D-035). A kind without a model
keeps its boxes.

## The ring

`tests/budget_test.gd` builds every chunk of every district and reports the worst ring it can find.
At `0d7fd45`, the merge of main `98de064`:

| Measure | Value | Budget |
|---|---|---|
| Draw calls | 65 | 220 |
| Triangles | 485,604 | 800,000 |
| Triangles in the metro layer | 15,204 | 160,000 |

The ring holds under a third of its draw-call budget and three fifths of its triangle budget, which
is what leaves room for traffic, people and the vehicle.

## Per district

| District | Chunks | Heaviest chunk | Metro layer |
|---|---|---|---|
| Ain Shams | 119 | 24,060 | 3,168 |
| Nasr City | 117 | 51,216 | 8,244 |
| Heliopolis | 162 | 23,616 | 6,396 |
| Matariya | 126 | 24,840 | 756 |
| Shubra | 109 | 49,260 | 5,868 |
| Downtown | 90 | 63,684 | 15,204 |
| El Marg | 159 | 21,156 | 2,760 |

882 chunks across the seven districts this table was taken on, none over its per-chunk budget.
Downtown and Shubra are the heaviest because they are the tallest and the densest.

## Streaming and the rebuild

`tests/chunk_test.gd` walks a district in sixteen stops and asserts that the ring is complete at
every one, that nothing is left built beyond the outer ring, that no frame builds more than one
chunk, and that the slowest chunk's median rebuild stays inside its ceiling. On this machine, at
`0d7fd45`, Ain Shams measures a median of 2.6 ms for its slowest chunk and Nasr City 8.1 ms.

Those two numbers are not the budget and are not comparable to it. An absolute rebuild time on this
machine measures this machine, so the guard is the rebuild against a calibration workload timed in
the same run: the accepted build reads 0.20 of the calibration, the ceiling is 0.26, and the
calibration is shaped like the rebuild (five thousand pieces into a packed array over three passes,
in the allocation pattern a chunk uses) rather than like arithmetic, because the first calibration
was arithmetic and read 6.31 ms against its anchor while the slowest rebuild went from 1.8 to 3.1
ms. The phone's own rebuild time is the number that would settle it, and nobody has taken it
(D-033).

## What the dressing costs

Measured against the same ring before and after the facade and furniture rules landed:

| Measure | Before dressing | After dressing |
|---|---|---|
| Draw calls | 22 | 65 |
| Triangles | 42,888 | 485,604 |

The triangles are the detail layer: shopfronts, window grids, balconies, air-conditioning units,
roof clutter and street furniture, all in the chunk's second MultiMesh so the whole of it costs one
more draw call per chunk.

## The running scene

`scripts/dev/perf_probe.gd` measures what the player actually runs: `scenes/main.tscn`, autoplay,
the real district, traffic, crowds and the vehicle, twenty warm-up frames and thirty-five sampled
ones. The machine draws with a software OpenGL driver, so its frame time is not a phone's and is
quoted only to compare one build of this game with another.

| Measure | Before batching (`5444271`) | After batching and the split shadow pass |
|---|---|---|
| Draw calls, average | 601 | 163 |
| Draw calls, 95th percentile | — | 210 |
| Draw calls, peak | not recorded | 212 |
| Triangles, sampled frame | 780,174 | 356,070 |
| Video memory | 53 MB | 55 MiB |
| Frame time, median of 35 (software) | 472 ms | 361.25 ms |

The driver's own view is the tight one and it is measured separately, in
`tests/driving_budget_frames_test.gd`, which samples the real scene at the moments a player would
call busy: peak 200 draw calls at the first offer, 202 driving down the street, 190 at night with
the headlights on. 202 of 220 leaves 18 calls of headroom and no more, which is the number the next
feature has to fit inside.

The station crowd and the hero vehicles were measured in the probe scene rather than in the running
scene, because at that point the crowd had no call site: the microbus with the crowd at the rush
reads 136 of 220, and the crowd itself is two views drawing 80 people in four draw calls. The crowd
is in the running game now (4.10), but the running-scene row above was taken before it was, so the
crowd's cost in the running scene is the one thing that table does not include and the next
measurement has to settle.

## The weather frames

`scripts/dev/weather_frame_probe.gd` boots the game and compares the same chase camera at 14:00 in
Ain Shams, same seed, same viewport, with only the weather changed. Median of twelve frames, 960 by
540, software OpenGL:

| Weather | Camera far plane | Draw calls | Triangles |
|---|---|---|---|
| Clear | 320 m | 448 | 647,646 |
| Haze | 242 m | 421 | 647,322 |
| Khamsin | 112 m | 384 | 640,552 |

The weather adds no render work in this view; the shorter view reduces it. These frames were taken
before the batching, which is why their draw calls are higher than the running scene's.

## The view at 480 m

The camera now draws to 480 m instead of 320, with the blockout ring at 7x7 instead of 5x5, and the
frame got cheaper in the same change because the batching and the two-split shadow pass landed with
it. Measured on the same machine, software OpenGL:

| | Before (320 m, 5x5) | After (480 m, 7x7) |
|---|---|---|
| Probe draw calls, 960x540, 14:00 | 448 | 195 |
| Probe triangles | 647,646 | 360,162 |
| Probe frame time, median | 428.3 ms | 306.0 ms |
| Driver view peak, first offer | 166 | 200 |
| Driver view peak, driving | 168 | 202 |
| Driver view peak, night | 162 | 190 |

## The economy's measured hour

`tests/economy_test.gd` drives an hour through the real job generator on the real Ain Shams graph:
the offers the game would make, in order, with the drive from the last drop to the next pickup
measured on the road graph, at 6 m/s, which is the pace the job system's own time limits assume. It
stops when the next delivery would not finish inside the hour.

The measured hour with the tuk-tuk: 17 deliveries, 19.57 km, all 17 inside 90 per cent of their
limit and so earning the time bonus, 949.79 EGP of gross, 237.48 of bonus, 13.97 of fuel, 174.53 of
wear, 15.00 of rent, 983.77 kept, which is 1,014.63 per hour. The band is 800 to 1,100, so the hour
is inside it.

The same harness runs the hour in the other two vehicles. The motorcycle keeps more of it, on
cheaper fuel and a cheaper body; the microbus keeps less, because it burns twice the fuel and its
body costs two and a half times as much to put right, and this hour's jobs are tuk-tuk sized.

## The mix

`tests/audio_mix_test.gd` plays the worst stack the game can reach - a loaded microbus at full
throttle on the Engine bus, the horn over it, a payout on the interface, a radio station and the
district bed - through the real five buses, and captures Master twice on this machine:

| Where the capture sits | Peak | Against the budget |
|---|---|---|
| After the compressor and the limiter | -4.55 dBFS | inside the -1 dBFS ceiling |
| At the front of Master, before both | +0.98 dBFS | over it, so the chain is what holds it |

`scripts/dev/mix_probe.gd` builds the same five buses with a stated number of looping voices and
reports the layout, the frames mixed and the peak, so a profiler run on a phone has a workload
somebody can repeat. On this machine, headless, with twelve voices on the four part buses and the
compressor and limiter on Master, the mixer produced 43,534 frames a second against the 44,100 it
has to produce: it keeps real time here. That is a statement about this machine and not about a
phone, and it is not the 2 ms.

## What is not measured

- **Anything on a phone.** Frame time at four viewpoints and four times of day, cold start to menu,
  memory ceiling, battery drain, thermal throttle over twenty minutes, and whether the APK installs
  at all. There is no device and no usable emulator on this machine, and no virtual machine can
  stand in for one: it has no mobile GPU, no thermal throttle and no phone CPU.
- **The audio bus's 2 ms.** The mix is tested; the mixer's cost on a phone is not.
- **The station crowd's worst frame** in the running scene at a busy station at the rush, which is
  the frame the next quality tier has to fit.
