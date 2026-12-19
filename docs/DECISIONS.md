# Decisions

Every call made while building, newest last, with the reason. This file exists so the
owner can disagree with a decision and see exactly what it costs to change.

## D-001 Engine: Godot 4.7.2 with GDScript

Chosen over Unity and over a hand-rolled native stack. Reasons: no licence seat or account
needed to build, a headless export that works in this build environment, an APK that stays
small, and full source access. GDScript rather than C# because it keeps the APK free of the
.NET runtime and the build free of a second toolchain.

Cost: Godot's mobile 3D performance is below Unity's on the same hardware. The art and
scene budgets in docs/PLAN.md section 12 are set to live inside that.

## D-002 Renderer: GL Compatibility

Runs on the widest set of Android GPUs, and the art direction does not need Forward+.
The mobile renderer stays available as a later quality option if a device class earns it.

## D-003 Vehicle physics: kinematic arcade controller, not rigid-body wheels

A wheel-by-wheel rigid simulation costs more CPU and is harder to tune to a specific feel
per vehicle. A kinematic controller with ten numbers per vehicle is deterministic, cheap,
and lets the motorcycle, tuk-tuk and microbus feel different with data, not code.

## D-004 Offline enforced by the manifest

No INTERNET permission at all. This is stronger than "we do not call the network": the OS
refuses the socket. It also removes any doubt for the player.

## D-005 Art direction: stylized semi-realistic, budgeted for a mid-range phone

Real proportions and real light, stylized in detail level and material set. No cel shading.
Hero vehicles are hand-authored because the player looks at them all session; traffic
vehicles and props stay kit-level.

## D-006 Assets: licensed and CC0 packs only, never extracted from commercial games

Unpacking a shipped game and reusing its files is infringement and breaks store terms, so
the pipeline does not do it. Look and feel are reproduced with licensed assets and our own
geometry. CREDITS.md is the register and the build checks it.

## D-007 One repository, module per sub-phase, no cross-module file edits

Each sub-phase owns its files and talks through a named interface. This is what keeps a
ten phase build from turning into one tangle.

## D-008 The metro is a system, not scenery

Lines 1, 2 and 3 are on the map with every station in order, and the player uses them: a job
can be written as two legs, drive, ride, drive, with the fare deducted from the payout. The
alternative was a decorative station or two. Rejected because a backdrop the job system
ignores teaches the player the map is not real, and because the metro is the one thing in
Cairo that makes a long run solvable without a microbus.

Cost: phase 3 and phase 4 each grow by four sub-phases, and phase 5 grows by a fares
sub-phase.

## D-009 Metro numbers are sourced, and holes are stated as assumptions

Every count, speed and headway in docs/METRO.md carries the page it came from. Where no
source settles a number, the plan says so and states the assumption the game runs on rather
than picking a plausible figure. The worst case is the Line 1 headway, where one source gives
two different values.

Cost: the timetable ships with known uncertainty, and phase 5 has to balance against one of
two Line 1 headways. The timetable is data, so correcting it later is a data change.

## D-010 Stations are built from licensed reference and our own geometry

No photograph of a Cairo station ships in the game. Each station is assembled from a
parametric kit sized by a reference register entry, and every reference photograph is licence
checked before it enters the register. The photographs stay in the repo as evidence, never in
the APK.

Cost: 89 station files and a register to maintain, and the art pass carries two extra
sub-phases.

## D-011 The build and test gate sits at the phase boundary

Sub-phases build and run as they land and the headless suite stays green, but the exported
APK, the install and the play test happen once per phase, and the gate says what it checks.
The earlier rule, an APK at the end of every sub-phase, produced more exports than the work
needed and told the owner less.

Cost: a broken sub-phase can survive to the end of its phase. Accepted because the headless
suite still runs on every sub-phase.

## D-012 One foundation: the seeded city graph

Districts, the metro, jobs, vehicles, traffic and progression all hang off a single seeded
graph of nodes and edges, stored in the save. The alternative, a scene per district with its
own map and its own routing, would drift: the map screen, the traffic and the metro would
each hold a copy of the world that could disagree with the others.

Cost: the graph has to carry every kind of edge (road lanes, pedestrian paths, track
segments) from phase 1, which is more work up front than a road graph alone.

## D-013 Seven districts, unlocked in the order the metro reaches them

El Marg and New El Marg join the six planned districts as one district with two stations, and
the unlock order follows the line: Ain Shams, Matariya, El Marg, Shubra, Downtown, Heliopolis,
Nasr City, at reputation 20, 30, 50, 70, 85 and 100.

Cost: one more district to build and one more set of art to author.

## D-014 The save is versioned JSON written through a temporary file

One file, `user://mashwar_save.json`, written to `.tmp` and renamed over the real file, with
the previous good save kept as `.bak`. A save carries `version`, the game state, the job and
its clock, and the vehicle pose, and a newer version number is the only thing that lets a
migration run. A kill during the write leaves the old file intact, and a corrupted main file
falls back to the backup.

Cost: three files instead of one, and every new persisted field needs a place in the payload
and a default for saves that predate it.

## D-015 Touch and keyboard feed the same three input fields

The vehicle takes throttle, steer and braking as plain numbers, so the on-screen buttons and
the keys write to the same fields and neither knows about the other. Buttons are 112 px and
anchored to the screen corners, not to pixel positions, so a different aspect ratio does not
move them off screen.

The horn is the one control that is not a field: it is a held state, KEY_H or the on-screen
HORN button, and it goes to VehicleAudio.set_horn_held once a frame. The audio node owns the
rising edge, so holding the key sounds once and releasing it cuts the sound; nothing in the
vehicle or the interface has to remember whether it was already pressed. The pad's X button
carries the same action.

Cost: no gesture driving, and the button layout needs a look on a real phone.

## D-016 The autopilot and the walkthrough are test hooks, not gameplay

`MASHWAR_AUTODRIVE` drives the tuk-tuk for screenshots and `MASHWAR_AUTOPLAY` walks one job
through the real scene in the smoke test. They exist so the suite can prove the scene wiring
(pickup range, hold timer, payment, save on delivery) without a person at the controls, and
they are inert in a normal run.

Cost: two environment branches in `main.gd` that a player never reaches.

## D-017 Time stops while the app is in the background

The job clock only advances while the game is being played. Backgrounding the app freezes
it, and coming back finds the job with the time it had. The alternative, running the clock
against wall time, would expire jobs and burn deliveries while the phone sat in a pocket,
which punishes the player for closing the app and makes the ten minute session the plan
promises impossible to trust.

Cost: closing the app mid job is a way to pause a clock. Accepted for now because the job
clock is not yet a competitive score, and phase 5's reputation is where a real cost can be
attached if it becomes one.

## D-018 The city is flat, so a vehicle is pinned to road height

Height is not part of driving here: there are no ramps, bridges or multi-level roads in
phase 2's Cairo. A vehicle's y is set to road height every physics step and the save file
keeps only x and z.

Reason: a vehicle placed inside a building collider (which the autoplay test hook can do,
and a hard collision could) was pushed down out of the way, ending under the road with the
entire world above the camera, and the bad height was written to the save, so every later
launch started underground. Pinning the height makes that state impossible and makes an
old broken save heal itself on load.

Cost: when multi-level roads arrive (not planned before phase 8 at the earliest), this has
to become a per-road-surface height instead of a constant.

## D-019 A chunk is one draw call and one body

The city is cut into 64 m chunks. Each chunk collects the boxes drawn into it and commits
them as a single MultiMesh, with the colour carried on the instance, and puts every
collider on one StaticBody3D of its own.

Reason: a phone budget is spent on draw calls before it is spent on triangles. A district
of 99 chunks drawn as separate mesh nodes is thousands of draw calls a frame; the same
district as one MultiMesh per chunk is 25 draw calls for the ring that is visible. Building
a chunk also got cheaper once the commit happens once at the end: the slowest chunk in the
test builds in 0.5 ms against the 4 ms ceiling.

Cost: every box in a chunk shares one material, so anything that needs its own shader or
its own texture has to become its own node. Facade textures in phase 6 are the first thing
that will want that, and they will bring their own batched path with them.

## D-020 Which stretch of each line is underground is our reading, not a published list

The sources publish line totals, not per-station depth: 4.7 km of Line 1's 44 km is
underground, 13 km of Line 2's 21.6 km is in tunnel, and Line 3 mixes tunnel, open track and
viaduct. The game assigns each station a depth from those totals and from what the sources do
say station by station: Shubra Al Khaimah is on the elevated approach, the Line 1 core through
Al-Shohadaa and Sadat is the tunnelled part, and the Heliopolis and Nasr City stretch of Line 3
runs on a viaduct.

Reason: the game needs to know where a tunnel portal is and where a train is in the open, and
no published list settles it station by station. Guessing silently would be worse than saying
so.

Cost: some stations will be on the wrong side of a portal until a better source turns up. The
depth lives in one field per station in `data/metro/line1.json` and its two siblings, so
correcting it is a data
edit, not a code change.

## D-021 The corridor decides where the districts sit

The world is built from the published coordinates of the 89 stations, projected at one scale
onto one ground plane. A district is not an island: it is the neighbourhood around its own
stations, placed where those stations are, and a position belongs to the district whose
stations are nearest to it. That is what puts the metro through the neighbourhoods it really
crosses, in the order it really runs them.

Reason: an earlier version placed each district as its own rectangle and kept only the order
of the stations inside it, which put the lines through neighbourhoods of our invention. The
corridor is the part of Cairo the game claims to model, so it has to come from the real
coordinates.

Each district is joined to the rest by a main-street connector, nearest pair first, until the
whole world is one connected graph, so a job can run from one neighbourhood to another.

Cost: a district is a neighbourhood rather than a whole quarter of the city, and driving
across the city means driving the corridor between them.

## D-022 One game metre is five real metres, everywhere

`WorldLayout.SCALE` is 0.2 and there is no second scale anywhere in the world. Line 1's 44 km
is 8.8 km of world, Line 2's 21.6 km is 4.3 km, Line 3's 41.2 km is 8.2 km, the corridor fits
in about 4.0 by 3.1 km, and a station gap averages 247 m on Line 1, which is 20 to 25 seconds
of driving in a tuk-tuk.

Reason: at this factor a district comes out 260 m to 1 km across, which is the size where a
delivery inside it reads as a trip across a neighbourhood rather than across a yard, and the
gap between stations is long enough to feel like a trip. One factor keeps every distance in
proportion to every other one, so the map the player learns is the map that exists.

The compression applies to distance, not to the things the player drives on. A street is 5 to
14 m of world and a vehicle is the size a vehicle is, because that is what driving needs. The
consequence, stated plainly: streets are wider relative to the city than Cairo's really are,
by roughly the same factor.

Cost: 1:10 was tried first and made the districts too small to feel like districts, 170 to
580 m across. The fix was the factor, not the district size. The outlying parts of a real
district stay outside the playable world.

## D-023 A street is a cross-section, and its widths are data

Every street is split into carriageway, bicycle lanes, parking bays and sidewalks by one table
in `data/streets/classes.json`, keyed by the street's total width, which is the width the road
graph carries. The carriageway that comes out of the table is the width the microbus refuses.

Reason: the sidewalk, the parking bays, the block inset and the vehicle width rules all have
to agree. Scattering those numbers through the generator is how a game ends up with sidewalks
narrower than the cars parked on them.

Cost: a narrow street has no room for bicycle lanes or marked bays, so those classes get none,
and the widest streets lose 6.8 m of their width to the sides before any traffic uses them.
The classes are set to the widths the world actually builds (5 to 14 m), not to Cairo's real
street widths, because the compression that makes the corridor fit shrinks distance and not
the vehicles driving on it.


## D-024 One game day is one real hour

The game runs a 24 hour clock. One game day is one real hour: a game hour is two and a half
real minutes, a game minute is two and a half real seconds. That is the default. A setting
locks the clock to the device's local time instead, for a player who would rather the city
keep the hour their phone keeps; the clock mode is saved with the game.

The sun is placed from Cairo's latitude, 30.04 north, at the declination of the equinox, so
the game's sunrise is 06:00 and its sunset is 18:00 every game day. A seasonal curve is a
data table away if it is ever wanted.

Reason: a delivery shift has to fit inside a sitting, and the light has to move while the
player is driving or the day is decoration. One real hour makes a full day one sitting, puts
the morning rush and the evening rush half an hour apart in real time, and puts sunset
somewhere in the middle of a session rather than never. Locking to the phone is the honest
option for a player who wants the game to match the window.

What follows the hour is in PLAN 5.7, and every one of those values is a data table:
`data/time/density.json` for traffic and people, `data/time/shop_hours.json` for what is open,
the published headways in `docs/METRO.md` for the trains.

Cost: the metro shuts between 01:00 and 05:00, four game hours, ten real minutes a day, so a
two-leg job cannot be offered in that window. A shift is one real hour, so a long session
spans several days and the summary screen appears more often than once a sitting.

This supersedes the earlier 16 hour day at one real second to two game minutes in PLAN 8.

## D-025 The city follows the clock, from data

Traffic density, pedestrian density, what is open, the station crowd and the train headway
are all functions of the hour, and all of them are tables rather than constants in code.
`data/time/density.json` holds a multiplier per half hour with two peaks, `data/time/shop_hours.json`
holds opening and closing times per shop type, and the timetable keeps the published figures.

Reason: a city that looks the same at 04:00 and 08:00 is a diorama. Making the curve data
also means the balance pass in phase 5 can move the crowds without touching a script.

Cost: the density table has to agree with the traffic budget in PLAN 12, so the peak is the
number that has to fit, not the average.

## D-026 The quality bar is a build standard, and every gate measures it

The bar is written in PLAN 10.5: what a building and a piece of street furniture have to
carry, the frame rate on the reference device, the per-chunk draw call, triangle and instance
budgets, and the two things that measure them: `tests/budget_test.gd` in the headless suite,
which fails when any chunk of the world is over budget, and `scripts/dev/perf_probe.gd`,
which boots the real scene and records draw calls, primitives and frame time at four
viewpoints and four times of day into `docs/PERF.md`.

Reason: "looks good" and "stays smooth" are not checkable, and a budget nobody measures is a
wish. A gate build carries the numbers.

Cost: the geometry budget is now the constraint on facade detail. Facade articulation
multiplies the boxes per building by an order of magnitude, which is affordable because a
chunk commits as one MultiMesh, but it is the thing that will hit the ceiling first.

## D-027 What else the game needs, and what it deliberately does not have

A completeness pass over everything a delivery game of this scope needs, each decided and
written into its own section rather than collected in an appendix:

- Weather: dust haze, dust storms and the khamsin are in (PLAN 5.7, 10.2.8). Rain and wet
  roads are out (PLAN 10.3): about 25 mm a year does not pay for a wet shader and a second
  handling model.
- Sound and music: per-vehicle engine, tyres and horn; district ambience; station and train
  audio; UI cues; two radio loops; the five calls at fixed times from a table (PLAN 10, phase 7).
- Save and resume: one slot and a backup, atomic write, a version and a migration per version,
  and a fixed list of what is stored (PLAN 9).
- Failure and recovery: towing, repair as a bill, reputation instead of cash for a lost job,
  R to reset a stuck vehicle, and money that never goes below zero (PLAN 8).
- Difficulty: three presets over the same rules, changing time limits, damage and density,
  never the physics (PLAN 8).
- Navigation: a map screen drawn from the graph, a minimap, a route line and a next turn
  arrow, and a station finder (PLAN 5.8).
- Accessibility, settings and language: Arabic and English with Arabic default and RTL,
  colourblind-safe markers, text scale, reduced motion, subtitles for cues, haptics, hold or
  tap interact, handedness, night brightness (PLAN 11).
- Battery, thermal and size: a 30 fps cap, a thermal policy that drops a quality tier, a
  12 percent per hour drain target, and a 90 MB APK ceiling (PLAN 12).
- Excluded outright, with the reason written next to each: rain, multiplayer, cloud saves,
  analytics, photo mode, achievements as a service, in-app purchases, a second currency, and a
  real prayer time solver (PLAN 10.3).

Cost: this is a longer plan than the game strictly needs to be playable. The alternative is
finding each of these missing at the phase where it is most expensive to add.

## D-028 The night is four layers, and traffic runs on rails

Everything that lights up is its own MultiMesh with its own unshaded material, so a district's
night costs four draw calls and the headlights are the only real lights in the scene; nothing
emissive goes into the chunk material. A car's metres come from the edge it is on, so two cars
in one lane cannot occupy the same metres. A junction is a yield, lowest id first, with four
seconds of patience. Shop types are drawn from `data/time/city_life.json` by node id, because
the generator types its anchors only as a shop or a home. A new game starts at 07:00.

Reason: the light has to change without rebuilding the city, the chunk material is shared by
every box in a chunk and cannot carry a per-instance emissive flag cheaply, and a traffic model
that measures its gaps in lane metres cannot deadlock itself into a pile-up.

Cost: a lit window is a quad on a facade rather than a lit room, and nothing in traffic can
drift out of its lane.

## D-029 The economy is data, and the earnings band is derived from the sinks

The payout formula, the cargo fees, the fuel price, the repair curve, the rent, the fare bands,
the reputation weights and the district gates all live in `data/economy.json` with the reasoning
beside each number, and the upgrade ladder in `data/upgrades.json`. `scripts/economy` and
`scripts/progression` are pure functions over them, so moving a number is a data edit and a test
run.

The plan asks for an hour of clean driving inside an earnings band without saying what the band
is. This entry decides that the band is derived from what an hour costs and what the vehicles
cost, rather than from what the formula happens to pay; the derivation and the three figures it
rests on are in `docs/PLAN.md` section 8, and the hour the harness measures is in `docs/PERF.md`.

Five calls inside that:

- The plan's vehicle class multipliers (1.0 / 1.15 / 1.35) win over the phase 2 numbers still in
  `data/vehicle_specs.json` (0.85 / 1.0 / 1.25), which would pay the motorcycle less per km than
  the tuk-tuk and contradict PLAN 4.
- Fuel is charged once, in the payout, for the distance the vehicle actually drove, including
  the empty run to the pickup. A fill at a station takes no second payment.
- The per-kilometre rate pays the distance the player drove the load, not the distance the load
  travelled. A two-leg job's ride is not driving, so it earns no distance money: the same job pays
  45.61 net ridden and 58.65 driven, and the two-leg route keeps its advantage in time rather than
  in pay.
- The district gate counts the player's reputation across every district while the number stays
  per district, so a player can open the city by working the neighbourhood they like.
- The fare is the published Cairo Metro tariff, checked against the operator's own table, with a
  change of line costing nothing extra because that is what the operator charges. The prices, the
  boundaries, the date they took effect and the source are in `data/economy.json` under
  `_metro_source`, the table is in `docs/METRO.md`, and a station count is what the journey
  planner knows.
- A ride is timed from the line's own published run and dwell and converted to real seconds at
  the clock's own rate, so the ride is measured on the same clock as the job's limit.

`vehicle_multiplier` is out of `data/vehicle_specs.json`, and `scripts/core/balance.gd` is a call
into `Payout.quote`. The payout the HUD and the job system read is therefore the plan's formula
with the plan's rates from `data/economy.json`, and the phase 2 numbers are gone rather than
lying beside it.

Cost: the balance pass is a data edit plus a test run, and the band goes red when the rates or
the job limits move away from it.

**Corrected 19 December, and what was wrong.** This entry first said the measured hour sat below
the band because no delivery earned the plan's time bonus, and the fix it proposed was to widen the
job limits. That was the wrong lever: the limit was already built from the loaded distance plus an
allowance for the empty leg, so a clean run used about 59 per cent of it and the plan's bonus line
made the bonus a coin flip on the pace alone. The line was re-derived and written beside the number
in `data/economy.json`, where `tests/job_time_test.gd` reads it, and the measured hour now sits
inside the band. The reasoning is in `docs/PLAN.md` section 8.

## D-030 A fare is a ticket for a journey, bought once, used at two gates

The metro sells a ticket for a journey, not a ride. It is bought at a machine in the concourse or
from the clerk at the window, it covers up to the number of stations it was bought for, and it is
used twice: the entry gate marks it entered with the station he went in at, and the exit gate
closes the journey. A journey that runs past its cover is refused at the exit gate, and the excess
is bought at the window.

Reason: the plan says a two-leg job's payout has the fare deducted, and it also once asked for a
rechargeable card with a balance. Doing both takes the money twice for one ride, and a stored
balance is a second place for the money to live, one that dodges the garage rent and makes a day's
summary stop being the change in the wallet. So the money leaves the wallet at one place, the
window, and the gate takes no money at all. `data/economy.json` carries the decision under
`metro_ticket.card_not_modelled` rather than leaving it to be rediscovered: the network does sell a
rechargeable card, the game does not model it.

Cost: a player who rides often tops up more often than a card would ask him to, and a journey past
its cover is a refusal at the gate and a second purchase rather than an automatic charge. The
payout screen carries no fare line, because the fare was already paid at the window and the quote
subtracts nothing for it.

This supersedes the card this entry first described. The card's own reasoning is kept here because
the alternative it weighed is still the alternative: if the game ever wants a stored balance, it is
this decision that has to be reopened, not a new feature added beside it.

## D-031 The end of day screen is its own scene, and it does no arithmetic

The summary screen is `scripts/progression/day_summary.tscn` with `day_summary.gd` on it. It
holds no arithmetic of its own: every number it shows comes from `Shift.summary()`, which is
tested against the change in the wallet. It is shown from one call, `DaySummary.open(parent,
summary, progress)`, so wiring it in later is one line.

Reason: a screen that computes its own totals is a second place for the economy to be wrong, and
a screen that has to be edited to be tested is one that gets tested late. The scene lives beside
its script rather than in `scenes/` because the economy and progression module owns both.

Cost: money on the screen is shown to two decimals rather than in whole pounds, because a
rounded line is a line that does not add up to the total beside it. Phase 8 owns the styling and
the Arabic, and can change the formatting without touching the arithmetic.

## D-032 A day joins the lifetime totals when it is summarised at the roll

The lifetime ledger is the sum of finished days, so it folds a day's own summary and nothing else.
The summary is the roll of midnight: `Shift.day_end_summary()` reads the ledger the shift already
kept, and `Lifetime.fold()` adds its lines.

Money is a different matter from the totals. A wallet is the player's the moment he earns it, so
quitting mid-shift loses nothing he was paid. What a quit mid-shift does lose is the day's place
in the lifetime figures, because a day that was never summarised was never finished. The stats
screen reads the lifetime ledger for distance and for every total, so it can never show a day the
player did not finish, and `GameState` carries no distance of its own to disagree with it.

## D-033 A building's pieces are kept and replayed, and the rebuild budget is 2 ms

Every frontage builds the room behind its opening: floor, ceiling, back, counter, shelf, lamp,
jambs and piers. That is real geometry, and it took the slowest chunk in Nasr City from inside
4 ms to build to 4.2 ms.

That geometry was rebuilt from scratch every time a chunk streamed back in: the chunk's lists were
cleared and every lot was drawn again, laying out the bays, choosing the archetype's features,
looking the shop's name up and making every piece as a new dictionary. The city's lots and heights
are generated once, but nothing about a building's pieces was kept, so the cost was paid at every
chunk boundary the player crossed.

Now a building's pieces are kept in `PieceCache` and replayed into the chunk that wants them. The
key is the building's own inputs, the kind, the lot's own rectangle, its height, its colour, its
shop index, its footprint and the sides it faces a street on, and never a block id or a lot index.
A district that is regenerated, a height that changes or a shop that is renumbered produces a
different key, misses, and builds itself again; a cache keyed on identity would go stale silently,
which is the fault this world has spent a night on.

`tests/piece_cache_test.gd` builds each of two districts twice and fails if any block's pieces
differ from the build it replaced, or if the second build decides a single building again. It reads
a hash of every piece, which the chunk records only when a test asks for it, because the hash costs
more than the rebuild it is checking.

A block's gaps and the thresholds read off them are a property of the block, so they are kept per
block in `Facade._analysis`, keyed on a hash of the lots and their footprints: the gap beyond every
side of every lot was being measured four times over on every rebuild, once for the thresholds and
once for the rule.

The slowest chunk in Nasr City rebuilt in 1.3 ms and in Ain Shams in 0.8 ms, and the ceiling was
2 ms. Dressing the flanks, the sides that show a wall through the gap to a neighbour, took Nasr
City to 1.8 to 2.2 ms, and 2 ms crossed on the slow run of the same build. Cutting the pieces the
gap hides, the window sills, the laundry and a third of the window columns on a flank, did not move
the number at all, so the cost is the fill of the pieces that remain and not the kind of piece they
are, and those cuts are out again because they cost the elevation and bought nothing.

A rebuild budget is not a frame budget, and the ring is where the pieces are paid for. On the ring
the sill was not free: one sill box under every window came to 169236 of the ring's 645900
triangles, a quarter of the world spent on a line the player reads as one line. The sill is now one
ledge per row of windows, running the frontage at each floor, which is what the elevation has under
its windows anyway, and `tests/flank_test.gd` fails when the count of ledges stops matching the
count of rows. That took the ring to 510084.

The two treatments of a flank follow the block's own distribution of building gaps, read in one
pass: the median is the least gap worth dressing and the upper quartile is where a slot becomes a
wall. A median gap is an average gap, and an average gap is not a wide one, so the full elevation
with its balconies and its air conditioner goes to the quarter of the walls a player sees a face of
and the rest get the fewest pieces that still read as a wall: openings, a sill band, a parapet and
the roof. A narrow flank has nothing at ground level, because nobody puts an entrance onto a slot a
metre wide and a door there is a lie the player can see.

Three chunks crossed the per-chunk budget on the way in, all of them on instances and none on
triangles: Shubra's cells (4, 7) at 7110 instances and (9, 7) at 6848, and Downtown's (2, 5) at
6760, against 6000. They are under it now, the heaviest chunk in the ring being 5401.

The ceiling used to be 3 ms, scaled to the machine by a calibration workload of pure arithmetic.
That workload was the wrong shape. The rebuild is memory-bound: it allocates and fills a piece
dictionary for every wall, every opening and every bit of dressing. On a machine whose arithmetic
is quick and whose memory is not, the calibration read 6.31 ms against its 8.97 ms anchor while the
slowest rebuild went from 1.8 ms to 3.1 ms, and the check failed for a reason that had nothing to
do with the code. A stored number scaled by a workload of another shape is not a budget, it is a
guess with a machine in it.

The calibration is now shaped like the rebuild: it builds five thousand pieces into a packed array
over three passes, in the allocation pattern a chunk uses, and the budget is a ratio of it measured
in the same run. The accepted build reads 0.20 of the calibration on both machines this has been
measured on, 1.8 ms against 8.97 ms under the old workload and 3.1 ms against 15.9 ms under the new
one, so the baseline is 0.20 and the ceiling 0.26, a third over it. A machine half the speed moves
both numbers together and the check does not move. `CALIBRATION_REFERENCE_USEC` stays as an anchor
and fails only when the calibration reads more than three times away from it, which catches the
workload breaking rather than a machine being a different speed.

The 3 ms figure is a device number and it is not measured here. It belongs to the phone the game
ships to, so it is a row of phase 3's gate in `docs/PHASES.md` with its own line, and no release tag is cut
until that measurement exists.

A single absolute number cannot do the job on its own, because each feature raises the measured
cost a little and the ceiling moves up to match until nobody can say what the budget was
protecting. So each number is asserted twice: against the ceiling the frame cannot cross, and
against the baseline this build is accepted at, with a tolerance of 15 per cent. The rebuild
baseline is 2.0 ms and the ring's is 478000 triangles, both measured on the build the flanks landed
in, both scaled by the same calibration workload as the ceiling. A feature that costs real time
now shows up as a ratio against the last accepted build, and moving the baseline is a decision with
a number in it rather than a side effect of the next feature. It is a slice of a
16.6 ms frame, printed against the measured median by the chunk test, which fails the build if a
later change pushes a rebuild past it. The number is scaled by a fixed workload timed in the same
run, so a slower machine gets proportionally more.

The levers that remain, in the order they are taken if a later piece of dressing does not fit:

1. Draw an archetype's repeated pieces from one instanced mesh instead of a box per piece, which
   is the lever that also brings the triangle and draw-call counts down.
2. Cut the interior pieces that the frontage's own jambs and piers hide from the street, which
   spends the budget on what the player can see.

## D-034 A return between two frontages is a street wall, and it carries a base line

A side of a lot that faces a gap is not a street side, so the return between two buildings that both
front the same street was dressed as a narrow flank: openings, a sill band, a parapet, and nothing at
ground level. From the pavement that is four metres of bare wall at the corner. A player walks past
it at a metre or less: the four-storey to seven-storey pairs in Downtown measure 0.94, 1.21, 2.63
and 2.75 m across, read with each building's own footprint. A wall seen across a metre is a wall you
look at rather than past.

The first figure quoted for this was 1.27 m, and it was wrong: it came from an analysis that gave
every building the default 0.92 footprint instead of its own, which moves the wall plane by up to
half a metre on a long side. The gap is a gap between walls, so the footprints are part of the
measurement, and every number in this document that describes a slot is read with them.

The rule reads the side that faces the gap and asks whether the slot runs out to a street both
buildings front, which is what makes the return visible from the pavement. It is read off the rows
the block analysis already holds, so it costs no new measurement, and it is marked on the side
rather than on the lot: a building can have one return and one true flank.

A return narrower than 1.2 m is a party wall between two buildings and stays open, plain: no
plinth, no openings, no dressing. That is the correct state for it and not a gap in the dressing. A
seam is a real thing in a dense Cairo block, a light well or the line between two plots built at
different times, and closing it would make the block read as one long wall, which is worse than what
is there. The blank-side instrument therefore reports three states and never two: dressed, plain by
design, or undressed by accident, and only the third is a defect.

A passage 1.2 m and wider carries a base band at ground level, and the band is flush with the wall
face: the same plane, the wall's own material mixed about five per cent darker, its top edge at
1.2 m, and no projection at all. A proud box on a return is a post, whatever its depth, because the
return is seen edge on and only the front face of the box is visible. A flush band reads as a
horizontal band from an angle and disappears edge on, which is the right failure: nothing rather
than a post.

No return carries an opening or a door at ground level: a door onto a slot a metre wide is a lie
the player can see, and the openings above already carry the wall. A wide flank keeps its plinth and
its door. The treatment is part of the piece cache key, so a wall dressed for a passage is never
served to a party wall.

The band carries a hairline course along its top edge, and it is a line rather than a plinth. Tone
alone does not close the defect: five per cent of a return's luminance is a few levels, and a return
inside a 1.28 m slot with storeys either side never sees sun, so the band that reads on a lit
frontage vanishes exactly where the bare wall was found. The course is three centimetres of near
black, flush with the face, its own strip adjacent to the band rather than drawn over it, so there is
no overlap and no second surface for the shadow map to fight over. It is not a moulding and it must
not be read as one: nothing is proud of the wall, and on the return it reads as a near-black line at
1.2 m with a break where an opening interrupts the face.

The measurement that settles it is two frames that differ only in the course's tone, rendered in two
processes, and compared pixel by pixel: on the shaded return of the 1.28 m passage at ten metres the
course produces 45.9 to 48.3 luminance levels at one height across the whole of the return's visible
width, against a criterion of ten levels across eighty per cent. A shadow on a return can never be
lit, so a criterion that asked a shaded wall to show a lit edge was measuring the wrong quantity.

`tests/return_test.gd` walks the built world and asserts all three states: 399 passages, every one
carrying its band and its hairline; 346 party walls, neither; 168 true flanks, neither. The same test
asserts the coplanar count on the same build, so a piece added here cannot bring the shimmer back.


## D-035 A chunk may draw 48 surfaces, because shipped models bring their own

A chunk used to be one box layer, so twelve draw calls bounded it. The street furniture in the detail
ring is now the shipped lamp and bin models, batched through `PropBatch`: one MultiMesh per surface of
each model per chunk. The suite measured the most draw calls any one chunk makes at 39 (Shubra), where
the box build made at most twelve. The per-chunk number is a proxy for the quantity that matters, the
frame, and the frame budget is unchanged at 220 draw calls and 800000 triangles; the worst ring
measures 76 of 220 and 452772 of 800000 with the models in. So the per-chunk ceiling moves to 48, the
measured worst plus a margin for the next model, and `budget_test` prints the most draw calls per
district so a model that doubles it is seen in the same run. A kind without a model keeps its boxes.


## D-036 The at-grade line is a corridor, and every district draws its rail

A line drawn across blocks reads as a line on a map, not as a railway. The at-grade stretch is now
a corridor: the right-of-way is reserved before any block is dressed, and inside it run the twin
track, the catenary and its masts, a boundary wall, a parallel road on each side and the platform
stair that reaches the street. The corridor is data in `data/metro/corridor.json`, and its
cross-section is held to the line gauge and to the stock by `tests/metro_corridor_test.gd`.

Every district a line passes through draws that line's own rail along its streets, so a district
the line crosses once still shows the track it is named for: 56 of 56 districts draw it, and
`tests/station_rail_test.gd` fails a district that has a station and no rail.

Reason: a station that stands on a street with no track anywhere near it teaches the player the
line is a decoration. Reserving the corridor before the dressing means no building is ever cut to
make room for it, and the wall and the parallel road are what the real corridor has, so the
railway reads from the street rather than from above.

Cost: the corridor takes ground from the district it crosses, so that district loses a strip of
lots, and a station on it stands on the corridor rather than on a block. The rail is drawn per
district rather than once for the line, which costs geometry in every district the line touches.

## D-037 Every district the lines reach is authored from its own place

The world was seven districts around Line 1's inner stretch, and the rest of the three lines was a
line on a map. It is now one profile for every district the three lines run through, each authored
from its own place on its own line rather than generated from a shared template. `scripts/dev/derive_district.py` is the only thing that writes a station
profile, and the keys a profile carries and what each one decides are in
`data/districts/README.md`.

Reason: a job can start in any district a line reaches, so a district that is scenery is a place
the player can see and cannot work. A generated template made every district look like the last
one; the authored profile is what makes a Shubra alley and a Heliopolis avenue different streets
with different work on them.

Cost: 56 files with their own numbers to keep, and a longer world build. The seven districts this
plan briefs in full keep their brief; the other 49 carry the same keys and a thinner one.

## D-038 The city's fixed pieces are batched and the shadow pass is split in two

The running scene measured 601 draw calls against a 220 budget. The excess was not the chunks: it
was the city's fixed pieces, every address marker, door member, bay line and landmark piece drawn
and shadowed as its own object. They are now batched, and the sun casts in two splits out to 65 m
with the building masses, the station kit, the tall lamps and the market stalls casting, and the
fine trim receiving without redrawing into the maps.

Reason: a phone budget is spent on draw calls before it is spent on triangles, and a shadow map
redrawn per small object is the same cost paid twice. The large shadows are the ones the player
reads the light from.

Cost: a batched piece cannot be hidden or animated on its own, so anything that has to move or
disappear stays its own node and pays for itself. The shadow reach is 65 m, so anything that
needs a shadow beyond that has to be named rather than inherited.

## D-039 The view is 480 m, and the fog ends on the sky

The camera draws to 480 m instead of 320, the blockout ring streams to 7x7 chunks instead of 5x5 so
there is city to see at that distance, and the fog starts at 45 per cent of the view, saturates at
98 and takes the sky's own horizon colour, so the far plane is never a visible edge. Weather still
scales the view: haze draws 363 m and the khamsin 168.

Reason: at 320 m the far plane was visible as a line when the player looked down a long avenue,
and a city that ends in a line reads as a diorama. The fog colour is the sky's, so the boundary
moves with the hour rather than sitting at a fixed grey.

Cost: more chunks exist at once, and the fog now decides how far the player can see, so a weather
change moves the visible world rather than tinting it. The frame got cheaper in the same change
because the batching landed with it, and the numbers are in `docs/PERF.md`.

## D-040 A sound belongs to whoever owns the thing that made it

The six sounds the gate named and the tree did not make could each have gone into one "sound events"
node. They went to the file that already owns the thing instead: the door, the hit and the load
shifting to `VehicleAudio`, because they are the vehicle's voice; the traffic's horn to `Ambience`,
because it is the street's; the gate line and the ticket machine to `TrainAudio`, because they are
what a station does to a passenger; the footsteps to a new `FootstepAudio`, because the player is
neither the vehicle nor the street; and the interface events to the signals `main.gd` already had.

The traffic is the one place where the split needed a wire. Only the traffic knows when a car comes
close to the player and when a driver has lost patience, and only the ambience knows what a horn
sounds like, so `StreetLife` carries two callables and neither file learns about the other. It is the
same rule `pass_at` already stated and nothing called: whoever moves the traffic owns the call.

Cost: one more node in the scene, and the Engine bus now carries the player's feet as well as the
machine, which is a name that stretches. The alternative was a single events node that knows about
six unrelated things, and the next sound would have made it worse.

The recordings this needed went into the pack the same way the other thirty-nine did, and
`tools/audio_pack.py` grew an `--only` flag so adding a slot does not re-cut the files already in the
tree: re-cutting them would re-encode files that nobody asked to change and put forty-nine files in a
diff that added eight.

## D-041 A footstep is per metre walked, not per second

`FootstepAudio` counts metres and plays a step when the count passes a stride, which is about 0.72 m
walking and 1.05 m at a sprint. A timer would have been two numbers to keep in step with the walker's
two speeds and would drift the moment either changed; distance is the thing the player can see, and
the cadence follows it for free.

Cost: a player standing still is completely silent, with no idle breathing or shifting weight, and a
very slow walk is nearly silent because the stride is long relative to the speed. That is the honest
half of the trade: the alternative is an idle loop that hums through every job offer, which is the
same argument 7.1 already made about the engine.

## D-042 The ceiling is measured rather than restated

`tests/audio_mix_test.gd` plays the worst stack the game can reach through the real buses and captures
Master twice: after its effects, where the peak is -4.55 dBFS, and at the front of the chain, where
the same stack reads +0.98 dBFS. The second number is the one that makes the first mean something: it
shows the stack would clip without the compressor and the limiter, so a green test is the chain
holding the ceiling rather than the stack being quiet.

Cost: the numbers are this machine's and move with the trims, so a mix change has to move them in the
same commit. The phone speaker is still not measured, and no test on a desktop bus can stand in for
one.

## D-043 The adhan is a Cairo recording

The five calls were silent because a recording of a person reciting is not something to approximate
with an oscillator, and the call is the owner's city and his ear. The call is answered: the game
carries one CC0 recording made in Cairo, at Al-Azhar Park, as `assets/audio/ambience/call.ogg`, and
one file closes all five times. A call that wants its own recording drops in beside it as
`call_<name>.ogg` and wins over the shared one, which is what the dawn call is most likely to want.

The file is the whole recording rather than a cut: 64 s from the first takbir to the last, high-passed
at 25 Hz and levelled to the pack's one-shot peak. `tools/audio_pack.py` grew a `whole` kind for it,
because every other one-shot is cut from its loudest transient and a call cut that way would start in
the middle of the adhan.

Cost: a religious recording ships with the game, so a player who does not want it needs a way to turn
it off. The city's sound switch already turns the whole ambience off; a switch for the calls on their
own belongs to the settings screen, which is phase 8's file, and it lands there rather than here.
The recording is a place and not a studio: the park and the traffic are under the voice, which is
what it is for and also what would have to change if a cleaner recitation is ever wanted.

## D-044 The master chain gets a high-pass and a makeup, and the ceiling moves to -1.5 dBFS

Measuring the mix against a criterion rather than restating the trims found two things. The worst
stack the game can reach peaked at -7.15 dBFS with an RMS of -23.0 dBFS, well under the ceiling the
plan named, so a phone at full volume was quiet; and its band under 200 Hz sat only 1.5 dB under the
rest, so half its energy was in the band a phone's own speaker cannot move. The chain on Master is now a high-pass at 150 Hz, the same compressor with
10 dB of makeup, and a limiter whose ceiling moved from -1 to -1.5 dBFS.

The high-pass is the fix for the band: the compressor and the limiter now work on what the player can
hear, and the band under 200 Hz sits 6.9 dB under the rest instead of 1.5. The makeup is the fix for
the level: the pack is levelled conservatively on purpose, so the programme needed lifting rather than
the recordings re-cutting. The ceiling moved because a limiter that holds the samples under -1 still
lets the waveform between two samples reach about -0.9 dBTP, and -1 dBTP is the number the mix is held
to.

Cost: the mix is thinner below 150 Hz on a headphone, which is the trade a phone-first game makes. The
loudness target in `docs/PLAN.md` is now a true peak rather than a sample peak, so a future change to
the trims has to be measured rather than reasoned about.

## D-045 The call was buried, and its level is the fix

The call's recording is a call heard across a park, so its A-weighted level is twelve decibels under a
platform bed's at the same setting. At the table's -12 dB the announcement sat 2.2 dB *below* the bed
it plays over, which is a call nobody hears. It is now -3 dB, which puts it 6.8 dB above the bed, and
`tests/station_call_mix_test.gd` reads both recordings' measured level and spectral centre out of the
pack register and holds the separation at 6 dB.

Cost: a louder call is a call that lands on top of whatever else is playing at 05:10. The mix test
includes it in the worst stack for that reason, and the ceiling holds at -1.60 dBTP with it in.

## D-046 With the screen off is not something this engine can do

The fourth gate criterion asks for announcements and platform ambience to be distinguishable with the
screen off. The distinguishable half is measured (D-045). The screen-off half cannot be: Godot 4.7
pauses the audio driver when an Android app loses focus, and `AudioServer` in 4.7.2 exposes no setting
for it - its properties are `bus_count`, `output_device`, `input_device` and `playback_speed_scale`,
and the proposal that asked for a `pause_on_focus_out` switch was closed without one. Nothing in the
project changes it: there is no pause-on-focus-loss setting, the game does not handle focus loss, and
the export declares no permission and no service.

What it would take is a foreground service, an audio-focus request and a native or engine-side change
to keep the driver alive while the activity is paused. That is a different piece of work from the
phase, and it would be the same work for a build that wanted the radio to keep playing in the
background.

Cost: the criterion is recorded as met in the mix and impossible in the screen, rather than quietly
restated as met. If a later phase wants audio with the screen off, this is the decision to reopen.
## D-047 The game opens on a title screen, and a scripted run does not

A fresh install opens on the title screen: `Continue` when there is a save, `New game` which
wipes the save and rebuilds the scene, the settings, the credits and quit. A run driven by a
SceneTree script - the suite, a capture - starts in the game itself, because a title screen nobody
can press would stall every test that boots the real scene.

Reason: the title screen existed, was tested, and nothing in the running game opened it, so the
plan's "every screen reachable" was true only inside a test. A cold start to the menu is also the
number `docs/PERF.md` measures.

Cost: one more thing between the player and the road, and every test that boots the scene now
depends on the scripted-run rule rather than on the menu never appearing.

## D-048 The first shift is guided on the road, in a card that can be dismissed

The guide's six states are a card along the bottom edge: the step count, the line, the distance to
the thing it names, and a skip. Skipping writes `guide_on = false` into the settings file, so a
player who knows how to drive is not told again on a new game.

Reason: every prompt already existed and went to `Hud.set_hint`, which is an empty function, so a
stranger was guided by silence. A guide that is a line of text over the road is also the debug
overlay this replaced; a card with a step count says it is one step of a few.

Cost: the card takes the bottom edge, above the metro strip, so the strip and the guide have to
keep clear of each other. The distance needs the target, so the guide reads the job's positions
each frame rather than only on a state change.

## D-049 Content lives in data/content, and a job keeps its customer by id

The customer names, the customers' lines about the order, the district blurbs and the credits are
files under `data/content/`, in both languages. A job stores which cargo its line belongs to and
takes its customer from its own id, so the same order reads the same way from the offer to the
hand-over, after a reload, and after a line is rewritten.

Reason: the plan asks for a content pass with no placeholder text, and text in a screen file is
text that cannot be rewritten without a code change. Choosing the row from the id rather than
storing the words means a save written before the names existed still reads with one.

Cost: a job is not self-contained - `Job.from_dict` needs `Content` to name the customer - and a
line changed in the file changes an order that was already on the board.

## D-050 The mirror is one pass in Locale, called by every screen

`Locale.mirror(root)` puts every label under a screen on the side the language reads from, and
every screen calls it after it is built and again when the language changes. A centred heading
stays centred.

Reason: the layout test found the order card's values, the settings, the garage, the network and
the planner all left-aligned in Arabic, each for the same reason - every file set its own
alignment, or forgot to. One pass in one place is the only version of this that the next screen
cannot forget.

Cost: a screen that builds a label after the pass has to call it again (the garage's rows do, and
defer it by a frame because a row added in the same call is not in the tree yet).

## D-051 The interface's pad bindings are guaranteed, not assumed

`Controls.install` adds B, A and the d-pad to `ui_cancel`, `ui_accept` and `ui_up/down/left/right`
if the engine's default map does not already carry them.

Reason: a pad could not stop the game. On this build `ui_cancel` had no pad button, so B did
nothing, the pause menu could not be opened from a pad and no page could be closed from one. The
game relied on a default that was not there.

Cost: the game now owns six interface bindings it used to inherit, so a future Godot that changes
its defaults changes nothing here - which is the point - and a player rebinding them keeps their
binding because the install only fills in what is missing.

## D-052 The metro diagram keeps its own direction, and the planner is priced on chosen stations

The network page's diagram stays on the left in both languages: the row that holds the diagram and
the journey column is laid out left to right, while the words inside the column still read right
to left. The journey planner is reached from the network page, on the two stations the player
picked; the order card keeps its own entry, which only compares when a job's two ends resolve to
different stations.

Reason: the map area is a rect in the page's own coordinates, so a mirrored row put the journey
column on top of the lines in Arabic. And a job's pickup and drop are in the same district, so
their nearest stations are usually the same one - the card's entry almost never had a comparison
to show, which made the planner a screen a player could not reach.

Cost: the network page is not mirrored as a layout, only as text. The card's entry stays as a
shortcut that usually says there is nothing to compare.
