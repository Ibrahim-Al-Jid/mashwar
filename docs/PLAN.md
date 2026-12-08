# Mashwar (مشوار) — Game Plan

An offline Android delivery game. You drive a motorcycle, a tuk-tuk or a microbus through
Cairo districts, pick up customer orders and get them delivered. Everything runs on the
phone. No server, no account, no network at any point.

- Engine: Godot 4.7.2, GDScript, GL Compatibility renderer.
- Target: Android 7.0 (API 24) and up, arm64-v8a, landscape, immersive full screen.
- Delivery format: a signed APK.
- Repo: https://github.com/Ibrahim-Al-Jid/mashwar

This document is the design and the engineering plan. `docs/PHASES.md` holds the ten
phases and their sub-phases in build order. `docs/BUILD.md` holds the toolchain and the
exact commands that produce an APK. `docs/DECISIONS.md` records every call made while
building, with the reason, newest last.

---

## 1. What the player gets

A working shift. You start the day near your vehicle in a Cairo neighborhood, open the job
feed, take an order, drive to the shop, load the goods, drive across the district, hand
them over, get paid, and decide what to do with the money before the next order.

Nothing in the game asks the player to wait for a server, watch a timer run down for an
energy system, or buy anything. The reward for playing better is more money per hour and
access to harder, better paying districts.

## 2. Design pillars

1. **The drive is the game.** Handling has to feel different in each vehicle, and traffic
   has to be real enough that a clean line through it feels earned. If the driving is
   boring, nothing else in this plan saves it.
2. **Cairo is the map.** Not a generic grid with a skin. Narrow workshop streets in Ain
   Shams and Matariya, wide boulevards in Nasr City, villa blocks and trees in Heliopolis,
   tight one-ways downtown. Signage in Arabic, shops that look like shops, people on the
   pavement.
3. **Small stakes, short sessions.** A shift is five to eight real minutes. A phone game is
   played in gaps. Every session has to end in a payout and a save.
4. **Offline is a feature, not a limitation.** No permissions, no accounts, no ads, no
   telemetry. The APK asks for nothing.

## 3. Minute to minute

1. **Job feed.** Three to five open orders near you. Each card shows the customer, cargo
   type, distance, payout, time limit and required cargo slots. Orders you cannot carry
   are greyed out with the reason.
2. **Accept and drive to pickup.** A marker and a distance readout. Pickup is a 8 m zone;
   stop inside it, hold for 1.5 s, cargo loads. Microbus loading takes longer per slot,
   which is the price of carrying more.
3. **Drive to drop-off.** Cargo is now a physical thing you are responsible for. Every
   hard hit costs value. Fragile cargo (glass, electronics, food trays) costs more per hit.
4. **Hand over.** Stop in the zone, unload, payout screen: base fee, distance, time bonus,
   damage deduction, fuel spent. Cash in, next order.
5. **Between orders.** Refuel, repair, upgrade, or take a second order before the first
   timer runs out if the vehicle can carry both.

Failure states are soft: a late delivery pays less, a wrecked cargo pays almost nothing.
You never lose the run, you lose the margin.

## 4. The three vehicles

They differ in what they can carry, how they handle, and what streets they fit down.

| | Motorcycle | Tuk-tuk | Microbus |
|---|---|---|---|
| Top speed | 85 km/h | 55 km/h | 75 km/h |
| 0 to 40 km/h | 3.2 s | 6.0 s | 7.5 s |
| Yaw rate at low speed | 2.6 rad/s | 2.0 rad/s | 1.1 rad/s |
| Lateral grip | 0.90 | 0.80 | 0.94 |
| Collision half-width | 0.45 m | 0.75 m | 1.05 m |
| Collision half-length | 1.05 m | 1.35 m | 2.60 m |
| Cargo slots | 1 | 3 | 6 |
| Fragile cargo multiplier | 1.6 | 1.3 | 0.8 |
| Fuel | 3.5 L/100 km | 5.5 L/100 km | 12.0 L/100 km |
| Body strength | 55 | 80 | 140 |
| Fits alleys under 3 m | yes | no | no |
| Fits alleys 3 to 4 m | yes | yes | no |
| Purchase price | 6,000 EGP | start vehicle | 26,000 EGP |

What each one actually feels like:

- **Motorcycle.** Fast, twitchy, leans into turns, small enough to thread between two
  stopped cars and to take the narrow cuts. One slot only, and fragile cargo hates it.
  Cheapest to run, so the money per hour is good if you do not crash.
- **Tuk-tuk.** The start vehicle. Slow to build speed, short wheelbase so it turns inside
  its own length, body rolls and the load shifts in the back. Three slots makes it the
  bread and butter of short dense-district work. Cannot take the wide boulevard lanes at
  speed without feeling like it will tip.
- **Microbus.** Heavy. Braking distance is double the tuk-tuk's, and a full load adds
  15 percent to it. Wide, so tight alleys are simply closed to it, but it swallows six
  slots or six passengers, keeps fragile cargo safe, and its top speed makes the long
  Nasr City and Heliopolis runs worth it.

Load affects physics: mass scales acceleration and braking, and cargo shifting is a
per-vehicle lateral wobble term.

## 5. The city

### 5.1 Districts

Six districts in v1, each a data file, not hand-placed geometry:

| District | Feel | Block size | Street width | Density | Unlock |
|---|---|---|---|---|---|
| Ain Shams | dense low-rise, workshops, tuk-tuks | 40 to 70 m | 7 to 10 m | high | start |
| Matariya | market streets, mixed use | 45 to 80 m | 8 to 12 m | high | rep 20 |
| Nasr City | wide blocks, long boulevards | 90 to 160 m | 14 to 22 m | medium | rep 40 |
| Heliopolis | villas, trees, tram line | 60 to 110 m | 10 to 16 m | low | rep 60 |
| Downtown | old buildings, one-ways, crowds | 35 to 60 m | 6 to 9 m | very high | rep 80 |
| Shubra | very dense, narrow, steep alleys | 30 to 55 m | 5 to 8 m | extreme | rep 100 |

### 5.2 How a district is generated

Deterministic from one seed per save file, so the world is the same every time you open
the game.

1. **Superblock split.** Start from the district rectangle. Split recursively, alternating
   axis, with a size bias so blocks come out long and thin like real Cairo blocks.
2. **Roads.** Each split line becomes a road with a width drawn from the district range.
   Roads carry lanes, direction, a sidewalk width, and a junction record where they meet.
3. **Lots.** Each block is subdivided into lots with setbacks. Some blocks are reserved as
   plazas, markets, workshops, petrol stations, schools or mosques before lots are placed.
4. **Buildings.** Each lot picks an archetype (walk-up, shopfront block, workshop, villa,
   tower) and a height from the district profile, then a facade palette and a shop sign.
5. **Dressing.** Awnings, AC units, water tanks, satellite dishes, crates, parked vehicles,
   palm trees where the district calls for them.
6. **Anchors.** Shops (pickup), homes and offices (drop-off), petrol stations, and the
   player's garage are tagged during generation, so jobs always point at real places.

### 5.3 Streaming on a phone

The city is cut into 64 m chunks. Each chunk owns its merged static mesh, its collision
bodies and its prop instances.

- Full detail ring: 3x3 chunks around the player (192 m).
- Blockout ring: 5x5 (320 m), one merged low-poly mesh, no props, no signs.
- Beyond that: fog and nothing.
- Budget: at most one chunk built per frame, 4 ms ceiling. Chunk build work is queued by
  distance so a fast vehicle never outruns the build.
- Buildings and props are drawn with MultiMesh: one draw call per archetype per chunk.
- Signs are pooled Label3D nodes, capped at 40 visible, Arabic text shaped by Godot's
  HarfBuzz text server.

### 5.4 Traffic and people

Lane following on the road graph with simple car-following (gap to leader, brake if the
gap closes), yielding at junctions, and pedestrians on sidewalk paths that cross at
marked points. Agents spawn only inside the full detail ring and despawn behind the
player. Density per district and per hour of the in-game day.

## 6. Jobs, money, progression

**Order model**

```
job = {
  id, customer_name, district,
  pickup_anchor, dropoff_anchor,
  cargo_type, slots, fragility,
  distance_m, time_limit_s,
  base_fee, per_km,
  state
}
```

**Payout**

```
gross   = base_fee(cargo) + per_km * distance_km * vehicle_class_multiplier
time    = gross * 0.25 if delivered under 60 percent of the limit, else 0
damage  = gross * cargo_damage_fraction
fuel    = distance_km * fuel_per_km * fuel_price
net     = gross + time - damage - fuel
```

Base fees by cargo (EGP): parcel 25, food 30, water crates 35, gas cylinder 45,
furniture 70, electronics 90. Per km: 6 EGP. Vehicle class multiplier: motorcycle 1.0,
tuk-tuk 1.15, microbus 1.35 (bigger vehicle, bigger jobs). Fuel price 13 EGP per litre.

**Money sinks**: fuel, repairs (body health below 40 percent costs progressively more),
upgrades, vehicle purchase, garage rent per day (small, 15 EGP, keeps the pressure on).

**Progression**: reputation per district rises with clean deliveries and falls with
wrecks and abandoned jobs. Reputation gates districts. Money gates vehicles and upgrades
(engine, tyres, cargo rack, suspension). No XP bar, no currency the player has to buy.

**Shift structure**: an in-game day is 16 in-game hours, at 1 real second = 2 in-game
minutes, so 8 real minutes per day. The day ends with a summary: deliveries, distance,
earned, spent, reputation change.

## 7. Staying offline

- No `INTERNET` permission in the Android manifest. The APK cannot open a socket even if
  someone adds code that tries.
- No account, no login, no analytics SDK, no ad SDK, no crash reporter that phones home.
- Save data is a JSON file in the app's private storage (`user://save_v1.json`), written
  atomically (temp file, then rename) with one backup slot.
- The world is generated from a seed stored in the save, so it does not need to be
  downloaded and does not change between sessions.
- All art, audio and fonts ship inside the APK.

## 8. Art and audio

**Look.** Stylized semi-realistic: real proportions, real light. Vehicles, buildings and
people keep believable scale, silhouette and material response, and the streets read as
Cairo. The stylization is in the level of detail and the material set, not in a cartoon
shader: no cel shading, no outline pass, no exaggerated proportions. Everything is
authored and budgeted for a mid-range Android phone.

Where realism is cheap and worth it: a real sun angle with warm bounce light, dust in the
air, wet-road specular after rain, emissive shop signs at night, correct wheelbases and
vehicle proportions, baked ambient occlusion in vertex colors.

Where realism costs too much on this hardware: photogrammetry, 4K textures, real-time
global illumination, screen space reflections, per-pixel subsurface scattering. Those stay
out of the plan.

Two asset classes get a closer call, with the tradeoff stated rather than a wholesale
switch:

- **Signage.** Semi-realistic, and generated rather than modelled: Arabic and English shop
  names drawn from data onto small atlas textures with weathered paint, backlit at night.
  Hand-painted signs would look better and cost days per district. Generated wins.
- **Vehicles.** The three hero vehicles are the one class worth hand-authoring, because the
  player looks at their own vehicle for the whole session and its proportions sell the
  handling. CC0 vehicle kits are usually low-poly and cartoonish, so kit chassis are used
  as a blockout reference only; the three hero bodies get real proportions and a small PBR
  material set, and every other vehicle in traffic stays a kit-level model.

**Pipeline.** glTF (`.glb`) drops into `assets/models/` with a fixed scale and pivot
convention (1 unit = 1 m, origin at the base center, forward is -Z). A `.import` profile
sets LODs and compression. Ready-made CC0 packs (Kenney, Quaternius) are the base for
vehicles, characters, city props and audio; anything the packs do not cover is built as
simple procedural geometry with vertex colors. Every asset gets an entry in `CREDITS.md`
with its license.

**Signage.** Generated in engine: Arabic and English shop names from a data list, rendered
with an OFL Arabic font (Cairo or Noto Naskh Arabic), shaped by Godot's text server.

**Audio.** Engine loops pitched by speed and load, tyre and skid, horns from traffic,
district ambience, UI clicks, cargo rattle on hard hits, two radio loops. All CC0, all
short, mono where positional, compressed for mobile.

### 8.1 Asset sources and licences

What we take, and from where:

- **CC0**: Kenney (vehicles, city props, UI, audio), Quaternius (characters, nature),
  Poly Haven (HDRI and a few textures). Take, modify, ship, no attribution required. We
  credit anyway.
- **CC-BY**: some textures and Mixamo animation clips. Usable with visible attribution in
  the in-game credits screen and in `CREDITS.md`. Mixamo has its own terms: animations may
  be baked into our characters, never redistributed as a standalone animation pack.
- **OFL**: fonts, Cairo and Noto Naskh Arabic for signage and UI.
- **Ours**: procedural geometry, generated signage, hand-authored hero vehicles, all code.

What we do not do: unpacking a shipped commercial game and pulling meshes, textures, audio
or code out of it. Technically it is often possible, and it is still copyright
infringement, it breaks the store terms, and it puts the whole project at risk the moment
the game is published. The pipeline never takes that route. If a specific look from a
specific game is the goal, we reproduce the look with licensed assets and our own geometry.

Enforcement: `CREDITS.md` carries one line per asset (file or folder, source, author,
licence, URL, what was changed), and `scripts/check_assets.sh` fails the build when a file
under `assets/` has no credits entry. Fictional shop names and no real brand marks.

## 9. Tech stack and architecture

```
res://
  project.godot
  scenes/        main.tscn, world.tscn, vehicle.tscn, ui/
  scripts/
    core/        game_state.gd, save_system.gd, balance.gd, input_map
    world/       city_generator.gd, district_spec.gd, chunk.gd, road_graph.gd
    vehicles/    vehicle_spec.gd, arcade_vehicle.gd, chase_camera.gd, cargo.gd
    agents/      traffic_agent.gd, pedestrian.gd
    jobs/        job.gd, job_system.gd
    ui/          hud.gd, job_feed.gd, map_screen.gd, garage.gd, summary.gd
  assets/        models/, textures/, audio/, fonts/
  data/          districts/*.json, cargo.json, vehicle_specs.json, shop_names.json
  tests/         run_tests.gd (headless suite), smoke.md
```

**Autoloads**: `Game` (state, money, reputation, current vehicle), `SaveSystem`,
`Jobs` (job generation and lifecycle), `Audio` (bus and one-shots).

**Vehicle physics**: a kinematic arcade controller on `CharacterBody3D`, not a rigid-body
wheel simulation. Reason: deterministic, cheap on mobile, and tunable per vehicle with
about ten numbers. Longitudinal acceleration with a falloff near top speed, quadratic
drag, speed-dependent yaw rate, lateral velocity damping for grip, reduced grip on
handbrake for drift, collision damage from relative impact speed. Every one of those
numbers is in the vehicle spec table above and in `data/vehicle_specs.json`.

**Renderer**: GL Compatibility. It runs on the widest range of Android GPUs, and the art
style does not need anything Forward+ gives. Mobile renderer stays available as a quality
option later.

**Saves**: versioned JSON, `save_version` field, a migration function per version.

## 10. Performance budgets

| Metric | Budget |
|---|---|
| Frame time | 33 ms floor on a Snapdragon 6-series class device, 16 ms target on newer |
| Draw calls | 150 |
| Visible triangles | 100k |
| APK size | 120 MB ceiling, target 80 MB |
| Runtime memory | 400 MB |
| Cold start to menu | 6 s |
| Chunk build | 4 ms per frame, one chunk per frame |
| Physics bodies awake | 40 |

Quality tiers (low, medium, high) change render scale, shadow distance, prop density,
traffic count and texture size. Auto-detected on first run, changeable in settings.

## 11. Testing and verification

- **Headless suite** (`tests/run_tests.gd`, run with `godot --headless --script`): city
  generation determinism, road graph connectivity, payout math, save and load round trip,
  vehicle spec sanity, chunk streaming bounds.
- **Boot smoke**: run the main scene headless for 300 frames and fail on any engine error.
- **Build verification**: every build runs `apksigner verify` and `aapt2 dump badging`,
  and the report records package name, version, min and target SDK, permissions (must be
  empty) and APK size.
- **Device testing**: needs a real phone. Not available in the build environment, so
  device performance is measured by the owner and reported back into `docs/PERF.md`.

## 12. The ten phases

Each phase ends with an APK you can install and play, and each phase is split into
sub-phases that are individually testable. The full list with acceptance criteria is in
`docs/PHASES.md`.

1. Playable core: tuk-tuk, one district, one job loop, save.
2. Three vehicles with distinct handling and cargo.
3. City generator v2, six districts, streaming, minimap.
4. Traffic and pedestrians.
5. Economy, progression, upgrades, shifts.
6. Art pass: models, lighting, day and night, weather.
7. Audio pass.
8. UI, onboarding, Arabic and English, settings, accessibility.
9. Performance and device hardening.
10. Polish, balance, QA, release build.

## 13. Risks and open decisions

- **Device performance is unmeasured until the owner installs a build.** Every budget above
  is a design target, not a measurement. Phase 9 exists to close that gap with real
  numbers from a real phone.
- **Arabic shaping on low-end GPUs.** Label3D text is cheap but not free. If the sign
  budget hurts, signs move to a baked atlas.
- **Streaming stalls at speed.** The motorcycle at 85 km/h covers 23 m/s, so a 64 m chunk
  is 2.8 s away. The one-chunk-per-frame budget has to hold or the world pops.
- **Scope.** Ten phases is a lot of game. The order is chosen so that stopping after any
  phase leaves something complete and playable rather than half of two systems.

## 14. What runs where

The build environment is a Linux container with one core and 2 GB of RAM. Godot 4.7.2,
a JDK 17 and the Android SDK (build-tools 36, platform 36) are installed and the APK
export works there, verified by signature and manifest. What it cannot do is run the game
on Android hardware: there is no device and no usable emulator. So the pipeline produces
and verifies APKs, the headless suite and boot smoke test prove the code runs, and
on-device performance and feel are checked by the owner.
