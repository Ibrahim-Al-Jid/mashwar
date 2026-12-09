# Phase 3 gate

The gate as PLAN's phase 3 states it, item by item, with the check that proves each one and the
state it is in today. A phase is not closed until every row reads met; a row that reads partly met
names what is missing rather than what would be nice.

| Gate item | Proving check | State | Evidence |
|---|---|---|---|
| Per-chunk and per-frame budgets in PLAN 12 measured and recorded | `tests/budget_test.gd`, `tests/chunk_test.gd`, `docs/PERF.md` | met | 31 of 220 draw calls, 281,844 of 800,000 triangles in the worst ring; slowest chunk median 1.8 ms against a 4.0 ms budget; seven districts, none over its chunk budget |
| Every street-facing building passes the facade rules in PLAN 10.5 | `tests/quality_test.gd` | met | 6,597 street-facing elevations across all seven districts; the shortest carries seven of the listed features against a bar of four; none falls short; returns between two frontages carry a base line (386 of 386) and true flanks carry none, `tests/return_test.gd` |
| Every street-facing building passes the furniture rule | `tests/furniture_test.gd` | met | 413 streets dressed, 1,396 pieces, 826 lit, 0 standing in a carriageway, 189 streets too narrow for a lamp post and given none |
| Shop names render shaped Arabic, 40 visible maximum | `tests/signs_test.gd` | met, with the cap restated | Arabic joins and shapes with the Cairo font, and every board carries both scripts. The pool is `ShopSigns.MAX_VISIBLE` = 40 labels and it doubles as the cap: the pool holds exactly `min(40, boards in range)`, nearest first. Measured, the demand never reaches the cap in the districts tested: the busiest corner in Ain Shams has 23 boards inside the 55 m range and shows all 23, Nasr City peaks at 6. So 40 is a pool size that does not bind yet, not a number of signs a frame has been shown to carry, and the test asserts the render path shows exactly the names it counts, with no name left on a label outside the pool |
| Shop hours are data | `tests/shop_hours_test.gd` | met | shop hours read from `data/time/shop_hours.json` and drive the lit shopfronts |
| The map screen lists all 89 stations in line order | `tests/map_test.gd` | met | 89 stations on three lines, 35 / 20 / 34, each line in its own file's order, starting at New El Marg |
| Every station sits in the right district | `tests/station_positions_test.gd` | partly met | true for the 40 placed stations; the remaining 49 have no ground yet |
| The metro alignment and the road graph agree at every station entrance | `tests/metro_test.gd`, `tests/station_test.gd` | partly met | holds for the stations that are placed; the same 49 are unbuilt |
| Trains run on all three lines at the published counts | `tests/metro_driver_test.gd` | partly met | Line 1 runs its published count: 100 sets at frame 0, 88 moving, none at 2 AM because the city clock drives them. Lines 2 and 3 wait on their districts |
| The slowest chunk rebuilds in 3 ms on the phone the game ships to | a device measurement on that phone, recorded in `docs/PERF.md` | not measured | this is a device number and the virtual machine cannot stand in for it: the reading here is Nasr City's slowest chunk at 2.8 to 3.1 ms, inside the same-run ratio the suite asserts, and that is not the measurement this row asks for. No release tag is cut until it exists |
| Every district driven end to end at top speed with the frame budget held and no holes | `tests/chunk_test.gd`, `tests/drive_test.gd` | partly met | the ring is asserted complete with nothing left beyond it at 16 stops in two districts, and the drive test drives the vehicle, but no test yet drives all seven districts end to end at top speed in one run |

## What the partly met rows need

One piece of work closes the four partly met rows that are about ground: the districts around the metro, one
profile per station district, generated from data and streamed like the rest of the city. Line 1's
35 districts come first, in the order the line reaches them, and then lane B's generator places the
stations into ground that exists. The end to end drive is a test to write once those districts are
there, since it should drive all seven of the authored districts and the new station districts in
one pass.

The release that carries this phase is tagged when every row reads met, not before.

## How a step fails

Every step runs under a wall-clock limit, and a step fails the run when it exits non-zero, when it
prints no summary line, or when it exceeds its limit. The middle rule is not pedantry: a test that
errors inside `_initialize` never reaches `quit()`, so Godot keeps a SceneTree with an empty loop
turning and prints its header and nothing else. That looks like a hang, costs minutes of CPU, and
has already been mistaken for one. `scripts/check_suite.sh` runs the whole suite in four batches on
that rule, and a lane pushes only when `check_assets.sh` and all four batches are green on the exact
tree it is pushing.
