#!/usr/bin/env python3
"""Write one file per station from the line files and the geo data.

The line files say who stands on each line and where: name, index, district, depth and the
station's position on the line. The geo data carries what a map knows: the Arabic name, the
published coordinates and the distance from the terminus. A station file is the two joined, so a
district set in a line file reaches the station file the alignment reads instead of being typed
into 84 files by hand.

    python3 scripts/dev/derive_stations.py            # write the station files
    python3 scripts/dev/derive_stations.py --check    # write nothing, fail if anything differs

Run it after editing a line file. tests/station_files_test.gd checks the same agreement from the
game side, so a station file edited by hand is caught there too.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
METRO = ROOT / "data/metro"
OUT = METRO / "stations"
LINE_IDS = ("line1", "line2", "line3")
GEO = METRO / "stations-geo.json"

DERIVATION = (
    "Derived by scripts/dev/derive_stations.py from data/metro/line1.json, line2.json and "
    "line3.json (name, index, district, depth, position on the line) and "
    "data/metro/stations-geo.json (Arabic name, coordinates, distance from the terminus), read "
    "8 December 2026. The station files are what the alignment reads; the two sources are "
    "checked against them by tests/station_files_test.gd."
)


def slug(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def read(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def write(path: Path, data: dict) -> None:
    path.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


def stations() -> dict:
    """Every station on the network, keyed by name: its lines and its geo row."""
    geo = read(GEO)["lines"]
    out: dict = {}
    for line_id in LINE_IDS:
        line = read(METRO / f"{line_id}.json")
        rows = {row["name"]: row for row in geo[line_id]["stations"]}
        for station in line["stations"]:
            name = station["name"]
            if name not in rows:
                raise SystemExit(f"{line_id}: {name} has no geo row in {GEO.name}")
            entry = out.setdefault(name, {"lines": [], "geo": rows[name]})
            row = {
                "id": line_id,
                "index": station["index"],
                "district": station.get("district"),
                "depth": station.get("depth"),
                "at": station.get("at"),
                "km_from_start": rows[name].get("km_from_start"),
            }
            # Line 3 runs two branches and the line file says which leg a station is on, so the
            # station file carries it too: the trains are routed by it.
            if "leg" in station:
                row["leg"] = station["leg"]
            entry["lines"].append(row)
    # A station on two lines lists them by where it falls along each: the line it reaches first
    # comes first, which is the order the files already carry.
    for entry in out.values():
        entry["lines"].sort(key=lambda row: row["index"])
    return out


def profile(name: str, entry: dict) -> dict:
    geo = entry["geo"]
    lines = entry["lines"]
    on_more_than_one = len(lines) > 1
    return {
        "name": name,
        "lines": lines,
        "name_ar": geo.get("name_ar", ""),
        "lat": geo.get("lat"),
        "lon": geo.get("lon"),
        "source_name": geo.get("source_name", name),
        "interchange": on_more_than_one,
        "layout": "interchange" if on_more_than_one else "ordinary",
        "_derivation": DERIVATION,
        "id": slug(name),
    }


def main(argv: list[str]) -> int:
    check = "--check" in argv
    changed = 0
    for name, entry in sorted(stations().items()):
        path = OUT / f"{profile(name, entry)['id']}.json"
        data = profile(name, entry)
        if check:
            current = read(path) if path.exists() else {}
            if current != data:
                print(f"differs: {path.relative_to(ROOT)}")
                changed += 1
            continue
        write(path, data)
        changed += 1
    if check:
        print(f"{changed} station files differ")
        return 1 if changed else 0
    print(f"wrote {changed} station files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
