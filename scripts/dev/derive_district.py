#!/usr/bin/env python3
"""Derive a station district's profile from where its station stands on its line.

    python3 scripts/dev/derive_district.py line1 "Saray El-Qobba" [...]

The rule is the one in data/districts/README.md and it is written here so a district can be
regenerated rather than retyped: the ends of a line are the low-rise fringe, the middle is the
dense centre, and palette, shop mix and props come from a stable hash of the station's own name.
Nothing here places geometry; it writes the profile the generator reads.
"""
import hashlib
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
STATIONS = ROOT / "data/metro/station_positions.json"
OUT = ROOT / "data/districts"

PALETTES = [
    ["#c4b295", "#b09274", "#d3c3ab", "#9d8468", "#c9bda6"],
    ["#cbb6a0", "#b59a80", "#ded0bc", "#a08a72", "#d2c4ae"],
    ["#bfae96", "#a99077", "#cfc0a8", "#96806a", "#c6b7a1"],
    ["#cdbfa8", "#b6a288", "#e0d4c0", "#a3907a", "#d6cab6"],
]
SIGNAGE = [
    "painted boards over the shutters, a pharmacy cross, a mosque loudspeaker on the corner",
    "hand-painted names on the plaster and a few backlit boards on the main street",
    "projecting signs over the pavement and gold lettering on the glass",
    "small painted boards, a koshary shop's lit front and workshop plates",
]
TONES = [
    "dust and washing on the balconies, a market that spills onto the pavement before noon",
    "workshops behind the frontage, machine noise, tea glasses on the kerb",
    "a residential street with a shop every few doors and children in the road",
    "trades in the side streets, deliveries on the pavement, a quiet hour after lunch",
]
## The four kinds every Cairo neighbourhood has, plus the one its own character asks for. Four is
## the floor: a district with three reads as a district missing an institution, and it is the bar
## the blocks test sets for every district the world builds.
LANDMARK_BASE = ["mosque", "school", "pharmacy", "workshop"]
LANDMARK_BY_CHARACTER = ["office", "mall", "church"]
PROPS = [
    ["workshop", "awning", "ac", "water_tank", "satellite", "crate"],
    ["awning", "ac", "water_tank", "satellite", "crate", "palm"],
    ["workshop", "awning", "ac", "satellite", "crate", "laundry"],
]


def stable(name: str) -> int:
    return int(hashlib.sha256(name.encode("utf-8")).hexdigest()[:8], 16)


def slug(name: str) -> str:
    keep = [c if c.isalnum() else "_" for c in name.lower()]
    out = "".join(keep)
    while "__" in out:
        out = out.replace("__", "_")
    return out.strip("_")


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def profile(line_key: str, station: dict, total: int) -> dict:
    index = int(station["index"])
    pos = (index - 1) / max(total - 1, 1)
    centrality = 1.0 - 2.0 * abs(0.5 - pos)
    name = station["name"]
    h = stable(name)
    density = round(lerp(0.72, 0.92, centrality), 2)
    low = round(lerp(9, 12, centrality), 1)
    high = round(lerp(18, 28, centrality), 1)
    street = [round(lerp(6, 7.5, centrality), 1), round(lerp(9, 11, centrality), 1)]
    main = round(lerp(12, 16, centrality), 1)
    block = [round(lerp(34, 44, centrality)), round(lerp(58, 72, centrality))]
    lot = [round(lerp(10, 12, centrality)), round(lerp(18, 22, centrality))]
    mix_total = 16
    weights = [3 + (h >> s) % 4 for s in (0, 4, 8, 12, 16)]
    scale = mix_total / sum(weights)
    shop_mix = {k: max(1, round(w * scale)) for k, w in
                zip(["food", "talk", "retail", "service", "quiet"], weights)}
    return {
        "id": slug(name),
        "name": name,
        "name_ar": station.get("name_ar", ""),
        "feel": TONES[h % len(TONES)],
        "unlock": line_key,
        "line": station.get("line", line_key[-1]),
        "station_index": index,
        "size_m": [720, 600],
        "block_size_m": block,
        "street_width_m": street,
        "main_street_width_m": main,
        "building_height_m": [low, high],
        "lot_depth_m": lot,
        "density": density,
        "palette": PALETTES[(h >> 3) % len(PALETTES)],
        "props": PROPS[(h >> 5) % len(PROPS)],
        "shop_mix": shop_mix,
        "signage": SIGNAGE[(h >> 7) % len(SIGNAGE)],
        "tone": TONES[(h >> 9) % len(TONES)],
        "stations": [{"name": name, "line": station.get("line", line_key[-1])}],
        "station": {"name": name, "line": station.get("line", line_key[-1])},
        "archetypes": {"unfinished_brick": 3 + (h >> 11) % 3, "painted_concrete": 3 + (h >> 13) % 3,
                       "tiled_facade": 1 + (h >> 15) % 2, "villa": (h >> 17) % 2},
        "landmarks": landmarks_for(h, density),
        "_derivation": (
            f"Station district, {line_key} index {index} of {total}. Density, building heights and "
            f"street widths come from where the station stands on the line: the ends are the "
            f"low-rise fringe and the middle is the dense centre, so density runs 0.72 to 0.92, "
            f"heights 9-18 m to 12-28 m and the main street 12 m to 16 m across that span, "
            f"interpolated by the station's own index. At index {index} that gives density "
            f"{density}, {low}-{high} m and a {main} m main street. Palette, shop mix, props and "
            f"tone vary by a stable hash of the station name."),
    }


def landmarks_for(h: int, density: float) -> list[str]:
    """At least four kinds, and the fifth from the district's own density rather than at random.

    A dense commercial centre gets the office block, the low-rise fringe the villa compound, and
    the middle of the line the kind its own hash picks. The point is that the fourth kind is a
    consequence of the profile the derivation already wrote, not a number sprinkled on a file.
    """
    kinds = list(LANDMARK_BASE)
    if density >= 0.86:
        extra = "office"
    elif density <= 0.76:
        extra = "villa_compound"
    else:
        extra = LANDMARK_BY_CHARACTER[(h >> 21) % len(LANDMARK_BY_CHARACTER)]
    if extra not in kinds:
        kinds.append(extra)
    return kinds


def main(argv: list[str]) -> int:
    line_key = argv[1]
    names = argv[2:]
    data = json.loads(STATIONS.read_text())
    line = data["lines"][line_key]
    stations = {s["name"]: s for s in line["stations"]}
    total = len(line["stations"])
    written = 0
    for name in names:
        if name not in stations:
            print(f"no such station on {line_key}: {name}")
            return 2
        p = profile(line_key, stations[name], total)
        path = OUT / f"{p['id']}.json"
        path.write_text(json.dumps(p, indent=2, ensure_ascii=False) + "\n")
        print(f"wrote {path.relative_to(ROOT)}  density {p['density']}  {p['building_height_m']}")
        written += 1
    return 0 if written else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
