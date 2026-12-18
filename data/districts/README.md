# District profiles

A district is a file here, not hand-placed geometry. `DistrictSpec` reads one, checks the keys it
must have, and `CityGenerator` builds the district from it; nothing in the generator knows the name
of a district.

## One generator

`scripts/dev/derive_district.py` is the only thing that writes a station district profile in this
folder. A district that needs a shape this file does not carry changes that script; a second script
that writes profiles is a second shape nobody else reads, and that is how two generators came to
exist once.

## What a profile carries

| Key | What it decides |
|---|---|
| `size_m`, `block_size_m` | the district's footprint and how it is cut into blocks |
| `street_width_m`, `main_street_width_m` | the section of the ordinary streets and of the main street |
| `building_height_m`, `lot_depth_m`, `density` | how tall the buildings are, how deep the lots, how much of the block is built |
| `palette` | the wall colours, in the order the generator uses them |
| `props`, `archetypes`, `landmarks` | what stands on the street and what the block is made of |
| `roof_props` | how heavily a district carries the roof and wall furniture it names in `props`: the split unit, the water tank, the dish. A kind named here and not in `props` is not placed, and `tests/roof_dressing_test.gd` reports a profile that disagrees with itself |
| `shop_mix` | how many frontages of each shop family: food, talk, retail, service, quiet |
| `signage` | how the district signs itself, in one sentence |
| `tone` | what the district feels like at street level, in one sentence |
| `stations` | every metro station that stands in this district |
| `station` | the station the file is named for, when it is a station district |

## The station districts

The districts around the metro are built from the same model. A station district's density, heights
and street widths come from where its station stands on its line: the ends of a line are the
low-rise fringe and the middle is the dense centre, so density runs 0.72 to 0.92, building heights
9-18 m to 12-28 m and the main street 12 m to 16 m across that span, interpolated by the station's
own index. Palette, shop mix and props vary by a stable hash of the station name, so two
neighbouring districts do not look alike and the same station always looks the same. Where a
palette the hash picks would make a district look like one already written, the derivation
steps to the next palette, so no two districts share a look; `tests/district_test.gd` holds
that.

Each profile records its own derivation in `_derivation`, so a number in it can be traced to the
rule that produced it. `tests/station_districts_test.gd` holds the rule: every station of Line 1
must have a district, every district must generate its blocks and its street graph from its profile,
and it names the stations still without ground rather than letting them go missing.

## Authored north Line 1 pilot

- **Ezbet El-Nakhl:** Its own profile rather than sharing Ain Shams. Dense residential lanes,
  mostly unfinished brick (6 of 10 archetype weights), 8–18 m nominal height, 6–9 m streets
  and a 12 m main street. Food and neighbourhood shops dominate. A church is a neighbourhood
  landmark type, with a few palms as a local cue. The station is the reference for the
  east/west split; the generated streets and landmarks are not surveyed reconstructions.
- **Ain Shams:** Taller painted and tiled apartment frontages, 10–25 m nominal height,
  7–10 m side streets and a 16 m market road. Retail has the largest shop weight, alongside
  food and repair services, with a market, workshop, school, mosque and pharmacy.

The profile fields carry the references for the neighbourhood character. All sizes above
are game design values. Cross-district rail continuity and a saved-job regression run are
separate checks before the pilot can be merged.
