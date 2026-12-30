"""Compare UI and displayed results from two G*Power 3.1.9.6 or 3.1.9.7 QA runs."""

import argparse
import json
import plistlib
import re
import sys
from pathlib import Path

SETTINGS = ("start", "independent", "protocol", "increase", "logistic-before",
            "log-dir-0", "log-dir-1", "drawer", "plot", "table")
FAMILY_SIZES = (9, 17, 12, 3, 8)
NUMBER = re.compile(r"[+-]?(?:\d+(?:[.,]\d*)?|[.,]\d+)(?:[Ee][+-]?\d+)?")
MENUS = {"file": 5, "edit": 6}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def dictionary(path):
    raw = path.read_bytes()
    obj = json.loads(raw) if raw.lstrip().startswith(b"{") else plistlib.loads(raw)
    require(isinstance(obj, dict) and isinstance(obj.get("text"), dict)
            and isinstance(obj.get("messages"), dict), "Invalid localization dictionary")
    return obj["text"]


def load_log(path):
    records = {}
    with path.open(encoding="utf-8") as stream:
        for line_no, line in enumerate(stream, 1):
            # The host application also writes drawing diagnostics to stdout.
            if not line.startswith(("[", "COMMANDS ")):
                continue
            if line.startswith("COMMANDS "):
                # Support captures made by the earlier plain-text menu logger.
                _, stage, title, rest = line.split(" ", 3)
                menu = "file" if title in ("File", "文件") else "edit"
                tag = f"menu/{stage}/{menu}"
                pairs = re.findall(r"([^()]+)\(([01])\)", rest.split("]", 1)[1])
                rows = [["command", key.strip(), state == "1"] for key, state in pairs[:MENUS[menu]]]
            else:
                tag, rows = json.loads(line)
            require(isinstance(tag, str) and isinstance(rows, list) and rows,
                    f"Invalid record at line {line_no}")
            require(tag not in records, f"Duplicate record {tag}")
            records[tag] = rows
    return records


def popups(rows):
    return [row for row in rows if row[0] == "p"]


def coverage(records):
    expected = set(SETTINGS)
    for stage in ("start", "means", "protocol"):
        for menu, size in MENUS.items():
            key = f"menu/{stage}/{menu}"
            expected.add(key)
            commands = records.get(key, [])
            require(len(commands) == size and all(r[0] == "command" and isinstance(r[2], bool)
                                                  for r in commands), f"Incomplete {key}")

    modes = 0
    for family, size in enumerate(FAMILY_SIZES):
        for test in range(size):
            calc = f"calc/{family}/{test}"
            expected.add(calc)
            selectors = popups(records[calc])
            require([r[1] for r in selectors[:3]] == [family, test, 0], f"Wrong selection in {calc}")
            require(len(selectors[0][2]) == len(FAMILY_SIZES) and len(selectors[1][2]) == size,
                    f"Wrong test count in {calc}")
            count = len(selectors[2][2])
            require(count in (4, 5), f"Wrong mode count in {calc}")
            for mode in range(count):
                key = f"mode/{family}/{test}/{mode}"
                expected.add(key)
                choices = popups(records[key])
                require([r[1] for r in choices[:3]] == [family, test, mode],
                        f"Wrong selection in {key}")
                modes += 1
    require(modes == 241, f"Expected 241 mode selections, found {modes}")
    require(expected == records.keys(), f"Unexpected or missing records: {sorted(expected ^ records.keys())}")


def translate(value, text):
    if isinstance(value, list):
        return [translate(item, text) for item in value]
    # Never allow a dictionary entry to mask a change in a displayed number.
    if isinstance(value, str) and not NUMBER.fullmatch(value.strip()):
        return text.get(value, value)
    return value


def protocol(rows):
    # Date/time headers differ by locale and by run. Read each group's values
    # after the final tab-delimited equals sign, including categorical inputs.
    views = [r[1] for r in rows if r[0] == "tv"]
    require(len(views) == 1, "Missing analysis protocol")
    chunks = re.split(r"^\[(\d+)\]", views[0].replace("\r", "\n"), flags=re.M)
    require(list(map(int, chunks[1::2])) == list(range(1, 51)), "Expected 50 protocol entries")
    values = [[line.rsplit("\t=\t", 1)[1].strip() for line in chunk.splitlines() if "\t=\t" in line]
              for chunk in chunks[2::2]]
    require(all(values) and sum(map(len, values)) == 549, "Incomplete protocol values")
    return values


def results(rows):
    fields = [r[1].strip() for r in rows if r[0] == "t"]
    values = [value for value in fields if NUMBER.fullmatch(value)]
    require("?" not in fields and values, "Calculation produced no or incomplete results")
    return values


def check_cases(records):
    for tag in ("mode/4/4/4", "logistic-before"):
        require(popups(records[tag])[4] == ["p", 0, ["p2 <= p1", "p2 >= p1"]],
                "Logistic sensitivity input has not been set")
    for tag, total in (("independent", "210"), ("increase", "107")):
        rows = records[tag]
        numbers = results(rows)
        require(numbers[-2] == total, f"{tag}: expected a total sample size of {total}")
    require([r[1] for r in popups(records["independent"])[:4]] == [2, 6, 0, 1],
            "Expected the two-tailed independent means test")
    require([r[1] for r in popups(records["increase"])[:3]] == [1, 14, 0],
            "Expected the fixed-model R-squared increase test")
    for direction in (0, 1):
        rows = records[f"log-dir-{direction}"]
        choices = popups(rows)
        require(choices[4][2] == ["p2 <= p1", "p2 >= p1"] and choices[4][1] == direction,
                "Wrong logistic effect direction")
        z, odds, _ = (float(s.replace(",", ".")) for s in results(rows))
        require((z < 0 and 0 < odds < 1) if direction == 0 else (z > 0 and odds > 1),
                "Logistic critical z and odds ratio disagree with the selected direction")


def compare(en, zh, text):
    for records in (en, zh):
        coverage(records)
        check_cases(records)
    count = numbers = 0
    overflow = set()
    for tag, rows in en.items():
        require(len(rows) == len(zh[tag]), f"Control count differs at {tag}")
        if tag.startswith("calc/") or tag in ("independent", "increase", "log-dir-0", "log-dir-1"):
            reference = results(rows)
            require(reference == results(zh[tag]), f"Numeric output differs at {tag}")
            numbers += len(reference)
        for index, (left, right) in enumerate(zip(rows, zh[tag])):
            where = f"{tag}, control {index}"
            if left[0] == "tv":
                require(tag == "protocol" and right[0] == "tv" and left[2:] == right[2:],
                        f"Unexpected text view at {where}")
                continue
            expected = translate(left[:3], text)
            require(expected == right[:3],
                    f"Mismatch at {where}, expected {expected!r}, got {right[:3]!r}")
            if left[0] == "p":
                count += 1
            if left[0] == "t" and right[6] > right[5]:
                overflow.add(right[1])
    require(translate(protocol(en["protocol"]), text) == protocol(zh["protocol"]),
            "Analysis protocol contains different parameter values")
    print(f"PASS: 241 mode selections, 49 default calculations, 4 additional calculations, "
          f"{numbers} numeric results, {count} popup comparisons")
    print("PASS: 50 protocol entries, 549 values, File/Edit menu states, drawer and plot controls")
    print("PASS: two-tailed t test N=210, R-squared increase N=107, both logistic directions")
    if overflow:
        print("Review label widths on this Mac:", sorted(overflow), file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("english", type=Path, help="English QA JSON Lines log")
    parser.add_argument("chinese", type=Path, help="Simplified Chinese QA JSON Lines log")
    parser.add_argument("dictionary", type=Path, help="Localization dictionary (JSON or plist)")
    args = parser.parse_args()
    try:
        compare(load_log(args.english), load_log(args.chinese), dictionary(args.dictionary))
    except (OSError, ValueError, IndexError, KeyError, TypeError, plistlib.InvalidFileException) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
