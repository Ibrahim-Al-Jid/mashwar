#!/usr/bin/env python3
"""Add roof_props to every district profile, and the roof kinds to the props lists that lack them.

The props list stays the single statement of what a district asks for; roof_props says how heavily.
Authored districts get weights tuned to their character; station districts get a flat weight for the
kinds their own props list already names.
"""
import glob
import json
import re

AUTHORED = {
    # The seven authored districts, by what the place actually carries. El Marg is the one with no
    # dishes and no split units: low unfinished brick behind walls, and a tank on every roof.
    "ain_shams": {"add": [], "weights": {"water_tank": 3, "satellite": 2, "ac": 4}},
    "matariya": {"add": ["water_tank", "satellite"], "weights": {"water_tank": 2, "satellite": 2, "ac": 3}},
    "el_marg": {"add": [], "weights": {"water_tank": 4}},
    "shubra": {"add": [], "weights": {"water_tank": 3, "satellite": 2, "ac": 5}},
    "downtown": {"add": ["water_tank", "satellite", "ac"], "weights": {"water_tank": 2, "satellite": 3, "ac": 3}},
    "heliopolis": {"add": ["water_tank", "satellite", "ac"], "weights": {"water_tank": 2, "satellite": 3, "ac": 2}},
    "nasr_city": {"add": ["water_tank", "satellite"], "weights": {"water_tank": 2, "satellite": 2, "ac": 4}},
}

STATION_WEIGHTS = {"water_tank": 3, "satellite": 2, "ac": 2}
ROOF_KINDS = ["water_tank", "satellite", "ac"]

PROPS_RE = re.compile(r'^( *)"props": \[\n(.*?)\n *( *)\],\n', re.S | re.M)


def main() -> None:
    changed = 0
    for path in sorted(glob.glob("data/districts/*.json")):
        with open(path) as handle:
            text = handle.read()
        data = json.loads(text)
        if "roof_props" in data:
            continue
        props = [str(value) for value in data.get("props", [])]
        district = str(data.get("id", ""))
        plan = AUTHORED.get(district)
        if plan is None:
            added = []
            weights = {kind: STATION_WEIGHTS[kind] for kind in ROOF_KINDS if kind in props}
        else:
            added = [kind for kind in plan["add"] if kind not in props]
            weights = {kind: plan["weights"][kind] for kind in ROOF_KINDS if kind in plan["weights"]}
        for kind in added:
            props.append(kind)

        match = PROPS_RE.search(text)
        if match is None:
            raise SystemExit("no props block in %s" % path)
        indent = len(match.group(1))
        # Keep the file's own indent step: the authored profiles use two spaces a level and the
        # derived station profiles one, and rewriting either into the other's style is a diff on
        # every line of a file this change has no business touching.
        first_entry = match.group(2).split("\n")[0]
        step = first_entry[: len(first_entry) - len(first_entry.lstrip())]
        close = " " * indent
        lines = ['%s"props": [' % (" " * indent)]
        for index, kind in enumerate(props):
            comma = "," if index < len(props) - 1 else ""
            lines.append('%s"%s"%s' % (step, kind, comma))
        lines.append("%s]," % close)
        lines.append('%s"roof_props": {' % close)
        named = [kind for kind in ROOF_KINDS if kind in weights]
        for index, kind in enumerate(named):
            comma = "," if index < len(named) - 1 else ""
            lines.append('%s"%s": %d%s' % (step, kind, weights[kind], comma))
        lines.append("%s}," % close)
        replacement = "\n".join(lines) + "\n"
        text = text[:match.start()] + replacement + text[match.end():]
        json.loads(text)
        with open(path, "w") as handle:
            handle.write(text)
        changed += 1
        print("%-24s props=%s roof_props=%s" % (district, props, weights))
    print("%d district profiles written" % changed)


if __name__ == "__main__":
    main()
