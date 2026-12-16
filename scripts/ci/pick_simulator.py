#!/usr/bin/env python3
"""Prints the UDID of an available iPhone simulator on the newest iOS runtime.

Reads `xcrun simctl list devices available -j` from stdin, so it can be tested
without Xcode:  xcrun simctl list devices available -j | python3 scripts/ci/pick_simulator.py
Prefers a standard 6.1" iPhone (the size EXUVIA is designed and audited at).
"""
import json
import re
import sys

PREFERRED = ["iPhone 16", "iPhone 17", "iPhone 15", "iPhone 16 Pro", "iPhone 17 Pro", "iPhone 15 Pro"]


def runtime_version(key: str):
    m = re.search(r"iOS-(\d+)-(\d+)", key)
    return (int(m.group(1)), int(m.group(2))) if m else None


def pick(data: dict):
    runtimes = sorted(
        ((runtime_version(k), devs) for k, devs in data.get("devices", {}).items() if runtime_version(k)),
        key=lambda item: item[0],
        reverse=True,
    )
    for _, devices in runtimes:
        phones = [d for d in devices if d.get("isAvailable", True) and d["name"].startswith("iPhone")]
        if not phones:
            continue
        for name in PREFERRED:
            for d in phones:
                if d["name"] == name:
                    return d
        return phones[0]
    return None


if __name__ == "__main__":
    device = pick(json.load(sys.stdin))
    if device is None:
        sys.exit("No available iPhone simulator found.")
    print(f"Using {device['name']} ({device['udid']})", file=sys.stderr)
    print(device["udid"])
