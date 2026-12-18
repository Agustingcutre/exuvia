#!/usr/bin/env python3
"""Verifies EXUVIA UI strings.

- Every key used in Swift (`L("key"...)`, plus the dynamic taxonomy families
  below) exists in every language table.
- No table has keys missing from another table.
- Format specifiers (%@, %d, %lld...) match between languages.
- Reports keys defined but never used (warning only).

Usage: python3 scripts/check_strings.py [--list-missing]
Exit code 1 when anything blocking is found.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FEATURES = os.path.join(ROOT, "Packages/ExuviaKit/Sources/ExuviaFeatures")
LANGS = ["en", "es"]

# Dynamic key families: prefix -> enum raw values (kept in sync with ExuviaCore/Models/Taxonomy.swift).
FAMILIES = {
    "dimension.{}": "disconnect body mind life",
    "category.{}": "mobility training yoga mind outdoor life",
    "level.{}": "beginner intermediate advanced",
    "intensity.{}": "gentle moderate vigorous",
    "equipment.{}": "none mat dumbbells gym band block chair",
    "limitation.{}": "knees lowerBack shoulders wrists neck hips",
    "goal.{}": "lessPhone fitness trainRegularly flexibility yoga meditate readMore focus creativity experiences discipline",
    "offline.mode.{}": "focus body mind social nature create sleep custom",
    "offline.mode.{}.subtitle": "focus body mind social nature create sleep custom",
    "offline.intention.placeholder.{}": "focus body mind social nature create sleep custom",
    "stage.{}": "seed awakening growth metamorphosis bloom",
    "stage.{}.meaning": "seed awakening growth metamorphosis bloom",
    "bucket.{}": "training mobility yoga mind outdoor life offline",
    "reason.{}": "programDay recovery matchesGoal fitsYourTime goodForThisMoment somethingNew favorite gentlerToday",
    "plan.part.{}": "morning afternoon evening",
    "plan.reason.{}": "wakeUp matchesGoal fitsYourTime programDay gentlerToday recovery windDown disconnect yourChoice resting",
    "provider.{}": "appleHealth whoop garmin oura fitbit polar samsungHealth xiaomi",
    "energy.{}": "low okay high",
}

LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;\s*$')
SPEC = re.compile(r'%(?:\d+\$)?(?:ll|l)?[@dfsu]')


def parse(path):
    table, dupes = {}, []
    with open(path, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            s = line.strip()
            if not s or s.startswith("//") or s.startswith("/*") or s.startswith("*"):
                continue
            m = LINE.match(line)
            if not m:
                raise SystemExit(f"{path}:{n}: unparseable line: {line.rstrip()}")
            k, v = m.group(1), m.group(2)
            if k in table:
                dupes.append(k)
            table[k] = v
    return table, dupes


def used_keys():
    keys = set()
    pattern = re.compile(r'\bL\("([^"\\]+)"')
    for d, _, files in os.walk(FEATURES):
        for name in files:
            if name.endswith(".swift"):
                with open(os.path.join(d, name), encoding="utf-8") as f:
                    for k in pattern.findall(f.read()):
                        if "\\(" not in k:
                            keys.add(k)
    for fmt, values in FAMILIES.items():
        for v in values.split():
            keys.add(fmt.format(v))
    return keys


def specs(s):
    return sorted(re.sub(r'\d+\$', '', x).replace('ll', '').replace('l', '') for x in SPEC.findall(s))


def main():
    used = used_keys()
    tables = {}
    ok = True
    for lang in LANGS:
        path = os.path.join(FEATURES, f"Resources/{lang}.lproj/Localizable.strings")
        tables[lang], dupes = parse(path)
        if dupes:
            ok = False
            print(f"[{lang}] duplicate keys: {', '.join(sorted(set(dupes)))}")
    for lang in LANGS:
        missing = sorted(used - tables[lang].keys())
        if missing:
            ok = False
            print(f"[{lang}] {len(missing)} keys used in code but missing:")
            for k in missing:
                print("   ", k)
    base = tables["en"]
    for lang in LANGS[1:]:
        extra = sorted(set(tables[lang]) ^ set(base))
        if extra:
            ok = False
            print(f"[{lang}] keys not shared with en: {', '.join(extra)}")
        for k, v in base.items():
            if k in tables[lang] and specs(v) != specs(tables[lang][k]):
                ok = False
                print(f"[{lang}] format mismatch for {k!r}: {v!r} vs {tables[lang][k]!r}")
    unused = sorted(set(base) - used)
    if unused:
        print(f"[warn] {len(unused)} keys defined but not referenced: {', '.join(unused)}")
    print(f"{len(used)} keys used, {len(base)} defined (en), {len(tables['es'])} (es).")
    print("OK" if ok else "FAILED")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
