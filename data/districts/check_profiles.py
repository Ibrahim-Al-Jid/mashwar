#!/usr/bin/env python3
"""Check every district profile in this folder: valid, complete and distinct.

    python3 data/districts/check_profiles.py

This is the check that runs without the game: it reads the profiles as data and holds them
against the tables they have to agree with (the station roster, the archetype table, the
pavement dressing table, the roof prop table). It is the offline half of what
tests/district_test.gd, tests/blocks_test.gd and tests/roof_dressing_test.gd prove on the built
world, and it exists because a profile can be authored by hand and only a data check can say
that a hand-authored file is still a district the generator can build.

What it fails on:

  - a file whose id is not its own name, or a required key that is missing
  - a station that is not on the line its profile says, or a station on the three lines with
    no district to stand in
  - a profile with no source recorded, when it says it was authored
  - a landmark, archetype or prop kind the game has no table row for
  - a roof kind weighted in `roof_props` and not listed in `props`, or listed in `props` with
    no weight, which is a district disagreeing with itself
  - two districts with the same look: palette, block size, street widths and density together
    are what a player reads from a screenshot, and two of them matching is two districts that
    read as one

Exit code 0 when every profile passes, 1 when anything fails.
"""
import json
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
STATIONS = ROOT / "data/metro/station_positions.json"
ARCHETYPES = ROOT / "scripts/world/building_archetypes.gd"
DRESSING = ROOT / "scripts/world/street_dressing.gd"
ROOF_PROPS = ROOT / "scripts/world/roof_props.gd"

REQUIRED = ["id", "name", "size_m", "block_size_m", "street_width_m", "building_height_m",
            "lot_depth_m", "density", "palette", "props", "stations", "archetypes", "landmarks",
            "shop_mix", "signage", "tone"]
RESIDENTIAL = ["unfinished_brick", "painted_concrete", "tiled_facade", "villa"]
ROOF_KINDS = ["water_tank", "satellite", "ac"]
SHOP_FAMILIES = ["food", "talk", "retail", "service", "quiet"]

failures = []


def fail(message):
    failures.append(message)


def read_table(path, pattern):
    """The keys of a GDScript table, read off the source so a new kind in the game is a kind a
    profile may name without this check being edited too."""
    if not path.exists():
        return set()
    text = path.read_text(encoding="utf-8")
    match = re.search(pattern, text, re.S)
    if not match:
        return set()
    return set(re.findall(r'"([a-z_]+)"\s*:', match.group(1)))


def main():
    station_lines = {}
    roster = json.loads(STATIONS.read_text(encoding="utf-8"))
    for line_id, line in roster["lines"].items():
        for station in line["stations"]:
            station_lines.setdefault(station["name"], set()).add(line_id.replace("line", ""))

    archetypes = set(re.findall(r'^\t"([a-z_]+)": \{', ARCHETYPES.read_text(encoding="utf-8"), re.M)) \
        if ARCHETYPES.exists() else set()
    pavement = read_table(DRESSING, r"const PAVEMENT := \{(.*?)\n\}")
    roof_kinds = set(re.findall(r'"([a-z_]+)"', re.search(r"const KINDS := \[(.*?)\]", ROOF_PROPS.read_text(encoding="utf-8")).group(1))) \
        if ROOF_PROPS.exists() else set(ROOF_KINDS)
    # The kinds that hang on a wall or a roof rather than standing on the pavement: named by the
    # facade and the roof prop table, and legitimate in `props` even though the pavement dressing
    # does not place them.
    wall_kinds = {"awning", "awning_striped", "ac", "water_tank", "satellite", "laundry",
                  "balcony", "shop_sign", "shop_signs"}

    profiles = {}
    signatures = {}
    covered = {}
    authored = 0
    for path in sorted(HERE.glob("*.json")):
        try:
            spec = json.loads(path.read_text(encoding="utf-8"))
        except ValueError as error:
            fail("%s: not JSON (%s)" % (path.name, error))
            continue
        pid = spec.get("id", "")
        if pid != path.stem:
            fail("%s: carries id %r, which is not its own name" % (path.name, pid))
        for key in REQUIRED:
            if key not in spec:
                fail("%s: missing %s" % (path.name, key))
        if any(key not in spec for key in REQUIRED):
            continue

        for station in spec["stations"]:
            name = station.get("name", "")
            line = str(station.get("line", ""))
            if name not in station_lines:
                fail("%s: station %r is not on any line" % (path.name, name))
            elif line not in station_lines[name]:
                fail("%s: station %r is not on line %s (%s)" % (path.name, name, line,
                                                               ", ".join(sorted(station_lines[name]))))
            covered[name] = path.name

        for kind in spec["landmarks"]:
            if kind not in archetypes:
                fail("%s: landmark %r has no archetype row" % (path.name, kind))
        if len(set(spec["landmarks"])) < 4:
            fail("%s: %d landmark kinds, and a district needs four on the ground"
                 % (path.name, len(set(spec["landmarks"]))))

        for kind in spec["archetypes"]:
            if kind not in RESIDENTIAL:
                fail("%s: archetype %r is not a residential archetype" % (path.name, kind))
        if not any(int(weight) > 0 for weight in spec["archetypes"].values()):
            fail("%s: no residential archetype carries a weight" % path.name)

        for kind in spec["props"]:
            if kind not in pavement and kind not in wall_kinds:
                fail("%s: prop %r is neither a pavement kind nor a wall kind" % (path.name, kind))

        roof = spec.get("roof_props", {})
        for kind, weight in roof.items():
            if kind not in roof_kinds:
                fail("%s: roof kind %r has no model" % (path.name, kind))
            if kind not in spec["props"]:
                fail("%s: roof kind %r is weighted but not in props" % (path.name, kind))
            if int(weight) <= 0:
                fail("%s: roof kind %r carries weight %s" % (path.name, kind, weight))
        for kind in roof_kinds:
            if kind in spec["props"] and int(roof.get(kind, 0)) <= 0:
                fail("%s: lists %r in props with no roof weight" % (path.name, kind))

        for family in SHOP_FAMILIES:
            if family not in spec["shop_mix"]:
                fail("%s: shop mix has no %s family" % (path.name, family))
        if sum(int(v) for v in spec["shop_mix"].values()) < 12:
            fail("%s: shop mix carries %d frontages, fewer than a parade"
                 % (path.name, sum(int(v) for v in spec["shop_mix"].values())))

        density = float(spec["density"])
        if not 0.0 < density < 1.0:
            fail("%s: density %s is not a share of the block" % (path.name, density))
        low, high = (float(v) for v in spec["building_height_m"])
        if low <= 0 or high < low:
            fail("%s: height band %s-%s is not a band" % (path.name, low, high))
        narrow, wide = (float(v) for v in spec["street_width_m"])
        if narrow <= 0 or wide < narrow:
            fail("%s: street widths %s-%s are not a range" % (path.name, narrow, wide))
        if float(spec.get("main_street_width_m", 0)) < wide:
            fail("%s: the main street is narrower than the side streets" % path.name)
        if len(spec["palette"]) < 3:
            fail("%s: %d palette colours, too few for a street" % (path.name, len(spec["palette"])))

        reference = spec.get("_authored_reference", {})
        if reference:
            authored += 1
            if not reference.get("context"):
                fail("%s: authored but records no source" % path.name)
            for url in reference.get("context", []):
                if not str(url).startswith("http"):
                    fail("%s: source %r is not a URL" % (path.name, url))
            if not reference.get("design_note"):
                fail("%s: authored but records no note on what is a design value" % path.name)

        signature = "%s|%s|%s|%.2f" % (spec["palette"], spec["block_size_m"],
                                       spec["street_width_m"], density)
        if signature in signatures:
            fail("%s looks like %s: same palette, blocks, street widths and density"
                 % (path.name, signatures[signature]))
        signatures[signature] = path.name
        profiles[pid] = spec

    missing = sorted(name for name in station_lines if name not in covered)
    if missing:
        fail("%d stations stand in no district: %s" % (len(missing), ", ".join(missing)))

    print("%d profiles, %d authored from a recorded source, %d distinct looks"
          % (len(profiles), authored, len(signatures)))
    print("%d stations on the three lines, all of them covered" % len(station_lines)
          if not missing else "%d stations uncovered" % len(missing))
    if failures:
        print("\nFAIL")
        for message in failures:
            print("  - %s" % message)
        return 1
    print("ok: every profile is a district the generator can build, and no two look alike")
    return 0


if __name__ == "__main__":
    sys.exit(main())
