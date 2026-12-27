#!/usr/bin/env python3
"""Repository source-hygiene CI guard for Maktabah / Otzaria.

Checks:
1. Zero case-insensitive path collisions across all tracked Git paths
   (both file-level and directory-prefix-level, preventing macOS/Windows checkout corruption).
2. Zero references to known private davidpovarsky/* repositories in public manifests
   (Package.swift, Maktabah.xcodeproj/project.pbxproj, .gitmodules).
3. Presence of required license/notice/provenance files in vendored third-party directories
   (DuckDuckGoTabsPort, CommandPalette, Vendor/OtzariaSearchEngine, Vendor/ZayitSearchPort).
"""

from __future__ import annotations

import argparse
import collections
import json
import pathlib
import re
import subprocess
import sys

# iTorahShortcutsKit is private too, but the app uses it by the owner's decision (CHANGES.md, 2026-12-27).
PRIVATE_REPOS: tuple[str, ...] = (
    "hanlin-ai-private",
    "lorvex-private",
    "task-visualization-kit",
    "Zmanim-iOS",
    "israel-transit-mcp",
    "iTorahPush",
)

PUBLIC_MANIFESTS: tuple[str, ...] = (
    "Package.swift",
    "Maktabah.xcodeproj/project.pbxproj",
    ".gitmodules",
)

VENDORED_LICENSE_REQUIREMENTS: dict[str, tuple[str, ...]] = {
    "Source/ChavrusaText/StudyWorkspace/UI/DuckDuckGoTabsPort": (
        "LICENSE",
        "NOTICE",
    ),
    "Source/ChavrusaText/Dependencies/CommandPalette": (
        "LICENSE",
    ),
    "Vendor/OtzariaSearchEngine": (
        "LICENSE",
        "PROVENANCE.md",
    ),
    "Vendor/ZayitSearchPort": (
        "LICENSES/THIRD_PARTY_NOTICES.md",
        "Upstream/UPSTREAM_MANIFEST.json",
    ),
}


def find_repo_root() -> pathlib.Path:
    out = subprocess.check_output(
        ["git", "rev-parse", "--show-toplevel"],
        text=True,
    ).strip()
    return pathlib.Path(out)


def check_case_collisions(repo_root: pathlib.Path) -> list[dict[str, object]]:
    raw = subprocess.check_output(
        ["git", "-C", str(repo_root), "ls-files", "-z"],
    ).decode("utf-8")
    files = [f for f in raw.split("\0") if f]

    collisions: list[dict[str, object]] = []

    by_lower_file: dict[str, list[str]] = collections.defaultdict(list)
    for f in files:
        by_lower_file[f.lower()].append(f)
    for lower_key, paths in sorted(by_lower_file.items()):
        if len(paths) > 1:
            collisions.append({
                "kind": "file",
                "key": lower_key,
                "paths": sorted(paths),
            })

    dir_cases: dict[str, set[str]] = collections.defaultdict(set)
    for f in files:
        parts = f.split("/")
        for i in range(1, len(parts)):
            prefix = "/".join(parts[:i])
            dir_cases[prefix.lower()].add(prefix)
    for lower_key, prefixes in sorted(dir_cases.items()):
        if len(prefixes) > 1:
            collisions.append({
                "kind": "directory",
                "key": lower_key,
                "paths": sorted(prefixes),
            })

    # Also catch file vs directory prefix case collision (e.g., file "foo" and dir "Foo/bar")
    for lower_key, file_paths in sorted(by_lower_file.items()):
        if lower_key in dir_cases:
            collisions.append({
                "kind": "file_vs_directory",
                "key": lower_key,
                "paths": sorted(set(file_paths) | dir_cases[lower_key]),
            })

    return collisions


def check_private_repo_refs(repo_root: pathlib.Path) -> list[dict[str, object]]:
    pattern = re.compile(
        r"(?i)davidpovarsky[/\\:](" + "|".join(re.escape(r) for r in PRIVATE_REPOS) + r")(?:\.git)?(?=$|[^A-Za-z0-9_.-])"
    )
    findings: list[dict[str, object]] = []
    for rel_manifest in PUBLIC_MANIFESTS:
        manifest_path = repo_root / rel_manifest
        if not manifest_path.is_file():
            findings.append({
                "manifest": rel_manifest,
                "line": 0,
                "error": "missing_manifest",
            })
            continue
        text = manifest_path.read_text(encoding="utf-8", errors="replace")
        for lineno, line in enumerate(text.splitlines(), start=1):
            for match in pattern.finditer(line):
                findings.append({
                    "manifest": rel_manifest,
                    "line": lineno,
                    "match": match.group(0),
                })
    return findings


def check_vendored_licenses(repo_root: pathlib.Path) -> list[dict[str, str]]:
    missing: list[dict[str, str]] = []
    for vendor_dir, required_files in VENDORED_LICENSE_REQUIREMENTS.items():
        for rel_file in required_files:
            full_rel = f"{vendor_dir}/{rel_file}"
            path = repo_root / full_rel
            if not path.is_file() or path.stat().st_size == 0:
                missing.append({
                    "vendor": vendor_dir,
                    "required_file": full_rel,
                    "reason": "missing_or_empty",
                })
    return missing


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify Maktabah source hygiene invariants.")
    parser.add_argument("--repo-root", type=pathlib.Path, default=None, help="Repository root path.")
    parser.add_argument("--json", action="store_true", help="Emit JSON report.")
    args = parser.parse_args(argv)

    repo_root = args.repo_root.resolve() if args.repo_root else find_repo_root()

    case_collisions = check_case_collisions(repo_root)
    private_refs = check_private_repo_refs(repo_root)
    missing_licenses = check_vendored_licenses(repo_root)

    ok = not (case_collisions or private_refs or missing_licenses)
    report = {
        "status": "PASS" if ok else "FAIL",
        "repo_root": str(repo_root),
        "case_collisions_count": len(case_collisions),
        "case_collisions": case_collisions,
        "private_repo_refs_count": len(private_refs),
        "private_repo_refs": private_refs,
        "missing_vendor_licenses_count": len(missing_licenses),
        "missing_vendor_licenses": missing_licenses,
    }

    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(f"SQC Source Hygiene Guard: {report['status']}")
        print(f"  Case-insensitive path collisions: {len(case_collisions)}")
        for c in case_collisions:
            print(f"    - [{c['kind']}] {c['key']}: {c['paths']}")
        print(f"  Private davidpovarsky/* refs in public manifests: {len(private_refs)}")
        for r in private_refs:
            print(f"    - {r}")
        print(f"  Missing vendored license/provenance files: {len(missing_licenses)}")
        for m in missing_licenses:
            print(f"    - {m['required_file']} ({m['reason']})")

    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
