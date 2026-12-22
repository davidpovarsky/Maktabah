#!/usr/bin/env python3
"""Fail if an upstream string, or one of its languages, is missing from our string catalogs.

Compares every .xcstrings catalog that exists in the upstream Maktabah commit we merged with ours, by key and
language, not by line. Changed upstream translations are listed but allowed: some are deliberate fork wording.
A merge once kept older upstream text for the search-index update (Light10) over the newer upstream text; this
check makes a lost key or language visible.

Usage: python3 Scripts/CI/check-upstream-string-catalogs.py [--upstream-ref 53bb96b]
"""
import argparse
import json
import subprocess
import sys


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True)


def units(catalog):
    found = {}
    for key, value in catalog.get("strings", {}).items():
        for language, localization in (value.get("localizations") or {}).items():
            found[(key, language)] = localization
    return found


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--upstream-ref", default="53bb96b", help="upstream Maktabah commit merged into the fork")
    ref = parser.parse_args().upstream_ref
    listed = git("ls-tree", "-r", "--name-only", ref)
    if listed.returncode != 0:
        print(f"upstream ref {ref} is not available: {listed.stderr.strip()}")
        return 2
    catalogs = [p for p in listed.stdout.split("\n") if p.endswith(".xcstrings")]
    failures = 0
    for path in catalogs:
        upstream = json.loads(git("show", f"{ref}:{path}").stdout)
        try:
            ours = json.load(open(path, encoding="utf-8"))
        except FileNotFoundError:
            print(f"FAIL {path}: catalog missing")
            failures += 1
            continue
        theirs, mine = units(upstream), units(ours)
        missing_keys = sorted(set(upstream.get("strings", {})) - set(ours.get("strings", {})))
        missing_units = sorted(u for u in theirs if u not in mine)
        changed = sorted(u for u in theirs if u in mine and mine[u] != theirs[u])
        status = "FAIL" if missing_keys or missing_units else "ok"
        print(f"{status} {path}: {len(missing_keys)} upstream keys missing, {len(missing_units)} upstream translations "
              f"missing, {len(changed)} changed")
        for key in missing_keys[:20]:
            print(f"    missing key: {key}")
        for key, language in missing_units[:20]:
            print(f"    missing translation: {key} [{language}]")
        for key, language in changed[:20]:
            print(f"    changed (allowed): {key} [{language}]")
        failures += bool(missing_keys or missing_units)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
