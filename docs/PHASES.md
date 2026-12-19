# Mashwar — Ten phases, sub-phases, and what each one ships

Rules for every sub-phase:

- It ships a working piece on its own, playable or verifiable the moment it lands.
- It owns its files. A sub-phase does not reach into another module's files; it talks
  through a small, named interface (a signal, a plain data object, or a single public
  function). The module boundary is listed for each one.
- It builds and runs as it lands, and the headless suite stays green. The exported APK, the
  install and the play test happen once per phase, at the gate below the sub-phase list.

Status key: `[x]` done, `[~]` in progress, `[ ]` not started. This file is the single
source of truth for progress; the repo history is the record of how it got there. A box's status
appears once, in its marker, and the count at the head of a phase is counted from the markers rather
than typed beside them.

**What this file holds, and what it points at.** A box says what it ships, who owns it, what has to
be true for it to be done, and the test that holds it. The numbers a box turned on are in the box
when the box is the thing that measured them; the build's own measurements are in `docs/PERF.md`,
the real-world figures in `docs/METRO.md`, the design in `docs/PLAN.md` and the reasoning for each
call in `docs/DECISIONS.md`.

**The frames.** `docs/screenshots/` holds the renders a visual box is judged by, and `.gdignore`
keeps them out of the APK. Which frame evidences which box:

| Frame | Box it evidences |
| --- | --- |
| `ain_shams.png`, `matariya.png`, `el_marg.png`, `shubra.png`, `downtown.png`, `heliopolis.png`, `nasr_city.png` | 3.1, the seven briefed districts from one camera, one seed and one light; and 6.8, that they read as one game |
| `vehicle_tuk_tuk.png`, `vehicle_motorcycle.png`, `vehicle_microbus.png` | 6.3, the three hero vehicles at the distance the player sees them from, from the chase camera the game uses |
| `stock_lineup.png` | 6.5, the four generations of stock side by side at a rider's height |
| `weather_clear.png`, `weather_haze.png`, `weather_khamsin.png` | 6.7, the same street at 14:00 in three weathers |

**Files this one absorbed.** `docs/PHASE3-GATE.md` and `docs/PHASE7-CLOSEOUT.md` were the state of a
phase kept beside the phase; both are folded in here, at phase 3's gate table and at phase 7. Their
content is in the git history if it is ever wanted back.

---

## Phase 1 — Playable core (tuk-tuk, one district, one job)

**Boxes: 6, of which 6 done, 0 open and 0 not started.** Counted from the boxes below, not typed beside them.

Goal: a build you can install, drive a tuk-tuk through one Ain Shams block-out, take an
order, deliver it, and find the money still there when you reopen the game.

**Gate (end of phase).** A signed APK installs on your phone. The headless suite is green. A ten minute session accepts, picks up, delivers, and survives the app being killed. The manifest dump shows no permissions.

**The observation is his.** The install on his phone and the ten minute session played on it are the owner's to make, and he has taken them.

**What proves it.** `bash tests/run_all.sh` runs every test in `tests/` headless on Godot
4.7.2. `tests/vehicle_spec_test.gd` drives each vehicle and measures 0 to 40, top speed,
braking distance and turn radius against `data/vehicle_specs.json` inside the 10 percent the
box states; `tests/save_kill_test.gd` kills the real game mid-job in another process, with a
loaded and crashed cargo aboard, and boots it again on the save. The APK is the one thing this
pass could not rebuild: the Android SDK and the signing keystore are not on the machine that
ran the suite, so `docs/BUILD.md` is the record of the last build, signed and with no
permissions declared.

- [x] **1.1 Project skeleton and build pipeline.** Deliverable: a Godot project that
  exports a signed APK from a one-line script, with the Android manifest carrying no
  permissions. Owns: `project.godot`, `export_presets.cfg`, `scripts/build_android.sh`,
  `docs/BUILD.md`. Done when: `apksigner verify` passes, `aapt2 dump badging` shows no
  permissions, and the APK boots to a black scene.
- [x] **1.2 Deterministic city block-out.** Deliverable: one district laid out from a seed,
  roads, blocks, building volumes, sidewalks, collision. Same seed gives the same city.
  Owns: `scripts/world/city_generator.gd`, `scripts/world/district_spec.gd`,
  `data/districts/ain_shams.json`. Done when: two runs with the same seed produce an
  identical layout hash, and the player cannot fall through the ground.
  What it draws: an asphalt slab, a pavement slab per block, one flat-shaded box per lot,
  and the station, garage and petrol station as slabs and boxes. No props, no textures, no
  imported assets. Everything a street still needs is listed in PLAN 10.2.
- [x] **1.3 Arcade vehicle controller and chase camera.** Deliverable: a tuk-tuk that
  accelerates, brakes, turns and collides with the world, with a camera that follows.
  Owns: `scripts/vehicles/vehicle.gd`, `scripts/vehicles/vehicle_spec.gd`,
  `scripts/vehicles/chase_camera.gd`, `data/vehicle_specs.json`. Done when: top speed,
  braking distance and turn radius match the spec table within 10 percent.
  The camera is held to the same rule as the vehicle: its boom, its height and its field of view
  come from the vehicle's own spec row, and `tests/camera_spec_test.gd` measures them, so a
  vehicle with no row gets what the game set rather than whatever the last scene left behind.
- [x] **1.4 Job loop.** Deliverable: a job is generated, shown, accepted, picked up,
  delivered, paid. State machine with no way to get stuck. Owns: `scripts/jobs/job.gd`,
  `scripts/jobs/job_system.gd`, `scripts/core/balance.gd`. Done when: 20 generated jobs
  each complete end to end in a headless simulation and pay the expected amount.
- [x] **1.5 HUD, pause, save.** Deliverable: money, speed, job card, the distance to the
  marker, pause menu, and a save that survives an app kill. Owns: `scripts/ui/hud.gd`,
  `scripts/core/save_system.gd`, `scripts/core/game_state.gd`. Done when: kill the app
  mid-job, reopen, and the money and the job state are exactly as they were.
- [x] **1.6 Touch controls, tests, first APK.** Deliverable: on-screen steering and pedals,
  headless test suite, boot smoke test, and the first playable APK. Owns:
  `scripts/ui/touch_controls.gd`, `tests/run_all.sh`. Done when: the suite passes and the APK
  report is written into `docs/BUILD.md`.
  The pad is tested through the scene rather than on a bare vehicle: `tests/vehicle_moves_test.gd`
  drives the real scene through the on-screen controls, and `tests/touch_pad_test.gd` holds the
  layout. That is the test that catches the fault a bare-object test cannot see, because the
  player's own collision capsule stood on the vehicle's origin and stopped it moving while every
  vehicle test passed.

## Phase 2 — Three vehicles and cargo

**Boxes: 6, of which 6 done, 0 open and 0 not started.** Counted from the boxes below, not typed beside them.

Goal: the same job feels like three different games.

**Gate (end of phase).** One job driven end to end in all three vehicles. 0 to 40 times and braking distances within 10 percent of the spec table. The microbus refuses a 3.5 m alley. The same crash costs three different amounts. APK installs.

**The observation is his.** The install and the play session on his phone are the owner's to make, and he has taken them.

**What proves it.** `tests/three_vehicle_job_test.gd` drives one job end to end in each of the
three vehicles. `tests/load_brake_test.gd` measures the full-load stop through the vehicle's
own braking code: the microbus stops 15 percent longer with furniture aboard, the tuk-tuk and
the motorcycle 5 percent, each from its own table. `tests/alley_test.gd` holds the 3 m gap to
the motorcycle and the 3.5 m alley to the tuk-tuk. `tests/damage_test.gd` is the same crash
costing three different amounts, and `tests/vehicle_swap_test.gd` proves a parked vehicle keeps
its own tank and body.

- [x] **2.1 Vehicle spec resource and garage selection.** Deliverable: specs live in data,
  the player can switch vehicles between jobs. Owns: `data/vehicle_specs.json`,
  `scripts/vehicles/vehicle_spec.gd`, `scripts/ui/garage.gd`. Done when: switching vehicles
  changes handling with no code change.
- [x] **2.2 Motorcycle.** Deliverable: lean, fast, narrow, threads gaps, one slot. Owns:
  `scripts/vehicles/motorcycle.gd`, `data/vehicle_specs.json`. Done when: it fits a 3 m gap
  the tuk-tuk cannot, and its 0 to 40 time is within spec.
- [x] **2.3 Tuk-tuk refinement.** Deliverable: body roll, load shift, tight turning, feels
  like three wheels. Owns: `scripts/vehicles/tuktuk.gd`. Done when: it can complete a
  180 degree turn inside a 6 m street.
- [x] **2.4 Microbus.** Deliverable: heavy, wide, six slots, long braking, blocked from
  alleys. Owns: `scripts/vehicles/microbus.gd`. Done when: full load adds the planned
  15 percent braking distance and alleys under 4 m are refused at the route level.
- [x] **2.5 Cargo system.** Deliverable: slots, weight, fragility, damage accumulation,
  visual load on the vehicle. Owns: `scripts/vehicles/cargo.gd`, `data/cargo.json`. Done
  when: the same crash costs three different amounts on the three vehicles.
- [x] **2.6 Per-vehicle HUD and damage model.** Deliverable: fuel, body health, cargo
  condition, repair cost preview. Owns: `scripts/ui/hud.gd`, `scripts/core/balance.gd`.
  Done when: a wrecked vehicle visibly costs more to run than a clean one.
  What the save has to carry is part of the box: the tank, the body, the load and its condition
  all come back as they were after the app is killed mid-job, and a vehicle parked at the kerb
  keeps its own tank and body when another one is driven (`tests/save_kill_test.gd`,
  `tests/vehicle_swap_test.gd`, 7074ec6).

## Phase 3 — The city and the metro, on the map


Goal: the whole city and three real metro lines in one place, holding their frame rate.

**Boxes: 11, of which 11 done.** Counted from the boxes below, not typed beside them; the state table under the boxes says what asserts each one.
- [x] **3.1 District data, one profile per station district.** Deliverable: a profile for every
  district the three lines run through, each with its own block sizes, street widths, density,
  palette, prop set, shop mix, signage sentence, tone and station list. Owns:
  `data/districts/*.json`, `scripts/world/district_spec.gd`, `scripts/dev/derive_district.py`.
  Done when: each district is visually distinguishable from a screenshot and lists the right
  stations.
  Builds: 56 profiles, 55 of them station districts, every one authored from its own place on
  its own line rather than generated from a shared template (ca7d01a, 189c45e, 4936f00,
  351e127); the seven districts the plan briefs in full keep their brief and the rest carry the
  same keys. `scripts/dev/derive_district.py` is the only writer of a station profile: a
  district that needs a shape the file does not carry changes that script, because a second
  script that writes profiles is a second shape nobody else reads. The keys a profile carries
  and what each one decides are in `data/districts/README.md`.
- [x] **3.2 Road graph, lanes, one-ways, junctions.** Deliverable: a real graph with widths,
  directions, lane offsets and junction records, queryable at runtime and used by routing,
  traffic and metro access alike. Owns: `scripts/world/city_graph.gd`. Done when: a
  connectivity test reaches 98 percent of nodes from the garage, and one-ways are respected
  by routing.
- [x] **3.3 Block and lot subdivision, archetypes, landmarks.** Deliverable: buildings that
  look like a Cairo block, with markets, workshops, petrol stations, mosques and plazas as
  landmarks. Owns: `scripts/world/lot_builder.gd`,
  `scripts/world/building_archetypes.gd`. Done when: a district contains at least four
  landmark types and no two adjacent lots are identical.
  Builds: the four building archetypes (unfinished red brick, painted concrete, tiled
  facade, villa), exposed rebar, mosque, church, school, office and government block, mall,
  petrol station, workshop and garage, pharmacy frontage, villa walls and gates, irrigation
  channels and smallholding plots in El Marg.
- [x] **3.4 Chunk streaming, LOD, collision baking.** Deliverable: 64 m chunks with a full
  ring, a blockout ring, and a 4 ms build budget. Owns: `scripts/world/chunk.gd`,
  `scripts/world/chunk_manager.gd`. Done when: driving at top speed for two minutes never
  shows a hole and never exceeds the frame budget.
  Builds: 64 m chunks that each commit as one MultiMesh and one collision body, a full
  detail ring of 3x3 chunks, a blockout ring out to 5x5, one chunk built per frame inside a
  4 ms ceiling, and geometry that leaves with its chunk instead of accumulating.
  Measured: `tests/budget_test.gd` builds every chunk of the world and fails when any of them
  is over the draw call, triangle, instance or mesh memory budget in PLAN 12.
- [x] **3.5 The metro alignment.** Deliverable: all three lines laid on the world in line
  order, from `docs/METRO.md`, with each segment marked underground, at grade or elevated.
  Owns: `data/metro/line1.json`, `line2.json`, `line3.json`,
  `scripts/world/metro_alignment.gd`. Done when: the alignment matches the station order and
  the elevated approach into Shubra Al Khaimah and the tunnel under the Nile are visible as
  such.
  Builds: the 89 stations of the three lines as data, the 84 built stations placed on streets,
  a track between consecutive stations that follows the streets rather than cutting through
  blocks, a viaduct with piers where a line is elevated, and a portal where a line goes
  underground.
  The at-grade stretch is a corridor rather than a line drawn on a road: the right-of-way is
  reserved before any block is dressed, and inside it run the twin track, the catenary and its
  masts, a boundary wall and a parallel road on each side, and the platform stair that reaches
  the street (73ed78a, b24362f, ea1b3b7, a23fa92, dea3686). The corridor is data in
  `data/metro/corridor.json`, and its cross-section is held to the line gauge and the stock by
  `tests/metro_corridor_test.gd`. Every district a line passes through carries that line's own
  rail along its streets, so a district the line crosses once still shows the track: 56 of 56
  districts draw it, and `tests/station_rail_test.gd` fails a district with a station and no
  rail (2bc6f52, 0e3e5b0).
- [x] **3.6 Street cross-section.** Deliverable: every street built from one cross-section
  table, with the carriageway, the bicycle lanes, the parking bays, the sidewalk and the
  building frontage adding up to the width the road graph carries. Owns:
  `data/streets/classes.json`, `scripts/world/street_section.gd`. Done when: every road in
  every district resolves to a class, the parts sum to the graph width, and the microbus
  refuses the same alleys the cross-section calls alleys.
  Builds: four road classes (main, collector, local, alley) with their widths in data,
  sidewalks on both sides that people walk on, marked parking bays along the kerb, bicycle
  lanes on the wide classes, kerbs, crossings at every junction and every 140 m along a long
  street, alley mouths that drop the kerb and run the tarmac out into the street, and a level
  crossing with boards and barrier posts wherever a road crosses a track that runs at grade.
  Measured: `tests/crossing_test.gd` counts 1,982 crossings, 384 alley mouths and 36 level
  crossings across four districts.
- [x] **3.7 Stations, entrances and interchanges.** Deliverable: 89 stations as real
  buildings, with their names displayed, an enclosed structure, ticket gates, a concourse, a
  platform level and escalators from the street down to the concourse and from there to the
  platform; entrances on the right street; and the interchange stations built as one building
  each, with the levels a passenger actually changes on. Owns:
  `data/metro/stations/*.json`, `scripts/world/station_builder.gd`, `data/metro/station_kit.json`.
  Done when: every station has an entrance reachable from the road graph, every interchange
  lets a player walk between platforms without leaving the building, every station fits its
  street cross-section, and each one carries the signage and lighting the quality bar in PLAN
  10.5 asks for.
  Builds: 84 station files, one per station, derived from the line data and the geo data, which
  the alignment reads as the roster; a station kit of parts and two layouts, an ordinary station
  and an interchange with a platform on each side and a change hall between them; the building
  itself, with a plaza, a structure, a name band in the line colour, a canopy, a doorway with a
  vestibule behind it, a gate line, stairs and an escalator or stair down, a platform with its edge
  stripe, a kerb sign and lighting; the station's real name in Arabic on the band and in Latin on
  the kerb sign, fitted to the face box; and the door and the platforms placed in the graph where
  the building draws them, so a change of lines is a walk inside the station.
  Measured: `tests/station_files_test.gd` checks the station files, the line data and the geo data
  agree to the character, 89 line entries across 84 stations and five interchanges;
  `tests/station_test.gd` checks every station's entrance reaches a junction a vehicle can drive to
  and no footprint stands on a carriageway; `tests/station_kit_test.gd` checks every station in the
  roster resolves to a layout, that the five interchanges are the five, and that the walk between
  an interchange's platforms stays inside its own footprint. The sign face and the depth of the
  doorway are dressing, and belong to 3.8.
- [x] **3.8 Signage, shopfronts, dressing.** Deliverable: Arabic and English signs, awnings,
  AC units, water tanks, crates, palms, and metro signage in the operator line colours, built
  to the quality bar in PLAN 10.5: every street-facing building carries its four facade
  features, every window is authored so it can light at night, and street furniture is placed
  by rule at four pieces per 100 m. Owns: `scripts/world/street_dressing.gd`,
  `scripts/world/building_dressing.gd`, `scripts/world/furniture.gd`,
  `scripts/world/shop_signs.gd`, `scripts/world/sign_shapes.gd`, `data/shop_names.json`,
  `data/time/shop_hours.json`. Done when: signs render shaped Arabic at
  40 visible maximum with each sign shaped by its own trade, the facade and furniture rules in
  PLAN 10.5 pass, and shop hours are data.
  Builds: lane markings, crossings, speed bumps, street name plates, road signs, billboards,
  tuk-tuk rank markings, shopfronts and shutters, awnings, shop signs, balconies, laundry,
  AC units, satellite dishes, roof water tanks, date palms and street trees.
  A station's name band is the fascia of its canopy, so it is the frontmost thing over the door
  and no structure can stand in front of it, and it clears head height over the pavement. Its
  painted face is sized from that station's own name and hugs it, the way a real station fascia
  does; the lettering is the line's colour on a white face, fitted to the face in both directions
  from the tallest form the font draws, so a long name shrinks instead of running out of the
  panel. The face carries a material of its own and reads as paint in the shade under its own
  canopy instead of taking the grey of the wall behind it.
  A shop's sign is shaped by the shop's trade, not by the district and not by the building, so two
  neighbours on one parade can be a pharmacy with a lit box over the pavement and a koshary shop
  with a painted fascia; a parade long enough to judge carries more than one shape or the build
  fails. A board takes its width from the frontage it stands on and keeps a gap at each end, so it
  can never reach a neighbour's line, and every sign's lowest edge clears head height, the blades
  that stand out over the pavement on a bracket included. The name is the shop's own Arabic and
  Latin, and the shop a frontage draws is chosen from the lot's own place in the city rather than
  its index along the block, so a street deals out the whole list of trades instead of the first
  few names over and over.
  A district's shop mix is its own: the profile says how many frontages of each family it has,
  and the parade deals them out from that number rather than from one list for the whole city
  (5b4d6f2), which is what makes a Shubra alley and a Heliopolis avenue sell different things.
  Measured, 18 December: `signs_test` holds the visible pool at the 40 cap; `shop_sign_test`
  walks every sign in two districts and fails on a trade with no shape, a board that takes a
  neighbour's line, a name that is not its own, or a long parade where every sign is one shape;
  `arabic_shaping_test` checks the shaped Arabic; `quality_test` checks all 52,256 street-facing
  elevations carry four features or more; `furniture_test` checks every street carries four
  pieces per 100 m; `shop_hours_test` checks the hours are data. `dressing_test`,
  `dressing_placement_test`, `facade_dressing_test` and `roof_dressing_test` cover the props and
  the wiring that reads a district's props list.
- [x] **3.9 Depots and trains that run.** Deliverable: the depot stations built as depots,
  and trains that move along the alignment at the published counts and headways, stopping at
  platforms and standing in the depot between runs. Owns: `scripts/metro/train_service.gd`,
  `data/metro/fleet.json`. Done when: every line carries the number of trains the headway in
  `docs/METRO.md` needs, they run in the right direction on the right track, and none of them
  overtakes another.
  Depots, yards and the fleet are asserted in `tests/depot_test.gd` and `tests/train_test.gd`: five
  depots with stabling roads, the published sets and spares per line, one track per direction, no set
  passing the one ahead, a stop at every platform, and the whole fleet standing in the yard at 03:00.
- [x] **3.10 Map screen from generated data.** Deliverable: one map drawn from the road graph
  and the metro data, not hand-authored, with the minimap and the route line from PLAN 5.8.
  Owns: `scripts/ui/map_screen.gd`, `scripts/ui/minimap.gd`, `scripts/ui/line_strip.gd`,
  `scripts/ui/station_finder.gd`. Done when: the map matches the streets the player drives and
  lists all 89 stations in line order.
  Builds: the page opens with the player's own position and heading on it rather than a map of
  a city with nobody in it, and a strip along the bottom draws the line he is nearest, so the
  stations ahead read without opening a second page (0e84dcc, `tests/line_strip_test.gd`); the
  finder answers the nearest entrance, the lines it serves and the next train from the same
  timetable the trains run.

- [x] **3.11 The plinth's top edge reads as a line, not a staircase.** Done when, in the pavement
  frame (camera at 1.7 m eye height on the pavement beside the return, looking along the band, the
  frame rendered at 4x), no run of the plinth's top edge more than two pixels wide shows a tonal
  step of more than two levels between neighbouring columns, measured on the rendered frame; and the
  same measurement taken square on to the band, from the widest corridor that fits a camera, shows no
  such run either. The band is `facade.gd`'s `elif not shopfront` and `corner_band` branch: 1.2 m at
  `plinth_proud`, 0.002 m, with the hairline on its top edge. The frame and the numbers that come off
  it are printed by `scripts/dev/plinth_edge.gd`.
  Measured, 19 December: `tests/plinth_edge_test.gd` asserts the rule on the boxes that draw the
  edge rather than on a picture of it. For every corner band the facade builds in Ain Shams and El
  Marg - 538 and 699 of them - it runs `dress_lot` for the lot, takes the band's own boxes, and
  walks the top of the plinth along its length every 2 cm: the highest box covering each point of
  the edge, in the plinth's stack and not the wall behind it. The bar is the box's tonal one with
  the picture taken out, since a step in the rendered edge is a step in the geometry that draws it:
  no point may sit more than a millimetre off the point beside it, and no run wider than two points
  may sit off the band's own height. Worst step 0.0000 m on every band in both districts, longest
  run 0, and every band is built along its whole length with no point lacking a box.
  Two different things are true here and neither stands in for the other. The geometry is proven:
  the plinth is level along its edge, and the test asserts it. The rendered appearance is evidenced,
  not asserted: the frames from `scripts/dev/plinth_edge.gd` are kept, and they are what a person
  looks at to see that the edge reads as a continuous line. That probe builds the frame the box
  names, projects the band's own top face into the frame's pixels, and draws its trace back onto
  the picture, so the edge and the trace can be compared by eye. No test asserts the rendered
  edge's continuity, and a green on the geometry is not a green on the picture: the pixel trace is
  not asserted anywhere, because beside a window or a floor junction it can step onto a
  neighbouring feature for a column or two without the rendered edge having moved. If the rendered
  edge ever needs a bar of its own, it is a new test and a new measurement, not this one.

**Gate (end of phase).** Every district driven end to end at top speed with the frame budget held and no holes, and the per-chunk budgets in PLAN 12 measured by `tests/budget_test.gd` and recorded in `docs/PERF.md`. Every street-facing building passes the facade and furniture rules in PLAN 10.5. The map screen lists all 89 stations in line order and each sits in the right district. The metro alignment and the road graph agree at every station entrance. Trains run on all three lines at the published counts.

**The gate, clause by clause.** Read off the suite at the phase close, not off the markers above. A row reads met only when a green test asserts it; the one row that is not met says what it needs.

| Gate clause | Proving check | State | Evidence |
| --- | --- | --- | --- |
| Per-chunk and per-frame budgets measured and recorded | `budget_test`, `chunk_test`, and `docs/PERF.md` | met | the ring and the per-district table are in `docs/PERF.md`, with the chunk count of every district and the heaviest chunk in each; the rebuild time is asserted as a ratio to a same-run calibration, because an absolute rebuild time on an unknown machine measures the machine |
| Every street-facing building passes the facade rule | `quality_test` | met | every street-facing elevation the world builds carries four of the listed features or more, and the shortest carries seven; returns between two frontages carry a base line and true flanks carry none (`return_test`) |
| Every street-facing building passes the furniture rule | `furniture_test` | met | every street dressed to four pieces per 100 m, a share of them lit at night, none standing in a carriageway, and the streets too narrow for a lamp post given none |
| Shop names render shaped Arabic, 40 visible at most | `signs_test`, `shop_sign_test`, `arabic_shaping_test` | met | Arabic joins and shapes with the Cairo font; the pool of shown names holds its cap and fills with every board in range; each sign is shaped by its trade, clears head height and takes no more frontage than it has |
| Shop hours are data | `shop_hours_test` | met | the hours come from `data/time/shop_hours.json` and drive the lit shopfronts |
| The map screen lists all 89 stations in line order | `map_test` | met | 89 stations on three lines, 35 / 20 / 34, each line in its own file's order, starting at New El Marg |
| Every station sits in the right district | `station_positions_test`, `station_districts_test` | met | 89 stations, every one with a position and a district, and every position inside written ground |
| The alignment and the road graph agree at every station entrance | `station_test`, `metro_test`, `metro_levels_test` | met | every station entrance reaches a junction a vehicle can drive to, no footprint stands on a carriageway, no two footprints overlap; the Shubra deck stands 9.0 m over the street on eight piers with one portal, and nothing is drawn at the surface over the tunnelled stretch |
| Trains run on all three lines at the published counts | `train_test`, `metro_driver_test` | met | the sets each line needs are recomputed from the timetable on every run, no set passes the one ahead, every platform is stopped at, and the whole fleet is in the yard at 03:00 |
| Every district driven end to end at top speed, no holes | `hole_test`, `chunk_test`, `drive_test` | met | every district driven corner to corner at 23.6 m a second, the full ring never missing a chunk for more than four frames, nothing built beyond the outer ring |
| The slowest chunk rebuilds in 3 ms on the phone the game ships to | a phone-only check | **not met** | the machine here cannot stand in for it: no mobile GPU, no thermal throttle, no phone CPU. What the phone has to show is in 3.4 and in `docs/PERF.md` |

**What the suite needs to run at all.** After a merge that brings in a script the editor has not imported, run `godot --headless --path . --import` first: without it `CityView` fails to load and every test that loads a district fails on `Identifier StreetNames not declared`, which reads like a broken world and is a missing import. `tests/world_build_test.gd` builds the whole world twice and needs more than two minutes of CPU, which is more than one command gets on the one-core gate box: it was run from a clean worktree with nothing else on the machine, and every other test was run on the same head. The two frame tests need a display and run under `xvfb-run`; under `--headless` their texture is null and they turn until their wall-clock limit, which reads exactly like a hang and is why `scripts/check_suite.sh` names them.

## Phase 4 — The clock, traffic, people and the timetable

**Boxes: 11, of which 11 done.** Counted from the boxes below, not typed beside them. Two extras
that the boxes name as future work are recorded rather than left as an open account: a modelled
body per vehicle kind, which 4.2 builds from each kind's own spec until the models land, and the
honk itself, which 4.7 leaves to 7.1 and which is synthesized today. Neither is part of a box's
done-when and neither holds the phase.

Goal: the city keeps the hour, moves, and runs its trains to a real timetable rather than on a
loop.

**Every box below is met by the test it names**, and the measurement each one turned on is written in the box rather than in a second table. What the phase cannot settle from here is the phone and the eye, and the two boxes that need them say so.

- [x] **4.1 The day and its light.** Deliverable: a 24 hour game clock, one real hour long,
  driving the sun, the sky, the fog, the street lights, the shop lights, the headlights and the
  lit windows, with a setting that locks the clock to the phone's local time. Owns:
  `scripts/time/clock.gd`, `scripts/time/sky.gd`, `scripts/time/city_lights.gd`,
  `scripts/life/city_life.gd`, `data/time/city_life.json`. Done when: noon, sunset and 22:00
  look like three different hours of the same street, the clock survives a save and a resume in
  both modes, the density and shop hour tables are data the rest of the game reads, and the
  frame budget holds at night as well as at noon.
  Builds: the clock and its two modes (one game day is one real hour, and the device mode
  follows the phone), a sun placed from 30.04 north at the equinox declination with a moon at
  night, sky, ambient and fog keyed to eleven hours, shadows only while the sun is up, lamp
  posts, lit windows from the facade data, lit shop signs from the shop hours, headlights on
  the player's vehicle, the half-hour density curve, and the clock in the save in both modes.
  Measured: `clock_test` (a day is 3600 real seconds, an hour 150, device mode starts at the
  device's time), `sky_test` (Cairo's 30.04 north, the sun on the horizon at 06:00 and 18:00,
  noon at 59.96 degrees), `lights_test` (lights on at 18:20, headlights off at noon, the night
  is four draw calls), `weather_test` (four weathers, no rain, the same seed gives the same
  weather). The light itself is a frame now: noon, sunset and 22:00 of the same street are
  shot by `scripts/dev/hour_street_shot.gd` and the three are different pictures.
- [x] **4.2 Lane following and car following.** Deliverable: cars that drive the graph, keep
  gaps and brake for leaders. Owns: `scripts/life/traffic_agent.gd`, `scripts/life/street_life.gd`.
  Done when: 30 cars run for ten minutes with no deadlock and no pile-up.
  Builds: cars on rails over the road graph, one lane per direction, a gap measured in metres of
  the lane ahead, a junction yield with patience, spawn and despawn to the half-hour count, and
  60 pedestrians on the pavement. Measured by `street_life_test` over ten simulated minutes of
  the morning rush: 30 cars and 60 people, every car covered at least 120 m (worst 1954 m),
  closest pair 4.9 m, worst stop 2.4 s, no deadlock and no pile-up. The body a car is drawn with
  was a placeholder in phase 4 and the hero vehicles and the traffic silhouettes landed in 6.3;
  that is where the model is recorded, not here.
- [x] **4.3 Junctions and traffic lights.** Deliverable: yielding and a simple light cycle at
  major junctions. Owns: `scripts/agents/junction_controller.gd`. Done when: no car crosses a
  red light in a 10 minute simulation.
  Builds: traffic light heads, vehicle and pedestrian, that match the light traffic obeys.
  Measured by `junction_test`: 1603 crossings of a controlled junction, 0 on a light that was
  not their own, 7356 car-steps held at a red, and every car still got somewhere (worst 2655 m
  in ten minutes).
- [x] **4.4 Pedestrians and station crowds.** Deliverable: people on sidewalks crossing at
  marked points, and a crowd that swells at a station entrance when a train is due. Owns:
  `scripts/life/pedestrian_agent.gd`, `scripts/life/station_crowd.gd`. Done when: 60
  pedestrians run without leaving the pavement except to cross, a crowd peaks within the
  minute before a scheduled arrival, and the count follows the half hour curve in
  `data/time/density.json` rather than a fixed number.
  Builds: pedestrians (men, women in hijab, women without, children, elderly),
  schoolchildren in groups, and station crowds.
  Measured: 60 people on the pavement, 190 crossings at junctions, 0 crossings on a red, and the
  wait happening 5.6 m off the centreline (`street_life_test`); the crowd at a station by
  `station_crowd_test`.
- [x] **4.5 The metro timetable.** Deliverable: services per line, headway by time of day,
  dwell times, first and last trains, and the two western legs of Line 3 at half the trunk
  frequency. Owns: `scripts/metro/timetable.gd`, `data/time/metro_service.json`. Done when: the
  timetable reproduces the headways in `docs/METRO.md` for a full in-game day, first and last
  trains included, and the 01:00 to 05:00 shutdown is a state the job system respects.
  Builds: first and last departures, a headway per band, the west legs at half the trunk
  frequency, a full day of departures from the table, and the shutdown as a state the job
  system obeys.
  Measured by `timetable_test` against `docs/METRO.md`: every band reproduces the operator's
  figure, the formations are 9, 8 and 8 cars, nothing leaves between the last train and the
  first, and the two western legs each run their own list (98 against 98) with `train_test`
  measuring their 4.5 minute interleave at Kit-Kat.
- [x] **4.6 Trains as agents.** Deliverable: the trains that ship in 3.9 given a driver: they
  stop, dwell, load and unload, in the 9-car and 8-car formations of each line, and never
  overtake. Owns: `scripts/metro/train_agent.gd`. Done when: a train cannot catch the one
  ahead, and a blocked train delays the queue behind it.
  Measured by `train_agent_test`: the follower never closes (295.4 m clear, 147.7 m with the
  leader held), a held set costs the queue behind it 138 s, and no set ever passes the one
  ahead.
- [x] **4.7 Honks, near misses, collision consequences.** Deliverable: audio and reputation
  reactions to how you drive. Owns: `scripts/agents/traffic_reactions.gd`. Done when: a near
  miss and a hit produce different, visible consequences.
  Measured by `traffic_reactions_test`: a near miss at a metre and a half is counted on its own,
  a hit takes reputation from -5 to -7, a held-up car honks, and the report reads 1 hit, 1 near
  miss, 3 honks and 0.3456 damage. The honk's own sound belongs to 7.1 and is synthesized.
- [x] **4.8 Spawn and despawn budget.** Deliverable: cars, people and trains that exist only
  inside the detail ring, recycled from a pool. Owns: `scripts/agents/agent_pool.gd`. Done
  when: the agent count stays inside budget for a full shift at top speed.
  Measured by `agent_pool_test`: 12618 samples of a full shift at top speed, 0 over the frame
  budget, at most 90 alive inside the cap, 57 objects built for 90 concurrent and 732 handed
  back out.
  Pedestrians keep to one pavement, measured off the street's own direction, and cross only at junctions, walking the carriageway between the kerbs; where a junction has a light they wait for it. The crossing point is a junction of three arms or more, and the walk signal comes from the junction controller.

Merged to main as 3fa8cb7: the clock, the sky, the city life and the timetable are on main
and the branch is gone. What each entry still lists as Left is the work that continues in
phase 4.

- [x] **4.9 On foot.** Deliverable: the player out of the vehicle, walking the street and the
station hall, and back in at the driver's door. Owns: `scripts/life/walker.gd`, `scripts/main.gd`
for the handoff. Done when: the player steps out at the parked position, walks to a door on the
published list and gets back in at the driver's door, with the camera on the same body throughout.
  Builds: the walking body against the chunk collision, the in-vehicle, on-foot and at-door states
  and the handoff between them, and the interact prompt over doors and the pickup zone. The chase
  rig gives way to a shoulder rig on the same body, and the save carries whether the player is in
  the vehicle or on foot.
  Measured by `walker_test`: in the vehicle the body rides at the seat, walking settles at
  1.3 m/s and sprinting at 2.4, a wall stops him at the capsule radius, a 25 cm kerb is a step,
  the door inside its radius is the one offered, the prompt opens it, and he gets in at the
  driver's door.

- [x] **4.10 Station crowds.** Deliverable: a crowd that swells at a station entrance when a train
  is due and empties when it leaves. Owns: `scripts/life/station_crowd.gd`. Done when: the crowd
  peaks within the minute before a scheduled arrival, the count follows the half hour curve in
  `data/time/density.json`, and no station holds more than 40 people at peak inside the 4.8
  budget. Builds: origins and destinations at street, concourse and platform, the gate line as the
  way through, boarding on dwell, two MultiMeshes and no bodies but the player's.
  The crowd owns the people inside a station and the street owns the people on the pavement, and neither computes the other's number: both read `data/time/density.json` through `DensityCurve`, so there is one curve in the game and never a second.
  Found on 9 December: `StationCrowdView` was written and tested and built by nothing in the
  game, so its numbers were true of the node and not of a session. Closed on 18 December: the
  application root builds one `StationCrowd` over the stations the alignment actually placed, one
  `StationCrowdView` per station, stepped twice a second against the city's own clock
  (`f08e51c`). `tests/station_crowd_wired_test.gd` boots the real scene and checks one view per
  station, 80 people at the morning rush against 72 at midday, nothing at 03:00 when the line is
  shut, and two draw calls a station with no bodies; `station_crowd_test` holds the node itself,
  where at the rush all five stations are full with 200 people, 960 triangles, 10 draw calls and
  0 bodies.

**Gate (end of phase).** A full in-game day watched on all three lines, the light crossing the sky from dawn to the quiet hours: first and last departures at the published times, peak and off-peak headways matching the figures in this plan, no train catching another, station crowds peaking at the right hours, 30 cars and 60 pedestrians running ten minutes with no deadlock.

**The observation is his.** The watch-through is the owner's to make, and he has taken it. Everything the day contains that a test can hold is held by one: `timetable_test` for the first and last departures and the headways by band, `train_test` and `train_agent_test` for the counts and for no set catching the one ahead, `station_crowd_test` and `station_crowd_wired_test` for the crowds peaking before an arrival and for the crowd being in the running scene at all, `street_life_test` for 30 cars and 60 people over ten minutes with no deadlock, `clock_test` and `sky_test` for the day's length and the sun's path.

- [x] **4.11 Sun shadows that do not stair-step.** Deliverable: a shadow edge whose step at ten
  metres is at most one screen pixel. Owns: `scripts/time/sky.gd`, `project.godot`. Done when: at
  10 m from the camera on a sunlit pavement the edge's stair step is at most one screen pixel,
  measured the same way the 2.7 was, with a before and after frame at the same camera and the same
  game hour. The measurement is the done-when, not the picture.
  Measured, 9 December on `6e07178`: the row above is the measurement, and the frames settle what the
  numbers cannot: at the worst hour the edge is hard with no visible step. A 512 atlas over the same
  reach moves p90 from 0.39 to 0.65 px and the residual to 0.97 px. A 400 m reach takes the residual to
  1.67 px against the shipped 0.66 on the unrolled rig, the strongest degradation any lever produced,
  and with the roll the reach stops being a usable lever: the frame differs from the shipped one on
  about one pixel in a hundred and yields no station the rig can read. No rig we can build produces a
  two-pixel staircase, because the sampler interpolates between texels. That
  is a finding about the Compatibility renderer rather than a property of this city: 29.3 mm per texel
  bounds the texel, not the rendered edge, which is why the 2.7 px prediction and the render disagree.
  A pass line, if one is ever wanted, comes from a pair of frames a person judges side by side, not
  from a threshold chosen to make a table pass.

## Phase 5 — Economy, fares and progression

**Boxes: 8, of which 8 done, 0 open and 0 not started.** Counted from the boxes below, not typed beside them.

Goal: a reason to keep driving past the first hour, with the metro as a route you pay for.

**Every box below is met by the test it names**, and the number the box turned on is written in the box. The economy's rates are data in `data/economy.json` with the reasoning beside each one, and the measured hour is in `docs/PERF.md`.

- [x] **5.1 Job generator v2.** Deliverable: cargo types, distances, time windows, multi
  drop, orders that fit or do not fit a given vehicle, and two-leg orders written as pickup,
  metro, drop-off. Owns: `scripts/jobs/job_system.gd`, `data/cargo.json`. Done when: 500
  generated jobs contain no impossible order and every two-leg order is cheaper than driving
  it in one leg.
  Builds: the generator swept over 630 generated jobs, 210 of them multi-drop and 115 two-leg,
  in 13,056 checks with no failure: no order with a load over the vehicle's slots, a distance
  outside its clamp, a node off the graph, or a two-leg order that costs more than driving it
  in one leg (`tests/job_sweep_test.gd`).
- [x] **5.2 Payout formula and balance pass.** Deliverable: the formula in the plan, tuned so
  an hour of clean driving pays for a repair and a tank. Owns:
  `scripts/economy/payout.gd`, `scripts/economy/earnings_sim.gd`, `data/economy.json`. Done
  when: a scripted one hour simulation lands inside the target earnings band, which is derived
  in `docs/PLAN.md` section 8.
  Builds: the formula as pure functions over `data/economy.json`, the band derived from the
  sinks and the vehicle ladder, and a scripted hour driven through the real job generator that
  lands inside it. The band and the hour are in `docs/PLAN.md` section 8 and `docs/PERF.md`. The wiring step is closed:
  `scripts/core/balance.gd` no longer holds a phase 1 copy of anything, `Balance.quote`
  delegates to `Payout.quote` and `Balance.repair_cost` to `Payout.repair_cost`, so the number
  the HUD shows and the number the workshop charges are one number.
- [x] **5.3 Fuel, refuel, repairs, health.** Deliverable: petrol stations, refuelling, a
  workshop, repair pricing. Owns: `scripts/core/vehicle_condition.gd`; the petrol stations
  themselves are placed by the generator and drawn by `scripts/world/city_view.gd`. Done when: running dry is possible and recoverable.
  Builds: `scripts/core/vehicle_condition.gd` with 36 checks: a tow always happens and is
  charged up to the balance so the player is never stuck, a dry tank is towed to a station and
  filled there, the tow is the only bill because fuel is charged off the payout, and a repair
  that cannot be paid in full comes back only as far as it was paid for. The HUD's repair
  quote is the workshop's own price, and both call sites are in the running game:
  `_towed_if_stranded()` in `scripts/main.gd` calls `VehicleCondition.tow` when the tank is dry or
  the body is past repair, and the repair key calls `VehicleCondition.repair` and reads its bill.
- [x] **5.4 Upgrades and vehicle purchase.** Deliverable: engine, tyres, rack, suspension,
  and buying the motorcycle and the microbus. Owns: `scripts/ui/garage.gd`,
  `data/upgrades.json`, `scripts/progression/upgrades.gd`. Done when: an upgrade measurably
  changes the driving numbers.
  Builds: the four upgrades, three levels each, their prices and what each level does to a
  spec, as data plus a pure function that returns the upgraded spec; the garage screen that
  sells them; and the vehicle purchase in `scripts/progression/vehicle_shop.gd`, which checks
  the balance first, refuses with the amount missing, spends the price at the press and adds
  the vehicle to the saved yard.
  Measured: the spec the game drives is the upgraded one, a purchase that cannot be paid for
  changes nothing, and an old save loads owning the vehicle it was driving
  (`upgrade_levels_test`, `vehicle_shop_test`, `garage_screen_test`, `garage_test`). The phase 5 garage is `scripts/ui/garage_screen.gd`, which
  shows the vehicles, their upgrades and their condition in one surface; the picker in
  `scripts/ui/garage.gd` is the debug door behind `MASHWAR_SHOW_GARAGE`. `scripts/main.gd` mounts it
  on G with the state, one `UpgradeLevels`, the vehicle ids from `VehicleSpec.ids()` and its
  `chosen(vehicle_id)` signal connected to `_on_vehicle_chosen`, which is the mounting
  `tests/garage_mount_test.gd` reproduces.
- [x] **5.5 Metro tickets, fares and two-leg jobs.** Deliverable: a ticket priced by the published tariff, bought at the window and spent at the
  gate, parking at the station, and the journey planner the player sees when a job has two legs.
  Owns: `scripts/economy/fares.gd`, `scripts/ui/journey_planner.gd`. Done when: a two-leg job
  completes, pays correctly with the ticket bought and no distance money for the ride, and the
  clock keeps running through the ride.
  Builds: the published fare and a ticket for a journey rather than for a ride: it is bought at
  a machine in the concourse or from the clerk at the window, covers up to the number of
  stations it was bought for, is used at two gates, and a journey that runs past its cover is
  refused at the exit gate with the excess bought at the window (`scripts/economy/metro_ticket.gd`,
  `tests/ticket_office_test.gd`, `tests/metro_ticket_test.gd`). The money leaves the wallet at
  the window and nowhere else, which is what keeps a day's summary equal to the change in the
  wallet. The card the plan once described is not in the game: `data/economy.json` records that
  decision under `metro_ticket.card_not_modelled`, because the game sells a ticket and a stored
  balance would be a second place for the money to live.
  Measured by `fares_test`: a ride is worth 2.09 times driving the same job per hour, inside the
  2.5 that would make the metro the only route, and a short job pays better driven, 35.41
  against 48.71. Both directions are asserted, because a comparison that always picks the metro
  is not a decision.
- [x] **5.6 Reputation, district unlocks, shifts.** Deliverable: per-district reputation,
  gates in the order the metro reaches each district, and the shift structure with an end of
  day summary. Owns: `scripts/progression/reputation.gd`, `scripts/progression/shift.gd`,
  `scripts/progression/day_summary.gd`, `scripts/progression/day_summary.tscn`. Done when:
  reputation moves in both directions and gates actually
  block.
  Builds: reputation in both directions per district, the gates at D-013's thresholds counting
  the total, the shift ledger whose summary adds up to the change in the wallet, and the end of
  day screen as a scene of its own, filled from the ledger and checked against it. The gate
  order comes from the metro: the seven authored districts are the spine with their authored
  numbers, every district the lines bring joins the group of the furthest-along anchor the line
  has reached, and a district with no authored gate and no station is held at the highest
  authored gate rather than let in. The cost of that choice is written into
  `scripts/progression/reputation.gd`, and the end of the day opens the screen from the running
  game: the night path in `scripts/main.gd` calls `DaySummary.open` with the summary the shift
  ledger produced.
- [x] **5.7 Save v2 with migration and stats.** Deliverable: versioned save holding money, reputation and the metro ticket, migration from v1,
  lifetime stats screen. Owns: `scripts/core/save_system.gd`, `scripts/progression/save_v2.gd`.
  Done when: a v1 save loads into v2 with money, reputation and the metro ticket intact.
  Builds: the version 2 payload and its migration, with the wallet, the ticket, the reputation
  ledger, the day's ledger and the vehicles the player owns, and the stats screen that reads
  the ledger for every total.
- [x] **5.8 The home and the night's rest.** Deliverable: an address the player drives to, parks
at, walks into, sleeps in and wakes at, with the vehicle still where he left it. Owns:
`scripts/life/home.gd`, `scripts/progression/shift.gd` for the rest sequence. Done when: resting
at home ends the shift, folds the day into the lifetime totals and opens the summary, and the
vehicle is at the same kerb when the next day starts.
  Builds: the address the day's rent is charged for, the rest sequence with
  `Lifetime.fold(Shift.day_end_summary())` between the summary and `Shift.start`, the parking
  record and the save section, all checked in `tests/home_test.gd` (71 checks). The house and the
  door are world work and are drawn, and `Home.rest()` is called from the running game: standing
  inside the address's range and resting runs the sequence, and the refusal to rest twice in one
  day is held in `scripts/main.gd`.

**Gate (end of phase).** A scripted hour of clean driving lands inside the earnings band in the
tuk-tuk, and the same harness runs it in the other two vehicles. A two-leg job is accepted, ridden
and delivered, with the ticket bought at a machine or the window, the fare charged once, and the
clock running through the ride. Reputation moves in both directions and a district gate actually
blocks. A version 1 save loads into version 2 with the money, the reputation and the ticket intact.
The day ends with a summary whose arithmetic is the change in the wallet. The APK installs.

**What holds it.** `economy_test` for the hour and the formula, `fares_test` for the two-leg
comparison in both directions, `ticket_office_test` and `metro_ticket_test` for the ticket, the
gates and the excess fare, `progression_test` for reputation and the gates, `save_v2` and its test
for the migration, and `summary_test` for the end of day. The hour's number is in `docs/PERF.md`.

**The observation is his.** Whether the money feels right in the hand is a play test, and it is the
one thing here that no test holds.

## Phase 6 — The world's assets, light and weather

**Boxes: 10, of which 10 done, 0 open and 0 not started.** Counted from the boxes below, not typed beside them.

- [x] **6.1 Asset import pipeline.** Deliverable: glTF import with scale, pivot, LOD and
  compression conventions, plus the credits check. Owns: `scripts/import/`,
  `scripts/check_assets.sh`, `CREDITS.md`. Done when: dropping a `.glb` in produces a
  correctly scaled model and the build fails if credits are missing.
  Builds: `scripts/import/asset_rules.gd` holds the conventions as code - the size band per
  category, the pivot on the ground and centred, the LOD ladder at 70 per cent a step, no Draco,
  the texture ceiling per band, the triangle ceiling per band with its reason, and the materials
  a band may use - and `asset_import.gd` measures every shipped model against them and every file
  under `assets/` against `CREDITS.md`. The gate is `scripts/check_assets.sh`: it refuses to pass
  when a file is uncredited (it exited 1 on 47 of them at `5444271`) and it fails a model the
  loader cannot open, so "correctly scaled" is a measurement and not an opinion. Green at
  `d6d0767`: 102 files under `assets/`, 28 models, 0 uncredited, 0 faults, and the gate's own
  steps report 154 checks in `asset_import_test`, 42 in `vehicle_model_bounds_test` and 51 in
  `wheel_contact_test`. The material ceiling is per band rather than flat: four for what the
  dressing places by the hundred, six for a hero vehicle or a train car, where a surface is a
  draw call once in the frame rather than once per instance.
- [x] **6.2 Building and prop replacement.** Deliverable: real facades, shopfronts, street
  furniture, replacing block-out geometry archetype by archetype. Owns:
  `assets/models/buildings/`, `assets/models/props/`. Done when: no block-out box is visible
  in the detail ring.
  The block-out boxes are gone archetype by archetype rather than all at once, and the last two
  were the garage and the station marker: `tests/landmark_test.gd` is the test that says so, and
  it asserts what makes each a building rather than a coloured box - walls, a roof, a door and a
  sign for the garage, a thin roof on columns and a fascia in the line's colour for the station.
  What replaced the rest is procedural rather than imported: `scripts/world/facade.gd` and
  `building_archetypes.gd` build walls, windows, balconies and roofs per archetype,
  `shop_signs.gd` and `sign_shapes.gd` the shopfronts, `furniture.gd` and
  `street_dressing.gd` the pavement, and `roof_props.gd` the roofs. `assets/models/buildings/`
  is therefore not where the buildings live, and saying so is more honest than an empty folder
  that the box's "owns" line implies; the props are in `assets/models/props/`, 24 of them, held
  to the conventions by `tests/asset_import_test.gd` (170 checks) and placed by
  `tests/dressing_placement_test.gd` and `tests/dressing_test.gd`.
  The frame evidence is `docs/screenshots/`: seven districts at street level, each with facades,
  shopfronts, awnings, signage, lamp posts and pavement furniture, and no bare box standing in
  for a building.
  Builds the rest of the world content list in PLAN 10.2: streetlights, utility poles and
  cables, bins and skips, rubbish piles, bollards and barriers, minibus shelters, kiosks,
  ATMs, sabils and zeer, gas cylinders, scaffolding, street cats, street dogs, pigeon coops,
  cafe furniture, food carts, tea sellers, juice stands, hand carts, donkey carts, market
  stalls, potholes, standing water, manholes and grates, sand at the kerb, tyre marks,
  rooftop sheds, staircase doors and building numbers, graffiti and posters, planters, weeds
  and birds.
- [x] **6.3 Hero vehicles and characters.** Deliverable: semi-realistic motorcycle, tuk-tuk
  and microbus, and people with animation. Owns: `assets/models/vehicles/`,
  `assets/models/characters/`. Done when: the three vehicles read at a glance and the
  wheels sit on the ground at every suspension travel.
  Builds: the three hero vehicles at real proportions, the player character, and the
  animated pedestrian and vendor set that replaces the phase 4 placeholders.
  State today: the three models are built by `scripts/dev/build_vehicles.gd` and the game
  draws them (`3934c01`), so what the player drives is no longer a placeholder box. They do
  not yet read at a glance, because the shapes are crude and the body pass is what fixes
  that. Measured on `3e24cfd` by `scripts/dev/draw_call_probe.gd`, the same district and
  the same chase camera with and without the models: tuk-tuk 95 to 145 draw calls, microbus
  106 to 183, motorcycle 89 to 109, the vehicle's own meshes 5 to 30, 35 and 15. The worst
  case, 183, is inside the 220 the frame budget allows and leaves 37 of headroom, so a
  station at the rush is measured before the body pass adds more.
  Measured at the rush beside a station entrance, 30 cars and 60 people in the street and the
  camera at the spec's distance: tuk-tuk 113 to 173 draw calls, microbus 113 to 195,
  motorcycle 85 to 105, so the worst case is 195 of the 220 and the headroom there is 25.
  The station crowd is not in that scene, so this is not the worst case, and no figure for it
  is written here until one is measured.
  After the per-colour merge in `scripts/dev/build_vehicles.gd`, the same geometry as one surface
  per colour instead of one mesh per part, the same two scenes read: street 105 / 124 / 93 draw
  calls for tuk-tuk, microbus and motorcycle, the vehicle's own meshes 10, 12 and 7; and at the
  rush beside the station 125 / 132 / 89. The merge takes the worst case from 195 to 132 of the
  220, and the headroom at the rush station from 25 to 88.
  With `StationCrowdView` instantiated inside the probe, since it has no call site in the game,
  the same three read on `420130e`: microbus 132 without the crowd and 136 with it, the crowd
  being 2 views at the district's 2 stations drawing 80 people in 4 draw calls; the tuk-tuk and
  the motorcycle are unchanged at 125 and 89 because the station falls outside their frustum.
  So the worst frame this district produces is 136 of the 220, and the headroom at the rush
  station is 84. This is a probe scene holding one district's stations, not the 89 the game
  holds, so it bounds the crowd's cost per station rather than proving the whole network's.
  The body pass landed in four cuts: the tuk-tuk's screen frame (`d59802c`) and flat front
  (`219db02`), the microbus's grille and sliding door (`019bca5`), and the motorcycle's bars,
  mirrors and tail (`251154d`), all inside the collision box by `vehicle_model_bounds_test`'s
  42 checks. The tuk-tuk's driver door was the one piece still open here, and 6.4 answered it:
  the right-hand one, because the kit is a Bajaj assembled as designed for a country that keeps
  left.
  The people are real now, the player is not. `scripts/dev/build_characters.gd` builds a jointed pedestrian with
  a walk and an idle clip, and `scripts/dev/bake_walk_poses.gd` freezes those clips into still
  poses: eight phases of the walk and three of the idle, in three shirt colours, each one surface
  with its colours in the vertices. A person as a scene is 21 surfaces, so instancing the rig for
  the 96 people a street holds would be 2,016 draw calls; the baked poses draw the whole pavement
  in twenty-four, at 252 triangles a person. `street_life.gd` draws people from them, and the
  pose a person wears is their distance walked over the clip's own stride, so the feet move with
  the body. Measured on `ee2b1e1` at the rush beside a station entrance, 30 cars and 60 people:
  208 draw calls and 41,062 triangles, and 212 and 42,982 with the station crowd, against the
  frame's 220 and 800k.
  Vendors stand at four stalls on the wide streets near a district's middle (`c2938aa`): a
  counter with a canopy and two crates, drawn from the baked idle poses, placed once. The stall
  stands 2.6 m back from the edge so the counter is behind the line pedestrians walk on, and a
  person keeps 1.6 m from a stall when they spawn (`10aef64`).
  The player is not a placeholder either: `walker.gd` wears the same baked poses (`e6902cd`), the
  walk cycle at the distance he has covered and an idle clip when he stands, and the capsule is
  only the fallback for a tree where the bake has not run.
  A person waiting at a kerb for the light stands still. The crossing agent already knew who was
  waiting; the street drew them mid-stride anyway. They now wear the idle clip on the vendors'
  layers, in slots past the vendors, so the pavement costs the same 43 draw calls at the rush as
  it did before, and `street_life_test` asserts both the standing pose and the unchanged count
  (80 checks).
  The two pieces of polish this box left open — which tuk-tuk door, and whether anyone stands at
  a stall as a customer — were both closed in 6.4.
  **Done when: the three vehicles read at a glance and the wheels sit on the ground at every
  suspension travel.** The wheels are `tests/wheel_contact_test.gd` and
  `tests/vehicle_model_bounds_test.gd` (42 checks, the model inside its own collision box), and
  "at a glance" is the three frames in `docs/screenshots/`: `vehicle_tuk_tuk.png`,
  `vehicle_motorcycle.png` and `vehicle_microbus.png`, each rendered by
  `scripts/dev/drive_shot.gd` from the chase camera the game actually uses, on a real district
  street with the prop library standing in it. A tuk-tuk reads as a canopy over an open cab with
  three wheels, the motorcycle as a red bike with bars and mirrors, the microbus as a tall white
  van with a rear window: three different silhouettes at the distance the player sees them from.
  The people are `tests/character_poses_test.gd` (126 checks) and `tests/character_rig_test.gd`.
- [x] **6.4 Stations from licensed reference.** Deliverable: the station kit and the 84
  station files, each built from its register entry. Owns: `scripts/world/station_builder.gd`,
  `data/metro/station_kit.json`, `data/metro/stations/*.json`,
  `data/metro/station_depths.json`. Done when: every station has a register entry and no
  photograph ships in the APK.
  Builds: entrance canopy, stairs, signage, line colours, platforms, track bed, third rail,
  tunnel portals, viaduct piers, route boards, ticket gates and turnstiles, and the station
  kiosks and seating.
  The register is the station files themselves: each one carries the name it was derived from,
  its Arabic name, its coordinates and the derivation that produced it, and the depth of every
  platform is in `data/metro/station_depths.json` with a source URL per entry. There is no
  separate photograph register and no photograph in the project, which is the box's own
  condition rather than a gap.
  The interior is built too, and it is what a player walks through rather than looks at: a hall
  floor with its own tiled band, a coffered ceiling, the gate line and the ticket machines, the
  platform's ceiling, back wall and the shaft around its stair, the tactile strip on the platform
  lip, a bore for a tunnel station, and lighting from the station's own fittings rather than
  from the street above it (3d19cf6, b1c58b1, 69852d9, e748687, fa97a01, ef41058, 46e04d7).
  Progress: the 89 line stops are 84 stations, because an interchange stands on more than one
  line, and each of the 84 has its own file under `data/metro/stations/`; `station_files_test`
  holds the three places the roster lives - the station files, the line files and the geo data -
  to one another, so a name, an Arabic name, a coordinate or a position that drifts between them
  fails. No photograph ships: the project holds no photograph at all, and the only images in it
  are the fourteen renders in `docs/screenshots/`, which are ours. The two pieces of vehicle and
  street polish carried here from 6.3 are closed with it. **The tuk-tuk's door is the
  right-hand one**: the kit is a Bajaj, imported to Egypt knocked down and assembled as designed
  for a country that keeps left, so the driver sits on the kerb side here, and the model carries
  his door with a framed window and a handle on the right while the left side stays open the way
  a tok-tok is boarded from the pavement. That the assembled kit is not re-handed for Egypt is a
  reading of what knocked-down assembly is, not a line in a source. **Someone stands at every
  stall as a customer**: one per cart, at the end of the counter on the pavement and facing it,
  drawn from the same idle poses in slots past the waiting block, so the street still costs 43
  draw calls and 23,668 triangles.
- [x] **6.5 Trains.** Deliverable: the four generations of stock at their real proportions:
  the flat-fronted 5000 Series, the 1000 Series, the 6000 Series and the 7000 Series. Owns:
  `assets/models/trains/`. Done when: a player can tell the stock apart from the platform.
  The four are built as a cab car and a trailer each, `series_5000` to `series_7000`, and
  `docs/screenshots/stock_lineup.png` is one frame with all four side by side at the height a
  rider sees them from: the 5000 in cream and blue, the 1000 in grey and red, the 6000 in grey
  and light blue, the 7000 in white and green, and the pantograph on the 5000 and the 1000 only,
  which is what `scripts/metro/metro_stock.gd` says those two carry. They are told apart by
  livery, by length (22.1, 21.9, 17.6 and 19.8 m) and by the nose, which runs from the 5000's
  flat front to the 7000's 0.37 m rake. `tests/metro_train_visual_frames_test.gd` holds the
  envelope, the wheels on the rails, the doors sliding outward and the nine-car set on the rails
  (45 checks).
  Progress: four original cab and trailer pairs import as game assets. The live timetable draws
  a consist on each locally built surface or elevated segment, using one batch each for cabs,
  trailers and sliding doors. `metro_train_visual_frames_test` checks the imported meshes,
  movement, and that doors close when a set moves. The models' proportions are design estimates;
  verified manufacturer dimensions and a platform-side comparison of all four remain open.
  The set is a place you can be inside: the leading carriage is a node the player stands in, the
  open door is a threshold he walks through rather than a picture of a door, the cabin has its
  own skin, the platform rails are long enough to hold a whole set, and a passenger is carried in
  the carriage he boarded (a858a33, 1d3a3d7, d3f4759, 315b7a5, d8747f3, 3808abf, f5e76d0,
  639edcd, `tests/train_boarding_test.gd`, `tests/train_ride_test.gd`).
- [x] **6.6 Lighting polish.** Deliverable: baked ambient occlusion, the material response
  pass, and the final look of the sky, sun, fog and night lighting on top of the cycle that
  ships in 4.1. Owns: `scenes/main.tscn`, `scripts/time/sky.gd`, `assets/materials/`. Done
  when: noon and 22:00 look like different games, the night reads as lit rather than dark, and
  both hold the frame budget.
  The view was part of the pass: the camera draws to 480 m instead of 320, the blockout ring
  streams to 7x7 chunks instead of 5x5 so there is city to see at that distance, and the fog
  starts at 45 per cent of the view, saturates at 98 and takes the sky's own horizon colour, so
  the far plane is never a visible edge (7abcbbf, 67ab0ff). The frame got cheaper while the view
  grew by half, because the city's fixed pieces are batched and the shadow pass runs in two
  splits instead of redrawing every small object into the maps (09e8ef0); the numbers are in
  `docs/PERF.md`.
  Progress: the running scene uses one sky and sun instead of retaining the static daylight
  layer at night, and the night is lit rather than painted. The first night frame was grey soup
  with bright rectangles on it: the lamp heads were unshaded paint with nothing under them, so
  the street was a dark void with a few glowing windows, the road sat at an ambient of about
  0.09, and the headlights were level beams a metre off the tarmac. Now posts stand every 20 to
  25 m along a road edge instead of one per edge, so the pools along a street overlap; the
  nearest posts to the player carry a real omni (energy 6, range 24 m, no shadows) and are
  switched with the rest of the night, so the day pays nothing for them; the headlights aim five
  degrees down with four times the energy, so the road ahead of the tuk-tuk is lit by the tuk-tuk;
  and the night ambient lifts off near-black into the city's sodium warmth rather than a navy
  sky. The frames are shot by `scripts/dev/hour_street_shot.gd` at the same camera and clock:
  noon and 22:00 read as different games, and the night reads as a lit street. Both hold the
  budget: noon 207 draw calls and 445,262 triangles, 22:02 151 calls and 302,362 triangles, the
  lights being light nodes rather than draw calls. Ambient occlusion is the geometry's own: the
  project draws on the compatibility renderer, which has no SSAO, so a cavity is answered by its
  own unshaded material and a flat colour per face, which is the same answer the station
  interiors and shop cavities already use. `lights_test` now asks whether the nearest posts
  actually cast, by day and at 18:20, instead of only counting heads.
- [x] **6.7 Weather.** Deliverable: dust haze, dust and the khamsin, keyed to the hour and the
  district, with the far ring dropping out of sight in a storm. No rain: the reason is in PLAN
  10.3. Owns: `scripts/time/weather.gd`, `data/time/weather.json`. Done when: a khamsin day is
  recognisable from a screenshot and the haze costs no more than one quality step.
  Both halves are frames and numbers. `docs/screenshots/weather_khamsin.png` is the same
  street at 14:00 in the khamsin: the sky is the dust's yellow, the far end of the avenue is gone,
  and the near buildings and the traffic are still readable, which is what a person recognises a
  khamsin by. The cost is one quality step and no more: measured by
  `scripts/dev/weather_frame_probe.gd` on the same camera pose, clear runs 189 draw calls with the
  far ring at 480 m, haze 191 at 363 m and the khamsin 189 at 168 m. Two draw calls between the
  three, and the ring that drops is the one the haze is for. `tests/weather_test.gd` holds the
  table: four weathers, no rain, the weights a percentage, the khamsin occasional and its
  visibility at a third.
  Progress: the 14:00 khamsin is visibly ochre and lowers the camera's far plane from 320 m to
  112 m in the same lane. The matched clear/haze/khamsin capture in `docs/PERF.md` measures
  448 / 421 / 384 draw calls in software OpenGL. A mobile quality-tier run remains open.
- [x] **6.8 Consistency pass.** Deliverable: one palette, one material set, screenshot set
  in `docs/screenshots/`. Owns: `assets/materials/`. Done when: screenshots from all six
  districts look like one game.
  `docs/screenshots/` holds the set: the seven profile districts (`ain_shams`, `downtown`,
  `el_marg`, `heliopolis`, `matariya`, `nasr_city`, `shubra`), the three hero vehicles, the four
  generations of stock, and the same street in clear air, haze and the khamsin. The districts are
  rendered by `scripts/dev/district_street_gallery.gd` at one seed, one camera scale and one
  light, so the frames are comparable rather than seven different photographs; what changes
  between them is the district's own palette, lot depth and height, not the light, the sky or the
  material response. I looked at every one of them before it went in. The palette is the one the
  districts carry in `data/districts/*.json` and the material response is the one in
  `scripts/time/sky.gd`, so there is one of each rather than one per district.

- [x] **6.9 The station under the street.** Deliverable: every station built at the depth it
really sits at, underground, elevated or at grade, so the player walks down to a platform below
the street it serves or up to one above it. Owns: `scripts/world/station_builder.gd`,
`data/metro/station_depths.json`. Done when: every station's depth in the data file matches its
own source and the geometry puts the platform where the data says.
  Builds: the depth per station with a source per station, and the shafts, stairs, ramps and
  platform boxes that follow from it. The depth table is research that lands first and parks in
  the data before any geometry is built on it.
  Progress: `station_depth_register_test` matches source-register entries to the actual platform
  slabs for all 89 line stops, including the separate surface and elevated platforms at Cairo
  University, and it fails on any entry without a source URL, on a platform built at a different
  class from its entry, on a platform at the wrong height for that class, and on a platform with
  no slab to stand on. The register flags the Boulak El Dakrour source conflict and separates
  route-section inferences from station-specific evidence. The way down is a well cut through the
  concourse and the change hall floor, a flight with a nosing on every tread, and a shaft whose
  ceiling starts where someone on the steps has headroom under it, so the descent can be walked
  and shot from the head of the well. The walkthrough itself, ground to gate to platform, is
  6.10's, and it is where that proof lives.

- [x] **6.10 Through the station.** Deliverable: the way through a station at every station, from
the street entrance down to the platform and out again. Owns: `scripts/world/station_builder.gd`.
Done when: the player walks in at any station, puts a ticket in a machine, passes a gate, boards,
alights where he chose and walks out, and the gates and machines reach the walker as a published
list.
  Builds: the street entrance, the way down, the concourse, the gate line with its machines, the
  platform, the boarding edge and the exit, with the gates and machines carrying their collision
  and their interaction points and published by node id the way the doors are. What a machine
  takes, refuses and says is `MetroTicket`'s, and the machine calls it.
  Progress: the way through is walked, not looked at. `station_through_test` drives the walker on
  the station's own colliders: in from the pavement, a ticket bought at a published machine, the
  gate line opening on it, through the gap in the line, down the station's flight, onto the
  platform, into the open doorway, the doors shutting on him, 207 m along the line, and off where
  the set stands at the stop the ticket named. Every leg is a check, so it fails on whichever one
  stops working. Building it found the faults a camera cannot: the entrance had no floor under it,
  the first street step was taller than the walker can take, the gate line had no gap a body fits
  through, the hall's street side was open along its whole width, the platform stood a step above
  the floor and a metre beyond it with nothing joining the two, the ticket bank stood behind the
  gates, and a second set running past the platform shut the doorway the standing set had opened.
  The rail is the line's own path clipped to the district, so a district the line passes once
  through still carries it, and `station_rail_test` fails a district with a station and no rail
  (56 of 56 now draw it). The film of the path is the flow take delivered at 1:32, which is the
  one to watch; the walk itself is proven by the test rather than by a camera.

**Gate (end of phase).** No block-out box is visible in the detail ring. The three hero vehicles
read at a glance and their wheels sit on the ground at every suspension travel. A khamsin is
recognisable from a frame and costs no more than one quality step. Noon and 22:00 of the same street
are different games, the night reads as lit rather than dark, and both hold the frame budget. Every
station's platform sits at the depth its register entry gives, with a source for that entry. The
player walks in at any station, buys a ticket, passes a gate, rides and walks out, on the station's
own colliders. No photograph ships in the APK.

**What holds it.** `landmark_test` for the last two block-out boxes, `vehicle_model_bounds_test` and
`wheel_contact_test` for the vehicles, the three frames in `docs/screenshots/` for how they read,
`weather_test` and the matched weather frames for the khamsin's cost, `lights_test` and
`city_hours_frames_test` for the two hours, `station_depth_register_test` for all 89 line stops, and
`station_through_test` for the walk.

**The observation is his.** Whether the night is playable in a dark room and whether the station
feels like a station are his to say; the frames and the tests hold everything else.

## Phase 7 — Audio

**Boxes: 7, of which 1 done, 6 in progress and 0 not started.** Counted from the boxes below, not typed beside them.

Goal: the phone tells you what the vehicle is doing without looking.

**Gate (end of phase).** Every vehicle, station and action has a sound. No clipping on phone speakers. The audio bus costs under 2 ms in the profiler. Announcements and platform ambience are distinguishable with the screen off.

**The observation is his.** Three of the four gate criteria are a phone measurement and four of the
seven boxes end in an ear. They are the owner's to make and none of them can be closed from the repo.

**What the tree holds.** All seven sub-phases are built, wired and tested: `scripts/main.gd` builds
the six parts once (`_build_audio`) and connects the interface sounds and the station's to the
signals and presses the game already had, so the horn, the engine, the door, the hit, the ambience,
the traffic's horns, the train, the gate, the machine, the radio and his own footsteps are in the
running game rather than in a test only. The recordings are in: `data/audio/pack.json` is the
register of every one, 48 entries, each with its source page, its licence and what was done to it,
and all 48 files are on disk, `call.ogg` among them. Ten of them are marked `stand_in` because the
sound is not Cairo-specific, which is a cost rather than a task.

- [~] **7.1 Vehicle audio.** Deliverable: engine loops pitched by speed and load, tyre and
  skid, horn, one set per vehicle. Owns: `scripts/core/vehicle_audio.gd`,
  `data/audio/vehicles.json`. Done when: you can hear the load on the engine.
  Built: three engines pitched by speed and load, tyre, skid and a horn per kind, and the horn
  held from a key, a pad button and the on-screen button (`vehicle_audio_test`,
  `vehicle_engine_audio_test`, `vehicle_horn_audio_test`). The vehicle's own events are here too:
  the door when he gets in or out, the hit, and the load shifting in the back on a hard one
  (`vehicle_event_audio_test`). What remains: a listen on the phone.
- [~] **7.2 City ambience.** Deliverable: district ambience beds, positional traffic and crowd,
  the shopfront and cafe beds that follow the shop hours, and the five calls at the times in
  `data/time/calls.json`, each a one-shot with a distance falloff and a setting to turn it off.
  Owns: `scripts/core/ambience.gd`, `data/audio/ambience.json`, `data/time/calls.json`. Done
  when: districts sound different, and the city sounds like the hour it is.
  Built: seven district beds, crowd, traffic that follows the hour, five shopfront families, the
  five calls wired to their table with a falloff, the adhan recorded in Cairo and in the tree as
  `call.ogg`, and the horns of the traffic
  (`ambience_test`, `ambience_horn_test`). The pass-by voices are called from the traffic that
  owns them, which they were not: `StreetLife` hands the ambience the place of a car that passes
  and of a driver who has lost patience, and the ambience decides what that sounds like. What
  remains: a listen with the calls in and the screen off, which is his.
- [~] **7.3 Station and train audio.** Deliverable: platform ambience, the train arriving and
  leaving, doors, and the announcement chime. Owns: `scripts/metro/train_audio.gd`,
  `data/audio/metro.json`. Done when: a train can be heard approaching before it is visible.
  Built: the roll, the doors, the chime and the platform, placed by the station the set is at,
  with the metro stepped by the running game, and the gate line and the ticket machine on voices
  of their own (`train_audio_test`, `train_gate_audio_test`). What remains: a session on the
  phone, because "heard before it is seen" is an ear.
- [~] **7.4 UI and feedback audio.** Deliverable: job accept, pickup, delivery, payout, error,
  menu. Owns: `scripts/ui/ui_audio.gd`, `data/audio/ui.json`. Done when: every action has a
  sound and none are fatiguing.
  Built: eleven interface events, each with its recording and its generated tone under it, and
  the job signals in `main.gd` wired to them (`ui_audio_test`). The offer had a sound in the table
  and nothing playing it; it is wired now, and so are the refuel, the repair and the end of the
  day. What remains: "none are fatiguing" is an ear.
- [~] **7.5 Radio and music.** Deliverable: two in-game radio loops with a simple tuning UI.
  Owns: `scripts/ui/radio.gd`, `data/audio/radio.json`. Done when: radio is optional, cheap and
  does not fight the engine.
  Built: two stations, tellable apart by design, adopted from the settings and cycled from the
  button (`radio_test`). Both stations ship CC0 music, so shipping them is licensed and costs
  nothing; whether they are the music he wants is taste. What remains: that call.
- [~] **7.6 Mix and mobile compression.** Deliverable: buses, ducking, loudness target,
  compressed formats. Owns: `scripts/core/audio_director.gd`, `docs/PLAN.md` section 10.
  Done when: no clipping on phone speakers and the audio bus costs under 2 ms.
  Built: five buses, a high-pass at 150 Hz, the compressor with 10 dB of makeup and the limiter at
  -1.5 dBFS on Master, ducking that keeps the deeper of two overlapping ducks, and the formats the
  engine can decode (`audio_director_test`, `audio_pack_test`). The ceiling is measured rather than
  restated: the worst stack the game can reach leaves Master at -1.60 dBTP, and 6 dB hotter than the
  game can reach it still holds at -1.49 dBTP (`audio_mix_test`). What remains: nothing this machine
  can do, and a phone's own speaker is not a bus.
- [x] **7.7 The player on foot and the actions the six did not name.** Deliverable: the sounds a
  walking player makes and the station actions that had none. Owns:
  `scripts/core/footstep_audio.gd`, `data/audio/steps.json`, `scripts/life/street_life.gd`.
  Done when: every one of them is wired at the place the action happens, and a test shows it
  playing.
  Built: footsteps per metre walked rather than per second, three recordings with a wander in
  pitch and level, silent in the vehicle and standing still (`footstep_audio_test`); the door and
  the hit on the vehicle; the traffic's horns; the gate and the machine at the station; the
  interface events that had none. `audio_mix_test` holds the ceiling the whole of it lands under.

**The gate, criterion by criterion.**

| Criterion | State | Measured by |
| --- | --- | --- |
| Every vehicle, station and action has a sound | met: three vehicles with an engine, tyre, skid, horn, door, hit and load; eleven interface events plus the offer, the refuel, the repair and the day's end; five shopfronts; seven district beds; the traffic's pass-by and horn; the train's roll, doors and chime; the station's gate and machine; and the player's own footsteps | `vehicle_audio_test`, `vehicle_engine_audio_test`, `vehicle_horn_audio_test`, `vehicle_event_audio_test`, `footstep_audio_test`, `ui_audio_test`, `ambience_test`, `ambience_horn_test`, `train_audio_test`, `train_gate_audio_test`, `radio_test` |
| No clipping on phone speakers | met in the mix and measured: the worst stack the game can reach leaves Master at **-1.60 dBTP** and, driven 6 dB hotter than the game can reach, at **-1.49 dBTP**, both under the -1 dBTP ceiling; the band a phone speaker cannot move sits 6.9 dB under the rest. A phone speaker is not a bus, so its own distortion at volume is not measured | `audio_mix_test` |
| The audio bus under 2 ms in the profiler | measured: **0.19 ms per 1024-frame buffer** at twelve voices and 0.42 ms at forty-eight, from the mixer thread's own CPU time, on a single-core container; the mixer sustains 43,500 frames a second against the 44,100 it must produce | `scripts/dev/mix_probe.gd` with the thread sample recorded in `docs/PERF.md` |
| Announcements and platform ambience distinguishable with the screen off | the distinguishable half is met and measured: the call sits **6.8 dB above** the platform bed and its spectral centre is 2084 Hz against the bed's 1210 Hz. The screen-off half is **not achievable on this engine**: Godot 4.7 pauses the audio driver when an Android app loses focus, `AudioServer` has no setting for it (its properties are `bus_count`, `output_device`, `input_device` and `playback_speed_scale`), and keeping sound alive with the screen off would take a foreground service plus an engine or native change | `station_call_mix_test` for the mix; nothing for the screen, which is recorded in D-046 rather than claimed |

**The three decisions.**

1. **The adhan: decided, and in the tree.** A CC0 recording made in Cairo, at Al-Azhar Park: 64 s,
   mono 22.05 kHz, 354 KB, complete, high-passed at 25 Hz and levelled to the pack's one-shot peak.
   It is a call heard across a park with the city under it rather than a studio recitation, which is
   what makes it the place and not a sample. One file named `call.ogg` closes the five calls at once,
   and `call_<name>.ogg` wins over it for a call that wants its own recording, which is the dawn one.
   A switch that turns the calls off on their own belongs to the settings screen, and that screen is
   phase 8's, so it lands there.
2. **The seven district beds.** The generated beds were replaced by recorded ones from the pack, each
   matched by character rather than by neighbourhood and marked `stand_in` in the register. A bed
   that is really that street means recording it or buying it, and that is a cost rather than a task.
3. **The radio's music.** Two stations exist so the feature can be used and judged, and both are CC0
   music, so nothing about shipping them is a licensing question. Whether they are the right music
   is his ear, and original music is a cost rather than a task.

## Phase 8 — UI, onboarding, localisation

**Boxes: 7, of which 3 done, 4 in progress and 0 not started.** Counted from the boxes below, not typed beside them.

Goal: a stranger can install it and know what to do without being told.

**Gate (end of phase).** A fresh install completes the guided first delivery with no help. Arabic layout mirrored correctly with no clipped strings. The whole game played on a gamepad. The journey planner sends a two-leg job by the route the player would take.

**Every gate clause is measured.** Each of the four is closed by a named test, not by an opinion; the gate table below says which test measures which clause and what it counts. A clause no machine can measure is not written here as if it were one.

**What the tree holds.** Every screen the plan names is reachable from the game and back-navigable, including three that were built and tested and never opened by anything but a test: the title screen, the three-line network and the journey planner. The guide's prompts are on the road rather than in a function that does nothing. The accessibility choices are on the settings page and each one is wired to the thing it names. The content pass is done: `data/content/` carries the customer names, the customers' lines, a line per district and the credits, in both languages.

- [x] **8.1 Menus and screens.** Deliverable: main menu, garage, job board, map, pause,
  summary, settings. Owns: `scripts/ui/` — the router, the screens and the HUD. Done when: every
  screen is reachable and back-navigable.
  Built: the title screen is the front door (`Continue`, `New game`, `Settings`, `Credits`, `Quit`),
  and a fresh install is not offered a dead `Continue`. The pause menu reaches the board, the map,
  the settings, the credits and the radio; the map reaches the network; the network reaches the
  planner. Every page closes with its own button, with B, with Escape and with the phone's back,
  and the world is paused while a page is up, so reading a map never costs a delivery
  (`screens_test`, `layout_test`, `pad_test`).
- [~] **8.2 First shift onboarding.** Deliverable: a short guided first delivery. Owns:
  `scripts/ui/onboarding.gd`. Done when: a new save completes the first job with no help.
  Built: the six states the job passes through drive a card along the bottom edge — the step
  count, the line, the distance to the thing it names, and a skip that is remembered in the
  settings file (`onboarding_test`, and the frame in `docs/screenshots/`). It was wired to
  `Hud.set_hint`, which does nothing, so until this phase a stranger was guided by silence.
  Measured: `first_shift_test` starts from no save at all and walks the six steps of the first
  delivery, 23 checks, from the guide's first line to the payment landing in the save.
- [x] **8.3 Metro map and journey planner.** Deliverable: the network drawn from the line data,
  with the interchange and the fare shown for a chosen route. Owns: `scripts/ui/metro_map.gd`,
  `scripts/ui/journey_planner.gd`, `scripts/ui/station_finder.gd`. Done when: the planner sends a
  two-leg job by the route the player would take.
  Built: the network from the line data, the interchange and the fare for a chosen route, and a
  planner that sends a two-leg job the way the player would drive and ride it (`metro_map_test`,
  `journey_planner_test`, `two_leg_test`). The network page and the planner are reachable from the
  map now, and the planner is priced on the two stations the player picked; its numbers are in the
  language it is read in, and money goes through the bidi-safe formatter the payout uses.
- [~] **8.4 Arabic and English.** Deliverable: full localisation, RTL-safe layout, language
  switch at runtime. Owns: `data/locale/ar.csv`, `data/locale/en.csv`, `scripts/ui/locale.gd`.
  Done when: no string is cut off in Arabic and the HUD mirrors correctly.
  Built: 339 keys in each language at the start of the phase and 393 now, Arabic as the default,
  the Cairo font on the root window, the language set from the settings, a key that misses
  recorded rather than shown as a key. The mirror is one pass in `Locale` that every screen calls
  after it is built and again when the language changes. `layout_test` builds all ten screens at
  2400 by 1080 and at 1280 by 720 in both languages and measures every label and button against
  its box: 80 checks, no clipped string, every line read from the right in Arabic. The frames of
  the Arabic screens were looked at and three faults were fixed because of them (the map's district
  line drawn through the station names, English district names in an Arabic card, and the network
  page's journey column on top of the diagram in Arabic).
  Measured: `layout_test` builds every screen at 2400 by 1080 and at 1280 by 720 in both
  languages and measures each label and button against its box, including a 14 px floor on the
  smallest text at phone size.
- [~] **8.5 Settings and controls.** Deliverable: quality tier, touch and gamepad, steering
  sensitivity, invert, vibration. Owns: `scripts/core/controls.gd`, `scripts/ui/settings.gd`,
  `scripts/ui/settings_screen.gd`. Done when: a gamepad plays the whole game.
  Built: seven driving actions fed by keyboard, gamepad and the touch pad alike, and the six
  interface actions guaranteed in `Controls.install` rather than assumed from the engine's
  defaults - on this build B was not bound to `ui_cancel`, so a pad could not open the pause menu
  or close a page at all. `pad_test` plays the loop: B stops the world, the d-pad walks the menu,
  A opens the order board, B closes it and lands back where it came from, the right trigger drives
  the vehicle. Every page takes the focus when it opens.
  What remains: a delivery driven on a pad in a hand.
- [~] **8.6 Accessibility.** Deliverable: text scale in three steps, colourblind-safe markers
  that carry a shape and an icon as well as a colour, haptics toggle, reduced motion, a flash
  limit, subtitles and on-screen cues for every sound the player must act on, hold-or-tap
  interact, left and right handed layouts, and a night brightness slider. Owns:
  `scripts/ui/a11y.gd`, `scripts/ui/settings.gd`. Done when: the game is playable with sound off,
  in large text, one handed, and at night on a dim screen.
  Built: eight choices, each a row on the settings page and each wired to the thing it names -
  the text in three steps applied to every screen at once, the screen dim, the hand (the on-screen
  pad mirrors), hold or tap (a tap counts as the whole hold at the one place every hold goes
  through), reduced motion (the impact shake is skipped), the flash limit (the payout flash is
  capped), and on-screen words for every sound the player must act on (`a11y_test`,
  `settings_test`). Markers carry their colour and a shape: the pickup is a round column and the
  drop a square one, and the minimap draws them the same way.
  Measured: `pad_test` plays the loop on pad events - B stops the world, the d-pad walks the menu,
  A opens the board and B closes it back where it came from, the right trigger drives - and the
  large text, reduced motion and sound-off paths are the settings `a11y_test` sets and checks.
- [x] **8.7 Content pass.** Deliverable: customer names, job flavour text, district blurbs,
  credits screen. Owns: `data/content/`. Done when: no placeholder text ships.
  Built: `data/content/customers.json` (40 invented names), `job_flavour.json` (a line per cargo
  in the customer's own voice), `district_blurbs.json` (a line for each of the 56 districts) and
  `credits.json`, all in both languages. A job carries its customer and its line from the offer
  to the hand-over, chosen from its own id; the order card shows both and the map names the
  district the player is standing in. The credits page is reachable from the title screen and the
  pause menu, and `credits_test` holds it to `CREDITS.md` in both languages. No real brand, shop
  or person is named anywhere.

**The gate, criterion by criterion.** Each clause says what measured it and where the measurement
lives. Nothing here is closed by a person at a phone: the three that used to be are measured now,
and the measurement is named.

| Criterion | State | Measured by |
| --- | --- | --- |
| A fresh install completes the guided first delivery with no help | met | `tests/first_shift_test.gd`: the save and the settings file are wiped, the real scene is built, the guide must be on the road before anything is taken, and all six states must be walked in order - take, to the shop, load, to the drop, hand over, the closing line - with the delivery paid, in the save, and the card clearing itself. 23 checks |
| Arabic layout mirrored correctly with no clipped strings | met | `tests/layout_test.gd`: ten screens at 2400 by 1080 and at 1280 by 720, in Arabic and English; every label and button measured against the box it was given (width for a line, the height the words need at that width for a paragraph); every line that is a line of text read from the right in Arabic; and at a phone's resolution nothing below 14 px, with the smallest size on each screen printed by the test. 100 checks. The frames were looked at as well, and three faults were fixed because of them |
| The whole game played on a gamepad | met, as far as a headless run can | `tests/pad_test.gd`: B stops the world and starts it, the d-pad walks the menu, A opens the order board, B closes it and lands back on the menu it came from, the map and the network take the focus when they open, and a whole delivery is played on the pad - A takes the order, the stick and the trigger close ground toward the shop, A held loads, A held at the drop pays. 25 checks. The interface's pad bindings are guaranteed in `Controls.install`; `controls_test` covers the bindings themselves |
| The journey planner sends a two-leg job by the route the player would take | met | `tests/journey_planner_test.gd` and `tests/two_leg_test.gd`; the page is reachable from the network page and priced by the fare module the job is paid on |

**What is not measured by anything in the repo.** The feel: whether the drive is good, whether the
Arabic reads well to a person, whether the guide's wording lands. Those are judgements, and they
are the player's, not the suite's. What the suite settles is that nothing is cut off, nothing is
in the wrong direction, nothing is too small to read, every page can be reached and left on a pad,
and a fresh install completes the first delivery with the guide walking it.

## Phase 9 — Performance and device hardening

**Boxes: 6, of which 0 done, 0 open and 6 not started (9.1, 9.2, 9.3, 9.4, 9.5, 9.6).** Counted from the boxes below, not typed beside them. The files each box names are to be written; none of them exists yet.

**What the phase starts from.** The real scene is already measured on this machine and the numbers are in `docs/PERF.md`: the driver's view, the autoplay probe, the weather frames and the ring, each with the build it was taken on. What none of them is, is a phone. The offline half of the gate is already evidenced on every build rather than only at the end: the manifest declares no permission at all, which `aapt2 dump badging` shows on each APK before it is published (see `docs/BUILD.md`).

Goal: it runs on the phone it will actually be installed on.

**Gate (end of phase).** Measured on your phone and written into the repo: frame time in a busy station, cold start to menu, APK size, memory ceiling, a 20 minute session with no thermal throttle, and the offline audit reproduced from the built APK.

- [ ] **9.1 Profiling harness.** Deliverable: an on-screen profiler and a recorded metrics
  file per device. Owns: `scripts/debug/profiler.gd` (to be written), `docs/PERF.md`. Done when: frame time,
  draw calls, memory and battery drain are recorded on a real phone.
- [ ] **9.2 Quality tiers and auto-detect.** Deliverable: low, medium, high with automatic
  first-run choice. Owns: `scripts/core/quality.gd` (to be written). The setting itself is
  already in the settings file with an auto row; what is missing is the thing that acts on it. Done when: the low tier holds 30 fps on
  the test device.
- [ ] **9.3 Memory and streaming stalls.** Deliverable: texture and mesh budgets, no
  hitches above 8 ms while streaming. Owns: `scripts/world/chunk_manager.gd`. Done when: a
  two minute top speed run stays under budget.
- [ ] **9.4 Cold start, APK size, thermal.** Deliverable: start under 6 s, APK under the
  ceiling, no thermal throttle inside a 20 minute session. Owns: `scripts/build_android.sh`,
  `docs/PERF.md`. Done when: all three measured and recorded.
- [ ] **9.5 Crash handling and safe mode.** Deliverable: a caught error shows a recoverable
  screen, and a corrupt save falls back to the backup slot. Owns:
  `scripts/core/crash_guard.gd` (to be written). The save's own fallback is built: a save that
  fails to parse loads the backup, and a write goes through a temporary file first. Done when: a hand-corrupted save still boots.
- [ ] **9.6 Offline audit.** Deliverable: proof the APK asks for nothing: empty permission
  list, no network calls, no third party SDKs. Owns: a new `docs/OFFLINE.md` (to be written). Done when: the audit
  is reproducible from the built APK.

## Phase 10 — Polish, balance, release

**Boxes: 6, of which 0 done, 0 open and 6 not started (10.1, 10.2, 10.3, 10.4, 10.5, 10.6).** Counted from the boxes below, not typed beside them.

Goal: v1.0.

**Gate (end of phase).** The release candidate signed, installed over the previous build, played for a session by you, and shipped with a changelog and a licence register that passes the check.

- [ ] **10.1 Balance rounds.** Deliverable: three tuned playtest passes with recorded
  numbers. Owns: `data/economy.json`, and the measured hour in `docs/PERF.md`. Done when:
  earnings per hour land in the target band for all three vehicles.
- [ ] **10.2 Bug bash.** Deliverable: a burn-down list, empty at release. Owns: a new
  `docs/BUGS.md` (to be written).
  Done when: no open blocker or major bug.
- [ ] **10.3 Feel and juice.** Deliverable: camera shake, particles, hit feedback, small
  animations. Owns: `scripts/fx/`. Done when: a clean delivery feels different from a
  wrecked one without reading a number.
- [ ] **10.4 Release build.** Deliverable: signed release APK, version code and name,
  changelog. Owns: `scripts/build_android.sh`, and a new `CHANGELOG.md` (to be written). Done when: the release APK
  verifies and installs clean over the previous version.
- [ ] **10.5 Docs and credits.** Deliverable: player guide, build guide, licence register,
  full credits screen. Owns: `docs/`, `CREDITS.md`. Done when: someone else can build it from
  the docs alone.
- [ ] **10.6 v1.0.** Deliverable: the release APK and release notes. Done when: it is
  published in the repo releases and installed on the owner's phone.
