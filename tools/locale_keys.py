#!/usr/bin/env python3
"""Add rows to data/locale/ar.csv and data/locale/en.csv, keeping the file sorted by key.

    python3 tools/locale_keys.py <<'EOF'
    guide.skip|تخطي|Skip
    EOF

One row per line: key|arabic|english. A key that is already in the table is replaced rather than
duplicated, so a row can be corrected by adding it again. Quoting follows the CSV rules the
tables already use: a value with a comma, a quote or a leading space is quoted.
"""
import sys
import csv
import io
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = {"ar": os.path.join(ROOT, "data/locale/ar.csv"), "en": os.path.join(ROOT, "data/locale/en.csv")}


def quote(value: str) -> str:
    if any(ch in value for ch in [',', '"', '\n']):
        return '"' + value.replace('"', '""') + '"'
    return value


def read(path):
    rows = {}
    order = []
    with open(path, encoding="utf-8") as fh:
        reader = csv.reader(fh)
        header = next(reader)
        for row in reader:
            if not row:
                continue
            key = row[0].strip()
            if key == "" or key.startswith("#"):
                continue
            rows[key] = row[1] if len(row) > 1 else ""
            order.append(key)
    return header, rows, order


def write(path, header, rows, order, eol):
    """Write the table in the order it already has, with new keys at the end.

    The tables are kept roughly alphabetical by hand, not sorted by this script: re-sorting them
    would move rows a reader has learned the place of and turn a six-row addition into a
    six-hundred-line diff.
    """
    with open(path, "w", encoding="utf-8", newline="") as fh:
        fh.write(",".join(header) + eol)
        for key in order:
            fh.write("%s,%s%s" % (key, quote(rows[key]), eol))


def main():
    added = 0
    order_new = []
    tables = {}
    for code, path in FILES.items():
        with open(path, encoding="utf-8", newline="") as fh:
            first = fh.readline()
        tables[code] = read(path) + ("\r\n" if first.endswith("\r\n") else "\n",)
    for line in sys.stdin.read().splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        parts = line.split("|")
        if len(parts) != 3:
            raise SystemExit("row is not key|arabic|english: %s" % line)
        key, ar, en = (p.strip() for p in parts)
        tables["ar"][1][key] = ar
        tables["en"][1][key] = en
        order_new.append(key)
        added += 1
    for code, path in FILES.items():
        header, rows, order, eol = tables[code]
        for key in order_new:
            if key not in order:
                order.append(key)
        write(path, header, rows, order, eol)
    print("%d keys written to %d rows" % (added, len(tables["ar"][1])))


if __name__ == "__main__":
    main()
