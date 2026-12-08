# Mashwar — Ten phases, sub-phases, and what each one ships

Rules for every sub-phase:

- It ships a working piece on its own, playable or verifiable the moment it lands.
- It owns its files. A sub-phase does not reach into another module's files; it talks
  through a small, named interface (a signal, a plain data object, or a single public
  function). The module boundary is listed for each one.
- It ends with the headless suite green and an APK that installs.

Status key: `[x]` done, `[~]` in progress, `[ ]` not started. This file is the single
source of truth for progress; the repo history is the record of how it got there.

---

## Phase 1 — Playable core (tuk-tuk, one district, one job)

Goal: a build you can install, drive a tuk-tuk through one Ain Shams block-out, take an
order, deliver it, and find the money still there when you reopen the game.

- [ ] **1.1 Project skeleton and build pipeline.** Deliverable: a Godot project that
  exports a signed APK from a one-line script, with the Android manifest carrying no
  permissions. Owns: `project.godot`, `export_presets.cfg`, `scripts/build_android.sh`,
  `docs/BUILD.md`. Done when: `apksigner verify` passes, `aapt2 dump badging` shows no
  permissions, and the APK boots to a black scene.
- [ ] **1.2 Deterministic city block-out.** Deliverable: one district laid out from a seed,
  roads, blocks, building volumes, sidewalks, collision. Same seed gives the same city.
  Owns: `scripts/world/city_generator.gd`, `scripts/world/district_spec.gd`,
  `data/districts/ain_shams.json`. Done when: two runs with the same seed produce an
  identical layout hash, and the player cannot fall through the ground.
- [ ] **1.3 Arcade vehicle controller and chase camera.** Deliverable: a tuk-tuk that
  accelerates, brakes, turns and collides with the world, with a camera that follows.
  Owns: `scripts/vehicles/arcade_vehicle.gd`, `scripts/vehicles/vehicle_spec.gd`,
  `scripts/vehicles/chase_camera.gd`, `data/vehicle_specs.json`. Done when: top speed,
  braking distance and turn radius match the spec table within 10 percent.
- [ ] **1.4 Job loop.** Deliverable: a job is generated, shown, accepted, picked up,
  delivered, paid. State machine with no way to get stuck. Owns: `scripts/jobs/job.gd`,
  `scripts/jobs/job_system.gd`, `scripts/core/balance.gd`. Done when: 20 generated jobs
  each complete end to end in a headless simulation and pay the expected amount.
- [ ] **1.5 HUD, pause, save.** Deliverable: money, speed, job card, distance arrow, pause
  menu, and a save that survives an app kill. Owns: `scripts/ui/hud.gd`,
  `scripts/core/save_system.gd`, `scripts/core/game_state.gd`. Done when: kill the app
  mid-job, reopen, and the money and the job state are exactly as they were.
- [ ] **1.6 Touch controls, tests, first APK.** Deliverable: on-screen steering and pedals,
  headless test suite, boot smoke test, and the first playable APK. Owns:
  `scripts/ui/touch_controls.gd`, `tests/run_tests.gd`, `tests/smoke.md`. Done when: the
  suite passes and the APK report is written into `docs/BUILD.md`.

## Phase 2 — Three vehicles and cargo

Goal: the same job feels like three different games.

- [ ] **2.1 Vehicle spec resource and garage selection.** Deliverable: specs live in data,
  the player can switch vehicles between jobs. Owns: `data/vehicle_specs.json`,
  `scripts/vehicles/vehicle_spec.gd`, `scripts/ui/garage.gd`. Done when: switching vehicles
  changes handling with no code change.
- [ ] **2.2 Motorcycle.** Deliverable: lean, fast, narrow, threads gaps, one slot. Owns:
  `scripts/vehicles/motorcycle.gd`, `data/vehicle_specs.json`. Done when: it fits a 3 m gap
  the tuk-tuk cannot, and its 0 to 40 time is within spec.
- [ ] **2.3 Tuk-tuk refinement.** Deliverable: body roll, load shift, tight turning, feels
  like three wheels. Owns: `scripts/vehicles/tuktuk.gd`. Done when: it can complete a
  180 degree turn inside a 6 m street.
- [ ] **2.4 Microbus.** Deliverable: heavy, wide, six slots, long braking, blocked from
  alleys. Owns: `scripts/vehicles/microbus.gd`. Done when: full load adds the planned
  15 percent braking distance and alleys under 4 m are refused at the route level.
- [ ] **2.5 Cargo system.** Deliverable: slots, weight, fragility, damage accumulation,
  visual load on the vehicle. Owns: `scripts/vehicles/cargo.gd`, `data/cargo.json`. Done
  when: the same crash costs three different amounts on the three vehicles.
- [ ] **2.6 Per-vehicle HUD and damage model.** Deliverable: fuel, body health, cargo
  condition, repair cost preview. Owns: `scripts/ui/hud.gd`, `scripts/core/balance.gd`.
  Done when: a wrecked vehicle visibly costs more to run than a clean one.

## Phase 3 — City generator v2, six districts, streaming

Goal: a city big enough to drive across, that holds its frame rate.

- [ ] **3.1 District data and six districts.** Deliverable: six district files, each with
  its own block sizes, street widths, density, palette and prop set. Owns:
  `data/districts/*.json`, `scripts/world/district_spec.gd`. Done when: each district is
  visually distinguishable from a screenshot.
- [ ] **3.2 Road graph, lanes, one-ways, junctions.** Deliverable: a real graph with
  widths, directions, lane offsets and junction records, queryable at runtime. Owns:
  `scripts/world/road_graph.gd`. Done when: a connectivity test reaches 98 percent of nodes
  from the garage, and one-ways are respected by routing.
- [ ] **3.3 Block and lot subdivision, archetypes, landmarks.** Deliverable: buildings that
  look like a Cairo block, with markets, workshops, petrol stations, mosques and plazas as
  landmarks. Owns: `scripts/world/lot_builder.gd`,
  `scripts/world/building_archetypes.gd`. Done when: a district contains at least four
  landmark types and no two adjacent lots are identical.
- [ ] **3.4 Chunk streaming, LOD, collision baking.** Deliverable: 64 m chunks with a full
  ring, a blockout ring, and a 4 ms build budget. Owns: `scripts/world/chunk.gd`,
  `scripts/world/chunk_manager.gd`. Done when: driving at top speed for two minutes never
  shows a hole and never exceeds the frame budget.
- [ ] **3.5 Signage, shopfronts, dressing.** Deliverable: Arabic and English signs, awnings,
  AC units, water tanks, crates, palms. Owns: `scripts/world/dressing.gd`,
  `data/shop_names.json`. Done when: signs render shaped Arabic at 40 visible maximum.
- [ ] **3.6 Minimap and map screen from generated data.** Deliverable: a minimap that is
  drawn from the road graph, not hand-authored. Owns: `scripts/ui/map_screen.gd`. Done
  when: the map matches the streets the player drives.

## Phase 4 — Traffic and pedestrians

Goal: the city is alive and the traffic is an obstacle worth learning.

- [ ] **4.1 Lane following and car following.** Deliverable: cars that drive the graph,
  keep gaps and brake for leaders. Owns: `scripts/agents/traffic_agent.gd`. Done when: 30
  cars run for five minutes with no deadlock and no pile-up.
- [ ] **4.2 Junctions and traffic lights.** Deliverable: yielding and a simple light cycle
  at major junctions. Owns: `scripts/agents/junction_controller.gd`. Done when: no car
  crosses a red light in a 10 minute simulation.
- [ ] **4.3 Pedestrians.** Deliverable: people on sidewalks, crossing at marked points.
  Owns: `scripts/agents/pedestrian.gd`. Done when: 60 pedestrians run without leaving the
  pavement except to cross.
- [ ] **4.4 Honks, near misses, collision consequences.** Deliverable: audio and reputation
  reactions to how you drive. Owns: `scripts/agents/traffic_reactions.gd`. Done when: a
  near miss and a hit produce different, visible consequences.
- [ ] **4.5 Spawn and despawn budget.** Deliverable: agents only exist inside the detail
  ring, recycled from a pool. Owns: `scripts/agents/agent_pool.gd`. Done when: the agent
  count stays inside budget for a full shift at top speed.
- [ ] **4.6 Density by district and hour.** Deliverable: rush hour, quiet afternoons, busy
  markets. Owns: `data/districts/*.json`, `scripts/agents/density_curve.gd`. Done when:
  the same street feels different at 08:00 and at 15:00.

## Phase 5 — Economy, progression, shifts

Goal: a reason to keep driving past the first hour.

- [ ] **5.1 Job generator v2.** Deliverable: cargo types, distances, time windows, multi
  drop, orders that fit or do not fit a given vehicle. Owns: `scripts/jobs/job_system.gd`,
  `data/cargo.json`. Done when: 500 generated jobs contain no impossible order.
- [ ] **5.2 Payout formula and balance pass.** Deliverable: the formula in the plan, tuned
  so an hour of clean driving pays for a repair and a tank. Owns:
  `scripts/core/balance.gd`, `docs/BALANCE.md`. Done when: a scripted one hour simulation
  lands inside the target earnings band.
- [ ] **5.3 Fuel, refuel, repairs, health.** Deliverable: petrol stations, refuelling, a
  workshop, repair pricing. Owns: `scripts/world/stations.gd`,
  `scripts/core/vehicle_condition.gd`. Done when: running dry is possible and recoverable.
- [ ] **5.4 Upgrades and vehicle purchase.** Deliverable: engine, tyres, rack, suspension,
  and buying the motorcycle and the microbus. Owns: `scripts/ui/garage.gd`,
  `data/upgrades.json`. Done when: an upgrade measurably changes the driving numbers.
- [ ] **5.5 Reputation and district unlocks.** Deliverable: per-district reputation, gates,
  and the shift structure with an end of day summary. Owns:
  `scripts/core/reputation.gd`, `scripts/ui/summary.gd`. Done when: reputation moves in both
  directions and gates actually block.
- [ ] **5.6 Save v2 with migration and stats.** Deliverable: versioned save, migration from
  v1, lifetime stats screen. Owns: `scripts/core/save_system.gd`. Done when: a v1 save loads
  into v2 with money and reputation intact.

## Phase 6 — Art pass

Goal: it looks like a place, not a block-out.

- [ ] **6.1 Asset import pipeline.** Deliverable: glTF import with scale, pivot, LOD and
  compression conventions, plus the credits check. Owns: `scripts/import/`,
  `scripts/check_assets.sh`, `CREDITS.md`. Done when: dropping a `.glb` in produces a
  correctly scaled model and the build fails if credits are missing.
- [ ] **6.2 Building and prop replacement.** Deliverable: real facades, shopfronts, street
  furniture, replacing block-out geometry archetype by archetype. Owns:
  `assets/models/buildings/`, `assets/models/props/`. Done when: no block-out box is visible
  in the detail ring.
- [ ] **6.3 Hero vehicles and characters.** Deliverable: semi-realistic motorcycle, tuk-tuk
  and microbus, and people with animation. Owns: `assets/models/vehicles/`,
  `assets/models/characters/`. Done when: the three vehicles read at a glance and the
  wheels sit on the ground at every suspension travel.
- [ ] **6.4 Lighting.** Deliverable: sun, ambient, baked AO, fog, and a day and night cycle
  with emissive signs at night. Owns: `scenes/world.tscn`, `scripts/world/sky.gd`. Done
  when: noon and 22:00 look like different games and both hold the frame budget.
- [ ] **6.5 Weather.** Deliverable: dust haze and rain with wet road response. Owns:
  `scripts/world/weather.gd`. Done when: rain changes handling and looks wet.
- [ ] **6.6 Consistency pass.** Deliverable: one palette, one material set, screenshot set
  in `docs/screenshots/`. Owns: `assets/materials/`. Done when: screenshots from all six
  districts look like one game.

## Phase 7 — Audio

Goal: the phone tells you what the vehicle is doing without looking.

- [ ] **7.1 Vehicle audio.** Deliverable: engine loops pitched by speed and load, tyre and
  skid, horn, one set per vehicle. Owns: `assets/audio/vehicles/`,
  `scripts/core/vehicle_audio.gd`. Done when: you can hear the load on the engine.
- [ ] **7.2 City ambience.** Deliverable: district ambience beds, positional traffic and
  crowd. Owns: `assets/audio/ambience/`, `scripts/core/ambience.gd`. Done when: districts
  sound different.
- [ ] **7.3 UI and feedback audio.** Deliverable: job accept, pickup, delivery, payout,
  error, menu. Owns: `assets/audio/ui/`, `scripts/ui/ui_audio.gd`. Done when: every action
  has a sound and none are fatiguing.
- [ ] **7.4 Radio and music.** Deliverable: two in-game radio loops with a simple tuning
  UI. Owns: `assets/audio/radio/`, `scripts/ui/radio.gd`. Done when: radio is optional,
  cheap and does not fight the engine.
- [ ] **7.5 Mix and mobile compression.** Deliverable: buses, ducking, loudness target,
  compressed formats. Owns: `scripts/core/audio_director.gd`, `docs/AUDIO.md`. Done when:
  no clipping on phone speakers and the audio bus costs under 2 ms.

## Phase 8 — UI, onboarding, localisation

Goal: a stranger can install it and know what to do without being told.

- [ ] **8.1 Menus and screens.** Deliverable: main menu, garage, job board, map, pause,
  summary, settings. Owns: `scripts/ui/`. Done when: every screen is reachable and
  back-navigable.
- [ ] **8.2 First shift onboarding.** Deliverable: a short guided first delivery. Owns:
  `scripts/ui/onboarding.gd`. Done when: a new save completes the first job with no help.
- [ ] **8.3 Arabic and English.** Deliverable: full localisation, RTL-safe layout, language
  switch at runtime. Owns: `data/locale/*.csv`, `scripts/ui/locale.gd`. Done when: no string
  is cut off in Arabic and the HUD mirrors correctly.
- [ ] **8.4 Settings and controls.** Deliverable: quality tier, touch and gamepad, steering
  sensitivity, invert, vibration. Owns: `scripts/ui/settings.gd`. Done when: a gamepad plays
  the whole game.
- [ ] **8.5 Accessibility.** Deliverable: font scale, colourblind-safe markers, haptics
  toggle, reduced motion. Owns: `scripts/ui/a11y.gd`. Done when: the game is playable with
  sound off and with large text.
- [ ] **8.6 Content pass.** Deliverable: customer names, job flavour text, district blurbs,
  credits screen. Owns: `data/content/`. Done when: no placeholder text ships.

## Phase 9 — Performance and device hardening

Goal: it runs on the phone it will actually be installed on.

- [ ] **9.1 Profiling harness.** Deliverable: an on-screen profiler and a recorded metrics
  file per device. Owns: `scripts/debug/profiler.gd`, `docs/PERF.md`. Done when: frame time,
  draw calls, memory and battery drain are recorded on a real phone.
- [ ] **9.2 Quality tiers and auto-detect.** Deliverable: low, medium, high with automatic
  first-run choice. Owns: `scripts/core/quality.gd`. Done when: the low tier holds 30 fps on
  the test device.
- [ ] **9.3 Memory and streaming stalls.** Deliverable: texture and mesh budgets, no
  hitches above 8 ms while streaming. Owns: `scripts/world/chunk_manager.gd`. Done when: a
  two minute top speed run stays under budget.
- [ ] **9.4 Cold start, APK size, thermal.** Deliverable: start under 6 s, APK under the
  ceiling, no thermal throttle inside a 20 minute session. Owns: `scripts/build_android.sh`,
  `docs/PERF.md`. Done when: all three measured and recorded.
- [ ] **9.5 Crash handling and safe mode.** Deliverable: a caught error shows a recoverable
  screen, and a corrupt save falls back to the backup slot. Owns:
  `scripts/core/crash_guard.gd`. Done when: a hand-corrupted save still boots.
- [ ] **9.6 Offline audit.** Deliverable: proof the APK asks for nothing: empty permission
  list, no network calls, no third party SDKs. Owns: `docs/OFFLINE.md`. Done when: the audit
  is reproducible from the built APK.

## Phase 10 — Polish, balance, release

Goal: v1.0.

- [ ] **10.1 Balance rounds.** Deliverable: three tuned playtest passes with recorded
  numbers. Owns: `docs/BALANCE.md`. Done when: earnings per hour land in the target band for
  all three vehicles.
- [ ] **10.2 Bug bash.** Deliverable: a burn-down list, empty at release. Owns: `docs/BUGS.md`.
  Done when: no open blocker or major bug.
- [ ] **10.3 Feel and juice.** Deliverable: camera shake, particles, hit feedback, small
  animations. Owns: `scripts/fx/`. Done when: a clean delivery feels different from a
  wrecked one without reading a number.
- [ ] **10.4 Release build.** Deliverable: signed release APK, version code and name,
  changelog. Owns: `scripts/build_android.sh`, `CHANGELOG.md`. Done when: the release APK
  verifies and installs clean over the previous version.
- [ ] **10.5 Docs and credits.** Deliverable: player guide, build guide, licence register,
  full credits screen. Owns: `docs/`, `CREDITS.md`. Done when: someone else can build it from
  the docs alone.
- [ ] **10.6 v1.0.** Deliverable: the release APK and release notes. Done when: it is
  published in the repo releases and installed on the owner's phone.
