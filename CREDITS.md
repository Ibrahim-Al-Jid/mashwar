# Credits and licences

One line per asset source: what it is, where it came from, who made it, its licence, and
what was changed. `scripts/check_assets.sh` fails the build when a file under `assets/` has
no entry here.

## The asset pipeline

A model goes in at `assets/models/<category>/`, where the category is one of buildings, props,
vehicles, characters or trains, and it is measured against the conventions in
`scripts/import/asset_rules.gd` rather than trusted:

- One glTF unit is one metre and the root carries no scale. The measured size has to land inside
  the category's band, which is what "correctly scaled" means here.
- The pivot is the footprint centre on the ground: the lowest point on y = 0, centred on x and z.
- Levels of detail are `name.glb`, `name_lod1.glb`, `name_lod2.glb` in the same folder, each with
  at most 70 per cent of the triangles of the one before and the same footprint.
- No Draco, at most four materials, and a file under 8 MB.
- Textures: 1024 pixels on the longest side for a prop the player walks past, 2048 for something
  they stand next to and look at (a vehicle, a shopfront, a train). Downscale before dropping a
  prop, rather than dropping the prop.
- The shipped model library as a whole stays under 60 MB. A cap per file still lets thirty heavy
  props ship, so the gate adds the library up and fails over the total.
- Triangles, counted on the shipped file, one ceiling per band. A band is a folder under
  `assets/models`, and a model that cannot name its band fails the gate rather than passing
  unmeasured:

  | Band | Near, within 20 m | Far | Why that number |
  |---|---|---|---|
  | `props` | 2,000 | 400 | street furniture the player walks past; 2,000 is generous at that size |
  | `buildings` | 2,000 | 400 | a facade is drawn in the detail ring and dropped to a block-out beyond it |
  | `characters` | 4,000 | 400 | faces and hands are what give a person away at close range |
  | `vehicles/hero` | 8,000 | 8,000 | the three vehicles the player drives never leave the camera's few metres |
  | `vehicles/fleet` | 2,000 | 400 | background traffic nobody looks at; the fleet is what gets cut if the frame budget goes |
  | `trains` | 4,000 | 400 | a train car is the biggest single object in the game and fills the frame when the player passes an elevated line, so its windows and livery have to read at that distance; still a guess until 6.5 measures one |

  The ceiling counts the whole scene, not one mesh: a hero vehicle is a body plus separate wheel
  nodes, and the gate sums every mesh in the file. Decimation is `gltfpack` 1.3 (meshoptimizer), run as
  `gltfpack -i in.glb -o out.glb -si <ratio> -noq`, where the ratio is the ceiling over the source
  count. `-noq` is not optional: without it gltfpack writes KHR_mesh_quantization, and Godot's
  loader refuses the file outright, so a build that skipped it would ship models nothing can open.
  The ratio is applied until the shipped file is under the ceiling, because gltfpack stops when a
  mesh cannot be simplified further rather than when the ratio is reached. The source count stays
  in the table below, so what the decimation threw away is visible.
- Forward is -Z, Godot's own, so nothing is rotated at the call site.

`scripts/check_assets.sh` is the gate: it fails the build when a file under `assets/` has no line
in one of the tables below, and when a model breaks a convention. It also imports the project and
opens every shipped .glb through the resource loader in headless Godot, the way the game opens it,
and fails if the loader refuses the file: measuring the geometry alone would pass a model that
nothing in the game can load. A line may name the file or the
folder it sits in, and only the tables count, so the prose around them cannot credit anything.

## Code

| What | Author | Licence |
|---|---|---|
| All GDScript, scenes and shaders in this repo | Ibrahim Hamdy | MIT (see LICENSE) |

## Art

Nothing integrated yet. Phase 6 adds the first packs. The register below is the list the
pipeline will draw from, not a claim that these files are already in the repo.

| Planned source | Class | Licence | Attribution required |
|---|---|---|---|
| Kenney (kenney.nl) | city props, UI, audio | CC0 | no |
| Quaternius (quaternius.com) | characters, nature | CC0 | no |
| Poly Haven (polyhaven.com) | HDRIs, a few textures | CC0 | no |
| Mixamo (Adobe) | character animation clips | Adobe terms | yes, and no redistribution as a standalone pack |

| `assets/audio/` | built by `tools/audio_pack.py` from the CC0 sources recorded file by file in `data/audio/pack.json` | the creators named in that file | CC0 1.0, per the page recorded with each entry | re-encoded from freesound previews rather than the originals, loops levelled to about -26 dBFS A-weighted with the decoded peak under -1.5 dBFS, one-shots kept as 16-bit PCM WAV. `data/audio/pack.json` is the register: every file's title, creator, page, licence and whether it is a stand-in, so a file's provenance is read there and this line is the pointer to it |

## Models

| File | Source | Creator | Licence | What changed |
|---|---|---|---|---|
| `assets/models/trains/` | `scripts/dev/build_train_stock.gd`; [SOCIMI Line 1 archive](https://www.socimi.it/cairo-metro-5000-series/), [SOCIMI Line 2 archive](https://www.socimi.it/cairo-metro-6000-series/), [Railway Gazette Line 3 delivery report](https://www.railwaygazette.com/vehicles/cairo-metro-line-3-trains-delivered/56802.article) | Ibrahim Hamdy | MIT | Original cab and trailer geometry for the 5000, 1000, 6000 and 7000 representations. Approximate in-game dimensions and liveries, with vertex colours and untextured moving doors; no source photographs copied or shipped. |

| File | Source | Creator | Licence | What changed |
|---|---|---|---|---|
| `assets/models/props/street_lamp_01.glb` | https://polyhaven.com/a/street_lamp_01 | Poly Haven | CC0 | the 1k texture set, packed as one binary .glb, pivot moved to the footprint centre on the ground, then decimated with gltfpack (`-si 0.062`, then `-si 0.969`, `-noq`); 0.70 x 3.87 x 0.39 m at 3.86 m tall, 30,610 triangles at source and 1,907 shipped, 3 materials. Placed at a uniform scale of 1.3731 so its head sits at the 5.3 m the block-out piece had, which is where the night lighting hangs its light; the gate measures it at that scale, 0.95 x 5.30 x 0.53 m |
| `assets/models/props/concrete_road_barrier.glb` | https://polyhaven.com/a/concrete_road_barrier | Poly Haven | CC0 | 1k textures, packed as one binary .glb, pivot moved to the footprint centre on the ground, decimated with gltfpack (`-si 0.033`, `-noq`); 1.55 x 0.83 x 0.64 m, 60,928 triangles at source and 1,998 shipped, 1 material |
| `assets/models/props/planter_pot_clay.glb` | https://polyhaven.com/a/planter_pot_clay | Poly Haven | CC0 | 1k textures, packed as one binary .glb, pivot moved to the footprint centre on the ground, decimated with gltfpack (`-si 0.649`, `-noq`); 0.27 x 0.22 x 0.26 m, 3,080 triangles at source and 2,000 shipped, 1 material |
| `assets/models/vehicles/hero/tuk_tuk.glb` | built in this repo from primitives, `scripts/dev/build_vehicles.gd` | Ibrahim Hamdy | MIT | no textures, four flat colours, 1,016 triangles; 1.36 x 1.71 x 2.78 m, measured from the shipped model and written back into `data/vehicle_specs.json`. The side outline was traced from the reference photograph below, extruded across the width, and the nose rounded in plan over three segments. Body and wheels are separate nodes so the wheels stay on the ground while the body leans |
| `assets/models/vehicles/hero/microbus.glb` | built in this repo from primitives, `scripts/dev/build_vehicles.gd` | Ibrahim Hamdy | MIT | no textures, four flat colours, 1,316 triangles; one extrusion of the side outline across 1.88 m with the screen in a proud frame and a window band down each side. Body 4.76 x 1.88 x 2.10 m; the 1.92 x 2.10 x 4.89 m the gate measures is the envelope with its mirrors and bumpers. Wheels are separate nodes, same rig as the tuk-tuk |
| `assets/models/vehicles/hero/motorcycle.glb` | built in this repo from primitives, `scripts/dev/build_vehicles.gd` | Ibrahim Hamdy | MIT | no textures, three flat colours, 880 triangles; the frame, tank, seat, engine and tail are one extruded side outline 0.30 m wide, with the wheels, forks, bars, exhaust and arc-band mudguards as separate pieces. 0.70 x 1.14 x 2.08 m against the 0.78 x 1.15 x 2.05 m in `data/vehicle_specs.json`, which is the body plus its handlebars; the model's bars are 0.70 m across |
| `assets/models/characters/` | baked in this repo from `assets/models/characters/pedestrian_01.glb` by `scripts/dev/bake_walk_poses.gd` | Ibrahim Hamdy | MIT | the rig's own walk and idle clips frozen into still poses: eight phases of the walk and three of the idle, in three shirt colours, each one surface with its colours in the vertices so a pavement of people draws in a handful of draw calls. The `.res` files under this folder are that bake's output and carry no source art of their own |
| `assets/models/characters/pedestrian_01.glb` | built in this repo from primitives, `scripts/dev/build_characters.gd` | Ibrahim Hamdy | MIT | no textures, four flat colours, 216 triangles; a 1.70 m adult on a jointed rig (Hips, Shoulder, Elbow, Hip, Knee, Ankle per side) with an AnimationPlayer carrying a 1.0 s walk over a 1.30 m stride and a 2.4 s idle. The rig is joints and boxes rather than a skinned mesh, so the export is a node hierarchy and every foot position is a number a test can read |
| `assets/models/props/street_bin_01.glb` | built in this repo from primitives, `scripts/dev/build_props.gd` | Ibrahim Hamdy | MIT | no textures, two flat colours, 216 triangles; 0.52 x 0.97 x 0.52 m. Poly Haven's only bin is 13,960 triangles and stalls at 3,382 under gltfpack, so this is our own geometry rather than a decimated source |
| `assets/models/props/fire_hydrant_01.glb` | built in this repo from primitives, `scripts/dev/build_props.gd` | Ibrahim Hamdy | MIT | no textures, two flat colours, 468 triangles; 0.39 x 0.95 x 0.32 m. Poly Haven's only hydrant is 86,316 triangles and stalls at 7,112, so this is our own geometry |
| `assets/models/props/awning_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, flat colours, 48 triangles; 2.40 x 0.67 x 1.10 m. the canvas slopes out from the wall over two arms with a valance hanging from its front edge, and its lowest point is the valance underside so the caller hangs it at the height it wants. the canvas is white and takes its colour from the instance, so a shop's awning is the shop's own canvas rather than one colour for the whole street. Twenty-eight district profiles name an awning and it drew as a box until this model existed |
| `assets/models/props/awning_02.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, the same canopy in eight bands alternating white and 0.55 white, 216 triangles; 2.40 x 0.67 x 1.10 m. one shop in four gets the striped canvas, and the bands take the shop's colour from the instance so a striped awning is that shop's colour striped, not a second set of materials |
| `assets/models/props/ac_unit_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, three flat colours, 144 triangles; 0.85 x 0.74 x 0.34 m. a split unit's outdoor box with the fan grille and three louvre slats on the front face and a bracket on the ground. Twenty-eight district profiles name one |
| `assets/models/props/satellite_dish_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, two flat colours, 132 triangles; 0.60 x 0.70 x 0.44 m. a 0.60 m dish tilted up on a 0.42 m mast, the one piece of roof furniture almost every block carries. Twenty-six district profiles name one |
| `assets/models/props/crate_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, two flat colours, 156 triangles; 0.62 x 0.62 x 0.62 m. corner posts, two slats a side and a solid floor, the crate a grocer stacks outside the shop. Twenty-six district profiles name one |
| `assets/models/props/roof_tank_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, three flat colours, 264 triangles; 0.97 x 1.42 x 1.00 m. a dark polyethylene tank on a four-legged stand with its lid and down pipe. Twenty-five district profiles name one |
| `assets/models/props/palm_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, three flat colours, 168 triangles; 2.82 x 4.99 x 2.95 m. a 4.2 m tapered trunk with eight fronds, six arching and two dry ones hanging. Eighteen district profiles name a palm |
| `assets/models/props/billboard_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 72 triangles; 6.10 x 5.64 x 0.46 m. three flat colours; a 6.0 x 3.0 m hoarding on two posts whose lowest edge is above head height, with the panel's frame rails. Two district profiles name a billboard |
| `assets/models/props/cafe_furniture_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 324 triangles; 0.70 x 0.93 x 1.48 m. three flat colours; a 0.70 m round cafe table on a pedestal with a cloth, and two bentwood chairs facing each other. Two district profiles name cafe furniture |
| `assets/models/props/market_stall_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 108 triangles; 2.30 x 2.24 x 1.30 m. four flat colours; a 2.0 m trestle under a canvas on four poles, the canvas above head height, with a crate of stock on the trestle. One district profile names a market stall |
| `assets/models/props/hedge_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 412 triangles; 2.01 x 1.03 x 0.57 m. two flat colours; a clipped hedge with five lumps along its top rather than a box's straight edge, which is what makes it read as planting. Two district profiles name a hedge |
| `assets/models/props/tree_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 408 triangles; 2.19 x 4.25 x 1.90 m. three flat colours; 2.6 m of trunk under three canopy spheres, 4.25 m to the top. One district profile names a tree |
| `assets/models/props/brick_pile_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 336 triangles; 1.28 x 0.48 x 0.11 m. two flat colours; six courses of red brick with the top course two bricks short, as a stack looks when someone has been carrying them. One district profile names a brick pile |
| `assets/models/props/hand_cart_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 204 triangles; 1.70 x 0.52 x 0.74 m. three flat colours; two wheels on an axle, a flat bed and the two handles a porter pulls it by. One district profile names a hand cart |
| `assets/models/props/workshop_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 768 triangles; 1.90 x 2.27 x 1.39 m, the depth being the ladder leaning back off the bench. four flat colours; a 1.90 m bench with a shelf and a vice, a pedestal grinder with two pale abrasive wheels, a toolbox, a stack of tyres, three planks leaning and a ladder against the wall. The ladder is the silhouette that reads as a workshop from across the street, and the pale wheels are the bright thing the eye catches; the first build was a bench and read as a bench. Eleven district profiles name a workshop |
| `assets/models/props/shop_sign_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 84 triangles; 2.48 x 0.75 x 0.42 m. two flat colours; a 2.40 x 0.75 m board in a frame with two wall brackets. The face is plain because the name on it is drawn by the sign pool's labels, which shape the Arabic. Two district profiles name a shop sign |
| `assets/models/props/laundry_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 84 triangles; 2.55 x 0.57 x 0.36 m. four flat colours; a washing line between two wall brackets with four garments on it. The model's lowest point is the hem of the cloths, so the caller places it at the height they should hang to. Three district profiles name laundry |
| `assets/models/props/donkey_cart_01.glb` | built in this repo from primitives, `scripts/dev/build_dressing.gd` | Ibrahim Hamdy | MIT | no textures, 816 triangles; 1.94 x 1.20 x 3.05 m with the shafts forward on -Z. four flat colours; a 1.90 m plank bed with side rails, two eight-spoke wheels, the two shafts a donkey stands between and a crate and a sack for a load. The animal is not in this file: a donkey is a rigged character and belongs with the people, not the props. One district profile names a donkey cart |
| `assets/models/props/water_manhole_cover.glb` | https://polyhaven.com/a/water_manhole_cover | Poly Haven | CC0 | 1k textures, packed as one binary .glb, pivot moved to the footprint centre on the ground, decimated with gltfpack (`-si 0.317`, `-noq`); 0.69 x 0.07 x 0.69 m, 6,301 triangles at source and 1,999 shipped, 1 material |

## Fonts

These files are in the repository, at the path in the first column.

| File | Class | Licence | Attribution |
|---|---|---|---|
| `assets/fonts/Cairo.ttf`, Cairo variable, Google Fonts | shop signage and Arabic text | SIL OFL 1.1, licence kept beside it at `assets/fonts/Cairo-OFL.txt` | Cairo Project Authors, 2009 |

## Rules

- No asset extracted from a commercial game, in any form. See docs/PLAN.md section 10.1.
- No real brand marks, logos or real shop names. Shop names in this game are fictional.
- Attribution for CC-BY and OFL material appears in the in-game credits screen and here.

## Reference sources

These are not assets. They are the pages the metro data, the fleet counts and the El Marg
brief were read from, recorded so every number in `docs/METRO.md` can be traced back. Nothing
from these pages is redistributed: station geometry is our own, built from licensed
photographs, and the photographs themselves stay in the repo as evidence.

| Source | URL | What it established |
|---|---|---|
| Cairo Metro, network overview | https://en.wikipedia.org/wiki/Cairo_Metro | lines, opening dates, operating hours, stock top speed |
| Cairo Metro Line 1 | https://en.wikipedia.org/wiki/Cairo_Metro_Line_1 | station order, length, 1987 opening, 1999 extension |
| Cairo Metro Line 2 | https://en.wikipedia.org/wiki/Cairo_Metro_Line_2 | station order, 21.6 km, tunnel sections, first Nile tunnel |
| Cairo Metro Line 3 | https://en.wikipedia.org/wiki/Cairo_Metro_Line_3 | station order, 41.2 km, 34 stations, 2024 extension |
| Line 3 operator travel guide, RATP Dev Cairo | https://www.mobilitycairo.com/en/travel-information/travel-guide | peak and off-peak headways, first and last trains, 58 and 60 minute trips |
| Cairo Metro 5000 Series, SOCIMI archive | https://www.socimi.it/cairo-metro-5000-series/ | 140 three-car sets, 46 nine-car trains, batch sizes and builders |
| Cairo Metro 6000 Series, SOCIMI archive | https://www.socimi.it/cairo-metro-6000-series/ | eight-car formation, Kinki Sharyo and Toshiba |
| Alstom, 2007 renovation contract in Egypt | https://www.alstom.com/press-releases-news/2007/4/Alstom-wins-renovation-contract-in-Egypt-20070410 | 156 cars, 1980 |
| Toshiba, 2010 Cairo Metro order | https://www.global.toshiba/ww/news/corporate/2010/08/pr1801.html | 11 sets, 88 cars, split between Lines 2 and 3 |
| Railway Gazette, Hyundai Rotem cars for Line 1 | https://www.railwaygazette.com/urban/2013/01/26/hyundai-rotem-cars-ordered-for-cairo-line-1/ | 20 nine-car air-conditioned sets |
| The National, 2022 Hyundai Rotem deal | https://www.thenationalnews.com/business/2022/08/24/egypt-signs-656m-deal-with-hyundai-rotem-for-new-cairo-metro-trains/ | 40 further trains |
| Egypt State Information Service | http://www.nat.gov.eg/NewsDetails.aspx?id=1129 | 18 of 32 Line 3 sets delivered, 20 new Line 1 trains |
| El Marg | https://en.wikipedia.org/wiki/El_Marg | population 798,646 at the 2017 census |
| المرج, Arabic Wikipedia | https://arz.wikipedia.org/wiki/المرج_(حى) | the district is known for growing palms |
| El Marg local page | https://el-marg.blogspot.com/p/blog-page_5.html | palms and smallholdings, in Arabic |
| Wikimedia Commons, tok-tok in Cairo | https://commons.wikimedia.org/wiki/File:Toktok-1.jpg | the proportions of the hero tuk-tuk: the nose, the rake of the windscreen, the roof line and where the wheels sit under the body. Photograph by Wael.kenawey, CC BY-SA 4.0, used as reference for shape only, not redistributed and not sampled for texture |
| Wikimedia Commons, Cairo Metro stations | https://commons.wikimedia.org/wiki/Category:Cairo_Metro_stations | consulted for what a Cairo station looks like. No file from it is stored in the project or redistributed |

## Station geometry

Station geometry is ours. Each station file under `data/metro/stations/` records the data it was
derived from, and `data/metro/station_depths.json` carries a source URL for every platform depth.
No photograph is stored in the project and none ships in the APK; the Wikimedia Commons category
above was consulted for what a Cairo station looks like, and nothing from it is redistributed.
