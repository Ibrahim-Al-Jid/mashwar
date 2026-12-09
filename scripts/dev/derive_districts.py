#!/usr/bin/env python3
"""Write the district profile for every station that has none.

    python3 scripts/dev/derive_districts.py [--write]

The rule is the one data/districts/README.md states and the profiles on disk follow: a station
district's density, heights and street widths come from where its station stands on its line, so the
ends of a line are the low-rise fringe and the middle is the dense centre; palette, shop mix and
props vary by a stable hash of the station name, so two neighbours do not look alike and the same
station always looks the same. Every generated profile records its own derivation in _derivation,
naming the station, the line and the index the numbers came from.

The station files under data/metro/stations/ are the source: they carry the name, the Arabic name,
the line, the index on that line and the position. A station whose file already sits in a district
somewhere in data/districts/ is left alone, so this is safe to run again after a station changes.
"""

import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DISTRICTS = os.path.join(ROOT, "data", "districts")
STATIONS = os.path.join(ROOT, "data", "metro", "stations")

# The span the README gives, from the end of a line to its middle.
DENSITY_FRINGE, DENSITY_CENTRE = 0.72, 0.92
HEIGHTS_FRINGE, HEIGHTS_CENTRE = (9, 18), (12, 28)
MAIN_STREET_FRINGE, MAIN_STREET_CENTRE = 12, 16

PALETTES = [
    ["#c9b49a", "#bda98f", "#d6c3a8", "#a8927a", "#e0d2ba"],
    ["#cfc3ab", "#b9ab90", "#e0d6c2", "#a99b83", "#efe6d3"],
    ["#c2b6a4", "#ada08c", "#d4c9b6", "#9a8d79", "#e3dacb"],
    ["#d3c0a4", "#c0ab8c", "#e2d2b8", "#ab9679", "#efe2cb"],
]

PROPS = [
    ["workshop", "awning", "crate", "streetlight", "lamp_post", "cart"],
    ["tree", "hedge", "gate", "streetlight", "bench", "palm"],
    ["kiosk", "awning", "streetlight", "bollard", "cart", "planter"],
    ["shop_front", "awning", "crate", "streetlight", "bench", "planter"],
]

ARCHETYPES = [
    {"unfinished_brick": 3, "painted_concrete": 3, "tiled_facade": 1, "villa": 1},
    {"unfinished_brick": 2, "painted_concrete": 4, "tiled_facade": 2, "villa": 1},
    {"unfinished_brick": 1, "painted_concrete": 2, "tiled_facade": 2, "villa": 5},
    {"unfinished_brick": 4, "painted_concrete": 2, "tiled_facade": 1, "villa": 1},
]

LANDMARKS = [
    ["mosque", "school", "workshop_row", "market", "clinic"],
    ["villa_compound", "mosque", "church", "school", "office"],
    ["mosque", "market", "workshop_row", "clinic", "school"],
    ["school", "mosque", "office", "market", "clinic"],
]

SHOP_MIX = [
    {"food": 5, "talk": 3, "retail": 4, "service": 4, "quiet": 2},
    {"food": 4, "talk": 3, "retail": 4, "service": 3, "quiet": 3},
    {"food": 6, "talk": 4, "retail": 3, "service": 3, "quiet": 1},
    {"food": 3, "talk": 4, "retail": 5, "service": 3, "quiet": 3},
]

TONE = [
    "workshops behind the frontage, washing on the balconies, the street loud until late",
    "shops on the ground floor, offices above, the pavement busy between eight and eight",
    "low brick going up, rebar on the roof, a cart at every corner",
    "villas behind trees, wide pavements, quiet between the arterials",
]

SIGNAGE = [
    "painted boards and workshop plates, a pharmacy cross on the corner",
    "restrained boards, a few projecting signs, the tram corridor's old plates",
    "cluttered fascias, hand-painted shutters, a lit box over the pavement",
    "painted fascias in one colour, the trade written large, little else",
]


def slug(name: str) -> str:
    out = []
    for ch in name.lower():
        if ch.isalnum():
            out.append(ch)
        elif out and out[-1] != "_":
            out.append("_")
    return "".join(out).strip("_")


def stable_index(name: str, count: int) -> int:
    """A hash that does not move between runs or machines, which Python's hash() does."""
    value = 0
    for ch in name:
        value = (value * 131 + ord(ch)) % 1000003
    return value % count


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def peak(index: int, count: int) -> float:
    """0 at either end of the line, 1 in its middle: the fringe-to-centre rule, as one number."""
    if count < 2:
        return 0.0
    position = float(index - 1) / float(count - 1)
    return 1.0 - abs(2.0 * position - 1.0)


def claimed() -> set:
    out = set()
    for path in glob.glob(os.path.join(DISTRICTS, "*.json")):
        try:
            spec = json.load(open(path, encoding="utf-8"))
        except ValueError:
            continue
        for station in spec.get("stations", []):
            name = station.get("name")
            if name:
                out.add(name)
    return out


def line_counts() -> dict:
    counts = {}
    for path in glob.glob(os.path.join(STATIONS, "*.json")):
        station = json.load(open(path, encoding="utf-8"))
        for line in station.get("lines", []):
            line_id = line.get("id", "")
            counts[line_id] = max(counts.get(line_id, 0), int(line.get("index", 0)))
    return counts


def build(station: dict, line: dict, counts: dict) -> dict:
    name = station["name"]
    line_id = line["id"]
    index = int(line["index"])
    count = counts.get(line_id, index)
    t = peak(index, count)
    density = round(lerp(DENSITY_FRINGE, DENSITY_CENTRE, t), 2)
    heights = [int(round(lerp(HEIGHTS_FRINGE[0], HEIGHTS_CENTRE[0], t))),
               int(round(lerp(HEIGHTS_FRINGE[1], HEIGHTS_CENTRE[1], t)))]
    main_street = int(round(lerp(MAIN_STREET_FRINGE, MAIN_STREET_CENTRE, t)))
    street = [max(6, main_street - 6), max(9, main_street - 1)]
    block = [40 + int(round(20 * t)), 80 + int(round(30 * t))]
    lot = [12 + int(round(4 * t)), 22 + int(round(6 * t))]
    pick = stable_index(name, 4)
    derivation = (
        "Derived by scripts/dev/derive_districts.py from the station file for %s "
        "(data/metro/stations/%s.json): %s, station %d of %d on %s, so its position on the line is "
        "%.2f of the way from the fringe to the centre. Density, building heights and the main "
        "street width are interpolated across that span by the rule in data/districts/README.md; "
        "palette, props, archetypes, landmarks, shop mix, signage and tone are chosen by a stable "
        "hash of the station's name so neighbours differ and the same station always looks the same."
        % (name, slug(name), line_id, index, count, line_id, t)
    )
    return {
        "id": slug(name),
        "name": name,
        "feel": "%s, station %d of %d on %s" % (station.get("name_ar", name), index, count, line_id),
        "unlock": "rep %d" % (40 + index * 2),
        "size_m": [760, 640],
        "block_size_m": block,
        "street_width_m": street,
        "main_street_width_m": main_street,
        "building_height_m": heights,
        "lot_depth_m": lot,
        "density": density,
        "palette": PALETTES[pick],
        "props": PROPS[pick],
        "stations": [{"name": name, "line": line_id.replace("line", "")}],
        "station": {"name": name, "line": line_id.replace("line", "")},
        "archetypes": ARCHETYPES[pick],
        "landmarks": LANDMARKS[pick],
        "shop_mix": SHOP_MIX[pick],
        "signage": SIGNAGE[pick],
        "tone": TONE[pick],
        "_derivation": derivation,
    }


def main() -> int:
    write = "--write" in sys.argv
    taken = claimed()
    counts = line_counts()
    made = []
    for path in sorted(glob.glob(os.path.join(STATIONS, "*.json"))):
        station = json.load(open(path, encoding="utf-8"))
        name = station.get("name", "")
        if not name or name in taken:
            continue
        lines = [line for line in station.get("lines", []) if line.get("id")]
        if not lines:
            continue
        # A station on two lines belongs to one district: the line it stands on furthest from the
        # centre names the file, so an interchange is written once.
        line = sorted(lines, key=lambda entry: peak(int(entry["index"]), counts.get(entry["id"], 1)))[0]
        spec = build(station, line, counts)
        target = os.path.join(DISTRICTS, "%s.json" % spec["id"])
        made.append(spec["id"])
        if write:
            with open(target, "w", encoding="utf-8") as handle:
                json.dump(spec, handle, ensure_ascii=False, indent=2)
                handle.write("\n")
    print("%s %d districts: %s" % ("wrote" if write else "would write", len(made), ", ".join(made)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
